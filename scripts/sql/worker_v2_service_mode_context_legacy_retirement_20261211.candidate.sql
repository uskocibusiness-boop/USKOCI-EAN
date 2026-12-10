-- SOURCE ONLY. Typed ROOT Worker context only. Integrate with signed V2
-- review/Save/activation package and rebaseline current-schema, R10, fresh/upgrade.
-- Removes V1 saved identity, prior-DRAFT replay and resolved-hint inference.
DO $source_only$ BEGIN
  RAISE EXCEPTION 'WORKER_V2_CONTEXT_SOURCE_ONLY_R10_REQUIRED';
END $source_only$;

BEGIN;
DO $preimage$ BEGIN
  IF md5(pg_get_functiondef('private.worker_ai_service_mode_context_v1(uuid,uuid)'::regprocedure))
      IS DISTINCT FROM '5a9ad6ac5c1e448a9eb46de3e30175e2' THEN
    RAISE EXCEPTION 'WORKER_V2_CONTEXT_PREIMAGE_MISMATCH';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories
      WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
    RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED';
  END IF;
END $preimage$;

CREATE OR REPLACE FUNCTION private.worker_ai_service_mode_context_v1(p_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_session private.worker_ai_sessions; v_profile_id uuid;
 v_source text;
 v_saved_services jsonb:='[]';v_draft_services jsonb:='[]';v_unresolved jsonb:='[]';
 v_prior_draft jsonb:='[]';
 v_profile_status text;

BEGIN
 SELECT * INTO v_session FROM private.worker_ai_sessions
 WHERE account_id=p_account_id AND conversation_id=p_conversation_id;
 IF NOT FOUND OR v_session.base_hash IS DISTINCT FROM private.worker_ai_source_hash(p_account_id)
    OR jsonb_typeof(v_session.candidate->'skills') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'WORKER_AI_NOT_EDITABLE' USING errcode='55000'; END IF;
 v_profile_id:=v_session.profile_id;
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000';
 END IF;
 SELECT p.profile_status INTO v_profile_status FROM public.app_profiles p
 WHERE p.id=v_profile_id AND p.account_id=p_account_id AND p.kind='WORKER';
 -- Read durable signed choices for independently surviving services. V2 DRAFT
 -- Save has a real binding too: this is persisted intent, NOT ACTIVE status
 -- or matching permission. The actual fit still requires an ACTIVE profile.
 -- A newer pending addition is not authority to erase an older bound service.
 -- Source hash above still ties this context to the current owned profile.
 WITH names AS (
  SELECT skill AS service,private.taxonomy_normalize_v1(skill) AS service_key
  FROM jsonb_array_elements_text(v_session.candidate->'skills') n(skill)
  WHERE EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=v_profile_id
    AND p.account_id=p_account_id AND p.kind='WORKER'
    AND p.profile_status IN ('ACTIVE','DRAFT')
    AND (SELECT count(*) FROM unnest(p.skills) saved_skill
      WHERE private.taxonomy_normalize_v1(saved_skill)=private.taxonomy_normalize_v1(skill))=1)
 ), saved AS (
  SELECT s.*,r.envelope FROM private.worker_ai_saves s
  JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
  WHERE s.account_id=p_account_id AND s.receipt->>'profileId'=v_profile_id::text
   AND r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
   AND (v_profile_status='ACTIVE' OR (v_profile_status='DRAFT'
     AND s.receipt->>'profileStatus'='DRAFT'
     AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer
       WHERE newer.account_id=p_account_id AND newer.receipt->>'profileId'=v_profile_id::text
         AND newer.review_id<>s.review_id AND newer.created_at>=s.created_at)))
   AND (EXISTS(
    SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m WHERE m.worker_account_id=p_account_id
     AND m.active AND m.source_review_id=s.review_id AND m.source_request_key=s.client_request_id))
   AND s.receipt->>'accountId'=p_account_id::text AND s.receipt->>'reviewId'=r.id::text
   AND s.receipt->'saved'='true'::jsonb AND s.receipt->'authoritative'='true'::jsonb
   AND r.envelope->>'profileId'=v_profile_id::text AND r.envelope->>'accountId'=p_account_id::text
   AND r.envelope->>'reviewId'=r.id::text AND r.envelope->'canAccept'='true'::jsonb
   AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
   AND r.envelope->>'displayedContentDigest'=encode(extensions.digest(
     ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')

 ), bound AS (
  SELECT n.service,m.execution_scope AS mode,m.handoff,c.id AS category_id
  FROM names n JOIN private.work_taxonomy_categories c ON c.state='ESTABLISHED'
  JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
  JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id=c.id AND m.execution_scope=cm.execution_scope
   AND m.worker_account_id=p_account_id AND m.active
  JOIN private.work_taxonomy_worker_capabilities cap ON cap.category_id=c.id AND cap.worker_account_id=p_account_id
   AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED' AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
  JOIN saved s ON s.review_id=m.source_review_id AND s.client_request_id=m.source_request_key
   AND s.envelope->>'classificationState'='READY'
  JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=p_account_id
   AND b.profile_id=v_profile_id AND b.source_review_id=s.review_id AND b.request_key=s.client_request_id
   AND b.bound_at=m.confirmed_at AND b.bound_at>=s.created_at
   AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
   AND b.result->>'workerProfileId'=v_profile_id::text
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=p_account_id
   AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id AND batch.purpose='WORKER_CAPABILITY'
   AND batch.result->>'status'='COMMITTED_V2'
   AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2'
   AND batch.result->'requiresBinding'='true'::jsonb
   AND batch.catalog_version=b.catalog_version AND batch.plans=s.envelope->'classificationCandidates'
   AND batch.review_digest=s.envelope->>'displayedContentDigest'
   AND jsonb_typeof(batch.plans)='array' AND jsonb_typeof(batch.result->'items')='array'
   AND b.result->'serviceModeCount'=to_jsonb(jsonb_array_length(batch.plans))
   AND jsonb_array_length(batch.result->'items')=jsonb_array_length(batch.plans)
   AND jsonb_array_length(s.envelope->'reviewedServiceModes')=jsonb_array_length(batch.plans)
  WHERE m.execution_scope IN ('ON_SITE','REMOTE')
   AND EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice
    WHERE choice.worker_profile_id=v_profile_id AND choice.worker_account_id=p_account_id
     AND choice.consent_source='EXPLICIT_PROFILE_REVIEW' AND choice.confirmed_at IS NOT NULL
     AND m.execution_scope=ANY(choice.modes))
   -- Compare the saved service key, preserving n.service for display. Formatting
   -- changes are not a new skill; arbitrary synonyms still require signed IDs.
   AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(s.envelope#>'{profile,skills}') skill(value)
     WHERE private.taxonomy_normalize_v1(skill.value)=n.service_key)
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(s.envelope->'reviewedServiceModes') selected(value)
     WHERE private.taxonomy_normalize_v1(selected.value->>'service')=n.service_key
       AND selected.value->>'mode'=m.execution_scope)
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.result->'items') result(value)
     WHERE private.taxonomy_normalize_v1(result.value->>'service')=n.service_key
       AND result.value->>'mode'=m.execution_scope AND result.value->>'categoryId'=c.id::text)
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.plans) plan WHERE private.taxonomy_normalize_v1(plan->>'service')=n.service_key
    AND plan->>'mode'=m.execution_scope AND (plan->'handoff') IS NOT DISTINCT FROM m.handoff)
   AND (m.handoff IS NULL OR (m.execution_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(m.handoff)))
   AND (SELECT count(*) FROM names same WHERE same.service_key=n.service_key)=1
   -- Saved authority is the signed V2 canonical ID and frozen path.
   AND c.node_kind='SERVICE'
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.result->'items') item
    JOIN private.taxonomy_service_path_witness_v2(c.id,m.execution_scope) path
      ON path.depth=0 AND path.category_id=c.id AND path.mode_supported
    WHERE item->>'service'=n.service AND item->>'mode'=m.execution_scope
      AND item->>'categoryId'=c.id::text AND item->'handoff' IS NOT DISTINCT FROM m.handoff
      AND (item->>'pathFingerprint'=path.path_fingerprint OR item->'scopeWitness' @> jsonb_build_array(
        jsonb_build_object('categoryId',c.id,'pathFingerprint',path.path_fingerprint))))

 ) SELECT coalesce(jsonb_agg(DISTINCT (jsonb_build_object('service',service,'mode',mode,
   'categoryId',category_id)||CASE WHEN handoff IS NOT NULL THEN jsonb_build_object('handoff',handoff)
     ELSE '{}'::jsonb END)),'[]'::jsonb) INTO v_saved_services FROM bound;


 -- Latest current-source hints are separate proposals. Even an exact category
 -- and mode here are not saved consent and must never replace the baseline.
 v_source:=encode(extensions.digest(convert_to(
   v_session.candidate::text||'|'||v_session.revision::text||'|'||v_session.base_hash,'UTF8'),'sha256'),'hex');
 -- A typed receipt is still draft intent. Preserve the actual proposal (including
   -- a new path without an ID), never route it through the retired leaf resolver.
   -- The Edge revalidates against the current snapshot before carrying it forward.
   SELECT coalesce(jsonb_agg(jsonb_build_object(
      'service',p->>'service','mode',p->>'mode','categoryId',p->'categoryId','proposal',p-'handoff')
      ||CASE WHEN p?'handoff' THEN jsonb_build_object('handoff',p->'handoff') ELSE '{}'::jsonb END),'[]'::jsonb)
     INTO v_prior_draft
   FROM private.work_taxonomy_gemini_turn_hints_v1 h
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(h.proposals)='array' THEN h.proposals ELSE '[]'::jsonb END) p
   WHERE h.id=(SELECT latest.id FROM private.work_taxonomy_gemini_turn_hints_v1 latest
     WHERE latest.purpose='WORKER_CAPABILITY' AND latest.account_id=p_account_id
       AND latest.conversation_id=p_conversation_id AND latest.source_fingerprint=v_source
     ORDER BY latest.created_at DESC,latest.id DESC LIMIT 1)
     AND h.catalog_resolution->>'schema'='CATALOG_CAPTURE_V2'
     AND h.catalog_resolution->>'state'='RESOLVED'
     AND p->>'schema'='CATALOG_PROPOSAL_V2'
     AND p->>'catalogFingerprint'=h.catalog_resolution->>'catalogFingerprint'
     AND p->'version'=to_jsonb(h.catalog_version)
     AND p->>'mode' IN ('ON_SITE','REMOTE')
     AND (v_session.candidate->'skills') ? (p->>'service');
   IF jsonb_array_length(v_prior_draft)>0 THEN v_draft_services:=v_prior_draft; END IF;
 SELECT coalesce(jsonb_agg(value ORDER BY value->>'service',value->>'mode',value->>'categoryId'),'[]'::jsonb)
 INTO v_saved_services FROM (SELECT DISTINCT value FROM jsonb_array_elements(v_saved_services)) rows;
 SELECT coalesce(jsonb_agg(value ORDER BY value->>'service',value->>'mode',value->>'categoryId'),'[]'::jsonb)
 INTO v_draft_services FROM (SELECT DISTINCT value FROM jsonb_array_elements(v_draft_services)) rows;
 SELECT coalesce(jsonb_agg(value ORDER BY value#>>'{}'),'[]'::jsonb) INTO v_unresolved
 FROM (SELECT DISTINCT skill.value FROM jsonb_array_elements(v_session.candidate->'skills') skill(value)
   WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_saved_services||v_draft_services) known(value)
     WHERE known.value->>'service'=skill.value#>>'{}')) unresolved;
 RETURN jsonb_build_object('schemaVersion','WORKER_SERVICE_MODE_CONTEXT_V1','revision',v_session.revision,
   'savedServices',v_saved_services,'draftServices',v_draft_services,'unresolvedServices',v_unresolved);
END $function$;
COMMIT;
