CREATE OR REPLACE FUNCTION public.rpc_taxonomy_approve_admission(p_admission_id uuid, p_plan_digest text, p_displayed_review_digest text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v private.work_taxonomy_admissions_v1%ROWTYPE;v_owner uuid;
BEGIN
 PERFORM private.closure_assert_open(auth.uid());
 v_owner:=auth.uid();
 IF v_owner IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
 SELECT * INTO v FROM private.work_taxonomy_admissions_v1
  WHERE id=p_admission_id AND owner_account_id=v_owner FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'ADMISSION_NOT_OWNED' USING errcode='42501'; END IF;
 IF v.status='COMMITTED' THEN RETURN v.result; END IF;
 IF v.expires_at<=statement_timestamp() THEN RAISE EXCEPTION 'ADMISSION_EXPIRED'; END IF;
 IF v.plan_digest IS DISTINCT FROM p_plan_digest
 OR v.source_review_digest IS DISTINCT FROM p_displayed_review_digest THEN
  RAISE EXCEPTION 'ADMISSION_DISPLAY_MISMATCH' USING errcode='42501'; END IF;
 -- This is not a second consent action. The EXISTING Save profile / Accept
 -- task review command must already have succeeded for the same review and
 -- exact idempotency/request key. A caller knowing the digest is not enough.
 IF v.purpose='WORKER_CAPABILITY' THEN
  PERFORM 1 FROM private.worker_ai_saves s
   WHERE s.review_id=v.source_review_id
     AND s.account_id=v.owner_account_id
     AND s.client_request_id=v.request_key;
 ELSE
  PERFORM 1 FROM private.ai_task_review_commands c
   WHERE c.review_id=v.source_review_id
     AND c.account_id=v.owner_account_id
     AND c.client_request_id=v.request_key
     AND c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED');
 END IF;
 IF NOT FOUND THEN
  RAISE EXCEPTION 'ADMISSION_REVIEW_SAVE_REQUIRED' USING errcode='42501'; END IF;
 IF v.status='PENDING' THEN
   UPDATE private.work_taxonomy_admissions_v1 SET status='APPROVED',approved_at=statement_timestamp()
   WHERE id=v.id;
 END IF;
 RETURN jsonb_build_object('admissionId',v.id,'status','APPROVED');
END $function$
