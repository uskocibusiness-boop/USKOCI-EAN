CREATE OR REPLACE FUNCTION public.rpc_complete_ai_task_review_evaluation_service(p_account_id uuid, p_review_id uuid, p_attempt_id uuid, p_outcome text, p_rule_ids text[], p_safe_reason_codes text[], p_provider_ref text, p_model_ref text, p_not_ready_code text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r private.ai_task_reviews; c private.ai_task_review_commands; decision jsonb; result_hash text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=p_account_id;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 select * into c from private.ai_task_review_commands where review_id=r.id and account_id=p_account_id for update;
 if not found or c.attempt_id is distinct from p_attempt_id then raise exception 'TASK_REVIEW_ATTEMPT_STALE' using errcode='PT409'; end if;
 result_hash:=encode(extensions.digest(jsonb_build_object('outcome',p_outcome,'rules',p_rule_ids,'reasons',p_safe_reason_codes,
  'provider',p_provider_ref,'model',p_model_ref,'notReady',p_not_ready_code)::text,'sha256'),'hex');
 if c.state in('EVALUATED','PUBLISHED') then
  if c.evaluation_result_hash is distinct from result_hash then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
  return c.evaluation;
 end if;
 if c.state<>'EVALUATING' or c.lease_expires_at<=clock_timestamp() then raise exception 'TASK_REVIEW_ATTEMPT_STALE' using errcode='PT409'; end if;
 if r.policy_binding is distinct from private.ai_task_review_policy(r.envelope#>>'{location,taskCountryCode}')
 then raise exception 'TASK_REVIEW_POLICY_STALE' using errcode='PT409'; end if;
 if p_not_ready_code is not null then
  if p_not_ready_code not in('EVALUATOR_UNAVAILABLE','EVALUATOR_INVALID_RESPONSE','RATE_LIMITED')
   or p_outcome is not null then raise exception 'TASK_REVIEW_INPUT_INVALID' using errcode='22023'; end if;
  decision:=jsonb_build_object('kind','NOT_READY','needId',c.need_id,'needRevision',c.need_revision,'authoritativeDecision',false,'code',p_not_ready_code);
 else
  decision:=jsonb_build_object('kind','DECISION','decision',public.rpc_record_need_publication_decision_service(c.need_id,c.need_revision,
   c.evaluation_binding->>'policyId',c.evaluation_binding->>'jurisdiction',p_outcome,p_rule_ids,'PUBLICATION_EVALUATOR_V1',p_safe_reason_codes,
   p_provider_ref,p_model_ref,'{}'::jsonb,jsonb_build_object('evaluationContext',c.evaluation_binding)));
 end if;
 update private.ai_task_review_commands set state='EVALUATED',evaluation=decision,evaluation_result_hash=result_hash where review_id=r.id;
 return decision;
end $function$
