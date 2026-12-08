-- AI-15 owned binding candidate, source only. Existing function identities and ACLs.
-- Not a migration. Requires coordinated Prepare/Save/Accept, activation, outbox,
-- matching and mixed NEED persistence. Never run in hosted DEV or PROD as-is.
BEGIN;
DO $ai15_owned_binding_source_only$ BEGIN RAISE EXCEPTION 'AI15_OWNED_BINDING_INTEGRAL_REVIEW_REQUIRED'; END $ai15_owned_binding_source_only$;
DO $ai15_owned_binding_preimage$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_signed_binding_requeue_v1()'::regprocedure)) IS DISTINCT FROM 'ce3044e3291ae866b15a4d2dfa0396fc' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: taxonomy_signed_binding_requeue_v1'; END IF;
 IF md5(pg_get_functiondef('private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])'::regprocedure)) IS DISTINCT FROM 'bbd0d3a199055f16243f979166dd6fca' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: sync_worker_skills_to_taxonomy_capabilities'; END IF;
 IF md5(pg_get_functiondef('private.worker_provider_capacity_bind_review_v1()'::regprocedure)) IS DISTINCT FROM 'cb508756b0ba1906281e6bd3bc167723' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: worker_provider_capacity_bind_review_v1'; END IF;
 IF md5(pg_get_functiondef('private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)'::regprocedure)) IS DISTINCT FROM '0c5cf755ad921c9d2c972a2cb12b6909' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: worker_bind_confirmed_review_v1'; END IF;
 IF md5(pg_get_functiondef('private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)'::regprocedure)) IS DISTINCT FROM '16824efb883e56289a9f083733b38945' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: worker_provider_capacity_review_v1'; END IF;
 IF md5(pg_get_functiondef('public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)'::regprocedure)) IS DISTINCT FROM '14c0dc2908edc5c341359cbb14fadc13' THEN RAISE EXCEPTION 'AI15_OWNED_BINDING_PREIMAGE_MISMATCH: rpc_taxonomy_bind_reviewed_need_service'; END IF;
 IF has_function_privilege('anon','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','EXECUTE')
  OR has_function_privilege('authenticated','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','EXECUTE') THEN RAISE EXCEPTION 'AI15_NEED_BINDER_ACL_DRIFT'; END IF;
END $ai15_owned_binding_preimage$;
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
END $function$;

