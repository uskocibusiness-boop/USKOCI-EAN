CREATE OR REPLACE FUNCTION private.normalize_need_location(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare geo jsonb; address jsonb; notes jsonb; country text;
begin
  if jsonb_typeof(value) is distinct from 'object' or octet_length(value::text)>65536 then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  if value-ARRAY['taskCountryCode','geography','exactAddress','accessNotes','resolvedLocation']<>'{}'::jsonb
    or not (value ?& ARRAY['taskCountryCode','geography','exactAddress','accessNotes']) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  country:=private.require_location_country(value->'taskCountryCode');
  geo:=private.normalize_task_geography(value->'geography');
  address:=value->'exactAddress';notes:=value->'accessNotes';
  if (address<>'null'::jsonb and private.location_private_text_valid(address,1000) is distinct from true)
    or (notes<>'null'::jsonb and private.location_private_text_valid(notes,2000) is distinct from true)
    or (geo->>'mode'='REMOTE' and (address<>'null'::jsonb or notes<>'null'::jsonb)) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  return jsonb_build_object('taskCountryCode',country,'geography',geo,'exactAddress',case when address='null'::jsonb then null else btrim(address#>>'{}') end,
    'accessNotes',case when notes='null'::jsonb then null else btrim(notes#>>'{}') end,
    'resolvedLocation',private.normalize_resolved_location(value->'resolvedLocation',country,geo,case when address='null'::jsonb then null else btrim(address#>>'{}') end));
end;
$function$
