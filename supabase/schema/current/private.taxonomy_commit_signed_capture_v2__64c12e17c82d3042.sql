CREATE OR REPLACE FUNCTION private.taxonomy_commit_signed_capture_v2(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_review jsonb; v_review_digest text; v_computed text; v_expiry timestamptz; v_review_created timestamptz;
 v_saved_at timestamptz; v_save_receipt jsonb; v_plans jsonb; v_plan_digest text; v_expected jsonb;
 v_capture jsonb; v_old private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_service text; v_mode text; v_applied jsonb; v_result jsonb;
 v_skill jsonb; v_slot jsonb; v_item jsonb; v_coverage jsonb; v_items jsonb:='[]';
 v_plan jsonb; v_handoff jsonb; v_need_handoff jsonb; v_structural_plans jsonb; v_need_facts jsonb;
BEGIN
 IF p_owner_account_id IS NULL OR p_request_key IS NULL OR p_source_review_id IS NULL
  OR p_purpose IS NULL OR p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY') THEN
  RAISE EXCEPTION 'CATALOG_V2_SIGNED_INPUT_INVALID' USING ERRCODE='22023';
 END IF;
 PERFORM private.closure_assert_open(p_owner_account_id);
 -- Serialize the SAME saved command; no new lock domain or request store.
 -- Existing caller must take its normal session/account locks first.
 IF p_purpose='WORKER_CAPABILITY' THEN
  SELECT s.created_at,s.receipt INTO v_saved_at,v_save_receipt FROM private.worker_ai_saves s
   WHERE s.review_id=p_source_review_id AND s.account_id=p_owner_account_id
    AND s.client_request_id=p_request_key FOR UPDATE;
  SELECT w.envelope,w.envelope->>'displayedContentDigest',w.expires_at,w.created_at,
   encode(extensions.digest(((w.envelope-'displayedContentDigest')||
    jsonb_build_object('baseHash',w.base_hash))::text,'sha256'),'hex')
   INTO v_review,v_review_digest,v_expiry,v_review_created,v_computed
   FROM private.worker_ai_reviews w
   WHERE w.id=p_source_review_id AND w.account_id=p_owner_account_id FOR SHARE;
 ELSE
  SELECT c.created_at INTO v_saved_at FROM private.ai_task_review_commands c
   WHERE c.review_id=p_source_review_id AND c.account_id=p_owner_account_id
    AND c.client_request_id=p_request_key
    AND c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED') FOR UPDATE;
  SELECT t.envelope,t.envelope->>'displayedContentDigest',t.expires_at,t.created_at,
   encode(extensions.digest(jsonb_build_object('envelope',
    t.envelope-'displayedContentDigest','policy',t.policy_binding)::text,'sha256'),'hex')
   INTO v_review,v_review_digest,v_expiry,v_review_created,v_computed
   FROM private.ai_task_reviews t
   WHERE t.id=p_source_review_id AND t.account_id=p_owner_account_id FOR SHARE;
 END IF;
 IF v_saved_at IS NULL OR v_expiry IS NULL OR v_review_created IS NULL
  OR v_saved_at<v_review_created OR v_saved_at>v_expiry
  OR v_review IS NULL OR v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
  OR v_review->>'reviewId' IS DISTINCT FROM p_source_review_id::text
  OR v_review->>'accountId' IS DISTINCT FROM p_owner_account_id::text
  OR v_review->>'classificationState' IS DISTINCT FROM 'READY'
  OR v_review->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
  OR v_review_digest IS NULL OR v_review_digest!~'^[0-9a-f]{64}$'
  OR v_computed IS DISTINCT FROM v_review_digest
  OR jsonb_typeof(v_review->'classificationCandidates') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_review->'classificationCatalogVersion') IS DISTINCT FROM 'number'
  OR jsonb_typeof(v_review->'classificationCatalogFingerprint') IS DISTINCT FROM 'string'
  OR (v_review->>'classificationCatalogFingerprint')!~'^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'CATALOG_V2_REVIEW_NOT_BOUND' USING ERRCODE='42501';
 END IF;
 IF p_purpose='WORKER_CAPABILITY' AND (
  v_save_receipt->'saved' IS DISTINCT FROM 'true'::jsonb
  OR v_save_receipt->'authoritative' IS DISTINCT FROM 'true'::jsonb
  OR v_save_receipt->>'accountId' IS DISTINCT FROM p_owner_account_id::text
  OR v_save_receipt->>'reviewId' IS DISTINCT FROM p_source_review_id::text
  OR v_review->>'profileId' IS NULL
  OR v_save_receipt->>'profileId' IS DISTINCT FROM v_review->>'profileId'
  OR coalesce(v_save_receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')) THEN
  RAISE EXCEPTION 'CATALOG_V2_REVIEW_NOT_BOUND' USING ERRCODE='42501';
 END IF;
 v_plans:=v_review->'classificationCandidates';
 v_plan_digest:=encode(extensions.digest(convert_to(v_plans::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_old FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
  IF v_old.source_review_id<>p_source_review_id OR v_old.purpose<>p_purpose
   OR v_old.plans_digest IS DISTINCT FROM v_plan_digest
   OR v_old.review_digest IS DISTINCT FROM v_review_digest
   OR v_old.plans IS DISTINCT FROM v_plans
   OR v_old.result->>'schema' IS DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2' THEN
   RAISE EXCEPTION 'CATALOG_V2_REQUEST_KEY_REUSED' USING ERRCODE='22023';
  END IF;
  -- Successful human confirmation remains replayable after expiry or a
  -- later unrelated catalog update. Never apply again.
  RETURN v_old.result;
 END IF;
 -- Derive slots from the signed visible business facts, NOT the plans.
 IF p_purpose='WORKER_CAPABILITY' THEN
  IF jsonb_typeof(v_review#>'{profile,skills}') IS DISTINCT FROM 'array'
   OR jsonb_typeof(v_review->'reviewedServiceModes') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
  END IF;
  IF jsonb_array_length(v_review#>'{profile,skills}') NOT BETWEEN 1 AND 100
   OR jsonb_array_length(v_review->'reviewedServiceModes') NOT BETWEEN 1 AND 200 THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
  END IF;
  FOR v_skill IN SELECT value FROM jsonb_array_elements(v_review#>'{profile,skills}') LOOP
   IF jsonb_typeof(v_skill) IS DISTINCT FROM 'string'
    OR (SELECT count(*) FROM jsonb_array_elements(v_review#>'{profile,skills}') s WHERE s=v_skill)<>1
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review->'reviewedServiceModes') m
      WHERE m->'service'=v_skill) THEN
    RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
   END IF;
  END LOOP;
  v_expected:='[]'::jsonb;
  FOR v_slot IN SELECT value FROM jsonb_array_elements(v_review->'reviewedServiceModes') LOOP
   IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review#>'{profile,skills}') s WHERE s=v_slot->'service') THEN
    RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
   END IF;
   v_expected:=v_expected||jsonb_build_array(jsonb_build_object('service',v_slot->'service','mode',v_slot->'mode'));
  END LOOP;
 ELSE
  v_need_facts:=private.taxonomy_need_review_facts_v2(v_review);
  v_expected:=v_need_facts->'slots';
  v_need_handoff:=NULLIF(v_need_facts->'handoff','null'::jsonb);
 END IF;
 -- Handoff belongs to the existing server-prepared signed review, not the
 -- raw taxonomy model schema. Preserve it separately from structural admission.
 FOR v_plan IN SELECT value FROM jsonb_array_elements(v_plans) LOOP
  IF v_plan ? 'handoff' AND (v_plan->>'mode' IS DISTINCT FROM 'REMOTE'
    OR private.taxonomy_handoff_valid_v1(v_plan->'handoff') IS DISTINCT FROM true
    OR (p_purpose='NEED_SERVICE' AND v_plan->'handoff' IS DISTINCT FROM v_need_handoff)) THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_HANDOFF_INVALID' USING ERRCODE='42501';
  END IF;
 END LOOP;
 SELECT coalesce(jsonb_agg(value-'handoff' ORDER BY ord),'[]'::jsonb) INTO v_structural_plans
 FROM jsonb_array_elements(v_plans) WITH ORDINALITY AS p(value,ord);
 v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose',p_purpose,
  'catalogVersion',v_review->'classificationCatalogVersion',
  'catalogFingerprint',v_review->'classificationCatalogFingerprint','proposals',v_structural_plans);
 v_applied:=private.taxonomy_apply_reviewed_capture_v2(v_capture,p_purpose,v_expected,p_request_key);
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_applied->'items') LOOP
  IF v_item->>'mode'='REMOTE' THEN
   IF p_purpose='NEED_SERVICE' THEN
    v_handoff:=v_need_handoff;
   ELSE
    SELECT p->'handoff' INTO v_handoff FROM jsonb_array_elements(v_plans) p
     WHERE p->>'service'=v_item->>'service' AND p->>'mode'=v_item->>'mode';
   END IF;
   IF v_handoff IS NOT NULL THEN
    v_item:=v_item||jsonb_build_object('handoff',v_handoff);
   END IF;
  END IF;
  IF p_purpose='WORKER_CAPABILITY' THEN
   -- 09.12.2026: only the confirmed SERVICE's own path fingerprint is frozen (all readers compare exactly that);
   -- descendants are not enumerated at Save — a later child is covered by the live path (taxonomy_scope_fit_v2).
   SELECT to_jsonb(w.path_fingerprint) INTO v_coverage
   FROM private.taxonomy_service_path_witness_v2((v_item->>'categoryId')::uuid,v_item->>'mode') w
   WHERE w.depth=0 AND w.category_id=(v_item->>'categoryId')::uuid AND w.mode_supported;
   IF jsonb_typeof(v_coverage) IS DISTINCT FROM 'string' THEN
    RAISE EXCEPTION 'CATALOG_V2_SCOPE_WITNESS_INVALID' USING ERRCODE='55000';
   END IF;
   v_item:=v_item||jsonb_build_object('pathFingerprint',v_coverage);
  END IF;
  v_items:=v_items||jsonb_build_array(v_item);
 END LOOP;
 v_applied:=jsonb_set(v_applied,'{items}',v_items);
 -- Distinct result status intentionally prevents any legacy binder from
 -- interpreting the V2 receipt as an already compatible V1 receipt.
 v_result:=v_applied||jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2',
  'status','COMMITTED_V2','capabilityAuthority','NONE','needRevisionAuthority','NONE',
  'notificationAuthority','NONE','requiresBinding',true);
 INSERT INTO private.work_taxonomy_review_batches_v1
  (owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 VALUES(p_owner_account_id,p_request_key,p_purpose,p_source_review_id,v_review_digest,
  v_plan_digest,v_plans,(v_applied->>'catalogVersion')::bigint,v_result);
 RETURN v_result;
END
$function$
