CREATE OR REPLACE FUNCTION private.qa_ai_input_hash(t text, n uuid, r integer, q uuid, h text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(jsonb_build_object('type',t,'needId',n,'revision',r,'questionId',q,'textSha256',h)::text,'UTF8'),'sha256'),'hex');
$function$
