-- Route changes can be meaningful without a provider lookup: a person may
-- correct an address inside the same city, then choose the new pin manually.
-- Run after track_draft_controls and track_private_map_request. Those triggers
-- still own ordinary label changes, proof validation and suggestion expiry.
create function private.track_route_changes() returns trigger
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
create trigger track_route_changes before update of facts,missing,points,stage on private.drafts
  for each row when (new.kind='NEED' and (old.missing?'address' or new.facts?'locationChange'))
  execute function private.track_route_changes();
revoke all on function private.track_route_changes() from public,anon,authenticated,service_role;
