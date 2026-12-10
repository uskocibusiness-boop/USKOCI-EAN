CREATE OR REPLACE FUNCTION private.closure_account_key(a uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$ select hashtextextended('uskoci:account-closure:'||a::text,10121); $function$
