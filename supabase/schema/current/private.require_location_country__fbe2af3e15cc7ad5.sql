CREATE OR REPLACE FUNCTION private.require_location_country(value jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare country text;
begin
  if value is null or value='null'::jsonb then raise exception 'LOCATION_COUNTRY_REQUIRED' using errcode='22023'; end if;
  if jsonb_typeof(value) is distinct from 'string' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  country:=btrim(value#>>'{}');
  if country !~ '^[A-Za-z]{2}$' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  country:=upper(country);
  if not exists(select 1 from private.location_market_configs where country_code=country and product_status in ('BUILDING','LIVE')) then
    raise exception 'LOCATION_COUNTRY_UNAVAILABLE' using errcode='55000';
  end if;
  return country;
end;
$function$
