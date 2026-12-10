CREATE OR REPLACE FUNCTION public.rpc_dispatch_worker_ai_turn_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; t private.worker_ai_turns; parent_open boolean;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_assert_open(p_account_id);
 if p_client_request_id is null or p_attempt_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||p_account_id::text||p_client_request_id::text,0));
 select * into s from private.worker_ai_sessions where account_id=p_account_id and conversation_id=p_conversation_id for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and account_id=p_account_id and purpose='PROFILE' and status='OPEN' for update;parent_open:=found;
 select * into t from private.worker_ai_turns where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or t.conversation_id is distinct from p_conversation_id or t.attempt_id is distinct from p_attempt_id then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 if t.state<>'PROCESSING' or t.provider_dispatched or t.cancelled_at is not null or t.lease_expires_at<=clock_timestamp()
 or t.source_revision<>s.revision or not parent_open or s.safety not in('ALLOW','CLARIFY') or s.base_hash is distinct from private.worker_ai_source_hash(p_account_id)
 then return jsonb_build_object('dispatched',false,'turn',private.worker_ai_turn_document(t.turn_id));end if;
 update private.worker_ai_turns set provider_dispatched=true where turn_id=t.turn_id;
 return jsonb_build_object('dispatched',true,'turn',private.worker_ai_turn_document(t.turn_id));
end $function$
