-- A manual pin may belong to a named settlement rather than its map
-- anchor. The client can select a public register ID, never the displayed
-- name, an arbitrary territory or a street. No extra geocoder call.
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
      if p->>'manualTerritoryId' is not null then
        if d.kind<>'NEED' or d.market<>'RS' or p->>'resolutionId' is not null
          or jsonb_typeof(p->'manualTerritoryId') is distinct from 'string'
          then perform private.fail('INVALID_LOCATION'); end if;
        -- An urban place and its villages share a municipality. In
        -- Belgrade the municipality itself is the map anchor.
        select jsonb_build_object('territoryId',s.id,'manualTerritoryId',s.id,
            'city',regexp_replace(m.name,' [(]područje[)]$',''),
            'area',regexp_replace(s.name,' [(][^()]+[)]$','')) into verified
        from private.territories s
        join private.territories m on m.id=s.parent_id and m.market=s.market and m.kind='MUNICIPALITY'
        join private.territories a on a.id=place.id and a.market=s.market
        where s.id=p->>'manualTerritoryId' and s.market=d.market and s.kind='PLACE'
          and s.id ~ '^rs:n:[0-9]{6}$'
          and (a.id=m.id or (a.kind='PLACE' and a.parent_id=m.id));
        if not found then perform private.fail('INVALID_LOCATION'); end if;
      elsif p->>'resolutionId' is not null then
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

create or replace function private.bind_locality() returns trigger
language plpgsql set search_path = '' as $$
declare p jsonb;
begin
  select d.points->(new.position::integer-1) into p from private.jobs j
    join private.drafts d on d.id=j.draft_id and d.owner_id=j.owner_id
    where j.id=new.job_id and d.kind='NEED' and d.stage='READY';
  if p->>'resolutionId' is not null or p->>'manualTerritoryId' is not null then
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
