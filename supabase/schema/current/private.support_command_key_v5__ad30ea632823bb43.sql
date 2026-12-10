CREATE OR REPLACE FUNCTION private.support_command_key_v5(a uuid, k uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$ select hashtextextended('uskoci:support:command:'||a::text||':'||k::text,10143) $function$
