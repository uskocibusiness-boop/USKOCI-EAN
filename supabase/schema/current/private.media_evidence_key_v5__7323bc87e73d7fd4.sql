CREATE OR REPLACE FUNCTION private.media_evidence_key_v5(a uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$ select hashtextextended('uskoci:media-evidence:'||a::text,10139) $function$
