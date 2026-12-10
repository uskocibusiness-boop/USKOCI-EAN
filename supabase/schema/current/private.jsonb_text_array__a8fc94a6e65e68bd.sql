CREATE OR REPLACE FUNCTION private.jsonb_text_array(p_value jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select coalesce(array_agg(x.value), '{}'::text[])
    from jsonb_array_elements_text(coalesce(p_value, '[]'::jsonb)) as x(value)
$function$
