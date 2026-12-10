CREATE OR REPLACE FUNCTION public.rpc_submit_classified_preselection_qa(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a uuid:=auth.uid();c private.qa_ai_commands;h text;src jsonb;result jsonb;
begin
 if a is null or a is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 h:=private.qa_ai_input_hash(p_type,p_need_id,p_need_revision,p_question_id,encode(extensions.digest(convert_to(btrim(coalesce(p_text,'')),'UTF8'),'sha256'),'hex'));
 perform private.closure_assert_open(a);perform pg_advisory_xact_lock(hashtextextended('v5-qa:'||a::text||':'||p_client_request_id::text,0));
 -- Retained direct writer takes this before its Need/question locks.
 perform pg_advisory_xact_lock(hashtextextended(a::text||E'\n'||p_client_request_id::text,case when p_type='ASK' then 4412 else 4413 end));
 select * into c from private.qa_ai_commands where account_id=a and client_request_id=p_client_request_id for update;
 if not found or c.request_hash<>h then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
 if c.state='COMMITTED' then return private.qa_ai_status(a,p_need_id,p_client_request_id);end if;
 if c.state<>'READY' then return private.qa_ai_status(a,p_need_id,p_client_request_id);end if;
 perform private.qa_ai_assert_actor(a,c.need_id,c.need_revision,c.question_id,c.command_type);
 src:=private.qa_ai_source(c.need_id,c.need_revision,c.question_id);
 if src->>'sourceHash' is distinct from c.source_hash then update private.qa_ai_commands set state='STALE',updated_at=clock_timestamp() where id=c.id;
  return private.qa_ai_status(a,p_need_id,p_client_request_id);end if;
 -- Canonical RPC repeats all gates and emits its event in this transaction.
 begin
  if c.command_type='ASK' then result:=public.rpc_ru4b_ask_preselection_question(c.need_id,c.need_revision,p_text,p_client_request_id);
  else result:=public.rpc_ru4b_answer_preselection_question(c.question_id,p_text,p_client_request_id);end if;
 exception when others then
  if sqlerrm not in('QA_QUESTION_TOO_LONG','QA_ANSWER_TOO_LONG','QA_ACCOUNT_DAILY_LIMIT','QA_TASK_DAILY_LIMIT','QA_ASK_COOLDOWN','QA_DUPLICATE_QUESTION',
   'STALE_NEED_REVISION','QUESTION_STALE_AFTER_NEED_REVISION','QUESTION_NOT_ANSWERABLE','NEED_NOT_PUBLIC','INTERACTION_BLOCKED','ACTIVE_WORKER_REQUIRED') then raise;end if;
  update private.qa_ai_commands set state='REJECTED',safe_reason_codes=array[sqlerrm],updated_at=clock_timestamp() where id=c.id;
  return private.qa_ai_status(a,p_need_id,p_client_request_id);
 end;
 update private.qa_ai_commands set state='COMMITTED',receipt=result,updated_at=clock_timestamp() where id=c.id;
 return private.qa_ai_status(a,p_need_id,p_client_request_id);
end $function$
