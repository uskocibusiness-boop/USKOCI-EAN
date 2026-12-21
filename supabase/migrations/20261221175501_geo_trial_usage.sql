-- A trial user can keep testing after a long session with frequent point
-- corrections. No account allow-list or change to the provider allowance.
-- Existing daily buckets remain subject to normal retention.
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
    if not exists(select from private.markets m where m.id=member.market and m.state='TRIAL') then
      perform private.throttle(actor,'geo.day',100,86400);
    end if;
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
