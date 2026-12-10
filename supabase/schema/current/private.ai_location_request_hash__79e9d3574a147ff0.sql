CREATE OR REPLACE FUNCTION private.ai_location_request_hash(cid uuid, body text, ctx jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(case when ctx is null
 then jsonb_build_object('conversationId',cid,'text',btrim(body))
 else jsonb_build_object('conversationId',cid,'text',btrim(body),'mode','locationReply','locationContext',ctx) end::text,'UTF8'),'sha256'),'hex');
$function$
