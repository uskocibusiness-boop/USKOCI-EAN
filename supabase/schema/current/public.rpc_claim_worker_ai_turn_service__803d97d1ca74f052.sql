CREATE OR REPLACE FUNCTION public.rpc_claim_worker_ai_turn_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; t private.worker_ai_turns; hash text; message_id uuid;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 if p_client_request_id is null or p_text is null or length(btrim(p_text)) not between 1 and 4000
 then raise exception 'WORKER_AI_INPUT_INVALID' using errcode='22023'; end if;
 hash:=encode(extensions.digest(p_text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||p_account_id::text||p_client_request_id::text,0));
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=p_account_id for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into t from private.worker_ai_turns where account_id=p_account_id and client_request_id=p_client_request_id;
 if found then
  if t.conversation_id<>p_conversation_id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
  if t.cancelled_at is not null then return jsonb_build_object('acquired',false,'turn',private.worker_ai_turn_document(t.turn_id));end if;
  if t.body_hash<>hash then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('acquired',false,'turn',private.worker_ai_turn_document(t.turn_id));
 end if;
 -- AI-7 (owner, 06.12.2026): one refused request does not lock JA MOGU. The refused turn kept the candidate; the next message is
 -- screened again from CLARIFY. REVIEW still waits.
 if s.safety='BLOCK' then
  update private.worker_ai_sessions set safety='CLARIFY' where conversation_id=p_conversation_id and account_id=p_account_id;
  s.safety:='CLARIFY';
 end if;
 perform public.rpc_read_worker_ai_context_service(p_account_id,p_conversation_id);
 perform 1 from public.ai_conversations where id=p_conversation_id for update;
 if exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING')
 then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if (select count(*) from private.worker_ai_turns where account_id=p_account_id and created_at>clock_timestamp()-interval '1 minute')>=6
 then raise exception 'WORKER_AI_RATE_LIMITED' using errcode='55000'; end if;
 insert into private.worker_ai_turns(account_id,conversation_id,client_request_id,body_hash,source_revision,state,lease_expires_at)
 values(p_account_id,p_conversation_id,p_client_request_id,hash,s.revision,'PROCESSING',clock_timestamp()+interval '60 seconds') returning * into t;
 insert into public.ai_messages(account_id,conversation_id,role,body) values(p_account_id,p_conversation_id,'USER',p_text) returning id into message_id;
 update private.worker_ai_turns set user_message_id=message_id where turn_id=t.turn_id;
 return jsonb_build_object('acquired',true,'turn',private.worker_ai_turn_document(t.turn_id));
end $function$
