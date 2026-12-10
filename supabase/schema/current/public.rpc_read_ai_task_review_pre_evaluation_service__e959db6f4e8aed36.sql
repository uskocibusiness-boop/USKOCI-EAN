CREATE OR REPLACE FUNCTION public.rpc_read_ai_task_review_pre_evaluation_service(p_account_id uuid, p_input_digest text, p_policy_content_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e private.ai_task_review_pre_evaluations;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 IF p_account_id IS NULL OR p_input_digest IS NULL OR p_input_digest !~ '^[a-f0-9]{64}$'
 OR p_policy_content_sha256 IS NULL OR p_policy_content_sha256 !~ '^[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'TASK_REVIEW_INPUT_INVALID' USING errcode='22023'; END IF;
 PERFORM private.closure_assert_open(p_account_id);
 SELECT * INTO e FROM private.ai_task_review_pre_evaluations WHERE account_id=p_account_id AND input_digest=p_input_digest
  AND policy_content_sha256=p_policy_content_sha256 AND state='DECIDED';
 IF NOT FOUND THEN RETURN jsonb_build_object('state','NONE','authoritative',false); END IF;
 RETURN jsonb_build_object('state','DECIDED','outcome',e.outcome,'ruleIds',to_jsonb(e.rule_ids),
  'safeReasonCodes',to_jsonb(e.safe_reason_codes),'modelRef',e.model_ref,'authoritative',false);
END $function$
