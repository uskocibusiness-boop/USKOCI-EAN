CREATE OR REPLACE FUNCTION private.normalize_task_geography(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare mode text; a jsonb; b jsonb; area jsonb; points jsonb:='[]'; item jsonb; result jsonb;
begin
  if jsonb_typeof(value) is distinct from 'object' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  if value-ARRAY['mode','start','end','waypoints','serviceArea','acceptsRemote']<>'{}'::jsonb
    or jsonb_typeof(value->'mode') is distinct from 'string' then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  mode:=value->>'mode';
  if mode not in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED','REMOTE') then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  if value?'acceptsRemote' and (jsonb_typeof(value->'acceptsRemote') is distinct from 'boolean'
    or (value->'acceptsRemote'='true'::jsonb and mode not in ('STATIONARY','AREA_BASED'))) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  a:=private.normalize_location_point(value->'start');
  b:=private.normalize_location_point(value->'end');
  area:=private.normalize_location_point(value->'serviceArea');
  if value->'waypoints' is not null and value->'waypoints'<>'null'::jsonb then
    if jsonb_typeof(value->'waypoints') is distinct from 'array' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    if jsonb_array_length(value->'waypoints')>20 then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    for item in select x from jsonb_array_elements(value->'waypoints') x loop
      item:=private.normalize_location_point(item);
      if item is null then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
      points:=points||jsonb_build_array(item);
    end loop;
  end if;
  if (mode='REMOTE' and (a is not null or b is not null or area is not null or points<>'[]'::jsonb))
    or (mode='STATIONARY' and (a is null or b is not null or area is not null or points<>'[]'::jsonb))
    or (mode='POINT_TO_POINT' and (a is null or b is null or area is not null or points<>'[]'::jsonb))
    or (mode='MULTI_STOP' and (a is null or area is not null or (b is null and points='[]'::jsonb)))
    or (mode='AREA_BASED' and (b is not null or points<>'[]'::jsonb or (a is null and area is null))) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  result:=jsonb_build_object('mode',mode);
  if a is not null then result:=result||jsonb_build_object('start',a); end if;
  if b is not null then result:=result||jsonb_build_object('end',b); end if;
  if area is not null then result:=result||jsonb_build_object('serviceArea',area); end if;
  if points<>'[]'::jsonb then result:=result||jsonb_build_object('waypoints',points); end if;
  if value?'acceptsRemote' then result:=result||jsonb_build_object('acceptsRemote',value->'acceptsRemote'); end if;
  return result;
end;
$function$
