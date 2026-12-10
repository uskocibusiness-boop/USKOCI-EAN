-- Consolidation: run only after AI12 cleanup postimage; never restore retired availability writes.
-- AI-15.4 existing Save and activation candidate. Not a migration.
-- Requires AI-15.3 binders, V2 Prepare/reader/activation integration, NEED
-- persistence, outbox commit and dispatch qualification. Do not deploy alone.
BEGIN;
DO $ai15_save_source_only$ BEGIN RAISE EXCEPTION 'AI15_SAVE_INTEGRAL_REVIEW_REQUIRED'; END $ai15_save_source_only$;
DO $ai15_save_preimage$ BEGIN
 IF md5(pg_get_functiondef('private.worker_remote_only_activation_ready_v1(uuid,text[])'::regprocedure)) IS DISTINCT FROM '935bd52f260fb62c699ad30feb5588fe' THEN RAISE EXCEPTION 'AI15_SAVE_PREIMAGE_MISMATCH: worker_remote_only_activation_ready_v1'; END IF;
 IF md5(pg_get_functiondef('private.complete_worker_profile_v1(uuid,uuid,text)'::regprocedure)) IS DISTINCT FROM '4196f97074547f0a639efd794feb97b8' THEN RAISE EXCEPTION 'AI15_SAVE_PREIMAGE_MISMATCH: complete_worker_profile_v1'; END IF;
 IF md5(pg_get_functiondef('public.rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM 'a22c89ea51142ec3c09ae0bc22ae3eda' THEN RAISE EXCEPTION 'AI15_SAVE_PREIMAGE_MISMATCH: rpc_save_worker_ai_review (AI12 cleanup must precede)'; END IF;
 IF md5(pg_get_functiondef('public.rpc_taxonomy_bind_ready_reviews_service(integer)'::regprocedure)) IS DISTINCT FROM '1afbb477451d1a7ce6c1367560a56f43' THEN RAISE EXCEPTION 'AI15_SAVE_PREIMAGE_MISMATCH: rpc_taxonomy_bind_ready_reviews_service'; END IF;
 IF md5(pg_get_functiondef('private.worker_ai_service_mode_context_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM '0ad06a48c28404fb5171c1530de5285e' THEN RAISE EXCEPTION 'AI15_SAVE_PREIMAGE_MISMATCH: worker_ai_service_mode_context_v1'; END IF;
END $ai15_save_preimage$;

-- Pending canonical V2 direct offer port: no new V1 Prepare or draft
-- after typed cutover. Ownership/version checks and passive read stay intact.
-- Coordinate writer pause at cutover; do not invert existing lock order.
DO $legacy_application_prepare$
DECLARE r record; target regprocedure; d text; original jsonb;
 anchor text:=$old$  IF NOT FOUND OR profile.profile_status<>'ACTIVE' THEN
    RAISE EXCEPTION 'WORKER_PROFILE_RESTRICTED' USING errcode='42501';
  END IF;$old$;
 replacement text;
BEGIN
 FOR r IN SELECT * FROM (VALUES
  ('public.rpc_worker_service_from_application(uuid,uuid,uuid,boolean)','f34071223df9b206bf37417b292d6f9b','{postgres=X/postgres}'),
  ('public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)','2aa38f415ccb719bf3b4713a093b457c','{postgres=X/postgres,authenticated=X/postgres}')
 ) AS v(signature,definition_md5,expected_acl)
 LOOP
  target:=to_regprocedure(r.signature);
  IF target IS NULL OR (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p
    WHERE p.oid=target AND p.proacl::text=r.expected_acl AND p.provolatile='v'
      AND p.prosecdef AND pg_get_userbyid(p.proowner)='postgres')
      IS DISTINCT FROM r.definition_md5
  THEN RAISE EXCEPTION 'AI15_LEGACY_APPLICATION_PREPARE_PREIMAGE_DRIFT: %',r.signature; END IF;
  SELECT pg_get_functiondef(p.oid),to_jsonb(p)-'prosrc' INTO d,original FROM pg_proc p WHERE p.oid=target;
  IF array_length(string_to_array(d,anchor),1) IS DISTINCT FROM 2
  THEN RAISE EXCEPTION 'AI15_LEGACY_APPLICATION_PREPARE_ANCHOR_DRIFT: %',r.signature; END IF;
  replacement:=anchor||$guard$
  IF p_prepare AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories AS root_category
      WHERE root_category.state='ESTABLISHED' AND root_category.node_kind='ROOT') THEN
    RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING errcode='PT409';
  END IF;$guard$;
  EXECUTE replace(d,anchor,replacement);
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original
  THEN RAISE EXCEPTION 'AI15_LEGACY_APPLICATION_PREPARE_METADATA_DRIFT: %',r.signature; END IF;
 END LOOP;
END $legacy_application_prepare$;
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
       AND item->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',c.id,'pathFingerprint',path.path_fingerprint))))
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
      AND jsonb_array_length(v_prior_review->'classificationCandidates') BETWEEN 1 AND 12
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
         AND item->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',m.category_id,'pathFingerprint',path.path_fingerprint))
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
      THEN batch.plans ELSE '[]'::jsonb END) BETWEEN 1 AND 24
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

CREATE OR REPLACE FUNCTION private.complete_worker_profile_v1(p_profile_id uuid, p_review_id uuid, p_displayed_digest text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_review private.worker_ai_reviews;
  v_session private.worker_ai_sessions;
  v_profile public.app_profiles%rowtype;
  v_capture jsonb; v_typed boolean;
  v_previous_token text :=
    coalesce(current_setting('uskoci.profile_mutation', true), '');
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  select *
    into v_profile
    from public.app_profiles
   where id = p_profile_id
   for update;

  if not found then
    raise exception 'PROFILE_NOT_FOUND' using errcode = 'P0002';
  end if;

  if v_profile.account_id <> v_uid or v_profile.kind <> 'WORKER' then
    raise exception 'NOT_WORKER_PROFILE_OWNER' using errcode = '42501';
  end if;

  if v_profile.profile_status = 'ACTIVE' then
    return;
  end if;

  if v_profile.profile_status <> 'DRAFT' then
    raise exception 'PROFILE_NOT_ACTIVATABLE'
      using errcode = 'P0001',
            detail = v_profile.profile_status;
  end if;

  if char_length(btrim(v_profile.display_name)) < 2 then
    raise exception 'DISPLAY_NAME_REQUIRED' using errcode = 'P0001';
  end if;


  v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
  if v_typed OR (char_length(btrim(v_profile.city)) < 2
    and private.worker_remote_only_activation_ready_v1(v_uid,v_profile.skills) IS NOT TRUE) then
    if p_review_id is null or p_displayed_digest is null then
      raise exception 'CITY_REQUIRED' using errcode='P0001';
    end if;
    select * into v_review from private.worker_ai_reviews
     where id=p_review_id and account_id=v_uid;
    if not found or v_review.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then
      raise exception 'WORKER_AI_DENIED' using errcode='42501';
    end if;
    select * into v_session from private.worker_ai_sessions
     where conversation_id=v_review.conversation_id and account_id=v_uid for update;
    -- Save checked the live source hash BEFORE its own writes. Those writes
    -- change the hash: bind to the locked original session, not a new hash.
    if not found or v_session.profile_id is distinct from p_profile_id
      or v_review.revision is distinct from v_session.revision
      or v_review.base_hash is distinct from v_session.base_hash
      or v_review.envelope->'profile' is distinct from v_session.candidate
      or v_review.envelope->>'profileId' is distinct from p_profile_id::text
      or v_review.envelope->>'accountId' is distinct from v_uid::text
      or v_review.envelope->>'reviewId' is distinct from p_review_id::text
      or v_review.envelope->>'conversationId' is distinct from v_session.conversation_id::text
      or v_review.envelope->'revision' is distinct from to_jsonb(v_session.revision)
      or v_review.envelope->'activate' is distinct from 'true'::jsonb
      or v_review.envelope->'canAccept' is distinct from 'true'::jsonb
      or v_review.expires_at<clock_timestamp()
      or v_session.safety in ('BLOCK','REVIEW')
      or v_profile.display_name is distinct from v_session.candidate->>'displayName'
      or to_jsonb(v_profile.skills) is distinct from v_session.candidate->'skills'
      or p_displayed_digest is distinct from encode(extensions.digest(
        ((v_review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',v_review.base_hash))::text,'sha256'),'hex')
      or exists(select 1 from private.worker_ai_turns where conversation_id=v_session.conversation_id and state='PROCESSING')
    then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
    perform 1 from private.work_taxonomy_control where singleton=true for share;
    IF v_typed AND v_review.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' THEN
      RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409';
    END IF;
    IF v_review.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN
      -- The original owned session, digest, revision and expiry checks above
      -- remain mandatory. No city exception from raw model output.
      IF jsonb_typeof(v_review.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
       OR jsonb_typeof(v_review.envelope->'reviewedServiceModes') IS DISTINCT FROM 'array'
       OR jsonb_typeof(v_review.envelope#>'{profile,skills}') IS DISTINCT FROM 'array'
      THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
      IF jsonb_array_length(v_review.envelope->'reviewedServiceModes') NOT BETWEEN 1 AND 24
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m
         WHERE NOT coalesce((v_review.envelope#>'{profile,skills}') ? (m->>'service'),false))
       OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_review.envelope#>'{profile,skills}') s
         WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m WHERE m->>'service'=s))
       OR (EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')
        AND char_length(btrim(coalesce(v_profile.city,'')))<2
        AND jsonb_array_length(private.validate_worker_areas_v1(coalesce(v_review.envelope#>'{profile,workAreas}','[]'::jsonb)))=0)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'classificationCandidates') p
         WHERE p?'handoff' AND (p->>'mode' IS DISTINCT FROM 'REMOTE' OR private.taxonomy_handoff_valid_v1(p->'handoff') IS DISTINCT FROM true))
      THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
      SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
        'catalogVersion',v_review.envelope->'classificationCatalogVersion',
        'catalogFingerprint',v_review.envelope->'classificationCatalogFingerprint',
        'proposals',coalesce(jsonb_agg(plan-'handoff' ORDER BY ord),'[]'::jsonb))
      INTO v_capture FROM jsonb_array_elements(v_review.envelope->'classificationCandidates') WITH ORDINALITY p(plan,ord);
      PERFORM private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_review.envelope->'reviewedServiceModes');
    ELSE
    if private.worker_remote_review_ready_v1(v_review.envelope) IS NOT TRUE
      and (v_review.envelope->>'classificationState'='READY'
        and v_review.envelope->'classificationCatalogVersion'=
          (select to_jsonb(catalog_version) from private.work_taxonomy_control where singleton)
        and v_review.envelope->>'classificationCatalogFingerprint'=private.taxonomy_admission_fingerprint_v1()
        and jsonb_array_length(private.validate_worker_areas_v1(
          coalesce(v_review.envelope#>'{profile,workAreas}','[]'::jsonb)))>0) IS NOT TRUE then
      raise exception 'WORKER_AI_STALE' using errcode='PT409';
    end if;
    END IF;
  end if;


  if cardinality(v_profile.skills) < 1 then
    raise exception 'SKILL_REQUIRED' using errcode = 'P0001';
  end if;

  perform set_config(
    'uskoci.profile_mutation',
    'COMPLETE_WORKER_PROFILE',
    true
  );

  update public.app_profiles
     set profile_status = 'ACTIVE'
   where id = p_profile_id
     and profile_status = 'DRAFT';

  if not found then
    raise exception 'PROFILE_ACTIVATION_RACE' using errcode = 'P0001';
  end if;

  -- V2 binding's existing AFTER INSERT trigger owns the requeue.
  if not v_typed then perform private.requeue_open_needs_for_worker_v5(v_uid); end if;

  perform set_config(
    'uskoci.profile_mutation',
    v_previous_token,
    true
  );
exception
  when others then
    perform set_config(
      'uskoci.profile_mutation',
      v_previous_token,
      true
    );
    raise;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review(p_review_id uuid, p_displayed_digest text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; cmd private.worker_ai_saves; p public.app_profiles; value jsonb; receipt jsonb; v_checked jsonb; v_batch jsonb; v_binding jsonb;
 v_application public.marketplace_responses; v_task public.needs; v_marker text; v_v2 boolean; v_capture jsonb; v_source jsonb;
 v_initial_profile jsonb; v_existing_slots jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 if p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-save:'||auth.uid()::text||p_client_request_id::text,0));
 select * into r from private.worker_ai_reviews where id=p_review_id and account_id=auth.uid();
 if not found or r.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 v_v2:=r.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2';
 v_source:=r.envelope->'applicationServiceSource';
 IF r.envelope?'applicationServiceSource' THEN
   IF NOT v_v2 OR jsonb_typeof(v_source) IS DISTINCT FROM 'object'
     OR r.envelope->'activate' IS DISTINCT FROM 'false'::jsonb
     OR v_source->>'schema' IS DISTINCT FROM 'APPLICATION_SERVICE_SOURCE_V2'
     OR v_source->>'applicationId' IS DISTINCT FROM p_client_request_id::text
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   IF NOT (v_source ?& array['schema','applicationId','applicationVersion','needId','needRevision','categoryId','service','applicationScope','selectedModes','capacity','previousRevision'])
     OR (SELECT count(*) FROM jsonb_object_keys(v_source))<>11
     OR jsonb_typeof(v_source->'selectedModes') IS DISTINCT FROM 'array'
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 select * into s from private.worker_ai_sessions where conversation_id=r.conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into cmd from private.worker_ai_saves where account_id=auth.uid() and client_request_id=p_client_request_id;
 if found and cmd.review_id<>r.id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
 select * into cmd from private.worker_ai_saves where review_id=r.id;
 if found then
  IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 b WHERE b.owner_account_id=auth.uid() AND b.source_review_id=r.id AND b.request_key=cmd.client_request_id AND b.result->>'status'=(CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END))
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  return cmd.receipt;
 end if;
 perform 1 from public.ai_conversations where id=s.conversation_id and account_id=auth.uid() and purpose='PROFILE' and status='OPEN' for update;
 if not found then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- Lock Need then Response before Profile for the exact receipt version.
 IF v_source IS NOT NULL OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_task FROM public.needs WHERE id=v_application.need_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   v_marker:='APPLICATION_SERVICE:'||v_application.id::text||':'||v_application.current_version::text;
   IF v_source IS NOT NULL THEN
     -- Server-owned origin is checked against locked live facts, not geography
     -- or a reason emitted by the model. No new authorization surface.
     IF v_source->>'applicationId' IS DISTINCT FROM v_application.id::text
       OR v_source->'applicationVersion' IS DISTINCT FROM to_jsonb(v_application.current_version)
       OR v_source->>'needId' IS DISTINCT FROM v_task.id::text
       OR v_source->'needRevision' IS DISTINCT FROM to_jsonb(v_task.revision)
       OR v_source->>'categoryId' IS DISTINCT FROM v_task.category_id::text
       OR v_application.need_id IS DISTINCT FROM v_task.id
       OR v_application.submitted_against_need_revision IS DISTINCT FROM v_task.revision
       OR v_application.response_kind IS DISTINCT FROM 'OFFER'
       OR v_application.status NOT IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
       OR v_application.withdrawn_at IS NOT NULL OR v_application.submitted_at IS NULL
       OR private.accounts_same_world(v_task.requester_account_id,auth.uid()) IS NOT TRUE
       OR NOT EXISTS(SELECT 1 FROM private.response_application_snapshots snap
         WHERE snap.response_id=v_application.id AND snap.response_version=v_application.current_version
           AND snap.worker_profile_id=s.profile_id AND snap.provider_capacity_category_id=v_task.category_id
           AND (snap.execution_scope=v_source->>'applicationScope'
             OR (snap.execution_scope IS NULL
                 AND NOT private.taxonomy_need_mixed_declared_v2(v_task.id)
                 AND private.taxonomy_need_scope_admitted_v2(v_task.id,v_source->>'applicationScope') IS TRUE
                 AND private.taxonomy_need_scope_admitted_v2(v_task.id,CASE v_source->>'applicationScope' WHEN 'ON_SITE' THEN 'REMOTE' ELSE 'ON_SITE' END) IS NOT TRUE)))
       OR coalesce(v_source->>'applicationScope','') NOT IN ('ON_SITE','REMOTE')
       OR private.taxonomy_need_scope_admitted_v2(v_task.id,v_source->>'applicationScope') IS NOT TRUE
       OR EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=s.conversation_id)
     THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   ELSIF v_application.need_id IS DISTINCT FROM v_task.id
     OR v_application.submitted_against_need_revision IS DISTINCT FROM v_task.revision
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') plan
       WHERE plan->>'reason'=v_marker)
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if r.revision<>s.revision or r.base_hash<>private.worker_ai_source_hash(auth.uid()) or r.expires_at<clock_timestamp()
  or r.envelope->'profile'<>s.candidate or r.envelope->'canAccept'<>'true'::jsonb or s.safety in ('BLOCK','REVIEW')
 -- New V2 writes require the same ALLOW state as the visible review. Historical committed replay returned above.
 or (v_v2 and s.safety is distinct from 'ALLOW')
  or exists(select 1 from private.worker_ai_turns where conversation_id=s.conversation_id and state='PROCESSING')
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is not null and (p.id<>s.profile_id or p.profile_status not in ('DRAFT','ACTIVE')) then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 value:=r.envelope->'profile';
 -- Unconditional for both activate values. Serialize against declaration writes
 -- and revalidate the signed owner/revision/catalog before any profile mutation.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||auth.uid()::text,0));
 PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 -- The same typed-root cutover used by Prepare/matching is authoritative for
 -- NEW Save writes as well, even for an old direct-offer receipt. Historical
 -- committed Save replay has already returned above without mutation.
 IF NOT v_v2 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
 IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
 OR r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
 OR r.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR r.envelope->'missingRequired' IS DISTINCT FROM '[]'::jsonb
 OR jsonb_typeof(value->'skills') IS DISTINCT FROM 'array'
 OR jsonb_typeof(r.envelope->'reviewedProviderCapacities') IS DISTINCT FROM 'array'
 OR r.envelope->'classificationCatalogVersion' IS DISTINCT FROM
    (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
 OR (NOT v_v2 AND r.envelope->>'classificationCatalogFingerprint' IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1())
 OR r.envelope->>'accountId' IS DISTINCT FROM auth.uid()::text
 OR r.envelope->>'profileId' IS DISTINCT FROM s.profile_id::text
 OR r.envelope->>'reviewId' IS DISTINCT FROM r.id::text
 OR r.envelope->>'conversationId' IS DISTINCT FROM s.conversation_id::text
 OR r.envelope->'revision' IS DISTINCT FROM to_jsonb(s.revision)
 OR p_displayed_digest IS DISTINCT FROM encode(extensions.digest(
    ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF jsonb_array_length(value->'skills') NOT BETWEEN 1 AND 12
 OR jsonb_array_length(r.envelope->'reviewedProviderCapacities')<>jsonb_array_length(value->'skills')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') x
    WHERE coalesce(x->>'capacity','') NOT IN ('PRIVATE','BUSINESS'))
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF v_v2 THEN
  -- Server-signed business facts are independently checked by the existing
  -- capacity review below. The raw taxonomy proposal carries no Save authority.
  IF jsonb_typeof(r.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
   OR jsonb_typeof(r.envelope->'reviewedServiceModes') IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
    'catalogVersion',r.envelope->'classificationCatalogVersion',
    'catalogFingerprint',r.envelope->'classificationCatalogFingerprint',
    'proposals',coalesce(jsonb_agg(capture_plan.plan-'handoff' ORDER BY capture_plan.ord),'[]'::jsonb))
  INTO v_capture FROM jsonb_array_elements(r.envelope->'classificationCandidates') WITH ORDINALITY capture_plan(plan,ord);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') AS slot(plan)
   WHERE slot.plan?'handoff' AND (slot.plan->>'mode' IS DISTINCT FROM 'REMOTE'
    OR private.taxonomy_handoff_valid_v1(slot.plan->'handoff') IS DISTINCT FROM true))
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  PERFORM private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',r.envelope->'reviewedServiceModes');
 END IF;
 v_checked:=private.worker_provider_capacity_review_v1(auth.uid(),s.conversation_id,r.envelope-'displayedContentDigest');
 IF v_checked->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR v_checked->'reviewedProviderCapacities' IS DISTINCT FROM r.envelope->'reviewedProviderCapacities'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 -- Direct application consent adds exactly one missing service. It is not a
 -- general profile edit. Recheck the locked current profile and durable slots
 -- rather than trusting the producer to preserve unrelated facts.
 IF v_source IS NOT NULL THEN
  v_initial_profile:=private.worker_ai_initial(auth.uid());
  IF p.id IS NULL OR p.profile_status IS DISTINCT FROM 'ACTIVE'
   OR jsonb_typeof(v_initial_profile->'skills') IS DISTINCT FROM 'array'
   OR coalesce((v_initial_profile->'skills') ? (v_source->>'service'),false)
   OR value IS DISTINCT FROM jsonb_set(v_initial_profile,'{skills}',
      (v_initial_profile->'skills')||jsonb_build_array(v_source->>'service'))
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  v_existing_slots:=private.worker_ai_service_mode_context_v1(auth.uid(),s.conversation_id)->'savedServices';
  IF jsonb_typeof(v_existing_slots) IS DISTINCT FROM 'array'
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot
      WHERE old_slot->>'categoryId'=v_source->>'categoryId')
   OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_initial_profile->'skills') old_skill
      WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot WHERE old_slot->>'service'=old_skill))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot WHERE NOT EXISTS(
      SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') new_slot
      WHERE new_slot->>'service'=old_slot->>'service' AND new_slot->>'categoryId'=old_slot->>'categoryId'
       AND new_slot->>'mode'=old_slot->>'mode' AND new_slot->'handoff' IS NOT DISTINCT FROM old_slot->'handoff'))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') new_slot
      WHERE new_slot->>'service' IS DISTINCT FROM v_source->>'service' AND NOT EXISTS(
       SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot
       WHERE new_slot->>'service'=old_slot->>'service' AND new_slot->>'categoryId'=old_slot->>'categoryId'
        AND new_slot->>'mode'=old_slot->>'mode' AND new_slot->'handoff' IS NOT DISTINCT FROM old_slot->'handoff'))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') d
      WHERE d->>'service' IS DISTINCT FROM v_source->>'service'
       AND d->>'capacity' IS DISTINCT FROM private.provider_service_capacity_snapshot_v1(auth.uid(),(d->>'categoryId')::uuid)->>'capacity')
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 END IF;
 -- WPP01: legacy keys stay on the wire, but may not request a retired-field change.
 -- Compare the reviewed values exactly with the locked current profile (or bootstrap
 -- defaults). Never silently discard a change the owner just reviewed.
 if value->'tools' is distinct from coalesce(to_jsonb(p.tools),'[]'::jsonb)
  or value->'vehicles' is distinct from coalesce(to_jsonb(p.vehicles),'[]'::jsonb)
  or value->'licenses' is distinct from coalesce(to_jsonb(p.licenses),'[]'::jsonb)
  or value->'teamCapacity' is distinct from to_jsonb(coalesce(p.team_capacity,1))
  or value->'availability' is distinct from private.worker_ai_initial(auth.uid())->'availability'
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is null then
  insert into public.app_profiles(id,account_id,kind,display_name,bio,skills)
  values(s.profile_id,auth.uid(),'WORKER',value->>'displayName',value->>'bio',
   array(select jsonb_array_elements_text(value->'skills'))) returning * into p;
 else
  update public.app_profiles set display_name=value->>'displayName',bio=value->>'bio',
   skills=array(select jsonb_array_elements_text(value->'skills')) where id=p.id;
 end if;
 if value->'location'<>private.worker_location_document(p.id)-array['profileId','accountId','revision'] then
  perform public.rpc_save_worker_location(private.worker_location_document(p.id)->>'revision',value->'location',true);
 end if;
 -- WPP01: preserve existing deprecated capacity; new profiles use the stored default.
 if (r.envelope->>'activate')::boolean then perform private.complete_worker_profile_v1(p.id,r.id,p_displayed_digest); end if;
 update public.ai_conversations set status='COMPLETED',completed_at=clock_timestamp() where id=s.conversation_id;
 receipt:=jsonb_build_object('reviewId',r.id,'conversationId',s.conversation_id,'accountId',auth.uid(),'profileId',p.id,
  'profileStatus',(select profile_status from public.app_profiles where id=p.id),'saved',true,'authoritative',true);
 insert into private.worker_ai_saves(review_id,account_id,client_request_id,receipt) values(r.id,auth.uid(),p_client_request_id,receipt);
 -- All profile changes, existing catalog admission, canonical binding,
 -- declaration ledger trigger and receipt are ONE transaction. Any failure
 -- rolls back even the preceding profile writes and the outbox receipt.
 IF v_v2 THEN
  v_batch:=private.taxonomy_commit_signed_capture_v2(auth.uid(),p_client_request_id,'WORKER_CAPABILITY',r.id);
 ELSE
  v_batch:=public.rpc_taxonomy_commit_reviewed_batch_service(auth.uid(),p_client_request_id,'WORKER_CAPABILITY',r.id,r.envelope->'classificationCandidates');
 END IF;
 IF v_batch->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
 THEN RAISE EXCEPTION 'WORKER_BATCH_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 v_binding:=private.worker_bind_confirmed_review_v1(auth.uid(),p_client_request_id,r.id,p.id);
 IF v_binding->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END)
 OR v_binding->>'workerProfileId' IS DISTINCT FROM p.id::text
 OR v_binding->'serviceModeCount' IS DISTINCT FROM to_jsonb(jsonb_array_length(r.envelope->'reviewedServiceModes'))
 THEN RAISE EXCEPTION 'WORKER_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- Do not rely solely on a binding receipt or the presence of a trigger.
 -- Every exact reviewed service must now have its confirmed declaration.
 IF EXISTS(
  SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') d
  LEFT JOIN LATERAL (
   SELECT min(i->>'categoryId') AS category_id
   FROM jsonb_array_elements(v_batch->'items') i
   WHERE i->>'service'=d->>'service'
   HAVING count(*) BETWEEN 1 AND 2 AND count(DISTINCT i->>'categoryId')=1
     AND count(i->>'categoryId')=count(*)
  ) b ON true
  WHERE b.category_id IS NULL OR
    private.provider_service_capacity_snapshot_v1(auth.uid(),b.category_id::uuid)->>'capacity'
      IS DISTINCT FROM d->>'capacity'
 ) THEN RAISE EXCEPTION 'WORKER_CAPACITY_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- An existing outbox item can only replay the exact committed binding.
 -- Match requeue occurs after the authoritative mode and capacity writes.
 -- V2 requeue already happened through the signed binding trigger. Do not scan again.
 IF NOT v_v2 AND receipt->>'profileStatus'='ACTIVE' THEN PERFORM private.requeue_open_needs_for_worker_v5(auth.uid()); END IF;
 UPDATE private.worker_ai_sessions SET base_hash=private.worker_ai_source_hash(auth.uid())
 WHERE conversation_id=s.conversation_id AND account_id=auth.uid();
 return receipt;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_taxonomy_bind_ready_reviews_service(p_limit integer DEFAULT 3)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_enabled boolean;
 v_q private.work_taxonomy_review_outbox_v1%ROWTYPE;
 v_profile_id uuid;v_need_id uuid;v_need_revision integer;
 v_receipt jsonb;v_sqlstate text;v_attempts integer;v_v2 boolean;
 v_claimed integer:=0;v_bound integer:=0;v_review_required integer:=0;v_retry integer:=0;
 -- WI-32: oldest eligible rows first, skipping held rows and owners under closure, until p_limit are processed.
 c_rows CURSOR FOR SELECT q.* FROM private.work_taxonomy_review_outbox_v1 q
  WHERE NOT private.closure_account_restricted(q.owner_account_id) AND q.state='COMMITTED'
    AND q.binding_state IN ('PENDING','RETRY')
    AND q.binding_retry_after<=statement_timestamp()
  ORDER BY q.created_at,q.id FOR UPDATE OF q SKIP LOCKED;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role'
 THEN RAISE EXCEPTION 'BINDING_TICK_SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 5
 THEN RAISE EXCEPTION 'BINDING_TICK_LIMIT_INVALID' USING errcode='22023'; END IF;
 SELECT enabled INTO v_enabled FROM private.work_taxonomy_binding_control_v1 WHERE singleton;
 IF v_enabled IS DISTINCT FROM true THEN
  RETURN jsonb_build_object('kind','BINDING_DISABLED','claimed',0,
   'bound',0,'retry',0,'reviewRequired',0,
   'dispatchAuthority','NONE','notificationAuthority','NONE');
 END IF;
 OPEN c_rows;
 LOOP
  EXIT WHEN v_claimed>=p_limit;
  FETCH c_rows INTO v_q;
  EXIT WHEN NOT FOUND;
  CONTINUE WHEN NOT private.closure_taxonomy_try_owner_v1(v_q.owner_account_id);
  v_claimed:=v_claimed+1;v_attempts:=v_q.binding_attempts+1;
  BEGIN
   SELECT EXISTS(SELECT 1 FROM private.work_taxonomy_review_batches_v1 b
    WHERE b.owner_account_id=v_q.owner_account_id AND b.request_key=v_q.request_key
     AND b.source_review_id=v_q.source_review_id AND b.purpose=v_q.purpose
     AND b.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND b.result->>'status'='COMMITTED_V2') INTO v_v2;
   IF v_q.purpose='WORKER_CAPABILITY' THEN
    SELECT (r.envelope->>'profileId')::uuid INTO v_profile_id
    FROM private.worker_ai_reviews r
    WHERE r.id=v_q.source_review_id AND r.account_id=v_q.owner_account_id
      AND r.envelope->>'classificationState'='READY';
    IF v_profile_id IS NULL THEN
     RAISE EXCEPTION 'BINDING_SIGNED_WORKER_REVIEW_MISSING' USING errcode='42501';
    END IF;
    -- The binder rechecks original owner, Save receipt, digest, mode and current
    -- profile under lock. Never use an Edge-supplied profile or AI-proposed mode.
    v_receipt:=public.rpc_taxonomy_bind_reviewed_worker_service(
      v_q.owner_account_id,v_q.request_key,v_q.source_review_id,v_profile_id);
   ELSIF v_q.purpose='NEED_SERVICE' THEN
    SELECT c.need_id,c.need_revision INTO v_need_id,v_need_revision
    FROM private.ai_task_review_commands c
    WHERE c.review_id=v_q.source_review_id AND c.account_id=v_q.owner_account_id
      AND c.client_request_id=v_q.request_key
      AND c.state IN('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
    ORDER BY c.created_at DESC LIMIT 1;
    IF v_need_id IS NULL OR v_need_revision IS NULL THEN
     RAISE EXCEPTION 'BINDING_ACCEPTED_NEED_NOT_READY' USING errcode='PT409';
    END IF;
    v_receipt:=public.rpc_taxonomy_bind_reviewed_need_service(
      v_q.owner_account_id,v_q.request_key,v_q.source_review_id,
      v_need_id,v_need_revision);
   ELSE
    RAISE EXCEPTION 'BINDING_PURPOSE_INVALID' USING errcode='22023';
   END IF;
   IF v_receipt->>'status' IS DISTINCT FROM
       (CASE WHEN v_q.purpose='WORKER_CAPABILITY' THEN
         CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END
        ELSE CASE WHEN v_v2 THEN 'BOUND_NEED_REVISION_V2' ELSE 'BOUND_NEED_REVISION' END END)
     OR v_receipt->>'notificationAuthority' IS DISTINCT FROM 'NONE'
     OR v_receipt->>'dispatchAuthority' IS DISTINCT FROM 'NONE' THEN
     RAISE EXCEPTION 'BINDING_RECEIPT_PROTOCOL_INVALID' USING errcode='42501';
   END IF;
   UPDATE private.work_taxonomy_review_outbox_v1
    SET binding_state='BOUND',binding_attempts=v_attempts,
      binding_error_code=NULL,binding_result=v_receipt,updated_at=statement_timestamp()
    WHERE id=v_q.id;
   v_bound:=v_bound+1;
  EXCEPTION WHEN OTHERS THEN
   -- Per-item subtransaction rolls back any partly written binder receipt,
   -- capability or snapshot. Catalog commit and prior Save remain untouched.
   GET STACKED DIAGNOSTICS v_sqlstate=RETURNED_SQLSTATE;
   IF v_sqlstate IN('PT409','40001','40P01','55P03','57014') AND v_attempts<5 THEN
    UPDATE private.work_taxonomy_review_outbox_v1
     SET binding_state='RETRY',binding_attempts=v_attempts,
       binding_error_code='BINDING_STALE_OR_BUSY',
       binding_retry_after=statement_timestamp()
         +make_interval(secs=>LEAST(900,15*power(2,LEAST(v_attempts,5)))::integer),
       updated_at=statement_timestamp()
     WHERE id=v_q.id;
    v_retry:=v_retry+1;
   ELSE
    UPDATE private.work_taxonomy_review_outbox_v1
     SET binding_state='REVIEW_REQUIRED',binding_attempts=v_attempts,
       binding_error_code='BINDING_REVIEW_REQUIRED',
       updated_at=statement_timestamp()
     WHERE id=v_q.id;
    v_review_required:=v_review_required+1;
   END IF;
  END;
 END LOOP;
 CLOSE c_rows;
 RETURN jsonb_build_object('kind','BINDING_ONLY_TICK','claimed',v_claimed,
  'bound',v_bound,'retry',v_retry,'reviewRequired',v_review_required,
  'dispatchAuthority','NONE','notificationAuthority','NONE');
END $function$;

-- WI-23: canonical typed overload, only in this source-fenced integral candidate.
-- Keep the existing four/five-argument historical entry points and their fences.
-- Do not install the historical mixed V1 ten-argument candidate before this.
CREATE FUNCTION public.rpc_worker_service_from_application(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean, p_execution_modes text[], p_provider_capacity text, p_expected_capacity_revision integer, p_expected_category_id uuid, p_expected_service_label text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 aid uuid:=auth.uid(); app public.marketplace_responses; task public.needs;
 profile public.app_profiles; ses private.worker_ai_sessions; rev private.worker_ai_reviews;
 saved private.worker_ai_saves; cat private.work_taxonomy_categories;
 cid uuid; scope text; selected_scope text; allowed text[]; chosen text[]; prior_modes text[];
 snapshot jsonb; source jsonb; result jsonb; target jsonb; targets jsonb; initial jsonb;
 slots jsonb; item jsonb; plans jsonb:='[]'; modes jsonb:='[]'; doc jsonb;
 catalog jsonb; version bigint; fingerprint text; capacity text; capacity_revision integer;
 handoff jsonb; v_readback_state text; typed boolean; marker text;
BEGIN
 IF aid IS NULL OR aid IS DISTINCT FROM p_expected_user_id THEN
  RAISE EXCEPTION 'AUTH_ACCOUNT_CHANGED' USING ERRCODE='42501'; END IF;
 PERFORM private.closure_assert_open(aid);
 IF p_application_id IS NULL OR p_worker_profile_id IS NULL OR p_prepare IS NULL
  OR p_expected_application_version IS NULL OR p_expected_application_version<1
  OR p_execution_modes IS NULL THEN RAISE EXCEPTION 'APPLICATION_SERVICE_INPUT_INVALID' USING ERRCODE='22023'; END IF;
 IF (p_prepare AND cardinality(p_execution_modes) NOT BETWEEN 1 AND 2)
  OR (NOT p_prepare AND cardinality(p_execution_modes)<>0)
  OR EXISTS(SELECT 1 FROM unnest(p_execution_modes) m WHERE m IS NULL OR m NOT IN ('ON_SITE','REMOTE'))
  OR cardinality(p_execution_modes)<>(SELECT count(DISTINCT m) FROM unnest(p_execution_modes) m)
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_MODE_REQUIRED' USING ERRCODE='22023'; END IF;
 chosen:=ARRAY(SELECT m FROM unnest(p_execution_modes) m ORDER BY m);
 IF p_prepare THEN
  IF coalesce(p_provider_capacity,'') NOT IN ('PRIVATE','BUSINESS') OR p_expected_capacity_revision IS NULL OR p_expected_capacity_revision<0
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_CAPACITY_REQUIRED' USING ERRCODE='22023'; END IF;
  IF p_expected_category_id IS NULL OR p_expected_service_label IS NULL
   OR char_length(p_expected_service_label) NOT BETWEEN 3 AND 120 OR p_expected_service_label<>btrim(p_expected_service_label)
   OR p_expected_service_label~'[[:cntrl:]]'
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_INPUT_INVALID' USING ERRCODE='22023'; END IF;
 ELSIF p_provider_capacity IS NOT NULL OR p_expected_capacity_revision IS NOT NULL OR p_expected_category_id IS NOT NULL OR p_expected_service_label IS NOT NULL
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_INPUT_INVALID' USING ERRCODE='22023'; END IF;
 SELECT * INTO app FROM public.marketplace_responses
  WHERE id=p_application_id AND worker_account_id=aid AND worker_profile_id=p_worker_profile_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DENIED' USING ERRCODE='42501'; END IF;
 IF app.current_version IS DISTINCT FROM p_expected_application_version THEN
  RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 SELECT * INTO task FROM public.needs WHERE id=app.need_id;
 IF NOT FOUND OR private.accounts_same_world(task.requester_account_id,aid) IS NOT TRUE THEN
  RAISE EXCEPTION 'APPLICATION_SERVICE_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO profile FROM public.app_profiles WHERE id=p_worker_profile_id AND account_id=aid AND kind='WORKER';
 IF NOT FOUND OR profile.profile_status IS DISTINCT FROM 'ACTIVE' THEN
  RAISE EXCEPTION 'WORKER_PROFILE_RESTRICTED' USING ERRCODE='42501'; END IF;
 result:=jsonb_build_object('accountId',aid,'applicationId',app.id,'applicationVersion',app.current_version,'needId',task.id,'profileId',profile.id);
 marker:='APPLICATION_SERVICE:'||app.id::text||':'||app.current_version::text;
 -- All writes serialize on the existing open key, then session/conversation,
 -- Need -> Response -> Profile -> declaration/catalog, as shared Save does.
 IF p_prepare THEN
  PERFORM pg_advisory_xact_lock(hashtextextended('worker-ai-open:'||aid::text,0));
  SELECT * INTO ses FROM private.worker_ai_sessions WHERE account_id=aid AND open_request_id=app.id FOR UPDATE;
  IF FOUND THEN
   PERFORM 1 FROM public.ai_conversations WHERE id=ses.conversation_id AND account_id=aid AND purpose='PROFILE' FOR UPDATE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
  ELSIF EXISTS(SELECT 1 FROM private.worker_ai_sessions other JOIN public.ai_conversations c ON c.id=other.conversation_id
    WHERE other.account_id=aid AND c.status='OPEN') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_DRAFT_OPEN' USING ERRCODE='PT409';
  END IF;
  SELECT * INTO task FROM public.needs WHERE id=app.need_id FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
  SELECT * INTO app FROM public.marketplace_responses WHERE id=p_application_id AND worker_account_id=aid AND worker_profile_id=p_worker_profile_id FOR SHARE;
  IF NOT FOUND OR app.need_id IS DISTINCT FROM task.id OR app.current_version IS DISTINCT FROM p_expected_application_version
   OR private.accounts_same_world(task.requester_account_id,aid) IS NOT TRUE
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 ELSE
  SELECT * INTO ses FROM private.worker_ai_sessions WHERE account_id=aid AND open_request_id=app.id;
 END IF;
 -- Readback is an observation, never a new Save. Prefer a completed immutable
 -- receipt for this exact application incarnation; do not select unrelated reviews.
 IF ses.conversation_id IS NOT NULL THEN
  SELECT r.* INTO rev FROM private.worker_ai_reviews r
   WHERE r.account_id=aid AND r.conversation_id=ses.conversation_id
    AND (r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
      AND r.envelope#>>'{applicationServiceSource,applicationId}'=app.id::text
      AND r.envelope#>'{applicationServiceSource,applicationVersion}'=to_jsonb(app.current_version)
      AND r.envelope#>>'{applicationServiceSource,needId}'=task.id::text
      OR r.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
      AND EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') p WHERE p->>'reason'=marker))
   ORDER BY EXISTS(SELECT 1 FROM private.worker_ai_saves s WHERE s.account_id=aid AND s.review_id=r.id) DESC,
    r.created_at DESC,r.id DESC LIMIT 1;
  IF FOUND THEN
   typed:=rev.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2';
   source:=rev.envelope->'applicationServiceSource';
   SELECT coalesce(jsonb_agg(p ORDER BY p->>'mode'),'[]'::jsonb) INTO targets
   FROM jsonb_array_elements(rev.envelope->'classificationCandidates') p
   WHERE CASE WHEN typed THEN p->>'categoryId'=source->>'categoryId' AND p->>'service'=source->>'service'
      AND (source->'selectedModes') ? (p->>'mode') ELSE p->>'reason'=marker END;
   prior_modes:=ARRAY(SELECT p->>'mode' FROM jsonb_array_elements(targets) p);
   target:=targets->0;
   IF cardinality(prior_modes) NOT BETWEEN 1 AND 2 OR cardinality(prior_modes)<>(SELECT count(DISTINCT m) FROM unnest(prior_modes) m)
    OR (typed AND source->'selectedModes' IS DISTINCT FROM to_jsonb(prior_modes))
    OR rev.envelope->>'profileId' IS DISTINCT FROM profile.id::text
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO saved FROM private.worker_ai_saves WHERE account_id=aid AND review_id=rev.id;
   IF FOUND THEN
    IF p_prepare AND (NOT typed OR chosen IS DISTINCT FROM prior_modes
      OR source->>'categoryId' IS DISTINCT FROM p_expected_category_id::text OR source->>'service' IS DISTINCT FROM p_expected_service_label
      OR source->>'capacity' IS DISTINCT FROM p_provider_capacity OR source->'previousRevision' IS DISTINCT FROM to_jsonb(p_expected_capacity_revision))
    THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
    v_readback_state:='SAVED';
    IF EXISTS(SELECT 1 FROM private.worker_ai_saves newer WHERE newer.account_id=aid AND newer.review_id<>rev.id
       AND newer.receipt->>'profileId'=profile.id::text AND newer.created_at>=saved.created_at) THEN v_readback_state:='CHANGED';
    ELSIF saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
      AND saved.receipt->>'profileId'=profile.id::text AND saved.receipt->>'accountId'=aid::text
      AND saved.receipt->>'reviewId'=rev.id::text AND saved.client_request_id=app.id
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(targets) selected WHERE NOT EXISTS(
       SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
       JOIN private.work_taxonomy_worker_capabilities cap ON cap.worker_account_id=m.worker_account_id AND cap.category_id=m.category_id
       JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=aid AND b.profile_id=profile.id
        AND b.source_review_id=m.source_review_id AND b.request_key=m.source_request_key AND b.bound_at=m.confirmed_at
       JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=aid AND batch.source_review_id=rev.id
        AND batch.request_key=saved.client_request_id AND batch.purpose='WORKER_CAPABILITY' AND batch.catalog_version=b.catalog_version
       JOIN private.work_taxonomy_categories c ON c.id=m.category_id AND c.state='ESTABLISHED'
       JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope=m.execution_scope
       WHERE m.worker_account_id=aid AND m.category_id::text=selected->>'categoryId' AND m.execution_scope=selected->>'mode'
        AND m.active AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED' AND cap.confirmed_at=m.confirmed_at
        AND cap.updated_at<=m.confirmed_at AND m.source_review_id=rev.id AND m.source_request_key=saved.client_request_id
        AND b.bound_at>=saved.created_at AND batch.plans=rev.envelope->'classificationCandidates'
        AND batch.review_digest=rev.envelope->>'displayedContentDigest'
        AND batch.review_digest=encode(extensions.digest(((rev.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',rev.base_hash))::text,'sha256'),'hex')
        AND batch.result->'requiresBinding'='true'::jsonb
        AND m.handoff IS NOT DISTINCT FROM selected->'handoff' AND selected->>'service'=ANY(profile.skills)
        AND EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice WHERE choice.worker_profile_id=profile.id
         AND choice.worker_account_id=aid AND choice.consent_source='EXPLICIT_PROFILE_REVIEW'
         AND choice.confirmed_at=m.confirmed_at AND m.execution_scope=ANY(choice.modes))
        AND (typed AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
          AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
          AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.result->'items') i
           JOIN private.taxonomy_service_path_witness_v2(c.id,m.execution_scope) w ON w.depth=0 AND w.category_id=c.id AND w.mode_supported
           WHERE i->>'categoryId'=c.id::text AND i->>'service'=selected->>'service' AND i->>'mode'=m.execution_scope
            AND i->'handoff' IS NOT DISTINCT FROM m.handoff AND i->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',c.id,'pathFingerprint',w.path_fingerprint)))
         OR NOT coalesce(typed,false) AND b.result->>'status'='BOUND_WORKER_SERVICES' AND batch.result->>'status'='COMMITTED'
          AND c.label=selected->>'categoryLabel' AND private.taxonomy_category_path_valid_v1(c.id)
          AND to_jsonb(c.parent_id) IS NOT DISTINCT FROM nullif(selected->'categoryParentId','null'::jsonb)
          AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=c.id AND child.state='ESTABLISHED'))
      )) THEN v_readback_state:='CONFIRMED'; END IF;
    RETURN result||jsonb_build_object('state',v_readback_state,'service',target->>'service','mode',target->>'mode','categoryId',target->>'categoryId',
     'handoff',target->'handoff','review',rev.envelope,'selectedModes',to_jsonb(prior_modes));
   END IF;
   IF NOT coalesce(typed,false) THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  END IF;
 END IF;
 -- The task's selected scope comes only from its immutable application
 -- snapshot and the shared signed Need admission predicate, not geography.
 IF app.response_kind IS DISTINCT FROM 'OFFER' OR app.status NOT IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
  OR app.withdrawn_at IS NOT NULL OR app.submitted_at IS NULL OR app.submitted_against_need_revision IS DISTINCT FROM task.revision
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 SELECT to_jsonb(s) INTO snapshot FROM private.response_application_snapshots s
  WHERE s.response_id=app.id AND s.response_version=app.current_version AND s.worker_profile_id=profile.id
   AND s.provider_capacity_category_id=task.category_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 scope:=snapshot->>'execution_scope';
 IF scope IS NULL AND NOT private.taxonomy_need_mixed_declared_v2(task.id) THEN
  SELECT CASE WHEN count(*)=1 THEN min(m) END INTO scope FROM unnest(ARRAY['ON_SITE','REMOTE']) m
   WHERE private.taxonomy_need_scope_admitted_v2(task.id,m) IS TRUE;
 END IF;
 IF scope IS NULL OR private.taxonomy_need_scope_admitted_v2(task.id,scope) IS NOT TRUE THEN
  RAISE EXCEPTION 'APPLICATION_SERVICE_MODE_REQUIRED' USING ERRCODE='22023'; END IF;
 IF p_prepare THEN
  -- Existing open RPC remains the only session producer; rollback on any error.
  IF ses.conversation_id IS NULL THEN
   doc:=public.rpc_open_worker_ai(app.id); cid:=(doc->>'conversationId')::uuid;
   SELECT * INTO ses FROM private.worker_ai_sessions WHERE conversation_id=cid AND account_id=aid FOR UPDATE;
  END IF;
  IF ses.conversation_id IS NULL OR ses.open_request_id IS DISTINCT FROM app.id OR ses.profile_id IS DISTINCT FROM profile.id
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_DRAFT_OPEN' USING ERRCODE='PT409'; END IF;
  PERFORM 1 FROM public.ai_conversations WHERE id=ses.conversation_id AND account_id=aid AND purpose='PROFILE' AND status='OPEN' FOR UPDATE;
  IF NOT FOUND OR ses.safety IS DISTINCT FROM 'ALLOW' OR EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE conversation_id=ses.conversation_id)
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
  SELECT * INTO profile FROM public.app_profiles WHERE id=p_worker_profile_id AND account_id=aid AND kind='WORKER' FOR UPDATE;
  IF NOT FOUND OR profile.profile_status IS DISTINCT FROM 'ACTIVE' THEN RAISE EXCEPTION 'WORKER_PROFILE_RESTRICTED' USING ERRCODE='42501'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||aid::text,0));
  PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 END IF;
 SELECT c.* INTO cat FROM private.work_taxonomy_categories c WHERE c.id=task.category_id AND c.state='ESTABLISHED' AND c.node_kind='SERVICE';
 IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 allowed:=ARRAY(SELECT m.execution_scope FROM private.work_taxonomy_category_modes m WHERE m.category_id=cat.id
  AND m.execution_scope IN ('ON_SITE','REMOTE') ORDER BY m.execution_scope);
 IF NOT coalesce(scope=ANY(allowed),false) THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 IF p_prepare AND (cat.id IS DISTINCT FROM p_expected_category_id OR cat.label IS DISTINCT FROM p_expected_service_label
   OR NOT coalesce(allowed @> chosen,false)) THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 SELECT coalesce(max(d.revision),0) INTO capacity_revision FROM private.provider_capacity_declarations_v1 d WHERE d.account_id=aid AND d.category_id=cat.id;
 SELECT d.capacity INTO capacity FROM private.provider_capacity_declarations_v1 d WHERE d.account_id=aid AND d.category_id=cat.id
  AND d.revision=capacity_revision AND d.revision::text=snapshot->>'provider_capacity_revision' AND d.capacity=snapshot->>'provider_capacity'
  AND d.capacity IN ('PRIVATE','BUSINESS');
 IF p_prepare AND (p_expected_capacity_revision IS DISTINCT FROM capacity_revision OR (capacity IS NOT NULL AND capacity IS DISTINCT FROM p_provider_capacity))
 THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409'; END IF;
 IF EXISTS(SELECT 1 FROM private.provider_service_categories_v1(aid) c WHERE c.category_id=cat.id) THEN
  RAISE EXCEPTION 'APPLICATION_SERVICE_ALREADY_PRESENT' USING ERRCODE='22023'; END IF;
 catalog:=private.taxonomy_catalog_snapshot_v2();
 version:=(catalog#>>'{snapshot,version}')::bigint; fingerprint:=catalog->>'catalogFingerprint';
 IF version IS NULL OR fingerprint IS NULL THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 IF rev.id IS NOT NULL THEN
  IF ses.safety IS DISTINCT FROM 'ALLOW' OR rev.revision IS DISTINCT FROM ses.revision OR rev.base_hash IS DISTINCT FROM private.worker_ai_source_hash(aid)
   OR rev.envelope->'profile' IS DISTINCT FROM ses.candidate OR source->'needRevision' IS DISTINCT FROM to_jsonb(task.revision)
   OR source->>'categoryId' IS DISTINCT FROM cat.id::text OR source->>'service' IS DISTINCT FROM cat.label
   OR source->>'applicationScope' IS DISTINCT FROM scope OR source->'previousRevision' IS DISTINCT FROM to_jsonb(capacity_revision)
   OR (capacity IS NOT NULL AND source->>'capacity' IS DISTINCT FROM capacity)
   OR rev.envelope->>'classificationCatalogFingerprint' IS DISTINCT FROM fingerprint
   OR rev.envelope->'classificationCatalogVersion' IS DISTINCT FROM to_jsonb(version)
   OR NOT EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=ses.conversation_id AND account_id=aid AND status='OPEN' AND purpose='PROFILE')
   OR EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE conversation_id=ses.conversation_id)
   OR (p_prepare AND (chosen IS DISTINCT FROM prior_modes OR source->>'capacity' IS DISTINCT FROM p_provider_capacity))
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
  IF NOT p_prepare OR rev.expires_at>clock_timestamp() THEN
   RETURN result||jsonb_build_object('state',CASE WHEN rev.expires_at>clock_timestamp() THEN 'READY' ELSE 'EXPIRED' END,
    'service',target->>'service','mode',target->>'mode','categoryId',target->>'categoryId','handoff',target->'handoff',
    'review',rev.envelope,'selectedModes',to_jsonb(prior_modes));
  END IF;
 END IF;
 IF NOT p_prepare THEN
  RETURN result||jsonb_build_object('state','NONE','offer',jsonb_build_object('service',cat.label,'categoryId',cat.id,
    'modes',to_jsonb(allowed),'providerCapacity',capacity,'capacityRevision',capacity_revision));
 END IF;
 initial:=private.worker_ai_initial(aid);
 IF ses.base_hash IS DISTINCT FROM private.worker_ai_source_hash(aid) OR jsonb_typeof(initial->'skills') IS DISTINCT FROM 'array'
  OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(initial->'skills') s WHERE private.taxonomy_normalize_v1(s)=private.taxonomy_normalize_v1(cat.label))
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 slots:=private.worker_ai_service_mode_context_v1(aid,ses.conversation_id)->'savedServices';
 IF jsonb_typeof(slots) IS DISTINCT FROM 'array' OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(initial->'skills') s
  WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(slots) old WHERE old->>'service'=s))
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(slots) old WHERE old->>'categoryId'=cat.id::text OR NOT (initial->'skills') ? (old->>'service'))
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF 'ON_SITE'=ANY(chosen) AND jsonb_array_length(private.validate_worker_areas_v1(coalesce(initial->'workAreas','[]'::jsonb)))=0
  AND (char_length(btrim(coalesce(initial#>>'{location,city}','')))<2 OR char_length(btrim(coalesce(initial#>>'{location,operatingCountryCode}','')))<>2)
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_AREA_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF scope='REMOTE' THEN
  SELECT d.handoff INTO handoff FROM public.need_requirement_details d WHERE d.need_id=task.id;
  IF private.taxonomy_handoff_valid_v1(handoff) IS DISTINCT FROM true THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 FOREACH selected_scope IN ARRAY chosen LOOP
  slots:=slots||jsonb_build_array(jsonb_build_object('service',cat.label,'mode',selected_scope,'categoryId',cat.id)
   ||CASE WHEN selected_scope='REMOTE' AND handoff IS NOT NULL THEN jsonb_build_object('handoff',handoff) ELSE '{}'::jsonb END);
 END LOOP;
 doc:=jsonb_set(initial,'{skills}',(initial->'skills')||jsonb_build_array(cat.label));
 IF jsonb_array_length(doc->'skills')>12 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_LIMIT' USING ERRCODE='22023'; END IF;
 IF ses.candidate IS DISTINCT FROM initial AND (rev.id IS NULL OR ses.candidate IS DISTINCT FROM doc)
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_DRAFT_CHANGED' USING ERRCODE='PT409'; END IF;
 FOR item IN SELECT s FROM jsonb_array_elements(slots) s ORDER BY s->>'service',s->>'mode' LOOP
  plans:=plans||jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',version,'catalogFingerprint',fingerprint,
    'action','REUSE_EXISTING','service',item->>'service','mode',item->>'mode','categoryId',item->>'categoryId')
    ||CASE WHEN item?'handoff' THEN jsonb_build_object('handoff',item->'handoff') ELSE '{}'::jsonb END);
  modes:=modes||jsonb_build_array(jsonb_build_object('service',item->>'service','mode',item->>'mode'));
 END LOOP;
 PERFORM private.taxonomy_validate_capture_v2(jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY','catalogVersion',version,
  'catalogFingerprint',fingerprint,'proposals',(SELECT jsonb_agg(p-'handoff' ORDER BY ord) FROM jsonb_array_elements(plans) WITH ORDINALITY x(p,ord))),
  'WORKER_CAPABILITY',modes);
 UPDATE private.worker_ai_sessions SET candidate=doc,revision=revision+1 WHERE conversation_id=ses.conversation_id AND candidate IS DISTINCT FROM doc;
 SELECT * INTO ses FROM private.worker_ai_sessions WHERE conversation_id=ses.conversation_id;
 rev.id:=extensions.gen_random_uuid(); rev.expires_at:=clock_timestamp()+interval '15 minutes';
 source:=jsonb_build_object('schema','APPLICATION_SERVICE_SOURCE_V2','applicationId',app.id,'applicationVersion',app.current_version,
  'needId',task.id,'needRevision',task.revision,'categoryId',cat.id,'service',cat.label,'applicationScope',scope,
  'selectedModes',to_jsonb(chosen),'capacity',p_provider_capacity,'previousRevision',capacity_revision);
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',rev.id,'conversationId',ses.conversation_id,
  'accountId',aid,'profileId',profile.id,'revision',ses.revision,'profile',ses.candidate,'activate',false,'missingRequired','[]'::jsonb,'canAccept',true,
  'expiresAt',rev.expires_at,'classificationState','READY','classificationCatalogSchema','CATALOG_TREE_V2',
  'classificationCandidates',plans,'reviewedServiceModes',modes,'classificationCatalogVersion',version,'classificationCatalogFingerprint',fingerprint,
  'equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1','workAreaPolicy','SIGNED_WORK_AREAS_V1','applicationServiceSource',source);
 doc:=private.worker_provider_capacity_review_v1(aid,ses.conversation_id,doc);
 IF doc->'canAccept' IS DISTINCT FROM 'true'::jsonb OR doc->'missingRequired' IS DISTINCT FROM '[]'::jsonb
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedProviderCapacities') d
    WHERE d->>'service' IS DISTINCT FROM cat.label
      AND d->>'capacity' IS DISTINCT FROM private.provider_service_capacity_snapshot_v1(aid,(d->>'categoryId')::uuid)->>'capacity')
 THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',ses.base_hash))::text,'sha256'),'hex'));
 INSERT INTO private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 VALUES(rev.id,aid,ses.conversation_id,ses.revision,ses.base_hash,doc,rev.expires_at);
 SELECT p INTO target FROM jsonb_array_elements(plans) p WHERE p->>'categoryId'=cat.id::text ORDER BY p->>'mode' LIMIT 1;
 RETURN result||jsonb_build_object('state','READY','service',cat.label,'mode',target->>'mode','categoryId',cat.id,
  'handoff',target->'handoff','review',doc,'selectedModes',to_jsonb(chosen));
END $function$;
REVOKE ALL ON FUNCTION public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text) TO authenticated;

COMMIT;