CREATE OR REPLACE FUNCTION private.worker_bind_confirmed_review_v1(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_existing private.work_taxonomy_worker_bindings_v1%ROWTYPE;
 v_batch private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_review private.worker_ai_reviews%ROWTYPE;
 v_save private.worker_ai_saves%ROWTYPE;
 v_profile public.app_profiles%ROWTYPE;
 v_digest text;v_item jsonb;v_plan jsonb;v_category uuid;
 v_key text;v_mode text;v_seen text[]:=ARRAY[]::text[];
 v_modes text[]:=ARRAY[]::text[];v_onsite boolean:=false;v_remote boolean:=false;
 v_result jsonb;v_count integer:=0;v_skills jsonb;v_v2 boolean;v_handoff jsonb;v_bound_at timestamptz;
BEGIN
 PERFORM private.closure_assert_open(p_owner_account_id);
 IF coalesce(auth.jwt()->>'role','')<>'service_role' AND auth.uid() IS DISTINCT FROM p_owner_account_id THEN
  RAISE EXCEPTION 'WORKER_BINDER_SERVICE_ROLE_REQUIRED' USING errcode='42501';
 END IF;
 IF p_owner_account_id IS NULL OR p_request_key IS NULL
   OR p_source_review_id IS NULL OR p_profile_id IS NULL THEN
  RAISE EXCEPTION 'WORKER_BINDER_INPUT_INVALID' USING errcode='22023';
 END IF;
 -- Replays are read-only and bound to the very same worker/review/request.
 SELECT * INTO v_existing FROM private.work_taxonomy_worker_bindings_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.source_review_id<>p_source_review_id OR v_existing.profile_id<>p_profile_id
  THEN RAISE EXCEPTION 'WORKER_BINDER_REQUEST_KEY_REUSED' USING errcode='22023'; END IF;
  RETURN v_existing.result;
 END IF;
 SELECT * INTO v_batch FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key
   AND source_review_id=p_source_review_id AND purpose='WORKER_CAPABILITY'
  FOR SHARE;
 v_v2:=v_batch.result->>'schema' IS NOT DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2';
 IF NOT v_v2 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'WORKER_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501'; END IF;
 IF NOT FOUND OR v_batch.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
   OR v_batch.result->'requiresBinding' IS DISTINCT FROM 'true'::jsonb
   OR v_batch.result->'capabilityAuthority' IS DISTINCT FROM '"NONE"'::jsonb
   OR v_batch.result->'notificationAuthority' IS DISTINCT FROM '"NONE"'::jsonb
   OR jsonb_typeof(v_batch.plans)<>'array'
   OR jsonb_typeof(v_batch.result->'items')<>'array'
   OR jsonb_array_length(v_batch.plans) NOT BETWEEN 1 AND 24
   OR jsonb_array_length(v_batch.result->'items')<>jsonb_array_length(v_batch.plans)
 THEN RAISE EXCEPTION 'WORKER_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501'; END IF;
 SELECT * INTO v_review FROM private.worker_ai_reviews
  WHERE id=p_source_review_id AND account_id=p_owner_account_id FOR SHARE;
 IF NOT FOUND OR (v_review.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2') IS DISTINCT FROM v_v2
   OR v_review.envelope->>'classificationState'<>'READY'
   OR v_review.envelope->>'displayedContentDigest' IS DISTINCT FROM v_batch.review_digest
   OR v_review.envelope->'classificationCandidates' IS DISTINCT FROM v_batch.plans
   OR v_review.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
   OR jsonb_typeof(v_review.envelope->'reviewedServiceModes')<>'array'
   OR jsonb_array_length(v_review.envelope->'reviewedServiceModes')
       <>jsonb_array_length(v_batch.plans)
   OR v_review.envelope->>'profileId' IS DISTINCT FROM p_profile_id::text
 THEN RAISE EXCEPTION 'WORKER_BINDER_REVIEW_NOT_BOUND' USING errcode='42501'; END IF;
 v_digest:=encode(extensions.digest(
  ((v_review.envelope-'displayedContentDigest')
    ||jsonb_build_object('baseHash',v_review.base_hash))::text,'sha256'),'hex');
 IF v_digest IS DISTINCT FROM v_batch.review_digest THEN
   RAISE EXCEPTION 'WORKER_BINDER_REVIEW_DIGEST_INVALID' USING errcode='42501'; END IF;
 SELECT * INTO v_save FROM private.worker_ai_saves
  WHERE review_id=p_source_review_id AND account_id=p_owner_account_id
    AND client_request_id=p_request_key FOR SHARE;
 IF NOT FOUND OR v_save.created_at<v_review.created_at OR v_save.created_at>v_review.expires_at
   OR (v_v2 AND (v_save.receipt->'authoritative' IS DISTINCT FROM 'true'::jsonb
    OR v_save.receipt->>'accountId' IS DISTINCT FROM p_owner_account_id::text
    OR v_save.receipt->>'reviewId' IS DISTINCT FROM p_source_review_id::text))
   OR v_save.receipt->'saved' IS DISTINCT FROM 'true'::jsonb
   OR v_save.receipt->>'profileId' IS DISTINCT FROM p_profile_id::text
   OR coalesce(v_save.receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')
   OR (v_save.receipt->>'profileStatus'='DRAFT' AND v_review.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1')
 THEN RAISE EXCEPTION 'WORKER_BINDER_SAVE_OR_ACTIVATION_REQUIRED' USING errcode='42501'; END IF;
 -- A delayed outbox command from an OLD Save must never re-enable modes
 -- superseded by a newer user-confirmed worker review for this same profile.
 IF EXISTS(SELECT 1 FROM private.worker_ai_saves newer
   WHERE newer.account_id=p_owner_account_id
     AND newer.created_at>v_save.created_at
     AND newer.receipt->>'profileId'=p_profile_id::text)
 THEN RAISE EXCEPTION 'WORKER_BINDER_NEWER_SAVE_EXISTS' USING errcode='PT409'; END IF;
 -- Hold current worker profile throughout the transaction. Reject any edit
 -- after the reviewed Save, even if the new skill text happens to be identical.
 SELECT * INTO v_profile FROM public.app_profiles
  WHERE id=p_profile_id AND account_id=p_owner_account_id AND kind='WORKER'
  FOR UPDATE;
 v_skills:=v_review.envelope#>'{profile,skills}';
 IF NOT FOUND OR v_profile.profile_status IS DISTINCT FROM v_save.receipt->>'profileStatus'
   OR v_profile.updated_at>v_save.created_at
   OR jsonb_typeof(v_skills)<>'array'
   OR to_jsonb(v_profile.skills) IS DISTINCT FROM v_skills
 THEN RAISE EXCEPTION 'WORKER_BINDER_CURRENT_PROFILE_REQUIRED' USING errcode='PT409'; END IF;
 -- Make every scope and category EXACT. A related branch never certifies ability.
 FOR v_count IN 0..jsonb_array_length(v_batch.plans)-1 LOOP
   v_plan:=v_batch.plans->v_count;
   v_item:=v_batch.result->'items'->v_count;
   v_key:=private.taxonomy_normalize_v1(v_item->>'service');
   v_mode:=v_item->>'mode';
   IF v_plan->>'mode' IS DISTINCT FROM v_mode
     OR private.taxonomy_normalize_v1(v_plan->>'service') IS DISTINCT FROM v_key
     OR v_plan->>'action' NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
     OR coalesce(v_mode,'') NOT IN ('ON_SITE','REMOTE')
     OR jsonb_typeof(v_item->'categoryId')<>'string'
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_skills) offered(value)
       WHERE private.taxonomy_normalize_v1(offered.value#>>'{}')=v_key)
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(
        v_review.envelope->'reviewedServiceModes') m(value)
       WHERE private.taxonomy_normalize_v1(m.value->>'service')=v_key
         AND m.value->>'mode'=v_mode)
     OR v_key||'|'||v_mode=ANY(v_seen)
   THEN RAISE EXCEPTION 'WORKER_BINDER_SERVICE_OR_MODE_NOT_REVIEWED' USING errcode='42501'; END IF;
   v_seen:=array_append(v_seen,v_key||'|'||v_mode);
   v_category:=(v_item->>'categoryId')::uuid;
   IF v_v2 THEN
    -- Typed canonical IDs come from the signed batch, never a lexical fallback.
    -- A selectable parent is valid; its frozen exact witness must still match.
    IF (v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') AND v_plan->>'categoryId' IS DISTINCT FROM v_category::text)
     OR NOT EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(v_category,v_mode) p
       WHERE p.depth=0 AND p.category_id=v_category AND p.mode_supported
        AND v_item->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',v_category,'pathFingerprint',p.path_fingerprint)))
     OR (v_item->'handoff' IS DISTINCT FROM v_plan->'handoff')
     OR (v_item ? 'handoff' AND (v_mode<>'REMOTE' OR private.taxonomy_handoff_valid_v1(v_item->'handoff') IS DISTINCT FROM true))
    THEN RAISE EXCEPTION 'WORKER_BINDER_CATEGORY_STALE' USING errcode='42501'; END IF;
   ELSE
   IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
      JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
      WHERE c.id=v_category AND c.state='ESTABLISHED'
        AND cm.execution_scope=v_mode
        AND (
          c.canonical_key=v_key OR EXISTS(
            SELECT 1 FROM private.work_taxonomy_aliases a
            WHERE a.category_id=c.id AND a.normalized_key=v_key)
          OR (
            -- Signed category witness: not model authority, but the same
            -- human-reviewed COMMITTED plan and Save already checked above.
            v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
            AND v_plan ? 'categoryLabel'
            AND v_plan ? 'categoryParentId'
          )
        )
        AND (
          -- Metadata supplied by an exact/alias or semantic plan is binding.
          -- Do not bypass a rename merely because canonical_key stayed intact.
          NOT (v_plan ? 'categoryLabel' OR v_plan ? 'categoryParentId')
          OR (
            v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
            AND v_plan ? 'categoryLabel'
            AND v_plan ? 'categoryParentId'
            AND jsonb_typeof(v_plan->'categoryLabel')='string'
            AND c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel'
            AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)
                IS NOT DISTINCT FROM v_plan->'categoryParentId'
            AND NOT EXISTS(
              SELECT 1 FROM private.work_taxonomy_categories child
              WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
            AND private.taxonomy_category_path_valid_v1(c.id)
          )
        ))
   THEN RAISE EXCEPTION 'WORKER_BINDER_CATEGORY_STALE' USING errcode='42501'; END IF;
   END IF;
   -- A past withdrawal (excluded=true) is NOT permanent: the owner may
   -- deliberately offer this service again in a NEW signed Save. ONLY this
   -- binder may restore it, with zero inherited related-offer consent.
   IF v_mode='ON_SITE' THEN v_onsite:=true; ELSE v_remote:=true; END IF;
 END LOOP;
 -- A recent explicit global-mode change must not be overwritten by a delayed
 -- binder from an older review. All updates below are ONE DB transaction.
 IF EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice
   WHERE choice.worker_profile_id=p_profile_id AND choice.updated_at>v_save.created_at)
 THEN RAISE EXCEPTION 'WORKER_BINDER_NEWER_GLOBAL_MODE' USING errcode='PT409'; END IF;
 -- Use one actual binding instant after the Save receipt for all derived rows.
 v_bound_at:=clock_timestamp();
 IF v_bound_at<v_save.created_at THEN
  RAISE EXCEPTION 'WORKER_BINDER_TIME_ORDER_INVALID' USING errcode='PT409'; END IF;
 IF v_onsite THEN v_modes:=array_append(v_modes,'ON_SITE'); END IF;
 IF v_remote THEN v_modes:=array_append(v_modes,'REMOTE'); END IF;
 INSERT INTO private.worker_execution_mode_choices(
   worker_profile_id,worker_account_id,modes,consent_source,confirmed_at,updated_at)
 VALUES(p_profile_id,p_owner_account_id,v_modes,'EXPLICIT_PROFILE_REVIEW',
   v_bound_at,v_bound_at)
 ON CONFLICT(worker_profile_id) DO UPDATE
   SET modes=excluded.modes,consent_source='EXPLICIT_PROFILE_REVIEW',
       confirmed_at=v_bound_at,updated_at=v_bound_at;
 -- Catalog identities and per-service scope are granted only AFTER the
 -- signed review, saved receipt and current profile all passed.
 FOR v_count IN 0..jsonb_array_length(v_batch.plans)-1 LOOP
   v_item:=v_batch.result->'items'->v_count;
   v_category:=(v_item->>'categoryId')::uuid;v_mode:=v_item->>'mode';
   v_handoff:=CASE WHEN v_v2 THEN v_item->'handoff' ELSE v_batch.plans->v_count->'handoff' END;
   INSERT INTO private.work_taxonomy_worker_capabilities(
      worker_account_id,category_id,confirmed_at,updated_at,allow_related_offers,excluded,origin)
   VALUES(p_owner_account_id,v_category,v_bound_at,v_bound_at,false,false,'WORKER_CONFIRMED')
   ON CONFLICT(worker_account_id,category_id) DO UPDATE
     SET confirmed_at=v_bound_at,updated_at=v_bound_at,
         excluded=false,allow_related_offers=false,origin='WORKER_CONFIRMED';
   INSERT INTO private.taxonomy_confirmed_worker_modes_v1(
     worker_account_id,category_id,execution_scope,source_review_id,source_request_key,
     confirmed_at,active,handoff)
   VALUES(p_owner_account_id,v_category,v_mode,p_source_review_id,p_request_key,
     v_bound_at,true,v_handoff)
   ON CONFLICT(worker_account_id,category_id,execution_scope) DO UPDATE
    SET source_review_id=excluded.source_review_id,
        source_request_key=excluded.source_request_key,
        confirmed_at=v_bound_at,active=true,handoff=excluded.handoff;
 END LOOP;
 -- The CURRENT complete review replaces old per-service permission. Retain
 -- history, but deactivate obsolete modes; never manufacture a related opt-in.
 UPDATE private.taxonomy_confirmed_worker_modes_v1 old
 SET active=false
 WHERE old.worker_account_id=p_owner_account_id AND old.active
   AND NOT EXISTS(
     SELECT 1 FROM jsonb_array_elements(v_batch.result->'items') item(value)
     WHERE (item.value->>'categoryId')::uuid=old.category_id
       AND item.value->>'mode'=old.execution_scope);
 v_result:=jsonb_build_object('status',CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END,
   'workerProfileId',p_profile_id,'serviceModeCount',jsonb_array_length(v_batch.plans),
   'catalogVersion',v_batch.catalog_version,'dispatchAuthority','NONE',
   'notificationAuthority','NONE','relatedOfferAuthority','NONE');
 INSERT INTO private.work_taxonomy_worker_bindings_v1(
   owner_account_id,request_key,source_review_id,profile_id,catalog_version,bound_at,result)
 VALUES(p_owner_account_id,p_request_key,p_source_review_id,p_profile_id,
   v_batch.catalog_version,v_bound_at,v_result);
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION private.worker_provider_capacity_bind_review_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 r private.worker_ai_reviews%ROWTYPE;
 s private.worker_ai_saves%ROWTYPE;
 b private.work_taxonomy_review_batches_v1%ROWTYPE;
 d private.provider_capacity_declarations_v1%ROWTYPE;
 v_rows jsonb; v_skills jsonb; v_item jsonb; v_service text;
 v_category uuid; v_ids uuid[] := ARRAY[]::uuid[];
 v_labels text[] := ARRAY[]::text[];
 v_expected integer; v_latest integer; v_next integer; v_v2 boolean;
BEGIN
 SELECT * INTO r FROM private.worker_ai_reviews
 WHERE id=NEW.source_review_id AND account_id=NEW.owner_account_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'CAPACITY_REVIEW_NOT_OWNED' USING ERRCODE='42501'; END IF;
 -- Final paired rollout is fail-closed, including pre-rollout pending reviews.
 IF NOT (r.envelope ? 'providerCapacityPolicy' OR r.envelope ? 'reviewedProviderCapacities')
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_REQUIRED' USING ERRCODE='42501'; END IF;
 IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
 OR r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
 OR r.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR r.envelope->>'profileId' IS DISTINCT FROM NEW.profile_id::text
 OR r.envelope->>'accountId' IS DISTINCT FROM NEW.owner_account_id::text
 OR r.envelope->>'reviewId' IS DISTINCT FROM NEW.source_review_id::text
 OR r.envelope->>'displayedContentDigest' IS DISTINCT FROM encode(extensions.digest(
 ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INVALID' USING ERRCODE='42501'; END IF;
 SELECT * INTO s FROM private.worker_ai_saves WHERE review_id=r.id
 AND account_id=NEW.owner_account_id AND client_request_id=NEW.request_key;
 IF NOT FOUND OR s.created_at<r.created_at OR s.created_at>r.expires_at
 OR s.receipt->>'profileId' IS DISTINCT FROM NEW.profile_id::text
 OR s.receipt->>'accountId' IS DISTINCT FROM NEW.owner_account_id::text
 OR s.receipt->>'reviewId' IS DISTINCT FROM r.id::text
 OR s.receipt->'saved' IS DISTINCT FROM 'true'::jsonb
 OR s.receipt->'authoritative' IS DISTINCT FROM 'true'::jsonb
 OR coalesce(s.receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')
 THEN RAISE EXCEPTION 'CAPACITY_SAVE_REQUIRED' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM private.worker_ai_saves newer WHERE newer.account_id=s.account_id
 AND newer.receipt->>'profileId'=NEW.profile_id::text
 AND newer.review_id<>s.review_id AND newer.created_at>=s.created_at)
 THEN RAISE EXCEPTION 'CAPACITY_NEWER_SAVE_EXISTS' USING ERRCODE='PT409'; END IF;
 SELECT * INTO b FROM private.work_taxonomy_review_batches_v1 WHERE owner_account_id=NEW.owner_account_id
 AND request_key=NEW.request_key AND source_review_id=r.id AND purpose='WORKER_CAPABILITY';
 v_v2:=b.result->>'schema' IS NOT DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2';
 IF NOT FOUND OR (r.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2') IS DISTINCT FROM v_v2
 OR b.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
 OR b.review_digest IS DISTINCT FROM r.envelope->>'displayedContentDigest'
 OR b.plans IS DISTINCT FROM r.envelope->'classificationCandidates'
 OR b.catalog_version IS DISTINCT FROM NEW.catalog_version
 OR NEW.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END)
 OR NEW.result->>'workerProfileId' IS DISTINCT FROM NEW.profile_id::text
 OR jsonb_typeof(b.result->'items') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_BINDING_REQUIRED' USING ERRCODE='42501'; END IF;
 v_rows:=r.envelope->'reviewedProviderCapacities'; v_skills:=r.envelope#>'{profile,skills}';
 IF jsonb_typeof(v_rows) IS DISTINCT FROM 'array' OR jsonb_typeof(v_skills) IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INVALID' USING ERRCODE='22023'; END IF;
 IF jsonb_array_length(v_rows) NOT BETWEEN 1 AND 12
 OR jsonb_array_length(v_rows)<>jsonb_array_length(v_skills)
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INCOMPLETE' USING ERRCODE='22023'; END IF;
 -- Same account-wide lock as the existing declaration RPCs; preserve all
 -- historical versions and serialize revision allocation.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||NEW.owner_account_id::text,0));
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_rows) LOOP
  IF jsonb_typeof(v_item) IS DISTINCT FROM 'object'
  OR NOT (v_item ?& ARRAY['service','categoryId','capacity','previousRevision'])
  OR v_item-ARRAY['service','categoryId','capacity','previousRevision']<>'{}'::jsonb
  OR jsonb_typeof(v_item->'service') IS DISTINCT FROM 'string'
  OR coalesce(v_item->>'capacity','') NOT IN ('PRIVATE','BUSINESS')
  OR jsonb_typeof(v_item->'previousRevision') IS DISTINCT FROM 'number'
  OR coalesce(v_item->>'previousRevision','') !~ '^(0|[1-9][0-9]{0,9})$'
  THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INVALID' USING ERRCODE='22023'; END IF;
  v_service:=v_item->>'service'; v_expected:=(v_item->>'previousRevision')::integer;
  IF v_service=ANY(v_labels) OR NOT (v_skills ? v_service)
  THEN RAISE EXCEPTION 'CAPACITY_SERVICE_NOT_REVIEWED' USING ERRCODE='22023'; END IF;
  v_labels:=array_append(v_labels,v_service);
  -- Resolve BOTH modes to exactly one canonical category through the committed
  -- batch, never a model-supplied ID or a label-only guess.
  SELECT min(x.value->>'categoryId')::uuid INTO v_category
  FROM jsonb_array_elements(b.result->'items') x
  WHERE x.value->>'service'=v_service
  HAVING count(*) BETWEEN 1 AND 2 AND count(DISTINCT x.value->>'categoryId')=1
  AND count(x.value->>'categoryId')=count(*);
  IF v_category IS NULL OR v_category=ANY(v_ids)
  OR NOT EXISTS(SELECT 1 FROM private.provider_service_categories_v1(NEW.owner_account_id) c WHERE c.category_id=v_category)
  THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='42501'; END IF;
  v_ids:=array_append(v_ids,v_category);
  IF v_item->'categoryId'='null'::jsonb THEN
   IF v_expected<>0 OR EXISTS(SELECT 1 FROM jsonb_array_elements(b.plans) plan
      WHERE plan->>'service'=v_service AND coalesce(plan->>'action','') NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH'))
   THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='42501'; END IF;
  ELSIF jsonb_typeof(v_item->'categoryId') IS DISTINCT FROM 'string'
    OR (v_item->>'categoryId')::uuid IS DISTINCT FROM v_category
    OR EXISTS(SELECT 1 FROM jsonb_array_elements(b.plans) plan WHERE plan->>'service'=v_service
      AND (coalesce(plan->>'action','') NOT IN ('REUSE_EXISTING','EXTEND_MODE')
      OR plan->>'categoryId' IS DISTINCT FROM v_category::text))
  THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='42501'; END IF;
  SELECT * INTO d FROM private.provider_capacity_declarations_v1
    WHERE account_id=NEW.owner_account_id AND category_id=v_category ORDER BY revision DESC LIMIT 1;
  v_latest:=coalesce(d.revision,0);
  IF v_latest<>v_expected THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409'; END IF;
  -- Repeated review of unchanged capacity is not a new declaration/version.
  IF d.capacity IS DISTINCT FROM v_item->>'capacity' OR d.declaration_scope IS DISTINCT FROM 'PROFILE' THEN
   SELECT coalesce(max(revision),0)+1 INTO v_next FROM private.provider_capacity_declarations_v1 WHERE account_id=NEW.owner_account_id;
   INSERT INTO private.provider_capacity_declarations_v1(account_id,category_id,capacity,revision,previous_revision,client_request_id,declared_at)
   VALUES(NEW.owner_account_id,v_category,v_item->>'capacity',v_next,v_latest,gen_random_uuid(),s.created_at);
  END IF;
 END LOOP;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.worker_provider_capacity_review_v1(a uuid, c uuid, doc jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ctx jsonb; name text; rows jsonb:='[]'; cap jsonb; cat text; rev integer;
 capacity text; missing jsonb:=coalesce(doc->'missingRequired','[]'::jsonb); n integer; existing_count integer; distinct_count integer; unresolved boolean:=false;
 v_application_source jsonb:=doc->'applicationServiceSource';
BEGIN
 -- A conversation draft is allowed; a profile Save never bypasses completeness.
 IF jsonb_typeof(doc#>'{profile,skills}') IS DISTINCT FROM 'array' THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
   'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Usluge"'::jsonb,'canAccept',false);
 END IF;
 IF jsonb_array_length(doc#>'{profile,skills}') NOT BETWEEN 1 AND 12
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc#>'{profile,skills}') x
   WHERE jsonb_typeof(x) IS DISTINCT FROM 'string' OR length(btrim(x#>>'{}')) NOT BETWEEN 3 AND 120)
 OR (SELECT count(DISTINCT private.taxonomy_normalize_v1(x)) FROM jsonb_array_elements_text(doc#>'{profile,skills}') x)
      <>jsonb_array_length(doc#>'{profile,skills}') THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
   'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Usluge"'::jsonb,'canAccept',false);
 END IF;
 IF length(btrim(coalesce(doc#>>'{profile,displayName}','')))<2 THEN
  missing:=missing||'"Ime"'::jsonb;
 END IF;
 IF doc->>'classificationState' IS DISTINCT FROM 'READY'
 OR jsonb_typeof(doc->'reviewedServiceModes') IS DISTINCT FROM 'array'
 OR jsonb_typeof(doc->'classificationCandidates') IS DISTINCT FROM 'array' THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
    'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Svojstvo pružaoca usluge"'::jsonb,'canAccept',false);
 END IF;
 -- Every offered service has at least one explicit mode; no extra or duplicate modes.
 IF jsonb_array_length(doc->'reviewedServiceModes') NOT BETWEEN 1 AND 24
 OR jsonb_array_length(doc->'reviewedServiceModes')<>jsonb_array_length(doc->'classificationCandidates')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m
   WHERE coalesce(m->>'mode','') NOT IN ('ON_SITE','REMOTE')
    OR NOT coalesce((doc#>'{profile,skills}') ? (m->>'service'),false)
    OR (SELECT count(*) FROM jsonb_array_elements(doc->'reviewedServiceModes') d
      WHERE d->>'service'=m->>'service' AND d->>'mode'=m->>'mode')<>1
    OR (SELECT count(*) FROM jsonb_array_elements(doc->'classificationCandidates') p
      WHERE p->>'service'=m->>'service' AND p->>'mode'=m->>'mode')<>1)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(doc#>'{profile,skills}') skill
   WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'service'=skill))
 THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
   'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Način rada"'::jsonb,'canAccept',false);
 END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode'='ON_SITE')
 AND (length(btrim(coalesce(doc#>>'{profile,location,city}','')))<2
      OR length(btrim(coalesce(doc#>>'{profile,location,operatingCountryCode}','')))<>2)
 AND jsonb_array_length(private.validate_worker_areas_v1(coalesce(doc#>'{profile,workAreas}','[]'::jsonb)))=0
 THEN missing:=missing||'"Područje rada"'::jsonb; END IF;
 -- Explicit application provenance is a signed review fact, not a taxonomy
 -- reason. Its selected slots must be existing category reuse, never admission
 -- of a new service identity or a mode inferred from the task's geography.
 IF doc?'applicationServiceSource' THEN
   IF jsonb_typeof(v_application_source) IS DISTINCT FROM 'object'
     OR doc->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
     OR v_application_source->>'schema' IS DISTINCT FROM 'APPLICATION_SERVICE_SOURCE_V2'
     OR doc->'activate' IS DISTINCT FROM 'false'::jsonb
     OR jsonb_typeof(v_application_source->'selectedModes') IS DISTINCT FROM 'array'
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   IF NOT (v_application_source ?& array['schema','applicationId','applicationVersion','needId','needRevision','categoryId','service','applicationScope','selectedModes','capacity','previousRevision'])
     OR (SELECT count(*) FROM jsonb_object_keys(v_application_source))<>11
     OR coalesce(v_application_source->>'capacity','') NOT IN ('PRIVATE','BUSINESS')
     OR coalesce(v_application_source->>'applicationScope','') NOT IN ('ON_SITE','REMOTE')
     OR NOT coalesce((doc#>'{profile,skills}') ? (v_application_source->>'service'),false)
     OR jsonb_array_length(v_application_source->'selectedModes') NOT BETWEEN 1 AND 2
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements_text(v_application_source->'selectedModes') x)<>jsonb_array_length(v_application_source->'selectedModes')
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p WHERE p->>'action' IS DISTINCT FROM 'REUSE_EXISTING')
     OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_application_source->'selectedModes') m
       WHERE m NOT IN ('ON_SITE','REMOTE') OR NOT EXISTS(
         SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
         WHERE p->>'service'=v_application_source->>'service' AND p->>'categoryId'=v_application_source->>'categoryId' AND p->>'mode'=m))
     -- The newly added identity must have EXACTLY the explicitly selected modes.
     -- Other previously confirmed services remain outside this restriction.
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
       WHERE (p->>'service'=v_application_source->>'service' OR p->>'categoryId'=v_application_source->>'categoryId')
         AND (p->>'service' IS DISTINCT FROM v_application_source->>'service'
           OR p->>'categoryId' IS DISTINCT FROM v_application_source->>'categoryId'
           OR NOT coalesce((v_application_source->'selectedModes') ? (p->>'mode'),false)))
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 ctx:=private.worker_provider_capacity_context_v1(a,c,private.worker_ai_service_mode_context_v1(a,c));
 FOR name IN SELECT value FROM jsonb_array_elements_text(doc#>'{profile,skills}') LOOP
  SELECT count(*),count(*) FILTER (WHERE x->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')),
   count(DISTINCT x->>'categoryId'),min(x->>'categoryId') INTO n,existing_count,distinct_count,cat
   FROM jsonb_array_elements(doc->'classificationCandidates') x WHERE x->>'service'=name;
  IF n NOT BETWEEN 1 AND 2 OR (existing_count>0 AND (existing_count<>n OR distinct_count<>1))
   THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='22023'; END IF;
  SELECT value INTO cap FROM jsonb_array_elements(ctx->'services') WHERE value->>'service'=name;
  -- Only the existing owner-confirmed application addition may reuse an
  -- application declaration. A normal Gemini review cannot manufacture one.
  IF v_application_source IS NOT NULL AND v_application_source->>'service'=name THEN
   -- The declaration is the explicit choice carried by the owned Prepare.
   -- The existing latest-revision comparison below still decides freshness.
   SELECT jsonb_build_object('service',name,'categoryId',category.id,'capacity',v_application_source->>'capacity','previousRevision',v_application_source->'previousRevision')
     INTO cap
   FROM private.worker_ai_sessions ses
   JOIN public.marketplace_responses app ON app.id=ses.open_request_id
     AND app.worker_account_id=a AND app.worker_profile_id=ses.profile_id
   JOIN public.needs task ON task.id=app.need_id AND task.revision=app.submitted_against_need_revision
   JOIN private.response_application_snapshots snap ON snap.response_id=app.id AND snap.response_version=app.current_version
   JOIN private.work_taxonomy_categories category ON category.id=task.category_id AND category.label=name AND category.node_kind='SERVICE' AND category.state='ESTABLISHED'
   WHERE ses.account_id=a AND ses.conversation_id=c AND category.id::text=cat
    AND v_application_source->>'applicationId'=app.id::text AND v_application_source->'applicationVersion'=to_jsonb(app.current_version)
    AND v_application_source->>'needId'=task.id::text AND v_application_source->'needRevision'=to_jsonb(task.revision)
    AND v_application_source->>'categoryId'=category.id::text
    AND snap.provider_capacity_category_id=category.id AND snap.worker_profile_id=ses.profile_id
    AND (snap.execution_scope=v_application_source->>'applicationScope' OR (snap.execution_scope IS NULL
      AND NOT private.taxonomy_need_mixed_declared_v2(task.id)
      AND private.taxonomy_need_scope_admitted_v2(task.id,v_application_source->>'applicationScope') IS TRUE
      AND private.taxonomy_need_scope_admitted_v2(task.id,CASE v_application_source->>'applicationScope' WHEN 'ON_SITE' THEN 'REMOTE' ELSE 'ON_SITE' END) IS NOT TRUE))
    AND private.taxonomy_need_scope_admitted_v2(task.id,v_application_source->>'applicationScope') IS TRUE
    AND app.response_kind='OFFER' AND app.status IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
    AND app.withdrawn_at IS NULL AND app.submitted_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=c);
  ELSIF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
     WHERE p->>'service'=name AND p->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   SELECT jsonb_build_object('service',name,'categoryId',d.category_id,'capacity',d.capacity,'previousRevision',d.revision)
     INTO cap
   FROM private.worker_ai_sessions ses
   JOIN public.marketplace_responses app ON app.id=ses.open_request_id
     AND app.worker_account_id=a AND app.worker_profile_id=ses.profile_id
   JOIN public.needs task ON task.id=app.need_id AND task.revision=app.submitted_against_need_revision
   JOIN private.response_application_snapshots snap ON snap.response_id=app.id AND snap.response_version=app.current_version
   JOIN private.provider_capacity_declarations_v1 d ON d.account_id=a AND d.category_id=task.category_id
     AND d.revision=snap.provider_capacity_revision AND d.capacity=snap.provider_capacity
   JOIN private.work_taxonomy_categories category ON category.id=d.category_id AND category.label=name
   WHERE ses.account_id=a AND ses.conversation_id=c AND d.category_id::text=cat
    AND snap.provider_capacity_category_id=d.category_id AND snap.worker_profile_id=ses.profile_id
    AND app.response_kind='OFFER' AND app.status IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
    AND app.withdrawn_at IS NULL AND app.submitted_at IS NOT NULL
    AND (SELECT count(*) FROM jsonb_array_elements(doc->'classificationCandidates') p WHERE p->>'reason' LIKE 'APPLICATION_SERVICE:%')=1
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
      WHERE p->>'service'=name AND p->>'categoryId'=cat AND p->>'action'='REUSE_EXISTING'
       AND p->>'reason'='APPLICATION_SERVICE:'||app.id::text||':'||app.current_version::text
       AND p->>'mode'=CASE WHEN task.execution_location_mode='REMOTE' THEN 'REMOTE'
        WHEN task.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
    AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=c);
  END IF;
  -- Raw model wire uses an empty categoryId for a new path, but the
  -- canonical V2 capture omits that key. Never declare a provisional ID.
  IF doc->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN
   IF existing_count=0 THEN
    IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') x
     WHERE x->>'service'=name AND (coalesce(x->>'action','') NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH') OR x ? 'categoryId'))
    THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='22023'; END IF;
    cat:=NULL;
   ELSIF cat IS NULL OR cat='' THEN
    RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='22023';
   END IF;
  END IF;
  rev:=0;capacity:='UNKNOWN';
  IF cat IS NOT NULL THEN
   SELECT coalesce(max(revision),0) INTO rev FROM private.provider_capacity_declarations_v1 WHERE account_id=a AND category_id=cat::uuid;
  END IF;
  IF cap->>'capacity' IN ('PRIVATE','BUSINESS') AND cap->'previousRevision'=to_jsonb(rev)
    AND (cap->>'categoryId' IS NOT DISTINCT FROM cat OR (cap->'categoryId'='null'::jsonb AND rev=0))
   THEN capacity:=cap->>'capacity'; END IF;
  unresolved:=unresolved OR capacity='UNKNOWN';
  rows:=rows||jsonb_build_array(jsonb_build_object('service',name,'categoryId',cat,'capacity',capacity,
     'previousRevision',CASE WHEN capacity='UNKNOWN' THEN 0 ELSE rev END));
 END LOOP;
 IF unresolved THEN missing:=missing||'"Svojstvo pružaoca usluge"'::jsonb; END IF;
 RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1','reviewedProviderCapacities',rows,
   'missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
END $function$;
-- Existing profile trigger and service-only revocation entry point retain
-- their identities; this replaces only the lexical V2 retention path.
CREATE OR REPLACE FUNCTION private.sync_worker_skills_to_taxonomy_capabilities(p_account_id uuid, p_skills text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_saved_skills text[];v_profile_id uuid;
 v_skill text;v_norm text;v_cat_id uuid;v_match_count integer;
 v_retained_ids uuid[]:=ARRAY[]::uuid[];
 v_unmapped_labels text[]:=ARRAY[]::text[];
 v_revoked integer:=0;v_revoked_acceptances integer:=0;
BEGIN
 IF private.closure_taxonomy_profile_erasing_v1(p_account_id) THEN
 RETURN jsonb_build_object('success',true,'workerAccountId',p_account_id,'assignedCount',0,'assignedCategoryIds','[]'::jsonb,
 'retainedExistingCategoryCount',0,'retainedExistingCategoryIds','[]'::jsonb,'revokedCount',0,'revokedRelatedAcceptances',0,
 'unmappedSkillLabels','[]'::jsonb,'openNeedsRequeued',0,'newCapabilityAuthority','NONE','notificationAuthority','NONE');END IF;
 PERFORM private.closure_assert_open(p_account_id);
 IF p_account_id IS NULL THEN
   RAISE EXCEPTION 'WORKER_ACCOUNT_REQUIRED' USING errcode='22023';
 END IF;
 SELECT COALESCE(p.skills,ARRAY[]::text[]),p.id INTO v_saved_skills,v_profile_id
 FROM public.app_profiles p
 WHERE p.account_id=p_account_id AND p.kind='WORKER'
 FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'WORKER_PROFILE_REQUIRED' USING errcode='55000'; END IF;
 IF v_saved_skills IS DISTINCT FROM COALESCE(p_skills,ARRAY[]::text[]) THEN
   RAISE EXCEPTION 'TAXONOMY_PROFILE_SKILLS_MISMATCH' USING errcode='22023';
 END IF;
 -- A canonical/registered-alias match is used ONLY to decide which already
 -- confirmed capability is still mentioned by the worker. This is not consent.
 -- No invented ON_SITE mode, no nearest-parent inference and no new records.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
   WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT') THEN
  -- The signed binding is the only identity source for V2. Current profile
  -- labels can remove an already-bound competence, never choose or revive it.
  -- No canonical-name/alias lookup, no inferred mode, no new authority.
  WITH retained AS (
   SELECT item->>'service' AS service,cap.category_id
   FROM private.work_taxonomy_worker_capabilities cap
   JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.worker_account_id=cap.worker_account_id
    AND m.category_id=cap.category_id AND m.active AND m.confirmed_at=cap.confirmed_at
   JOIN private.worker_ai_saves s ON s.account_id=m.worker_account_id
    AND s.review_id=m.source_review_id AND s.client_request_id=m.source_request_key
   JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
   JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=s.account_id
    AND b.profile_id=v_profile_id AND b.source_review_id=s.review_id AND b.request_key=s.client_request_id
    AND b.bound_at=m.confirmed_at AND b.bound_at>=s.created_at
   JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=s.account_id
    AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id
    AND batch.purpose='WORKER_CAPABILITY' AND batch.catalog_version=b.catalog_version
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
   WHERE cap.worker_account_id=p_account_id AND cap.origin='WORKER_CONFIRMED' AND NOT cap.excluded
    AND cap.updated_at<=m.confirmed_at
    AND s.receipt->>'profileId'=v_profile_id::text AND s.receipt->>'accountId'=p_account_id::text
    AND s.receipt->>'reviewId'=r.id::text AND s.receipt->'saved'='true'::jsonb
    AND s.receipt->'authoritative'='true'::jsonb
    AND r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
    AND r.envelope->>'classificationState'='READY' AND r.envelope->'canAccept'='true'::jsonb
    AND r.envelope->>'profileId'=v_profile_id::text AND r.envelope->>'accountId'=p_account_id::text
    AND r.envelope->>'reviewId'=r.id::text AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
    AND r.envelope->>'displayedContentDigest'=batch.review_digest
    AND batch.review_digest=encode(extensions.digest(
      ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
    AND batch.plans=r.envelope->'classificationCandidates'
    AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
    AND batch.result->'requiresBinding'='true'::jsonb
    AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
    AND item->>'categoryId'=cap.category_id::text AND item->>'mode'=m.execution_scope
    AND item->'handoff' IS NOT DISTINCT FROM m.handoff
    AND item->>'service'=ANY(v_saved_skills)
    AND (r.envelope#>'{profile,skills}') ? (item->>'service')
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedServiceModes') mode
      WHERE mode->>'service'=item->>'service' AND mode->>'mode'=m.execution_scope)
    AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer
      WHERE newer.account_id=s.account_id AND newer.review_id<>s.review_id
       AND newer.receipt->>'profileId'=v_profile_id::text AND newer.created_at>=s.created_at)
  ), unambiguous AS (
   SELECT min(category_id::text)::uuid AS category_id FROM retained
   GROUP BY service HAVING count(DISTINCT category_id)=1
  )
  SELECT coalesce((SELECT array_agg(DISTINCT category_id) FROM unambiguous),ARRAY[]::uuid[]),
    coalesce((SELECT array_agg(skill) FROM unnest(v_saved_skills) skill
      WHERE NOT EXISTS(SELECT 1 FROM retained r WHERE r.service=skill)),ARRAY[]::text[])
  INTO v_retained_ids,v_unmapped_labels;
 ELSE
 FOREACH v_skill IN ARRAY v_saved_skills LOOP
   v_skill:=btrim(COALESCE(v_skill,''));
   IF char_length(v_skill) NOT BETWEEN 3 AND 120 THEN
     v_unmapped_labels:=array_append(v_unmapped_labels,v_skill);
     CONTINUE;
   END IF;
   v_norm:=private.taxonomy_normalize_v1(v_skill);
   SELECT count(DISTINCT c.id),min(c.id::text)::uuid
      INTO v_match_count,v_cat_id
   FROM private.work_taxonomy_categories c
   WHERE c.state='ESTABLISHED'
     AND EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
       WHERE m.category_id=c.id)
     AND (c.canonical_key=v_norm OR EXISTS(
       SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=c.id AND a.normalized_key=v_norm));
   -- Retain only an ALREADY ACTIVE capability certified by this owner's
   -- saved review and successful binder. Natural wording is local to that
   -- signed service, never a global alias or permission to create/revive skills.
   -- Keep canonical/alias ambiguity fail-closed; fallback applies to no match.
   IF v_match_count=0 THEN
     SELECT count(DISTINCT c.id),min(c.id::text)::uuid
       INTO v_match_count,v_cat_id
     FROM private.work_taxonomy_worker_capabilities cap
     JOIN private.taxonomy_confirmed_worker_modes_v1 mode
       ON mode.worker_account_id=cap.worker_account_id AND mode.category_id=cap.category_id
     JOIN private.work_taxonomy_categories c ON c.id=cap.category_id
     JOIN private.work_taxonomy_category_modes cm
       ON cm.category_id=c.id AND cm.execution_scope=mode.execution_scope
     JOIN private.worker_ai_saves saved
       ON saved.account_id=mode.worker_account_id AND saved.review_id=mode.source_review_id
       AND saved.client_request_id=mode.source_request_key
     JOIN private.work_taxonomy_worker_bindings_v1 binding
       ON binding.owner_account_id=saved.account_id AND binding.source_review_id=saved.review_id
       AND binding.request_key=saved.client_request_id AND binding.profile_id=v_profile_id
     JOIN private.worker_ai_reviews review
       ON review.id=saved.review_id AND review.account_id=saved.account_id
     JOIN private.work_taxonomy_review_batches_v1 batch
       ON batch.owner_account_id=saved.account_id AND batch.request_key=saved.client_request_id
       AND batch.source_review_id=saved.review_id AND batch.purpose='WORKER_CAPABILITY'
     CROSS JOIN LATERAL jsonb_array_elements(batch.plans) WITH ORDINALITY plan(value,ord)
     WHERE cap.worker_account_id=p_account_id AND cap.excluded IS FALSE
       AND cap.origin='WORKER_CONFIRMED' AND mode.active IS TRUE
       AND mode.confirmed_at=cap.confirmed_at AND mode.confirmed_at=binding.bound_at
       AND c.state='ESTABLISHED' AND private.taxonomy_category_path_valid_v1(c.id)
       AND binding.result->>'status'='BOUND_WORKER_SERVICES'
       AND saved.receipt->>'profileId'=v_profile_id::text
       AND saved.receipt->>'profileStatus'='ACTIVE'
       AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
       AND saved.created_at<=review.expires_at
       AND review.envelope->>'profileId'=v_profile_id::text
       AND review.envelope->'canAccept'='true'::jsonb
       AND review.envelope->>'classificationState'='READY'
       AND review.envelope->'classificationCandidates'=batch.plans
       AND review.envelope->>'displayedContentDigest'=batch.review_digest
       AND batch.review_digest=encode(extensions.digest(
         ((review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',review.base_hash))::text,'sha256'),'hex')
       AND batch.result->>'status'='COMMITTED'
       AND batch.result->'requiresBinding'='true'::jsonb
       AND plan.value->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
       AND plan.value->>'categoryId'=c.id::text
       AND plan.value->>'mode'=mode.execution_scope
       AND private.taxonomy_normalize_v1(plan.value->>'service')=v_norm
       AND plan.value ? 'categoryLabel' AND plan.value ? 'categoryParentId'
       AND c.label IS NOT DISTINCT FROM plan.value->>'categoryLabel'
       AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)
           IS NOT DISTINCT FROM plan.value->'categoryParentId'
       AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
         WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
       AND batch.result->'items'->(plan.ord::integer-1)->>'categoryId'=c.id::text
       AND batch.result->'items'->(plan.ord::integer-1)->>'mode'=mode.execution_scope
       AND private.taxonomy_normalize_v1(batch.result->'items'->(plan.ord::integer-1)->>'service')=v_norm
       AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(review.envelope#>'{profile,skills}') skill(value)
         WHERE private.taxonomy_normalize_v1(skill.value)=v_norm)
       AND EXISTS(SELECT 1 FROM jsonb_array_elements(review.envelope->'reviewedServiceModes') consent(value)
         WHERE private.taxonomy_normalize_v1(consent.value->>'service')=v_norm
           AND consent.value->>'mode'=mode.execution_scope);
   END IF;
   IF v_match_count<>1 OR v_cat_id IS NULL THEN
     v_unmapped_labels:=array_append(v_unmapped_labels,v_skill);
     CONTINUE;
   END IF;
   IF NOT v_cat_id=ANY(v_retained_ids) THEN
     v_retained_ids:=array_append(v_retained_ids,v_cat_id);
   END IF;
 END LOOP;
 END IF;
 -- Explicitly removed or now-ambiguous worker services lose existing legacy
 -- eligibility and related opt-ins. Retained rows are NOT refreshed/revived.
 UPDATE private.work_taxonomy_worker_capabilities w
 SET excluded=true,allow_related_offers=false,updated_at=statement_timestamp()
 WHERE w.worker_account_id=p_account_id
   AND NOT (w.category_id=ANY(v_retained_ids))
   AND (NOT w.excluded OR w.allow_related_offers);
 GET DIAGNOSTICS v_revoked=ROW_COUNT;
 DELETE FROM private.work_taxonomy_related_acceptances a
 WHERE a.worker_account_id=p_account_id
   AND NOT (a.source_category_id=ANY(v_retained_ids));
 GET DIAGNOSTICS v_revoked_acceptances=ROW_COUNT;
 -- Deliberately NO requeue: Save is not a taxonomy binder receipt. A signed
 -- reconciler may later schedule matching only after both sides are bound.
 RETURN jsonb_build_object(
   'success',true,'workerAccountId',p_account_id,
   'assignedCount',0,'assignedCategoryIds','[]'::jsonb,
   'retainedExistingCategoryCount',cardinality(v_retained_ids),
   'retainedExistingCategoryIds',to_jsonb(v_retained_ids),
   'revokedCount',v_revoked,
   'revokedRelatedAcceptances',v_revoked_acceptances,
   'unmappedSkillLabels',to_jsonb(v_unmapped_labels),
   'openNeedsRequeued',0,
   'newCapabilityAuthority','NONE',
   'notificationAuthority','NONE'
 );
END $function$;
-- Existing AFTER INSERT binding trigger is the single V2 queue entry.
CREATE OR REPLACE FUNCTION private.taxonomy_signed_binding_requeue_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_valid boolean:=false;
BEGIN
  IF TG_OP<>'INSERT'
    OR NEW.result->>'dispatchAuthority'<>'NONE'
    OR NEW.result->>'notificationAuthority'<>'NONE' THEN
    RETURN NEW;
  END IF;
  IF TG_TABLE_NAME='work_taxonomy_need_bindings_v1' THEN
    IF NEW.result->>'status'<>'BOUND_NEED_REVISION' THEN RETURN NEW; END IF;
    -- Recheck CURRENT requester revision and category. The binder holds the
    -- same Need row lock and has just inserted the signed snapshot.
    SELECT EXISTS(
      SELECT 1 FROM public.needs n
      JOIN private.work_taxonomy_need_snapshots snap
        ON snap.need_id=n.id AND snap.need_revision=n.revision
       AND snap.category_id=n.category_id
      WHERE n.id=NEW.need_id AND n.requester_account_id=NEW.owner_account_id
        AND n.revision=NEW.need_revision AND n.category_id=NEW.category_id
        AND n.status IN ('PUBLISHED','SELECTION')
        AND n.remaining_search_closed_at IS NULL
        AND (n.response_deadline IS NULL OR n.response_deadline>statement_timestamp())
        AND snap.reviewed_by_requester AND snap.classification_state='CONFIRMED'
    ) INTO v_valid;
    IF v_valid THEN
      -- Requeue, not dispatch. The next scheduler tick still enforces every
      -- signed service/scope, capacity, area, time, budget and duplicate gate.
      PERFORM private.enqueue_dispatch(NEW.need_id,statement_timestamp());
    END IF;
  ELSIF TG_TABLE_NAME='work_taxonomy_worker_bindings_v1' THEN
    IF coalesce(NEW.result->>'status','') NOT IN ('BOUND_WORKER_SERVICES','BOUND_WORKER_SERVICES_V2') THEN RETURN NEW; END IF;
    IF NEW.result->>'status'='BOUND_WORKER_SERVICES_V2' AND NOT EXISTS(
      SELECT 1 FROM private.worker_ai_saves s
      JOIN private.work_taxonomy_review_batches_v1 b
       ON b.owner_account_id=s.account_id AND b.request_key=s.client_request_id
       AND b.source_review_id=s.review_id AND b.purpose='WORKER_CAPABILITY'
      WHERE s.account_id=NEW.owner_account_id AND s.review_id=NEW.source_review_id
       AND s.client_request_id=NEW.request_key AND s.receipt->>'profileId'=NEW.profile_id::text
       AND s.receipt->>'profileStatus'='ACTIVE'
       AND s.receipt->'authoritative'='true'::jsonb AND s.receipt->'saved'='true'::jsonb
       AND b.catalog_version=NEW.catalog_version
       AND b.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND b.result->>'status'='COMMITTED_V2'
    ) THEN RETURN NEW; END IF;
    SELECT EXISTS(
      SELECT 1 FROM public.app_profiles p
      JOIN private.taxonomy_confirmed_worker_modes_v1 m
        ON m.worker_account_id=p.account_id
       AND m.source_review_id=NEW.source_review_id
       AND m.source_request_key=NEW.request_key
       AND m.active
      WHERE p.id=NEW.profile_id AND p.account_id=NEW.owner_account_id
        AND p.kind='WORKER' AND p.profile_status='ACTIVE'
    ) INTO v_valid;
    IF v_valid THEN
      -- Existing bounded/idempotent world-scoped requeue (max 200 Need rows).
      -- Nothing here grants an ability or emits a notification.
      PERFORM private.requeue_open_needs_for_worker_v5(NEW.owner_account_id);
    END IF;
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Queue failures must never undo a verified owner Save/UUID receipt.
  -- Only a sanitized SQLSTATE; no account IDs, addresses, skills or task text.
  RAISE LOG 'TAXONOMY_BOUND_REQUEUE_FAILED:%',SQLSTATE;
  RETURN NEW;
END
$function$;
COMMIT;
