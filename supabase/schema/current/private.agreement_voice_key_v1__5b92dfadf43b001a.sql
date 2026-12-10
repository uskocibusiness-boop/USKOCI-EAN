CREATE OR REPLACE FUNCTION private.agreement_voice_key_v1(a uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
  select hashtextextended('uskoci:agreement-voice:' || a::text, 1);$function$
