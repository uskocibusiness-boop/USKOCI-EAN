CREATE OR REPLACE FUNCTION public.rpc_ai_complete_need_turn_v2_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN private.ai_complete_need_turn_v2_core(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id,
  p_user_message,p_assistant_message,p_safety,p_proposals,true);
END;
$function$
