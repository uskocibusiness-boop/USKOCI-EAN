CREATE OR REPLACE FUNCTION private.location_text_valid(value jsonb, max_length integer)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_typeof(value)='string' and length(btrim(value#>>'{}')) between 1 and max_length
    and not (value#>>'{}' ~ '[[:cntrl:]]');
$function$
