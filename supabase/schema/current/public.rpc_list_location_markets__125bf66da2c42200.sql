CREATE OR REPLACE FUNCTION public.rpc_list_location_markets()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('countryCode',country_code,'productStatus',product_status,
    'defaultCurrencyCode',default_currency_code,'defaultLanguageTag',default_language_tag,'defaultTimezone',default_timezone)
    order by country_code),'[]'::jsonb) from private.location_market_configs);
end;
$function$
