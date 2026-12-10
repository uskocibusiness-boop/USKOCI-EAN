CREATE OR REPLACE FUNCTION public.rpc_taxonomy_bind_reviewed_need_service(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_need_id uuid, p_need_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_existing private.work_taxonomy_need_bindings_v1%ROWTYPE;
 v_batch private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_review private.ai_task_reviews%ROWTYPE;
 v_command private.ai_task_review_commands%ROWTYPE;
 v_need public.needs%ROWTYPE;
 v_plan jsonb;v_item jsonb;v_category uuid;v_scope text;v_service text;v_category_version bigint;
 v_expected_digest text;v_result jsonb;v_v2 boolean;v_handoff jsonb;
 v_facts jsonb;v_seen_modes text[]:=ARRAY[]::text[];v_item_mode text;
 v_current_category uuid;v_item_count integer;v_index integer;v_service_role boolean;
BEGIN
 PERFORM private.closure_assert_open(p_owner_account_id);
 v_service_role:=coalesce(auth.jwt()->>'role','')='service_role';
 -- Existing public ACL stays service-only. An owned V2 Accept running as
 -- SECURITY DEFINER may call internally; the same signed owner checks apply.
 IF NOT v_service_role AND (auth.uid() IS NULL OR auth.uid() IS DISTINCT FROM p_owner_account_id) THEN
   RAISE EXCEPTION 'NEED_BINDER_SERVICE_ROLE_REQUIRED' USING errcode='42501';
 END IF;
 IF p_owner_account_id IS NULL OR p_request_key IS NULL OR p_source_review_id IS NULL
    OR p_need_id IS NULL OR coalesce(p_need_revision,0)<1 THEN
   RAISE EXCEPTION 'NEED_BINDER_INPUT_INVALID' USING errcode='22023';
 END IF;
 SELECT * INTO v_existing FROM private.work_taxonomy_need_bindings_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
   IF v_existing.source_review_id<>p_source_review_id OR v_existing.need_id<>p_need_id
     OR v_existing.need_revision<>p_need_revision THEN
     RAISE EXCEPTION 'NEED_BINDER_REQUEST_KEY_REUSED' USING errcode='22023';
   END IF;
   IF NOT v_service_role AND v_existing.result->>'status' IS DISTINCT FROM 'BOUND_NEED_REVISION_V2' THEN
    RAISE EXCEPTION 'NEED_BINDER_SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
   RETURN v_existing.result;
 END IF;
 SELECT * INTO v_batch FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key
    AND source_review_id=p_source_review_id AND purpose='NEED_SERVICE' FOR SHARE;
 v_v2:=v_batch.result->>'schema' IS NOT DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2';
 IF NOT v_v2 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'NEED_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501'; END IF;
 IF NOT v_service_role AND NOT v_v2 THEN
  RAISE EXCEPTION 'NEED_BINDER_SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 IF NOT FOUND OR v_batch.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
   OR v_batch.result->'requiresBinding' IS DISTINCT FROM 'true'::jsonb
   OR v_batch.result->'capabilityAuthority' IS DISTINCT FROM '"NONE"'::jsonb
   OR v_batch.result->'notificationAuthority' IS DISTINCT FROM '"NONE"'::jsonb
   OR jsonb_typeof(v_batch.result->'items') IS DISTINCT FROM 'array'
   OR jsonb_typeof(v_batch.plans) IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'NEED_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501';
 END IF;
 v_item_count:=jsonb_array_length(v_batch.result->'items');
 IF (v_v2 AND v_item_count NOT BETWEEN 1 AND 2) OR (NOT v_v2 AND v_item_count<>1)
   OR jsonb_array_length(v_batch.plans)<>v_item_count
 THEN RAISE EXCEPTION 'NEED_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501'; END IF;
 SELECT * INTO v_review FROM private.ai_task_reviews r
  WHERE r.id=p_source_review_id AND r.account_id=p_owner_account_id FOR SHARE;
 IF NOT FOUND OR (v_review.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2') IS DISTINCT FROM v_v2
   OR v_review.envelope->>'classificationState'<>'READY'
   OR v_review.envelope->>'displayedContentDigest' IS DISTINCT FROM v_batch.review_digest
   OR v_review.envelope->'classificationCandidates' IS DISTINCT FROM v_batch.plans
   OR jsonb_array_length(coalesce(v_review.envelope->'classificationCandidates','[]'::jsonb))<>v_item_count THEN
   RAISE EXCEPTION 'NEED_BINDER_REVIEW_NOT_BOUND' USING errcode='42501';
 END IF;
 v_expected_digest:=encode(extensions.digest(jsonb_build_object('envelope',
   v_review.envelope-'displayedContentDigest','policy',v_review.policy_binding)::text,'sha256'),'hex');
 IF v_expected_digest<>v_batch.review_digest THEN
   RAISE EXCEPTION 'NEED_BINDER_REVIEW_DIGEST_INVALID' USING errcode='42501';
 END IF;
 SELECT * INTO v_command FROM private.ai_task_review_commands c
  WHERE c.review_id=p_source_review_id AND c.account_id=p_owner_account_id
    AND c.client_request_id=p_request_key AND c.need_id=p_need_id
    AND c.need_revision=p_need_revision
    AND c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED') FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_BINDER_SAVE_REQUIRED' USING errcode='42501'; END IF;
 IF v_v2 THEN
  v_facts:=private.taxonomy_need_review_facts_v2(v_review.envelope);
  IF jsonb_array_length(v_facts->'slots')<>v_item_count
  THEN RAISE EXCEPTION 'NEED_BINDER_REVIEW_NOT_BOUND' USING errcode='42501'; END IF;
  v_handoff:=NULLIF(v_facts->'handoff','null'::jsonb);
 END IF;
 FOR v_index IN 0..v_item_count-1 LOOP
  v_plan:=v_batch.plans->v_index;
  v_item:=v_batch.result->'items'->v_index;
  v_item_mode:=v_item->>'mode';
  IF v_plan->>'mode' IS DISTINCT FROM v_item_mode
   OR coalesce(v_item_mode,'') NOT IN ('ON_SITE','REMOTE')
   OR v_item_mode=ANY(v_seen_modes)
   OR private.taxonomy_normalize_v1(v_plan->>'service') IS DISTINCT FROM private.taxonomy_normalize_v1(v_item->>'service')
   OR coalesce(v_plan->>'action','') NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
   OR jsonb_typeof(v_item->'categoryId') IS DISTINCT FROM 'string'
  THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RECEIPT_INVALID' USING errcode='42501'; END IF;
  v_current_category:=(v_item->>'categoryId')::uuid;
  IF v_index=0 THEN v_category:=v_current_category;v_service:=v_item->>'service'; END IF;
  IF v_current_category IS DISTINCT FROM v_category OR v_item->>'service' IS DISTINCT FROM v_service
  THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RECEIPT_INVALID' USING errcode='42501'; END IF;
  IF v_v2 AND (
   NOT (v_facts->'slots' @> jsonb_build_array(jsonb_build_object('service',v_item->'service','mode',v_item->'mode')))
   OR (v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') AND v_plan->>'categoryId' IS DISTINCT FROM v_category::text)
   OR (v_item_mode='REMOTE' AND v_item->'handoff' IS DISTINCT FROM v_handoff)
   OR (v_item_mode='ON_SITE' AND v_item?'handoff'))
  THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RECEIPT_INVALID' USING errcode='42501'; END IF;
  v_seen_modes:=array_append(v_seen_modes,v_item_mode);
 END LOOP;
 v_category_version:=v_batch.catalog_version;
 SELECT * INTO v_need FROM public.needs n WHERE n.id=p_need_id FOR UPDATE;
 IF NOT FOUND OR v_need.requester_account_id<>p_owner_account_id OR
    v_need.revision<>p_need_revision OR v_need.status NOT IN ('DRAFT','PUBLISHED','SELECTION') THEN
   RAISE EXCEPTION 'NEED_BINDER_CURRENT_REVISION_REQUIRED' USING errcode='PT409';
 END IF;
 v_scope:=private.taxonomy_execution_scope_v1(v_need.execution_location_mode);
 IF v_scope IS NULL OR NOT (v_scope=ANY(v_seen_modes))
   OR private.taxonomy_normalize_v1(v_need.category) IS DISTINCT FROM private.taxonomy_normalize_v1(v_service)
   OR (v_v2 AND v_need.execution_location_mode IS DISTINCT FROM v_facts->>'geographyMode')
 THEN RAISE EXCEPTION 'NEED_BINDER_SERVICE_OR_MODE_STALE' USING errcode='PT409'; END IF;
 -- All selected modes belong to the same task revision. The physical anchor
 -- is not a reason to drop the independently signed REMOTE alternative.
 IF NOT v_v2 THEN v_handoff:=v_plan->'handoff'; END IF;
 IF ('REMOTE'=ANY(v_seen_modes) AND private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true)
    OR (SELECT d.handoff FROM public.need_requirement_details d WHERE d.need_id=p_need_id)
      IS DISTINCT FROM v_handoff THEN
   RAISE EXCEPTION 'NEED_BINDER_HANDOFF_STALE' USING errcode='PT409';
 END IF;
 IF EXISTS(SELECT 1 FROM unnest(v_seen_modes) m(scope)
  WHERE NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
   JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
   WHERE c.id=v_category AND c.state='ESTABLISHED' AND cm.execution_scope=m.scope
    AND (NOT v_v2 OR c.node_kind='SERVICE')))
 THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RETIRED' USING errcode='42501'; END IF;
 IF v_need.category_id IS NOT NULL AND v_need.category_id<>v_category THEN
   RAISE EXCEPTION 'NEED_BINDER_CONFLICTING_EXISTING_CATEGORY' USING errcode='PT409'; END IF;
 PERFORM 1 FROM private.work_taxonomy_need_snapshots s
  WHERE s.need_id=p_need_id AND s.need_revision=p_need_revision FOR UPDATE;
 IF FOUND THEN RAISE EXCEPTION 'NEED_BINDER_EXISTING_SNAPSHOT_REVIEW_REQUIRED' USING errcode='PT409'; END IF;
 -- Same transaction: category reference + single authoritative revision
 -- snapshot + durable replay receipt. A failed write rolls all three back.
 UPDATE public.needs SET category_id=v_category WHERE id=p_need_id
    AND revision=p_need_revision AND category_id IS DISTINCT FROM v_category;
 INSERT INTO private.work_taxonomy_need_snapshots
  (need_id,need_revision,category_id,catalog_version,reviewed_by_requester,
   source,classification_state,original_category)
 VALUES(p_need_id,p_need_revision,v_category,v_category_version,true,
   'OWNER_REVIEWED_BATCH','CONFIRMED',v_need.category);
 v_result:=jsonb_build_object('status',CASE WHEN v_v2 THEN 'BOUND_NEED_REVISION_V2' ELSE 'BOUND_NEED_REVISION' END,
   'needId',p_need_id,'needRevision',p_need_revision,'categoryId',v_category,
   'catalogVersion',v_category_version,
   'dispatchAuthority','NONE','notificationAuthority','NONE');
 IF v_v2 THEN v_result:=v_result||jsonb_build_object('executionScopes',v_facts->'scopes'); END IF;
 INSERT INTO private.work_taxonomy_need_bindings_v1
  (owner_account_id,request_key,source_review_id,need_id,need_revision,
   category_id,catalog_version,result)
 VALUES(p_owner_account_id,p_request_key,p_source_review_id,p_need_id,
   p_need_revision,v_category,v_category_version,v_result);
 RETURN v_result;
END $function$
