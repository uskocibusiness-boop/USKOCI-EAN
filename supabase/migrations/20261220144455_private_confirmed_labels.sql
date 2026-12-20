-- Address and access instructions are separate. Only a verified reverse
-- lookup may supply the short, private address. Old pins have neither a
-- mandatory label nor a new requirement to resolve their coordinates.
alter table private.geo_proofs add column private_label text
  check (char_length(private_label) between 1 and 200);
alter table private.job_points add column private_label text
  check (char_length(private_label) between 1 and 200);

create or replace function gateway.geo_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  member private.accounts;
  place text;
  territory text;
  lat float8;
  lon float8;
  city_name text;
  district text;
  address_label text;
  proof uuid:=gen_random_uuid();
begin
  if actor is null or session_key is null or auth.jwt()->>'role' is distinct from 'service_role'
    or not exists(select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>clock_timestamp())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=clock_timestamp()))
    then perform private.fail('SESSION_EXPIRED'); end if;
  perform private.check_account(actor);
  perform private.account_guard(actor);
  select * into strict member from private.accounts a where a.id=actor;
  if jsonb_typeof(args) is distinct from 'object' or octet_length(args::text)>2048 then
    perform private.fail('INVALID_INPUT');
  end if;
  if step='BEGIN' then
    if args-'mode'<>'{}' or coalesce(args->>'mode','') not in ('SEARCH','REVERSE')
      then perform private.fail('INVALID_INPUT'); end if;
    perform private.throttle(actor,'geo',15,60);
    perform private.throttle(actor,'geo.day',100,86400);
    perform private.geo_purge();
    perform private.geo_allowance();
    return jsonb_build_object('market',member.market,'language',member.language);
  end if;
  if step is distinct from 'RESOLVE' or args->>'market' is distinct from member.market
    or args-array['market','placeId','territoryId','latitude','longitude','city','area','privateLabel']<>'{}'::jsonb
    or jsonb_typeof(args->'latitude') is distinct from 'number'
    or jsonb_typeof(args->'longitude') is distinct from 'number'
    or jsonb_typeof(args->'city') is distinct from 'string' then perform private.fail('INVALID_INPUT'); end if;
  if args->>'privateLabel' is not null then
    address_label:=private.clean_line(args->>'privateLabel');
    if jsonb_typeof(args->'privateLabel')<>'string'
      or char_length(args->>'privateLabel')>200 or address_label=''
      or (args->>'privateLabel')~'[[:cntrl:]<>@]' then perform private.fail('INVALID_INPUT'); end if;
  end if;
  lat:=(args->>'latitude')::float8;
  lon:=(args->>'longitude')::float8;
  place:=args->>'placeId';
  territory:=args->>'territoryId';
  city_name:=private.clean_line(args->>'city');
  district:=nullif(private.clean_line(args->>'area'),'');
  if lower(city_name)=lower(district) then district:=null; end if;
  if lat not between -90 and 90 or lon not between -180 and 180
    or length(city_name) not between 1 and 100 or length(district)>100
    or concat(city_name,' ',district)~'[<>@:/]|[0-9]{4}'
    or (territory is not null and not exists(
      select from private.territories t where t.id=territory and t.market=member.market))
    then perform private.fail('GEO_UNRESOLVED'); end if;
  -- A GeoNames anchor is only an index for the search map. An addressed
  -- settlement has its own public name and its own territory membership.
  select p.id into place from private.places p where p.market=member.market and
    (place is null or p.id=place) and extensions.st_dwithin(private.geo(lat,lon),private.geo(p.latitude,p.longitude),75000)
    order by extensions.st_distance(private.geo(lat,lon),private.geo(p.latitude,p.longitude)),p.id limit 1;
  if not found then perform private.fail('GEO_UNRESOLVED'); end if;
  insert into private.geo_proofs(id,owner_id,place_id,territory_id,pin_hash,city,area,private_label)
    values(proof,actor,place,territory,private.geo_fingerprint(actor,proof,lat,lon),city_name,district,address_label);
  return jsonb_build_object('resolutionId',proof,'placeId',place);
end $$;

