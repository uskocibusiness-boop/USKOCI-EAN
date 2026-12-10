CREATE OR REPLACE FUNCTION public.rpc_cancel_worker_ai_turn(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); s private.worker_ai_sessions; t private.worker_ai_turns;
begin
 if u is null or p_expected_user_id is distinct from u then raise exception 'AUTH_REQUIRED' using errcode='42501';end if;
 if p_conversation_id is null or p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023';end if;
 perform private.closure_assert_open(u);
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||u::text||p_client_request_id::text,0));
 select * into s from private.worker_ai_sessions where account_id=u and conversation_id=p_conversation_id for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and account_id=u and purpose='PROFILE' and status='OPEN' for update;
 if not found then return private.worker_ai_turn_recovery_v5(u,p_conversation_id,p_client_request_id);end if;
 select * into t from private.worker_ai_turns where account_id=u and client_request_id=p_client_request_id for update;
 if found then
  if t.conversation_id is distinct from p_conversation_id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409';end if;
  if t.state='PROCESSING' and t.cancelled_at is null then
   update private.worker_ai_turns set state='FAILED',cancelled_at=clock_timestamp() where turn_id=t.turn_id;
  end if;
 else
  -- Absent is only a read observation. The tombstone fences an HTTP claim still
  -- in flight and stores no message; the same opaque key can never be reused.
  insert into private.worker_ai_turns(account_id,conversation_id,client_request_id,body_hash,source_revision,state,lease_expires_at,cancelled_at)
  values(u,p_conversation_id,p_client_request_id,repeat('0',64),s.revision,'FAILED',clock_timestamp(),clock_timestamp());
 end if;
 return private.worker_ai_turn_recovery_v5(u,p_conversation_id,p_client_request_id);
end $function$
