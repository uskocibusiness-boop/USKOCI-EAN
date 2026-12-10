CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai_turn_recovery(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null or p_expected_user_id is distinct from auth.uid() then raise exception 'AUTH_REQUIRED' using errcode='42501';end if;
 if p_conversation_id is null or p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023';end if;
 return private.worker_ai_turn_recovery_v5(auth.uid(),p_conversation_id,p_client_request_id);
end $function$
