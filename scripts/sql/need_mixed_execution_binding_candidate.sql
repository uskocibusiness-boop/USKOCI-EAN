-- SOURCE ONLY. The upstream fact/review/save/batch writer, application, privacy
-- and reader changes must be qualified together. Extends the existing binder.
BEGIN;
DO $source_only$ BEGIN RAISE EXCEPTION 'NEED_MIXED_EXECUTION_SOURCE_ONLY'; END $source_only$;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';
DO $mixed_binding$
DECLARE target regprocedure:=to_regprocedure('public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)');
  original jsonb; d text; patch text[];
BEGIN
  IF to_regprocedure('private.need_execution_scopes_v1(text,boolean)') IS NULL THEN
    RAISE EXCEPTION 'MIXED_BINDING_FOUNDATION_REQUIRED';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v'
    AND p.proconfig=ARRAY['search_path=pg_catalog, private']::text[] AND p.prosecdef
    AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}')
      IS DISTINCT FROM 'fa0873f285473eb513bdae1302157569'
  THEN RAISE EXCEPTION 'MIXED_BINDING_PREIMAGE_DRIFT'; END IF;
  SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
  FOREACH patch SLICE 1 IN ARRAY ARRAY[
    ARRAY[$old$v_batch.result->>'status'<>'COMMITTED'$old$,$new$v_batch.result->>'status' IS DISTINCT FROM 'COMMITTED'$new$],
    ARRAY[$old$v_review.envelope->>'classificationState'<>'READY'$old$,$new$v_review.envelope->>'classificationState' IS DISTINCT FROM 'READY'$new$],
    ARRAY[$old$ IF v_expected_digest<>v_batch.review_digest THEN$old$,$new$ IF v_expected_digest IS DISTINCT FROM v_batch.review_digest THEN$new$],
    ARRAY[$old$ v_expected_digest text;v_result jsonb;$old$,$new$ v_expected_digest text;v_result jsonb;
 v_wanted text[];v_seen text[]:=ARRAY[]::text[];v_idx integer;v_count integer;v_item_category uuid;
 v_signed_geography jsonb;v_signed_remote jsonb;v_remote_handoff jsonb;v_signed_handoff jsonb;$new$],
    ARRAY[$old$   OR jsonb_typeof(v_batch.result->'items')<>'array'
   OR jsonb_array_length(v_batch.result->'items')<>1 THEN$old$,$new$   OR jsonb_typeof(v_batch.result->'items') IS DISTINCT FROM 'array'
   OR jsonb_typeof(v_batch.plans) IS DISTINCT FROM 'array'
   OR jsonb_array_length(v_batch.result->'items') NOT BETWEEN 1 AND 2
   OR jsonb_array_length(v_batch.plans) IS DISTINCT FROM jsonb_array_length(v_batch.result->'items') THEN$new$],
    ARRAY[$old$   OR jsonb_array_length(coalesce(v_review.envelope->'classificationCandidates','[]'::jsonb))<>1 THEN$old$,$new$   OR v_review.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb THEN$new$],
    ARRAY[$old$ v_plan:=v_batch.plans->0;
 v_item:=v_batch.result->'items'->0;
 IF v_plan->>'mode' IS DISTINCT FROM v_item->>'mode'
   OR private.taxonomy_normalize_v1(v_plan->>'service')
      IS DISTINCT FROM private.taxonomy_normalize_v1(v_item->>'service')
   OR v_plan->>'action' NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
 THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RECEIPT_INVALID' USING errcode='42501'; END IF;
 v_category:=(v_item->>'categoryId')::uuid;
 v_category_version:=v_batch.catalog_version;$old$,$new$ v_category_version:=v_batch.catalog_version;$new$],
    ARRAY[$old$ v_scope:=private.taxonomy_execution_scope_v1(v_need.execution_location_mode);
 IF v_scope IS NULL OR v_scope<>v_item->>'mode'
   OR private.taxonomy_normalize_v1(v_need.category)
      <>private.taxonomy_normalize_v1(v_item->>'service')
 THEN RAISE EXCEPTION 'NEED_BINDER_SERVICE_OR_MODE_STALE' USING errcode='PT409'; END IF;
 -- Both public projection and routing were saved from the same signed fact.
 IF (v_scope='REMOTE' AND NOT private.taxonomy_handoff_valid_v1(v_plan->'handoff'))
    OR (SELECT d.handoff FROM public.need_requirement_details d WHERE d.need_id=p_need_id)
      IS DISTINCT FROM v_plan->'handoff' THEN
   RAISE EXCEPTION 'NEED_BINDER_HANDOFF_STALE' USING errcode='PT409';
 END IF;
 PERFORM 1 FROM private.work_taxonomy_categories c
  JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
  WHERE c.id=v_category AND c.state='ESTABLISHED' AND m.execution_scope=v_scope;
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RETIRED' USING errcode='42501'; END IF;$old$,$new$ v_wanted:=private.need_execution_scopes_v1(v_need.execution_location_mode,v_need.accepts_remote);
 v_count:=jsonb_array_length(v_batch.plans);
 -- The reviewed geography and public fact must agree with the saved row.
 -- Absence remains the legacy single-mode encoding; no flag can widen it.
 v_signed_remote:=v_review.envelope#>'{location,geography,acceptsRemote}';
 IF v_need.accepts_remote THEN
   SELECT count(*),max((f->'value')::text)::jsonb INTO v_count,v_signed_geography
   FROM jsonb_array_elements(v_review.envelope->'publicProjection') f
   WHERE f->>'key'='need.task_geography' AND f->>'status'<>'UNKNOWN';
   IF v_count<>1 OR v_signed_remote IS DISTINCT FROM 'true'::jsonb
     OR v_signed_geography IS DISTINCT FROM v_review.envelope#>'{location,geography}'
     OR v_signed_geography->>'mode' IS DISTINCT FROM v_need.execution_location_mode THEN
     RAISE EXCEPTION 'NEED_BINDER_SCOPE_REVIEW_REQUIRED' USING errcode='42501';
   END IF;
 ELSIF (v_signed_remote IS NOT NULL AND v_signed_remote IS DISTINCT FROM 'false'::jsonb)
   OR EXISTS (SELECT 1 FROM jsonb_array_elements(coalesce(v_review.envelope->'publicProjection','[]'::jsonb)) f
       WHERE f->>'key'='need.task_geography' AND f->>'status'<>'UNKNOWN' AND f#>'{value,acceptsRemote}' IS NOT NULL
       AND f#>'{value,acceptsRemote}' IS DISTINCT FROM 'false'::jsonb) THEN
   RAISE EXCEPTION 'NEED_BINDER_SCOPE_REVIEW_REQUIRED' USING errcode='42501';
 END IF;
 v_count:=jsonb_array_length(v_batch.plans);
 IF cardinality(v_wanted) IS DISTINCT FROM v_count OR v_count NOT BETWEEN 1 AND 2 THEN
   RAISE EXCEPTION 'NEED_BINDER_SERVICE_OR_MODE_STALE' USING errcode='PT409'; END IF;
 FOR v_idx IN 0..v_count-1 LOOP
   v_plan:=v_batch.plans->v_idx; v_item:=v_batch.result->'items'->v_idx;
   v_scope:=v_plan->>'mode'; v_item_category:=(v_item->>'categoryId')::uuid;
   IF v_scope IS NULL OR NOT v_scope=ANY(v_wanted) OR v_scope=ANY(v_seen)
      OR v_scope IS DISTINCT FROM v_item->>'mode' OR v_item_category IS NULL
      OR private.taxonomy_normalize_v1(v_plan->>'service') IS NULL
      OR private.taxonomy_normalize_v1(v_plan->>'service') IS DISTINCT FROM private.taxonomy_normalize_v1(v_item->>'service')
      OR private.taxonomy_normalize_v1(v_need.category) IS DISTINCT FROM private.taxonomy_normalize_v1(v_item->>'service')
      OR coalesce(v_plan->>'action','') NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
      OR (v_category IS NOT NULL AND v_category IS DISTINCT FROM v_item_category)
   THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RECEIPT_INVALID' USING errcode='42501'; END IF;
   v_category:=v_item_category; v_seen:=array_append(v_seen,v_scope);
   IF v_scope='REMOTE' THEN
     IF NOT coalesce(private.taxonomy_handoff_valid_v1(v_plan->'handoff'),false) THEN
       RAISE EXCEPTION 'NEED_BINDER_HANDOFF_STALE' USING errcode='PT409'; END IF;
     v_remote_handoff:=v_plan->'handoff';
   ELSIF v_plan->'handoff' IS NOT NULL THEN
     RAISE EXCEPTION 'NEED_BINDER_HANDOFF_STALE' USING errcode='PT409';
   END IF;
   PERFORM 1 FROM private.work_taxonomy_categories c
    JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
    WHERE c.id=v_category AND c.state='ESTABLISHED' AND m.execution_scope=v_scope;
   IF NOT FOUND THEN RAISE EXCEPTION 'NEED_BINDER_CATEGORY_RETIRED' USING errcode='42501'; END IF;
 END LOOP;
 IF v_need.accepts_remote THEN
   SELECT count(*),max((f->'value')::text)::jsonb INTO v_count,v_signed_handoff
   FROM jsonb_array_elements(v_review.envelope->'publicProjection') f
   WHERE f->>'key'='need.handoff' AND f->>'status'<>'UNKNOWN';
   IF v_count<>1 OR v_signed_handoff IS DISTINCT FROM v_remote_handoff THEN
     RAISE EXCEPTION 'NEED_BINDER_HANDOFF_STALE' USING errcode='PT409'; END IF;
 END IF;
 IF (SELECT d.handoff FROM public.need_requirement_details d WHERE d.need_id=p_need_id)
    IS DISTINCT FROM v_remote_handoff THEN
   RAISE EXCEPTION 'NEED_BINDER_HANDOFF_STALE' USING errcode='PT409'; END IF;$new$],
    ARRAY[$old$   source,classification_state,original_category)
 VALUES(p_need_id,p_need_revision,v_category,v_category_version,true,
   'OWNER_REVIEWED_BATCH','CONFIRMED',v_need.category);$old$,$new$   source,classification_state,original_category,execution_scopes)
 VALUES(p_need_id,p_need_revision,v_category,v_category_version,true,
   'OWNER_REVIEWED_BATCH','CONFIRMED',v_need.category,CASE WHEN v_need.accepts_remote THEN v_wanted ELSE NULL END);$new$]
  ] LOOP
    IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN
      RAISE EXCEPTION 'MIXED_BINDING_ANCHOR_DRIFT'; END IF;
    d:=replace(d,patch[1],patch[2]);
  END LOOP;
  EXECUTE d;
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
    RAISE EXCEPTION 'MIXED_BINDING_METADATA_DRIFT'; END IF;
END $mixed_binding$;
COMMIT;
