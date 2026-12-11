-- LAB-only source preimage stage 3/7; source SHA256 d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d

BEGIN;

SET LOCAL statement_timeout = '120s';

SET LOCAL lock_timeout = '5s';

SET LOCAL search_path = pg_catalog;

SET LOCAL check_function_bodies = off;

DO $lab_guard$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT designation FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 2
    OR (2 > 0 AND NOT EXISTS (
      SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage = 2 AND source_sha256 = 'd761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d'
    ))
    OR EXISTS (SELECT 1 FROM uskoci_lab.replay_progress WHERE stage = 3)
  THEN RAISE EXCEPTION 'LAB_REPLAY_WRONG_TARGET_OR_ORDER'; END IF;
  IF EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_REPLAY_EXTERNAL_STATE_CHANGED'; END IF;
END $lab_guard$;

CREATE OR REPLACE FUNCTION private.worker_ai_service_mode_context_v1(p_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_session private.worker_ai_sessions; v_profile_id uuid;
 v_item jsonb; v_projection jsonb; v_hints jsonb; v_source text; v_turn_resolved boolean:=false;
 v_saved_services jsonb:='[]';v_draft_services jsonb:='[]';v_unresolved jsonb:='[]';
 v_prior_review jsonb;v_prior_draft jsonb:='[]';v_prior_valid boolean:=false;
 v_typed boolean;v_profile_status text;

BEGIN
 SELECT * INTO v_session FROM private.worker_ai_sessions
 WHERE account_id=p_account_id AND conversation_id=p_conversation_id;
 IF NOT FOUND OR v_session.base_hash IS DISTINCT FROM private.worker_ai_source_hash(p_account_id)
    OR jsonb_typeof(v_session.candidate->'skills') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'WORKER_AI_NOT_EDITABLE' USING errcode='55000'; END IF;
 v_profile_id:=v_session.profile_id;
 v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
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
    AND (p.profile_status='ACTIVE' OR (v_typed AND p.profile_status='DRAFT'))
    AND (SELECT count(*) FROM unnest(p.skills) saved_skill
      WHERE private.taxonomy_normalize_v1(saved_skill)=private.taxonomy_normalize_v1(skill))=1)
 ), saved AS (
  SELECT s.*,r.envelope FROM private.worker_ai_saves s
  JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
  WHERE s.account_id=p_account_id AND s.receipt->>'profileId'=v_profile_id::text
   AND (v_profile_status='ACTIVE' OR (v_typed AND v_profile_status='DRAFT'
     AND s.receipt->>'profileStatus'='DRAFT'
     AND r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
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
   AND b.result->>'status'=(CASE WHEN s.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
     THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END)
   AND b.result->>'workerProfileId'=v_profile_id::text
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=p_account_id
   AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id AND batch.purpose='WORKER_CAPABILITY'
   AND batch.result->>'status'=(CASE WHEN s.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
     THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
   AND (s.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' OR batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2')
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
   AND (
    -- A V2 saved identity is the same signed canonical ID and frozen path,
    -- not a new lexical guess. Selectable parents remain selectable.
    (s.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2' AND c.node_kind='SERVICE'
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.result->'items') item
      JOIN private.taxonomy_service_path_witness_v2(c.id,m.execution_scope) path ON path.depth=0 AND path.category_id=c.id AND path.mode_supported
      WHERE item->>'service'=n.service AND item->>'mode'=m.execution_scope
       AND item->>'categoryId'=c.id::text AND item->'handoff' IS NOT DISTINCT FROM m.handoff
       AND (item->>'pathFingerprint'=path.path_fingerprint OR item->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',c.id,'pathFingerprint',path.path_fingerprint)))))
    OR (s.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' AND (
    -- Preserve exact/registered-alias resolution, including ambiguity refusal.
    ((c.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=c.id AND a.normalized_key=n.service_key))
     AND (SELECT count(*) FROM private.work_taxonomy_categories other WHERE other.state='ESTABLISHED'
      AND (other.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=other.id AND a.normalized_key=n.service_key)))=1)
    OR
    -- A local signed service may name an already-bound ID without a global alias.
    -- This branch only describes existing active authority; it never grants it.
    ((SELECT count(*) FROM private.work_taxonomy_categories other WHERE other.state='ESTABLISHED'
      AND (other.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=other.id AND a.normalized_key=n.service_key)))=0
     AND s.receipt->>'profileStatus'='ACTIVE'
     AND private.taxonomy_category_path_valid_v1(c.id)
     AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
       WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.plans) WITH ORDINALITY plan(value,ord)
       WHERE plan.value->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
        AND private.taxonomy_normalize_v1(plan.value->>'service')=n.service_key AND plan.value->>'mode'=m.execution_scope
        AND (plan.value->'handoff') IS NOT DISTINCT FROM m.handoff
        AND plan.value->>'categoryId'=c.id::text
        AND jsonb_typeof(plan.value->'categoryLabel')='string'
        AND c.label IS NOT DISTINCT FROM plan.value->>'categoryLabel'
        AND plan.value ? 'categoryParentId'
        AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)
            IS NOT DISTINCT FROM plan.value->'categoryParentId'
        AND batch.result->'items'->(plan.ord::integer-1)->>'categoryId'=c.id::text
        AND batch.result->'items'->(plan.ord::integer-1)->>'mode'=m.execution_scope
        AND private.taxonomy_normalize_v1(batch.result->'items'->(plan.ord::integer-1)->>'service')=n.service_key))
    ))
   )

 ) SELECT coalesce(jsonb_agg(DISTINCT (jsonb_build_object('service',service,'mode',mode,
   'categoryId',category_id)||CASE WHEN handoff IS NOT NULL THEN jsonb_build_object('handoff',handoff)
     ELSE '{}'::jsonb END)),'[]'::jsonb) INTO v_saved_services FROM bound;


 -- Reopen only the latest unchanged owned DRAFT Save as proposals. These rows
 -- stay draftServices: they grant no active capability or notification consent.
 IF NOT v_typed AND v_session.revision=0 AND v_session.candidate=private.worker_ai_initial(p_account_id)
   AND EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=v_profile_id
     AND p.account_id=p_account_id AND p.kind='WORKER' AND p.profile_status='DRAFT')
   AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=p_conversation_id)
   AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 h
     WHERE h.account_id=p_account_id AND h.conversation_id=p_conversation_id)
 THEN
   WITH latest AS (
     SELECT s.* FROM private.worker_ai_saves s WHERE s.account_id=p_account_id
       AND s.receipt->>'profileId'=v_profile_id::text
     ORDER BY s.created_at DESC,s.review_id DESC LIMIT 1
   )
   SELECT r.envelope INTO v_prior_review FROM latest s
   JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
   JOIN private.worker_ai_sessions prior ON prior.conversation_id=r.conversation_id
     AND prior.account_id=p_account_id AND prior.profile_id=v_profile_id
   JOIN public.ai_conversations conv ON conv.id=r.conversation_id
     AND conv.account_id=p_account_id AND conv.purpose='PROFILE' AND conv.status='COMPLETED'
   WHERE s.receipt->>'accountId'=p_account_id::text
     AND s.receipt->>'reviewId'=r.id::text AND s.receipt->>'conversationId'=r.conversation_id::text
     AND s.receipt->>'profileStatus'='DRAFT'
     AND s.receipt->'saved'='true'::jsonb AND s.receipt->'authoritative'='true'::jsonb
     AND r.envelope->>'accountId'=p_account_id::text AND r.envelope->>'profileId'=v_profile_id::text
     AND r.envelope->>'reviewId'=r.id::text AND r.envelope->>'conversationId'=r.conversation_id::text
     AND r.envelope->'revision'=to_jsonb(r.revision) AND prior.revision=r.revision
     AND prior.base_hash=v_session.base_hash AND prior.candidate=v_session.candidate
     AND prior.safety NOT IN ('BLOCK','REVIEW')
     AND r.envelope->'profile'=v_session.candidate
     AND r.envelope->'activate'='false'::jsonb AND r.envelope->'canAccept'='true'::jsonb
     AND r.envelope->>'classificationState'='READY'
     AND r.envelope->'classificationCatalogVersion'=
       (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
     AND r.envelope->>'classificationCatalogFingerprint'=private.taxonomy_admission_fingerprint_v1()
     AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
     AND r.envelope->>'displayedContentDigest'=encode(extensions.digest(
       ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
     AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves other WHERE other.account_id=p_account_id
       AND other.receipt->>'profileId'=v_profile_id::text AND other.created_at=s.created_at
       AND other.review_id<>s.review_id);
   IF jsonb_typeof(v_prior_review->'classificationCandidates')='array'
      AND jsonb_typeof(v_prior_review->'reviewedServiceModes')='array'
      AND jsonb_array_length(v_prior_review->'classificationCandidates') BETWEEN 1 AND 200
      AND jsonb_array_length(v_prior_review->'classificationCandidates')=
          jsonb_array_length(v_prior_review->'reviewedServiceModes')
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_session.candidate->'skills') skill
        WHERE (SELECT count(*) FROM jsonb_array_elements_text(v_session.candidate->'skills') other
          WHERE private.taxonomy_normalize_v1(other)=private.taxonomy_normalize_v1(skill))<>1)
   THEN
     v_prior_valid:=true;
     FOR v_item IN SELECT value FROM jsonb_array_elements(v_prior_review->'classificationCandidates') LOOP
       -- Exact/alias plans intentionally omit semantic label/parent witnesses.
       -- Re-run their exact projection; semantic synonyms retain signed IDs.
       v_projection:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',
         jsonb_build_array(v_item->>'service'),jsonb_build_array(jsonb_build_object(
           'service',v_item->>'service','mode',v_item->>'mode')));
       IF v_item->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
         OR v_item->>'mode' IS NULL OR v_item->>'mode' NOT IN ('ON_SITE','REMOTE')
         OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_session.candidate->'skills') skill
           WHERE skill=v_item->>'service')
         OR (SELECT count(*) FROM jsonb_array_elements(v_prior_review->'classificationCandidates') p
           WHERE p->>'service'=v_item->>'service' AND p->>'mode'=v_item->>'mode')<>1
         OR (SELECT count(*) FROM jsonb_array_elements(v_prior_review->'reviewedServiceModes') m
           WHERE m->>'service'=v_item->>'service' AND m->>'mode'=v_item->>'mode')<>1
         OR private.taxonomy_risk_triage_v1(v_item->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
         OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
           JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope=v_item->>'mode'
           WHERE c.id::text=v_item->>'categoryId' AND c.state='ESTABLISHED'
             AND ((v_projection->>'status'='READY'
               AND v_projection#>>'{classificationCandidates,0,categoryId}'=c.id::text)
              OR (v_item?'categoryParentId' AND c.label=v_item->>'categoryLabel'
               AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)=v_item->'categoryParentId'))
             AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE'
             AND private.taxonomy_category_path_valid_v1(c.id)
             AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
               WHERE child.parent_id=c.id AND child.state='ESTABLISHED'))
         OR (v_item?'handoff' AND (v_item->>'mode'<>'REMOTE'
           OR private.taxonomy_handoff_valid_v1(v_item->'handoff') IS NOT TRUE))
         OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_prior_review->'classificationCandidates') other
           WHERE other->>'categoryId'=v_item->>'categoryId' AND other->>'mode'=v_item->>'mode'
             AND other->'handoff' IS DISTINCT FROM v_item->'handoff')
       THEN v_prior_valid:=false;EXIT; END IF;
       v_prior_draft:=v_prior_draft||jsonb_build_array(jsonb_build_object(
         'service',v_item->>'service','mode',v_item->>'mode','categoryId',v_item->>'categoryId')
         ||CASE WHEN v_item?'handoff' THEN jsonb_build_object('handoff',v_item->'handoff') ELSE '{}'::jsonb END);
     END LOOP;
     IF v_prior_valid AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_session.candidate->'skills') skill
       WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_prior_draft) p WHERE p->>'service'=skill))
     THEN v_draft_services:=v_prior_draft; END IF;
   END IF;
 END IF;

 -- Latest current-source hints are separate proposals. Even an exact category
 -- and mode here are not saved consent and must never replace the baseline.
 v_source:=encode(extensions.digest(convert_to(
   v_session.candidate::text||'|'||v_session.revision::text||'|'||v_session.base_hash,'UTF8'),'sha256'),'hex');
 IF v_typed THEN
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
 ELSE
 SELECT h.proposals,coalesce(h.catalog_resolution->>'state'='RESOLVED',false) INTO v_hints,v_turn_resolved FROM private.work_taxonomy_turn_hints_resolved_v1 h
 WHERE h.purpose='WORKER_CAPABILITY' AND h.account_id=p_account_id
   AND h.conversation_id=p_conversation_id AND h.source_fingerprint=v_source
   AND h.catalog_version=(SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton=true)
 ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
 IF jsonb_typeof(v_hints)='array' THEN
   FOR v_item IN SELECT value FROM jsonb_array_elements(v_hints) LOOP
     IF v_item->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
        OR v_item->>'mode' NOT IN ('ON_SITE','REMOTE')
        OR v_item->>'categoryId' IS NULL
        OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_session.candidate->'skills') skill(value)
          WHERE skill.value=to_jsonb(v_item->>'service'))
        OR (SELECT count(*) FROM jsonb_array_elements(v_session.candidate->'skills') skill(value)
            WHERE private.taxonomy_normalize_v1(skill.value#>>'{}')=
                  private.taxonomy_normalize_v1(v_item->>'service'))<>1
     THEN CONTINUE; END IF;
     v_projection:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',
       jsonb_build_array(v_item->>'service'),jsonb_build_array(
         jsonb_build_object('service',v_item->>'service','mode',v_item->>'mode')));
     IF v_turn_resolved OR (v_projection->>'status'='READY'
        AND v_projection#>>'{classificationCandidates,0,categoryId}'=v_item->>'categoryId')
     THEN v_draft_services:=v_draft_services||jsonb_build_array(jsonb_build_object(
       'service',v_item->>'service','mode',v_item->>'mode','categoryId',v_item->>'categoryId')
        ||case when v_item ? 'handoff' then jsonb_build_object('handoff',v_item->'handoff') else '{}'::jsonb end);
     END IF;
   END LOOP;
 END IF;
 END IF;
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

CREATE OR REPLACE FUNCTION private.worker_ai_source(aid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('profile',to_jsonb(p)-ARRAY['worker_dispatch_eligible_since','worker_dispatch_clock_source'],'location',private.worker_location_document(p.id),
  'availability',private.worker_availability_document(p.id),'capacity',private.worker_capacity_document(p.id),
  'workAreas',private.worker_saved_areas_v1(aid))
 from public.app_profiles p where p.account_id=aid and p.kind='WORKER';
$function$;

CREATE OR REPLACE FUNCTION private.worker_ai_source_hash(aid uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(coalesce(private.worker_ai_source(aid),'null'::jsonb)::text,'sha256'),'hex');
$function$;

CREATE OR REPLACE FUNCTION private.worker_ai_turn_document(tid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('turnId',t.turn_id,'conversationId',t.conversation_id,'clientRequestId',t.client_request_id,
  'state',case when state='PROCESSING' and lease_expires_at<statement_timestamp() then 'UNKNOWN_OUTCOME' else state end,
  'attemptId',attempt_id,'retryAllowed',false,'authoritative',true)
 from private.worker_ai_turns t where turn_id=tid;
$function$;

CREATE OR REPLACE FUNCTION private.worker_ai_turn_recovery_v5(aid uuid, cid uuid, request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; t private.worker_ai_turns; parent_status text; editable boolean; present boolean;
begin
 select * into s from private.worker_ai_sessions where account_id=aid and conversation_id=cid;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 select status into parent_status from public.ai_conversations where id=cid and account_id=aid and purpose='PROFILE';
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 select * into t from private.worker_ai_turns where account_id=aid and client_request_id=request_id;present:=found;
 if present and t.conversation_id is distinct from cid then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409';end if;
 editable:=parent_status='OPEN' and not private.closure_account_restricted(aid);
 return jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','accountId',aid,'conversationId',cid,'profileId',s.profile_id,
 'conversationStatus',parent_status,'clientRequestId',request_id,'turn',case when present then private.worker_ai_turn_document(t.turn_id) else null end,
 'providerDispatched',case when present then t.provider_dispatched else false end,'cancelled',case when present then t.cancelled_at is not null else false end,
 'canCancel',editable and (not present or (t.state='PROCESSING' and t.cancelled_at is null)),
 'retryAllowed',editable and not present and s.safety in('ALLOW','CLARIFY') and s.base_hash=private.worker_ai_source_hash(aid)
 and not exists(select 1 from private.worker_ai_turns x where x.conversation_id=cid and x.state='PROCESSING'),'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION private.worker_area_city_key_v1(value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select regexp_replace(translate(replace(replace(replace(lower(btrim(coalesce(value,''))),'љ','lj'),'њ','nj'),'џ','dz'),
 'абвгдђежзијклмнопрстћуфхцчшčćšžđ','abvgddezzijklmnoprstcufhccsccszd'),'\s+',' ','g');
$function$;

CREATE OR REPLACE FUNCTION private.worker_area_fit_v1(areas jsonb, mode text, country text, city text, lat numeric, lng numeric)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare a jsonb; district text; district_known boolean:=false;
begin
 if jsonb_array_length(areas)=0 or mode='REMOTE' then return null; end if;
 if mode not in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') or country is distinct from 'RS' then return false; end if;
 for a in select value from jsonb_array_elements(areas) loop
  if a->>'kind'='COUNTRY' then return true; end if;
  if a->>'kind'='CITY' and private.worker_area_city_key_v1(city)<>''
   and private.worker_area_city_key_v1(city)=private.worker_area_city_key_v1(a->>'city') then return true; end if;
  if a->>'kind'='RADIUS' and lat is not null and lng is not null
   and private.haversine_km(lat,lng,(a->>'latitude')::numeric,(a->>'longitude')::numeric)<=(a->>'radiusKm')::numeric then return true; end if;
  if a->>'kind'='REGION' and lat is not null and lng is not null then
   if not district_known then district:=private.rs_district_at_v1(lat,lng); district_known:=true; end if;
   if district is not null and district=any(private.worker_region_districts_v1(substr(a->>'sourceRef',8))) then return true; end if;
  end if;
 end loop;
 return false;
end $function$;

CREATE OR REPLACE FUNCTION private.worker_availability_document(pid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
 SET "DateStyle" TO 'ISO, YMD'
AS $function$
  with material as (
    select jsonb_build_object('profileId',p.id,'accountId',p.account_id,
      'timezone',coalesce(pref.timezone,'Europe/Belgrade'),'availableNow',p.available_now,
      'rules',coalesce((select jsonb_agg(jsonb_build_object(
        'id',r.id,'weekdays',r.weekdays,'startTime',r.start_time::text,'endTime',r.end_time::text,
        'startsOn',r.starts_on::text,'endsOn',r.ends_on::text,'label',r.label,'active',r.active)
        order by r.id) from public.profile_availability_rules r where r.profile_id=p.id),'[]'::jsonb),
      'windows',coalesce((select jsonb_agg(jsonb_build_object(
        'id',w.id,'startsAt',to_char(w.starts_at,'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
        'endsAt',to_char(w.ends_at,'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
        'state',w.availability_state,'label',w.label) order by w.id)
        from public.profile_availability_windows w where w.profile_id=p.id),'[]'::jsonb)) as doc
    from public.app_profiles p left join public.worker_match_preferences pref on pref.worker_profile_id=p.id
    where p.id=pid and p.kind='WORKER'
  ) select doc||jsonb_build_object('revision',encode(extensions.digest(doc::text,'sha256'),'hex')) from material;
$function$;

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
   OR jsonb_array_length(v_batch.plans) NOT BETWEEN 1 AND 200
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
        AND (v_item->>'pathFingerprint'=p.path_fingerprint OR v_item->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',v_category,'pathFingerprint',p.path_fingerprint))))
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

CREATE OR REPLACE FUNCTION private.worker_calendar_conflict(p_worker_profile_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_exclude_agreement_id uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select case
    when p_worker_profile_id is null or p_starts_at is null or p_ends_at is null then false
    when p_starts_at >= p_ends_at then false
    else exists (
      select 1
      from private.worker_calendar_events e
      where e.worker_profile_id = p_worker_profile_id
        and e.state = 'BLOCKING'
        and (p_exclude_agreement_id is null or e.agreement_id <> p_exclude_agreement_id)
        and e.starts_at < p_ends_at
        and e.ends_at > p_starts_at
    )
  end;
$function$;

CREATE OR REPLACE FUNCTION private.worker_capacity_document(pid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  with material as (
    select jsonb_build_object('accountId',p.account_id,'profileId',p.id,'teamCapacity',p.team_capacity,
      'status',p.profile_status) as doc
    from public.app_profiles p where p.id=pid and p.kind='WORKER'
  ) select (doc-'status')||jsonb_build_object('revision',encode(extensions.digest(doc::text,'sha256'),'hex')) from material;
$function$;

CREATE OR REPLACE FUNCTION private.worker_dispatch_time_admitted(nid uuid, pid uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  -- MATCH-V1 (owner 2026-10-07): the time part of "Odgovara mi" and its order live in
  -- private.worker_need_time_tier_v1; this wrapper keeps its signature for existing readers.
  return private.worker_need_time_tier_v1(nid,pid) is not null;
end;
$function$;

CREATE OR REPLACE FUNCTION private.worker_location_document(pid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  with material as (
    select jsonb_build_object('profileId',p.id,'accountId',p.account_id,'operatingCountryCode',p.operating_country_code,'city',p.city,'radiusKm',p.radius_km,
      'approximatePosition',case when w.approximate_lat is not null and w.approximate_lng is not null then
        jsonb_build_object('latitude',w.approximate_lat,'longitude',w.approximate_lng) else null end) as doc
    from public.app_profiles p left join public.worker_match_preferences w on w.worker_profile_id=p.id where p.id=pid and p.kind='WORKER'
  ) select doc||jsonb_build_object('revision',encode(extensions.digest(doc::text,'sha256'),'hex')) from material;
$function$;

CREATE OR REPLACE FUNCTION private.worker_need_fit_v1(nid uuid, pid uuid, p_first_refusal boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; v_geo record; v_geo_read boolean := false;
  hard text[]:='{}'; svc boolean := false; area boolean; dist numeric; radius numeric; tier integer;
  v_tax_tier text; v_on_tier text; v_remote_tier text; v_scopes text[]:='{}'; v_match_scope text;
begin
  select * into n from public.needs where id=nid;
  if not found then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('NEED_NOT_FOUND'));
  end if;
  select * into p from public.app_profiles where id=pid and kind='WORKER';
  if not found then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('WORKER_PROFILE_NOT_FOUND'));
  end if;
  if p.profile_status<>'ACTIVE' then hard:=array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;
  if n.requester_account_id=p.account_id then hard:=array_append(hard,'OWN_NEED'); end if;
  -- Dopuna 9 t.18: a blocked pair can neither apply nor talk (guards on responses, Dogovori, messages, deliveries), so the
  -- worker is not offered the task: no opportunity, no daily-cap use, no place in a wave, nothing in "Za mene".
  if private.safety_pair_blocked(n.requester_account_id,p.account_id) then hard:=array_append(hard,'ACCOUNT_BLOCKED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  -- WI-20 / O-01 (owner 2026-12-04): "Za mene" and push candidates come ONLY from a service the worker confirmed in
  -- JA MOGU for this exact execution scope. Unconditional: no runtime switch and no city fallback to free-text skills.
  -- Dopuna 10 t.14 / WI-62: only the V2 tree decides; the V1 branches (word stems of work kinds, free-text skills and exclusions,
  -- the lexical check of a task's old required_skills list) are retired. V2 exclusions are part of the service path (scope fit).
  -- Dopuna 9 t.21: for the boolean match (notifications, "Za mene") the place is read before the service path. An on-site
  -- task outside the worker's area can then only match through its REMOTE alternative, so the costly on-site path check is
  -- skipped. Same outcome as before: such a worker ended at the area step with matches=false, area=false.
  IF p_first_refusal AND n.execution_location_mode<>'REMOTE' THEN
    v_geo:=private.worker_need_geo_area_v1(n,p); v_geo_read:=true;
    IF v_geo.area IS NOT TRUE
       AND private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE') NOT IN ('EXACT','INHERITED_STANDARD') THEN
      RETURN jsonb_build_object('matches',false,'area',false);
    END IF;
  END IF;
  v_on_tier:=private.taxonomy_scope_fit_v2(n.id,p.account_id,'ON_SITE');
  v_remote_tier:=private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE');

  -- 1. Area filter (radijus / mesto / workAreas)
  radius:=private.effective_radius_km(p.radius_km);
  if n.execution_location_mode='REMOTE' then
    dist:=null; area:=v_remote_tier IN ('EXACT','INHERITED_STANDARD');
  elsif v_on_tier NOT IN ('EXACT','INHERITED_STANDARD') then
    area:=false;dist:=null;radius:=null;
  else
    -- The one geographic predicate (worker_need_geo_area_v1), read once per call.
    if not v_geo_read then v_geo:=private.worker_need_geo_area_v1(n,p); end if;
    area:=v_geo.area; dist:=v_geo.dist; radius:=v_geo.radius;
  end if;
  BEGIN
    IF v_on_tier IN ('EXACT','INHERITED_STANDARD') AND area IS TRUE AND n.execution_location_mode<>'REMOTE' THEN v_scopes:=array_append(v_scopes,'ON_SITE'); END IF;
    IF v_remote_tier IN ('EXACT','INHERITED_STANDARD') THEN v_scopes:=array_append(v_scopes,'REMOTE'); END IF;
    -- Local preference affects display/score only; application still selects mode.
    v_match_scope:=v_scopes[1];
    IF v_match_scope='REMOTE' THEN dist:=NULL;radius:=NULL; END IF;
    area:=cardinality(v_scopes)>0;
    svc:=v_on_tier IN ('EXACT','INHERITED_STANDARD') OR v_remote_tier IN ('EXACT','INHERITED_STANDARD');
    v_tax_tier:=CASE v_match_scope WHEN 'ON_SITE' THEN v_on_tier WHEN 'REMOTE' THEN v_remote_tier ELSE 'NO_SAFE_MATCH' END;
  END;
  if p_first_refusal and area IS NOT TRUE then return jsonb_build_object('matches',false,'area',false); end if;

  if not private.accounts_same_world(n.requester_account_id,p.account_id) then hard:=array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not private.identity_admitted(p.account_id)
    then hard:=array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  if p_first_refusal and not svc then return jsonb_build_object('matches',false,'service',false); end if;

  -- 3. Exclusions: the V2 exclusions on the service path are already part of the scope tiers above.

  -- 4. Time filter
  tier:=private.worker_need_time_tier_v1(nid,pid);
  return jsonb_build_object('matches',cardinality(hard)=0 and svc and area and tier is not null,
    'service',svc,'area',area,'timeTier',tier,'distanceKm',dist,'effectiveRadiusKm',radius,'hard',to_jsonb(hard),
    'taxonomyTier',v_tax_tier,
    'matchingExecutionScopes',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN to_jsonb(v_scopes) ELSE '[]'::jsonb END,
    'matchingScope',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN v_match_scope ELSE NULL END);
end;
$function$;

CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1(n public.needs, p public.app_profiles, OUT area boolean, OUT dist numeric, OUT radius numeric)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_saved_areas jsonb; pref public.worker_match_preferences;
begin
  -- The place part of worker_need_fit_v1, unchanged: the worker's saved areas when there are any, otherwise the legacy
  -- profile point and radius, or the same city in the same country.
  v_saved_areas:=private.worker_saved_areas_v1(p.account_id);
  if jsonb_array_length(v_saved_areas)>0 then
    radius:=null; dist:=null;
    area:=private.worker_area_fit_v1(v_saved_areas,n.execution_location_mode,n.task_country_code,n.approximate_city,n.approximate_lat,n.approximate_lng);
  else
    radius:=private.effective_radius_km(p.radius_km);
    select * into pref from public.worker_match_preferences where worker_profile_id=p.id;
    dist:=private.haversine_km(n.approximate_lat,n.approximate_lng,pref.approximate_lat,pref.approximate_lng);
    area:=coalesce(case when dist is not null then dist<=radius
      else n.task_country_code is not null
        and n.task_country_code=p.operating_country_code
        and btrim(coalesce(n.approximate_city,''))<>'' and lower(coalesce(n.approximate_city,''))=lower(coalesce(p.city,'')) end,false);
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION private.worker_need_match_v1(nid uuid, pid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- MATCH-V1 (owner 2026-10-07): "Odgovara mi" as one boolean. Notifications (dispatch) and "Za mene" read exactly this.
  select coalesce((private.worker_need_fit_v1(nid,pid,true)->>'matches')::boolean,false);
$function$;

CREATE OR REPLACE FUNCTION private.worker_need_time_tier_v1(nid uuid, pid uuid)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; at_now timestamptz:=statement_timestamp();
  ws timestamptz; we timestamptz; tz text; day0 date;
  blocked tstzmultirange; remaining tstzmultirange;
begin
  select * into n from public.needs where id=nid;
  if not found then return null; end if;
  if not exists(select 1 from public.app_profiles p where p.id=pid and p.kind='WORKER' and p.profile_status='ACTIVE') then return null; end if;
  -- Task deadlines and confirmed agreement conflicts remain authoritative.
  -- No weekly preferences, manually entered windows or current-status flags.
  if not private.need_search_time_admitted_v1(nid,at_now) then return null; end if;
  if n.schedule_kind='FIXED_WINDOW' then
    if n.starts_at is null then return null; end if;
    if n.ends_at is null then
      if exists(select 1 from private.worker_calendar_events c where c.worker_profile_id=pid
        and c.state='BLOCKING' and c.starts_at<=n.starts_at and c.ends_at>n.starts_at) then return null; end if;
    elsif private.worker_calendar_conflict(pid,n.starts_at,n.ends_at,null) then return null;
    end if;
    return 2;
  end if;
  ws:=greatest(coalesce(n.starts_at,at_now),at_now);
  we:=n.ends_at;
  if n.schedule_kind in ('TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE') then
    if n.published_at is null or not isfinite(n.published_at) then return null; end if;
    tz:=case when private.availability_timezone_valid(n.task_timezone) then n.task_timezone else 'Europe/Belgrade' end;
    day0:=(n.published_at at time zone tz)::date;
    if n.schedule_kind='TOMORROW_FLEXIBLE' then
      ws:=greatest(ws,(day0+1)::timestamp at time zone tz);
    end if;
    we:=coalesce(we,private.relative_schedule_end_v5(n.schedule_kind,n.published_at,n.task_timezone));
    if we is null then return null; end if;
  end if;
  if we is null then
    -- No known interval to exclude; exact proposed agreement is checked later.
    return case when n.starts_at is null then 1 else 2 end;
  end if;
  if not isfinite(ws) or not isfinite(we) or ws>=we then return null; end if;
  select coalesce(range_agg(tstzrange(greatest(c.starts_at,ws),least(c.ends_at,we),'[)')),'{}'::tstzmultirange)
    into blocked from private.worker_calendar_events c
    where c.worker_profile_id=pid and c.state='BLOCKING'
      and c.starts_at<we and c.ends_at>ws and c.starts_at<c.ends_at;
  remaining:=tstzmultirange(tstzrange(ws,we,'[)'))-blocked;
  if remaining='{}'::tstzmultirange then return null; end if;
  return 2;
end;
$function$;

CREATE OR REPLACE FUNCTION private.worker_profile_sync_taxonomy_capabilities_trg_fn()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
BEGIN
  IF NEW.kind <> 'WORKER' THEN RETURN NEW; END IF;
  IF TG_OP = 'UPDATE' AND NEW.skills IS NOT DISTINCT FROM OLD.skills THEN
    RETURN NEW;
  END IF;
  -- No nonempty check: a zero-skill profile must revoke all active categories.
  PERFORM private.sync_worker_skills_to_taxonomy_capabilities(
    NEW.account_id, COALESCE(NEW.skills, ARRAY[]::text[])
  );
  RETURN NEW;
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
 IF jsonb_array_length(v_rows) NOT BETWEEN 1 AND 100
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

CREATE OR REPLACE FUNCTION private.worker_provider_capacity_context_v1(a uuid, c uuid, modes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE s private.worker_ai_sessions; name text; cat uuid; saved boolean; prior jsonb;
 latest private.provider_capacity_declarations_v1; rev integer; capacity text; rows jsonb:='[]';
BEGIN
 SELECT * INTO s FROM private.worker_ai_sessions WHERE account_id=a AND conversation_id=c;
 IF NOT FOUND THEN RAISE EXCEPTION 'WORKER_AI_DENIED' USING ERRCODE='42501'; END IF;
 FOR name IN SELECT value FROM jsonb_array_elements_text(s.candidate->'skills') LOOP
  SELECT CASE WHEN count(DISTINCT x->>'categoryId')=1 THEN min(x->>'categoryId')::uuid ELSE NULL END INTO cat
   FROM jsonb_array_elements(coalesce(modes->'savedServices','[]')||coalesce(modes->'draftServices','[]')) x WHERE x->>'service'=name;
  SELECT EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(modes->'savedServices','[]')) x
   WHERE x->>'service'=name AND x->>'categoryId'=cat::text) INTO saved;
  SELECT * INTO latest FROM private.provider_capacity_declarations_v1 WHERE account_id=a AND category_id=cat ORDER BY revision DESC LIMIT 1;
  rev:=coalesce(latest.revision,0);capacity:='UNKNOWN';
  SELECT value INTO prior FROM jsonb_array_elements(s.provider_capacity_draft) WHERE value->>'service'=name;
  IF prior IS NOT NULL THEN
   IF (prior->>'categoryId' IS NOT DISTINCT FROM cat::text OR (prior->'categoryId'='null'::jsonb AND rev=0))
    AND prior->'previousRevision'=to_jsonb(rev) AND prior->>'capacity' IN ('PRIVATE','BUSINESS')
   THEN capacity:=prior->>'capacity'; END IF;
  ELSIF saved THEN capacity:=coalesce(private.provider_service_capacity_snapshot_v1(a,cat)->>'capacity','UNKNOWN'); END IF;
  rows:=rows||jsonb_build_array(jsonb_build_object('service',name,'categoryId',cat,'capacity',capacity,'previousRevision',rev));
 END LOOP;
 RETURN jsonb_build_object('schemaVersion','WORKER_PROVIDER_CAPACITY_CONTEXT_V1','revision',s.revision,'services',rows);
END $function$;

CREATE OR REPLACE FUNCTION private.worker_provider_capacity_draft_next_v1(old_draft jsonb, skills jsonb, ctx jsonb, changes jsonb, body text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE result jsonb; item jsonb; service text; seen text[]:=ARRAY[]::text[]; baseline jsonb;
BEGIN
 SELECT coalesce(jsonb_agg(value),'[]') INTO result FROM jsonb_array_elements(old_draft)
 WHERE skills ? (value->>'service');
 IF jsonb_typeof(changes) IS DISTINCT FROM 'array' OR jsonb_array_length(changes)>100
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PROPOSAL_INVALID' USING ERRCODE='22023'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(changes) LOOP
  IF jsonb_typeof(item) IS DISTINCT FROM 'object'
   OR NOT (item ?& ARRAY['service','capacity','evidence','categoryId','previousRevision'])
   OR item-ARRAY['service','capacity','evidence','categoryId','previousRevision']<>'{}'::jsonb
   OR jsonb_typeof(item->'service') IS DISTINCT FROM 'string'
   OR coalesce(item->>'capacity','') NOT IN ('PRIVATE','BUSINESS')
   OR jsonb_typeof(item->'evidence') IS DISTINCT FROM 'string'
   OR length(btrim(item->>'evidence')) NOT BETWEEN 1 AND 1000
   OR body IS NULL OR strpos(body,item->>'evidence')=0
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_PROPOSAL_INVALID' USING ERRCODE='22023'; END IF;
  service:=item->>'service';
  IF NOT (skills ? service) OR service=ANY(seen)
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_PROPOSAL_INVALID' USING ERRCODE='22023'; END IF;
  seen:=array_append(seen,service);
  SELECT value INTO baseline FROM jsonb_array_elements(ctx->'services') WHERE value->>'service'=service;
  IF item->'categoryId' IS DISTINCT FROM coalesce(baseline->'categoryId','null'::jsonb)
   OR item->'previousRevision' IS DISTINCT FROM coalesce(baseline->'previousRevision','0'::jsonb)
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409'; END IF;
  SELECT coalesce(jsonb_agg(value),'[]') INTO result FROM jsonb_array_elements(result)
   WHERE value->>'service'<>service;
  result:=result||jsonb_build_array(item-'evidence');
 END LOOP;
 RETURN result;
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
 IF jsonb_array_length(doc#>'{profile,skills}') NOT BETWEEN 1 AND 100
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
 IF jsonb_array_length(doc->'reviewedServiceModes') NOT BETWEEN 1 AND 200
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

CREATE OR REPLACE FUNCTION private.worker_region_districts_v1(code text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select case code
  when 'RS-VO' then array['RS-01','RS-02','RS-03','RS-04','RS-05','RS-06','RS-07']
  when 'RS-BG' then array['RS-00']
  when 'RS-SZ' then array['RS-08','RS-09','RS-12','RS-13','RS-16','RS-17','RS-18','RS-19']
  when 'RS-JI' then array['RS-10','RS-11','RS-14','RS-15','RS-20','RS-21','RS-22','RS-23','RS-24']
  when 'RS-BACKA' then array['RS-01','RS-05','RS-06']
  when 'RS-BANAT' then array['RS-02','RS-03','RS-04']
  when 'RS-SREM' then array['RS-07']
  else case when code ~ '^RS-(0[1-9]|1[0-9]|2[0-4])$' then array[code] end
 end;
$function$;

CREATE OR REPLACE FUNCTION private.worker_region_label_v1(code text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select case code
  when 'RS-VO' then 'Cela Vojvodina' when 'RS-BG' then 'Ceo Beograd'
  when 'RS-SZ' then 'Šumadija i Zapadna Srbija' when 'RS-JI' then 'Južna i Istočna Srbija'
  when 'RS-BACKA' then 'Bačka' when 'RS-BANAT' then 'Banat' when 'RS-SREM' then 'Srem'
  when 'RS-01' then 'Severnobački okrug' when 'RS-02' then 'Srednjobanatski okrug' when 'RS-03' then 'Severnobanatski okrug'
  when 'RS-04' then 'Južnobanatski okrug' when 'RS-05' then 'Zapadnobački okrug' when 'RS-06' then 'Južnobački okrug'
  when 'RS-07' then 'Sremski okrug' when 'RS-08' then 'Mačvanski okrug' when 'RS-09' then 'Kolubarski okrug'
  when 'RS-10' then 'Podunavski okrug' when 'RS-11' then 'Braničevski okrug' when 'RS-12' then 'Šumadijski okrug'
  when 'RS-13' then 'Pomoravski okrug' when 'RS-14' then 'Borski okrug' when 'RS-15' then 'Zaječarski okrug'
  when 'RS-16' then 'Zlatiborski okrug' when 'RS-17' then 'Moravički okrug' when 'RS-18' then 'Raški okrug'
  when 'RS-19' then 'Rasinski okrug' when 'RS-20' then 'Nišavski okrug' when 'RS-21' then 'Toplički okrug'
  when 'RS-22' then 'Pirotski okrug' when 'RS-23' then 'Jablanički okrug' when 'RS-24' then 'Pčinjski okrug'
 end;
$function$;

CREATE OR REPLACE FUNCTION private.worker_remote_only_activation_ready_v1(p_account uuid, p_skills text[])
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_skill text;v_norm text;v_category uuid;v_matches bigint;v_profile uuid;
BEGIN
 IF p_account IS NULL OR p_skills IS NULL OR cardinality(p_skills)=0 THEN RETURN false; END IF;
 SELECT id INTO v_profile FROM public.app_profiles
 WHERE account_id=p_account AND kind='WORKER' AND skills=p_skills;
 IF v_profile IS NULL THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
   JOIN private.work_taxonomy_worker_capabilities cap
    ON cap.worker_account_id=m.worker_account_id AND cap.category_id=m.category_id
   WHERE m.worker_account_id=p_account AND m.active
    AND cap.excluded IS FALSE AND m.execution_scope IS DISTINCT FROM 'REMOTE')
 THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories
   WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   -- Use the same current owned signed identity as matching; spelling is
   -- only an exact comparison to the saved display slot, not a classifier.
   -- Every current skill needs one certified REMOTE identity.
   RETURN EXISTS (
    SELECT 1 FROM private.worker_ai_saves saved
    JOIN private.worker_ai_reviews review ON review.id=saved.review_id AND review.account_id=saved.account_id
    JOIN private.work_taxonomy_worker_bindings_v1 binding ON binding.owner_account_id=saved.account_id
     AND binding.source_review_id=saved.review_id AND binding.request_key=saved.client_request_id
     AND binding.profile_id=v_profile
    JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=saved.account_id
     AND batch.request_key=saved.client_request_id AND batch.source_review_id=saved.review_id
     AND batch.purpose='WORKER_CAPABILITY' AND batch.catalog_version=binding.catalog_version
    JOIN private.worker_execution_mode_choices choice ON choice.worker_profile_id=v_profile
     AND choice.worker_account_id=p_account
    WHERE saved.account_id=p_account
     AND saved.receipt->>'profileId'=v_profile::text
     AND saved.receipt->>'accountId'=p_account::text AND saved.receipt->>'reviewId'=review.id::text
     AND saved.receipt->>'profileStatus'='ACTIVE'
     AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
     AND review.envelope->>'profileId'=v_profile::text
     AND review.envelope->>'accountId'=p_account::text AND review.envelope->>'reviewId'=review.id::text
     AND review.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
     AND review.envelope->>'classificationState'='READY' AND review.envelope->'canAccept'='true'::jsonb
     AND review.envelope#>'{profile,skills}'=to_jsonb(p_skills)
     AND review.created_at<=saved.created_at AND saved.created_at<=review.expires_at
     AND batch.review_digest=review.envelope->>'displayedContentDigest'
     AND batch.review_digest=encode(extensions.digest(
       ((review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',review.base_hash))::text,'sha256'),'hex')
     AND batch.plans=review.envelope->'classificationCandidates'
     AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
     AND batch.result->'requiresBinding'='true'::jsonb
     AND binding.result->>'status'='BOUND_WORKER_SERVICES_V2' AND binding.bound_at>=saved.created_at
     AND choice.consent_source='EXPLICIT_PROFILE_REVIEW' AND choice.confirmed_at IS NOT NULL
     AND choice.modes=ARRAY['REMOTE']::text[]
     AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer WHERE newer.account_id=p_account
       AND newer.review_id<>saved.review_id AND newer.receipt->>'profileId'=v_profile::text
       AND newer.created_at>=saved.created_at)
     AND jsonb_typeof(batch.result->'items')='array'
     AND jsonb_array_length(batch.result->'items')=cardinality(p_skills)
     AND jsonb_array_length(batch.plans)=cardinality(p_skills)
     AND jsonb_array_length(review.envelope->'reviewedServiceModes')=cardinality(p_skills)
     AND binding.result->'serviceModeCount'=to_jsonb(cardinality(p_skills))
     AND NOT EXISTS(SELECT 1 FROM unnest(p_skills) skill
       WHERE (SELECT count(*) FROM jsonb_array_elements(batch.result->'items') item
        JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id::text=item->>'categoryId'
         AND m.worker_account_id=p_account AND m.active AND m.execution_scope='REMOTE'
         AND m.source_review_id=saved.review_id AND m.source_request_key=saved.client_request_id
         AND m.confirmed_at=binding.bound_at
        JOIN private.work_taxonomy_worker_capabilities cap ON cap.worker_account_id=m.worker_account_id
         AND cap.category_id=m.category_id AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED'
         AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
        JOIN private.taxonomy_service_path_witness_v2(m.category_id,'REMOTE') path
         ON path.category_id=m.category_id AND path.depth=0 AND path.mode_supported
        WHERE item->>'service'=skill AND item->>'mode'='REMOTE'
         AND item->'handoff' IS NOT DISTINCT FROM m.handoff
         AND (item->>'pathFingerprint'=path.path_fingerprint OR item->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',m.category_id,'pathFingerprint',path.path_fingerprint)))
         AND EXISTS(SELECT 1 FROM jsonb_array_elements(review.envelope->'reviewedServiceModes') slot
           WHERE slot->>'service'=skill AND slot->>'mode'='REMOTE')
       )<>1)
   );
 END IF;
 FOREACH v_skill IN ARRAY p_skills LOOP
  IF v_skill IS NULL OR char_length(btrim(v_skill)) NOT BETWEEN 3 AND 120 THEN RETURN false; END IF;
  v_norm:=private.taxonomy_normalize_v1(v_skill);
  IF v_norm IS NULL OR v_norm='' THEN RETURN false; END IF;
  SELECT count(DISTINCT c.id),min(c.id::text)::uuid INTO v_matches,v_category
  FROM private.work_taxonomy_categories c
  WHERE c.state='ESTABLISHED' AND
    (c.canonical_key=v_norm OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
      WHERE a.category_id=c.id AND a.normalized_key=v_norm));

  IF v_matches=0 THEN
   -- No spelling authority exists. Resolve only the same service/mode at the
   -- same ordinal in the immutable reviewed plan and its committed result.
   -- Existing/ambiguous canonical or alias matches cannot take this fallback.
   SELECT count(*),min(c.id::text)::uuid INTO v_matches,v_category
   FROM private.work_taxonomy_worker_capabilities cap
   JOIN private.taxonomy_confirmed_worker_modes_v1 m
    ON m.worker_account_id=cap.worker_account_id AND m.category_id=cap.category_id
   JOIN private.work_taxonomy_categories c ON c.id=cap.category_id
   JOIN private.work_taxonomy_category_modes cm
    ON cm.category_id=m.category_id AND cm.execution_scope=m.execution_scope
   JOIN private.worker_ai_saves saved
    ON saved.account_id=m.worker_account_id AND saved.review_id=m.source_review_id
    AND saved.client_request_id=m.source_request_key
   JOIN private.worker_ai_reviews review
    ON review.id=saved.review_id AND review.account_id=saved.account_id
   JOIN private.work_taxonomy_worker_bindings_v1 binding
    ON binding.owner_account_id=saved.account_id AND binding.source_review_id=saved.review_id
    AND binding.request_key=saved.client_request_id AND binding.profile_id=v_profile
   JOIN private.work_taxonomy_review_batches_v1 batch
    ON batch.owner_account_id=saved.account_id AND batch.source_review_id=saved.review_id
    AND batch.request_key=saved.client_request_id AND batch.purpose='WORKER_CAPABILITY'
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(batch.plans)='array'
     THEN batch.plans ELSE '[]'::jsonb END) WITH ORDINALITY plan(value,ord)
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
     THEN batch.result->'items' ELSE '[]'::jsonb END) WITH ORDINALITY item(value,ord)
   WHERE cap.worker_account_id=p_account
    AND cap.excluded IS FALSE AND cap.origin='WORKER_CONFIRMED'
    AND m.active IS TRUE AND m.execution_scope='REMOTE'
    AND m.confirmed_at=cap.confirmed_at AND m.confirmed_at=binding.bound_at
    AND binding.result->>'status'='BOUND_WORKER_SERVICES'
    AND binding.result->>'workerProfileId'=v_profile::text
    AND binding.bound_at>=saved.created_at
    AND saved.receipt->>'accountId'=p_account::text
    AND saved.receipt->>'reviewId'=review.id::text
    AND saved.receipt->>'profileId'=v_profile::text
    AND saved.receipt->>'profileStatus'='ACTIVE'
    AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
    AND review.envelope->>'accountId'=p_account::text
    AND review.envelope->>'reviewId'=review.id::text
    AND review.envelope->>'profileId'=v_profile::text
    AND review.envelope->>'classificationState'='READY'
    AND review.envelope->'canAccept'='true'::jsonb
    AND review.created_at<=saved.created_at AND saved.created_at<=review.expires_at
    AND review.envelope->>'displayedContentDigest'=encode(extensions.digest(
      ((review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',review.base_hash))::text,
      'sha256'),'hex')
    AND batch.review_digest=review.envelope->>'displayedContentDigest'
    AND batch.plans=review.envelope->'classificationCandidates'
    AND batch.plans_digest=encode(extensions.digest(convert_to(batch.plans::text,'UTF8'),'sha256'),'hex')
    AND batch.result->>'status'='COMMITTED' AND batch.result->'requiresBinding'='true'::jsonb
    AND batch.result->>'capabilityAuthority'='NONE'
    AND batch.result->>'notificationAuthority'='NONE'
    AND batch.catalog_version=binding.catalog_version
    AND jsonb_array_length(CASE WHEN jsonb_typeof(batch.plans)='array'
      THEN batch.plans ELSE '[]'::jsonb END) BETWEEN 1 AND 200
    AND binding.result->'serviceModeCount'=to_jsonb(jsonb_array_length(CASE
      WHEN jsonb_typeof(batch.plans)='array' THEN batch.plans ELSE '[]'::jsonb END))
    AND jsonb_array_length(CASE WHEN jsonb_typeof(batch.result->'items')='array'
      THEN batch.result->'items' ELSE '[]'::jsonb END)=jsonb_array_length(CASE
      WHEN jsonb_typeof(batch.plans)='array' THEN batch.plans ELSE '[]'::jsonb END)
    AND jsonb_array_length(CASE WHEN jsonb_typeof(review.envelope->'reviewedServiceModes')='array'
      THEN review.envelope->'reviewedServiceModes' ELSE '[]'::jsonb END)=jsonb_array_length(CASE
      WHEN jsonb_typeof(batch.plans)='array' THEN batch.plans ELSE '[]'::jsonb END)
    AND (SELECT count(*) FROM jsonb_array_elements_text(CASE
      WHEN jsonb_typeof(review.envelope#>'{profile,skills}')='array'
      THEN review.envelope#>'{profile,skills}' ELSE '[]'::jsonb END) skill(value)
      WHERE private.taxonomy_normalize_v1(skill.value)=v_norm)=1
    AND (SELECT count(*) FROM jsonb_array_elements(CASE
      WHEN jsonb_typeof(review.envelope->'reviewedServiceModes')='array'
      THEN review.envelope->'reviewedServiceModes' ELSE '[]'::jsonb END) selected(value)
      WHERE private.taxonomy_normalize_v1(selected.value->>'service')=v_norm
        AND selected.value->>'mode'='REMOTE')=1
    AND plan.ord=item.ord AND plan.value->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
    AND plan.value->>'mode'='REMOTE' AND item.value->>'mode'='REMOTE'
    AND private.taxonomy_normalize_v1(plan.value->>'service')=v_norm
    AND private.taxonomy_normalize_v1(item.value->>'service')=v_norm
    AND plan.value->>'categoryId'=c.id::text AND item.value->>'categoryId'=c.id::text
    AND (plan.value->'handoff') IS NOT DISTINCT FROM m.handoff
    AND (NOT(plan.value?'handoff') OR private.taxonomy_handoff_valid_v1(plan.value->'handoff') IS TRUE)
    AND jsonb_typeof(plan.value->'categoryLabel')='string'
    AND plan.value?'categoryParentId'
    AND c.state='ESTABLISHED' AND c.label IS NOT DISTINCT FROM plan.value->>'categoryLabel'
    AND coalesce(to_jsonb(c.parent_id),'null'::jsonb) IS NOT DISTINCT FROM plan.value->'categoryParentId'
    AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
      WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
    AND private.taxonomy_category_path_valid_v1(c.id);
  END IF;

  IF v_matches<>1 OR v_category IS NULL THEN RETURN false; END IF;
  IF NOT EXISTS (
   SELECT 1 FROM private.work_taxonomy_worker_capabilities cap
   JOIN private.taxonomy_confirmed_worker_modes_v1 m
    ON m.worker_account_id=cap.worker_account_id AND m.category_id=cap.category_id
   JOIN private.work_taxonomy_category_modes cm
    ON cm.category_id=m.category_id AND cm.execution_scope=m.execution_scope
   JOIN private.worker_ai_saves saved
    ON saved.account_id=m.worker_account_id AND saved.review_id=m.source_review_id
    AND saved.client_request_id=m.source_request_key
   JOIN private.work_taxonomy_worker_bindings_v1 binding
    ON binding.owner_account_id=saved.account_id AND binding.source_review_id=saved.review_id
    AND binding.request_key=saved.client_request_id AND binding.profile_id=v_profile
   WHERE cap.worker_account_id=p_account AND cap.category_id=v_category
    AND cap.excluded IS FALSE AND cap.origin='WORKER_CONFIRMED'
    AND m.active IS TRUE AND m.execution_scope='REMOTE'
    AND m.confirmed_at=cap.confirmed_at AND m.confirmed_at=binding.bound_at
    AND binding.result->>'status'='BOUND_WORKER_SERVICES'
    AND saved.receipt->>'profileId'=v_profile::text
    AND saved.receipt->>'profileStatus'='ACTIVE'
    AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
  ) THEN RETURN false; END IF;
 END LOOP;
 RETURN true;
END; $function$;

CREATE OR REPLACE FUNCTION private.worker_remote_review_ready_v1(p_review jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_exact jsonb;v_plans jsonb;v_plan jsonb;v_service text;v_seen text[]:=ARRAY[]::text[];v_n integer;v_category uuid;v_projection jsonb;v_one jsonb;v_saved_services jsonb;v_profile_id uuid;v_owned uuid;v_source text;v_hints jsonb;
BEGIN
 IF p_review->>'classificationState' IS DISTINCT FROM 'READY'
 OR jsonb_typeof(p_review#>'{profile,skills}') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_review->'reviewedServiceModes') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_review->'classificationCandidates') IS DISTINCT FROM 'array'
 THEN RETURN false; END IF;
 IF jsonb_array_length(p_review->'reviewedServiceModes') NOT BETWEEN 1 AND 200
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_review->'reviewedServiceModes') m
   WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_review->'classificationCandidates') p
   WHERE p?'handoff' AND private.taxonomy_handoff_valid_v1(p->'handoff') IS NOT TRUE)
 THEN RETURN false; END IF;

 -- New catalog work is activation consent only, never an existing capability.
 -- Reuse the exact prepare validator (including source-bound hints and handoff)
 -- instead of introducing a second action/path parser. The Save activation
 -- owner separately checks account/session/revision/digest/expiry atomically.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_review->'classificationCandidates') p
   WHERE p->>'action' IN ('CREATE_CHILD','CREATE_NEW_BRANCH','EXTEND_MODE')) THEN
   IF auth.uid() IS NULL OR p_review->>'accountId' IS DISTINCT FROM auth.uid()::text
     OR jsonb_typeof(p_review->'conversationId') IS DISTINCT FROM 'string'
     OR p_review->>'conversationId' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
   THEN RETURN false; END IF;
   v_projection:=private.taxonomy_review_candidate_projection_v2('WORKER_CAPABILITY',
     p_review#>'{profile,skills}',p_review->'reviewedServiceModes',auth.uid(),
     (p_review->>'conversationId')::uuid);
   -- Activation follows this transaction's own profile writes, so the old
   -- pre-Save source-hash context cannot be re-read here. Preserve only a
   -- separately proven active Save/batch/binding, never supplied JSON alone.
   v_exact:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',
     p_review#>'{profile,skills}',p_review->'reviewedServiceModes');
   IF v_exact->>'status' NOT IN ('READY','PENDING_CLASSIFICATION')
      OR p_review->'classificationCatalogVersion' IS DISTINCT FROM
        (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
      OR p_review->>'classificationCatalogFingerprint' IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1()
      OR jsonb_array_length(p_review->'classificationCandidates')<>jsonb_array_length(p_review->'reviewedServiceModes')
   THEN RETURN false; END IF;
   IF v_projection->>'status'='READY'
     AND p_review->'classificationCandidates'=v_projection->'classificationCandidates'
     AND p_review->'reviewedServiceModes'=v_projection->'reviewedServiceModes'
   THEN RETURN true; END IF;
   v_owned:=auth.uid();
   SELECT p.id INTO v_profile_id FROM public.app_profiles p
     WHERE p.account_id=v_owned AND p.kind='WORKER' AND p.id::text=p_review->>'profileId';
   IF v_profile_id IS NULL THEN RETURN false; END IF;
   SELECT encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex')
     INTO v_source FROM private.worker_ai_sessions s WHERE s.account_id=v_owned
       AND s.conversation_id=(p_review->>'conversationId')::uuid;
   SELECT h.proposals INTO v_hints FROM private.work_taxonomy_turn_hints_resolved_v1 h
     WHERE h.purpose='WORKER_CAPABILITY' AND h.account_id=v_owned
       AND h.conversation_id=(p_review->>'conversationId')::uuid AND h.source_fingerprint=v_source
       AND h.catalog_version=(SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton)
     ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
 WITH names AS (
  SELECT skill AS service,private.taxonomy_normalize_v1(skill) AS service_key
  FROM jsonb_array_elements_text(p_review#>'{profile,skills}') n(skill)
  WHERE EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=v_profile_id
    AND p.account_id=v_owned AND p.kind='WORKER' AND p.profile_status='ACTIVE'
    AND (SELECT count(*) FROM unnest(p.skills) saved_skill
      WHERE private.taxonomy_normalize_v1(saved_skill)=private.taxonomy_normalize_v1(skill))=1)
 ), saved AS (
  SELECT s.*,r.envelope FROM private.worker_ai_saves s
  JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
  WHERE s.account_id=v_owned AND s.receipt->>'profileId'=v_profile_id::text
   AND (EXISTS(
    SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m WHERE m.worker_account_id=v_owned
     AND m.active AND m.source_review_id=s.review_id AND m.source_request_key=s.client_request_id))
   AND s.receipt->>'accountId'=v_owned::text AND s.receipt->>'reviewId'=r.id::text
   AND s.receipt->'saved'='true'::jsonb AND s.receipt->'authoritative'='true'::jsonb
   AND r.envelope->>'profileId'=v_profile_id::text AND r.envelope->>'accountId'=v_owned::text
   AND r.envelope->>'reviewId'=r.id::text AND r.envelope->'canAccept'='true'::jsonb
   AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
   AND r.envelope->>'displayedContentDigest'=encode(extensions.digest(
     ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')

 ), bound AS (
  SELECT n.service,m.execution_scope AS mode,m.handoff,c.id AS category_id
  FROM names n JOIN private.work_taxonomy_categories c ON c.state='ESTABLISHED'
  JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
  JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id=c.id AND m.execution_scope=cm.execution_scope
   AND m.worker_account_id=v_owned AND m.active
  JOIN private.work_taxonomy_worker_capabilities cap ON cap.category_id=c.id AND cap.worker_account_id=v_owned
   AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED' AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
  JOIN saved s ON s.review_id=m.source_review_id AND s.client_request_id=m.source_request_key
   AND s.envelope->>'classificationState'='READY'
  JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=v_owned
   AND b.profile_id=v_profile_id AND b.source_review_id=s.review_id AND b.request_key=s.client_request_id
   AND b.bound_at=m.confirmed_at AND b.bound_at>=s.created_at
   AND b.result->>'status'='BOUND_WORKER_SERVICES' AND b.result->>'workerProfileId'=v_profile_id::text
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=v_owned
   AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id AND batch.purpose='WORKER_CAPABILITY'
   AND batch.result->>'status'='COMMITTED' AND batch.result->'requiresBinding'='true'::jsonb
   AND batch.catalog_version=b.catalog_version AND batch.plans=s.envelope->'classificationCandidates'
   AND batch.review_digest=s.envelope->>'displayedContentDigest'
   AND jsonb_typeof(batch.plans)='array' AND jsonb_typeof(batch.result->'items')='array'
   AND b.result->'serviceModeCount'=to_jsonb(jsonb_array_length(batch.plans))
   AND jsonb_array_length(batch.result->'items')=jsonb_array_length(batch.plans)
   AND jsonb_array_length(s.envelope->'reviewedServiceModes')=jsonb_array_length(batch.plans)
  WHERE m.execution_scope IN ('ON_SITE','REMOTE')
   AND EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice
    WHERE choice.worker_profile_id=v_profile_id AND choice.worker_account_id=v_owned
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
   AND (
    -- Preserve exact/registered-alias resolution, including ambiguity refusal.
    ((c.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=c.id AND a.normalized_key=n.service_key))
     AND (SELECT count(*) FROM private.work_taxonomy_categories other WHERE other.state='ESTABLISHED'
      AND (other.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=other.id AND a.normalized_key=n.service_key)))=1)
    OR
    -- A local signed service may name an already-bound ID without a global alias.
    -- This branch only describes existing active authority; it never grants it.
    ((SELECT count(*) FROM private.work_taxonomy_categories other WHERE other.state='ESTABLISHED'
      AND (other.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=other.id AND a.normalized_key=n.service_key)))=0
     AND s.receipt->>'profileStatus'='ACTIVE'
     AND private.taxonomy_category_path_valid_v1(c.id)
     AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
       WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.plans) WITH ORDINALITY plan(value,ord)
       WHERE plan.value->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
        AND private.taxonomy_normalize_v1(plan.value->>'service')=n.service_key AND plan.value->>'mode'=m.execution_scope
        AND (plan.value->'handoff') IS NOT DISTINCT FROM m.handoff
        AND plan.value->>'categoryId'=c.id::text
        AND jsonb_typeof(plan.value->'categoryLabel')='string'
        AND c.label IS NOT DISTINCT FROM plan.value->>'categoryLabel'
        AND plan.value ? 'categoryParentId'
        AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)
            IS NOT DISTINCT FROM plan.value->'categoryParentId'
        AND batch.result->'items'->(plan.ord::integer-1)->>'categoryId'=c.id::text
        AND batch.result->'items'->(plan.ord::integer-1)->>'mode'=m.execution_scope
        AND private.taxonomy_normalize_v1(batch.result->'items'->(plan.ord::integer-1)->>'service')=n.service_key))
   )

 ) SELECT coalesce(jsonb_agg(DISTINCT (jsonb_build_object('service',service,'mode',mode,
   'categoryId',category_id)||CASE WHEN handoff IS NOT NULL THEN jsonb_build_object('handoff',handoff)
     ELSE '{}'::jsonb END)),'[]'::jsonb) INTO v_saved_services FROM bound;


   FOR v_plan IN SELECT value FROM jsonb_array_elements(p_review->'classificationCandidates') LOOP
     v_service:=v_plan->>'service';
     IF (SELECT count(*) FROM jsonb_array_elements(p_review->'reviewedServiceModes') m
       WHERE m->>'service'=v_service AND m->>'mode'=v_plan->>'mode')<>1
       OR v_service=ANY(v_seen) THEN RETURN false; END IF;
     v_seen:=array_append(v_seen,v_service);
     v_one:=private.taxonomy_review_candidate_projection_v2('WORKER_CAPABILITY',jsonb_build_array(v_service),
       jsonb_build_array(jsonb_build_object('service',v_service,'mode',v_plan->>'mode')),v_owned,(p_review->>'conversationId')::uuid);
     IF v_one->>'status'='READY' AND v_one#>'{classificationCandidates,0}'=v_plan THEN CONTINUE; END IF;
     -- No current proposal may be overridden, even when it is invalid or
     -- explicitly clears a previous mode/handoff. Only missing old hints reuse.
     IF v_plan->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v_hints,'[]'::jsonb)) h
         WHERE private.taxonomy_normalize_v1(h->>'service')=private.taxonomy_normalize_v1(v_service))
       OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_saved_services) saved
         WHERE saved->>'service'=v_service AND saved->>'mode'=v_plan->>'mode'
           AND saved->>'categoryId'=v_plan->>'categoryId'
           AND saved->'handoff' IS NOT DISTINCT FROM v_plan->'handoff')
       OR private.worker_remote_review_ready_v1(p_review||jsonb_build_object(
         'profile',jsonb_build_object('skills',jsonb_build_array(v_service)),
         'reviewedServiceModes',jsonb_build_array(jsonb_build_object('service',v_service,'mode',v_plan->>'mode')),
         'classificationCandidates',jsonb_build_array(v_plan))) IS NOT TRUE
     THEN RETURN false; END IF;
   END LOOP;
   RETURN cardinality(v_seen)=jsonb_array_length(p_review#>'{profile,skills}');
 END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_review->'classificationCandidates') p
   WHERE p->>'action' IS DISTINCT FROM 'REUSE_EXISTING') THEN RETURN false; END IF;
 -- Only today's complete exact canonical/registered-alias set. User-selected
 -- modes never admit a future category or extend an existing category's scope.
 v_exact:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',
   p_review#>'{profile,skills}',p_review->'reviewedServiceModes');
 SELECT jsonb_agg(p.value-'handoff' ORDER BY p.ord) INTO v_plans
 FROM jsonb_array_elements(p_review->'classificationCandidates') WITH ORDINALITY p(value,ord);
 IF v_exact->>'status'='READY'
   AND p_review->'classificationCatalogVersion'=v_exact->'classificationCatalogVersion'
   AND p_review->'classificationCatalogFingerprint'=v_exact->'classificationCatalogFingerprint'
   AND p_review->'reviewedServiceModes'=v_exact->'reviewedServiceModes'
   AND v_plans=v_exact->'classificationCandidates' THEN RETURN true; END IF;

 -- No additional AI authority: complete current signed READY only.
 -- The caller validates the immutable owner/revision/source/digest/expiry
 -- and this helper rechecks the existing exact leaf ID, REMOTE scope, witness,
 -- consented service set and catalog fingerprint. No new/extended category
 -- or global alias is approved here.
 IF p_review->'classificationCatalogVersion' IS DISTINCT FROM
     (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
 OR p_review->>'classificationCatalogFingerprint' IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1()
 OR jsonb_array_length(p_review->'classificationCandidates')
    IS DISTINCT FROM jsonb_array_length(p_review#>'{profile,skills}')
 OR jsonb_array_length(p_review->'reviewedServiceModes')
    IS DISTINCT FROM jsonb_array_length(p_review#>'{profile,skills}')
 THEN RETURN false; END IF;
 FOR v_plan IN SELECT value FROM jsonb_array_elements(p_review->'classificationCandidates') LOOP
   IF v_plan->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
     OR v_plan->>'mode' IS DISTINCT FROM 'REMOTE'
     OR jsonb_typeof(v_plan->'service') IS DISTINCT FROM 'string'
     OR length(btrim(v_plan->>'service')) NOT BETWEEN 3 AND 120
     OR v_plan->>'categoryId' IS NULL
     OR char_length(v_plan->>'categoryId') IS DISTINCT FROM 36
     OR v_plan->>'categoryId' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
     OR NOT (v_plan ? 'categoryLabel' AND v_plan ? 'categoryParentId')
     OR jsonb_typeof(v_plan->'categoryLabel') IS DISTINCT FROM 'string'
     OR (v_plan ? 'handoff' AND private.taxonomy_handoff_valid_v1(v_plan->'handoff') IS NOT TRUE)
   THEN RETURN false; END IF;
   v_service:=private.taxonomy_normalize_v1(v_plan->>'service');
   IF v_service IS NULL OR v_service=ANY(v_seen)
      OR private.taxonomy_risk_triage_v1(v_plan->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
   THEN RETURN false; END IF;
   SELECT count(*) INTO v_n FROM jsonb_array_elements_text(p_review#>'{profile,skills}') s(value)
     WHERE private.taxonomy_normalize_v1(s.value)=v_service;
   IF v_n<>1 THEN RETURN false; END IF;
   SELECT count(*) INTO v_n FROM jsonb_array_elements(p_review->'reviewedServiceModes') m(value)
     WHERE private.taxonomy_normalize_v1(m.value->>'service')=v_service AND m.value->>'mode'='REMOTE';
   IF v_n<>1 THEN RETURN false; END IF;
   v_category:=(v_plan->>'categoryId')::uuid;
   IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
      JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope='REMOTE'
      WHERE c.id=v_category AND c.state='ESTABLISHED'
        AND c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel'
        AND coalesce(to_jsonb(c.parent_id),'null'::jsonb) IS NOT DISTINCT FROM v_plan->'categoryParentId'
        AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
          WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
        AND private.taxonomy_category_path_valid_v1(c.id))
   THEN RETURN false; END IF;
   v_seen:=array_append(v_seen,v_service);
 END LOOP;
 RETURN cardinality(v_seen)=jsonb_array_length(p_review#>'{profile,skills}');
END; $function$;

CREATE OR REPLACE FUNCTION private.worker_saved_areas_v1(aid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select coalesce((select r.envelope#>'{profile,workAreas}' from private.worker_ai_saves s
 join private.worker_ai_reviews r on r.id=s.review_id and r.account_id=s.account_id
 where s.account_id=aid order by s.created_at desc,s.review_id desc limit 1),'[]'::jsonb);
$function$;

CREATE OR REPLACE FUNCTION private.worker_saved_remote_only_v1(aid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select coalesce((select r.envelope->>'classificationState'='READY'
 and jsonb_array_length(r.envelope->'reviewedServiceModes')>0
 and not exists(select 1 from jsonb_array_elements(r.envelope->'reviewedServiceModes') m where m->>'mode'<>'REMOTE')
 from private.worker_ai_saves s join private.worker_ai_reviews r on r.id=s.review_id and r.account_id=s.account_id
 where s.account_id=aid order by s.created_at desc,s.review_id desc limit 1),false);
$function$;

CREATE OR REPLACE FUNCTION public.covered_slots(n public.needs)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(sum(s.covered_slots), 0)::integer
    from public.need_selections s
   where s.need_id = n.id and s.status = 'SELECTED';
$function$;

CREATE OR REPLACE FUNCTION public.discovery_fold_v1(value text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
begin
  -- DISCOVERY-GRAD (owner 2026-10-07): the one fold that FINDING words and places uses, never what is shown or stored.
  -- Lower case (Serbian ICU), then Serbian Latin and Serbian Cyrillic letters to plain Latin, letter by letter: c with caron
  -- and c with acute -> c, s with caron -> s, z with caron -> z, d with stroke -> dj (so the dj spelling and the d-with-stroke
  -- spelling are one word), Cyrillic dje -> dj, lje -> lj, nje -> nj, dzhe -> dz, tshe -> c and every other Serbian Cyrillic
  -- letter to its Latin letter. Every other character stays as it is: the fold maps letters and never removes one, so a
  -- text that contained a word before still contains it afterwards.
  return translate(replace(replace(replace(replace(replace(lower(value collate pg_catalog."sr-Latn-RS-x-icu"),chr(273),'dj'),chr(1106),'dj'),chr(1113),'lj'),chr(1114),'nj'),chr(1119),'dz'),
    chr(269)||chr(263)||chr(353)||chr(382)||chr(1072)||chr(1073)||chr(1074)||chr(1075)||chr(1076)||chr(1077)||chr(1078)||chr(1079)||chr(1080)||chr(1112)||chr(1082)||chr(1083)||chr(1084)||chr(1085)||chr(1086)||chr(1087)||chr(1088)||chr(1089)||chr(1090)||chr(1115)||chr(1091)||chr(1092)||chr(1093)||chr(1094)||chr(1095)||chr(1096),
    'ccszabvgdezzijklmnoprstcufhccs');
end
$function$;

CREATE OR REPLACE FUNCTION public.discovery_for_me_categories_v1()
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Load 09.12: the categories at or below a service the CALLER confirmed with an active mode (the service path of a task
  -- runs up through parent_id, so a task outside this set cannot match the caller). Null without a V2 catalog: no filter.
  -- Only category ids, no other account's data.
  select case when not exists(select 1 from private.work_taxonomy_categories c where c.state='ESTABLISHED' and c.node_kind='ROOT') then null
   else coalesce((with recursive d(id) as (
      select m.category_id from private.taxonomy_confirmed_worker_modes_v1 m where m.worker_account_id=auth.uid() and m.active
      union select c.id from private.work_taxonomy_categories c join d on c.parent_id=d.id)
     select array_agg(id) from d),'{}'::uuid[]) end;
$function$;

CREATE OR REPLACE FUNCTION public.discovery_for_me_state_v1()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- DISCOVERY-ZAMENE (owner 2026-10-07): may "Za mene" run for the caller, and where is the caller's circle? One jsonb document:
  -- state ACTIVE, NOT_ACTIVE, MISSING or AUTH_REQUIRED, and (when the worker has an approximate point) lat, lng and radiusKm.
  select case when auth.uid() is null then jsonb_build_object('state','AUTH_REQUIRED')
    else coalesce((select jsonb_build_object('state',case when p.profile_status='ACTIVE' then 'ACTIVE' else 'NOT_ACTIVE' end,
        'lat',pref.approximate_lat,'lng',pref.approximate_lng,'radiusKm',private.effective_radius_km(p.radius_km))
      from public.app_profiles p left join public.worker_match_preferences pref on pref.worker_profile_id=p.id
      where p.account_id=auth.uid() and p.kind='WORKER'),jsonb_build_object('state','MISSING')) end;
$function$;

CREATE OR REPLACE FUNCTION public.discovery_for_me_v1(p_need_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- DISCOVERY-ZAMENE (owner 2026-10-07): does this OPEN public task match the CALLER's own worker profile? The profile is
  -- always the caller's (auth.uid()); a task that is not open and published answers false, so nothing beyond Discovery leaks.
  select coalesce((select private.worker_need_match_v1(n.id,p.id)
    from public.needs n
    join public.app_profiles p on p.account_id=auth.uid() and p.kind='WORKER' and p.profile_status='ACTIVE'
   where n.id=p_need_id and n.status in ('PUBLISHED','SELECTION') and n.published_at is not null
     and n.remaining_search_closed_at is null),false);
$function$;

CREATE OR REPLACE FUNCTION public.discovery_remote_admitted_v1(p_need_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Same visibility as the discovery list: a hidden, draft or closed task answers false.
  SELECT EXISTS(SELECT 1 FROM public.needs n WHERE n.id=p_need_id AND n.status IN ('PUBLISHED','SELECTION') AND n.published_at IS NOT NULL)
    AND coalesce(private.taxonomy_need_scope_admitted_v2(p_need_id,'REMOTE'),false);
$function$;

CREATE OR REPLACE FUNCTION public.fn_is_party(p_agreement_id uuid, p_uid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select exists (select 1 from public.agreements a
    where a.id = p_agreement_id and (a.requester_account_id = p_uid or a.worker_account_id = p_uid));
$function$;

CREATE OR REPLACE FUNCTION public.fn_need_covered_slots(p_need_id uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(sum(s.covered_slots), 0)::integer
    from public.need_selections s
   where s.need_id = p_need_id
     and s.status = 'SELECTED';
$function$;

CREATE OR REPLACE FUNCTION public.fn_need_urgency(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case when n.id is null then null else jsonb_build_object(
    'needId', n.id,
    'level', 'NORMAL',
    'activatedAt', null,
    'expiresAt', null,
    'policyVersion', null,
    'reasonCodes', jsonb_build_array('URGENCY_RETIRED'),
    'authoritative', true)
  end
  from public.needs n where n.id = p_need_id;
$function$;

CREATE OR REPLACE FUNCTION public.fn_safety_need_grant_valid(p_need_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select auth.uid() is not null and exists(select 1 from public.agreements a join public.access_grants g on g.agreement_id=a.id
 where a.need_id=p_need_id and a.status='CONFIRMED' and a.worker_account_id=auth.uid()
 and private.agreement_exact_location_applicable_v1(a.id)
 and g.channel='EXACT_LOCATION' and g.status='GRANTED' and g.granted_to_account_id=auth.uid() and g.granted_by_account_id=a.requester_account_id
 and (g.expires_at is null or g.expires_at>statement_timestamp()) and private.safety_grant_valid(g.granted_by_account_id,g.granted_to_account_id,g.granted_at)); $function$;

CREATE OR REPLACE FUNCTION public.handle_uskoci_auth_user_created()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  -- No email fallback. An email local part is frequently a real name or a handle the
  -- person never chose to publish, and this value is shown to other users.
  profile_name text := COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'full_name'), ''), 'USKOČI korisnik');
  -- No invented city. Empty is honest and the app can ask; a guessed city is a false
  -- fact that feeds discovery and matching.
  profile_city text := COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'city'), ''), '');
  profile_phone text := COALESCE(NULLIF(trim(NEW.phone), ''), NULLIF(trim(NEW.raw_user_meta_data->>'phone'), ''), '');
  initial_mode text := CASE WHEN NEW.raw_user_meta_data->>'mode' = 'worker' THEN 'worker' ELSE 'requester' END;
  initial_skills text[] := public.metadata_text_array(NEW.raw_user_meta_data->'skills');
BEGIN
  INSERT INTO public.app_accounts(id,email,full_name,city,phone,active_mode,onboarding_complete)
  VALUES(NEW.id,COALESCE(NEW.email,''),profile_name,profile_city,profile_phone,initial_mode,false)
  ON CONFLICT(id) DO UPDATE SET
    email=EXCLUDED.email,
    full_name=CASE WHEN public.app_accounts.full_name='' THEN EXCLUDED.full_name ELSE public.app_accounts.full_name END,
    city=CASE WHEN public.app_accounts.city='' THEN EXCLUDED.city ELSE public.app_accounts.city END,
    phone=CASE WHEN public.app_accounts.phone='' THEN EXCLUDED.phone ELSE public.app_accounts.phone END;

  -- PKG-027d: no headline or bio is written for the person. Other people read these fields as the
  -- person's own words, so they start empty and only the person fills them.
  INSERT INTO public.app_profiles(account_id,kind,display_name,city,headline,bio,radius_km,available_now)
  VALUES(NEW.id,'REQUESTER',profile_name,profile_city,'','',10,false)
  ON CONFLICT(account_id,kind) DO NOTHING;

  INSERT INTO public.app_profiles(account_id,kind,display_name,city,headline,bio,skills,radius_km,available_now)
  VALUES(NEW.id,'WORKER',profile_name,profile_city,'','',initial_skills,15,false)
  ON CONFLICT(account_id,kind) DO NOTHING;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.handle_uskoci_auth_user_updated()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF NEW.id=OLD.id AND OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL
    AND EXISTS(SELECT 1 FROM private.closure_executions_v5 e JOIN private.closure_actions_v5 a ON a.generation=e.generation AND a.account_id=e.account_id
      WHERE e.account_id=NEW.id AND e.state='EXECUTING' AND a.kind='AUTH_IDENTITY_ERASE' AND a.state='DISPATCHED') THEN RETURN NEW; END IF;
  UPDATE public.app_accounts
  SET email=COALESCE(NEW.email,email),
      phone=COALESCE(NULLIF(trim(NEW.phone),''),phone)
  WHERE id=NEW.id;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.is_my_task(p_need_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if not public.rpc_storage_account_open() then raise exception 'ACCOUNT_NOT_OPEN' using errcode='42501'; end if;
  return exists(select 1 from public.needs n where n.id=p_need_id and n.requester_account_id=auth.uid());
end;
$function$;

CREATE OR REPLACE FUNCTION public.metadata_text_array(value jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  SELECT COALESCE(array_agg(item), ARRAY[]::text[])
  FROM jsonb_array_elements_text(
    CASE WHEN jsonb_typeof(value) = 'array' THEN value ELSE '[]'::jsonb END
  ) AS item;
$function$;

CREATE OR REPLACE FUNCTION public.my_cloud_profile_bundle()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  SELECT jsonb_build_object(
    'account', (SELECT to_jsonb(a) FROM public.app_accounts a WHERE a.id=(SELECT auth.uid())),
    'profiles', COALESCE((SELECT jsonb_agg(to_jsonb(p) ORDER BY CASE p.kind WHEN 'REQUESTER' THEN 0 ELSE 1 END) FROM public.app_profiles p WHERE p.account_id=(SELECT auth.uid())), '[]'::jsonb),
    'availabilityWindows', COALESCE((SELECT jsonb_agg(to_jsonb(w) ORDER BY w.starts_at) FROM public.profile_availability_windows w JOIN public.app_profiles p ON p.id=w.profile_id WHERE p.account_id=(SELECT auth.uid())), '[]'::jsonb),
    'availabilityRules', COALESCE((SELECT jsonb_agg(to_jsonb(r) ORDER BY r.starts_on,r.start_time) FROM public.profile_availability_rules r JOIN public.app_profiles p ON p.id=r.profile_id WHERE p.account_id=(SELECT auth.uid())), '[]'::jsonb)
  );
$function$;

CREATE OR REPLACE FUNCTION public.need_relative_schedule_end_v1(p_kind text, p_published timestamp with time zone, p_timezone text)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- The end of a relative period (today / tomorrow / this week) from its publication; only the given values are read.
  select private.relative_schedule_end_v5(p_kind,p_published,p_timezone);
$function$;

CREATE OR REPLACE FUNCTION public.need_time_open_v1(p_kind text, p_starts timestamp with time zone, p_ends timestamp with time zone, p_published timestamp with time zone, p_timezone text, p_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE
AS $function$
  -- Dopuna 7/9: is a task still searching at p_at, from its own time alone (no application deadline exists). The one rule:
  -- need_search_time_admitted_v1 reads it for one task, the lists for each listed row. Plain SQL without SET so the planner
  -- inlines it into each list (no call per row); every name is schema-qualified.
  select case
    when p_at is null or not pg_catalog.isfinite(p_at) then false
    when p_starts is not null and not pg_catalog.isfinite(p_starts) then false
    when p_ends is not null and (not pg_catalog.isfinite(p_ends) or p_ends <= p_at or (p_starts is not null and p_starts >= p_ends)) then false
    -- A fixed window ends at its end, or at its start when it names no end.
    when p_kind = 'FIXED_WINDOW' then coalesce(pg_catalog.isfinite(coalesce(p_ends,p_starts)) and p_at < coalesce(p_ends,p_starts), false)
    -- A specified completion deadline wins over a derived publication-period end.
    when p_kind in ('TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE') then coalesce(pg_catalog.isfinite(coalesce(p_ends, public.need_relative_schedule_end_v1(p_kind,p_published,p_timezone)))
      and p_at < coalesce(p_ends, public.need_relative_schedule_end_v1(p_kind,p_published,p_timezone)), false)
    -- An explicit generic end is honoured above. A start alone is NOT an invented end.
    when p_kind in ('FLEXIBLE','REMOTE_ANYTIME') then true
    -- Unrecognised time semantics cannot license automatic matching.
    else false end;
$function$;

CREATE OR REPLACE FUNCTION public.p6_discovery_area(area text, city text, remote boolean)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare a text:=public.p6_discovery_unquote(area); c text:=public.p6_discovery_unquote(city);
begin
 if remote then return 'Na daljinu'; end if;
 if a is null then return coalesce(c,'Lokacija nije navedena'); end if;
 if c is null or exists(select 1 from unnest(string_to_array(a,',')) s
   where lower(public.p6_discovery_trim(s) collate pg_catalog."sr-Latn-RS-x-icu")=lower(c collate pg_catalog."sr-Latn-RS-x-icu")) then return a; end if;
 return a||', '||c;
end $function$;

CREATE OR REPLACE FUNCTION public.p6_discovery_civil(value text)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare y integer; m integer; d integer; last_day integer;
begin
 if value is null or value !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then return false; end if;
 y:=left(value,4)::integer; m:=substr(value,6,2)::integer; d:=right(value,2)::integer;
 if m<1 or m>12 then return false; end if;
 last_day:=(array[31,case when y%4=0 and (y%100<>0 or y%400=0) then 29 else 28 end,31,30,31,30,31,31,30,31,30,31])[m];
 return d between 1 and last_day;
end $function$;

CREATE OR REPLACE FUNCTION public.p6_discovery_days(kind text, starts timestamp with time zone, ends timestamp with time zone, zone text, anchor_at timestamp with time zone)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare first_day text; last_day text; today date; instant timestamptz; local_time timestamp; z text:=coalesce(zone,'UTC');
begin
 if starts is not null and isfinite(starts) then
  first_day:=to_char(date_trunc('milliseconds',starts) at time zone z,'YYYY-MM-DD');
 end if;
 if ends is not null and isfinite(ends) then
  instant:=date_trunc('milliseconds',ends); local_time:=instant at time zone z;
  if to_char(local_time,'HH24:MI:SS')='00:00:00' then instant:=instant-interval '1 millisecond'; end if;
  last_day:=to_char(instant at time zone z,'YYYY-MM-DD');
 end if;
 if first_day is not null then return array[first_day,case when last_day>=first_day then last_day when kind='FIXED_WINDOW' then first_day else '9999-12-31' end]; end if;
 if last_day is not null then return case when kind='FIXED_WINDOW' then null else array['0000-01-01',last_day] end; end if;
 today:=(anchor_at at time zone z)::date;
 return case kind
  when 'TODAY_FLEXIBLE' then array[today::text,today::text]
  when 'TOMORROW_FLEXIBLE' then array[(today+1)::text,(today+1)::text]
  when 'WEEK_FLEXIBLE' then array[today::text,(today+(7-extract(isodow from today)::integer))::text]
  when 'FLEXIBLE' then array['0000-01-01','9999-12-31']
  when 'REMOTE_ANYTIME' then array['0000-01-01','9999-12-31'] else null end;
exception when invalid_parameter_value or datetime_field_overflow then return null;
end $function$;

CREATE OR REPLACE FUNCTION public.p6_discovery_key(value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select lower(regexp_replace(public.p6_discovery_trim(value),U&'[\0009\000A\000B\000C\000D\0020\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF]+',' ','g') collate pg_catalog."sr-Latn-RS-x-icu")
$function$;

CREATE OR REPLACE FUNCTION public.p6_discovery_trim(value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select btrim(value, U&'\0009\000A\000B\000C\000D\0020\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF')
$function$;

CREATE OR REPLACE FUNCTION public.p6_discovery_unquote(value text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare t text:=public.p6_discovery_trim(value); inner_text text; a text; b text;
begin
 if length(t)>1 then
  a:=left(t,1); b:=right(t,1);
  if (a,b) in (('"','"'),('„','“'),('“','”'),('''','''')) then
   inner_text:=substr(t,2,length(t)-2);
   if inner_text !~ '["„“”]' and (a<>'''' or strpos(inner_text,'''')=0) then
    return nullif(public.p6_discovery_trim(inner_text),'');
   end if;
  end if;
 end if;
 return nullif(t,'');
end $function$;

CREATE OR REPLACE FUNCTION public.rls_auto_enable()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        EXECUTE format('alter table if exists %s enable row level security', cmd.object_identity);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_abandon_worker_ai(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 perform 1 from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 update public.ai_conversations set status='ABANDONED',completed_at=clock_timestamp() where id=p_conversation_id and account_id=auth.uid() and status='OPEN';
 -- PKG-027b: leaving the conversation also ends its unfinished turn, as leaving an intake conversation does.
 update private.worker_ai_turns set state='FAILED' where conversation_id=p_conversation_id and account_id=auth.uid() and state='PROCESSING';
 return private.worker_ai_document(p_conversation_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_accept_ai_task_review(p_review_id uuid, p_displayed_content_digest text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.ai_task_reviews; c public.ai_conversations; cmd private.ai_task_review_commands;
 source_hash text; f record; saved jsonb; n public.needs;
 v_v2 boolean; v_facts jsonb; v_capture jsonb; v_batch jsonb; v_binding jsonb; v_handoff jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_client_request_id is null or p_displayed_content_digest is null or p_displayed_content_digest !~ '^[a-f0-9]{64}$'
 then raise exception 'TASK_REVIEW_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(u);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:task-review-command:'||u::text||':'||p_client_request_id::text,126));
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=u;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 if r.envelope->>'displayedContentDigest' IS DISTINCT FROM p_displayed_content_digest then raise exception 'TASK_REVIEW_DIGEST_MISMATCH' using errcode='PT409'; end if;
 v_v2:=r.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2';
 select * into c from public.ai_conversations where id=r.conversation_id and account_id=u for update;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 select * into cmd from private.ai_task_review_commands where account_id=u and client_request_id=p_client_request_id;
 if found and cmd.review_id<>r.id then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
 select * into cmd from private.ai_task_review_commands where review_id=r.id and account_id=u;
 if found then
  IF v_v2 AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_need_bindings_v1 b
   WHERE b.owner_account_id=u AND b.source_review_id=r.id AND b.request_key=cmd.client_request_id
    AND b.need_id=cmd.need_id AND b.need_revision=cmd.need_revision AND b.result->>'status'='BOUND_NEED_REVISION_V2')
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
  return private.ai_task_review_command_document(r.id);
 end if;
 if r.expires_at<=clock_timestamp() then raise exception 'TASK_REVIEW_EXPIRED' using errcode='PT409'; end if;
 if c.bound_need_id is not null then
  select * into n from public.needs where id=c.bound_need_id for update;
  if not found or n.requester_account_id<>u then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
  if n.id is distinct from (r.envelope->>'draftId')::uuid or n.revision is distinct from (r.envelope->>'draftRevision')::integer
  then raise exception 'TASK_REVIEW_STALE' using errcode='PT409'; end if;
  if n.status in ('PUBLISHED','SELECTION') and not (r.envelope ? 'replacement') then
   raise exception 'PUBLISHED_TASK_EDIT_NOT_READY' using errcode='P0001';
  end if;
  if r.envelope ? 'replacement' then
   perform private.assert_task_replacement_source((r.envelope#>>'{replacement,sourceNeedId}')::uuid,
    (r.envelope#>>'{replacement,sourceRevision}')::integer,r.envelope#>>'{replacement,sourceFingerprint}');
  elsif private.task_replacement_origin(n.id) is not null and n.status='DRAFT' then
   raise exception 'TASK_REVIEW_STALE' using errcode='PT409';
  end if;
 end if;
 source_hash:=encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex');
 if source_hash<>r.source_hash then raise exception 'TASK_REVIEW_STALE' using errcode='PT409'; end if;
 if r.policy_binding is distinct from private.ai_task_review_policy(r.envelope#>>'{location,taskCountryCode}')
 then raise exception 'TASK_REVIEW_POLICY_STALE' using errcode='PT409'; end if;
 if exists(select 1 from jsonb_array_elements(r.envelope->'publicProjection') identity_fact
  where identity_fact->>'key'='need.verified_identity_required' and identity_fact->'value'='true'::jsonb)
 then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
 if r.envelope->'canAccept' is distinct from 'true'::jsonb then raise exception 'TASK_REVIEW_INCOMPLETE' using errcode='22023'; end if;
 -- A previously displayed V1 review cannot create a new revision after typed
 -- cutover. Existing ACCEPTED/PUBLISHED command replay stays above this gate.
 -- Serialize with catalog writers at the same point as typed capture validation.
 IF NOT v_v2 THEN
  PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
  THEN RAISE EXCEPTION 'TASK_REVIEW_STALE' USING ERRCODE='PT409'; END IF;
 END IF;
 IF v_v2 THEN
  IF r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
   OR r.envelope->>'accountId' IS DISTINCT FROM u::text
   OR r.envelope->>'reviewId' IS DISTINCT FROM r.id::text
   OR p_displayed_content_digest IS DISTINCT FROM encode(extensions.digest(jsonb_build_object(
    'envelope',r.envelope-'displayedContentDigest','policy',r.policy_binding)::text,'sha256'),'hex')
   OR jsonb_typeof(r.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
  v_facts:=private.taxonomy_need_review_facts_v2(r.envelope);
  v_handoff:=NULLIF(v_facts->'handoff','null'::jsonb);
  SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','NEED_SERVICE',
   'catalogVersion',r.envelope->'classificationCatalogVersion',
   'catalogFingerprint',r.envelope->'classificationCatalogFingerprint',
   'proposals',coalesce(jsonb_agg(plan-'handoff' ORDER BY ord),'[]'::jsonb))
   INTO v_capture FROM jsonb_array_elements(r.envelope->'classificationCandidates') WITH ORDINALITY p(plan,ord);
  -- Same catalog fence as admission; no stale confirmation after draft writes.
  PERFORM private.taxonomy_validate_capture_v2(v_capture,'NEED_SERVICE',v_facts->'slots');
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') p
   WHERE p?'handoff' AND (p->>'mode' IS DISTINCT FROM 'REMOTE' OR p->'handoff' IS DISTINCT FROM v_handoff))
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
 END IF;
 -- Acceptance is confined to the exact server-stored IDs and normalized geography
 -- displayed by this review. No client loop or new/unseen AI turn can be accepted.
 perform public.rpc_save_need_location_review(c.id,r.envelope->>'geographyRevision',r.envelope->'location',true);
 for f in select id from public.ai_structured_facts where conversation_id=c.id and superseded_at is null
  and fact_key not in('need.task_country_code','need.task_geography','need.exact_address','need.access_notes','need.resolved_location') order by fact_key loop
  perform public.rpc_ai_confirm_fact(f.id);
 end loop;
 IF v_v2 AND v_facts->'scopes' ? 'REMOTE' AND
  (SELECT count(*) FROM public.ai_structured_facts fact WHERE fact.conversation_id=c.id AND fact.account_id=u
   AND fact.superseded_at IS NULL AND fact.fact_key='need.handoff' AND fact.status='CONFIRMED' AND fact.fact_value=v_handoff)<>1
 THEN RAISE EXCEPTION 'TASK_REVIEW_HANDOFF_STALE' USING ERRCODE='PT409'; END IF;
 if r.envelope ? 'replacement' and (r.envelope#>>'{replacement,targetBaseRevision}')::integer=0 then
  saved:=private.stage_task_replacement(c.id,r.requester_profile_id,'v5-replacement:'||r.id::text,r.envelope->'replacement');
 elsif c.bound_need_id is null then
  saved:=public.rpc_save_need_draft_from_review(c.id,r.requester_profile_id,'v5-draft:'||r.id::text);
 else
  saved:=public.rpc_confirm_need_edit_from_review_v2(c.bound_need_id,(r.envelope->>'draftRevision')::integer,c.id,'v5-edit:'||r.id::text);
 end if;
 insert into private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state)
 values(r.id,u,p_client_request_id,(saved->>'needId')::uuid,(saved->>'revision')::integer,'ACCEPTED');
 IF v_v2 THEN
  -- The older draft writer stores handoff only for REMOTE geography. A mixed
  -- task keeps its physical anchor, but also stores its signed handoff in
  -- the SAME requirement row. Do not write any address into this receipt.
  IF v_facts->'scopes'='["ON_SITE","REMOTE"]'::jsonb THEN
   INSERT INTO public.need_requirement_details(need_id,critical_conditions,handoff)
    VALUES((saved->>'needId')::uuid,ARRAY['Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)],v_handoff)
    ON CONFLICT(need_id) DO UPDATE SET
     critical_conditions=array_append(array_remove(
       CASE WHEN public.need_requirement_details.handoff IS NULL THEN public.need_requirement_details.critical_conditions
        ELSE array_remove(public.need_requirement_details.critical_conditions,
          'Predaja: '||private.taxonomy_handoff_display_v1(public.need_requirement_details.handoff)) END,
       'Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)),
       'Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)),
     handoff=v_handoff,updated_at=statement_timestamp();
  END IF;
  v_batch:=private.taxonomy_commit_signed_capture_v2(u,p_client_request_id,'NEED_SERVICE',r.id);
  IF v_batch->>'status' IS DISTINCT FROM 'COMMITTED_V2'
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
  v_binding:=public.rpc_taxonomy_bind_reviewed_need_service(u,p_client_request_id,r.id,(saved->>'needId')::uuid,(saved->>'revision')::integer);
  IF v_binding->>'status' IS DISTINCT FROM 'BOUND_NEED_REVISION_V2'
   OR v_binding->'executionScopes' IS DISTINCT FROM v_facts->'scopes'
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
 END IF;
 return private.ai_task_review_command_document(r.id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_accept_legal_bundle(p_client_request_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  v_request_id text:=btrim(coalesce(p_client_request_id,''));
  terms_row private.legal_document_versions%rowtype;
  privacy_row private.legal_document_versions%rowtype;
  existing public.account_legal_acceptance_events%rowtype;
  created public.account_legal_acceptance_events%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if char_length(v_request_id)<16 or char_length(v_request_id)>96 or v_request_id !~ '^[A-Za-z0-9_-]+$' then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023';
  end if;

  select * into terms_row
  from private.legal_document_versions d
  where d.document_kind='TERMS' and d.is_active
    and d.published_at<=statement_timestamp() and d.effective_at<=statement_timestamp()
    and d.retired_at is null
  for share;

  select * into privacy_row
  from private.legal_document_versions d
  where d.document_kind='PRIVACY' and d.is_active
    and d.published_at<=statement_timestamp() and d.effective_at<=statement_timestamp()
    and d.retired_at is null
  for share;

  if terms_row.id is null or privacy_row.id is null then
    raise exception 'LEGAL_DOCUMENTS_NOT_PUBLISHED' using errcode='55000';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(u::text||E'\n'||v_request_id,4412));

  select * into existing
  from public.account_legal_acceptance_events a
  where a.account_id=u and a.request_id=v_request_id;

  if found then
    if existing.terms_document_id<>terms_row.id
       or existing.terms_content_sha256<>terms_row.content_sha256
       or existing.privacy_document_id<>privacy_row.id
       or existing.privacy_content_sha256<>privacy_row.content_sha256 then
      raise exception 'LEGAL_ACCEPTANCE_REQUEST_REUSED_FOR_DIFFERENT_BUNDLE' using errcode='22023';
    end if;
    return jsonb_build_object(
      'accepted',true,'idempotentReplay',true,'acceptedAt',existing.accepted_at,
      'termsVersion',existing.terms_version_label,'termsSha256',existing.terms_content_sha256,
      'privacyVersion',existing.privacy_version_label,'privacySha256',existing.privacy_content_sha256
    );
  end if;

  insert into public.account_legal_acceptance_events(
    account_id,request_id,
    terms_document_id,terms_version_label,terms_content_sha256,
    privacy_document_id,privacy_version_label,privacy_content_sha256,
    acceptance_context
  ) values (
    u,v_request_id,
    terms_row.id,terms_row.version_label,terms_row.content_sha256,
    privacy_row.id,privacy_row.version_label,privacy_row.content_sha256,
    'ACCOUNT_TERMS_PRIVACY_ACK'
  ) returning * into created;

  perform private.audit_marketplace(
    u,'LEGAL_BUNDLE_ACCEPTED','SYSTEM',created.id,null,
    jsonb_build_object(
      'termsVersion',created.terms_version_label,'termsSha256',created.terms_content_sha256,
      'privacyVersion',created.privacy_version_label,'privacySha256',created.privacy_content_sha256
    )
  );

  return jsonb_build_object(
    'accepted',true,'idempotentReplay',false,'acceptedAt',created.accepted_at,
    'termsVersion',created.terms_version_label,'termsSha256',created.terms_content_sha256,
    'privacyVersion',created.privacy_version_label,'privacySha256',created.privacy_content_sha256
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_accept_reviewed_legal_bundle(p_client_request_id text, p_terms_sha256 text, p_privacy_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb; r jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_client_request_id is null or length(p_client_request_id) not between 16 and 96 or p_client_request_id !~ '^[A-Za-z0-9_-]+$' then
  raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023'; end if;
 if p_terms_sha256 is null or p_terms_sha256 !~ '^[0-9a-f]{64}$' or p_privacy_sha256 is null or p_privacy_sha256 !~ '^[0-9a-f]{64}$' then
  raise exception 'LEGAL_REVIEW_CHANGED' using errcode='22023';
 end if;
 -- Protect the active-document pointer as well as row bytes against publication
 -- between review validation and the existing immutable ledger writer.
 lock table private.legal_document_versions in share mode;
 b:=public.rpc_get_legal_bundle();
 if b->>'ready'<>'true' then raise exception 'LEGAL_DOCUMENTS_NOT_PUBLISHED' using errcode='55000'; end if;
 if not exists(select 1 from jsonb_array_elements(b->'documents') d where d->>'kind'='TERMS' and d->>'sha256'=p_terms_sha256)
 or not exists(select 1 from jsonb_array_elements(b->'documents') d where d->>'kind'='PRIVACY' and d->>'sha256'=p_privacy_sha256) then
  raise exception 'LEGAL_REVIEW_CHANGED' using errcode='PT409';
 end if;
 r:=public.rpc_accept_legal_bundle(p_client_request_id);
 return r||jsonb_build_object('accountId',auth.uid(),'clientRequestId',p_client_request_id,'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_admit_account_lineage_service(p_account_id uuid, p_lineage text, p_reason text, p_source_ref text, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_current private.account_lineage_v5;
  v_next integer;
begin
  if p_account_id is null or p_lineage is null or p_reason is null or p_source_ref is null
     or p_expected_revision is null or p_expected_revision < 0 then
    raise exception 'ACCOUNT_LINEAGE_INPUT_INVALID' using errcode = '22023';
  end if;
  if not exists (select 1 from auth.users u where u.id = p_account_id) then
    raise exception 'ACCOUNT_LINEAGE_ACCOUNT_NOT_FOUND' using errcode = '42501';
  end if;

  -- One writer at a time per account, so a concurrent reclassification cannot
  -- interleave and leave the history disagreeing with the current row.
  perform pg_advisory_xact_lock(hashtextextended('uskoci:account-lineage:'||p_account_id::text, 150));

  select * into v_current from private.account_lineage_v5 where account_id = p_account_id for update;

  if not found then
    if p_expected_revision <> 0 then
      raise exception 'ACCOUNT_LINEAGE_REVISION_CONFLICT' using errcode = 'PT409';
    end if;
    v_next := 1;
    insert into private.account_lineage_v5(account_id, lineage, reason, source_ref, revision)
      values (p_account_id, p_lineage, btrim(p_reason), btrim(p_source_ref), v_next);
  else
    if v_current.revision <> p_expected_revision then
      raise exception 'ACCOUNT_LINEAGE_REVISION_CONFLICT' using errcode = 'PT409';
    end if;
    -- An identical restatement is a no-op rather than a new revision, so replaying
    -- the same admission never inflates the history.
    if v_current.lineage = p_lineage and v_current.reason = btrim(p_reason)
       and v_current.source_ref = btrim(p_source_ref) then
      return jsonb_build_object('accountId', p_account_id, 'lineage', v_current.lineage,
        'reason', v_current.reason, 'sourceRef', v_current.source_ref,
        'revision', v_current.revision, 'changed', false, 'authoritative', true);
    end if;
    v_next := v_current.revision + 1;
    update private.account_lineage_v5
       set lineage = p_lineage, reason = btrim(p_reason), source_ref = btrim(p_source_ref),
           revision = v_next, updated_at = clock_timestamp()
     where account_id = p_account_id;
  end if;

  insert into private.account_lineage_events_v5(account_id, from_lineage, to_lineage, reason, source_ref, revision)
    values (p_account_id, v_current.lineage, p_lineage, btrim(p_reason), btrim(p_source_ref), v_next);

  return jsonb_build_object('accountId', p_account_id, 'lineage', p_lineage,
    'reason', btrim(p_reason), 'sourceRef', btrim(p_source_ref),
    'revision', v_next, 'changed', true, 'authoritative', true);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_cancellation_v1(p_agreement_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
begin
  -- CANCEL-INFO (2026-10-07): "Otkazano {datum} - {ko} - {razlog}" for the Dogovori list and detail, for the CALLER's own
  -- Dogovori only. The reason is the canceller's own message in the Dogovor's conversation, which both parties already read there
  -- (the chat readers show it whatever a later block says), so this discloses nothing beyond the Dogovor. An id that is not the
  -- caller's Dogovor, or does not exist, is simply left out (no error that would reveal it). Up to 100 ids per call, in the order
  -- given, each once.
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if private.closure_account_restricted(v_uid) then raise exception 'ACCOUNT_CLOSING' using errcode = '42501'; end if;
  if p_agreement_ids is null or cardinality(p_agreement_ids) not between 1 and 100 or array_ndims(p_agreement_ids) <> 1
     or array_position(p_agreement_ids, null) is not null then
    raise exception 'INVALID_AGREEMENT_IDS' using errcode = '22023';
  end if;
  select coalesce(jsonb_agg(x.item order by x.ord), '[]'::jsonb) into v_items
  from (
    select ids.ord, jsonb_build_object(
        'agreementId', a.id,
        'cancelled', a.status = 'CANCELLED',
        'cancelledAt', f.facts->'cancelledAt',
        'cancelledBy', f.facts->'cancelledBy',
        'cancelledByMe', case when f.facts->>'cancelledByAccountId' is null then null
                              else (f.facts->>'cancelledByAccountId')::uuid = v_uid end,
        'reason', f.facts->'reason',
        'reasonState', f.facts->'reasonState') as item
      from (select u.id, min(u.ord) as ord from unnest(p_agreement_ids) with ordinality u(id, ord) group by u.id) ids
      join public.agreements a on a.id = ids.id and v_uid in (a.requester_account_id, a.worker_account_id)
      left join lateral (select private.agreement_cancellation_facts_v1(a.id) as facts) f on a.status = 'CANCELLED'
  ) x;
  return jsonb_build_object('schema', 'AGREEMENT_CANCELLATION_V1', 'items', v_items, 'asOf', statement_timestamp(), 'authoritative', true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_invalidation_visible_v1(p_agreement_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid; ag public.agreements;
begin
  if p_agreement_id is null then return false; end if;
  begin
    u:=private.support_auth_v5(auth.uid());
    select * into ag from public.agreements where id=p_agreement_id;
    if not found or (u is distinct from ag.requester_account_id and u is distinct from ag.worker_account_id)
      or ag.status not in('CONFIRMED','SUPERSEDED') then return false; end if;
    -- Per-event RLS: no cached channel-membership decision and no client-supplied account ID.
    perform private.closure_assert_open(ag.requester_account_id,ag.worker_account_id);
    perform private.support_auth_v5(u);
    return true;
  exception when sqlstate '28000' or sqlstate '42501' then return false;
  end;
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_mutual_cancel_v1(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid := auth.uid();
  a public.agreements%rowtype;
  m private.agreement_mutual_cancellations_v1;
  v_latest jsonb;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if private.closure_account_restricted(uid) then raise exception 'ACCOUNT_CLOSING' using errcode = '42501'; end if;
  select * into a from public.agreements where id = p_agreement_id;
  -- Not the caller's Dogovor (or none): nothing to say, and nothing revealed.
  if not found or uid not in (a.requester_account_id, a.worker_account_id) then return null; end if;
  select * into m from private.agreement_mutual_cancellations_v1 where agreement_id = a.id order by created_at desc, id desc limit 1;
  if found then v_latest := private.mutual_cancel_receipt_v1(m, uid); end if;
  return jsonb_build_object('schema', 'AGREEMENT_MUTUAL_CANCEL_V1', 'agreementId', a.id, 'latest', v_latest,
    'canPropose', a.status = 'CONFIRMED'
      and exists (select 1 from public.agreement_execution x where x.agreement_id = a.id and x.state = 'CONFIRMED')
      and not private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
      and not private.closure_account_restricted(a.requester_account_id) and not private.closure_account_restricted(a.worker_account_id)
      and coalesce(v_latest->>'status', '') <> 'PENDING',
    'asOf', statement_timestamp(), 'authoritative', true);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_photo_read_service_v5(p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_photo_uploads_v5;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 perform private.agreement_photo_context_v5(p_account_id,p_agreement_id,null,false);
 select * into a from private.agreement_photo_uploads_v5 where id=p_asset_id and agreement_id=p_agreement_id and state='READY';
 if not found or(p_message_id is null and(a.account_id<>p_account_id or a.attached_message_id is not null))
 or(p_message_id is not null and not exists(select 1 from public.agreement_messages m where m.id=p_message_id and m.agreement_id=p_agreement_id
  and m.agreement_version=a.agreement_version and a.attached_message_id=m.id and a.id=any(m.photo_asset_ids))) then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 return jsonb_build_object('assetId',a.id,'agreementId',a.agreement_id,'messageId',p_message_id,'bucket','profile-media','path',a.storage_path,'sha256',a.sanitized_sha256,'contentType','image/jpeg','byteSize',a.byte_size,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_photo_upload_service_v5(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_photo_uploads_v5;ag public.agreements;v jsonb:=coalesce(p_input,'{}');acquired boolean:=false;items jsonb;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_agreement_id is null or jsonb_typeof(v)<>'object' or p_operation is null
 or p_operation not in('CLAIM','READ','CANCEL','LIST','STAGE','DISPATCH','SETTLE','FAIL') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation<>'SETTLE' and not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 if p_operation='LIST' then
  if v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  perform private.agreement_photo_context_v5(p_account_id,p_agreement_id,null,false);
  select coalesce(jsonb_agg(private.agreement_photo_document_v5(x) order by x.created_at desc),'[]') into items
  from(select * from private.agreement_photo_uploads_v5 where account_id=p_account_id and agreement_id=p_agreement_id and state not in('FAILED','CANCELLED') and attached_message_id is null order by created_at desc limit 120)x;
  return jsonb_build_object('accountId',p_account_id,'agreementId',p_agreement_id,'uploads',items,'authoritative',true);
 end if;
 if p_key is null or p_version is null or p_version<1 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation in('CLAIM','STAGE','DISPATCH') then
  ag:=private.agreement_photo_context_v5(p_account_id,p_agreement_id,p_version,true);
 elsif p_operation<>'SETTLE' then
  perform private.agreement_photo_context_v5(p_account_id,p_agreement_id,null,false);
 end if;
 perform pg_advisory_xact_lock(private.agreement_photo_key_v5(p_account_id));
 select * into a from private.agreement_photo_uploads_v5 where account_id=p_account_id and client_request_id=p_key for update;
 if found and(a.agreement_id<>p_agreement_id or a.agreement_version<>p_version) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','CANCEL','DISPATCH','FAIL') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation='READ' then
  if a.id is null then return jsonb_build_object('receipt',jsonb_build_object('accountId',p_account_id,'agreementId',p_agreement_id,'agreementVersion',p_version,'clientRequestId',p_key,
   'assetId',null,'state','ABSENT','attachedMessageId',null,'photo',null,'authoritative',true));end if;
 elsif p_operation='CANCEL' then
  if a.id is null then insert into private.agreement_photo_uploads_v5(account_id,agreement_id,agreement_version,client_request_id,state,cancelled_at)
   values(p_account_id,p_agreement_id,p_version,p_key,'CANCELLED',clock_timestamp()) returning * into a;
  elsif a.attached_message_id is null and a.state<>'CANCELLED' then update private.agreement_photo_uploads_v5 set state='CANCELLED',cancelled_at=clock_timestamp() where id=a.id returning * into a;end if;
 elsif p_operation='CLAIM' then
  if v-array['sha256','byteSize','contentType']<>'{}' or not(v?&array['sha256','byteSize','contentType'])
  or jsonb_typeof(v->'sha256')<>'string' or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$'
  or jsonb_typeof(v->'byteSize')<>'number' or(v->>'byteSize')!~'^[1-9][0-9]{0,7}$' or(v->>'byteSize')::integer>10485760
  or jsonb_typeof(v->'contentType')<>'string' or v->>'contentType' not in('image/jpeg','image/png','image/webp') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.id is not null then
   if a.state<>'CANCELLED' and(a.input_sha256<>v->>'sha256' or a.input_bytes<>(v->>'byteSize')::integer or a.input_type<>v->>'contentType') then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  else
   if(select count(*) from private.agreement_photo_uploads_v5 where account_id=p_account_id and admitted_at>clock_timestamp()-interval '24 hours')>=120
   or(select count(*) from private.agreement_photo_uploads_v5 where account_id=p_account_id and admitted_at>clock_timestamp()-interval '1 minute')>=12 then raise exception 'MEDIA_RATE_LIMITED' using errcode='54000';end if;
   insert into private.agreement_photo_uploads_v5(account_id,agreement_id,agreement_version,client_request_id,state,input_sha256,input_bytes,input_type,admitted_at)
   values(p_account_id,p_agreement_id,p_version,p_key,'PROCESSING',v->>'sha256',(v->>'byteSize')::integer,v->>'contentType',clock_timestamp()) returning * into a;acquired:=true;
  end if;
 elsif a.id is null then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';
 elsif p_operation='STAGE' then
  if v-array['attemptId','sha256','width','height','byteSize']<>'{}' or not(v?&array['attemptId','sha256','width','height','byteSize'])
  or jsonb_typeof(v->'attemptId')<>'string' or v->>'attemptId' is distinct from a.attempt_id::text
  or jsonb_typeof(v->'sha256')<>'string' or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$'
  or exists(select 1 from unnest(array['width','height','byteSize'])k where jsonb_typeof(v->k)<>'number' or(v->>k)!~'^[1-9][0-9]{0,7}$')
  or(v->>'width')::integer>1600 or(v->>'height')::integer>1600 or(v->>'byteSize')::integer>5242880 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.state='PROCESSING' then update private.agreement_photo_uploads_v5 set state='STAGED',sanitized_sha256=v->>'sha256',storage_path=p_account_id::text||'/agreement-v5/'||a.id::text||'/'||(v->>'sha256')||'.jpg',
   width=(v->>'width')::integer,height=(v->>'height')::integer,byte_size=(v->>'byteSize')::integer where id=a.id returning * into a;
  elsif a.state<>'CANCELLED' and(a.sanitized_sha256 is distinct from v->>'sha256' or a.width is distinct from(v->>'width')::integer or a.height is distinct from(v->>'height')::integer or a.byte_size is distinct from(v->>'byteSize')::integer) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 elsif p_operation='DISPATCH' then
  if a.state='STAGED' and a.dispatch_state='NOT_DISPATCHED' then update private.agreement_photo_uploads_v5 set dispatch_state='DISPATCHING' where id=a.id returning * into a;acquired:=true;end if;
 elsif p_operation='SETTLE' then
  if v-array['sha256','outcome']<>'{}' or not(v?&array['sha256','outcome']) or jsonb_typeof(v->'sha256')<>'string'
  or v->>'sha256' is distinct from a.sanitized_sha256 or v->>'outcome' not in('STORED','REJECTED') or jsonb_typeof(v->'outcome')<>'string'
  or a.dispatch_state='NOT_DISPATCHED' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.dispatch_state='SETTLED' and a.dispatch_outcome<>v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  update private.agreement_photo_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome=v->>'outcome',
   state=case when state='CANCELLED' then state when v->>'outcome'='STORED' then 'READY' else 'FAILED' end where id=a.id returning * into a;
 elsif p_operation='FAIL' then
  if a.state='PROCESSING' then update private.agreement_photo_uploads_v5 set state='FAILED' where id=a.id returning * into a;end if;
 end if;
 return private.agreement_photo_transfer_v5(a)||jsonb_build_object('acquired',acquired);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_voice_read_service_v1(p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode = '42501'; end if;
  if not private.push_session_valid(p_account_id, p_session_id) then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  perform private.agreement_voice_context_v1(p_account_id, p_agreement_id, null, false);
  select * into a from private.agreement_voice_uploads_v1 where id = p_asset_id and agreement_id = p_agreement_id and state = 'READY';
  if not found or (p_message_id is null and (a.account_id <> p_account_id or a.attached_message_id is not null))
     or (p_message_id is not null and not exists(select 1 from public.agreement_messages m where m.id = p_message_id and m.agreement_id = p_agreement_id
         and m.agreement_version = a.agreement_version and a.attached_message_id = m.id and m.voice_asset_id = a.id)) then
    raise exception 'MEDIA_NOT_FOUND' using errcode = '42501';
  end if;
  return jsonb_build_object('assetId', a.id, 'agreementId', a.agreement_id, 'messageId', p_message_id, 'bucket', 'agreement-voice', 'path', a.storage_path,
    'sha256', a.validated_sha256, 'contentType', 'audio/mp4', 'byteSize', a.byte_size, 'durationMs', a.duration_ms, 'authoritative', true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_voice_upload_service_v1(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1; ag public.agreements; v jsonb := coalesce(p_input, '{}'); acquired boolean := false; items jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode = '42501'; end if;
  if p_account_id is null or p_agreement_id is null or jsonb_typeof(v) <> 'object' or p_operation is null
     or p_operation not in ('CLAIM','READ','CANCEL','LIST','STAGE','DISPATCH','SETTLE','FAIL') then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
  end if;
  if p_operation <> 'SETTLE' and not private.push_session_valid(p_account_id, p_session_id) then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_operation = 'LIST' then
    if v <> '{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
    perform private.agreement_voice_context_v1(p_account_id, p_agreement_id, null, false);
    select coalesce(jsonb_agg(private.agreement_voice_document_v1(x) order by x.created_at desc), '[]') into items
      from (select * from private.agreement_voice_uploads_v1 where account_id = p_account_id and agreement_id = p_agreement_id
              and state not in ('FAILED','CANCELLED') and attached_message_id is null order by created_at desc limit 20) x;
    return jsonb_build_object('accountId', p_account_id, 'agreementId', p_agreement_id, 'uploads', items, 'authoritative', true);
  end if;
  if p_key is null or p_version is null or p_version < 1 then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  if p_operation in ('CLAIM','STAGE','DISPATCH') then
    ag := private.agreement_voice_context_v1(p_account_id, p_agreement_id, p_version, true);
  elsif p_operation <> 'SETTLE' then
    perform private.agreement_voice_context_v1(p_account_id, p_agreement_id, null, false);
  end if;
  perform pg_advisory_xact_lock(private.agreement_voice_key_v1(p_account_id));
  select * into a from private.agreement_voice_uploads_v1 where account_id = p_account_id and client_request_id = p_key for update;
  if found and (a.agreement_id <> p_agreement_id or a.agreement_version <> p_version) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409'; end if;
  if p_operation in ('READ','CANCEL','DISPATCH') and v <> '{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  -- Dopuna 9 t.17: FAIL may carry the finite phase the server parser refused (never bytes, names or paths).
  if p_operation = 'FAIL' and v <> '{}' and (v - 'reason' <> '{}' or jsonb_typeof(v->'reason') <> 'string' or v->>'reason' not in ('VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID','VOICE_PARSER_EXCEPTION')) then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  if p_operation = 'READ' then
    if a.id is null then
      return jsonb_build_object('receipt', jsonb_build_object('accountId', p_account_id, 'agreementId', p_agreement_id, 'agreementVersion', p_version, 'clientRequestId', p_key,
        'assetId', null, 'state', 'ABSENT', 'attachedMessageId', null, 'voice', null, 'authoritative', true));
    end if;
  elsif p_operation = 'CANCEL' then
    if a.id is null then
      insert into private.agreement_voice_uploads_v1(account_id, agreement_id, agreement_version, client_request_id, state, cancelled_at)
        values (p_account_id, p_agreement_id, p_version, p_key, 'CANCELLED', clock_timestamp()) returning * into a;
    elsif a.attached_message_id is null and a.state <> 'CANCELLED' then
      update private.agreement_voice_uploads_v1 set state = 'CANCELLED', cancelled_at = clock_timestamp() where id = a.id returning * into a;
    end if;
  elsif p_operation = 'CLAIM' then
    if v - array['sha256','byteSize','contentType'] <> '{}' or not (v ?& array['sha256','byteSize','contentType'])
       or jsonb_typeof(v->'sha256') <> 'string' or coalesce(v->>'sha256', '') !~ '^[a-f0-9]{64}$'
       or jsonb_typeof(v->'byteSize') <> 'number' or (v->>'byteSize') !~ '^[1-9][0-9]{0,7}$' or (v->>'byteSize')::integer > 4194304
       or jsonb_typeof(v->'contentType') <> 'string' or v->>'contentType' <> 'audio/mp4' then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.id is not null then
      if a.state <> 'CANCELLED' and (a.input_sha256 <> v->>'sha256' or a.input_bytes <> (v->>'byteSize')::integer or a.input_type <> v->>'contentType') then
        raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409';
      end if;
    else
      if (select count(*) from private.agreement_voice_uploads_v1 where account_id = p_account_id and admitted_at > clock_timestamp() - interval '24 hours') >= 60
         or (select count(*) from private.agreement_voice_uploads_v1 where account_id = p_account_id and admitted_at > clock_timestamp() - interval '1 minute') >= 6 then
        raise exception 'MEDIA_RATE_LIMITED' using errcode = '54000';
      end if;
      insert into private.agreement_voice_uploads_v1(account_id, agreement_id, agreement_version, client_request_id, state, input_sha256, input_bytes, input_type, admitted_at)
        values (p_account_id, p_agreement_id, p_version, p_key, 'PROCESSING', v->>'sha256', (v->>'byteSize')::integer, v->>'contentType', clock_timestamp()) returning * into a;
      acquired := true;
    end if;
  elsif a.id is null then raise exception 'MEDIA_NOT_FOUND' using errcode = '42501';
  elsif p_operation = 'STAGE' then
    -- No transformation is made in V1: the validated bytes ARE the input bytes, so the staged hash and size must equal the claimed ones.
    if v - array['attemptId','sha256','byteSize','durationMs'] <> '{}' or not (v ?& array['attemptId','sha256','byteSize','durationMs'])
       or jsonb_typeof(v->'attemptId') <> 'string' or v->>'attemptId' is distinct from a.attempt_id::text
       or jsonb_typeof(v->'sha256') <> 'string' or coalesce(v->>'sha256', '') !~ '^[a-f0-9]{64}$'
       or exists(select 1 from unnest(array['byteSize','durationMs']) k where jsonb_typeof(v->k) <> 'number' or (v->>k) !~ '^[1-9][0-9]{0,7}$')
       or (v->>'byteSize')::integer > 4194304 or (v->>'durationMs')::integer not between 300 and 300000
       or (a.input_sha256 is not null and (v->>'sha256' is distinct from a.input_sha256 or (v->>'byteSize')::integer is distinct from a.input_bytes)) then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.state = 'PROCESSING' then
      update private.agreement_voice_uploads_v1 set state = 'STAGED', validated_sha256 = v->>'sha256',
        storage_path = p_account_id::text || '/agreement-voice-v1/' || a.id::text || '/' || (v->>'sha256') || '.m4a',
        byte_size = (v->>'byteSize')::integer, duration_ms = (v->>'durationMs')::integer where id = a.id returning * into a;
    elsif a.state <> 'CANCELLED' and (a.validated_sha256 is distinct from v->>'sha256' or a.byte_size is distinct from (v->>'byteSize')::integer
        or a.duration_ms is distinct from (v->>'durationMs')::integer) then
      raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409';
    end if;
  elsif p_operation = 'DISPATCH' then
    if a.state = 'STAGED' and a.dispatch_state = 'NOT_DISPATCHED' then
      update private.agreement_voice_uploads_v1 set dispatch_state = 'DISPATCHING' where id = a.id returning * into a; acquired := true;
    end if;
  elsif p_operation = 'SETTLE' then
    if v - array['sha256','outcome'] <> '{}' or not (v ?& array['sha256','outcome']) or jsonb_typeof(v->'sha256') <> 'string'
       or v->>'sha256' is distinct from a.validated_sha256 or v->>'outcome' not in ('STORED','REJECTED') or jsonb_typeof(v->'outcome') <> 'string'
       or a.dispatch_state = 'NOT_DISPATCHED' then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.dispatch_state = 'SETTLED' and a.dispatch_outcome <> v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409'; end if;
    update private.agreement_voice_uploads_v1 set dispatch_state = 'SETTLED', dispatch_outcome = v->>'outcome',
      state = case when state = 'CANCELLED' then state when v->>'outcome' = 'STORED' then 'READY' else 'FAILED' end where id = a.id returning * into a;
  elsif p_operation = 'FAIL' then
    if a.state = 'PROCESSING' then update private.agreement_voice_uploads_v1 set state = 'FAILED', failure_reason = v->>'reason' where id = a.id returning * into a; end if;
  end if;
  return private.agreement_voice_transfer_v1(a) || jsonb_build_object('acquired', acquired);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_abandon_need_conversation_v2(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare actor uuid:=auth.uid();c public.ai_conversations;replayed boolean;
begin
 if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||actor::text,0));
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=actor for update;
 if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 if c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' or c.bound_need_id is not null
 or c.need_edit_base_fingerprint is not null or c.status not in('OPEN','ABANDONED')
 then raise exception 'CONVERSATION_NOT_ABANDONABLE' using errcode='P0001';end if;
 replayed:=c.status='ABANDONED';
 if not replayed then
  update public.ai_conversations set status='ABANDONED' where id=c.id;
  update private.ai_need_turn_commands set state='FAILED',updated_at=clock_timestamp() where conversation_id=c.id and state='PROCESSING';
 end if;
 return jsonb_build_object('conversationId',c.id,'status','ABANDONED','authoritative',true,'idempotentReplay',replayed);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_apply_interview_turn_service(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_conv public.ai_conversations%rowtype;
  v_item jsonb;
  v_key text;
  v_value text;
  v_evidence text;
  v_confidence numeric;
  v_fact_id uuid;
  v_fact_ids uuid[] := '{}'::uuid[];
  v_previous_ids uuid[];
  v_user_message_id uuid;
  v_assistant_message_id uuid;
  v_proposals jsonb := coalesce(p_proposals, '[]'::jsonb);
begin
  if p_account_id is null or p_conversation_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22004'; end if;
  if coalesce(char_length(btrim(p_user_message)),0) < 1 or char_length(btrim(p_user_message)) > 4000 then raise exception 'USER_MESSAGE_INVALID' using errcode='22023'; end if;
  if coalesce(char_length(btrim(p_assistant_message)),0) < 1 or char_length(btrim(p_assistant_message)) > 1000 then raise exception 'ASSISTANT_MESSAGE_INVALID' using errcode='22023'; end if;
  if p_safety not in ('ALLOW','CLARIFY','REVIEW','BLOCK') then raise exception 'SAFETY_DECISION_INVALID' using errcode='22023'; end if;
  if jsonb_typeof(v_proposals) <> 'array' or jsonb_array_length(v_proposals) > 10 then raise exception 'PROPOSALS_INVALID' using errcode='22023'; end if;

  select * into v_conv from public.ai_conversations where id=p_conversation_id for update;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if v_conv.account_id <> p_account_id then raise exception 'CONVERSATION_OWNER_MISMATCH' using errcode='42501'; end if;
  if v_conv.purpose <> 'NEED_INTAKE' then raise exception 'CONVERSATION_PURPOSE_MISMATCH' using errcode='P0001'; end if;
  if v_conv.status <> 'OPEN' then raise exception 'CONVERSATION_CLOSED' using errcode='P0001'; end if;

  for v_item in select value from jsonb_array_elements(v_proposals)
  loop
    if jsonb_typeof(v_item) <> 'object' then raise exception 'PROPOSAL_OBJECT_REQUIRED' using errcode='22023'; end if;
    v_key := nullif(btrim(v_item->>'key'),'');
    v_value := nullif(btrim(v_item->>'value'),'');
    v_evidence := nullif(btrim(v_item->>'evidence'),'');
    if v_key is null or v_key not in ('naslov','opis','kategorija','datum','vreme','polaziste','odrediste','osoba','vozilo','uslovi','mode','execution_location_mode') then raise exception 'FACT_KEY_INVALID' using errcode='22023',detail=coalesce(v_key,'NULL'); end if;
    if v_value is null or char_length(v_value) > 2000 then raise exception 'FACT_VALUE_INVALID' using errcode='22023',detail=v_key; end if;
    if v_evidence is null or char_length(v_evidence) > 500 then raise exception 'FACT_EVIDENCE_INVALID' using errcode='22023',detail=v_key; end if;
    begin v_confidence := (v_item->>'confidence')::numeric; exception when invalid_text_representation then raise exception 'FACT_CONFIDENCE_INVALID' using errcode='22023',detail=v_key; end;
    if v_confidence is null or v_confidence < 0 or v_confidence > 1 then raise exception 'FACT_CONFIDENCE_INVALID' using errcode='22023',detail=v_key; end if;

    v_fact_id := extensions.gen_random_uuid();
    with superseded as (
      update public.ai_structured_facts
         set superseded_at=statement_timestamp(), superseded_by=null
       where conversation_id=p_conversation_id and fact_key=v_key and superseded_at is null
       returning id
    ) select coalesce(array_agg(id),'{}'::uuid[]) into v_previous_ids from superseded;

    insert into public.ai_structured_facts(
      id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,confidence,evidence_excerpt
    ) values (
      v_fact_id,p_account_id,p_conversation_id,v_conv.bound_need_id,v_key,to_jsonb(v_value),'NEEDS_CONFIRMATION','AI_INFERENCE','NEED_DRAFT',v_confidence,v_evidence
    );

    if cardinality(v_previous_ids) > 0 then
      update public.ai_structured_facts set superseded_by=v_fact_id where id=any(v_previous_ids);
    end if;
    v_fact_ids := array_append(v_fact_ids,v_fact_id);
  end loop;

  insert into public.ai_messages(account_id,conversation_id,role,body)
  values(p_account_id,p_conversation_id,'USER',btrim(p_user_message)) returning id into v_user_message_id;
  insert into public.ai_messages(account_id,conversation_id,role,body,safety,proposed_fact_ids)
  values(p_account_id,p_conversation_id,'ASSISTANT',btrim(p_assistant_message),p_safety,v_fact_ids) returning id into v_assistant_message_id;

  return jsonb_build_object('conversationId',p_conversation_id,'userMessageId',v_user_message_id,'assistantMessageId',v_assistant_message_id,'proposedCount',cardinality(v_fact_ids),'proposedFactIds',to_jsonb(v_fact_ids),'safety',p_safety,'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_apply_interview_turn_v2_service(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_conv public.ai_conversations%rowtype;
  v_item jsonb;
  v_key text;
  v_value jsonb;
  v_display text;
  v_evidence text;
  v_confidence numeric;
  v_value_type text;
  v_fact_id uuid;
  v_fact_ids uuid[]:='{}'::uuid[];
  v_previous_ids uuid[];
  v_user_message_id uuid;
  v_assistant_message_id uuid;
  v_proposals jsonb:=coalesce(p_proposals,'[]'::jsonb);
  v_price_invalidation_seen boolean:=FALSE;
  v_schedule_clear_seen boolean:=FALSE;
begin
  if p_account_id is null or p_conversation_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22004'; end if;
  if coalesce(char_length(btrim(p_user_message)),0)<1 or char_length(btrim(p_user_message))>4000 then raise exception 'USER_MESSAGE_INVALID' using errcode='22023'; end if;
  if coalesce(char_length(btrim(p_assistant_message)),0)<1 or char_length(btrim(p_assistant_message))>1500 then raise exception 'ASSISTANT_MESSAGE_INVALID' using errcode='22023'; end if;
  if p_safety not in ('ALLOW','CLARIFY','REVIEW','BLOCK') then raise exception 'SAFETY_DECISION_INVALID' using errcode='22023'; end if;
  if jsonb_typeof(v_proposals)<>'array' or jsonb_array_length(v_proposals)>22 then raise exception 'PROPOSALS_INVALID' using errcode='22023'; end if;
  if p_safety='BLOCK' and jsonb_array_length(v_proposals)>0 then raise exception 'BLOCK_CANNOT_PERSIST_PROPOSALS' using errcode='22023'; end if;

  select * into v_conv
    from public.ai_conversations
   where id=p_conversation_id
   for update;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if v_conv.account_id<>p_account_id then raise exception 'CONVERSATION_OWNER_MISMATCH' using errcode='42501'; end if;
  if v_conv.purpose<>'NEED_INTAKE' then raise exception 'CONVERSATION_PURPOSE_MISMATCH' using errcode='P0001'; end if;
  if v_conv.fact_schema_version<>'NEED_FACT_V2' then raise exception 'V2_CONVERSATION_REQUIRED' using errcode='P0001'; end if;
  if v_conv.status<>'OPEN' then raise exception 'CONVERSATION_CLOSED' using errcode='P0001'; end if;

  for v_item in select value from jsonb_array_elements(v_proposals)
  loop
    if jsonb_typeof(v_item)<>'object' then raise exception 'PROPOSAL_OBJECT_REQUIRED' using errcode='22023'; end if;

    -- R07a: a single, owner-scoped retraction changes price meaning only.
    -- A classification or model reply may request this, but the service-only
    -- writer validates it in the SAME transaction as the persisted turn.
    IF v_item->>'action'='INVALIDATE_PRICE' THEN
      IF p_safety NOT IN ('CLARIFY','REVIEW') OR v_price_invalidation_seen
        OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(v_item)) <> 2
        OR NOT (v_item ? 'reason')
        OR v_item->>'reason' IS NULL
        OR v_item->>'reason' NOT IN ('UNSUPPORTED_CURRENCY','AMBIGUOUS_CURRENCY','UNSUPPORTED_PRICE_BASIS')
        OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_proposals) concurrent_fact
                   WHERE concurrent_fact->>'key' IN ('need.price_mode','need.price_rsd','need.price_basis'))
      THEN
        RAISE EXCEPTION 'AI_PRICE_INVALIDATION_INVALID' USING errcode='22023';
      END IF;
      UPDATE public.ai_structured_facts
         SET superseded_at=statement_timestamp(),superseded_by=NULL
       WHERE account_id=p_account_id AND conversation_id=p_conversation_id
         AND fact_schema_version='NEED_FACT_V2' AND scope='NEED_DRAFT'
         AND fact_key IN ('need.price_mode','need.price_rsd','need.price_basis')
         AND superseded_at IS NULL;
      v_price_invalidation_seen:=TRUE;
      CONTINUE;
    END IF;
    -- AI-7 (owner, 06.12.2026): a schedule changed to flexible or "po dogovoru" keeps no stale bound. Only together with a new
    -- schedule kind in the SAME turn; it supersedes only the bounds this turn does not set again.
    IF v_item->>'action'='CLEAR_SCHEDULE_BOUNDS' THEN
      IF p_safety NOT IN ('ALLOW','CLARIFY') OR v_schedule_clear_seen
        OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(v_item)) <> 1
        OR NOT EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_proposals) kind_fact
                        WHERE kind_fact->>'key'='need.schedule_kind')
      THEN
        RAISE EXCEPTION 'AI_SCHEDULE_CLEAR_INVALID' USING errcode='22023';
      END IF;
      UPDATE public.ai_structured_facts
         SET superseded_at=statement_timestamp(),superseded_by=NULL
       WHERE account_id=p_account_id AND conversation_id=p_conversation_id
         AND fact_schema_version='NEED_FACT_V2' AND scope='NEED_DRAFT'
         AND fact_key IN ('need.starts_at','need.ends_at')
         AND fact_key NOT IN (SELECT bound->>'key' FROM pg_catalog.jsonb_array_elements(v_proposals) bound
                               WHERE bound->>'key' IS NOT NULL)
         AND superseded_at IS NULL;
      v_schedule_clear_seen:=TRUE;
      CONTINUE;
    END IF;
    IF v_item ? 'action' THEN
      RAISE EXCEPTION 'AI_ACTION_UNSUPPORTED' USING errcode='22023';
    END IF;
    v_key:=nullif(btrim(v_item->>'key'),'');
    v_value:=v_item->'value';
    v_display:=nullif(btrim(v_item->>'displayValue'),'');
    v_evidence:=nullif(btrim(v_item->>'evidence'),'');
    if v_key in('need.resolved_location','need.public_photo_paths') then raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;
    if v_key is null then raise exception 'V2_FACT_KEY_INVALID' using errcode='22023'; end if;
    if v_display is null or char_length(v_display)>1000 then raise exception 'V2_FACT_DISPLAY_INVALID' using errcode='22023',detail=v_key; end if;
    if v_evidence is null or char_length(v_evidence)>500 then raise exception 'V2_FACT_EVIDENCE_INVALID' using errcode='22023',detail=v_key; end if;
    begin v_confidence:=(v_item->>'confidence')::numeric; exception when others then raise exception 'V2_FACT_CONFIDENCE_INVALID' using errcode='22023',detail=v_key; end;
    if v_confidence is null or v_confidence<0 or v_confidence>1 then raise exception 'V2_FACT_CONFIDENCE_INVALID' using errcode='22023',detail=v_key; end if;

    select value_type into v_value_type from private.need_fact_registry where fact_key=v_key;
    if not found then raise exception 'V2_FACT_KEY_INVALID' using errcode='22023',detail=v_key; end if;
    perform private.validate_need_v2_fact(v_key,v_value);

    v_fact_id:=extensions.gen_random_uuid();
    with superseded as (
      update public.ai_structured_facts
         set superseded_at=statement_timestamp(),superseded_by=null
       where conversation_id=p_conversation_id
         and fact_key=v_key
         and superseded_at is null
       returning id
    )
    select coalesce(array_agg(id),'{}'::uuid[]) into v_previous_ids from superseded;

    insert into public.ai_structured_facts(
      id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
      confidence,evidence_excerpt,fact_schema_version,value_type,display_value
    ) values (
      v_fact_id,p_account_id,p_conversation_id,v_conv.bound_need_id,v_key,v_value,
      'NEEDS_CONFIRMATION','AI_INFERENCE','NEED_DRAFT',v_confidence,v_evidence,
      'NEED_FACT_V2',v_value_type,v_display
    );

    if cardinality(v_previous_ids)>0 then
      update public.ai_structured_facts set superseded_by=v_fact_id where id=any(v_previous_ids);
    end if;
    v_fact_ids:=array_append(v_fact_ids,v_fact_id);
  end loop;

  insert into public.ai_messages(account_id,conversation_id,role,body)
  values(p_account_id,p_conversation_id,'USER',btrim(p_user_message))
  returning id into v_user_message_id;

  insert into public.ai_messages(account_id,conversation_id,role,body,safety,proposed_fact_ids)
  values(p_account_id,p_conversation_id,'ASSISTANT',btrim(p_assistant_message),p_safety,v_fact_ids)
  returning id into v_assistant_message_id;

  return jsonb_build_object(
    'conversationId',p_conversation_id,
    'userMessageId',v_user_message_id,
    'assistantMessageId',v_assistant_message_id,
    'proposedCount',cardinality(v_fact_ids),
    'proposedFactIds',to_jsonb(v_fact_ids),
    'schemaVersion','NEED_FACT_V2',
    'safety',p_safety,
    'authoritative',true
  );
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_apply_legacy_need_turn_service(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;
begin
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'LEGACY_TEXT_V1' or c.status<>'OPEN'
 then raise exception 'LEGACY_CONVERSATION_REQUIRED' using errcode='P0001';end if;
 return public.rpc_ai_apply_interview_turn_service(p_account_id,p_conversation_id,p_user_message,p_assistant_message,p_safety,p_proposals);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_cancel_need_turn_v2(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a uuid:=auth.uid();c public.ai_conversations;t private.ai_need_turn_commands;
begin
 if a is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 if p_client_request_id is null then raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';end if;
 perform private.closure_assert_open(a);
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||a::text,0));
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=a for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 select * into t from private.ai_need_turn_commands where account_id=a and client_request_id=p_client_request_id for update;
 if found and t.conversation_id<>c.id then raise exception 'AI_REQUEST_ID_REUSED' using errcode='22023';end if;
 if t.cancelled_at is not null then return public.rpc_ai_recover_need_turn_v2(c.id,p_client_request_id);end if;
 if c.status<>'OPEN' or t.state='SUCCEEDED' or (t.provider_dispatched and t.state<>'PROCESSING') then
  return public.rpc_ai_recover_need_turn_v2(c.id,p_client_request_id);end if;
 if t.turn_id is null then
  -- Tombstone a request not yet visible to readback. A delayed Edge claim sees
  -- this same account/key under the same lock and can never obtain an attempt.
  insert into private.ai_need_turn_commands(account_id,conversation_id,client_request_id,request_hash,state,cancelled_at)
  values(a,c.id,p_client_request_id,repeat('0',64),'FAILED',clock_timestamp());
 else
  update private.ai_need_turn_commands set state='FAILED',cancelled_at=clock_timestamp(),updated_at=clock_timestamp()
  where account_id=a and client_request_id=p_client_request_id;
 end if;
 return public.rpc_ai_recover_need_turn_v2(c.id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_claim_need_location_turn_v1_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text, p_location_context jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if p_location_context is null then raise exception 'LOCATION_CONTEXT_INVALID' using errcode='PT409';end if;
 return private.ai_claim_need_turn_context_v1(p_account_id,p_conversation_id,p_client_request_id,p_user_message,p_location_context);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_claim_need_turn_v2_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select private.ai_claim_need_turn_context_v1(p_account_id,p_conversation_id,p_client_request_id,p_user_message,null);
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_complete_need_location_turn_v1_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;t private.ai_need_turn_commands;raw jsonb;receipt_value jsonb;hash_value text;now_at timestamptz;
begin
 if p_account_id is null or p_conversation_id is null or p_client_request_id is null or p_attempt_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22023';end if;
 if p_location_context is null or not private.ai_location_context_valid(p_location_context) or p_location_action is null or p_location_action not in('CONFIRM_DISPLAYED','CORRECT','CLARIFY','CONTINUE') then raise exception 'LOCATION_CONTEXT_INVALID' using errcode='PT409';end if;
 if p_location_action='CONFIRM_DISPLAYED' and (p_location_context->>'phase'<>'PROPOSAL' or p_location_context->'proposal'='null'::jsonb or p_proposals is distinct from '[]'::jsonb or p_safety is distinct from 'ALLOW') then raise exception 'LOCATION_CONFIRMATION_INVALID' using errcode='PT409';end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 select * into t from private.ai_need_turn_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 hash_value:=private.ai_location_request_hash(c.id,p_user_message,p_location_context);
 if not found or t.conversation_id<>c.id or t.request_hash<>hash_value then raise exception 'AI_REQUEST_ID_REUSED' using errcode='PT409';end if;
 if t.state='SUCCEEDED' then return private.ai_location_turn_document(p_account_id,c.id,p_client_request_id);end if;
 if t.state<>'PROCESSING' or t.attempt_id<>p_attempt_id or not t.provider_dispatched or t.cancelled_at is not null then return private.ai_location_turn_document(p_account_id,c.id,p_client_request_id);end if;
 now_at:=clock_timestamp();
 if c.status<>'OPEN' or t.lease_expires_at<=now_at or not private.ai_location_review_matches(c.id,p_location_context) or t.context_hash is distinct from (private.ai_need_turn_context(c.id)->>'sha256') then
  update private.ai_need_turn_commands set state='FAILED',updated_at=now_at where account_id=p_account_id and client_request_id=p_client_request_id;
  return private.ai_location_turn_document(p_account_id,c.id,p_client_request_id);
 end if;
 -- Existing V2 writer owns proposal validation, supersession, provenance and messages.
 raw:=public.rpc_ai_apply_interview_turn_v2_service(p_account_id,c.id,p_user_message,p_assistant_message,p_safety,p_proposals);
 receipt_value:=jsonb_build_object('userMessageId',raw->'userMessageId','assistantMessageId',raw->'assistantMessageId',
  'proposedCount',raw->'proposedCount','safety',raw->'safety','schemaVersion',raw->'schemaVersion','authoritative',raw->'authoritative');
 if raw->>'conversationId' is distinct from c.id::text or raw->>'schemaVersion' is distinct from 'NEED_FACT_V2'
  or raw->'authoritative' is distinct from 'true'::jsonb or raw->>'userMessageId' is null or raw->>'assistantMessageId' is null
  or (raw->>'proposedCount')::integer not between 0 and 12
 then raise exception 'AI_TURN_RECEIPT_INVALID' using errcode='P0001';end if;
 receipt_value:=receipt_value||jsonb_build_object('location',jsonb_build_object('version',1,
  'promptToken',p_location_context->'promptToken','reviewRevision',p_location_context->'reviewRevision','slot',p_location_context->'slot',
  'proposalId',p_location_context#>'{proposal,id}','action',p_location_action));
 update private.ai_need_turn_commands set state='SUCCEEDED',receipt=receipt_value,updated_at=clock_timestamp()
 where account_id=p_account_id and client_request_id=p_client_request_id;
 return private.ai_location_turn_document(p_account_id,c.id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_complete_need_location_turn_with_first_plan_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text, p_taxonomy_plan jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE completed jsonb;plan jsonb;was_completed boolean;
BEGIN
 was_completed:=private.taxonomy_first_plan_lock_v1(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id,'NEED_SERVICE');
 completed:=public.rpc_ai_complete_need_location_turn_v1_service(p_account_id,p_conversation_id,p_client_request_id,
  p_attempt_id,p_user_message,p_assistant_message,p_safety,p_proposals,p_location_context,p_location_action);
 plan:=private.taxonomy_first_plan_complete_receipt_v1(p_account_id,p_conversation_id,p_client_request_id,
  p_attempt_id,'NEED_SERVICE',p_safety,completed->'turn',p_taxonomy_plan,
  private.taxonomy_first_plan_input_digest_v1('rpc_ai_complete_need_location_turn_with_first_plan_service',
   jsonb_build_object('p_user_message',p_user_message,'p_assistant_message',p_assistant_message,
    'p_safety',p_safety,'p_proposals',p_proposals,'p_location_context',p_location_context,
    'p_location_action',p_location_action,'p_taxonomy_plan',p_taxonomy_plan)),was_completed);
 RETURN jsonb_build_object('completion',completed,'firstPlan',plan);
END; $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_complete_need_turn_v2_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN private.ai_complete_need_turn_v2_core(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id,
  p_user_message,p_assistant_message,p_safety,p_proposals,true);
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_complete_need_turn_with_first_plan_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_taxonomy_plan jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE completed jsonb;plan jsonb;was_completed boolean;
BEGIN
 was_completed:=private.taxonomy_first_plan_lock_v1(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id,'NEED_SERVICE');
 completed:=private.ai_complete_need_turn_v2_core(p_account_id,p_conversation_id,p_client_request_id,
  p_attempt_id,p_user_message,p_assistant_message,p_safety,p_proposals,false);
 plan:=private.taxonomy_first_plan_complete_receipt_v1(p_account_id,p_conversation_id,p_client_request_id,
  p_attempt_id,'NEED_SERVICE',p_safety,completed,p_taxonomy_plan,
  private.taxonomy_first_plan_input_digest_v1('rpc_ai_complete_need_turn_with_first_plan_service',
   jsonb_build_object('p_user_message',p_user_message,'p_assistant_message',p_assistant_message,
    'p_safety',p_safety,'p_proposals',p_proposals,'p_taxonomy_plan',p_taxonomy_plan)),was_completed);
 RETURN jsonb_build_object('completion',completed,'firstPlan',plan);
END; $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_confirm_fact(p_fact_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid:=auth.uid(); v_fact public.ai_structured_facts%rowtype; v_conv public.ai_conversations%rowtype;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select * into v_fact from public.ai_structured_facts where id=p_fact_id;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_fact.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  select * into v_conv from public.ai_conversations where id=v_fact.conversation_id for update;
  if not found or v_conv.account_id<>v_uid then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select * into v_fact from public.ai_structured_facts where id=p_fact_id and conversation_id=v_conv.id for update;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_fact.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_fact.fact_key='need.resolved_location' then raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;
  if v_fact.superseded_at is not null then raise exception 'SUPERSEDED' using errcode='P0001'; end if;

  if v_conv.status<>'OPEN' then raise exception 'CONVERSATION_CLOSED' using errcode='P0001'; end if;
  if v_fact.status='CONFIRMED' then
    if v_fact.confirmed_at is null or v_fact.confirmed_by_user_id is null then raise exception 'CONFIRMED_PROVENANCE_INVALID' using errcode='P0001'; end if;
    return p_fact_id;
  end if;
  update public.ai_structured_facts set status='CONFIRMED',confirmed_at=statement_timestamp(),confirmed_by_user_id=v_uid where id=p_fact_id;
  return p_fact_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_correct_fact(p_fact_id uuid, p_value text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid(); v_old public.ai_structured_facts%rowtype; v_conv public.ai_conversations%rowtype;
  v_value text:=nullif(btrim(p_value),''); v_new_id uuid:=extensions.gen_random_uuid(); v_previous_ids uuid[];
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if v_value is null or char_length(v_value)>2000 then raise exception 'FACT_VALUE_INVALID' using errcode='22023'; end if;
  select * into v_old from public.ai_structured_facts where id=p_fact_id;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_old.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  select * into v_conv from public.ai_conversations where id=v_old.conversation_id for update;
  if not found or v_conv.account_id<>v_uid then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select * into v_old from public.ai_structured_facts where id=p_fact_id and conversation_id=v_conv.id for update;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_old.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_old.superseded_at is not null then raise exception 'SUPERSEDED' using errcode='P0001'; end if;
  if v_old.scope<>'NEED_DRAFT' then raise exception 'FACT_SCOPE_NOT_EDITABLE' using errcode='P0001'; end if;

  if v_conv.purpose<>'NEED_INTAKE' or v_conv.status<>'OPEN' then raise exception 'CONVERSATION_NOT_EDITABLE' using errcode='P0001'; end if;

  with superseded as (
    update public.ai_structured_facts set superseded_at=statement_timestamp(),superseded_by=null
     where conversation_id=v_old.conversation_id and fact_key=v_old.fact_key and superseded_at is null
     returning id
  ) select coalesce(array_agg(id),'{}'::uuid[]) into v_previous_ids from superseded;

  insert into public.ai_structured_facts(
    id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,confidence,evidence_excerpt,confirmed_by_user_id,confirmed_at
  ) values (
    v_new_id,v_uid,v_old.conversation_id,v_old.subject_need_id,v_old.fact_key,to_jsonb(v_value),'CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,null,v_uid,statement_timestamp()
  );
  if cardinality(v_previous_ids)>0 then update public.ai_structured_facts set superseded_by=v_new_id where id=any(v_previous_ids); end if;
  return v_new_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_correct_fact_v2(p_fact_id uuid, p_value jsonb, p_display_value text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_old public.ai_structured_facts%rowtype;
  v_conv public.ai_conversations%rowtype;
  v_display text:=nullif(btrim(p_display_value),'');
  v_new_id uuid:=extensions.gen_random_uuid();
  v_previous_ids uuid[];
  v_value_type text;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if v_display is null or char_length(v_display)>1000 then raise exception 'V2_FACT_DISPLAY_INVALID' using errcode='22023'; end if;

  select * into v_old from public.ai_structured_facts where id=p_fact_id;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_old.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  select * into v_conv from public.ai_conversations where id=v_old.conversation_id for update;
  if not found or v_conv.account_id<>v_uid then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select * into v_old from public.ai_structured_facts where id=p_fact_id and conversation_id=v_conv.id for update;
  if not found then raise exception 'FACT_NOT_FOUND' using errcode='P0002'; end if;
  if v_old.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_old.fact_key in('need.resolved_location','need.public_photo_paths') then raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;
  if v_old.superseded_at is not null then raise exception 'SUPERSEDED' using errcode='P0001'; end if;
  if v_old.fact_schema_version<>'NEED_FACT_V2' then raise exception 'V2_FACT_REQUIRED' using errcode='P0001'; end if;
  if v_old.scope<>'NEED_DRAFT' then raise exception 'FACT_SCOPE_NOT_EDITABLE' using errcode='P0001'; end if;


  if v_conv.purpose<>'NEED_INTAKE' or v_conv.status<>'OPEN' or v_conv.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_EDITABLE' using errcode='P0001';
  end if;

  select value_type into v_value_type from private.need_fact_registry where fact_key=v_old.fact_key;
  if not found then raise exception 'V2_FACT_KEY_INVALID' using errcode='22023'; end if;
  perform private.validate_need_v2_fact(v_old.fact_key,p_value);

  with superseded as (
    update public.ai_structured_facts
       set superseded_at=statement_timestamp(),superseded_by=null
     where conversation_id=v_old.conversation_id
       and fact_key=v_old.fact_key
       and superseded_at is null
     returning id
  )
  select coalesce(array_agg(id),'{}'::uuid[]) into v_previous_ids from superseded;

  insert into public.ai_structured_facts(
    id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
    confidence,evidence_excerpt,confirmed_by_user_id,confirmed_at,
    fact_schema_version,value_type,display_value
  ) values (
    v_new_id,v_uid,v_old.conversation_id,v_old.subject_need_id,v_old.fact_key,p_value,
    'CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,null,v_uid,statement_timestamp(),
    'NEED_FACT_V2',v_value_type,v_display
  );

  if cardinality(v_previous_ids)>0 then
    update public.ai_structured_facts set superseded_by=v_new_id where id=any(v_previous_ids);
  end if;

  return v_new_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_dispatch_need_turn_v2_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;t private.ai_need_turn_commands;
begin
 if p_account_id is null or p_conversation_id is null or p_client_request_id is null or p_attempt_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22023';end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 select * into t from private.ai_need_turn_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or t.conversation_id<>c.id or t.attempt_id is distinct from p_attempt_id
 or t.state<>'PROCESSING' or t.cancelled_at is not null or t.provider_dispatched or c.status<>'OPEN'
 or t.lease_expires_at<=clock_timestamp() or t.context_hash is distinct from (private.ai_need_turn_context(c.id)->>'sha256') then return false;end if;
 update private.ai_need_turn_commands set provider_dispatched=true,updated_at=clock_timestamp()
 where account_id=p_account_id and client_request_id=p_client_request_id;
 return true;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_dispatch_prepared_input_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE prepared jsonb;snapshot jsonb;budget private.ai_test_budget_v5;reservation private.ai_test_reservations_v5;
 dispatched boolean;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING errcode='42501';END IF;
 IF p_attempt_id IS NULL OR p_input_sha256 IS NULL OR p_input_sha256!~'^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'R06_INPUT_DISPATCH_IDENTITY_REQUIRED' USING errcode='22023';END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(p_account_id));
 prepared:=public.rpc_ai_read_prepared_input_service(p_account_id,p_conversation_id,p_client_request_id,p_purpose);
 IF prepared->>'state'<>'PREPARED' THEN RETURN jsonb_build_object('state',prepared->>'state','dispatched',false);END IF;
 snapshot:=prepared->'snapshot';
 IF snapshot->>'attemptId' IS DISTINCT FROM p_attempt_id::text OR prepared->>'inputSha256' IS DISTINCT FROM p_input_sha256
 THEN RAISE EXCEPTION 'R06_INPUT_DISPATCH_MISMATCH' USING errcode='55000';END IF;
 SELECT * INTO STRICT budget FROM private.ai_test_budget_v5 WHERE singleton FOR UPDATE;
 -- Use the clock after the lock wait: neither a price window nor a lease can
 -- be extended by a statement that began before it expired.
 IF NOT budget.enabled OR NOT budget.reservation_cap_enforced OR budget.price_valid_until<=clock_timestamp()
  OR budget.reserved_microusd>budget.ceiling_microusd
  OR NOT private.ai_account_eligible_v1(p_account_id)
 THEN RETURN jsonb_build_object('state','NOT_ADMITTED','dispatched',false);END IF;
 SELECT * INTO reservation FROM private.ai_test_reservations_v5
  WHERE id=(snapshot->>'reservationId')::uuid FOR UPDATE;
 IF NOT FOUND OR reservation.operation_id IS DISTINCT FROM p_client_request_id
  OR reservation.account_id IS DISTINCT FROM p_account_id OR reservation.kind<>'LLM'
  OR reservation.max_cost_microusd<>250000 OR reservation.settled_microusd IS NOT NULL
 THEN RETURN jsonb_build_object('state','READ_ONLY','dispatched',false);END IF;
 IF p_purpose='NEED_SERVICE' THEN
  dispatched:=public.rpc_ai_dispatch_need_turn_v2_service(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id);
 ELSE
  dispatched:=(public.rpc_dispatch_worker_ai_turn_service(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id)->'dispatched')='true'::jsonb;
 END IF;
 IF dispatched IS DISTINCT FROM true THEN RETURN jsonb_build_object('state','NOT_DISPATCHED','dispatched',false);END IF;
 IF p_purpose='WORKER_CAPABILITY'
  AND pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||p_account_id::text,0)) THEN
  -- Read held state in a separate volatile statement after acquiring the lock;
  -- a just-committed hold must not be hidden by the pre-acquire snapshot.
  IF NOT EXISTS(SELECT 1 FROM private.retention_holds WHERE account_id=p_account_id AND active
   AND (conversation_id IS NULL OR conversation_id=p_conversation_id))
  AND EXISTS(SELECT 1 FROM private.worker_ai_turns t JOIN public.ai_messages m ON m.id=t.user_message_id
   WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id AND t.client_request_id=p_client_request_id
    AND t.attempt_id=p_attempt_id AND m.account_id=t.account_id AND m.conversation_id=t.conversation_id
    AND m.role='USER' AND m.body=snapshot#>>'{input,userText}') THEN
  UPDATE private.worker_ai_turns SET prepared_input=NULL,prepared_input_sha256=NULL
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id AND client_request_id=p_client_request_id
    AND attempt_id=p_attempt_id AND provider_dispatched AND prepared_input_sha256=p_input_sha256;
  END IF;
 END IF;
 RETURN jsonb_build_object('state','DISPATCHED','dispatched',true,'inputSha256',p_input_sha256,'snapshot',snapshot);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_fail_need_turn_v2_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if p_account_id is null or p_client_request_id is null or p_attempt_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
 perform 1 from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
 if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 update private.ai_need_turn_commands set state='FAILED', updated_at=clock_timestamp()
 where account_id=p_account_id and client_request_id=p_client_request_id and conversation_id=p_conversation_id
 and state='PROCESSING' and attempt_id=p_attempt_id and cancelled_at is null;
 return private.ai_need_turn_status(p_account_id,p_conversation_id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_need_review_v2(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_conv public.ai_conversations%rowtype;
  v_facts jsonb;
  v_missing jsonb;
  v_safety text;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;

  select * into v_conv
    from public.ai_conversations
   where id=p_conversation_id
   for share;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if v_conv.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_conv.purpose<>'NEED_INTAKE' then raise exception 'CONVERSATION_PURPOSE_MISMATCH' using errcode='P0001'; end if;

  -- Ignore null/unsupported rows so they cannot clear an earlier BLOCK.
  -- No supported decision retains the existing conservative REVIEW fallback.
  select coalesce((
    select m.safety from public.ai_messages m
     where m.conversation_id=p_conversation_id
       and m.role='ASSISTANT'
       and m.safety in ('ALLOW','CLARIFY','REVIEW','BLOCK')
     order by m.sequence_no desc
     limit 1
  ),'REVIEW') into v_safety;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id',f.id,
      'key',f.fact_key,
      'value',f.fact_value,
      'displayValue',coalesce(f.display_value,
        case when jsonb_typeof(f.fact_value)='string' then f.fact_value#>>'{}' else f.fact_value::text end),
      'status',f.status,
      'source',f.source,
      'evidence',f.evidence_excerpt,
      'schemaVersion',f.fact_schema_version,
      'valueType',f.value_type,
      'privacyClass',coalesce(r.privacy_class,'PRIVATE'),
      'requiredForDraft',coalesce(r.required_for_draft,false),
      'material',coalesce(r.material,true)
    ) order by f.created_at,f.fact_key
  ),'[]'::jsonb)
    into v_facts
    from public.ai_structured_facts f
    left join private.need_fact_registry r
      on r.fact_key=f.fact_key and f.fact_schema_version='NEED_FACT_V2'
   where f.conversation_id=p_conversation_id
     and f.superseded_at is null;

  if v_conv.fact_schema_version='NEED_FACT_V2' then
    select coalesce(jsonb_agg(r.fact_key order by r.fact_key),'[]'::jsonb)
      into v_missing
      from private.need_fact_registry r
     where r.required_for_draft
       and not exists (
         select 1 from public.ai_structured_facts f
          where f.conversation_id=p_conversation_id
            and f.fact_key=r.fact_key
            and f.fact_schema_version='NEED_FACT_V2'
            and f.status='CONFIRMED'
            and f.superseded_at is null
       );
  else
    v_missing:='[]'::jsonb;
  end if;

  return jsonb_build_object(
    'conversationId',v_conv.id,
    'schemaVersion',v_conv.fact_schema_version,
    'status',v_conv.status,
    'boundNeedId',v_conv.bound_need_id,
    'facts',v_facts,
    'missingRequired',v_missing,
    'safety',v_safety,
    'canSaveDraft',
      v_conv.fact_schema_version='NEED_FACT_V2'
      and v_conv.status='OPEN'
      and jsonb_array_length(v_missing)=0
      and v_safety<>'BLOCK'
  );
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_open_conversation(p_purpose text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare uid uuid := auth.uid(); v_id uuid;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_purpose not in ('NEED_INTAKE','APPLICATION','PROFILE') then
    raise exception 'BAD_PURPOSE' using errcode = 'P0001'; end if;
  insert into public.ai_conversations (account_id, purpose) values (uid, p_purpose) returning id into v_id;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_open_need_conversation_owned_v2(p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare actor uuid:=auth.uid();cid uuid;replayed boolean:=false;
begin
 if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 if p_client_request_id is null then raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||actor::text,0));
 select conversation_id into cid from private.ai_need_open_commands where account_id=actor and client_request_id=p_client_request_id;
 if found then
  replayed:=true;
  if not exists(select 1 from public.ai_conversations where id=cid and account_id=actor and purpose='NEED_INTAKE' and fact_schema_version='NEED_FACT_V2')
  then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 else
  if (select count(*) from private.ai_need_open_commands where account_id=actor and created_at>clock_timestamp()-interval '1 minute')>=6
  then raise exception 'AI_RATE_LIMITED' using errcode='P0001';end if;
  cid:=public.rpc_ai_open_need_conversation_v2();
  insert into private.ai_need_open_commands(account_id,client_request_id,conversation_id) values(actor,p_client_request_id,cid);
 end if;
 return jsonb_build_object('conversationId',cid,'clientRequestId',p_client_request_id,'authoritative',true,'idempotentReplay',replayed);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_open_need_conversation_v2()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_id uuid;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;

  insert into public.ai_conversations(account_id,purpose,fact_schema_version)
  values(v_uid,'NEED_INTAKE','NEED_FACT_V2')
  returning id into v_id;

  return v_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_open_need_edit_conversation_v2(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_need public.needs%rowtype;
  v_sensitive public.need_sensitive%rowtype;
  v_geo jsonb;
  v_conditions text[]:='{}'::text[];
  v_conversation_id uuid;
  v_key text;
  v_type text;
  v_value jsonb;
  v_display text;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null then raise exception 'NEED_ID_REQUIRED' using errcode='22004'; end if;

  -- Returning an existing row must retain the closure boundary of INSERT.
  perform private.closure_assert_open(v_uid);

  select * into v_need from public.needs where id=p_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  if v_need.requester_account_id<>v_uid then raise exception 'NEED_NOT_OWNED' using errcode='42501'; end if;
  if v_need.status not in ('DRAFT','PUBLISHED','SELECTION') then raise exception 'NEED_NOT_EDITABLE_PUBLIC_STATE' using errcode='P0001'; end if;

  if exists(select 1 from public.agreements a where a.need_id=v_need.id)
     or exists(select 1 from public.need_selections s where s.need_id=v_need.id)
     or exists(select 1 from public.marketplace_responses r where r.need_id=v_need.id and r.status='SELECTED') then
    raise exception 'NEED_EDIT_LOCKED_AFTER_FIRST_DOGOVOR' using errcode='P0001';
  end if;

  perform 1 from public.need_geography where need_id=v_need.id for share;
  perform 1 from public.need_requirement_details where need_id=v_need.id for share;
  select * into v_sensitive from public.need_sensitive where need_id=v_need.id for share;
  select g.public_topology into v_geo from public.need_geography g where g.need_id=v_need.id;
  select coalesce(d.critical_conditions,'{}'::text[]) into v_conditions
    from public.need_requirement_details d where d.need_id=v_need.id;
  if not found then v_conditions:='{}'::text[]; end if;

  if v_geo is null then
    if v_need.execution_location_mode='REMOTE' then
      v_geo:=jsonb_build_object('mode','REMOTE','start',null,'end',null,'waypoints','[]'::jsonb,'serviceArea',null);
    else
      raise exception 'NEED_EDIT_GEOGRAPHY_NOT_READY' using errcode='P0001';
    end if;
  end if;
  perform private.validate_need_v2_fact('need.task_geography',v_geo);

  -- A repeated open is recovery of the same current edit, not a new AI job.
  -- Existing legacy duplicates with real messages outrank empty seeded copies.
  -- The task lock serializes openers. NOWAIT avoids a need/conversation lock
  -- inversion with a simultaneous turn/review; contention must not create a copy.
  select c.id into v_conversation_id
    from public.ai_conversations c
   where c.account_id=v_uid and c.bound_need_id=v_need.id
     and c.purpose='NEED_INTAKE' and c.fact_schema_version='NEED_FACT_V2'
     and c.status='OPEN' and c.completed_at is null and c.retention_abandoned_at is null
     and c.need_edit_base_fingerprint is not null
     and c.need_edit_base_fingerprint=private.need_edit_base_marker(v_need.id)
     and not exists (
       select 1 from private.ai_task_reviews r
       join private.ai_task_review_commands command on command.review_id=r.id
       where r.conversation_id=c.id
     )
   order by (select max(m.sequence_no) from public.ai_messages m
             where m.conversation_id=c.id and m.account_id=v_uid) desc nulls last,
            c.created_at desc,c.id desc
   limit 1 for update of c nowait;
  if v_conversation_id is not null then
    return jsonb_build_object('conversationId',v_conversation_id,'needId',v_need.id,
      'revision',v_need.revision,'status',v_need.status,'authoritative',true);
  end if;

  insert into public.ai_conversations(account_id,purpose,status,bound_need_id,fact_schema_version)
  values(v_uid,'NEED_INTAKE','OPEN',v_need.id,'NEED_FACT_V2')
  returning id into v_conversation_id;

  for v_key,v_type in
    select fact_key,value_type from private.need_fact_registry
     where schema_version='NEED_FACT_V2'
     order by fact_key
  loop
    v_value:=null;
    v_display:=null;

    case v_key
      when 'need.title' then v_value:=to_jsonb(v_need.title); v_display:=v_need.title;
      when 'need.description' then v_value:=to_jsonb(v_need.description); v_display:=v_need.description;
      when 'need.category' then v_value:=to_jsonb(v_need.category); v_display:=v_need.category;
      when 'need.price_mode' then v_value:=to_jsonb(v_need.mode); v_display:=v_need.mode;
      when 'need.price_rsd' then
        if v_need.requester_price_rsd is not null then v_value:=to_jsonb(v_need.requester_price_rsd); v_display:=v_need.requester_price_rsd::text||' RSD'; end if;
      when 'need.schedule_kind' then v_value:=to_jsonb(v_need.schedule_kind); v_display:=v_need.schedule_kind;
      when 'need.starts_at' then
        if v_need.starts_at is not null then v_value:=to_jsonb(v_need.starts_at); v_display:=to_jsonb(v_need.starts_at)#>>'{}'; end if;
      when 'need.ends_at' then
        if v_need.ends_at is not null then v_value:=to_jsonb(v_need.ends_at); v_display:=to_jsonb(v_need.ends_at)#>>'{}'; end if;
      when 'need.price_basis' then
        -- PKG-027e: an edit keeps what the price is for; without this the edit writer clears it.
        if v_need.mode='MY_PRICE' and v_need.price_basis is not null then
          v_value:=to_jsonb(v_need.price_basis);
          v_display:=case v_need.price_basis when 'HOURLY' then 'Po osobi po satu' when 'PER_PERSON' then 'Po osobi' else 'Ukupno' end;
        end if;
      when 'need.people_needed' then v_value:=to_jsonb(v_need.required_slots); v_display:=v_need.required_slots::text;
      when 'need.required_skills' then v_value:=to_jsonb(coalesce(v_need.required_skills,'{}'::text[])); v_display:=array_to_string(coalesce(v_need.required_skills,'{}'::text[]),', ');
      when 'need.required_tools' then v_value:=to_jsonb(coalesce(v_need.required_tools,'{}'::text[])); v_display:=array_to_string(coalesce(v_need.required_tools,'{}'::text[]),', ');
      when 'need.required_vehicles' then v_value:=to_jsonb(coalesce(v_need.required_vehicles,'{}'::text[])); v_display:=array_to_string(coalesce(v_need.required_vehicles,'{}'::text[]),', ');
      when 'need.required_licenses' then v_value:=to_jsonb(coalesce(v_need.required_licenses,'{}'::text[])); v_display:=array_to_string(coalesce(v_need.required_licenses,'{}'::text[]),', ');
      when 'need.minimum_experience_years' then
        if v_need.minimum_experience_years is not null then v_value:=to_jsonb(v_need.minimum_experience_years); v_display:=v_need.minimum_experience_years::text; end if;
      when 'need.verified_identity_required' then v_value:=to_jsonb(coalesce(v_need.verified_identity_required,false)); v_display:=case when coalesce(v_need.verified_identity_required,false) then 'Da' else 'Ne' end;
      when 'need.task_country_code' then
        if v_need.task_country_code is not null then v_value:=to_jsonb(v_need.task_country_code); v_display:=v_need.task_country_code; end if;
      when 'need.task_geography' then v_value:=v_geo; v_display:=coalesce(v_geo->'start'->>'label',v_geo->'serviceArea'->>'label',v_geo->>'mode');
      when 'need.handoff' then
        if v_need.execution_location_mode='REMOTE' then
          select d.handoff into v_value from public.need_requirement_details d where d.need_id=v_need.id;
          v_display:=private.taxonomy_handoff_display_v1(v_value);
        end if;
      when 'need.critical_conditions' then
        select array_remove(v_conditions,'Predaja: '||private.taxonomy_handoff_display_v1(d.handoff))
          into v_conditions from public.need_requirement_details d where d.need_id=v_need.id;
        v_value:=to_jsonb(coalesce(v_conditions,'{}'::text[])); v_display:=array_to_string(v_conditions,', ');
      when 'need.public_photo_paths' then v_value:=to_jsonb(coalesce(v_need.public_photo_paths,'{}'::text[])); v_display:=case when cardinality(coalesce(v_need.public_photo_paths,'{}'::text[]))=0 then 'Bez fotografija' else cardinality(v_need.public_photo_paths)::text||' fotografija' end;
      when 'need.exact_address' then
        if v_sensitive.need_id is not null and nullif(btrim(v_sensitive.exact_address),'') is not null then v_value:=to_jsonb(v_sensitive.exact_address); v_display:=v_sensitive.exact_address; end if;
      when 'need.access_notes' then
        if v_sensitive.need_id is not null and nullif(btrim(v_sensitive.access_notes),'') is not null then v_value:=to_jsonb(v_sensitive.access_notes); v_display:=v_sensitive.access_notes; end if;
      else null;
    end case;

    if v_value is not null and v_value<>'null'::jsonb then
      perform private.validate_need_v2_fact(v_key,v_value);
      insert into public.ai_structured_facts(
        account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
        confidence,evidence_excerpt,confirmed_by_user_id,confirmed_at,
        fact_schema_version,value_type,display_value
      ) values (
        v_uid,v_conversation_id,v_need.id,v_key,v_value,'CONFIRMED','SYSTEM_DERIVED','NEED_DRAFT',
        1,null,v_uid,statement_timestamp(),'NEED_FACT_V2',v_type,
        coalesce(nullif(left(v_display,1000),''),'—')
      );
    end if;
  end loop;

  -- Clone the already-confirmed private value last, after its public binding facts.
  -- Preserve the original human's provenance; do not manufacture a new confirmation.
  if v_sensitive.resolved_location is not null then
    if private.resolved_location_record_valid(v_sensitive.resolved_location,v_need.task_country_code,v_geo,
      v_sensitive.exact_address,v_uid) is distinct from true then
      raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
    insert into public.ai_structured_facts(account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
      confidence,evidence_excerpt,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
    values(v_uid,v_conversation_id,v_need.id,'need.resolved_location',v_sensitive.resolved_location->'value','CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',
      1,null,(v_sensitive.resolved_location->>'confirmedByAccountId')::uuid,(v_sensitive.resolved_location->>'confirmedAt')::timestamptz,
      'NEED_FACT_V2','OBJECT','Potvrđene tačke: '||jsonb_array_length(v_sensitive.resolved_location#>'{value,points}')::text);
  end if;

  return jsonb_build_object(
    'conversationId',v_conversation_id,
    'needId',v_need.id,
    'revision',v_need.revision,
    'status',v_need.status,
    'authoritative',true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_prepare_input_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE owned jsonb;command jsonb;request jsonb;item jsonb;part jsonb;reserved jsonb;material jsonb;digest text;
 reservation_id uuid;input_prepared_at timestamptz;input_text text;hash text;has_inline boolean;has_cached boolean;typed_catalog boolean;typed_schema boolean;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING errcode='42501';END IF;
 IF p_attempt_id IS NULL OR jsonb_typeof(p_input) IS DISTINCT FROM 'object'
  OR p_input-array['schemaVersion','model','userText','providerRequest','catalog','runtime']<>'{}'::jsonb
  OR NOT(p_input?&ARRAY['schemaVersion','model','userText','providerRequest','catalog','runtime'])
  OR p_input->>'schemaVersion' IS DISTINCT FROM 'R06_TEXT_INPUT_V1'
  OR p_input->>'model' IS DISTINCT FROM 'gemini-3.8-flash'
  OR jsonb_typeof(p_input->'userText') IS DISTINCT FROM 'string' OR char_length(btrim(p_input->>'userText')) NOT BETWEEN 1 AND 4000
  OR jsonb_typeof(p_input->'runtime') IS DISTINCT FROM 'object'
  OR jsonb_typeof(p_input#>'{runtime,sourceContext}') IS DISTINCT FROM 'object' OR octet_length(p_input::text)>262144
 THEN RAISE EXCEPTION 'R06_INPUT_INVALID' USING errcode='22023';END IF;
 request:=p_input->'providerRequest';
 has_inline:=false;has_cached:=false;
 IF jsonb_typeof(request)='object' THEN
  has_inline:=request-array['systemInstruction','contents','generationConfig']='{}'::jsonb
   AND request?&ARRAY['systemInstruction','contents','generationConfig']
   AND jsonb_typeof(request->'systemInstruction')='object'
   AND (request->'systemInstruction')-'parts'='{}'::jsonb
   AND jsonb_typeof(request#>'{systemInstruction,parts}')='array';
  has_cached:=request-array['cachedContent','contents','generationConfig']='{}'::jsonb
   AND request?&ARRAY['cachedContent','contents','generationConfig']
   AND jsonb_typeof(request->'cachedContent')='string'
   AND request->>'cachedContent'~'^cachedContents/[A-Za-z0-9_-]{1,200}$';
 END IF;
 IF jsonb_typeof(request) IS DISTINCT FROM 'object' OR NOT(has_inline OR has_cached)
  OR (has_cached AND jsonb_typeof(p_input->'catalog') IS DISTINCT FROM 'object')
  OR jsonb_typeof(request->'contents') IS DISTINCT FROM 'array' OR jsonb_array_length(request->'contents') NOT BETWEEN 1 AND 102
  OR jsonb_typeof(request->'generationConfig') IS DISTINCT FROM 'object'
  OR (request->'generationConfig')-ARRAY['temperature','maxOutputTokens','responseMimeType','responseSchema','thinkingConfig']<>'{}'::jsonb
  OR jsonb_typeof(request#>'{generationConfig,temperature}') IS DISTINCT FROM 'number'
  OR NOT((request#>>'{generationConfig,temperature}')::numeric BETWEEN 0 AND 1)
  OR request#>>'{generationConfig,responseMimeType}' IS DISTINCT FROM 'application/json'
  -- Dopuna 10 t.19 (owner): the output room of one model answer is 4096 tokens (the maximum, not a target length).
  OR request#>'{generationConfig,maxOutputTokens}' IS DISTINCT FROM '4096'::jsonb
  OR request#>'{generationConfig,thinkingConfig}' IS DISTINCT FROM '{"thinkingBudget":0}'::jsonb
  OR jsonb_typeof(request#>'{generationConfig,responseSchema}') IS DISTINCT FROM 'object'
 THEN RAISE EXCEPTION 'R06_TEXT_REQUEST_INVALID' USING errcode='22023';END IF;
 -- Inline instructions are validated part-by-part. A cache reference is accepted
 -- only as a server-generated immutable Google resource name bound to this snapshot.
 IF has_inline THEN
  FOR part IN SELECT value FROM jsonb_array_elements(request#>'{systemInstruction,parts}') LOOP
   IF jsonb_typeof(part) IS DISTINCT FROM 'object' OR part-'text'<>'{}'::jsonb OR jsonb_typeof(part->'text') IS DISTINCT FROM 'string'
   THEN RAISE EXCEPTION 'R06_TEXT_ONLY_INPUT' USING errcode='22023';END IF;
  END LOOP;
 END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(request->'contents') LOOP
  IF jsonb_typeof(item) IS DISTINCT FROM 'object' OR item-array['role','parts']<>'{}'::jsonb
   OR NOT(item?&ARRAY['role','parts']) OR jsonb_typeof(item->'role') IS DISTINCT FROM 'string'
   OR item->>'role' NOT IN('user','model') OR jsonb_typeof(item->'parts') IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'R06_TEXT_REQUEST_INVALID' USING errcode='22023';END IF;
  FOR part IN SELECT value FROM jsonb_array_elements(item->'parts') LOOP
   IF jsonb_typeof(part) IS DISTINCT FROM 'object' OR part-'text'<>'{}'::jsonb OR jsonb_typeof(part->'text') IS DISTINCT FROM 'string'
   THEN RAISE EXCEPTION 'R06_TEXT_ONLY_INPUT' USING errcode='22023';END IF;
  END LOOP;
 END LOOP;
 -- The final provider message is the claimed text itself, not a different
 -- request supplied alongside the correct hash. Location/media use other paths.
 item:=request->'contents'->-1;
 IF item->>'role' IS DISTINCT FROM 'user' OR jsonb_array_length(item->'parts')<>1
  OR item#>>'{parts,0,text}' IS DISTINCT FROM p_input->>'userText'
 THEN RAISE EXCEPTION 'R06_INPUT_REQUEST_MISMATCH' USING errcode='22023';END IF;
 -- Bind the parser protocol to the frozen provider schema as well as the
 -- exact catalog. Recovery must not reinterpret a stored V1 reply as V2.
 typed_catalog:=p_input#>>'{catalog,schema}' IS NOT DISTINCT FROM 'CATALOG_TREE_V2';
 typed_schema:=coalesce(jsonb_typeof(request#>'{generationConfig,responseSchema,properties,taxonomyDecisions,items,properties,path}')='object',false);
 IF typed_catalog IS DISTINCT FROM typed_schema THEN
  RAISE EXCEPTION 'R06_CATALOG_INPUT_PROTOCOL_MISMATCH' USING errcode='22023';END IF;
 IF typed_catalog THEN
  IF (p_input->'catalog')-ARRAY['schema','snapshot','catalogFingerprint']<>'{}'::jsonb
   OR NOT((p_input->'catalog')?&ARRAY['schema','snapshot','catalogFingerprint'])
   OR jsonb_typeof(p_input#>'{catalog,snapshot}') IS DISTINCT FROM 'object'
   OR jsonb_typeof(p_input#>'{catalog,snapshot,nodes}') IS DISTINCT FROM 'array'
   OR jsonb_typeof(p_input#>'{catalog,snapshot,version}') IS DISTINCT FROM 'number'
   OR jsonb_typeof(p_input#>'{catalog,catalogFingerprint}') IS DISTINCT FROM 'string'
   OR (p_input#>>'{catalog,catalogFingerprint}')!~'^[0-9a-f]{64}$'
   OR p_input#>'{runtime,singlePassActive}' IS DISTINCT FROM 'true'::jsonb
  THEN RAISE EXCEPTION 'R06_CATALOG_INPUT_INVALID' USING errcode='22023';END IF;
 ELSIF p_input->'catalog'<>'null'::jsonb AND (jsonb_typeof(p_input->'catalog') IS DISTINCT FROM 'object'
  OR (p_input->'catalog')-ARRAY['catalogVersion','catalogFingerprint','categories']<>'{}'::jsonb
  OR NOT(p_input->'catalog'?&ARRAY['catalogVersion','catalogFingerprint','categories'])
  OR jsonb_typeof(p_input#>'{catalog,catalogVersion}') IS DISTINCT FROM 'number'
  OR (p_input#>>'{catalog,catalogVersion}')!~'^[1-9][0-9]*$'
  OR jsonb_typeof(p_input#>'{catalog,catalogFingerprint}') IS DISTINCT FROM 'string'
  OR (p_input#>>'{catalog,catalogFingerprint}')!~'^[0-9a-f]{32}$'
  OR jsonb_typeof(p_input#>'{catalog,categories}') IS DISTINCT FROM 'array')
 THEN RAISE EXCEPTION 'R06_CATALOG_INPUT_INVALID' USING errcode='22023';END IF;
 owned:=private.r06_prepared_input_owner_v1(p_account_id,p_conversation_id,p_client_request_id,p_purpose);command:=owned->'command';
 IF owned->>'state'<>'READY' OR command->>'attempt_id' IS DISTINCT FROM p_attempt_id::text
 THEN RAISE EXCEPTION 'R06_INPUT_NOT_PREPARABLE' USING errcode='55000';END IF;
 -- Reading current ownership here must not silently bind an older Edge-built
 -- request to a newer context. Both initial preparation and replay keep the
 -- exact context used by that request; retries reconstruct it from the snapshot.
 IF p_input#>'{runtime,sourceContext}' IS DISTINCT FROM owned->'context'
 THEN RAISE EXCEPTION 'R06_INPUT_SOURCE_MISMATCH' USING errcode='55000';END IF;
 input_text:=p_input->>'userText';
 hash:=CASE WHEN p_purpose='NEED_SERVICE' THEN private.ai_location_request_hash(p_conversation_id,input_text,null)
  ELSE encode(extensions.digest(input_text,'sha256'),'hex') END;
 IF hash IS DISTINCT FROM (CASE WHEN p_purpose='NEED_SERVICE' THEN command->>'request_hash' ELSE command->>'body_hash' END)
 THEN RAISE EXCEPTION 'R06_INPUT_REQUEST_MISMATCH' USING errcode='22023';END IF;
 IF command->'prepared_input'<>'null'::jsonb THEN
  IF command#>'{prepared_input,input}' IS DISTINCT FROM p_input
   OR command#>>'{prepared_input,attemptId}' IS DISTINCT FROM p_attempt_id::text
   OR command#>>'{prepared_input,sourceIdentity}' IS DISTINCT FROM owned->>'sourceIdentity'
  THEN RAISE EXCEPTION 'R06_INPUT_IMMUTABLE' USING errcode='55000';END IF;
  IF NOT EXISTS(SELECT 1 FROM private.ai_test_reservations_v5 WHERE id=(command->>'prepared_reservation_id')::uuid
   AND operation_id=p_client_request_id AND account_id=p_account_id AND kind='LLM' AND max_cost_microusd=250000 AND settled_microusd IS NULL)
  THEN RETURN jsonb_build_object('state','READ_ONLY');END IF;
  IF (command->>'lease_expires_at')::timestamptz<=clock_timestamp()
  THEN RAISE EXCEPTION 'R06_INPUT_LEASE_EXPIRED' USING errcode='55000';END IF;
  RETURN jsonb_build_object('state','PREPARED','replay',true,'inputSha256',command->>'prepared_input_sha256');
 END IF;
 IF command->>'prepared_at' IS NOT NULL THEN RAISE EXCEPTION 'R06_INPUT_ERASED' USING errcode='55000';END IF;
 -- New admission must bind the exact server snapshot. Existing immutable
 -- replay above deliberately stays valid after a later catalog change.
 IF typed_catalog AND p_input->'catalog' IS DISTINCT FROM private.taxonomy_catalog_snapshot_v2()
 THEN RAISE EXCEPTION 'R06_CATALOG_INPUT_STALE' USING errcode='PT409';END IF;
 IF (p_purpose='NEED_SERVICE' AND EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE account_id=p_account_id AND client_request_id=p_client_request_id))
  OR (p_purpose='WORKER_CAPABILITY' AND EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE account_id=p_account_id AND client_request_id=p_client_request_id))
 THEN RAISE EXCEPTION 'R06_INPUT_OPERATION_CONFLICT' USING errcode='55000';END IF;
 -- Reserve and persist together. Never adopt/reset an older ambiguous reservation.
 reserved:=public.rpc_ai_test_budget_reserve_service(p_account_id,p_client_request_id,'LLM',250000);
 IF reserved->'admitted' IS DISTINCT FROM 'true'::jsonb OR reserved->'replay' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'R06_INPUT_BUDGET_NOT_ADMITTED' USING errcode='55000';END IF;
 IF (command->>'lease_expires_at')::timestamptz<=clock_timestamp()
 THEN RAISE EXCEPTION 'R06_INPUT_LEASE_EXPIRED' USING errcode='55000';END IF;
 reservation_id:=(reserved->>'reservationId')::uuid;input_prepared_at:=clock_timestamp();
 material:=jsonb_build_object('schemaVersion','R06_PREPARED_TEXT_V1','purpose',p_purpose,
  'accountId',p_account_id,'conversationId',p_conversation_id,'clientRequestId',p_client_request_id,
  'turnId',command->>'turn_id','attemptId',p_attempt_id,'sourceIdentity',owned->>'sourceIdentity',
  'sourceContext',owned->'context','input',p_input,'reservationId',reservation_id,
  'instructionSha256',CASE WHEN has_inline THEN encode(extensions.digest((request->'systemInstruction')::text,'sha256'),'hex') ELSE encode(extensions.digest((request->>'cachedContent'),'sha256'),'hex') END,
  'schemaSha256',encode(extensions.digest((request#>'{generationConfig,responseSchema}')::text,'sha256'),'hex'),
  'catalogSha256',encode(extensions.digest((p_input->'catalog')::text,'sha256'),'hex'));
 IF octet_length(material::text)>524288 THEN RAISE EXCEPTION 'R06_PREPARED_INPUT_TOO_LARGE' USING errcode='22001';END IF;
 digest:=encode(extensions.digest(material::text,'sha256'),'hex');
 IF p_purpose='NEED_SERVICE' THEN
  UPDATE private.ai_need_turn_commands SET prepared_input=material,prepared_input_sha256=digest,
   prepared_at=input_prepared_at,prepared_reservation_id=reservation_id
   WHERE account_id=p_account_id AND client_request_id=p_client_request_id;
 ELSE
  UPDATE private.worker_ai_turns SET prepared_input=material,prepared_input_sha256=digest,
   prepared_at=input_prepared_at,prepared_reservation_id=reservation_id
   WHERE account_id=p_account_id AND client_request_id=p_client_request_id;
 END IF;
 RETURN jsonb_build_object('state','PREPARED','replay',false,'inputSha256',digest);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_propose_fact(p_conversation_id uuid, p_fact_key text, p_fact_value jsonb, p_source text, p_scope text, p_confidence numeric DEFAULT NULL::numeric, p_evidence text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception using
    errcode = '42501',
    message = 'LEGACY_RPC_RETIRED',
    hint = 'AI proposals are written only by the service-owned interview turn command.';
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_publish_need(p_conversation_id uuid, p_profile_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_account_id uuid := auth.uid();
begin
  if v_account_id is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  raise exception 'PACKAGE_4_NOT_READY'
    using
      errcode = 'P0001',
      detail = 'AI publish is fail-closed during PRE-P4 integrity repair.',
      hint = 'Use the canonical non-AI Need flow until human review and safety validation are implemented.';
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_read_first_plan_completion_service(p_writer text, p_arguments jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE aid uuid;cid uuid;rid uuid;attempt uuid;v_purpose text;fields text[];
 done boolean;v_turn_id uuid;live boolean;completed jsonb;resolved jsonb;receipt jsonb;digest text;
 h private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_DENIED' USING errcode='42501'; END IF;
 fields:=array['p_account_id','p_conversation_id','p_client_request_id','p_attempt_id','p_taxonomy_plan'];
 IF p_writer='rpc_complete_worker_ai_turn_with_first_plan_service' THEN
  v_purpose:='WORKER_CAPABILITY';fields:=fields||array['p_output'];
 ELSIF p_writer IN('rpc_ai_complete_need_turn_with_first_plan_service','rpc_ai_complete_need_location_turn_with_first_plan_service') THEN
  v_purpose:='NEED_SERVICE';fields:=fields||array['p_user_message','p_assistant_message','p_safety','p_proposals'];
  IF p_writer='rpc_ai_complete_need_location_turn_with_first_plan_service' THEN
   fields:=fields||array['p_location_context','p_location_action']; END IF;
 ELSE RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 IF jsonb_typeof(p_arguments) IS DISTINCT FROM 'object' OR pg_column_size(p_arguments)>65536
 OR NOT(p_arguments ?& fields) OR p_arguments-fields<>'{}'::jsonb THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 aid:=(p_arguments->>'p_account_id')::uuid;cid:=(p_arguments->>'p_conversation_id')::uuid;
 rid:=(p_arguments->>'p_client_request_id')::uuid;attempt:=(p_arguments->>'p_attempt_id')::uuid;
 done:=private.taxonomy_first_plan_lock_v1(aid,cid,rid,attempt,v_purpose);
 IF v_purpose='NEED_SERVICE' THEN
  SELECT t.turn_id,t.state='PROCESSING' AND t.provider_dispatched AND t.cancelled_at IS NULL
    AND t.lease_expires_at>clock_timestamp() INTO v_turn_id,live
   FROM private.ai_need_turn_commands t WHERE t.account_id=aid AND t.conversation_id=cid
    AND t.client_request_id=rid AND t.attempt_id=attempt;
 ELSE
  SELECT t.turn_id,t.state='PROCESSING' AND t.provider_dispatched AND t.cancelled_at IS NULL
    AND t.lease_expires_at>clock_timestamp() INTO v_turn_id,live
   FROM private.worker_ai_turns t WHERE t.account_id=aid AND t.conversation_id=cid
    AND t.client_request_id=rid AND t.attempt_id=attempt;
 END IF;
 IF NOT done THEN
  RETURN jsonb_build_object('state',CASE WHEN live THEN 'PENDING' ELSE 'STOPPED' END); END IF;
  digest:=private.taxonomy_first_plan_input_digest_v1(p_writer,p_arguments);
  SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1 x
  WHERE x.account_id=aid AND x.conversation_id=cid AND x.client_request_id=rid
   AND x.turn_id=v_turn_id AND x.attempt_id=attempt AND x.purpose=v_purpose;
 IF NOT FOUND OR h.catalog_resolution IS NULL
 OR h.catalog_resolution->>'completionDigest' IS DISTINCT FROM digest THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
 resolved:=h.catalog_resolution;
 IF v_purpose='WORKER_CAPABILITY' THEN completed:=private.worker_ai_turn_document(v_turn_id);
 ELSIF p_writer='rpc_ai_complete_need_location_turn_with_first_plan_service' THEN
  completed:=private.ai_location_turn_document(aid,cid,rid);
 ELSE completed:=private.ai_need_turn_status(aid,cid,rid); END IF;
 receipt:=jsonb_build_object('state',resolved->>'state','authority',
  CASE WHEN resolved->>'state'='RESOLVED' THEN 'CATALOG_ONLY' ELSE 'NONE' END,'applicability','NOT_EVALUATED')
  ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
 RETURN jsonb_build_object('state','COMPLETED','envelope',jsonb_build_object('completion',completed,'firstPlan',receipt));
END; $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_read_need_location_turn_v1(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare aid uuid:=auth.uid();
begin
 if aid is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 return private.ai_location_turn_document(aid,p_conversation_id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_read_need_location_turn_v1_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select private.ai_location_turn_document(p_account_id,p_conversation_id,p_client_request_id);
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_read_need_turn_v2(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 return private.ai_need_turn_status(auth.uid(),p_conversation_id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_read_prepared_input_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_purpose text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE owned jsonb;command jsonb;state_value text;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING errcode='42501';END IF;
 owned:=private.r06_prepared_input_owner_v1(p_account_id,p_conversation_id,p_client_request_id,p_purpose);command:=owned->'command';
 state_value:=owned->>'state';
 IF state_value IN('CLOSED','READ_ONLY') THEN RETURN jsonb_build_object('state',state_value);END IF;
 IF command->'prepared_input'='null'::jsonb AND command->>'prepared_at' IS NOT NULL
 THEN RETURN jsonb_build_object('state','ERASED');END IF;
 IF state_value<>'READY' THEN RETURN jsonb_build_object('state',state_value);END IF;
 IF command->'prepared_input'='null'::jsonb THEN RETURN jsonb_build_object('state',CASE WHEN command->>'prepared_at' IS NULL THEN 'ABSENT' ELSE 'ERASED' END);END IF;
 IF command#>>'{prepared_input,attemptId}' IS DISTINCT FROM command->>'attempt_id'
  OR command#>>'{prepared_input,sourceIdentity}' IS DISTINCT FROM owned->>'sourceIdentity'
 THEN RETURN jsonb_build_object('state','STALE');END IF;
 IF encode(extensions.digest((command->'prepared_input')::text,'sha256'),'hex') IS DISTINCT FROM command->>'prepared_input_sha256'
 THEN RAISE EXCEPTION 'R06_INPUT_DIGEST_MISMATCH' USING errcode='55000';END IF;
 IF NOT EXISTS(SELECT 1 FROM private.ai_test_reservations_v5 WHERE id=(command->>'prepared_reservation_id')::uuid
  AND operation_id=p_client_request_id AND account_id=p_account_id AND kind='LLM' AND max_cost_microusd=250000 AND settled_microusd IS NULL)
 THEN RETURN jsonb_build_object('state','READ_ONLY');END IF;
 IF (command->>'lease_expires_at')::timestamptz<=clock_timestamp()
 THEN RETURN jsonb_build_object('state','EXPIRED');END IF;
 RETURN jsonb_build_object('state','PREPARED','inputSha256',command->>'prepared_input_sha256','snapshot',command->'prepared_input');
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_recover_need_turn_v2(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a uuid:=auth.uid();c public.ai_conversations;t private.ai_need_turn_commands;turn_value jsonb;
begin
 if a is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 turn_value:=private.ai_need_turn_status(a,p_conversation_id,p_client_request_id);
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=a;
 select * into t from private.ai_need_turn_commands where account_id=a and client_request_id=p_client_request_id;
 return jsonb_build_object('accountId',a,'conversationId',c.id,'clientRequestId',p_client_request_id,'conversationStatus',c.status,
  'turn',turn_value,'providerDispatched',coalesce(t.provider_dispatched,false),'cancelled',t.cancelled_at is not null,
  'canCancel',c.status='OPEN' and not private.closure_account_restricted(a) and t.cancelled_at is null
  and (t.turn_id is null or t.state='PROCESSING' or (not t.provider_dispatched and t.state='FAILED')),
  'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_test_budget_report_service()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_budget private.ai_test_budget_v5;
  v_calls integer; v_with_usage integer; v_prompt bigint; v_output bigint;
  v_measured_calls integer; v_measured_microusd bigint;
  v_estimated_calls integer; v_estimated_microusd bigint;
  v_audio_calls integer; v_audio_microusd bigint; v_audio_bytes bigint;
  v_failed_calls integer; v_unsettled integer;
begin
  select * into v_budget from private.ai_test_budget_v5 where singleton;
  select count(*) into v_calls from private.ai_test_reservations_v5;
  select count(*), coalesce(sum(prompt_tokens),0), coalesce(sum(output_tokens),0)
    into v_with_usage, v_prompt, v_output from private.ai_test_usage_v5;
  select count(*) filter (where settlement_basis='MEASURED'),
         coalesce(sum(settled_microusd) filter (where settlement_basis='MEASURED'),0),
         count(*) filter (where settlement_basis='CONSERVATIVE_ESTIMATE_UNMEASURED'),
         coalesce(sum(settled_microusd) filter (where settlement_basis='CONSERVATIVE_ESTIMATE_UNMEASURED'),0),
         count(*) filter (where settlement_basis='AUDIO_DURATION_AT_PUBLISHED_RATE'),
         coalesce(sum(settled_microusd) filter (where settlement_basis='AUDIO_DURATION_AT_PUBLISHED_RATE'),0),
         coalesce(sum(measured_audio_bytes) filter (where settlement_basis='AUDIO_DURATION_AT_PUBLISHED_RATE'),0),
         count(*) filter (where settlement_basis='FAILED_NO_USAGE'),
         count(*) filter (where settled_microusd is null)
    into v_measured_calls, v_measured_microusd, v_estimated_calls, v_estimated_microusd,
         v_audio_calls, v_audio_microusd, v_audio_bytes, v_failed_calls, v_unsettled
    from private.ai_test_reservations_v5;

  return jsonb_build_object(
    'providerCalls', v_calls,
    'callsWithReportedUsage', v_with_usage,
    'callsWithoutReportedUsage', v_calls - v_with_usage,
    'inputTokens', case when v_with_usage = 0 then null else v_prompt end,
    'outputTokens', case when v_with_usage = 0 then null else v_output end,
    'measuredCalls', v_measured_calls,
    'measuredSpendUsd', case when v_measured_calls = 0 then null else round(v_measured_microusd / 1000000.0, 6) end,
    'audioDurationCalls', v_audio_calls,
    'audioDurationSeconds', case when v_audio_calls = 0 then null else round(v_audio_bytes / 32000.0, 2) end,
    'audioDurationSpendUsd', case when v_audio_calls = 0 then null else round(v_audio_microusd / 1000000.0, 6) end,
    'audioDurationBasis', case when v_audio_calls = 0 then null else
      'AUDIO_DURATION_AT_PUBLISHED_RATE: measured PCM bytes sent to the provider, priced at the published gemini-3.5-transcribe-live rates with output tokens bounded conservatively. Not provider-reported usage.' end,
    'unmeasuredCalls', v_estimated_calls,
    'unmeasuredProvisionUsd', case when v_estimated_calls = 0 then null else round(v_estimated_microusd / 1000000.0, 6) end,
    'unmeasuredBasis', case when v_estimated_calls = 0 then null else
      'CONSERVATIVE_ESTIMATE_UNMEASURED: these calls predate provider usage capture. The figure exists only to settle their reservation and must never be read as measured provider spend.' end,
    'failedNoUsageCalls', v_failed_calls,
    'unsettledReservations', v_unsettled,
    'realSpendUsd', null,
    'realSpendBasis', 'UNKNOWN in total: ' || v_measured_calls || ' MEASURED from provider usage metadata, '
      || v_audio_calls || ' priced from measured audio duration at published rates, '
      || v_estimated_calls || ' UNMEASURED estimates, ' || v_unsettled || ' still unsettled. The provider billing console remains authoritative.',
    'reservationCapEnforced', v_budget.reservation_cap_enforced,
    'internalTestBudgetCapUsd', case when v_budget.reservation_cap_enforced then round(v_budget.ceiling_microusd / 1000000.0, 2) else null end,
    'internalTestBudgetReservedUsd', round(v_budget.reserved_microusd / 1000000.0, 2),
    'remainingAllowedCalls', case when v_budget.reservation_cap_enforced then greatest(0, (v_budget.ceiling_microusd - v_budget.reserved_microusd) / 250000) else null end,
    'capIsACallCounter', v_budget.reservation_cap_enforced,
    'priceValidUntil', v_budget.price_valid_until,
    'authoritative', true);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_test_budget_reserve_service(p_account_id uuid, p_operation_id uuid, p_kind text, p_max_cost_microusd bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
declare
  v_budget private.ai_test_budget_v5%rowtype;
  v_existing private.ai_test_reservations_v5%rowtype;
  v_id uuid;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED'; end if;
  if p_account_id is null or p_operation_id is null or p_kind not in ('LLM','STT') or p_kind is null
    or p_max_cost_microusd is distinct from (case p_kind when 'LLM' then 250000::bigint when 'STT' then 200000::bigint end) then
    raise exception 'AI_TEST_RESERVATION_INVALID';
  end if;

  -- Match existing closure ordering before the global budget row. A closing
  -- account cannot acquire a fresh provider operation.
  perform pg_advisory_xact_lock_shared(private.closure_account_key(p_account_id));
  -- Every reservation shares this row, so different accounts cannot each spend $5.
  select * into strict v_budget from private.ai_test_budget_v5 where singleton for update;
  select * into v_existing from private.ai_test_reservations_v5 where operation_id = p_operation_id;
  if found then
    if v_existing.account_id <> p_account_id or v_existing.kind <> p_kind
      or v_existing.max_cost_microusd <> p_max_cost_microusd then
      raise exception 'AI_TEST_OPERATION_CONFLICT';
    end if;
    -- Admission is deliberately false: a retry may read its existing receipt but cannot call a provider again.
    return jsonb_build_object('admitted',false,'reservationId',v_existing.id,'replay',true,'code','AI_TEST_OPERATION_REPLAY');
  end if;

  if not v_budget.enabled or not v_budget.reservation_cap_enforced
    or clock_timestamp() >= v_budget.price_valid_until then
    return jsonb_build_object('admitted',false,'reservationId',null,'replay',false,'code','AI_TEST_BUDGET_NOT_READY');
  end if;
  if not private.ai_account_eligible_v1(p_account_id) then
    return jsonb_build_object('admitted',false,'reservationId',null,'replay',false,'code','AI_TEST_ACCOUNT_NOT_ADMITTED');
  end if;
  if v_budget.reserved_microusd + p_max_cost_microusd > v_budget.ceiling_microusd then
    return jsonb_build_object('admitted',false,'reservationId',null,'replay',false,'code','AI_TEST_BUDGET_EXHAUSTED');
  end if;

  insert into private.ai_test_reservations_v5(operation_id,account_id,kind,max_cost_microusd)
    values(p_operation_id,p_account_id,p_kind,p_max_cost_microusd) returning id into v_id;
  update private.ai_test_budget_v5 set reserved_microusd=reserved_microusd+p_max_cost_microusd where singleton;
  return jsonb_build_object('admitted',true,'reservationId',v_id,'replay',false,'code','AI_TEST_RESERVED');
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_test_record_usage_service(p_operation_id uuid, p_model text, p_prompt_tokens integer, p_output_tokens integer, p_total_tokens integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_reservation private.ai_test_reservations_v5;
  v_existing private.ai_test_usage_v5;
  v_cost bigint;
  v_previous bigint;
  v_released bigint;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED'; end if;
  if p_operation_id is null or p_model is null
     or p_prompt_tokens is null or p_output_tokens is null or p_total_tokens is null
     or p_prompt_tokens < 0 or p_output_tokens < 0 or p_total_tokens < 0 then
    raise exception 'AI_USAGE_INPUT_INVALID' using errcode = '22023';
  end if;

  -- Serialize every settlement with reservation admission before reading its
  -- current basis. A concurrent release/estimate cannot race measured usage.
  perform 1 from private.ai_test_budget_v5 where singleton for update;
  if not found then raise exception 'AI_TEST_BUDGET_NOT_READY' using errcode = '55000'; end if;

  select * into v_reservation from private.ai_test_reservations_v5
    where operation_id = p_operation_id for update;
  if not found then raise exception 'AI_USAGE_NO_RESERVATION' using errcode = '42501'; end if;

  select * into v_existing from private.ai_test_usage_v5 where operation_id = p_operation_id;
  if found then
    if v_existing.prompt_tokens = p_prompt_tokens and v_existing.output_tokens = p_output_tokens
       and v_existing.total_tokens = p_total_tokens and v_existing.model = btrim(p_model) then
      return jsonb_build_object('operationId', p_operation_id, 'recorded', false,
        'promptTokens', v_existing.prompt_tokens, 'outputTokens', v_existing.output_tokens,
        'totalTokens', v_existing.total_tokens, 'authoritative', true,
        'settledMicrousd', v_reservation.settled_microusd, 'releasedMicrousd', 0);
    end if;
    raise exception 'AI_USAGE_ALREADY_RECORDED' using errcode = '55000';
  end if;

  insert into private.ai_test_usage_v5(operation_id, account_id, model, prompt_tokens, output_tokens, total_tokens)
    values (p_operation_id, v_reservation.account_id, btrim(p_model), p_prompt_tokens, p_output_tokens, p_total_tokens);

  -- This is an internal price calculation from reported usage, not an invoice.
  -- Never truncate a known cost to the earlier estimated maximum. A late usage
  -- receipt replaces an earlier estimate or no-dispatch release exactly once.
  v_cost := private.ai_test_price_microusd(p_prompt_tokens, p_output_tokens);
  v_previous := coalesce(v_reservation.settled_microusd, v_reservation.max_cost_microusd);
  v_released := greatest(0, v_previous - v_cost);
  update private.ai_test_reservations_v5
     set settled_microusd = v_cost, settlement_basis = 'MEASURED', settled_at = statement_timestamp()
   where operation_id = p_operation_id;
  update private.ai_test_budget_v5
     set reserved_microusd = reserved_microusd + v_cost - v_previous where singleton;

  return jsonb_build_object('operationId', p_operation_id, 'recorded', true,
    'promptTokens', p_prompt_tokens, 'outputTokens', p_output_tokens,
    'totalTokens', p_total_tokens, 'authoritative', true,
    'settledMicrousd', v_cost, 'releasedMicrousd', v_released);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_test_release_unused_reservation_service(p_operation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_reservation private.ai_test_reservations_v5;
  v_rows integer;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED'; end if;
  if p_operation_id is null then raise exception 'AI_RELEASE_INPUT_INVALID' using errcode = '22023'; end if;


  -- Serialize every settlement with reservation admission before reading its
  -- current basis. A concurrent release/estimate cannot race measured usage.
  perform 1 from private.ai_test_budget_v5 where singleton for update;
  if not found then raise exception 'AI_TEST_BUDGET_NOT_READY' using errcode = '55000'; end if;

  select * into v_reservation from private.ai_test_reservations_v5 where operation_id = p_operation_id for update;
  if not found then raise exception 'AI_RELEASE_NO_RESERVATION' using errcode = '42501'; end if;

  -- A failed operation that nevertheless produced usage is a real call. It settles through
  -- the measured path and must never be recorded as FAILED_NO_USAGE.
  if exists (select 1 from private.ai_test_usage_v5 where operation_id = p_operation_id) then
    return jsonb_build_object('operationId', p_operation_id, 'released', false,
      'code', 'AI_RELEASE_REFUSED_USAGE_EXISTS', 'releasedMicrousd', 0,
      'settlementBasis', v_reservation.settlement_basis, 'settledMicrousd', v_reservation.settled_microusd);
  end if;

  if v_reservation.settled_microusd is not null then
    return jsonb_build_object('operationId', p_operation_id, 'released', false,
      'code', 'AI_RELEASE_ALREADY_SETTLED', 'releasedMicrousd', 0,
      'settlementBasis', v_reservation.settlement_basis, 'settledMicrousd', v_reservation.settled_microusd);
  end if;

  update private.ai_test_reservations_v5
     set settled_microusd = 0, settlement_basis = 'FAILED_NO_USAGE', settled_at = statement_timestamp()
   where operation_id = p_operation_id and settled_microusd is null;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('operationId', p_operation_id, 'released', false,
      'code', 'AI_RELEASE_ALREADY_SETTLED', 'releasedMicrousd', 0);
  end if;

  update private.ai_test_budget_v5
     set reserved_microusd = reserved_microusd - v_reservation.max_cost_microusd where singleton;

  return jsonb_build_object('operationId', p_operation_id, 'released', true,
    'code', 'AI_RELEASE_DONE', 'releasedMicrousd', v_reservation.max_cost_microusd,
    'settlementBasis', 'FAILED_NO_USAGE', 'settledMicrousd', 0);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_test_settle_audio_service(p_operation_id uuid, p_audio_bytes bigint, p_transcript_chars integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_reservation private.ai_test_reservations_v5;
  v_cost bigint;
  v_rows integer;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED'; end if;
  if p_operation_id is null or p_audio_bytes is null or p_transcript_chars is null
     or p_audio_bytes <= 0 or p_transcript_chars < 0 then
    raise exception 'AI_AUDIO_SETTLE_INPUT_INVALID' using errcode = '22023';
  end if;


  -- Serialize every settlement with reservation admission before reading its
  -- current basis. A concurrent release/estimate cannot race measured usage.
  perform 1 from private.ai_test_budget_v5 where singleton for update;
  if not found then raise exception 'AI_TEST_BUDGET_NOT_READY' using errcode = '55000'; end if;

  select * into v_reservation from private.ai_test_reservations_v5 where operation_id = p_operation_id for update;
  if not found then raise exception 'AI_AUDIO_SETTLE_NO_RESERVATION' using errcode = '42501'; end if;
  if v_reservation.kind <> 'STT' then
    return jsonb_build_object('operationId', p_operation_id, 'settled', false, 'code', 'AI_AUDIO_SETTLE_NOT_STT', 'releasedMicrousd', 0);
  end if;
  -- Provider-reported usage always wins over a duration-based settlement.
  if exists (select 1 from private.ai_test_usage_v5 where operation_id = p_operation_id) then
    return jsonb_build_object('operationId', p_operation_id, 'settled', false, 'code', 'AI_AUDIO_SETTLE_USAGE_EXISTS', 'releasedMicrousd', 0);
  end if;
  if v_reservation.settled_microusd is not null then
    return jsonb_build_object('operationId', p_operation_id, 'settled', false, 'code', 'AI_AUDIO_SETTLE_ALREADY_SETTLED',
      'releasedMicrousd', 0, 'settlementBasis', v_reservation.settlement_basis, 'settledMicrousd', v_reservation.settled_microusd);
  end if;

  v_cost := private.ai_test_stt_price_microusd(p_audio_bytes, p_transcript_chars);

  update private.ai_test_reservations_v5
     set settled_microusd = v_cost, settlement_basis = 'AUDIO_DURATION_AT_PUBLISHED_RATE', settled_at = statement_timestamp(),
         measured_audio_bytes = p_audio_bytes, measured_transcript_chars = p_transcript_chars
   where operation_id = p_operation_id and settled_microusd is null;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('operationId', p_operation_id, 'settled', false, 'code', 'AI_AUDIO_SETTLE_ALREADY_SETTLED', 'releasedMicrousd', 0);
  end if;

  update private.ai_test_budget_v5
     set reserved_microusd = reserved_microusd + v_cost - v_reservation.max_cost_microusd where singleton;

  return jsonb_build_object('operationId', p_operation_id, 'settled', true, 'code', 'AI_AUDIO_SETTLED',
    'settledMicrousd', v_cost, 'releasedMicrousd', greatest(0, v_reservation.max_cost_microusd - v_cost),
    'audioSeconds', round(p_audio_bytes::numeric / 32000.0, 2), 'settlementBasis', 'AUDIO_DURATION_AT_PUBLISHED_RATE');
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_apply_profile_avatar(p_asset_id uuid, p_expected_avatar_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; p public.app_profiles; receipt jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=auth.uid() and scope='AVATAR' and state='READY';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 select * into p from public.app_profiles where id=a.profile_id and account_id=auth.uid() and profile_status in('DRAFT','ACTIVE') for update;
 if not found then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501'; end if;
 select * into a from private.owned_media_assets where id=a.id for update;
 if a.avatar_apply_receipt is not null then return a.avatar_apply_receipt; end if;
 if not a.selected then raise exception 'MEDIA_NOT_EDITABLE' using errcode='55000'; end if;
 if p.avatar_path is distinct from p_expected_avatar_path or a.avatar_source_marker is distinct from encode(extensions.digest((to_jsonb(p)-ARRAY['worker_dispatch_eligible_since','worker_dispatch_clock_source'])::text,'sha256'),'hex')
 then raise exception 'MEDIA_VERSION_CONFLICT' using errcode='PT409'; end if;
 update public.app_profiles set avatar_path=a.storage_path where id=p.id;
 receipt:=jsonb_build_object('profileId',p.id,'accountId',auth.uid(),'assetId',a.id,'avatarPath',a.storage_path,'saved',true,'authoritative',true);
 update private.owned_media_assets set avatar_apply_receipt=receipt where id=a.id;
 return receipt;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_authorize_data_export_download(p_receipt_id uuid, p_artifact_generation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; expires timestamptz; grant_id uuid:=gen_random_uuid();
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 r:=private.data_export_lock(p_receipt_id,auth.uid());
 if p_artifact_generation is null or r.active_export_attempt_id is distinct from p_artifact_generation then raise exception 'EXPORT_GENERATION_STALE' using errcode='PT409'; end if;
 if private.data_export_descriptor(r.id,r.account_id) is null then raise exception 'EXPORT_NOT_READY' using errcode='55000'; end if;
 select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update;
 expires:=least(clock_timestamp()+make_interval(secs=>(a.policy_binding#>>'{delivery,downloadLifetimeSeconds}')::integer),a.artifact_expires_at);
 if expires<=clock_timestamp() then raise exception 'EXPORT_GRANT_EXPIRED' using errcode='55000'; end if;
 update private.data_export_artifacts set download_grant_id=grant_id,download_grant_expires_at=expires where id=a.id;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_DOWNLOAD_AUTHORIZED','SYSTEM',r.id,null,'{}'::jsonb);
 return jsonb_build_object('receiptId',r.id,'downloadGrantId',grant_id,'artifactGeneration',a.id,'expiresAt',expires);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_begin_push_send(p_attempt_id uuid, p_lease_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  a public.notification_push_attempts%rowtype;
  d public.notification_deliveries%rowtype;
  dev public.notification_push_devices%rowtype;
  why text;
  v_event_type text;
  v_event_id uuid;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'FORBIDDEN' using errcode='42501';
  end if;
  select x.* into dev
  from public.notification_push_devices x
  join public.notification_push_attempts y on y.device_id=x.id
  where y.id=p_attempt_id;
  if not found then return jsonb_build_object('kind','SUPPRESSED'); end if;

  -- Preserve the proven token-first lock ordering.
  perform pg_advisory_xact_lock(hashtextextended('uskoci:push-token:'||dev.expo_push_token,0));
  select x.* into d
  from public.notification_deliveries x
  join public.notification_push_attempts y on y.delivery_id=x.id
  where y.id=p_attempt_id
  for update of x;
  select * into a from public.notification_push_attempts where id=p_attempt_id for update;
  if not found or a.transport_state<>'SEND_LEASED'
     or a.lease_id is distinct from p_lease_id
     or a.lease_until<=clock_timestamp() then
    raise exception 'PUSH_LEASE_STALE' using errcode='PT409';
  end if;

  select * into dev from public.notification_push_devices where id=a.device_id;
  if a.single_target_admission is not null then
    if a.single_target_claimed_at is null or a.send_count<>0
       or ((a.single_target_admission->>'expiresAt')::timestamptz>clock_timestamp()) is not true
       or a.device_id::text is distinct from a.single_target_admission->>'deviceId'
       or a.device_revision::text is distinct from a.single_target_admission->>'deviceRevision'
       or dev.bound_session_id::text is distinct from a.single_target_admission->>'boundSessionId'
       or d.event_id::text is distinct from a.single_target_admission->>'eventId'
       or d.recipient_user_id::text is distinct from a.single_target_admission->>'recipientAccountId'
       or d.recipient_role is distinct from a.single_target_admission->>'recipientRole'
       or not exists(select 1 from public.user_activity_events e
         where e.id=d.event_id and e.recipient_user_id=d.recipient_user_id
           and e.recipient_role=d.recipient_role
           and e.event_type=a.single_target_admission->>'eventType'
           and e.event_type in ('MESSAGE_RECEIVED','OPPORTUNITY_AVAILABLE'))
       -- A Need can change between manual admission and the actual send. Recheck
       -- current recipient, public task revision, world, consent and expiry.
       or (a.single_target_admission->>'eventType'='OPPORTUNITY_AVAILABLE' and not exists(
         select 1 from public.user_activity_events e
         join public.needs n on n.id=e.entity_id
         join public.app_profiles p on p.account_id=d.recipient_user_id
           and p.kind='WORKER' and p.profile_status='ACTIVE'
         join public.opportunity_deliveries od on od.worker_profile_id=p.id
           and od.worker_account_id=d.recipient_user_id and od.need_id=n.id
           and od.need_revision=n.revision
         where e.id=d.event_id and e.recipient_user_id=d.recipient_user_id
           and e.recipient_role='WORKER' and e.event_type='OPPORTUNITY_AVAILABLE'
           and e.entity_type='NEED' and e.entity_version=n.revision
           and e.dedupe_key='opp:'||n.id::text||':'||n.revision::text||':'||d.recipient_user_id::text
           and n.status in ('PUBLISHED','SELECTION') and n.requester_account_id is not null
           and n.requester_account_id<>d.recipient_user_id
           and od.status in ('READY','SEEN','RESPONDED') and od.expires_at>clock_timestamp()
           and private.accounts_same_world(n.requester_account_id,d.recipient_user_id)
           and not private.closure_account_restricted(n.requester_account_id)
           and not private.safety_event_blocked(e)
           and exists(select 1 from public.notification_deliveries x where x.event_id=e.id
             and x.recipient_user_id=d.recipient_user_id and x.recipient_role='WORKER'
             and x.channel='IN_APP' and x.dedupe_key=e.dedupe_key||':in_app'
             and x.suppression_reason is null and x.state in ('CREATED','SENT','DELIVERED','READ'))
       ))
    then why:='SINGLE_TARGET_EXPIRED_OR_CHANGED'; end if;
  end if;
  why:=coalesce(why,private.push_suppression(d));
  if why is null and
    (dev.id is null or dev.user_id<>d.recipient_user_id or not dev.active
     or dev.revision<>a.device_revision or dev.bound_revision is distinct from dev.revision
     or not private.push_session_valid(dev.user_id,dev.bound_session_id)) then
    why:='DEVICE_CHANGED';
  end if;
  if why is not null then
    update public.notification_push_attempts
    set transport_state='SUPPRESSED',outcome='FATAL',error_code=why,lease_id=null,lease_until=null
    where id=a.id;
    return jsonb_build_object('kind','SUPPRESSED');
  end if;

  select e.event_type,e.id into v_event_type,v_event_id
  from public.user_activity_events e
  where e.id=d.event_id
    and e.recipient_user_id=d.recipient_user_id
    and e.recipient_role=d.recipient_role;
  if v_event_type is null then
    update public.notification_push_attempts
    set transport_state='SUPPRESSED',outcome='FATAL',error_code='EVENT_UNAVAILABLE',lease_id=null,lease_until=null
    where id=a.id;
    return jsonb_build_object('kind','SUPPRESSED');
  end if;

  update public.notification_push_attempts
  set transport_state='SEND_STARTED',send_count=send_count+1
  where id=a.id;

  -- The event UUID is a recipient-bound hint, never navigation authority. The
  -- authenticated P4 resolver rechecks it after tap and returns the exact target.
  return jsonb_build_object(
    'kind','SEND',
    'attemptId',a.id,
    'leaseId',a.lease_id,
    'leaseExpiresAt',a.lease_until,
    'expoPushToken',dev.expo_push_token,
    'priority','NORMAL',
    'eventType',v_event_type,
    -- Generic notification content may wait for an offline device, but never
    -- past its delivery expiry. Single-target probes keep TTL=0 in the worker.
    'deliveryExpiresAt',least(coalesce(d.expires_at,clock_timestamp()+interval '1 hour'),clock_timestamp()+interval '1 hour')
  ) || case when v_event_type in ('MESSAGE_RECEIVED','OPPORTUNITY_AVAILABLE','RESPONSE_RECEIVED','RESPONSE_UPDATED')
    then jsonb_build_object('eventId',v_event_id) else '{}'::jsonb end;
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_cancel_agreement(p_agreement_id uuid, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid := auth.uid();
  v_need_id uuid;
  v_agr public.agreements%rowtype;
  v_covered integer;
  v_need public.needs%rowtype;
  v_execution public.agreement_execution%rowtype;
  v_reason text := nullif(btrim(p_reason), '');
  v_part integer;
  v_parts integer;
  v_message_prefix text;
  v_chunk_chars constant integer := 1967;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if v_reason is null or v_reason ~ '^[[:space:]]*$' then
    raise exception 'REASON_REQUIRED' using errcode = 'P0001';
  end if;
  if char_length(v_reason) > 4000 then
    raise exception 'REASON_TOO_LONG' using errcode = '22023';
  end if;

  select a.need_id into v_need_id
    from public.agreements a
   where a.id = p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002'; end if;
  if not public.fn_is_party(p_agreement_id, uid) then
    raise exception 'NOT_PARTY' using errcode = '42501';
  end if;

  select * into v_need
    from public.needs n
   where n.id = v_need_id
   for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode = 'P0002'; end if;

  select * into v_agr from public.agreements
   where id = p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002'; end if;
  if v_agr.need_id is distinct from v_need.id then
    raise exception 'AGREEMENT_NEED_MISMATCH' using errcode = 'P0001';
  end if;
  if not public.fn_is_party(p_agreement_id, uid) then
    raise exception 'NOT_PARTY' using errcode = '42501';
  end if;
  if v_agr.status = 'CANCELLED' then return; end if;
  if v_agr.status = 'COMPLETED' then
    raise exception 'ALREADY_COMPLETED' using errcode = 'P0001';
  end if;

  -- The same Need -> Agreement -> Execution order as completion. The action
  -- projection permits either party while CONFIRMED and only the worker after
  -- marking done. A direct RPC cannot bypass that already-published rule.
  if v_agr.status <> 'CONFIRMED' then
    raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001';
  end if;
  select * into v_execution from public.agreement_execution
   where agreement_id = p_agreement_id for update;
  if not found then
    raise exception 'EXECUTION_NOT_FOUND' using errcode = 'P0002';
  end if;
  if v_execution.agreement_version <> v_agr.current_version then
    raise exception 'EXECUTION_VERSION_MISMATCH' using errcode = 'P0001';
  end if;
  if not (v_execution.state = 'CONFIRMED'
      or (v_execution.state = 'AWAITING_REQUESTER' and uid = v_agr.worker_account_id)) then
    raise exception 'AGREEMENT_CANCELLATION_NOT_ALLOWED' using errcode = 'P0001';
  end if;

  update public.agreements set status = 'CANCELLED' where id = p_agreement_id;
  -- A cancelled Dogovor has no open change: a pending proposal can no longer be answered or
  -- withdrawn, so it is closed here, atomically with the cancellation.
  update public.agreement_change_proposals
     set status = 'SUPERSEDED', responded_at = statement_timestamp()
   where agreement_id = p_agreement_id and status = 'PENDING';
  update public.agreement_execution set state = 'CANCELLED'
   where agreement_id = p_agreement_id;
  update public.need_selections set status = 'CANCELLED'
   where id = v_agr.selection_id;
  update public.marketplace_responses
     set status = 'NOT_SELECTED', selected_at = null
   where id = v_agr.selected_response_id;
  update public.access_grants
     set status = 'REVOKED',
         revoked_at = coalesce(revoked_at, statement_timestamp())
   where agreement_id = p_agreement_id and status = 'GRANTED';
  update public.notification_deliveries d
     set state = 'EXPIRED'
    from public.user_activity_events e
   where d.event_id = e.id
     and e.entity_type = 'AGREEMENT'
     and e.entity_id = p_agreement_id
     and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE');

  -- Keep the reason in its existing author-owned ordinary message domain.
  -- These rows are already covered by ownAgreementMessages export and sender
  -- closure redaction. The other party's activity payload must not retain a
  -- second plaintext copy outside that author scope.
  if not private.safety_pair_blocked(v_agr.requester_account_id,v_agr.worker_account_id)
     and not private.closure_account_restricted(v_agr.requester_account_id)
     and not private.closure_account_restricted(v_agr.worker_account_id) then
    if char_length(v_reason) <= 1973 then
      insert into public.agreement_messages(agreement_id,agreement_version,sender_account_id,body)
      values(v_agr.id,v_agr.current_version,uid,'Otkazujem Dogovor. Razlog: '||v_reason);
    else
      -- PostgreSQL character slices preserve complete Unicode code points.
      -- At most three numbered messages preserve all 4,000 accepted characters.
      -- The first canonical prefix remains readable by the existing cancellation
      -- projection; subsequent parts are read in the existing conversation.
      v_parts := (char_length(v_reason)+v_chunk_chars-1)/v_chunk_chars;
      -- One random UUID prefix orders the bounded parts in the existing
      -- (created_at,id) reader while retaining the true shared statement time.
      v_message_prefix := left(gen_random_uuid()::text,35);
      for v_part in 1..v_parts loop
        insert into public.agreement_messages(id,agreement_id,agreement_version,sender_account_id,body)
        values((v_message_prefix||v_part::text)::uuid,v_agr.id,v_agr.current_version,uid,
          case when v_part=1 then 'Otkazujem Dogovor. Razlog: '||format('[%s/%s] ',v_part,v_parts)
            else format('Razlog otkazivanja [%s/%s]: ',v_part,v_parts) end
          ||substr(v_reason,(v_part-1)*v_chunk_chars+1,v_chunk_chars));
      end loop;
    end if;
  end if;

  -- A single safe terminal event identifies who cancelled and when. Existing
  -- notification privacy guards still suppress delivery to a closing account.
  -- Persist it before the closed-search completion branch can return early.
  perform private.emit_event(
    case when uid=v_agr.requester_account_id then v_agr.worker_account_id else v_agr.requester_account_id end,
    case when uid=v_agr.requester_account_id then 'WORKER' else 'REQUESTER' end,
    'AGREEMENT_CANCELLED','AGREEMENT',v_agr.id,v_agr.current_version,
    'Saradnja je otkazana','Otvorite Dogovor da vidite trenutne informacije.',
    'agreement-cancelled:'||v_agr.id::text,'NORMAL',
    jsonb_build_object('cancelledByRole',case when uid=v_agr.requester_account_id then 'REQUESTER' else 'WORKER' end),null);

  if v_need.remaining_search_closed_at is not null then
    if private.sync_need_completion(v_need.id) then
      return;
    end if;
  end if;

  v_covered := public.fn_need_covered_slots(v_agr.need_id);

  if v_covered < v_need.required_slots
     and v_need.status in ('ACTIVE','SELECTION') then
    perform set_config('uskoci.need_lifecycle', 'CANCEL_AGREEMENT', true);
    update public.needs set status = 'SELECTION' where id = v_need.id;
    perform private.enqueue_dispatch(v_need.id, statement_timestamp());
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_cancel_agreement(p_agreement_id uuid, p_reason text, p_expected_terms_version integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  perform public.rpc_cancel_agreement(p_agreement_id, p_reason);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_cancel_data_export(p_receipt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  r public.data_export_requests%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_receipt_id is null then raise exception 'INVALID_RECEIPT_ID' using errcode='22023'; end if;

  perform pg_advisory_xact_lock(hashtextextended('uskoci:data-export:'||u::text,0));

  select * into r from public.data_export_requests d
  where d.id=p_receipt_id and d.account_id=u
  for update;
  if not found then raise exception 'DATA_EXPORT_REQUEST_NOT_FOUND' using errcode='P0002'; end if;

  if r.status='CANCELLED' then
    return jsonb_build_object('receiptId',r.id,'status',r.status,'cancelledAt',r.cancelled_at,'idempotentReplay',true);
  end if;
  if r.status<>'REQUESTED' then
    raise exception 'DATA_EXPORT_REQUEST_NOT_CANCELLABLE' using errcode='55000';
  end if;

  update public.data_export_requests
  set status='CANCELLED',cancelled_at=statement_timestamp(),updated_at=statement_timestamp()
  where id=r.id
  returning * into r;

  perform private.audit_marketplace(u,'DATA_EXPORT_CANCELLED','SYSTEM',r.id,null,'{}'::jsonb);

  return jsonb_build_object('receiptId',r.id,'status',r.status,'cancelledAt',r.cancelled_at,'idempotentReplay',false);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_cancel_media_upload(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid := auth.uid(); c public.ai_conversations; a private.owned_media_assets; v_previous text;
begin
 if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_conversation_id is null or p_client_request_id is null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(v_uid);
 -- Only the owner's own intake conversation may host the command. This is not an editability check: a draft
 -- that can no longer be edited may still retire an unconfirmed command identity.
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=v_uid;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 -- Same lock as the service claim: a delayed first send with this key waits here and then meets the tombstone.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:media-upload:'||v_uid::text||':'||p_client_request_id::text,130));
 -- RC02: preserve claim's advisory-first order, then lock conversation before asset.
 -- Re-read ownership under the lock; cancellation still does not require an editable draft.
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=v_uid for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 select * into a from private.owned_media_assets where account_id=v_uid and client_request_id=p_client_request_id for update;
 if not found then
  insert into private.owned_media_assets(account_id,scope,conversation_id,client_request_id,state,selected,dispatch_state)
  values(v_uid,'TASK',c.id,p_client_request_id,'CANCELLED',false,'NOT_DISPATCHED');
  return jsonb_build_object('accountId',v_uid,'conversationId',c.id,'clientRequestId',p_client_request_id,
   'previousState',null,'assetId',null,'selected',false,'cancelled',true,'authoritative',true);
 end if;
 if a.scope<>'TASK' or a.conversation_id is distinct from c.id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409'; end if;
 if a.state='CANCELLED' then
  return jsonb_build_object('accountId',v_uid,'conversationId',c.id,'clientRequestId',p_client_request_id,
   'previousState',null,'assetId',null,'selected',false,'cancelled',true,'authoritative',true);
 end if;
 v_previous := a.state;
 if a.state='READY' then
  -- An admitted photograph leaves the draft through the existing removal writer (refs plus selected=false);
  -- no Storage object is deleted here.
  perform public.rpc_remove_task_photo(a.conversation_id,a.id);
 elsif a.selected then
  -- PROCESSING/STAGED: the dispatch may still settle, but it can never select this photograph into the draft.
  -- FAILED is already retired.
  update private.owned_media_assets set selected=false where id=a.id;
 end if;
 select * into a from private.owned_media_assets where id=a.id;
 return jsonb_build_object('accountId',v_uid,'conversationId',a.conversation_id,'clientRequestId',a.client_request_id,
  'previousState',v_previous,'assetId',a.id,'selected',a.selected,'cancelled',true,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_cancel_need(p_need_id uuid, p_need_revision integer, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  n public.needs;
  affected_responses integer := 0;
  w record;
begin
  if u is null then raise exception using errcode='42501', message='AUTH_REQUIRED'; end if;

  -- Same lock as selection, dispatch and submission. Whichever transaction owns
  -- this row determines the canonical outcome of a race.
  select * into n from public.needs where id = p_need_id for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;
  if n.requester_account_id <> u then
    raise exception using errcode='42501', message='FORBIDDEN';
  end if;

  if n.status = 'CANCELLED' then
    return jsonb_build_object(
      'needId', n.id,
      'status', n.status,
      'revision', n.revision,
      'affectedResponses', 0,
      'idempotentReplay', true,
      'authoritative', true
    );
  end if;

  if n.revision is distinct from p_need_revision then
    raise exception using errcode='P0001', message='STALE_REVIEW_REQUIRED';
  end if;

  -- Once a seat is selected, cancellation belongs to the Agreement lifecycle.
  -- Historical CANCELLED Agreements do not keep the remaining Need hostage.
  if exists (
       select 1 from public.need_selections s
        where s.need_id = n.id and s.status = 'SELECTED'
     )
     or exists (
       select 1 from public.agreements a
        where a.need_id = n.id
          and a.status in ('CONFIRMED','SUPERSEDED','COMPLETED')
     )
     or exists (
       select 1 from public.marketplace_responses r
        where r.need_id = n.id and r.status = 'SELECTED'
     ) then
    raise exception using errcode='P0001',
      message='NEED_CANCELLATION_REQUIRES_AGREEMENT_FLOW';
  end if;

  if n.status not in ('DRAFT','PUBLISHED','SELECTION') then
    raise exception using errcode='22023', message='NEED_NOT_CANCELLABLE';
  end if;

  -- Stop every pending side effect before emitting the terminal event.
  update public.notification_deliveries d
     set state = 'EXPIRED'
    from public.user_activity_events e
   where d.event_id = e.id
     and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE')
     and (
       (e.entity_type = 'NEED' and e.entity_id = n.id)
       or (e.entity_type = 'RESPONSE' and exists (
         select 1 from public.marketplace_responses r
          where r.id = e.entity_id and r.need_id = n.id
       ))
       or (e.entity_type = 'AGREEMENT' and exists (
         select 1 from public.agreements a
          where a.id = e.entity_id and a.need_id = n.id
       ))
     );

  update public.dispatch_rounds
     set status = 'STOPPED', stop_reason = 'NEED_CANCELLED'
   where need_id = n.id and status in ('PLANNED','SENT');

  update public.opportunity_deliveries
     set status = 'EXPIRED'
   where need_id = n.id and status in ('READY','SEEN');

  delete from private.dispatch_schedule where need_id = n.id;

  update public.access_grants g
     set status = 'REVOKED',
         revoked_at = coalesce(g.revoked_at, statement_timestamp())
   where g.status = 'GRANTED'
     and exists (
       select 1 from public.agreements a
        where a.id = g.agreement_id and a.need_id = n.id
     );

  perform set_config('uskoci.need_lifecycle', 'CANCEL_NEED', true);
  update public.needs
     set status = 'CANCELLED', urgent = false
   where id = n.id;

  -- Versions are never deleted or rewritten. Only the live Response outcome
  -- changes, and each affected worker receives an independently deduped event.
  for w in
    update public.marketplace_responses r
       set status = 'EXPIRED', selected_at = null
     where r.need_id = n.id
       and r.status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE')
     returning r.id, r.worker_account_id, r.current_version
  loop
    affected_responses := affected_responses + 1;
    perform private.emit_event(
      w.worker_account_id,
      'WORKER',
      'NEED_CANCELLED',
      'NEED',
      n.id,
      n.revision,
      'Potreba je otkazana',
      'Narucilac je otkazao Potrebu za koju ste poslali prijavu.',
      'need-cancelled:' || n.id::text || ':' || n.revision::text || ':worker:' || w.worker_account_id::text,
      'NORMAL',
      jsonb_build_object(
        'reason', 'REQUESTER_CANCELLED',
        'reasonProvided', char_length(btrim(coalesce(p_reason, ''))) > 0
      ),
      null
    );
  end loop;

  perform private.audit_marketplace(
    u,
    'NEED_CANCELLED',
    'NEED',
    n.id,
    n.revision,
    jsonb_build_object('reason', left(btrim(coalesce(p_reason, '')), 500))
  );

  return jsonb_build_object(
    'needId', n.id,
    'status', 'CANCELLED',
    'revision', n.revision,
    'affectedResponses', affected_responses,
    'idempotentReplay', false,
    'authoritative', true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_cancel_qa_classification(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text_sha256 text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a uuid:=auth.uid();c private.qa_ai_commands;input_hash text;context_value jsonb;prior jsonb;prior_receipt jsonb;
begin
 if a is null or a is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_need_id is null or p_client_request_id is null or p_need_revision is null or p_need_revision<1 or p_type is null or p_type not in('ASK','ANSWER')
 or (p_type='ASK')<>(p_question_id is null) or p_text_sha256 is null or p_text_sha256 !~ '^[a-f0-9]{64}$' then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_assert_open(a);perform pg_advisory_xact_lock(hashtextextended('v5-qa:'||a::text||':'||p_client_request_id::text,0));
 input_hash:=private.qa_ai_input_hash(p_type,p_need_id,p_need_revision,p_question_id,p_text_sha256);
 -- Match the retained canonical command lock as well. If a direct RU4B writer
 -- already won, return its immutable receipt instead of claiming cancellation.
 perform pg_advisory_xact_lock(hashtextextended(a::text||E'\n'||p_client_request_id::text,case when p_type='ASK' then 4412 else 4413 end));
 prior:=public.rpc_read_preselection_qa_command(a,p_need_id,p_client_request_id);
 if prior->'found'='true'::jsonb then
  if prior#>>'{command,type}'<>p_type or prior#>>'{command,textSha256}'<>p_text_sha256
   or(prior#>>'{command,needRevision}')::integer<>p_need_revision
   or(p_type='ANSWER' and prior#>>'{command,receipt,questionId}'<>p_question_id::text) then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
  prior_receipt:=prior#>'{command,receipt}';
 end if;
 select * into c from private.qa_ai_commands where account_id=a and client_request_id=p_client_request_id for update;
 if found then
  if c.request_hash<>input_hash then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
  if c.state='COMMITTED' then return private.qa_ai_status(a,p_need_id,p_client_request_id);
  elsif prior_receipt is not null then update private.qa_ai_commands set state='COMMITTED',receipt=prior_receipt,updated_at=clock_timestamp() where id=c.id;
  elsif c.state in('PROCESSING','READY') then update private.qa_ai_commands set state='CANCELLED',updated_at=clock_timestamp() where id=c.id;end if;
 else
  if prior_receipt is null then
  context_value:=public.rpc_read_preselection_qa_context(a,p_need_id);
  if p_type='ASK' and(context_value->>'mode'<>'PUBLIC' or context_value->'activeWorker'<>'true'::jsonb)
   or p_type='ANSWER' and(context_value->>'mode'<>'OWNER' or not exists(select 1 from private.preselection_qa_questions where id=p_question_id and need_id=p_need_id))
   then raise exception 'QA_INPUT_INVALID' using errcode='42501';end if;end if;
  insert into private.qa_ai_commands(account_id,client_request_id,command_type,need_id,need_revision,question_id,text_sha256,request_hash,state)
  values(a,p_client_request_id,p_type,p_need_id,p_need_revision,p_question_id,p_text_sha256,input_hash,'CANCELLED');
  if prior_receipt is not null then update private.qa_ai_commands set state='COMMITTED',receipt=prior_receipt where account_id=a and client_request_id=p_client_request_id;end if;
 end if;
 return private.qa_ai_status(a,p_need_id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_cancel_worker_ai_turn(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); s private.worker_ai_sessions; t private.worker_ai_turns;
begin
 if u is null or p_expected_user_id is distinct from u then raise exception 'AUTH_REQUIRED' using errcode='42501';end if;
 if p_conversation_id is null or p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023';end if;
 perform private.closure_assert_open(u);
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||u::text||p_client_request_id::text,0));
 select * into s from private.worker_ai_sessions where account_id=u and conversation_id=p_conversation_id for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and account_id=u and purpose='PROFILE' and status='OPEN' for update;
 if not found then return private.worker_ai_turn_recovery_v5(u,p_conversation_id,p_client_request_id);end if;
 select * into t from private.worker_ai_turns where account_id=u and client_request_id=p_client_request_id for update;
 if found then
  if t.conversation_id is distinct from p_conversation_id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409';end if;
  if t.state='PROCESSING' and t.cancelled_at is null then
   update private.worker_ai_turns set state='FAILED',cancelled_at=clock_timestamp() where turn_id=t.turn_id;
  end if;
 else
  -- Absent is only a read observation. The tombstone fences an HTTP claim still
  -- in flight and stores no message; the same opaque key can never be reused.
  insert into private.worker_ai_turns(account_id,conversation_id,client_request_id,body_hash,source_revision,state,lease_expires_at,cancelled_at)
  values(u,p_conversation_id,p_client_request_id,repeat('0',64),s.revision,'FAILED',clock_timestamp(),clock_timestamp());
 end if;
 return private.worker_ai_turn_recovery_v5(u,p_conversation_id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_check_preselection_qa_limits_service(p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;question private.preselection_qa_questions;reason text;
begin
 select * into n from public.needs where id=p_need_id for share;
 if not found then raise exception 'NEED_NOT_FOUND' using errcode='42501';end if;
 if n.revision is distinct from p_need_revision then raise exception 'STALE_NEED_REVISION' using errcode='P0001';end if;
 if n.status not in('PUBLISHED','SELECTION') then raise exception 'NEED_NOT_PUBLIC' using errcode='P0001';end if;
 if p_subject_kind='QUESTION' then
  if n.requester_account_id=p_actor_account_id then raise exception 'REQUESTER_CANNOT_ASK_OWN_TASK' using errcode='42501';end if;
  if not exists(select 1 from public.app_profiles where account_id=p_actor_account_id and kind='WORKER' and profile_status='ACTIVE') then raise exception 'ACTIVE_WORKER_REQUIRED' using errcode='42501';end if;
  perform private.ru4b_assert_block_authority_ready(p_actor_account_id,n.requester_account_id);
 elsif p_subject_kind='ANSWER' then
  if n.requester_account_id is distinct from p_actor_account_id then raise exception 'NOT_NEED_OWNER' using errcode='42501';end if;
  select * into question from private.preselection_qa_questions where id=p_question_id and need_id=n.id and need_revision=n.revision;
  if not found then raise exception 'QUESTION_NOT_FOUND' using errcode='42501';end if;
  if question.status in('IGNORED','REPORTED') then raise exception 'QUESTION_NOT_ANSWERABLE' using errcode='P0001';end if;
  perform private.ru4b_assert_block_authority_ready(question.asker_account_id,p_actor_account_id);
 else raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 perform private.ru4b_assert_numeric_policy_v5(p_actor_account_id,p_subject_kind,p_need_id,p_need_revision,p_question_id,p_text);
 reason:=private.ru4b_public_floor_reason(btrim(coalesce(p_text,'')));
 if reason is not null then raise exception '%',reason using errcode='P0001';end if;
 return jsonb_build_object('accountId',p_actor_account_id,'needId',p_need_id,'needRevision',p_need_revision,'subjectKind',p_subject_kind,'questionId',p_question_id,
  'textSha256',encode(extensions.digest(convert_to(btrim(p_text),'UTF8'),'sha256'),'hex'),'ready',true,'policyVersion','V5_QA_LIMITS_1','authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_account_closure_action_service(p_account_id uuid, p_generation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;a private.closure_actions_v5;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_generation is null then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 if not found then raise exception 'CLOSURE_GENERATION_STALE' using errcode='PT409';end if;
 if e.state='CLOSED' then return jsonb_build_object('kind','CLOSED','receipt',e.receipt);end if;
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then perform private.closure_erasure_assert_current_v5(e);else perform private.closure_assert_current_v5(e);end if;
 update private.closure_executions_v5 set last_checked_at=clock_timestamp() where account_id=e.account_id;
 -- WI-12 / F-325: a STORAGE_DELETE admitted (DISPATCHED) whose worker stopped before the DELETE request leaves the object in place,
 -- and the worker never re-sends a destructive request for a DISPATCHED action: the step stayed CLOSURE_OUTCOME_UNKNOWN forever.
 -- After 15 minutes with the exact object still present, return it to PENDING under a new attempt. The next pass re-admits it
 -- (media protection re-checked) and re-sends the same exact-path delete; deleting one path twice is idempotent and the old
 -- attempt can no longer complete. AUTH_IDENTITY_ERASE and RELATIONAL_REDACT are not touched.
 update private.closure_actions_v5 x set state='PENDING',dispatched_at=null,attempt_id=gen_random_uuid()
  where x.generation=e.generation and x.kind='STORAGE_DELETE' and x.state='DISPATCHED' and x.dispatched_at<=clock_timestamp()-interval '15 minutes'
   and exists(select 1 from storage.objects o where o.bucket_id=x.bucket and o.name=x.object_path);
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and not exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED')
 and not private.closure_auth_dispatched_v5(e.account_id) then perform private.closure_erasure_refresh_steps_v5(e);end if;
 select * into a from private.closure_actions_v5 where generation=e.generation and state<>'VERIFIED' order by case kind when 'STORAGE_DELETE' then 0 when 'RELATIONAL_REDACT' then 1 else 2 end,id limit 1;
 if not found then return jsonb_build_object('kind','FINALIZE','accountId',e.account_id,'generation',e.generation);end if;
 if a.kind='AUTH_IDENTITY_ERASE' and e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and cardinality(private.closure_erasure_exceptions_v5(e.account_id))>0 then
  return jsonb_build_object('kind','EXCEPTIONS_PENDING','progress',private.closure_erasure_progress_v5(e));end if;
 return private.closure_action_document_v5(a,e);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_ai_task_review_evaluation_service(p_account_id uuid, p_review_id uuid, p_need_id uuid, p_need_revision integer, p_binding jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r private.ai_task_reviews; c private.ai_task_review_commands; ctx jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=p_account_id;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 select * into c from private.ai_task_review_commands where review_id=r.id and account_id=p_account_id for update;
 if not found or c.need_id is distinct from p_need_id or c.need_revision is distinct from p_need_revision
 then raise exception 'TASK_REVIEW_COMMAND_MISMATCH' using errcode='42501'; end if;
 if c.state<>'ACCEPTED' then return jsonb_build_object('acquired',false,'attemptId',null,'command',private.ai_task_review_command_document(r.id)); end if;
 if exists(select 1 from jsonb_array_elements(r.envelope->'publicProjection') identity_fact
  where identity_fact->>'key'='need.verified_identity_required' and identity_fact->'value'='true'::jsonb)
 then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
 if r.policy_binding is distinct from private.ai_task_review_policy(r.envelope#>>'{location,taskCountryCode}')
 then raise exception 'TASK_REVIEW_POLICY_STALE' using errcode='PT409'; end if;
 ctx:=private.need_publication_context(c.need_id,c.need_revision,p_account_id);
 if ctx->>'kind'<>'READY' or ctx->'binding' is distinct from p_binding then raise exception 'TASK_REVIEW_STALE' using errcode='PT409'; end if;
 update private.ai_task_review_commands set state='EVALUATING',attempt_id=extensions.gen_random_uuid(),
  lease_expires_at=clock_timestamp()+interval '60 seconds',evaluation_binding=p_binding where review_id=r.id returning * into c;
 return jsonb_build_object('acquired',true,'attemptId',c.attempt_id,'command',private.ai_task_review_command_document(r.id));
end $function$;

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
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_data_export(p_receipt_id uuid DEFAULT NULL::uuid, p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; target uuid; snap text; v_now timestamptz; aid uuid:=gen_random_uuid(); global_claim boolean:=p_receipt_id is null and p_account_id is null;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 for target in select d.id from public.data_export_requests d left join private.data_export_artifacts x on x.id=d.active_export_attempt_id
 where (p_receipt_id is null or d.id=p_receipt_id) and (p_account_id is null or d.account_id=p_account_id) and d.export_revoked_at is null
 and (d.status='REQUESTED' or (d.status='PROCESSING' and x.lease_until<=clock_timestamp())) and (d.export_next_attempt_at is null or d.export_next_attempt_at<=clock_timestamp())
 order by d.requested_at,d.id limit 32 loop
 r:=private.data_export_lock(target,p_account_id,global_claim);v_now:=clock_timestamp();
 if r.id is null then continue; end if;
 if global_claim then
   select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update skip locked;
   if r.active_export_attempt_id is not null and not found then continue; end if;
 else select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update; end if;
 if r.export_revoked_at is not null or r.status not in ('REQUESTED','PROCESSING') or (r.status='PROCESSING' and (a.id is null or a.lease_until>v_now)) or r.export_next_attempt_at>v_now then continue; end if;
 if r.export_attempt_count>=5 then
   update public.data_export_requests set status='FAILED',completed_at=v_now,failure_code='EXPORT_WORKER_FAILED',updated_at=v_now,export_next_attempt_at=null where id=r.id;
   continue;
 end if;
 b:=private.data_export_policy_binding();if b is null then return jsonb_build_object('kind','NOT_READY','code','EXPORT_POLICY_NOT_READY'); end if;
 snap:=private.data_export_snapshot(r.account_id,r.id,b,v_now);
 if snap is null then
   if global_claim then continue; end if;
   return jsonb_build_object('kind','NOT_READY','code','EXPORT_ACCOUNT_UNAVAILABLE');
 end if;
 if octet_length(snap)>8388608 then
   if global_claim then continue; end if;
   return jsonb_build_object('kind','NOT_READY','code','EXPORT_SNAPSHOT_TOO_LARGE');
 end if;
 v_now:=clock_timestamp();
 if a.id is not null then update private.data_export_artifacts set cleanup_not_before=greatest(lease_until,v_now),download_grant_id=null,download_grant_expires_at=null where id=a.id; end if;
 insert into private.data_export_artifacts(id,receipt_id,account_id,attempt_number,policy_id,policy_sha256,policy_binding,snapshot_text,byte_length,sha256,md5,object_path,created_at,lease_until,artifact_expires_at,snapshot_expires_at,cleanup_not_before)
 values(aid,r.id,r.account_id,r.export_attempt_count+1,(b->>'policyId')::uuid,b->>'sha256',b,snap,octet_length(snap),encode(extensions.digest(convert_to(snap,'UTF8'),'sha256'),'hex'),md5(snap),r.account_id::text||'/'||r.id::text||'/'||aid::text||'.json',v_now,
 least(v_now+interval '120 seconds',v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer)),v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer),v_now+make_interval(secs=>(b#>>'{delivery,snapshotLifetimeSeconds}')::integer),v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer)) returning * into a;
 update public.data_export_requests set status='PROCESSING',completed_at=null,cancelled_at=null,failure_code=null,updated_at=v_now,active_export_attempt_id=a.id,export_attempt_count=a.attempt_number,export_next_attempt_at=null where id=r.id;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_PROCESSING','SYSTEM',r.id,null,jsonb_build_object('attempt',a.attempt_number));
 return jsonb_build_object('kind','CLAIMED','receiptId',r.id,'accountId',r.account_id,'attemptId',a.id,'leaseExpiresAt',a.lease_until,'snapshotText',a.snapshot_text,'byteLength',a.byte_length,'sha256',a.sha256,'md5',a.md5,'bucket','data-export-artifacts','objectPath',a.object_path,'artifactExpiresAt',a.artifact_expires_at);
 end loop;
 return jsonb_build_object('kind','NONE');
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_data_export_cleanup(p_receipt_id uuid DEFAULT NULL::uuid, p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; candidate record; token uuid:=gen_random_uuid(); v_now timestamptz; global_claim boolean:=p_receipt_id is null and p_account_id is null;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 for candidate in select x.id,x.receipt_id from private.data_export_artifacts x where (p_receipt_id is null or x.receipt_id=p_receipt_id) and (p_account_id is null or x.account_id=p_account_id)
 and x.cleanup_not_before<=clock_timestamp() and x.lease_until<=clock_timestamp()
 and (x.cleanup_lease_until is null or x.cleanup_lease_until<=clock_timestamp()) and (x.cleanup_next_at is null or x.cleanup_next_at<=clock_timestamp())
 order by coalesce(x.cleanup_next_at,x.cleanup_not_before),x.id limit 32 loop
 r:=private.data_export_lock(candidate.receipt_id,p_account_id,global_claim);v_now:=clock_timestamp();
 if r.id is null then continue; end if;
 if global_claim then select * into a from private.data_export_artifacts where id=candidate.id for update skip locked;
 else select * into a from private.data_export_artifacts where id=candidate.id for update; end if;
 if not found then continue; end if;
 if a.cleanup_not_before>v_now or a.lease_until>v_now or a.cleanup_lease_until>v_now or a.cleanup_next_at>v_now then continue; end if;
 if r.active_export_attempt_id=a.id and r.status='READY' and r.export_revoked_at is null and a.artifact_expires_at>v_now then continue; end if;
 update private.data_export_artifacts set cleanup_attempt_id=token,cleanup_deleted=null,cleanup_lease_until=v_now+interval '120 seconds',download_grant_id=null,download_grant_expires_at=null where id=a.id;
 if r.active_export_attempt_id=a.id and r.status='READY' then update public.data_export_requests set status='EXPIRED',updated_at=v_now where id=r.id; end if;
 return jsonb_build_object('kind','CLAIMED','receiptId',r.id,'accountId',r.account_id,'artifactGeneration',a.id,'cleanupAttemptId',token,'leaseExpiresAt',v_now+interval '120 seconds','bucket','data-export-artifacts','objectPath',a.object_path);
 end loop;
 return jsonb_build_object('kind','NONE');
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_media_upload_service(p_account_id uuid, p_scope text, p_target_id uuid, p_client_request_id uuid, p_input_sha256 text, p_input_bytes integer, p_input_type text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; c public.ai_conversations; refs text[]; avatar_marker text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_account_id is null or p_target_id is null or p_client_request_id is null or p_scope is null or p_scope not in('TASK','AVATAR')
  or p_input_sha256 is null or p_input_sha256!~'^[a-f0-9]{64}$' or p_input_bytes is null or p_input_bytes not between 1 and 10485760
  or p_input_type is null or p_input_type not in('image/jpeg','image/png','image/webp') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('uskoci:media-upload:'||p_account_id::text||':'||p_client_request_id::text,130));
 if exists(select 1 from private.owned_media_assets x where x.account_id=p_account_id and x.client_request_id=p_client_request_id and x.state='CANCELLED') then raise exception 'MEDIA_COMMAND_CANCELLED' using errcode='55000'; end if;
 select * into a from private.owned_media_assets where account_id=p_account_id and client_request_id=p_client_request_id;
 if found then
  if a.scope is distinct from p_scope or coalesce(a.conversation_id,a.profile_id) is distinct from p_target_id or a.input_sha256 is distinct from p_input_sha256
   or a.input_bytes is distinct from p_input_bytes or a.input_type is distinct from p_input_type then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
  return jsonb_build_object('acquired',false,'attemptId',null,'asset',private.media_asset_document(a),'staged',case when a.state='STAGED' then
   jsonb_build_object('path',a.storage_path,'sha256',a.sanitized_sha256,'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome) else null end);
 end if;
 if p_scope='TASK' then
  c:=private.media_assert_task_edit(p_account_id,p_target_id); refs:=private.media_task_refs(c.id);
  if cardinality(refs)+(select count(*) from private.owned_media_assets where conversation_id=c.id and selected and state in('PROCESSING','STAGED'))>=6
   then raise exception 'MEDIA_LIMIT_REACHED' using errcode='22023'; end if;
 else
  perform 1 from public.app_profiles where id=p_target_id and account_id=p_account_id and profile_status in('DRAFT','ACTIVE') for update;
  if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
  if exists(select 1 from private.owned_media_assets where profile_id=p_target_id and selected and state in('PROCESSING','STAGED'))
   then raise exception 'MEDIA_UPLOAD_PENDING' using errcode='55000'; end if;
  select encode(extensions.digest((to_jsonb(p)-ARRAY['worker_dispatch_eligible_since','worker_dispatch_clock_source'])::text,'sha256'),'hex') into avatar_marker from public.app_profiles p where p.id=p_target_id;
 end if;
 insert into private.owned_media_assets(account_id,scope,conversation_id,profile_id,client_request_id,input_sha256,input_bytes,input_type,avatar_source_marker)
 values(p_account_id,p_scope,case when p_scope='TASK' then p_target_id end,case when p_scope='AVATAR' then p_target_id end,p_client_request_id,p_input_sha256,p_input_bytes,p_input_type,avatar_marker) returning * into a;
 return jsonb_build_object('acquired',true,'attemptId',a.attempt_id,'asset',private.media_asset_document(a),'staged',null);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_push_single_target(p_admission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.notification_push_attempts%rowtype; d public.notification_deliveries%rowtype;
 dev public.notification_push_devices%rowtype; why text; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_admission_id is null then raise exception 'INVALID_PUSH_ADMISSION' using errcode='22023'; end if;
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) then return jsonb_build_object('kind','NONE'); end if;
 v_now:=clock_timestamp();
 if (select count(*) from public.notification_push_attempts where lease_until>v_now)>=6
  or (select count(*) from public.notification_push_attempts where last_claimed_at>v_now-interval '1 second')>=60
 then return jsonb_build_object('kind','NONE'); end if;
 select x.* into d from public.notification_deliveries x join public.notification_push_attempts y on y.delivery_id=x.id
  where y.id=p_admission_id and y.single_target_admission is not null for update of x;
 if not found then return jsonb_build_object('kind','NONE'); end if;
 select * into a from public.notification_push_attempts where id=p_admission_id for update;
 -- Never return a previously granted lease, even if no begin/provider call occurred.
 if not found or a.single_target_admission is null or a.single_target_claimed_at is not null
  or a.transport_state<>'PENDING' or a.send_count<>0 or a.lease_id is not null
 then return jsonb_build_object('kind','NONE'); end if;
 v_now:=clock_timestamp();
 why:=private.push_suppression(d);
 if why is null and ((a.single_target_admission->>'expiresAt')::timestamptz<=v_now
  or d.push_started_at is not null or d.event_id::text<>a.single_target_admission->>'eventId'
  or d.recipient_user_id::text<>a.single_target_admission->>'recipientAccountId'
  or d.recipient_role<>a.single_target_admission->>'recipientRole') then why:='SINGLE_TARGET_EXPIRED_OR_CHANGED'; end if;
 select * into dev from public.notification_push_devices where id=a.device_id;
 if why is null and (dev.id is null or not dev.active or dev.user_id<>d.recipient_user_id
  or dev.revision<>a.device_revision or dev.bound_revision is distinct from dev.revision
  or dev.bound_session_id::text is distinct from a.single_target_admission->>'boundSessionId'
  or not private.push_session_valid(dev.user_id,dev.bound_session_id)) then why:='DEVICE_CHANGED'; end if;
 if why is not null then
  update public.notification_push_attempts set single_target_claimed_at=v_now,transport_state='SUPPRESSED',outcome='FATAL',error_code=why,next_attempt_at=null where id=a.id;
  return jsonb_build_object('kind','NONE');
 end if;
 update public.notification_deliveries set push_started_at=v_now,queued_at=v_now,state='QUEUED' where id=d.id;
 update public.notification_push_attempts set single_target_claimed_at=v_now,transport_state='SEND_LEASED',
  lease_id=extensions.gen_random_uuid(),lease_until=least(v_now+interval '90 seconds',(single_target_admission->>'expiresAt')::timestamptz),
  next_attempt_at=null,last_claimed_at=v_now where id=a.id returning * into a;
 return jsonb_build_object('kind','SEND','attemptId',a.id,'leaseId',a.lease_id,'leaseExpiresAt',a.lease_until,'ticketId',null);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_push_single_target_receipt(p_admission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.notification_push_attempts%rowtype; d public.notification_deliveries%rowtype; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_admission_id is null then raise exception 'INVALID_PUSH_ADMISSION' using errcode='22023'; end if;
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) then return jsonb_build_object('kind','NONE'); end if;
 v_now:=clock_timestamp();
 if (select count(*) from public.notification_push_attempts where lease_until>v_now)>=6
  or (select count(*) from public.notification_push_attempts where last_claimed_at>v_now-interval '1 second')>=60
 then return jsonb_build_object('kind','NONE'); end if;
 select x.* into d from public.notification_deliveries x join public.notification_push_attempts y on y.delivery_id=x.id
  where y.id=p_admission_id and y.single_target_admission is not null for update of x;
 if not found then return jsonb_build_object('kind','NONE'); end if;
 select * into a from public.notification_push_attempts where id=p_admission_id for update;
 if not found or a.single_target_admission is null or a.single_target_claimed_at is null then return jsonb_build_object('kind','NONE'); end if;
 v_now:=clock_timestamp();
 -- Expired sends never return to PENDING. This is target-only retirement, not a scan of backlog.
 if a.transport_state in ('SEND_LEASED','SEND_STARTED') and a.lease_until<=v_now then
  update public.notification_push_attempts set transport_state=case when a.transport_state='SEND_STARTED' then 'UNKNOWN' else 'FINAL' end,
   outcome='FATAL',error_code=case when a.transport_state='SEND_STARTED' then 'SEND_OUTCOME_UNKNOWN' else 'ADMISSION_LEASE_EXPIRED' end,
   lease_id=null,lease_until=null,next_attempt_at=null where id=a.id;
  return jsonb_build_object('kind','NONE');
 end if;
 if a.transport_state not in ('TICKET_PENDING','RECEIPT_LEASED') then return jsonb_build_object('kind','NONE'); end if;
 if (a.single_target_admission->>'receiptDeadline')::timestamptz<=v_now or a.ticket_received_at<=v_now-interval '24 hours' then
  update public.notification_push_attempts set transport_state='UNKNOWN',outcome='FATAL',error_code='RECEIPT_UNAVAILABLE',lease_id=null,lease_until=null,next_attempt_at=null where id=a.id;
  return jsonb_build_object('kind','NONE');
 end if;
 if a.transport_state='RECEIPT_LEASED' and a.lease_until>v_now then return jsonb_build_object('kind','NONE'); end if;
 if a.send_count<>1 or a.provider_ticket_id is null or (a.transport_state='TICKET_PENDING' and a.next_attempt_at>v_now)
 then return jsonb_build_object('kind','NONE'); end if;
 update public.notification_push_attempts set transport_state='RECEIPT_LEASED',lease_id=extensions.gen_random_uuid(),
  lease_until=least(v_now+interval '90 seconds',(single_target_admission->>'receiptDeadline')::timestamptz),last_claimed_at=v_now
  where id=a.id returning * into a;
 return jsonb_build_object('kind','RECEIPT','attemptId',a.id,'leaseId',a.lease_id,'leaseExpiresAt',a.lease_until,'ticketId',a.provider_ticket_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_push_transport(p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare d public.notification_deliveries%rowtype; a public.notification_push_attempts%rowtype; v_now timestamptz:=clock_timestamp(); why text; dev record; num integer; paused_recipients uuid[]:=array[]::uuid[];
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_kind is null or p_kind not in ('SEND','RECEIPT') then raise exception 'INVALID_PUSH_ACTION' using errcode='22023'; end if;
 -- Cross-isolate dispatch throttle and SKIP LOCKED delivery ownership. No
 -- in-memory limit is mistaken for a project-wide limiter.
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) then return jsonb_build_object('kind','WAIT','retryAfterMs',100); end if;
 if (select count(*) from public.notification_push_attempts where lease_until>v_now)>=6 then return jsonb_build_object('kind','WAIT','retryAfterMs',250); end if;
 if (select count(*) from public.notification_push_attempts where last_claimed_at>v_now-interval '1 second')>=60 then return jsonb_build_object('kind','WAIT','retryAfterMs',1000); end if;
 -- Only the already rate-bounded last second is examined. Limit any one
 -- recipient to four claims/second across devices; receipts count too and
 -- can only defer, never discard, a later send. The global advisory lock
 -- serializes the check plus lease, including other Edge isolates.
 if p_kind='SEND' then
  select coalesce(array_agg(q.recipient_user_id),array[]::uuid[]) into paused_recipients
  from (select d1.recipient_user_id
    from public.notification_push_attempts a1
    join public.notification_deliveries d1 on d1.id=a1.delivery_id
    where a1.last_claimed_at>v_now-interval '1 second'
    group by d1.recipient_user_id having count(*)>=4) q;
 end if;
 for d in select * from public.notification_deliveries x where x.channel='PUSH'
  and (p_kind<>'SEND' or not(x.recipient_user_id=any(paused_recipients))) and not exists(select 1 from public.notification_push_attempts admitted where admitted.delivery_id=x.id and admitted.single_target_admission is not null) and
  ((p_kind='SEND' and x.push_started_at is null and x.state in ('CREATED','QUEUED','FAILED_RETRYABLE') and not exists(select 1 from public.notification_push_attempts z where z.delivery_id=x.id))
   or exists(select 1 from public.notification_push_attempts z where z.delivery_id=x.id and
    ((p_kind='SEND' and z.transport_state in ('PENDING','RETRYABLE','SEND_LEASED','SEND_STARTED')) or (p_kind='RECEIPT' and z.transport_state in ('TICKET_PENDING','RECEIPT_LEASED')))
    and (z.next_attempt_at<=v_now or z.lease_until<=v_now)))
  -- FIFO ordering: historical priority metadata never changes delivery order.
  order by x.created_at,x.id limit 64 for update skip locked loop
  if d.push_started_at is null and p_kind='SEND' then
   why:=private.push_suppression(d);
   if why is not null then update public.notification_deliveries set state='SUPPRESSED',suppression_reason=why,push_started_at=v_now where id=d.id; continue; end if;
   -- Historical attempts are not reinterpreted or resent by the new transport.
   if exists(select 1 from public.notification_push_attempts where delivery_id=d.id) then continue; end if;
   num:=0;
   for dev in select * from public.notification_push_devices x where x.user_id=d.recipient_user_id and x.active and x.bound_revision=x.revision and private.push_session_valid(x.user_id,x.bound_session_id) and x.platform in ('IOS','ANDROID') order by x.id loop
    num:=num+1;
    insert into public.notification_push_attempts(delivery_id,device_id,attempt_no,outcome,transport_state,device_revision,next_attempt_at)
    values(d.id,dev.id,num,'QUEUED','PENDING',dev.revision,v_now);
   end loop;
   update public.notification_deliveries set push_started_at=v_now,queued_at=v_now,state=case when num=0 then 'SUPPRESSED' else 'QUEUED' end,suppression_reason=case when num=0 then 'NO_ACTIVE_DEVICE' else null end where id=d.id;
  end if;
  -- Losing a worker after begin may have produced a real push. Never resend it.
  update public.notification_push_attempts set transport_state='UNKNOWN',outcome='FATAL',error_code='SEND_OUTCOME_UNKNOWN',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='SEND_STARTED' and lease_until<=v_now;
  update public.notification_push_attempts set transport_state='PENDING',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='SEND_LEASED' and lease_until<=v_now;
  update public.notification_push_attempts set transport_state='TICKET_PENDING',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='RECEIPT_LEASED' and lease_until<=v_now;
  update public.notification_push_attempts set transport_state='UNKNOWN',outcome='FATAL',error_code='RECEIPT_UNAVAILABLE',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='TICKET_PENDING' and ticket_received_at<=v_now-interval '24 hours';
  select * into a from public.notification_push_attempts where delivery_id=d.id and next_attempt_at<=v_now and
   ((p_kind='SEND' and transport_state in ('PENDING','RETRYABLE') and send_count<3) or (p_kind='RECEIPT' and transport_state='TICKET_PENDING')) order by attempt_no limit 1 for update;
  if not found then continue; end if;
  if p_kind='SEND' then
   why:=private.push_suppression(d);
   if why is not null then update public.notification_push_attempts set transport_state='SUPPRESSED',outcome='FATAL',error_code=why where id=a.id; continue; end if;
   select * into dev from public.notification_push_devices x where x.id=a.device_id and x.user_id=d.recipient_user_id and x.active and x.revision=a.device_revision and x.bound_revision=x.revision and private.push_session_valid(x.user_id,x.bound_session_id);
   if not found then update public.notification_push_attempts set transport_state='SUPPRESSED',outcome='FATAL',error_code='DEVICE_CHANGED' where id=a.id; continue; end if;
  end if;
  update public.notification_push_attempts set transport_state=case when p_kind='SEND' then 'SEND_LEASED' else 'RECEIPT_LEASED' end,lease_id=extensions.gen_random_uuid(),lease_until=v_now+interval '90 seconds',next_attempt_at=v_now,last_claimed_at=v_now where id=a.id returning * into a;
  return jsonb_build_object('kind',p_kind,'attemptId',a.id,'leaseId',a.lease_id,'leaseExpiresAt',a.lease_until,'ticketId',a.provider_ticket_id);
 end loop;
 if p_kind='SEND' and cardinality(paused_recipients)>0 then
  return jsonb_build_object('kind','WAIT','retryAfterMs',1000);
 end if;
 return jsonb_build_object('kind','NONE');
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_qa_classification_service(p_account_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.qa_ai_commands;src jsonb;h text;input_hash text;subject text;checked jsonb;
begin
 if p_account_id is null or p_need_id is null or p_client_request_id is null or p_need_revision is null or p_need_revision<1
 or p_type not in('ASK','ANSWER') or p_type is null or (p_type='ASK')<>(p_question_id is null) then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 h:=encode(extensions.digest(convert_to(btrim(coalesce(p_text,'')),'UTF8'),'sha256'),'hex');input_hash:=private.qa_ai_input_hash(p_type,p_need_id,p_need_revision,p_question_id,h);
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('v5-qa:'||p_account_id::text||':'||p_client_request_id::text,0));
 select * into c from private.qa_ai_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if found then
  if c.request_hash<>input_hash then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
  return jsonb_build_object('status',private.qa_ai_status(p_account_id,p_need_id,p_client_request_id),'claim',null);
 end if;
 perform private.qa_ai_assert_actor(p_account_id,p_need_id,p_need_revision,p_question_id,p_type);
 subject:=case when p_type='ASK' then 'QUESTION' else 'ANSWER' end;
 checked:=public.rpc_check_preselection_qa_limits_service(p_account_id,subject,p_need_id,p_need_revision,p_question_id,p_text);
 src:=private.qa_ai_source(p_need_id,p_need_revision,p_question_id);
 if src is null then raise exception 'PRESELECTION_QA_POLICY_NOT_READY' using errcode='55000';end if;
 insert into private.qa_ai_commands(account_id,client_request_id,command_type,need_id,need_revision,question_id,text_sha256,request_hash,content_fingerprint,
  source_hash,policy_bundle_id,policy_hash,state,attempt_id,lease_expires_at)
 values(p_account_id,p_client_request_id,p_type,p_need_id,p_need_revision,p_question_id,h,input_hash,
  private.ru4b_content_fingerprint(subject,p_need_id,p_need_revision,p_question_id,p_text),src->>'sourceHash',(src->>'policyBundleId')::uuid,src->>'policyHash','PROCESSING',gen_random_uuid(),clock_timestamp()+interval '60 seconds') returning * into c;
 return jsonb_build_object('status',private.qa_ai_status(p_account_id,p_need_id,p_client_request_id),'claim',jsonb_build_object('attemptId',c.attempt_id,'leaseExpiresAt',c.lease_expires_at,
  'context',jsonb_build_object('schemaVersion','PRESELECTION_QA_CLASSIFIER_V1','type',p_type,'sourceHash',c.source_hash,'policyHash',c.policy_hash,
   'policy',src->'policy','taskSafetyPolicy',src->'taskSafetyPolicy','publicTask',src->'publicTask','question',src->'question')));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_retention_job(p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if coalesce(auth.role(),'')<>'service_role' then raise exception 'TRUSTED_SERVER_REQUIRED' using errcode='42501';end if;
 return private.claim_retention_job(p_account_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_worker_ai_turn_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; t private.worker_ai_turns; hash text; message_id uuid;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 if p_client_request_id is null or p_text is null or length(btrim(p_text)) not between 1 and 4000
 then raise exception 'WORKER_AI_INPUT_INVALID' using errcode='22023'; end if;
 hash:=encode(extensions.digest(p_text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||p_account_id::text||p_client_request_id::text,0));
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=p_account_id for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into t from private.worker_ai_turns where account_id=p_account_id and client_request_id=p_client_request_id;
 if found then
  if t.conversation_id<>p_conversation_id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
  if t.cancelled_at is not null then return jsonb_build_object('acquired',false,'turn',private.worker_ai_turn_document(t.turn_id));end if;
  if t.body_hash<>hash then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('acquired',false,'turn',private.worker_ai_turn_document(t.turn_id));
 end if;
 -- AI-7 (owner, 06.12.2026): one refused request does not lock JA MOGU. The refused turn kept the candidate; the next message is
 -- screened again from CLARIFY. REVIEW still waits.
 if s.safety='BLOCK' then
  update private.worker_ai_sessions set safety='CLARIFY' where conversation_id=p_conversation_id and account_id=p_account_id;
  s.safety:='CLARIFY';
 end if;
 perform public.rpc_read_worker_ai_context_service(p_account_id,p_conversation_id);
 perform 1 from public.ai_conversations where id=p_conversation_id for update;
 if exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING')
 then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if (select count(*) from private.worker_ai_turns where account_id=p_account_id and created_at>clock_timestamp()-interval '1 minute')>=6
 then raise exception 'WORKER_AI_RATE_LIMITED' using errcode='55000'; end if;
 insert into private.worker_ai_turns(account_id,conversation_id,client_request_id,body_hash,source_revision,state,lease_expires_at)
 values(p_account_id,p_conversation_id,p_client_request_id,hash,s.revision,'PROCESSING',clock_timestamp()+interval '60 seconds') returning * into t;
 insert into public.ai_messages(account_id,conversation_id,role,body) values(p_account_id,p_conversation_id,'USER',p_text) returning id into message_id;
 update private.worker_ai_turns set user_message_id=message_id where turn_id=t.turn_id;
 return jsonb_build_object('acquired',true,'turn',private.worker_ai_turn_document(t.turn_id));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_clear_my_agreement_period(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode = '28000'; END IF;
  PERFORM private.closure_assert_open(v_uid, NULL);
  DELETE FROM private.agreement_personal_periods WHERE agreement_id = p_agreement_id AND account_id = v_uid;
  RETURN jsonb_build_object('authoritative', true, 'agreementId', p_agreement_id, 'cleared', true);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_clear_profile_avatar(p_profile_id uuid, p_expected_avatar_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into p from public.app_profiles where id=p_profile_id and account_id=auth.uid() and profile_status in('DRAFT','ACTIVE') for update;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if p.avatar_path is not null then
  if p.avatar_path is distinct from p_expected_avatar_path then raise exception 'MEDIA_VERSION_CONFLICT' using errcode='PT409'; end if;
  update public.app_profiles set avatar_path=null where id=p.id;
 end if;
 return public.rpc_read_profile_avatar(p.id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_close_remaining_search(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_request_id text := btrim(coalesce(p_client_request_id,''));
  v_reason text := left(btrim(coalesce(p_reason,'')),500);
  v_request_hash text;
  v_existing private.remaining_search_close_commands%rowtype;
  v_need public.needs%rowtype;
  v_selected_slots integer := 0;
  v_remaining integer := 0;
  v_affected integer := 0;
  v_result jsonb;
begin
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null or p_expected_revision is null or p_expected_revision < 1 then
    raise exception 'NEED_ID_REVISION_REQUIRED' using errcode='22023';
  end if;
  if char_length(v_request_id) not between 8 and 200 then
    raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';
  end if;

  v_request_hash := encode(
    extensions.digest(
      convert_to(jsonb_build_object(
        'needId',p_need_id,
        'expectedRevision',p_expected_revision,
        'reason',v_reason
      )::text,'UTF8'),
      'sha256'
    ),
    'hex'
  );

  perform pg_advisory_xact_lock(hashtextextended(v_actor::text || E'\n' || v_request_id, 4410));

  select * into v_existing
    from private.remaining_search_close_commands c
   where c.requester_account_id = v_actor
     and c.client_request_id = v_request_id
   for update;
  if found then
    if v_existing.request_hash <> v_request_hash then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
    end if;
    return v_existing.result || jsonb_build_object('idempotentReplay',true);
  end if;

  select * into v_need
    from public.needs n
   where n.id = p_need_id
   for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  if v_need.requester_account_id <> v_actor then raise exception 'NEED_NOT_OWNED' using errcode='42501'; end if;
  if v_need.revision <> p_expected_revision then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;

  if v_need.remaining_search_closed_at is not null then
    return jsonb_build_object(
      'needId',v_need.id,
      'revision',v_need.revision,
      'requiredSlots',v_need.required_slots,
      'remainingSearchClosed',true,
      'closedAt',v_need.remaining_search_closed_at,
      'idempotentReplay',true,
      'authoritative',true
    );
  end if;

  if not exists (select 1 from public.agreements a where a.need_id = v_need.id) then
    raise exception 'REMAINING_SEARCH_CLOSE_REQUIRES_DOGOVOR' using errcode='P0001';
  end if;

  if v_need.status not in ('PUBLISHED','SELECTION','ACTIVE') then
    raise exception 'NEED_REMAINING_SEARCH_NOT_OPEN' using errcode='P0001';
  end if;

  select coalesce(sum(s.covered_slots),0)::integer
    into v_selected_slots
    from public.need_selections s
   where s.need_id = v_need.id
     and s.status = 'SELECTED';

  v_remaining := greatest(v_need.required_slots - v_selected_slots,0);
  if v_selected_slots < 1 then
    raise exception 'REMAINING_SEARCH_CLOSE_REQUIRES_SELECTED_CAPACITY' using errcode='P0001';
  end if;
  if v_remaining < 1 then
    raise exception 'NO_REMAINING_SEARCH' using errcode='P0001';
  end if;

  perform set_config('uskoci.need_lifecycle','CLOSE_REMAINING_SEARCH',true);
  update public.needs
     set remaining_search_closed_at = statement_timestamp(),
         remaining_search_closed_by_account_id = v_actor,
         remaining_search_close_reason = nullif(v_reason,''),
         updated_at = statement_timestamp()
   where id = v_need.id;
  perform set_config('uskoci.need_lifecycle','',true);

  update public.dispatch_rounds
     set status = 'STOPPED', stop_reason = 'REMAINING_SEARCH_CLOSED'
   where need_id = v_need.id
     and status in ('PLANNED','SENT');

  update public.opportunity_deliveries
     set status = 'EXPIRED'
   where need_id = v_need.id
     and status in ('READY','SEEN');

  delete from private.dispatch_schedule where need_id = v_need.id;

  -- PKG-029a (deep read 12.9): every applicant whose application closes here is told, as rpc_cancel_need does.
  with closed as (
    update public.marketplace_responses
       set status = 'EXPIRED'
     where need_id = v_need.id
       and status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE','STALE_REVIEW_REQUIRED')
     returning worker_account_id
  )
  select count(*)::integer into v_affected
    from closed c
    cross join lateral (select private.emit_event(c.worker_account_id, 'WORKER', 'NEED_CANCELLED', 'NEED', v_need.id,
      v_need.revision, 'Potraga je zatvorena',
      'Onaj ko je objavio zadatak zatvorio je potragu. Tvoja prijava više nije aktivna.',
      'search-closed:' || v_need.id::text || ':' || v_need.revision::text || ':worker:' || c.worker_account_id::text,
      'NORMAL', jsonb_build_object('reason', 'REMAINING_SEARCH_CLOSED'), null)) e;

  perform private.audit_marketplace(
    v_actor,
    'REMAINING_SEARCH_CLOSED',
    'NEED',
    v_need.id,
    v_need.revision,
    jsonb_build_object(
      'requiredSlots',v_need.required_slots,
      'selectedSlots',v_selected_slots,
      'closedRemainingSlots',v_remaining,
      'affectedResponses',v_affected,
      'reasonProvided',v_reason<>''
    )
  );

  select * into v_need from public.needs where id = v_need.id;

  v_result := jsonb_build_object(
    'needId',v_need.id,
    'revision',v_need.revision,
    'status',v_need.status,
    'requiredSlots',v_need.required_slots,
    'selectedSlots',v_selected_slots,
    'closedRemainingSlots',v_remaining,
    'affectedResponses',v_affected,
    'remainingSearchClosed',true,
    'closedAt',v_need.remaining_search_closed_at,
    'idempotentReplay',false,
    'authoritative',true
  );

  insert into private.remaining_search_close_commands(
    requester_account_id,client_request_id,request_hash,need_id,need_revision,result
  ) values (
    v_actor,v_request_id,v_request_hash,v_need.id,v_need.revision,v_result
  );

  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_closure_api_guard()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();path text:=coalesce(current_setting('request.path',true),'');sid text;begin
 -- WI-11: one session-aware admission for every PostgREST request of a signed-in person. A token whose Auth session
 -- was ended (sign-out, revoked refresh, banned or deleted user) stops at once instead of living until it expires.
 -- The closure status read stays reachable: finalising a closure deliberately ends every session first.
 if auth.role()='authenticated' and path<>'/rpc/rpc_read_account_closure_execution' then
  sid:=auth.jwt()->>'session_id';
  if u is null or sid is null or sid !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     or not private.push_session_valid(u,sid::uuid) then
   raise exception 'SESSION_NOT_ACTIVE' using errcode='28000';
  end if;
 end if;
 if auth.role()='authenticated' and private.closure_account_restricted(u) then
  if path in('/rpc/rpc_read_account_closure_execution','/rpc/rpc_start_account_closure_execution') then return;end if;
  if path in('/rpc/rpc_support_capabilities_v5','/rpc/rpc_support_inbox_v5','/rpc/rpc_support_detail_v5',
   '/rpc/rpc_support_find_context_v5','/rpc/rpc_support_mark_read_v5','/rpc/rpc_support_read_command_v5',
   '/rpc/rpc_support_cancel_command_v5','/rpc/rpc_support_submit_v5') then
   perform private.support_auth_v5(u);return;
  end if;
  raise exception 'ACCOUNT_CLOSING' using errcode='42501';
 end if;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_account_closure_action_service(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid, p_evidence text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;a private.closure_actions_v5;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform pg_advisory_xact_lock(private.closure_account_key(p_account_id));
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 select * into a from private.closure_actions_v5 where id=p_action_id and generation=p_generation and account_id=p_account_id;
 if e.account_id is null or a.id is null or p_attempt_id is null or a.attempt_id is distinct from p_attempt_id or a.state='PENDING' then raise exception 'CLOSURE_ATTEMPT_STALE' using errcode='PT409';end if;
 if a.kind='RELATIONAL_REDACT' then raise exception 'CLOSURE_EVIDENCE_INVALID' using errcode='22023';end if;
 if p_evidence is distinct from (case a.kind when 'STORAGE_DELETE' then 'STORAGE_OBJECT_ABSENT' else 'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED' end) then raise exception 'CLOSURE_EVIDENCE_INVALID' using errcode='22023';end if;
 if a.kind='STORAGE_DELETE' and exists(select 1 from storage.objects where bucket_id=a.bucket and name=a.object_path) then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
 if a.kind='AUTH_IDENTITY_ERASE' and (not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null and coalesce(encrypted_password,'')='' and coalesce(raw_user_meta_data,'{}')='{}' and coalesce(raw_app_meta_data,'{}')='{}' and coalesce(confirmation_token,'')='' and coalesce(recovery_token,'')='' and coalesce(email_change_token_current,'')='' and coalesce(email_change_token_new,'')='' and coalesce(phone_change_token,'')='')
 or exists(select 1 from auth.sessions where user_id=p_account_id)
 or exists(select 1 from auth.mfa_factors where user_id=p_account_id)
 or exists(select 1 from auth.refresh_tokens where user_id=p_account_id::text and revoked is distinct from true)
 or exists(select 1 from auth.one_time_tokens where user_id=p_account_id)
 or exists(select 1 from auth.webauthn_credentials where user_id=p_account_id)
 or exists(select 1 from auth.identities where user_id=p_account_id and identity_data is distinct from '{}'::jsonb)) then raise exception 'CLOSURE_AUTH_NOT_CLOSED' using errcode='55000';end if;
 if a.state<>'VERIFIED' then update private.closure_actions_v5 set state='VERIFIED',verified_at=clock_timestamp(),evidence=p_evidence where id=a.id returning * into a;end if;
 return private.closure_action_document_v5(a,e)||jsonb_build_object('evidence',a.evidence);
end $function$;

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
end $function$;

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
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_data_export(p_receipt_id uuid, p_attempt_id uuid, p_byte_length bigint, p_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=p_attempt_id and receipt_id=r.id for update;
 if not found or r.active_export_attempt_id is distinct from a.id or r.export_revoked_at is not null or a.deleted_at is not null or a.artifact_expires_at<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 if p_byte_length is distinct from a.byte_length or p_sha256 is distinct from a.sha256 then raise exception 'EXPORT_ARTIFACT_MISMATCH' using errcode='22023'; end if;
 b:=private.data_export_policy_binding();if b is null or b->>'sha256'<>a.policy_sha256 then raise exception 'EXPORT_POLICY_CHANGED' using errcode='PT409'; end if;
 if r.status='READY' and a.verified_at is not null then return jsonb_build_object('receiptId',r.id,'status','READY','artifactGeneration',a.id,'idempotentReplay',true); end if;
 if r.status<>'PROCESSING' or a.lease_until<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 update private.data_export_artifacts set verified_at=v_now where id=a.id;
 update public.data_export_requests set status='READY',completed_at=v_now,failure_code=null,updated_at=v_now where id=r.id;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_READY','SYSTEM',r.id,null,jsonb_build_object('attempt',a.attempt_number,'byteLength',a.byte_length));
 return jsonb_build_object('receiptId',r.id,'status','READY','artifactGeneration',a.id,'idempotentReplay',false);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_data_export_cleanup(p_receipt_id uuid, p_artifact_generation uuid, p_cleanup_attempt_id uuid, p_deleted boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_deleted is null then raise exception 'EXPORT_CLEANUP_RESULT_INVALID' using errcode='22023'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=p_artifact_generation and receipt_id=r.id for update;
 if not found or a.cleanup_attempt_id is distinct from p_cleanup_attempt_id or p_cleanup_attempt_id is null then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 if a.cleanup_lease_until is null and a.cleanup_deleted is not distinct from p_deleted then return jsonb_build_object('receiptId',r.id,'artifactGeneration',a.id,'deleted',p_deleted); end if;
 if a.cleanup_lease_until is null or a.cleanup_lease_until<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 -- Sixty seconds is technical reconciliation cadence, not approved metadata retention.
 -- Keep each exact retired path eligible after an absence observation for late commits.
 update private.data_export_artifacts set deleted_at=case when p_deleted then v_now else deleted_at end,cleanup_lease_until=null,cleanup_deleted=p_deleted,
 cleanup_next_at=v_now+interval '60 seconds',
 snapshot_text=case when snapshot_expires_at<=v_now then null else snapshot_text end where id=a.id;
 perform private.audit_marketplace(r.account_id,case when p_deleted then 'DATA_EXPORT_ARTIFACT_DELETED' else 'DATA_EXPORT_CLEANUP_RETRY' end,'SYSTEM',r.id,null,'{}'::jsonb);
 return jsonb_build_object('receiptId',r.id,'artifactGeneration',a.id,'deleted',p_deleted);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_media_upload_service(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; c public.ai_conversations; refs text[];
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 -- Match conversation -> asset ordering with removal and final review.
 if a.scope='TASK' then select * into c from public.ai_conversations where id=a.conversation_id and account_id=p_account_id for update;
 else perform 1 from public.app_profiles where id=a.profile_id and account_id=p_account_id for update; end if;
 select * into a from private.owned_media_assets where id=p_asset_id for update;
 if a.state not in('STAGED','READY') or a.sanitized_sha256 is distinct from p_storage_sha256 or a.dispatch_state<>'SETTLED' or a.dispatch_outcome<>'STORED'
 then raise exception 'MEDIA_STORAGE_UNCONFIRMED' using errcode='PT409'; end if;
 if a.state='READY' then return private.media_asset_document(a); end if;
 update private.owned_media_assets set state='READY',selected=case when scope='TASK' and (c.id is null or c.status<>'OPEN') then false else selected end where id=a.id returning * into a;
 if a.scope='TASK' and a.selected then
  refs:=private.media_task_refs(c.id);
  if not(a.storage_path=any(refs)) then refs:=array_append(refs,a.storage_path); end if;
  perform private.media_write_task_refs(c,refs);
 end if;
 return private.media_asset_document(a);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_push_transport(p_attempt_id uuid, p_lease_id uuid, p_result text, p_ticket_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.notification_push_attempts%rowtype; d public.notification_deliveries%rowtype; token text; receipt boolean; v_now timestamptz:=clock_timestamp(); next_state text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_result is null or p_result not in ('TICKET','PROVIDER_ACCEPTED','DEVICE_NOT_REGISTERED','RETRYABLE','RECEIPT_RATE_EXCEEDED','FATAL','UNKNOWN','RECEIPT_PENDING') or
  (p_result='TICKET' and (p_ticket_id is null or p_ticket_id!~'^[A-Za-z0-9_-]{1,200}$')) or (p_result<>'TICKET' and p_ticket_id is not null) then raise exception 'INVALID_PUSH_RESULT' using errcode='22023'; end if;
 select x.expo_push_token into token from public.notification_push_devices x join public.notification_push_attempts y on y.device_id=x.id where y.id=p_attempt_id;
 if token is not null then perform pg_advisory_xact_lock(hashtextextended('uskoci:push-token:'||token,0)); end if;
 select x.* into d from public.notification_deliveries x join public.notification_push_attempts y on y.delivery_id=x.id where y.id=p_attempt_id for update of x;
 select * into a from public.notification_push_attempts where id=p_attempt_id for update;
 if not found or a.lease_id is distinct from p_lease_id or a.lease_until<=clock_timestamp() or a.transport_state not in ('SEND_STARTED','RECEIPT_LEASED') then raise exception 'PUSH_LEASE_STALE' using errcode='PT409'; end if;
 receipt:=a.transport_state='RECEIPT_LEASED';
 if (receipt and (p_result='TICKET' or a.provider_ticket_id is null)) or (not receipt and p_result in ('PROVIDER_ACCEPTED','RECEIPT_PENDING','RECEIPT_RATE_EXCEEDED'))
 or (p_result='TICKET' and p_ticket_id=any(a.rejected_ticket_ids)) then raise exception 'INVALID_PUSH_RESULT' using errcode='22023'; end if;
 -- A documented receipt MessageRateExceeded is a known rejection of this
 -- message, unlike HTTP429 while merely looking up a receipt. Only the former
 -- permits a new send, with current-device/consent revalidation and max3 sends.
 next_state:=case p_result when 'TICKET' then 'TICKET_PENDING' when 'PROVIDER_ACCEPTED' then 'PROVIDER_ACCEPTED' when 'DEVICE_NOT_REGISTERED' then 'FINAL' when 'UNKNOWN' then 'UNKNOWN' when 'RECEIPT_PENDING' then 'TICKET_PENDING' when 'RECEIPT_RATE_EXCEEDED' then case when a.send_count<3 then 'RETRYABLE' else 'FINAL' end when 'RETRYABLE' then case when receipt then 'TICKET_PENDING' when a.send_count<3 then 'RETRYABLE' else 'FINAL' end else 'FINAL' end;
 -- A one-shot admission never regains send permission, including known provider throttles.
 if a.single_target_admission is not null and next_state='RETRYABLE' then next_state:='FINAL'; end if;
 update public.notification_push_attempts set transport_state=next_state,
  outcome=case when next_state='PROVIDER_ACCEPTED' then 'OK' when next_state='RETRYABLE' then 'RETRYABLE' when next_state in ('TICKET_PENDING') then 'QUEUED' else 'FATAL' end,
  error_code=case when p_result in ('TICKET','PROVIDER_ACCEPTED') then null else p_result end,
  rejected_ticket_ids=case when p_result='RECEIPT_RATE_EXCEEDED' and next_state='RETRYABLE' then array_append(rejected_ticket_ids,provider_ticket_id) else rejected_ticket_ids end,
  provider_ticket_id=case when p_result='TICKET' then p_ticket_id when p_result='RECEIPT_RATE_EXCEEDED' and next_state='RETRYABLE' then null else provider_ticket_id end,
  ticket_received_at=case when p_result='TICKET' then v_now when p_result='RECEIPT_RATE_EXCEEDED' and next_state='RETRYABLE' then null else ticket_received_at end,
  receipt_checked_at=case when receipt then v_now else receipt_checked_at end,
  next_attempt_at=case when next_state='TICKET_PENDING' then v_now+interval '15 minutes' when next_state='RETRYABLE' then v_now+make_interval(secs=>power(2,a.send_count)::integer*30) else null end,
  lease_id=null,lease_until=null where id=a.id;
 if p_result='DEVICE_NOT_REGISTERED' then
  -- Token rebind / revoke / re-registration changes revision. An old provider
  -- result must never disable a different user's or a newer registration.
  update public.notification_push_devices set active=false,revision=revision+1,bound_session_id=null,bound_revision=null
  where id=a.device_id and user_id=d.recipient_user_id and revision=a.device_revision and active;
 end if;
 if p_result='TICKET' and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE') then update public.notification_deliveries set state='SENT',sent_at=coalesce(sent_at,v_now) where id=d.id; end if;
 -- DELIVERED and delivered_at are deliberately never written by this adapter.
 return jsonb_build_object('attemptId',a.id,'state',next_state);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_qa_classification_service(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.qa_ai_commands;src jsonb;doc jsonb;rule jsonb;item jsonb;rules text[];reasons text[];outcome_value text;materiality_value text;
 policy_id uuid;materiality_id uuid;output_digest text;source_provenance jsonb;
begin
 if p_account_id is null or p_need_id is null or p_client_request_id is null or p_attempt_id is null then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_assert_open(p_account_id);perform pg_advisory_xact_lock(hashtextextended('v5-qa:'||p_account_id::text||':'||p_client_request_id::text,0));
 select * into c from private.qa_ai_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or c.need_id<>p_need_id or c.attempt_id is distinct from p_attempt_id then raise exception 'QA_CLASSIFICATION_NOT_FOUND' using errcode='42501';end if;
 if jsonb_typeof(p_output) is distinct from 'object' or p_output-ARRAY['outcome','materiality','ruleIds','safeReasonCodes']<>'{}'::jsonb
 or not(p_output ?& ARRAY['outcome','materiality','ruleIds','safeReasonCodes']) then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 output_digest:=encode(extensions.digest(convert_to(p_output::text,'UTF8'),'sha256'),'hex');
 if c.state<>'PROCESSING' then
  if c.output_hash is not null and c.output_hash<>output_digest then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
  return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);end if;
 if not c.provider_dispatched then raise exception 'QA_CLASSIFICATION_NOT_DISPATCHED' using errcode='42501';end if;
 perform private.qa_ai_assert_actor(c.account_id,c.need_id,c.need_revision,c.question_id,c.command_type);
 src:=private.qa_ai_source(c.need_id,c.need_revision,c.question_id);
 if c.lease_expires_at<=clock_timestamp() or src->>'sourceHash' is distinct from c.source_hash then
  update private.qa_ai_commands set state='STALE',output_hash=output_digest,updated_at=clock_timestamp() where id=c.id;
  return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);end if;
 doc:=src->'policy';outcome_value:=p_output->>'outcome';materiality_value:=p_output->>'materiality';
 if outcome_value is null or outcome_value not in('ALLOW','CLARIFY','REVIEW','BLOCK')
 or(c.command_type='ASK' and p_output->'materiality'<>'null'::jsonb)
 or(c.command_type='ANSWER' and(materiality_value is null and outcome_value<>'REVIEW' or materiality_value is not null and materiality_value not in('NON_MATERIAL','MATERIAL')))
 or jsonb_typeof(p_output->'ruleIds') is distinct from 'array' or jsonb_array_length(p_output->'ruleIds') not between 1 and 64
 or jsonb_typeof(p_output->'safeReasonCodes') is distinct from 'array' or jsonb_array_length(p_output->'safeReasonCodes')>64
 then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 select array_agg(value order by value) into rules from jsonb_array_elements_text(p_output->'ruleIds');
 select coalesce(array_agg(value order by value),'{}'::text[]) into reasons from jsonb_array_elements_text(p_output->'safeReasonCodes');
 if cardinality(rules)<>(select count(distinct x) from unnest(rules)x) or cardinality(reasons)<>(select count(distinct x) from unnest(reasons)x)
 then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 for item in select value from jsonb_array_elements(p_output->'ruleIds') loop
  if jsonb_typeof(item)<>'string' then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
  select value into rule from jsonb_array_elements(doc->'rules') where value->>'ruleId'=item#>>'{}';
  if rule is null or not(rule->'outcomes' ? outcome_value) then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 end loop;
 for item in select value from jsonb_array_elements(p_output->'safeReasonCodes') loop
  if jsonb_typeof(item)<>'string' or not exists(select 1 from jsonb_array_elements(doc->'rules') r where r->>'ruleId'=any(rules) and r->'safeReasonCodes' ? (item#>>'{}'))
  then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 end loop;
 if materiality_value='MATERIAL' and outcome_value='ALLOW' then raise exception 'QA_CLASSIFICATION_INVALID' using errcode='22023';end if;
 source_provenance:=jsonb_build_object('classificationId',c.id,'sourceHash',c.source_hash,'policyHash',c.policy_hash,'provider','GEMINI','model','gemini-3.8-flash');
 policy_id:=private.rpc_ru4b_record_policy_decision_service(case when c.command_type='ASK' then 'QUESTION' else 'ANSWER' end,
  c.need_id,c.need_revision,c.question_id,c.content_fingerprint,c.policy_bundle_id,outcome_value,reasons,'GEMINI_QA_V5',source_provenance);
 if c.command_type='ANSWER' and materiality_value is not null then materiality_id:=private.rpc_ru4b_record_materiality_decision_service(c.question_id,c.need_id,c.need_revision,c.content_fingerprint,materiality_value,'GEMINI_QA_V5',source_provenance);end if;
 update private.qa_ai_commands set state=case when outcome_value='ALLOW' and(c.command_type='ASK' or materiality_value='NON_MATERIAL') then 'READY' else 'REJECTED' end,
  outcome=outcome_value,materiality=materiality_value,rule_ids=rules,safe_reason_codes=reasons,policy_decision_id=policy_id,materiality_decision_id=materiality_id,output_hash=output_digest,updated_at=clock_timestamp() where id=c.id;
 return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_worker_ai_turn_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; t private.worker_ai_turns; hash text; next_candidate jsonb; v_context jsonb; v_body text; v_draft jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||p_account_id::text||p_client_request_id::text,0));
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=p_account_id for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and account_id=p_account_id and purpose='PROFILE' for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 select * into t from private.worker_ai_turns where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or t.conversation_id is distinct from p_conversation_id or t.attempt_id is distinct from p_attempt_id then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 if t.cancelled_at is not null then return private.worker_ai_turn_document(t.turn_id);end if;
 hash:=encode(extensions.digest(p_output::text,'sha256'),'hex');
 if t.state='SUCCEEDED' then
  if t.completion_hash is distinct from hash then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
  return private.worker_ai_turn_document(t.turn_id);
 end if;
 if t.state<>'PROCESSING' or not t.provider_dispatched or t.cancelled_at is not null or t.lease_expires_at<clock_timestamp() or t.source_revision<>s.revision
 then raise exception 'WORKER_AI_TURN_STALE' using errcode='PT409'; end if;
 v_context:=public.rpc_read_worker_ai_context_service(p_account_id,p_conversation_id);
 if jsonb_typeof(p_output) is distinct from 'object' or p_output-array['assistantMessage','safety','patch','providerCapacityChanges']<>'{}'::jsonb
  or not(p_output?&array['assistantMessage','safety','patch'])
  or jsonb_typeof(p_output->'assistantMessage') is distinct from 'string'
  or length(btrim(p_output->>'assistantMessage')) not between 1 and 1200
  or coalesce(p_output->>'safety','') not in ('ALLOW','CLARIFY','REVIEW','BLOCK')
 then raise exception 'WORKER_AI_OUTPUT_INVALID' using errcode='22023'; end if;
 next_candidate:=private.worker_ai_patch(s.candidate,p_output->'patch',s.profile_id,s.account_id,false);
 if p_output->>'safety' in ('BLOCK','REVIEW') then next_candidate:=s.candidate; end if;
 select body into v_body from public.ai_messages where id=t.user_message_id and account_id=p_account_id and conversation_id=p_conversation_id and role='USER';
 if p_output->>'safety' in ('ALLOW','CLARIFY') then
  v_draft:=private.worker_provider_capacity_draft_next_v1(s.provider_capacity_draft,next_candidate->'skills',v_context->'providerCapacityContext',coalesce(p_output->'providerCapacityChanges','[]'::jsonb),v_body);
 else v_draft:=s.provider_capacity_draft; end if;
 update private.worker_ai_sessions set candidate=next_candidate,provider_capacity_draft=v_draft,revision=revision+1,safety=p_output->>'safety' where conversation_id=p_conversation_id;
 insert into public.ai_messages(account_id,conversation_id,role,body,safety)
 values(p_account_id,p_conversation_id,'ASSISTANT',p_output->>'assistantMessage',p_output->>'safety');
 update private.worker_ai_turns set state='SUCCEEDED',completion_hash=hash where turn_id=t.turn_id;
 return private.worker_ai_turn_document(t.turn_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_worker_ai_turn_with_first_plan_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb, p_taxonomy_plan jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE completed jsonb;plan jsonb;was_completed boolean;
BEGIN
 was_completed:=private.taxonomy_first_plan_lock_v1(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id,'WORKER_CAPABILITY');
 completed:=public.rpc_complete_worker_ai_turn_service(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id,p_output);
 plan:=private.taxonomy_first_plan_complete_receipt_v1(p_account_id,p_conversation_id,p_client_request_id,
  p_attempt_id,'WORKER_CAPABILITY',p_output->>'safety',completed,p_taxonomy_plan,
  private.taxonomy_first_plan_input_digest_v1('rpc_complete_worker_ai_turn_with_first_plan_service',
   jsonb_build_object('p_output',p_output,'p_taxonomy_plan',p_taxonomy_plan)),was_completed);
 RETURN jsonb_build_object('completion',completed,'firstPlan',plan);
END; $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_worker_profile(p_profile_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 BEGIN PERFORM private.complete_worker_profile_v1(p_profile_id,NULL,NULL); END; $function$;

CREATE OR REPLACE FUNCTION public.rpc_confirm_completion(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid:=auth.uid();
  v_need_id uuid;
  n public.needs%rowtype;
  a public.agreements%rowtype;
  x public.agreement_execution%rowtype;
  v_completed_at timestamptz;
  need_completed boolean;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;

  select ag.need_id into v_need_id from public.agreements ag where ag.id=p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;

  select * into n from public.needs nd where nd.id=v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;

  select * into a from public.agreements ag where ag.id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  if a.need_id<>n.id then raise exception 'AGREEMENT_NEED_MISMATCH' using errcode='P0001'; end if;
  if a.requester_account_id<>uid then
    raise exception 'ONLY_REQUESTER_CAN_CONFIRM_COMPLETION' using errcode='42501';
  end if;

  select * into x from public.agreement_execution ex where ex.agreement_id=a.id for update;
  if not found then raise exception 'EXECUTION_NOT_FOUND' using errcode='P0002'; end if;
  if x.agreement_version<>a.current_version then
    raise exception 'EXECUTION_VERSION_MISMATCH' using errcode='P0001';
  end if;

  if a.status='COMPLETED' and x.state='COMPLETED' then
    return jsonb_build_object(
      'agreementId',a.id,'state','COMPLETED',
      'completedAt',x.completed_at,
      'idempotentReplay',true,'authoritative',true
    );
  end if;

  if a.status='CANCELLED' or x.state='CANCELLED' then
    raise exception 'AGREEMENT_CANCELLED' using errcode='P0001';
  end if;

  if a.status<>'CONFIRMED'
     or x.state not in ('CONFIRMED','AWAITING_REQUESTER') then
    raise exception 'COMPLETION_NOT_CONFIRMABLE'
      using errcode='P0001',
            detail=jsonb_build_object('agreementStatus',a.status,'executionState',x.state)::text;
  end if;

  if exists(select 1 from public.agreement_change_proposals where agreement_id=a.id and status='PENDING') then
    raise exception 'AGREEMENT_CHANGE_PENDING' using errcode='P0001';
  end if;

  v_completed_at:=statement_timestamp();

  update public.agreement_execution ex
     set state='COMPLETED',
         completed_at=coalesce(ex.completed_at,v_completed_at),
         requester_deadline_at=null,
         updated_at=statement_timestamp()
   where ex.agreement_id=a.id
  returning ex.* into x;

  update public.agreements ag
     set status='COMPLETED',updated_at=statement_timestamp()
   where ag.id=a.id;

  need_completed:=private.sync_need_completion(n.id);

  perform private.emit_event(
    a.worker_account_id,'WORKER','EXECUTION_STATE_CHANGED',
    'AGREEMENT',a.id,a.current_version,
    'Dogovor je završen',
    'Naručilac je potvrdio završetak.',
    'completed:worker:'||a.id::text||':'||a.current_version::text,
    'NORMAL',
    jsonb_build_object('completedAt',x.completed_at),
    null
  );

  return jsonb_build_object(
    'agreementId',a.id,
    'state','COMPLETED',
    'completedAt',x.completed_at,
    'needCompleted',need_completed,
    'problemWasPreviouslyReported',x.problem_opened_at is not null,
    'idempotentReplay',false,
    'authoritative',true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_confirm_completion(p_agreement_id uuid, p_expected_terms_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  return public.rpc_confirm_completion(p_agreement_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_confirm_data_export_download(p_receipt_id uuid, p_download_grant_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select auth.uid() is not null and p_receipt_id is not null and p_download_grant_id is not null and exists(
  select 1 from public.data_export_requests r join private.data_export_artifacts a on a.id=r.active_export_attempt_id and a.account_id=r.account_id
  where r.id=p_receipt_id and r.account_id=auth.uid() and a.download_grant_id=p_download_grant_id
   and a.download_grant_expires_at>clock_timestamp() and a.artifact_expires_at>clock_timestamp()
   and a.verified_at is not null and a.deleted_at is null)
$function$;

CREATE OR REPLACE FUNCTION public.rpc_confirm_need_edit(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_material jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_request_id text := btrim(coalesce(p_client_request_id, ''));
  v_request_hash text;
  v_existing private.need_edit_commands%rowtype;
  v_need public.needs%rowtype;
  v_before jsonb;
  v_after jsonb;
  v_event_id uuid;
  v_result jsonb;
  v_private jsonb;
begin
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null or p_expected_revision is null or p_expected_revision < 1 then
    raise exception 'NEED_ID_REVISION_REQUIRED' using errcode='22023';
  end if;
  if char_length(v_request_id) not between 8 and 200 then
    raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';
  end if;
  if p_material is null or jsonb_typeof(p_material) <> 'object' then
    raise exception 'MATERIAL_OBJECT_REQUIRED' using errcode='22023';
  end if;

  if (p_material - array[
    'title','description','category','requiredSlots','mode','requesterPriceRsd',
    'requiredSkills','requiredTools','requiredVehicles','requiredLicenses',
    'minimumExperienceYears','verifiedIdentityRequired','scheduleKind','startsAt','endsAt',
    'executionLocationMode','approximateLat','approximateLng','approximateCity','approximateArea',
    'publicPhotoPaths','privateLocation'
  ]) <> '{}'::jsonb then
    raise exception 'UNSUPPORTED_MATERIAL_FIELD' using errcode='22023';
  end if;

  if not (p_material ?& array[
    'title','description','category','requiredSlots','mode','requesterPriceRsd',
    'requiredSkills','requiredTools','requiredVehicles','requiredLicenses',
    'minimumExperienceYears','verifiedIdentityRequired','scheduleKind','startsAt','endsAt',
    'executionLocationMode','approximateLat','approximateLng','approximateCity','approximateArea',
    'publicPhotoPaths','privateLocation'
  ]) then
    raise exception 'FULL_MATERIAL_SNAPSHOT_REQUIRED' using errcode='22023';
  end if;

  if jsonb_typeof(p_material->'requiredSkills') <> 'array'
     or jsonb_typeof(p_material->'requiredTools') <> 'array'
     or jsonb_typeof(p_material->'requiredVehicles') <> 'array'
     or jsonb_typeof(p_material->'requiredLicenses') <> 'array'
     or jsonb_typeof(p_material->'publicPhotoPaths') <> 'array' then
    raise exception 'MATERIAL_ARRAY_FIELD_INVALID' using errcode='22023';
  end if;

  if jsonb_typeof(p_material->'privateLocation') not in ('object','null') then
    raise exception 'PRIVATE_LOCATION_INVALID' using errcode='22023';
  end if;

  if p_material->'privateLocation' ? 'resolvedLocation' then raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;

  v_request_hash := encode(
    extensions.digest(
      convert_to(jsonb_build_object(
        'needId', p_need_id,
        'expectedRevision', p_expected_revision,
        'material', p_material
      )::text, 'UTF8'),
      'sha256'
    ),
    'hex'
  );

  perform pg_advisory_xact_lock(hashtextextended(v_actor::text || E'\n' || v_request_id, 4404));

  select * into v_existing
    from private.need_edit_commands c
   where c.requester_account_id = v_actor
     and c.client_request_id = v_request_id
   for update;
  if found then
    if v_existing.request_hash <> v_request_hash then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
    end if;
    return v_existing.result || jsonb_build_object('idempotentReplay', true);
  end if;

  select * into v_need from public.needs n where n.id = p_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  if v_need.requester_account_id <> v_actor then raise exception 'NEED_NOT_OWNED' using errcode='42501'; end if;
  if v_need.revision <> p_expected_revision then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then raise exception 'NEED_NOT_EDITABLE_PUBLIC_STATE' using errcode='P0001'; end if;

  if exists (select 1 from public.agreements a where a.need_id = v_need.id)
     or exists (select 1 from public.need_selections s where s.need_id = v_need.id)
     or exists (select 1 from public.marketplace_responses r where r.need_id = v_need.id and r.status = 'SELECTED') then
    raise exception 'NEED_EDIT_LOCKED_AFTER_FIRST_DOGOVOR' using errcode='P0001';
  end if;

  -- PED01: this legacy writer only edits public tasks; successful replay above remains readable.
  raise exception 'PUBLISHED_TASK_EDIT_NOT_READY' using errcode='P0001';

  v_before := private.need_material_snapshot(v_need.id);
  if v_before is null then raise exception 'NEED_SNAPSHOT_FAILED' using errcode='P0001'; end if;

  v_private := p_material->'privateLocation';

  perform set_config('uskoci.need_lifecycle', 'CONFIRM_EDIT', true);
  update public.needs n
     set title = btrim(p_material->>'title'),
         description = btrim(p_material->>'description'),
         category = btrim(p_material->>'category'),
         required_slots = (p_material->>'requiredSlots')::integer,
         mode = p_material->>'mode',
         requester_price_rsd = (p_material->>'requesterPriceRsd')::integer,
         required_skills = private.jsonb_text_array(p_material->'requiredSkills'),
         required_tools = private.jsonb_text_array(p_material->'requiredTools'),
         required_vehicles = private.jsonb_text_array(p_material->'requiredVehicles'),
         required_licenses = private.jsonb_text_array(p_material->'requiredLicenses'),
         minimum_experience_years = (p_material->>'minimumExperienceYears')::integer,
         verified_identity_required = (p_material->>'verifiedIdentityRequired')::boolean,
         schedule_kind = p_material->>'scheduleKind',
         starts_at = (p_material->>'startsAt')::timestamptz,
         ends_at = (p_material->>'endsAt')::timestamptz,
         execution_location_mode = p_material->>'executionLocationMode',
         approximate_lat = (p_material->>'approximateLat')::numeric,
         approximate_lng = (p_material->>'approximateLng')::numeric,
         approximate_city = coalesce(p_material->>'approximateCity',''),
         approximate_area = coalesce(p_material->>'approximateArea',''),
         public_photo_paths = private.jsonb_text_array(p_material->'publicPhotoPaths'),
         status = 'DRAFT',
         revision = v_need.revision + 1,
         published_at = null,
         urgent = false,
         urgent_activated_at = null,
         urgent_expires_at = null,
         urgent_policy_version = null,
         updated_at = statement_timestamp()
   where n.id = v_need.id
     and n.revision = v_need.revision
     and n.status in ('PUBLISHED','SELECTION')
  returning n.* into v_need;
  perform set_config('uskoci.need_lifecycle', '', true);

  if not found then raise exception 'NEED_EDIT_CONFLICT' using errcode='PT409'; end if;

  insert into public.need_sensitive(need_id, exact_address, access_notes, exact_lat, exact_lng, updated_at)
  values (
    v_need.id,
    case when jsonb_typeof(v_private)='object' then coalesce(v_private->>'exactAddress','') else '' end,
    case when jsonb_typeof(v_private)='object' then coalesce(v_private->>'accessNotes','') else '' end,
    case when jsonb_typeof(v_private)='object' then (v_private->>'exactLat')::numeric else null end,
    case when jsonb_typeof(v_private)='object' then (v_private->>'exactLng')::numeric else null end,
    statement_timestamp()
  )
  on conflict (need_id) do update
    set exact_address = excluded.exact_address,
        access_notes = excluded.access_notes,
        exact_lat = excluded.exact_lat,
        exact_lng = excluded.exact_lng,
        updated_at = excluded.updated_at;

  -- Legacy scalar edit remains available, but cannot attest or retain route pins.
  if exists(select 1 from public.need_sensitive where need_id=v_need.id and resolved_location is not null) then
    update public.needs set approximate_lat=null,approximate_lng=null where id=v_need.id;
  end if;
  update public.need_sensitive set resolved_location=null,exact_lat=null,exact_lng=null where need_id=v_need.id and resolved_location is not null;
  delete from private.dispatch_schedule where need_id = v_need.id;

  v_after := private.need_material_snapshot(v_need.id);
  if v_after is not distinct from v_before then
    raise exception 'NO_MATERIAL_CHANGE' using errcode='22023';
  end if;

  insert into private.need_revision_events(
    need_id, from_revision, to_revision, from_status,
    previous_material_snapshot, new_material_snapshot, created_by_account_id
  ) values (
    v_need.id, p_expected_revision, v_need.revision,
    case when v_need.status='DRAFT' then 'PUBLISHED_OR_SELECTION' else v_need.status end,
    v_before, v_after, v_actor
  ) returning id into v_event_id;

  perform private.audit_marketplace(
    v_actor,
    'NEED_EDIT_CONFIRMED',
    'NEED',
    v_need.id,
    v_need.revision,
    jsonb_build_object('fromRevision', p_expected_revision, 'toRevision', v_need.revision, 'revisionEventId', v_event_id)
  );

  v_result := jsonb_build_object(
    'needId', v_need.id,
    'fromRevision', p_expected_revision,
    'revision', v_need.revision,
    'status', v_need.status,
    'revisionEventId', v_event_id,
    'requiresReadmission', true,
    'idempotentReplay', false,
    'authoritative', true
  );

  insert into private.need_edit_commands(
    requester_account_id, client_request_id, request_hash,
    need_id, from_revision, to_revision, revision_event_id, result
  ) values (
    v_actor, v_request_id, v_request_hash,
    v_need.id, p_expected_revision, v_need.revision, v_event_id, v_result
  );

  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_confirm_need_edit_from_review(p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_request_id text:=btrim(coalesce(p_client_request_id,''));
  v_request_hash text;
  v_existing private.need_edit_commands%rowtype;
  v_conv public.ai_conversations%rowtype;
  v_need public.needs%rowtype;
  v_old_sensitive public.need_sensitive%rowtype;
  v_facts jsonb;
  v_handoff jsonb;
  v_missing text[];
  v_key text;
  v_value jsonb;
  v_title text;
  v_description text;
  v_category text;
  v_mode text;
  v_price integer;
  v_schedule_kind text;
  v_starts_at timestamptz;
  v_ends_at timestamptz;
  v_slots integer;
  v_skills text[];
  v_tools text[];
  v_vehicles text[];
  v_licenses text[];
  v_min_exp integer;
  v_verified boolean;
  v_photos text[];
  v_conditions text[];
  v_geo jsonb;
  v_old_geo jsonb;
  v_exec_mode text;
  v_start jsonb;
  v_service jsonb;
  v_city text;
  v_area text;
  v_exact_address text;
  v_access_notes text;
  v_country text; v_timezone text; v_region_token text;
  v_exact_lat numeric;
  v_exact_lng numeric;
  v_before jsonb;
  v_after jsonb;
  v_event_id uuid;
  v_result jsonb;
  v_from_status text;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null or p_conversation_id is null or p_expected_revision is null or p_expected_revision<1 then
    raise exception 'EDIT_REVIEW_IDENTITY_REQUIRED' using errcode='22004';
  end if;
  if char_length(v_request_id) not between 8 and 200 then raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023'; end if;

  select * into v_conv from public.ai_conversations where id=p_conversation_id for update;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if v_conv.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_conv.purpose<>'NEED_INTAKE' or v_conv.fact_schema_version<>'NEED_FACT_V2' or v_conv.status<>'OPEN' then
    raise exception 'EDIT_CONVERSATION_NOT_CONFIRMABLE' using errcode='P0001';
  end if;
  if v_conv.bound_need_id is distinct from p_need_id then raise exception 'EDIT_CONVERSATION_NEED_MISMATCH' using errcode='42501'; end if;

  select * into v_need from public.needs where id=p_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  if v_need.requester_account_id<>v_uid then raise exception 'NEED_NOT_OWNED' using errcode='42501'; end if;
  if v_need.revision<>p_expected_revision then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;
  if v_need.status not in ('DRAFT','PUBLISHED','SELECTION') then raise exception 'NEED_NOT_EDITABLE_PUBLIC_STATE' using errcode='P0001'; end if;
  -- PED01: until staged replacement is implemented, never unpublish a live task.
  if v_need.status in ('PUBLISHED','SELECTION') then
    raise exception 'PUBLISHED_TASK_EDIT_NOT_READY' using errcode='P0001';
  end if;
  v_from_status:=v_need.status;
  perform 1 from public.need_geography where need_id=v_need.id for share;
  perform 1 from public.need_sensitive where need_id=v_need.id for share;
  perform 1 from public.need_requirement_details where need_id=v_need.id for share;
  if (v_need.status='DRAFT' and v_conv.need_edit_base_fingerprint is null) or (v_conv.need_edit_base_fingerprint is not null and v_conv.need_edit_base_fingerprint is distinct from private.need_edit_base_marker(v_need.id)) then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409';
  end if;
  if exists(select 1 from public.agreements a where a.need_id=v_need.id)
     or exists(select 1 from public.need_selections s where s.need_id=v_need.id)
     or exists(select 1 from public.marketplace_responses r where r.need_id=v_need.id and r.status='SELECTED') then
    raise exception 'NEED_EDIT_LOCKED_AFTER_FIRST_DOGOVOR' using errcode='P0001';
  end if;

  if exists(
    select 1 from public.ai_structured_facts f
     where f.conversation_id=p_conversation_id
       and f.superseded_at is null
       and f.status<>'CONFIRMED'
  ) then
    raise exception 'EDIT_FACTS_REQUIRE_HUMAN_CONFIRMATION' using errcode='P0001';
  end if;

  for v_key,v_value in
    select fact_key,fact_value from public.ai_structured_facts
     where conversation_id=p_conversation_id
       and superseded_at is null
       and fact_schema_version='NEED_FACT_V2'
       and status='CONFIRMED'
  loop
    perform private.validate_need_v2_fact(v_key,v_value);
  end loop;

  select coalesce(jsonb_object_agg(fact_key,fact_value),'{}'::jsonb)
    into v_facts
    from public.ai_structured_facts
   where conversation_id=p_conversation_id
     and superseded_at is null
     and fact_schema_version='NEED_FACT_V2'
     and status='CONFIRMED';

  select array_agg(r.fact_key order by r.fact_key)
    into v_missing
    from private.need_fact_registry r
   where r.required_for_draft and not (v_facts ? r.fact_key);
  if cardinality(coalesce(v_missing,'{}'::text[]))>0 then
    raise exception 'REQUIRED_CONFIRMED_FACTS_MISSING' using errcode='P0001',detail=array_to_string(v_missing,',');
  end if;

  v_title:=v_facts->>'need.title';
  v_description:=v_facts->>'need.description';
  v_category:=v_facts->>'need.category';
  v_mode:=v_facts->>'need.price_mode';
  if v_facts ? 'need.price_rsd' then v_price:=(v_facts->>'need.price_rsd')::integer; end if;
  if v_mode='MY_PRICE' and v_price is null then raise exception 'MY_PRICE_AMOUNT_REQUIRED' using errcode='P0001'; end if;
  if v_mode<>'MY_PRICE' then v_price:=null; end if;

  v_schedule_kind:=v_facts->>'need.schedule_kind';
  if v_facts ? 'need.starts_at' then v_starts_at:=(v_facts->>'need.starts_at')::timestamptz; end if;
  if v_facts ? 'need.ends_at' then v_ends_at:=(v_facts->>'need.ends_at')::timestamptz; end if;
  if v_schedule_kind='FIXED_WINDOW' and (v_starts_at is null or not isfinite(v_starts_at)
      or (v_ends_at is not null and (not isfinite(v_ends_at) or v_ends_at<=v_starts_at))) then
    raise exception 'FIXED_WINDOW_BOUNDS_REQUIRED' using errcode='P0001';
  end if;

  v_slots:=(v_facts->>'need.people_needed')::integer;
  select coalesce(array_agg(value),'{}'::text[]) into v_skills from jsonb_array_elements_text(coalesce(v_facts->'need.required_skills','[]'::jsonb));
  select coalesce(array_agg(value),'{}'::text[]) into v_tools from jsonb_array_elements_text(coalesce(v_facts->'need.required_tools','[]'::jsonb));
  select coalesce(array_agg(value),'{}'::text[]) into v_vehicles from jsonb_array_elements_text(coalesce(v_facts->'need.required_vehicles','[]'::jsonb));
  select coalesce(array_agg(value),'{}'::text[]) into v_licenses from jsonb_array_elements_text(coalesce(v_facts->'need.required_licenses','[]'::jsonb));
  select coalesce(array_agg(value),'{}'::text[]) into v_photos from jsonb_array_elements_text(coalesce(v_facts->'need.public_photo_paths','[]'::jsonb));
  select coalesce(array_agg(value),'{}'::text[]) into v_conditions from jsonb_array_elements_text(coalesce(v_facts->'need.critical_conditions','[]'::jsonb));
  if v_facts ? 'need.minimum_experience_years' then v_min_exp:=(v_facts->>'need.minimum_experience_years')::integer; end if;
  v_verified:=case when v_facts ? 'need.verified_identity_required' then (v_facts->>'need.verified_identity_required')::boolean else false end;

  v_country:=private.require_location_country(v_facts->'need.task_country_code');
  select default_timezone into v_timezone from private.location_market_configs where country_code=v_country;
  v_geo:=private.public_topology_sanitize(v_facts->'need.task_geography');
  perform private.validate_need_v2_fact('need.task_geography',v_geo);
  v_exec_mode:=v_geo->>'mode';
  v_handoff:=case when v_exec_mode='REMOTE' then v_facts->'need.handoff' else null end;
  if v_exec_mode='REMOTE' and v_handoff is null then
    raise exception 'HANDOFF_REQUIRED' using errcode='22023';
  end if;
  if v_handoff is not null then
    perform private.validate_need_v2_fact('need.handoff',v_handoff);
    v_conditions:=array_append(array_remove(v_conditions,'Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)),
      'Predaja: '||private.taxonomy_handoff_display_v1(v_handoff));
  end if;
  v_start:=coalesce(v_geo->'start','null'::jsonb);
  v_service:=coalesce(v_geo->'serviceArea','null'::jsonb);
  v_city:=coalesce(nullif(btrim(v_start->>'city'),''),nullif(btrim(v_service->>'city'),''));
  v_area:=coalesce(nullif(btrim(v_start->>'area'),''),nullif(btrim(v_service->>'area'),''));
  if v_exec_mode='REMOTE' then v_city:=''; v_area:=''; end if;

  if v_facts ? 'need.exact_address' then v_exact_address:=v_facts->>'need.exact_address'; end if;
  if v_facts ? 'need.access_notes' then v_access_notes:=v_facts->>'need.access_notes'; end if;
  select * into v_old_sensitive from public.need_sensitive where need_id=v_need.id;
  select g.public_topology into v_old_geo from public.need_geography g where g.need_id=v_need.id;
  if v_old_sensitive.need_id is not null
     and coalesce(v_exact_address,'')=coalesce(v_old_sensitive.exact_address,'')
     and v_geo is not distinct from v_old_geo and v_country is not distinct from v_need.task_country_code then
    v_exact_lat:=v_old_sensitive.exact_lat;
    v_exact_lng:=v_old_sensitive.exact_lng;
  end if;

  v_before:=private.need_full_edit_snapshot(v_need.id);
  if v_before is null then raise exception 'NEED_SNAPSHOT_FAILED' using errcode='P0001'; end if;

  v_request_hash:=encode(extensions.digest(convert_to(jsonb_build_object(
    'needId',p_need_id,'expectedRevision',p_expected_revision,'conversationId',p_conversation_id,'facts',v_facts
  )::text,'UTF8'),'sha256'),'hex');

  perform pg_advisory_xact_lock(hashtextextended(v_uid::text||E'\n'||v_request_id,4411));
  select * into v_existing from private.need_edit_commands c
   where c.requester_account_id=v_uid and c.client_request_id=v_request_id for update;
  if found then
    if v_existing.request_hash<>v_request_hash then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
    return v_existing.result||jsonb_build_object('idempotentReplay',true);
  end if;

  v_region_token:=current_setting('uskoci.need_region',true);
  perform set_config('uskoci.need_region','CONFIRMED_REVIEW',true);
  perform set_config('uskoci.need_lifecycle','CONFIRM_EDIT',true);
  update public.needs n
     set title=btrim(v_title),description=btrim(v_description),category=btrim(v_category),
         required_slots=v_slots,mode=v_mode,requester_price_rsd=v_price,price_basis=case when v_mode='MY_PRICE' then nullif(btrim(coalesce(v_facts->>'need.price_basis','')),'') end,
         required_skills=v_skills,required_tools=v_tools,required_vehicles=v_vehicles,required_licenses=v_licenses,
         minimum_experience_years=v_min_exp,verified_identity_required=v_verified,
         schedule_kind=v_schedule_kind,starts_at=v_starts_at,ends_at=v_ends_at,
         execution_location_mode=v_exec_mode,task_country_code=v_country,task_timezone=v_timezone,
         approximate_lat=case when v_geo is not distinct from v_old_geo and v_country is not distinct from v_need.task_country_code then v_need.approximate_lat else null end,
         approximate_lng=case when v_geo is not distinct from v_old_geo and v_country is not distinct from v_need.task_country_code then v_need.approximate_lng else null end,
         approximate_city=coalesce(v_city,''),approximate_area=coalesce(v_area,''),
         public_photo_paths=v_photos,status='DRAFT',revision=v_need.revision+1,
         published_at=null,urgent=false,urgent_activated_at=null,urgent_expires_at=null,urgent_policy_version=null,
         updated_at=statement_timestamp()
   where n.id=v_need.id and n.revision=v_need.revision and n.status in ('DRAFT','PUBLISHED','SELECTION')
   returning n.* into v_need;
  perform set_config('uskoci.need_lifecycle','',true);
  perform set_config('uskoci.need_region',coalesce(v_region_token,''),true);
  if not found then raise exception 'NEED_EDIT_CONFLICT' using errcode='PT409'; end if;

  insert into public.need_geography(need_id,public_topology,updated_at)
  values(v_need.id,v_geo,statement_timestamp())
  on conflict(need_id) do update set public_topology=excluded.public_topology,updated_at=excluded.updated_at;

  insert into public.need_requirement_details(need_id,critical_conditions,handoff,updated_at)
  values(v_need.id,v_conditions,v_handoff,statement_timestamp())
  on conflict(need_id) do update set critical_conditions=excluded.critical_conditions,handoff=excluded.handoff,updated_at=excluded.updated_at;

  insert into public.need_sensitive(need_id,exact_address,access_notes,exact_lat,exact_lng,updated_at)
  values(v_need.id,coalesce(v_exact_address,''),coalesce(v_access_notes,''),v_exact_lat,v_exact_lng,statement_timestamp())
  on conflict(need_id) do update set exact_address=excluded.exact_address,access_notes=excluded.access_notes,
    exact_lat=excluded.exact_lat,exact_lng=excluded.exact_lng,updated_at=excluded.updated_at;

  perform private.materialize_resolved_location(v_need.id,p_conversation_id);

  delete from private.dispatch_schedule where need_id=v_need.id;

  v_after:=private.need_full_edit_snapshot(v_need.id);
  if v_after is not distinct from v_before then raise exception 'NO_MATERIAL_CHANGE' using errcode='22023'; end if;

  insert into private.need_revision_events(
    need_id,from_revision,to_revision,from_status,previous_material_snapshot,new_material_snapshot,created_by_account_id
  ) values (
    v_need.id,p_expected_revision,v_need.revision,case when v_from_status='DRAFT' then 'DRAFT' else 'PUBLISHED_OR_SELECTION' end,v_before,v_after,v_uid
  ) returning id into v_event_id;

  update public.ai_conversations
     set status='COMPLETED',completed_at=statement_timestamp()
   where id=p_conversation_id and status='OPEN';

  perform private.audit_marketplace(v_uid,'NEED_AI_EDIT_CONFIRMED','NEED',v_need.id,v_need.revision,
    jsonb_build_object('fromRevision',p_expected_revision,'toRevision',v_need.revision,'revisionEventId',v_event_id,'conversationId',p_conversation_id));

  v_result:=jsonb_build_object(
    'needId',v_need.id,'fromRevision',p_expected_revision,'revision',v_need.revision,'status','DRAFT',
    'revisionEventId',v_event_id,'conversationId',p_conversation_id,'requiresReadmission',true,
    'idempotentReplay',false,'authoritative',true
  );

  insert into private.need_edit_commands(
    requester_account_id,client_request_id,request_hash,need_id,from_revision,to_revision,revision_event_id,result
  ) values(v_uid,v_request_id,v_request_hash,v_need.id,p_expected_revision,v_need.revision,v_event_id,v_result);

  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_confirm_need_edit_from_review_v2(p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_request_id text:=btrim(coalesce(p_client_request_id,''));
  v_conv public.ai_conversations%rowtype;
  v_facts jsonb;
  v_request_hash text;
  v_existing private.need_edit_commands%rowtype;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null or p_conversation_id is null or p_expected_revision is null or p_expected_revision<1 then
    raise exception 'EDIT_REVIEW_IDENTITY_REQUIRED' using errcode='22004';
  end if;
  if char_length(v_request_id) not between 8 and 200 then
    raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';
  end if;

  select * into v_conv from public.ai_conversations where id=p_conversation_id;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if v_conv.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_conv.purpose<>'NEED_INTAKE' or v_conv.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'EDIT_CONVERSATION_NOT_CONFIRMABLE' using errcode='P0001';
  end if;
  if v_conv.bound_need_id is distinct from p_need_id then
    raise exception 'EDIT_CONVERSATION_NEED_MISMATCH' using errcode='42501';
  end if;

  select coalesce(jsonb_object_agg(fact_key,fact_value),'{}'::jsonb)
    into v_facts
    from public.ai_structured_facts
   where conversation_id=p_conversation_id
     and superseded_at is null
     and fact_schema_version='NEED_FACT_V2'
     and status='CONFIRMED';

  v_request_hash:=encode(
    extensions.digest(
      convert_to(jsonb_build_object(
        'needId',p_need_id,
        'expectedRevision',p_expected_revision,
        'conversationId',p_conversation_id,
        'facts',v_facts
      )::text,'UTF8'),
      'sha256'
    ),
    'hex'
  );

  perform pg_advisory_xact_lock(hashtextextended(v_uid::text||E'\n'||v_request_id,4411));
  select * into v_existing
    from private.need_edit_commands c
   where c.requester_account_id=v_uid
     and c.client_request_id=v_request_id
   for update;

  if found then
    if v_existing.need_id is distinct from p_need_id
       or v_existing.from_revision is distinct from p_expected_revision
       or v_existing.request_hash<>v_request_hash then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
    end if;
    return v_existing.result||jsonb_build_object('idempotentReplay',true);
  end if;

  if v_conv.status<>'OPEN' then
    raise exception 'EDIT_CONVERSATION_NOT_CONFIRMABLE' using errcode='P0001';
  end if;

  return public.rpc_confirm_need_edit_from_review(
    p_need_id,p_expected_revision,p_conversation_id,v_request_id
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_declare_my_provider_capacity_v1(p_capacity text, p_expected_revision integer, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=private.provider_capacity_actor_v1(); r private.provider_capacity_declarations_v1; latest integer; next_revision integer;
BEGIN
 IF p_capacity IS NULL OR p_capacity NOT IN ('PRIVATE','BUSINESS') OR p_expected_revision IS NULL OR p_expected_revision<0 OR p_client_request_id IS NULL THEN RAISE EXCEPTION 'INVALID_PROVIDER_CAPACITY' USING ERRCODE='22023';END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||u::text,0));
 SELECT * INTO r FROM private.provider_capacity_declarations_v1 WHERE account_id=u AND client_request_id=p_client_request_id;
 IF FOUND THEN
  IF r.category_id IS NOT NULL OR r.capacity IS DISTINCT FROM p_capacity OR coalesce(r.previous_revision,r.revision-1) IS DISTINCT FROM p_expected_revision THEN RAISE EXCEPTION 'IDEMPOTENCY_KEY_REUSED' USING ERRCODE='22023';END IF;
 ELSE
  SELECT coalesce(max(revision),0) INTO latest FROM private.provider_capacity_declarations_v1 WHERE account_id=u AND category_id IS NULL;
  IF latest<>p_expected_revision THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409';END IF;
  SELECT coalesce(max(revision),0)+1 INTO next_revision FROM private.provider_capacity_declarations_v1 WHERE account_id=u;
  INSERT INTO private.provider_capacity_declarations_v1(account_id,revision,capacity,client_request_id,previous_revision) VALUES(u,next_revision,p_capacity,p_client_request_id,latest) RETURNING * INTO r;
 END IF;
 RETURN jsonb_build_object('accountId',u,'capacity',r.capacity,'revision',r.revision,'declaredAt',r.declared_at,'selfDeclared',true,'authoritative',true);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_declare_my_service_capacity_v1(p_category_id uuid, p_capacity text, p_expected_revision integer, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=private.provider_capacity_actor_v1(); r private.provider_capacity_declarations_v1; latest integer; next_revision integer;
BEGIN
 IF p_category_id IS NULL OR p_capacity IS NULL OR p_capacity NOT IN ('PRIVATE','BUSINESS') OR p_expected_revision IS NULL OR p_expected_revision<0 OR p_client_request_id IS NULL THEN RAISE EXCEPTION 'INVALID_PROVIDER_CAPACITY' USING ERRCODE='22023';END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||u::text,0));
 SELECT * INTO r FROM private.provider_capacity_declarations_v1 WHERE account_id=u AND client_request_id=p_client_request_id;
 IF FOUND THEN
  IF r.category_id IS DISTINCT FROM p_category_id OR r.capacity IS DISTINCT FROM p_capacity OR r.previous_revision IS DISTINCT FROM p_expected_revision THEN RAISE EXCEPTION 'IDEMPOTENCY_KEY_REUSED' USING ERRCODE='22023';END IF;
 ELSE
  IF NOT EXISTS(SELECT 1 FROM private.provider_service_categories_v1(u) WHERE category_id=p_category_id) THEN RAISE EXCEPTION 'SERVICE_NOT_CONFIRMED' USING ERRCODE='42501';END IF;
  SELECT coalesce(max(revision),0) INTO latest FROM private.provider_capacity_declarations_v1 WHERE account_id=u AND category_id=p_category_id;
  IF latest<>p_expected_revision THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409';END IF;
  SELECT coalesce(max(revision),0)+1 INTO next_revision FROM private.provider_capacity_declarations_v1 WHERE account_id=u;
  INSERT INTO private.provider_capacity_declarations_v1(account_id,revision,capacity,client_request_id,category_id,previous_revision)
  VALUES(u,next_revision,p_capacity,p_client_request_id,p_category_id,latest) RETURNING * INTO r;
 END IF;
 RETURN jsonb_build_object('accountId',u,'categoryId',r.category_id,'capacity',r.capacity,'revision',r.revision,'declaredAt',r.declared_at,'authoritative',true);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_decline_response(p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  v_need_id uuid;
  n public.needs;
  r public.marketplace_responses;
  v_command private.response_decline_commands;
  v_request_hash text;
  v_result jsonb;
begin
  if u is null then raise exception using errcode='42501', message='AUTH_REQUIRED'; end if;
  perform private.closure_assert_open(u);
  if p_client_request_id is null or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception using errcode='22023', message='INVALID_CLIENT_REQUEST_ID';
  end if;

  v_request_hash := encode(sha256(convert_to(jsonb_build_object(
    'responseId', p_response_id, 'needRevision', p_need_revision, 'responseVersion', p_response_version
  )::text, 'UTF8')), 'hex');

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text || ':' || p_client_request_id, 7243));

  select * into v_command from private.response_decline_commands c
   where c.requester_account_id = u and c.client_request_id = p_client_request_id;
  if found then
    if v_command.request_hash <> v_request_hash then
      raise exception using errcode='22023', message='IDEMPOTENCY_KEY_REUSED';
    end if;
    return v_command.result || jsonb_build_object('idempotentReplay', true);
  end if;

  -- Canonical lock order: Need -> Response (selection, submission and withdrawal use it).
  select x.need_id into v_need_id from public.marketplace_responses x where x.id = p_response_id;
  if not found then raise exception using errcode='P0002', message='RESPONSE_NOT_FOUND'; end if;
  select * into n from public.needs where id = v_need_id for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;
  select * into r from public.marketplace_responses x where x.id = p_response_id for update;
  if not found then raise exception using errcode='P0002', message='RESPONSE_NOT_FOUND'; end if;
  if r.need_id <> n.id then raise exception using errcode='P0001', message='RESPONSE_NEED_MISMATCH'; end if;
  if n.requester_account_id <> u then raise exception using errcode='42501', message='NOT_REQUESTER'; end if;

  if r.status = 'NOT_SELECTED' then
    return jsonb_build_object('responseId', r.id, 'needId', n.id, 'needRevision', n.revision, 'version', r.current_version,
      'status', r.status, 'idempotentReplay', true, 'authoritative', true);
  end if;
  if r.status = 'SELECTED' or exists (select 1 from public.agreements a where a.selected_response_id = r.id
      and a.status in ('CONFIRMED','SUPERSEDED','COMPLETED')) then
    raise exception using errcode='P0001', message='RESPONSE_ALREADY_SELECTED';
  end if;
  if r.status = 'WITHDRAWN' then raise exception using errcode='22023', message='APPLICATION_WITHDRAWN_FINAL'; end if;
  if r.status not in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE') then
    raise exception using errcode='22023', message='RESPONSE_NOT_DECLINABLE';
  end if;
  -- The owner decides on the application and task they actually saw.
  if r.current_version is distinct from p_response_version or n.revision is distinct from p_need_revision then
    raise exception using errcode='P0001', message='STALE_REVIEW_REQUIRED';
  end if;

  update public.notification_deliveries d set state = 'EXPIRED'
    from public.user_activity_events e
   where d.event_id = e.id and e.entity_type = 'RESPONSE' and e.entity_id = r.id
     and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE');

  update public.marketplace_responses set status = 'NOT_SELECTED', selected_at = null where id = r.id returning * into r;

  perform private.emit_event(r.worker_account_id, 'WORKER', 'RESPONSE_NOT_SELECTED', 'RESPONSE', r.id, r.current_version,
    'Prijava nije izabrana', 'Vaša prijava za ovaj zadatak nije izabrana.',
    'response-not-selected:' || r.id::text || ':' || r.current_version::text, 'NORMAL',
    jsonb_build_object('needId', n.id, 'needRevision', n.revision), null);

  perform private.audit_marketplace(u, 'RESPONSE_NOT_SELECTED', 'RESPONSE', r.id, r.current_version,
    jsonb_build_object('needId', n.id, 'needRevision', n.revision, 'clientRequestId', p_client_request_id));

  v_result := jsonb_build_object('responseId', r.id, 'needId', n.id, 'needRevision', n.revision, 'version', r.current_version,
    'status', r.status, 'idempotentReplay', false, 'authoritative', true);
  insert into private.response_decline_commands (requester_account_id, client_request_id, request_hash, response_id, response_version, result)
  values (u, p_client_request_id, v_request_hash, r.id, r.current_version, v_result);
  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_delete_draft_need(p_need_id uuid, p_need_revision integer, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  n public.needs;
begin
  if u is null then raise exception using errcode='42501', message='AUTH_REQUIRED'; end if;

  select * into n
    from public.needs x
   where x.id = p_need_id
   for update;

  if not found then
    if exists (
      select 1
        from private.marketplace_audit_log a
       where a.actor_user_id = u
         and a.event_type = 'NEED_DRAFT_DELETED'
         and a.entity_type = 'NEED'
         and a.entity_id = p_need_id
         and a.entity_version = p_need_revision
    ) then
      return jsonb_build_object(
        'needId', p_need_id,
        'revision', p_need_revision,
        'deleted', true,
        'idempotentReplay', true,
        'authoritative', true
      );
    end if;
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;

  if n.requester_account_id <> u then
    raise exception using errcode='42501', message='FORBIDDEN';
  end if;
  if n.revision is distinct from p_need_revision then
    raise exception using errcode='P0001', message='STALE_REVIEW_REQUIRED';
  end if;
  if n.status <> 'DRAFT' or n.published_at is not null then
    raise exception using errcode='22023', message='NEED_NOT_DELETABLE_DRAFT';
  end if;
  if cardinality(n.public_photo_paths) > 0 then
    raise exception using errcode='55000', message='DRAFT_MEDIA_CLEANUP_REQUIRED';
  end if;

  if exists (select 1 from public.marketplace_responses r where r.need_id = n.id)
     or exists (select 1 from public.need_selections s where s.need_id = n.id)
     or exists (select 1 from public.agreements a where a.need_id = n.id)
     or exists (select 1 from public.dispatch_rounds d where d.need_id = n.id)
     or exists (select 1 from public.opportunity_deliveries o where o.need_id = n.id)
     or exists (select 1 from private.dispatch_schedule q where q.need_id = n.id)
     or exists (
       select 1 from public.user_activity_events e
        where e.entity_type = 'NEED' and e.entity_id = n.id
     ) then
    raise exception using errcode='55000', message='DRAFT_HAS_AUTHORITATIVE_HISTORY';
  end if;

  delete from public.needs x where x.id = n.id;

  perform private.audit_marketplace(
    u,
    'NEED_DRAFT_DELETED',
    'NEED',
    n.id,
    n.revision,
    jsonb_build_object('reason', left(btrim(coalesce(p_reason, '')), 500))
  );

  return jsonb_build_object(
    'needId', n.id,
    'revision', n.revision,
    'deleted', true,
    'idempotentReplay', false,
    'authoritative', true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_discard_profile_avatar(p_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=auth.uid() and scope='AVATAR';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 perform 1 from public.app_profiles where id=a.profile_id and account_id=auth.uid() for update;
 select * into a from private.owned_media_assets where id=p_asset_id for update;
 if a.avatar_apply_receipt is not null then raise exception 'MEDIA_NOT_EDITABLE' using errcode='55000'; end if;
 update private.owned_media_assets set selected=false where id=a.id;
 return jsonb_build_object('assetId',a.id,'profileId',a.profile_id,'accountId',auth.uid(),'discarded',true,'authoritative',true);
end $function$;

INSERT INTO uskoci_lab.replay_progress(stage,source_sha256) VALUES (3,'d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d');

COMMIT;
