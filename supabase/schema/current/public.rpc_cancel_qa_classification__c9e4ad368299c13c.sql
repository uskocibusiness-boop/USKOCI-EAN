CREATE OR REPLACE FUNCTION public.rpc_cancel_qa_classification(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text_sha256 text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a uuid:=auth.uid();c private.qa_ai_commands;input_hash text;context_value jsonb;prior jsonb;prior_receipt jsonb;
begin
 if a is null or a is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_need_id is null or p_client_request_id is null or p_need_revision is null or p_need_revision<1 or p_type is null or p_type not in('ASK','ANSWER')
 or (p_type='ASK')<>(p_question_id is null) or p_text_sha256 is null or p_text_sha256 !~ '^[a-f0-9]{64}$' then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_assert_open(a);perform pg_advisory_xact_lock(hashtextextended('v5-qa:'||a::text||':'||p_client_request_id::text,0));
 input_hash:=private.qa_ai_input_hash(p_type,p_need_id,p_need_revision,p_question_id,p_text_sha256);
 -- Match the retained canonical command lock as well. If a direct RU4B writer
 -- already won, return its immutable receipt instead of claiming cancellation.
 perform pg_advisory_xact_lock(hashtextextended(a::text||E'\n'||p_client_request_id::text,case when p_type='ASK' then 4412 else 4413 end));
 prior:=public.rpc_read_preselection_qa_command(a,p_need_id,p_client_request_id);
 if prior->'found'='true'::jsonb then
  if prior#>>'{command,type}'<>p_type or prior#>>'{command,textSha256}'<>p_text_sha256
   or(prior#>>'{command,needRevision}')::integer<>p_need_revision
   or(p_type='ANSWER' and prior#>>'{command,receipt,questionId}'<>p_question_id::text) then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
  prior_receipt:=prior#>'{command,receipt}';
 end if;
 select * into c from private.qa_ai_commands where account_id=a and client_request_id=p_client_request_id for update;
 if found then
  if c.request_hash<>input_hash then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
  if c.state='COMMITTED' then return private.qa_ai_status(a,p_need_id,p_client_request_id);
  elsif prior_receipt is not null then update private.qa_ai_commands set state='COMMITTED',receipt=prior_receipt,updated_at=clock_timestamp() where id=c.id;
  elsif c.state in('PROCESSING','READY') then update private.qa_ai_commands set state='CANCELLED',updated_at=clock_timestamp() where id=c.id;end if;
 else
  if prior_receipt is null then
  context_value:=public.rpc_read_preselection_qa_context(a,p_need_id);
  if p_type='ASK' and(context_value->>'mode'<>'PUBLIC' or context_value->'activeWorker'<>'true'::jsonb)
   or p_type='ANSWER' and(context_value->>'mode'<>'OWNER' or not exists(select 1 from private.preselection_qa_questions where id=p_question_id and need_id=p_need_id))
   then raise exception 'QA_INPUT_INVALID' using errcode='42501';end if;end if;
  insert into private.qa_ai_commands(account_id,client_request_id,command_type,need_id,need_revision,question_id,text_sha256,request_hash,state)
  values(a,p_client_request_id,p_type,p_need_id,p_need_revision,p_question_id,p_text_sha256,input_hash,'CANCELLED');
  if prior_receipt is not null then update private.qa_ai_commands set state='COMMITTED',receipt=prior_receipt where account_id=a and client_request_id=p_client_request_id;end if;
 end if;
 return private.qa_ai_status(a,p_need_id,p_client_request_id);
end $function$
