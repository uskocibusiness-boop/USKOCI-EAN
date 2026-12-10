CREATE OR REPLACE FUNCTION public.rpc_ai_claim_need_turn_v2_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select private.ai_claim_need_turn_context_v1(p_account_id,p_conversation_id,p_client_request_id,p_user_message,null);
$function$
