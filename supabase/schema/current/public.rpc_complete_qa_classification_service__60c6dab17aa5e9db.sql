CREATE OR REPLACE FUNCTION public.rpc_complete_qa_classification_service(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.qa_ai_commands;src jsonb;doc jsonb;rule jsonb;item jsonb;rules text[];reasons text[];outcome_value text;materiality_value text;
 policy_id uuid;materiality_id uuid;output_digest text;source_provenance jsonb;
begin
 if p_account_id is null or p_need_id is null or p_client_request_id is null or p_attempt_id is null then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_assert_open(p_account_id);perform pg_advisory_xact_lock(hashtextextended('v5-qa:'||p_account_id::text||':'||p_client_request_id::text,0));
 select * into c from private.qa_ai_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or c.need_id<>p_need_id or c.attempt_id is distinct from p_attempt_id then raise exception 'QA_CLASSIFICATION_NOT_FOUND' using errcode='42501';end if;
 if jsonb_typeof(p_output) is distinct from 'object' or p_output-ARRAY['outcome','materiality','ruleIds','safeReasonCodes']<>'{}'::jsonb
 or not(p_output ?& ARRAY['outcome','materiality','ruleIds','safeReasonCodes']) then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 output_digest:=encode(extensions.digest(convert_to(p_output::text,'UTF8'),'sha256'),'hex');
 if c.state<>'PROCESSING' then
  if c.output_hash is not null and c.output_hash<>output_digest then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
  return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);end if;
 if not c.provider_dispatched then raise exception 'QA_CLASSIFICATION_NOT_DISPATCHED' using errcode='42501';end if;
 perform private.qa_ai_assert_actor(c.account_id,c.need_id,c.need_revision,c.question_id,c.command_type);
 src:=private.qa_ai_source(c.need_id,c.need_revision,c.question_id);
 if c.lease_expires_at<=clock_timestamp() or src->>'sourceHash' is distinct from c.source_hash then
  update private.qa_ai_commands set state='STALE',output_hash=output_digest,updated_at=clock_timestamp() where id=c.id;
  return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);end if;
 doc:=src->'policy';outcome_value:=p_output->>'outcome';materiality_value:=p_output->>'materiality';
 if outcome_value is null or outcome_value not in('ALLOW','CLARIFY','REVIEW','BLOCK')
 or(c.command_type='ASK' and p_output->'materiality'<>'null'::jsonb)
 or(c.command_type='ANSWER' and(materiality_value is null and outcome_value<>'REVIEW' or materiality_value is not null and materiality_value not in('NON_MATERIAL','MATERIAL')))
 or jsonb_typeof(p_output->'ruleIds') is distinct from 'array' or jsonb_array_length(p_output->'ruleIds') not between 1 and 64
 or jsonb_typeof(p_output->'safeReasonCodes') is distinct from 'array' or jsonb_array_length(p_output->'safeReasonCodes')>64
 then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 select array_agg(value order by value) into rules from jsonb_array_elements_text(p_output->'ruleIds');
 select coalesce(array_agg(value order by value),'{}'::text[]) into reasons from jsonb_array_elements_text(p_output->'safeReasonCodes');
 if cardinality(rules)<>(select count(distinct x) from unnest(rules)x) or cardinality(reasons)<>(select count(distinct x) from unnest(reasons)x)
 then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 for item in select value from jsonb_array_elements(p_output->'ruleIds') loop
  if jsonb_typeof(item)<>'string' then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
  select value into rule from jsonb_array_elements(doc->'rules') where value->>'ruleId'=item#>>'{}';
  if rule is null or not(rule->'outcomes' ? outcome_value) then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 end loop;
 for item in select value from jsonb_array_elements(p_output->'safeReasonCodes') loop
  if jsonb_typeof(item)<>'string' or not exists(select 1 from jsonb_array_elements(doc->'rules') r where r->>'ruleId'=any(rules) and r->'safeReasonCodes' ? (item#>>'{}'))
  then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 end loop;
 if materiality_value='MATERIAL' and outcome_value='ALLOW' then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 source_provenance:=jsonb_build_object('classificationId',c.id,'sourceHash',c.source_hash,'policyHash',c.policy_hash,'provider','GEMINI','model','gemini-3.8-flash');
 policy_id:=private.rpc_ru4b_record_policy_decision_service(case when c.command_type='ASK' then 'QUESTION' else 'ANSWER' end,
  c.need_id,c.need_revision,c.question_id,c.content_fingerprint,c.policy_bundle_id,outcome_value,reasons,'GEMINI_QA_V5',source_provenance);
 if c.command_type='ANSWER' and materiality_value is not null then materiality_id:=private.rpc_ru4b_record_materiality_decision_service(c.question_id,c.need_id,c.need_revision,c.content_fingerprint,materiality_value,'GEMINI_QA_V5',source_provenance);end if;
 update private.qa_ai_commands set state=case when outcome_value='ALLOW' and(c.command_type='ASK' or materiality_value='NON_MATERIAL') then 'READY' else 'REJECTED' end,
  outcome=outcome_value,materiality=materiality_value,rule_ids=rules,safe_reason_codes=reasons,policy_decision_id=policy_id,materiality_decision_id=materiality_id,output_hash=output_digest,updated_at=clock_timestamp() where id=c.id;
 return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);
end $function$
