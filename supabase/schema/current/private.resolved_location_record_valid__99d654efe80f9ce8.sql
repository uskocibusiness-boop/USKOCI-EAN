CREATE OR REPLACE FUNCTION private.resolved_location_record_valid(record jsonb, country text, geo jsonb, address text, owner uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare wanted jsonb;
begin
  if record is null then return true; end if;
  if jsonb_typeof(record) is distinct from 'object' or octet_length(record::text)>65536
    or record-ARRAY['value','confirmedByAccountId','confirmedAt']<>'{}'::jsonb
    or not(record ?& ARRAY['value','confirmedByAccountId','confirmedAt'])
    or jsonb_typeof(record->'confirmedByAccountId') is distinct from 'string'
    or record->>'confirmedByAccountId' is distinct from owner::text
    or jsonb_typeof(record->'confirmedAt') is distinct from 'string' then return false; end if;
  if (record->>'confirmedAt')::timestamptz>statement_timestamp() then return false; end if;
  wanted:=private.normalize_resolved_location(record->'value',country,geo,address);
  return wanted is not null and wanted=record->'value';
exception when data_exception then return false;
end;
$function$
