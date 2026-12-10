CREATE OR REPLACE FUNCTION public.rpc_fail_worker_ai_turn_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare t private.worker_ai_turns;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into t from private.worker_ai_turns where account_id=p_account_id and conversation_id=p_conversation_id and client_request_id=p_client_request_id for update;
 if not found or t.attempt_id is distinct from p_attempt_id then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 if t.state='PROCESSING' and t.lease_expires_at>=clock_timestamp() then update private.worker_ai_turns set state='FAILED' where turn_id=t.turn_id; end if;
 return private.worker_ai_turn_document(t.turn_id);
end $function$
