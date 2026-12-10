CREATE OR REPLACE FUNCTION public.rpc_claim_qa_classification_service(p_account_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.qa_ai_commands;src jsonb;h text;input_hash text;subject text;checked jsonb;
begin
 if p_account_id is null or p_need_id is null or p_client_request_id is null or p_need_revision is null or p_need_revision<1
 or p_type not in('ASK','ANSWER') or p_type is null or (p_type='ASK')<>(p_question_id is null) then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 h:=encode(extensions.digest(convert_to(btrim(coalesce(p_text,'')),'UTF8'),'sha256'),'hex');input_hash:=private.qa_ai_input_hash(p_type,p_need_id,p_need_revision,p_question_id,h);
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('v5-qa:'||p_account_id::text||':'||p_client_request_id::text,0));
 select * into c from private.qa_ai_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if found then
  if c.request_hash<>input_hash then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
  return jsonb_build_object('status',private.qa_ai_status(p_account_id,p_need_id,p_client_request_id),'claim',null);
 end if;
 perform private.qa_ai_assert_actor(p_account_id,p_need_id,p_need_revision,p_question_id,p_type);
 subject:=case when p_type='ASK' then 'QUESTION' else 'ANSWER' end;
 checked:=public.rpc_check_preselection_qa_limits_service(p_account_id,subject,p_need_id,p_need_revision,p_question_id,p_text);
 src:=private.qa_ai_source(p_need_id,p_need_revision,p_question_id);
 if src is null then raise exception 'PRESELECTION_QA_POLICY_NOT_READY' using errcode='55000';end if;
 insert into private.qa_ai_commands(account_id,client_request_id,command_type,need_id,need_revision,question_id,text_sha256,request_hash,content_fingerprint,
  source_hash,policy_bundle_id,policy_hash,state,attempt_id,lease_expires_at)
 values(p_account_id,p_client_request_id,p_type,p_need_id,p_need_revision,p_question_id,h,input_hash,
  private.ru4b_content_fingerprint(subject,p_need_id,p_need_revision,p_question_id,p_text),src->>'sourceHash',(src->>'policyBundleId')::uuid,src->>'policyHash','PROCESSING',gen_random_uuid(),clock_timestamp()+interval '60 seconds') returning * into c;
 return jsonb_build_object('status',private.qa_ai_status(p_account_id,p_need_id,p_client_request_id),'claim',jsonb_build_object('attemptId',c.attempt_id,'leaseExpiresAt',c.lease_expires_at,
  'context',jsonb_build_object('schemaVersion','PRESELECTION_QA_CLASSIFIER_V1','type',p_type,'sourceHash',c.source_hash,'policyHash',c.policy_hash,
   'policy',src->'policy','taskSafetyPolicy',src->'taskSafetyPolicy','publicTask',src->'publicTask','question',src->'question')));
end $function$
