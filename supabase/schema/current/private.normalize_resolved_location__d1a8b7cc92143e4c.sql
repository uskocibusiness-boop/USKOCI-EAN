CREATE OR REPLACE FUNCTION private.normalize_resolved_location(value jsonb, country text, geo jsonb, address text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare item jsonb; origin jsonb; slot text; idx integer; seen text[]:='{}'; result jsonb:='[]'; clean jsonb;
  lat numeric; lng numeric; k text; detail jsonb; binding jsonb; expected jsonb; slots integer;
begin
  if value is null or value='null'::jsonb then return null; end if;
  if jsonb_typeof(value) is distinct from 'object' or octet_length(value::text)>65536
    or value-ARRAY['version','binding','points']<>'{}'::jsonb or not(value ?& ARRAY['version','binding','points'])
    or value->'version'<>'1'::jsonb then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  geo:=private.normalize_task_geography(geo);
  if country is null or country !~ '^[A-Z]{2}$' or geo->>'mode'='REMOTE' then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  binding:=value->'binding';
  if jsonb_typeof(binding) is distinct from 'object' or binding-ARRAY['taskCountryCode','geography','exactAddress']<>'{}'::jsonb
    or not(binding ?& ARRAY['taskCountryCode','geography','exactAddress'])
    or jsonb_typeof(binding->'taskCountryCode') is distinct from 'string'
    or (binding->'exactAddress'<>'null'::jsonb and private.location_private_text_valid(binding->'exactAddress',1000) is distinct from true) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  expected:=jsonb_build_object('taskCountryCode',country,'geography',geo,'exactAddress',nullif(btrim(address),''));
  binding:=jsonb_build_object('taskCountryCode',upper(btrim(binding->>'taskCountryCode')),
    'geography',private.normalize_task_geography(binding->'geography'),'exactAddress',nullif(btrim(binding->>'exactAddress'),''));
  if binding is distinct from expected then raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  slots:=(case when geo ? 'start' then 1 else 0 end)+(case when geo ? 'end' then 1 else 0 end)
    +(case when geo ? 'serviceArea' then 1 else 0 end)+coalesce(jsonb_array_length(geo->'waypoints'),0);
  if jsonb_typeof(value->'points') is distinct from 'array' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  if jsonb_array_length(value->'points')<1 or jsonb_array_length(value->'points')>slots or slots>22 then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  for item in select v from jsonb_array_elements(value->'points') v loop
    if jsonb_typeof(item) is distinct from 'object' or item-ARRAY['slot','latitudeE6','longitudeE6','origin','address','accessNotes']<>'{}'::jsonb
      or not(item ?& ARRAY['slot','latitudeE6','longitudeE6','origin']) or jsonb_typeof(item->'slot') is distinct from 'string' then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    slot:=item->>'slot';
    if slot=any(seen) then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    seen:=array_append(seen,slot);
    if slot in ('start','end','serviceArea') then
      if not(geo ? slot) then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    elsif slot ~ '^waypoints/(0|[1-9][0-9]?)$' then
      idx:=split_part(slot,'/',2)::integer;
      if idx>19 or idx>=coalesce(jsonb_array_length(geo->'waypoints'),0) then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    else raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    if jsonb_typeof(item->'latitudeE6') is distinct from 'number' or jsonb_typeof(item->'longitudeE6') is distinct from 'number' then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    lat:=(item->>'latitudeE6')::numeric;lng:=(item->>'longitudeE6')::numeric;
    if lat<>trunc(lat) or lng<>trunc(lng) or abs(lat)>90000000 or abs(lng)>180000000 then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    origin:=item->'origin';
    if jsonb_typeof(origin) is distinct from 'object' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    if origin->>'kind'='MANUAL_PIN' then
      if origin<>jsonb_build_object('kind','MANUAL_PIN') then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    elsif origin->>'kind'='PROVIDER_CANDIDATE' then
      if origin-ARRAY['kind','providerHint','candidateHint']<>'{}'::jsonb or not(origin ?& ARRAY['kind','providerHint','candidateHint'])
        or jsonb_typeof(origin->'providerHint') is distinct from 'string' or btrim(origin->>'providerHint') !~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$'
        or (origin->'candidateHint'<>'null'::jsonb and private.location_text_valid(origin->'candidateHint',160) is distinct from true) then
        raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
      origin:=jsonb_build_object('kind','PROVIDER_CANDIDATE','providerHint',btrim(origin->>'providerHint'),'candidateHint',case when origin->'candidateHint'='null'::jsonb then null else btrim(origin->>'candidateHint') end);
    else raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    clean:=jsonb_build_object('slot',slot,'latitudeE6',lat::integer,'longitudeE6',lng::integer,'origin',origin);
    foreach k in array ARRAY['address','accessNotes'] loop
      detail:=item->k;
      if detail is not null and detail<>'null'::jsonb then
        if private.location_private_text_valid(detail,case k when 'address' then 1000 else 2000 end) is distinct from true then
          raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
        clean:=clean||jsonb_build_object(k,btrim(detail#>>'{}'));
      end if;
    end loop;
    result:=result||jsonb_build_array(clean);
  end loop;
  select jsonb_agg(v order by case v->>'slot' when 'start' then 0 when 'end' then 21 when 'serviceArea' then 22 else 1+split_part(v->>'slot','/',2)::integer end)
    into result from jsonb_array_elements(result) v;
  result:=jsonb_build_object('version',1,'binding',expected,'points',result);
  if octet_length(result::text)>65536 then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  return result;
end;
$function$
