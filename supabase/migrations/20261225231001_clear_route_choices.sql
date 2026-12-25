-- Optional, private choices follow the lifetime of the search, including individual stop edits.
create or replace function private.track_map_request() returns trigger
language plpgsql set search_path = '' as $$
declare
  lookup jsonb := new.facts->'mapRequest';
  hit jsonb;
  proof private.geo_proofs;
  expiry timestamptz := statement_timestamp()+interval '55 minutes';
  query_list jsonb := lookup->'queries';
begin
  if new.stage in ('PUBLISHED','DELETED') or lookup is null then
    new.facts := new.facts-'mapRequest';
  elsif lookup is distinct from old.facts->'mapRequest' then
    if new.stage not in ('ASK','READY') or jsonb_typeof(query_list) is distinct from 'array'
       or jsonb_array_length(query_list) not between 1 and 12
       or jsonb_array_length(query_list) is distinct from jsonb_array_length(new.facts->'locations')
       or exists(select from jsonb_array_elements(query_list) q where jsonb_typeof(q) not in ('string','null') or length(q#>>'{}')>200)
       or not exists(select from jsonb_array_elements(query_list) q where jsonb_typeof(q)='string') then
      perform private.fail('INVALID_DRAFT');
    end if;
    -- Candidate views are optional, never proof. Require the same expiring
    -- suggestion set and the same stop indexes. Edge validates each label and coordinate.
    if lookup?'previews' then
      if not (lookup?'suggestions') or jsonb_typeof(lookup->'previews') is distinct from 'array'
        then perform private.fail('INVALID_DRAFT'); end if;
      if jsonb_array_length(lookup->'previews')<>jsonb_array_length(query_list) or exists(
        select from generate_series(0,jsonb_array_length(query_list)-1) i
        where lookup->'previews'->i<>'null'::jsonb and
          (jsonb_typeof(lookup->'previews'->i)<>'array' or jsonb_typeof(query_list->i)<>'string'
            or btrim(query_list->>i)='' or coalesce(lookup->'suggestions'->>i,'') not in ('several','missing'))
      ) then perform private.fail('INVALID_DRAFT'); end if;
    end if;
    if lookup?'suggestions' then
      if jsonb_typeof(lookup->'suggestions') is distinct from 'array'
        or jsonb_array_length(lookup->'suggestions')<>jsonb_array_length(query_list)
        then perform private.fail('INVALID_DRAFT'); end if;
      for hit in select value from jsonb_array_elements(lookup->'suggestions') loop
        if hit in ('null'::jsonb,'"several"'::jsonb,'"missing"'::jsonb,'"unavailable"'::jsonb) then continue; end if;
        if jsonb_typeof(hit)<>'object' or hit-array['latitude','longitude','placeId','resolutionId','city','area','privateLabel']<>'{}'
          then perform private.fail('INVALID_DRAFT'); end if;
        select * into proof from private.geo_proofs p where p.owner_id=new.owner_id
          and p.id=(hit->>'resolutionId')::uuid and p.place_id=hit->>'placeId'
          and p.pin_hash=private.geo_fingerprint(p.owner_id,p.id,(hit->>'latitude')::float8,(hit->>'longitude')::float8)
          and p.city=hit->>'city' and p.area is not distinct from hit->>'area'
          and p.private_label is not distinct from hit->>'privateLabel'
          and p.expires_at>statement_timestamp();
        if not found then perform private.fail('INVALID_DRAFT'); end if;
        expiry:=least(expiry,proof.expires_at-interval '1 minute');
      end loop;
      new.facts:=jsonb_set(new.facts,'{mapRequest,expiresAt}',to_jsonb(floor(extract(epoch from expiry)*1000)::bigint));
    end if;
    update private.turns set places_changed=true
      where owner_id=new.owner_id and draft_id=new.id and request_id=(lookup->>'turnId')::uuid
        and version=old.version and state='DONE' and provider_reply;
    if not found then perform private.fail('INVALID_DRAFT'); end if;
    new.points := '[]';
    select coalesce(jsonb_agg(case when q='null'::jsonb and
      old.facts->'locations'->(n::int-1)=new.facts->'locations'->(n::int-1) then
      coalesce(old.points->(n::int-1),old.point_hints->(n::int-1)) else null end order by n),'[]')
      into new.point_hints from jsonb_array_elements(query_list) with ordinality as e(q,n);
  elsif new.points<>'[]'::jsonb then
    -- The confirmed pin and its verified name supersede the private search.
    new.facts := new.facts-'mapRequest';
  end if;
  return new;
end $$;

create or replace function private.track_route_changes() returns trigger
language plpgsql set search_path = '' as $$
declare
  marker jsonb:=new.facts->'locationChange';
  places jsonb:=new.facts->'locations';
  lookup jsonb:=new.facts->'mapRequest';
  fresh_lookup boolean:=lookup is not null and lookup->>'turnId' is distinct from old.facts#>>'{mapRequest,turnId}';
  changed int[];
  idx int;
begin
  if new.stage in ('PUBLISHED','DELETED') then
    new.facts:=new.facts-'locationChange';
    return new;
  end if;

  -- Anchor the picker to the answer accepting a manual pin, not to the
  -- earlier turn which first mentioned a city and asked for an address.
  if old.missing?'address' and not (new.missing?'address')
      and ((new.stage='ASK' and new.missing?'pin') or new.stage='READY')
      and jsonb_typeof(places)='array' and new.points='[]'::jsonb
      and new.version=old.version+1 then
    update private.turns t set places_changed=true
      where t.owner_id=new.owner_id and t.draft_id=new.id and t.version=old.version
        and t.state='DONE' and t.provider_reply and not t.places_changed;
  end if;

  if marker is null or marker=old.facts->'locationChange' then
    if new.points<>'[]'::jsonb then new.facts:=new.facts-'locationChange'; end if;
    return new;
  end if;
  if new.stage not in ('ASK','READY') or new.version<>old.version+1
    or jsonb_typeof(marker) is distinct from 'object'
    or jsonb_typeof(marker->'turnId') is distinct from 'string'
    or jsonb_typeof(marker->'stops') is distinct from 'array'
    or jsonb_typeof(places) is distinct from 'array'
    or exists(select from jsonb_array_elements(new.facts->'services') s where s->'modes'?'REMOTE')
    then perform private.fail('INVALID_DRAFT'); end if;
  if marker-array['turnId','stops']<>'{}'::jsonb or jsonb_array_length(places) not between 1 and 12
    or jsonb_array_length(marker->'stops') not between 1 and 12
    or exists(select from jsonb_array_elements(marker->'stops') s where jsonb_typeof(s)<>'number'
        or s::text!~'^([1-9]|1[0-2])$')
    or (fresh_lookup and lookup->>'turnId' is distinct from marker->>'turnId')
    then perform private.fail('INVALID_DRAFT'); end if;
  select array_agg(distinct s::int) into changed from jsonb_array_elements_text(marker->'stops') s;
  if cardinality(changed)<>jsonb_array_length(marker->'stops') or jsonb_array_length(places)<any(changed)
    then perform private.fail('INVALID_DRAFT'); end if;

  update private.turns t set places_changed=true,map_lookup=true
    where t.owner_id=new.owner_id and t.draft_id=new.id and t.version=old.version
      and t.request_id::text=marker->>'turnId' and t.state='DONE' and t.provider_reply;
  if not found then perform private.fail('INVALID_DRAFT'); end if;

  -- An inherited request is not evidence for the replacement address.
  -- Keep its other stops with the same original expiry, never extend it.
  if lookup is not null and not fresh_lookup then
    foreach idx in array changed loop
      lookup:=jsonb_set(lookup,array['queries',(idx-1)::text],'null',false);
      if lookup?'suggestions' then
        lookup:=jsonb_set(lookup,array['suggestions',(idx-1)::text],'null',false);
      end if;
      if lookup?'previews' then
        lookup:=jsonb_set(lookup,array['previews',(idx-1)::text],'null',false);
      end if;
    end loop;
    if exists(select from jsonb_array_elements(lookup->'queries') q where jsonb_typeof(q)='string') then
      new.facts:=jsonb_set(new.facts,'{mapRequest}',lookup);
    else
      new.facts:=new.facts-'mapRequest';
    end if;
  end if;

  -- No partially verified route can publish. Preserve only the same ordered
  -- stop, unless either a new lookup or an explicit correction invalidated it.
  new.points:='[]';
  select jsonb_agg(case when not (n=any(changed))
    and label=old.facts->'locations'->(n::int-1)
    and (not fresh_lookup or lookup->'queries'->(n::int-1)='null'::jsonb)
    then coalesce(old.points->(n::int-1),old.point_hints->(n::int-1))
    else null end order by n)
    into new.point_hints from jsonb_array_elements(places) with ordinality wanted(label,n);
  return new;
end $$;
