CREATE OR REPLACE FUNCTION private.ru4b_normalized_question_v5(p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
 select lower(btrim(regexp_replace(p_text,'[[:space:]]+',' ','g')))
$function$