-- Never copy a label from the mobile request. Reuse a previously verified
-- stop only for the same proof, place and coordinates, even after expiry.
create or replace function private.update_drafts(actor uuid,op text,body jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
  d private.drafts;
  p jsonb;
  verified jsonb;
  prior jsonb;
  place private.places;
  coords jsonb := '[]';
  files uuid[] := '{}';
  item uuid;
  lat double precision;
  lon double precision;
  n integer;
begin
  d:=private.lock_draft(actor,(body->>'id')::uuid,(body->>'version')::int);
  if op='drafts.remove' then
    delete from private.turns where draft_id=d.id;
    update private.drafts set stage='DELETED',facts='{"services":[]}',missing='[]',points='[]',attachments='{}',
      updated_at=now(),version=version+1 where id=d.id;
    if d.stage<>'PUBLISHED' then
      foreach item in array d.attachments loop perform private.retire_media(item); end loop;
    end if;
  elsif d.stage='PUBLISHED' then
    perform private.fail('ALREADY_PUBLISHED');
  elsif op='drafts.points' then
    if jsonb_typeof(body->'points') is distinct from 'array' then perform private.fail('LOCATION_REQUIRED'); end if;
    n:=jsonb_array_length(body->'points');
    if n not between 1 and 12 or not exists (
      select from jsonb_array_elements(d.facts->'services') s where s->'modes'?'ON_SITE'
    ) or (d.kind='NEED' and n<>coalesce(jsonb_array_length(d.facts->'locations'),0))
      then perform private.fail('LOCATION_REQUIRED'); end if;
    for p in select * from jsonb_array_elements(body->'points') loop
      select * into place from private.places where id=p->>'placeId' and market=d.market;
      if not found then perform private.fail('LOCATION_REQUIRED'); end if;
      lat:=(p->>'latitude')::double precision;
      lon:=(p->>'longitude')::double precision;
      if lat is null or lon is null or lat not between -90 and 90 or lon not between -180 and 180
        or p->'confirmed' is distinct from 'true'::jsonb or length(p->>'note')>250
        or not extensions.st_dwithin(
          extensions.st_setsrid(extensions.st_makepoint(lon,lat),4326)::extensions.geography,
          extensions.st_setsrid(extensions.st_makepoint(place.longitude,place.latitude),4326)::extensions.geography,75000)
        then perform private.fail('INVALID_LOCATION'); end if;
      verified:='{}';
      if p->>'resolutionId' is not null then
        if d.kind<>'NEED' then perform private.fail('INVALID_LOCATION'); end if;
        -- Re-submitting a saved pin while editing an unrelated stop or note
        -- does not depend on the lifetime of the short-lived receipt.
        select oldpin into prior from jsonb_array_elements(d.points||d.point_hints) oldpin
          where oldpin->>'resolutionId'=p->>'resolutionId' and oldpin->>'placeId'=place.id
          and (oldpin->>'latitude')::float8=lat and (oldpin->>'longitude')::float8=lon limit 1;
        if found then
          verified:=prior-array['placeId','latitude','longitude','note','confirmed'];
        else
          select jsonb_build_object('resolutionId',g.id,'territoryId',g.territory_id,'city',g.city,'area',g.area)
            || case when g.private_label is not null then jsonb_build_object('privateLabel',g.private_label)
                    else '{}'::jsonb end
            into verified from private.geo_proofs g where g.id=(p->>'resolutionId')::uuid and g.owner_id=actor
            and g.place_id=place.id and g.pin_hash=private.geo_fingerprint(actor,g.id,lat,lon)
            and g.expires_at>clock_timestamp();
          if not found then perform private.fail('INVALID_LOCATION'); end if;
        end if;
      end if;
      coords:=coords||jsonb_build_array(verified||jsonb_build_object('placeId',place.id,'latitude',lat,'longitude',lon,
        'note',nullif(private.clean_line(p->>'note'),''),'confirmed',true));
    end loop;
    update private.drafts set points=coords,version=version+1,updated_at=now() where id=d.id;
    -- Once a labelled stop is confirmed, its only draft copy belongs to
    -- the versioned draft. Retries use the saved pin or its retained hint.
    delete from private.geo_proofs g where g.owner_id=actor and g.private_label is not null
      and g.id in (select (stop->>'resolutionId')::uuid from jsonb_array_elements(coords) stop);
  elsif op='drafts.photos' and d.kind='NEED' then
    if jsonb_typeof(body->'mediaIds') is distinct from 'array' or jsonb_array_length(body->'mediaIds')>6
      then perform private.fail('INVALID_MEDIA'); end if;
    for item in select value::uuid from jsonb_array_elements_text(body->'mediaIds') loop
      if item is null or item=any(files) then perform private.fail('INVALID_MEDIA'); end if;
      if not item=any(d.attachments) then
        perform private.attach_media(actor,item,'TASK_PHOTO');
      end if;
      files:=array_append(files,item);
    end loop;
    update private.drafts set attachments=files,version=version+1,updated_at=now() where id=d.id;
    foreach item in array d.attachments loop
      if not item=any(files) then perform private.retire_media(item); end if;
    end loop;
  else perform private.fail('UNKNOWN_OPERATION');
  end if;
  return jsonb_build_object('id',d.id,'version',d.version+1);
end $$;

-- Closing takes the exclusive account guard before this status transition.
-- Discard unconfirmed suggestions, including for an abandoned draft.
-- Existing draft deletion and the exact-pin erasure / dispute rules apply
-- to confirmed addresses because they live in those same records.
create function private.clear_geo_proofs() returns trigger
language plpgsql set search_path = '' as $$
begin
  delete from private.geo_proofs where owner_id=new.id;
  return new;
end $$;
revoke all on function private.clear_geo_proofs() from public,anon,authenticated,service_role;
create trigger clear_geo_proofs after update of status on private.accounts
  for each row when (new.status in ('CLOSING','REMOVED') and old.status is distinct from new.status)
  execute function private.clear_geo_proofs();

create or replace function private.bind_locality() returns trigger
language plpgsql set search_path = '' as $$
declare p jsonb;
begin
  select d.points->(new.position::integer-1) into p from private.jobs j
    join private.drafts d on d.id=j.draft_id and d.owner_id=j.owner_id
    where j.id=new.job_id and d.kind='NEED' and d.stage='READY';
  if p->>'resolutionId' is not null then
    if p->>'placeId' is distinct from new.place_id or not extensions.st_dwithin(
       private.geo((p->>'latitude')::float8,(p->>'longitude')::float8),new.exact_point,0.01)
       then perform private.fail('INVALID_LOCATION'); end if;
    new.territory_id:=p->>'territoryId';
    new.locality:=p->>'city';
    new.area:=p->>'area';
    new.private_label:=p->>'privateLabel';
  end if;
  return new;
end $$;

-- Public results must not even disclose whether a private label exists.
create or replace function private.job_locations(jid uuid,allow_exact boolean default false) returns jsonb
language sql stable set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('placeId',p.place_id,'name',coalesce(p.locality,c.name))
    || case when p.locality is not null then jsonb_build_object('city',p.locality,'area',p.area)
         else '{}'::jsonb end
    || case when allow_exact then private.geo_json(p.exact_point)||jsonb_build_object('note',p.note)
         || case when p.private_label is not null then jsonb_build_object('privateLabel',p.private_label)
                 else '{}'::jsonb end
       else private.geo_json(private.approximate(p.exact_point)) end order by p.position),'[]'::jsonb)
  from private.job_points p join private.places c on c.id=p.place_id where p.job_id=jid
$$;

-- A published stop still belongs to its author after removal of the
-- conversation. Do not include addresses from somebody else's agreement.
create or replace function private.own_records(actor uuid) returns table(kind text,data jsonb)
language sql stable set search_path = '' as $$
  select r.kind,r.data from private.records_before_territories($1) r where r.kind<>'TASK_POINT'
  union all
  select 'TASK_POINT',jsonb_build_object('taskId',p.job_id,'position',p.position,'placeId',p.place_id,
    'point',private.geo_json(p.exact_point),'note',p.note)
    || case when p.private_label is not null then jsonb_build_object('privateLabel',p.private_label)
            else '{}'::jsonb end
    from private.job_points p join private.jobs j on j.id=p.job_id where j.owner_id=$1
  union all
  select 'WORK_TERRITORY',jsonb_build_object('position',w.position,'id',t.id,'market',t.market,
    'kind',t.kind,'name',t.name)
    from private.work_territories w join private.territories t on t.id=w.territory_id where w.user_id=$1
$$;
