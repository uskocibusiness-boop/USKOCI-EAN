CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_input_digest_v1(p_writer text, p_arguments jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT encode(extensions.digest(jsonb_build_object('writer',p_writer,'arguments',
  p_arguments-array['p_account_id','p_conversation_id','p_client_request_id','p_attempt_id'])::text,'sha256'),'hex');
$function$
