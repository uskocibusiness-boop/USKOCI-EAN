CREATE OR REPLACE FUNCTION public.rpc_complete_ai_task_review_pre_evaluation_service(p_account_id uuid, p_input_digest text, p_attempt_id uuid, p_outcome text, p_rule_ids text[], p_safe_reason_codes text[], p_model_ref text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e private.ai_task_review_pre_evaluations; v_rules text[]:=coalesce(p_rule_ids,'{}'); v_codes text[]:=coalesce(p_safe_reason_codes,'{}');
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 IF p_account_id IS NULL OR p_attempt_id IS NULL OR p_input_digest IS NULL OR p_input_digest !~ '^[a-f0-9]{64}$'
 OR (p_outcome IS NULL AND (cardinality(v_rules)<>0 OR cardinality(v_codes)<>0 OR p_model_ref IS NOT NULL))
 OR (p_outcome IS NOT NULL AND (p_outcome NOT IN ('ALLOW','CLARIFY','REVIEW','BLOCK')
   OR cardinality(v_rules) NOT BETWEEN 1 AND 64 OR cardinality(v_codes)>64
   OR EXISTS(SELECT 1 FROM unnest(v_rules||v_codes) x WHERE x IS NULL OR x !~ '^[A-Z][A-Z0-9_-]{0,63}$')
   OR p_model_ref IS NULL OR p_model_ref !~ '^[a-z0-9][a-z0-9._-]{0,63}$'))
 THEN RAISE EXCEPTION 'TASK_REVIEW_INPUT_INVALID' USING errcode='22023'; END IF;
 PERFORM private.closure_assert_open(p_account_id);
 SELECT * INTO e FROM private.ai_task_review_pre_evaluations
  WHERE account_id=p_account_id AND input_digest=p_input_digest FOR UPDATE;
 IF NOT FOUND OR e.attempt_id IS DISTINCT FROM p_attempt_id THEN
  RAISE EXCEPTION 'TASK_REVIEW_ATTEMPT_STALE' USING errcode='PT409'; END IF;
 IF e.state<>'EVALUATING' THEN
  -- Exact replay of the stored settlement only; a stored decision never changes.
  IF (e.state='DECIDED' AND e.outcome IS NOT DISTINCT FROM p_outcome AND e.rule_ids=v_rules
      AND e.safe_reason_codes=v_codes AND e.model_ref IS NOT DISTINCT FROM p_model_ref)
  OR (e.state='UNAVAILABLE' AND p_outcome IS NULL) THEN
   RETURN jsonb_build_object('state',e.state,'authoritative',false); END IF;
  RAISE EXCEPTION 'IDEMPOTENCY_KEY_REUSED' USING errcode='22023';
 END IF;
 UPDATE private.ai_task_review_pre_evaluations SET state=CASE WHEN p_outcome IS NULL THEN 'UNAVAILABLE' ELSE 'DECIDED' END,
  outcome=p_outcome,rule_ids=v_rules,safe_reason_codes=v_codes,model_ref=p_model_ref,settled_at=clock_timestamp()
  WHERE account_id=p_account_id AND input_digest=p_input_digest RETURNING * INTO e;
 RETURN jsonb_build_object('state',e.state,'authoritative',false);
END $function$
