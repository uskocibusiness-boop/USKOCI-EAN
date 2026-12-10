CREATE OR REPLACE FUNCTION public.rpc_ai_read_need_location_turn_v1_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select private.ai_location_turn_document(p_account_id,p_conversation_id,p_client_request_id);
$function$
