CREATE OR REPLACE FUNCTION public.rpc_ai_claim_need_location_turn_v1_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text, p_location_context jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if p_location_context is null then raise exception 'LOCATION_CONTEXT_INVALID' using errcode='PT409';end if;
 return private.ai_claim_need_turn_context_v1(p_account_id,p_conversation_id,p_client_request_id,p_user_message,p_location_context);
end $function$
