CREATE OR REPLACE FUNCTION private.review_tag_catalog()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select array['AS_AGREED','CAREFUL','CLEAR_COMMUNICATION','ON_TIME','RELIABLE','RESPECTFUL']::text[]; $function$
