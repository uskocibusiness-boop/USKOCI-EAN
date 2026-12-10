CREATE OR REPLACE FUNCTION public.rpc_claim_ai_task_review_pre_evaluation_service(p_account_id uuid, p_review_id uuid, p_input_digest text, p_policy_content_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e private.ai_task_review_pre_evaluations;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 IF p_account_id IS NULL OR p_review_id IS NULL OR p_input_digest IS NULL OR p_input_digest !~ '^[a-f0-9]{64}$'
 OR p_policy_content_sha256 IS NULL OR p_policy_content_sha256 !~ '^[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'TASK_REVIEW_INPUT_INVALID' USING errcode='22023'; END IF;
 PERFORM private.closure_assert_open(p_account_id);
 IF NOT EXISTS(SELECT 1 FROM private.ai_task_reviews r WHERE r.id=p_review_id AND r.account_id=p_account_id
   AND r.expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'TASK_REVIEW_NOT_FOUND' USING errcode='42501'; END IF;
 INSERT INTO private.ai_task_review_pre_evaluations(account_id,input_digest,review_id,policy_content_sha256,state,attempt_id,lease_expires_at)
  VALUES(p_account_id,p_input_digest,p_review_id,p_policy_content_sha256,'EVALUATING',extensions.gen_random_uuid(),
   clock_timestamp()+interval '60 seconds')
  ON CONFLICT (account_id,input_digest) DO NOTHING RETURNING * INTO e;
 IF FOUND THEN RETURN jsonb_build_object('state','ACQUIRED','attemptId',e.attempt_id); END IF;
 SELECT * INTO e FROM private.ai_task_review_pre_evaluations WHERE account_id=p_account_id AND input_digest=p_input_digest;
 -- Never a second attempt for the same input: an expired or failed one is simply UNAVAILABLE and
 -- the tap evaluates as before (its own claimed command and budget operation).
 RETURN jsonb_build_object('state',CASE
   WHEN e.state='DECIDED' AND e.policy_content_sha256=p_policy_content_sha256 THEN 'DECIDED'
   WHEN e.state='EVALUATING' AND e.lease_expires_at>clock_timestamp() THEN 'PENDING'
   ELSE 'UNAVAILABLE' END,'attemptId',NULL);
END $function$
