CREATE OR REPLACE FUNCTION private.identity_admitted(p_account uuid)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select false;
$function$
