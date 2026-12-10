CREATE OR REPLACE FUNCTION private.support_operator_key_v5()
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select hashtextextended('uskoci:support:operator',10143) $function$
