CREATE OR REPLACE FUNCTION private.agreement_photo_key_v5(a uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
 select hashtextextended('uskoci:agreement-photo:'||a::text,144);$function$
