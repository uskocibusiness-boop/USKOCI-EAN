-- SOURCE ONLY: exact rollback for taxonomy semantic cleanup and V1 triage retirement.
-- Use only inside the single reviewed R10 cutover rollback, after WI62 and Worker rollback.
-- Bodies and ACLs are pinned to supabase/schema/current/manifest.json; no DEV application here.
DO $source_only$ BEGIN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_SOURCE_ONLY_R10_REQUIRED'; END $source_only$;
BEGIN;
DO $preflight$ BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_OWNER_REQUIRED'; END IF;
 IF to_regclass('private.work_taxonomy_pending_control_v1') IS NULL OR to_regclass('private.work_taxonomy_pending_reviews_v1') IS NULL OR to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') IS NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_ORDER_INVALID'; END IF;
 IF md5(pg_get_functiondef('private.worker_remote_review_ready_v1(jsonb)'::regprocedure)) IS DISTINCT FROM '131796d67f0451c68760806e6b385a2b'
  OR md5(pg_get_functiondef('private.closure_source_digest_v5()'::regprocedure)) IS DISTINCT FROM '78f2a63e5594ad5feb30265d04e8a33e'
  OR md5(pg_get_functiondef('private.closure_erasure_program_digest_v5()'::regprocedure)) IS DISTINCT FROM '54105411b9d605f3e0b071ed0e0b635f'
 THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_R10_ORDER_MISMATCH'; END IF;
 -- The original 147-entry R10 source digest is temporarily NULL until the
 -- four retired signatures below are restored. In that exact closed-gate
 -- interval retention_ai_source_ready() is NULL, not TRUE.
 IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS TRUE
  OR (private.retention_ai_source_ready() IS NULL AND private.closure_source_digest_v5() IS NOT NULL)
 THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_R10_GATES_OPEN'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_worker_scoped_preview_service(text,text)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: public.rpc_taxonomy_worker_scoped_preview_service(text,text)'; END IF;
 IF to_regprocedure('private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])'; END IF;
 IF to_regprocedure('private.taxonomy_existing_ai_category_preview_v1(text,text,text[])') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: private.taxonomy_existing_ai_category_preview_v1(text,text,text[])'; END IF;
 IF to_regprocedure('private.taxonomy_worker_scoped_capability_preview_v1(text,text)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: private.taxonomy_worker_scoped_capability_preview_v1(text,text)'; END IF;
 IF to_regprocedure('private.taxonomy_preview_v1(text)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: private.taxonomy_preview_v1(text)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_approve_admission(uuid,text,text)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: public.rpc_taxonomy_approve_admission(uuid,text,text)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_commit_admission_service(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: public.rpc_taxonomy_commit_admission_service(uuid)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)'; END IF;
 IF to_regprocedure('private.taxonomy_register_low_risk_v1(text,text,boolean)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: private.taxonomy_register_low_risk_v1(text,text,boolean)'; END IF;
 IF to_regprocedure('private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)'; END IF;
 IF to_regclass('private.work_taxonomy_turn_hints_resolved_v1') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: private.work_taxonomy_turn_hints_resolved_v1'; END IF;
 IF to_regprocedure('private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)'; END IF;
 IF to_regprocedure('private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)'; END IF;
 IF to_regprocedure('private.taxonomy_risk_triage_v1(text)') IS NOT NULL THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_RETIRED_PRESENT: private.taxonomy_risk_triage_v1(text)'; END IF;
 IF to_regprocedure('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)'))) IS DISTINCT FROM '7c1e67c8f2411914d2881fcd523f1f01' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)')) IS DISTINCT FROM '{postgres=X/postgres}' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_POSTIMAGE_MISMATCH: private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)'))) IS DISTINCT FROM '9bb570b0ae665cea68632eccd6d0c516' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_POSTIMAGE_MISMATCH: public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)'; END IF;
 IF to_regprocedure('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'))) IS DISTINCT FROM 'd97efd18e450f9983838162586d18923' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)')) IS DISTINCT FROM '{postgres=X/postgres}' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_POSTIMAGE_MISMATCH: private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'; END IF;
 IF to_regprocedure('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)'))) IS DISTINCT FROM '18841c7815d7fe6d5dd045d20f24fe64' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)')) IS DISTINCT FROM '{postgres=X/postgres}' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_POSTIMAGE_MISMATCH: private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)'; END IF;
 IF to_regprocedure('private.taxonomy_catalog_snapshot_v2()') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_catalog_snapshot_v2()'))) IS DISTINCT FROM '2da320be09d2d64d6cace898db035967'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_catalog_snapshot_v2()')) IS DISTINCT FROM 'postgres'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_catalog_snapshot_v2()')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_SNAPSHOT_POSTIMAGE_MISMATCH'; END IF;
 -- Restoring the old reader cannot strand names it used to reject. The final
 -- cutover must undo/dispose of such test data before this definition rollback.
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_categories
   WHERE state='ESTABLISHED' AND lower(label) IN ('ostalo','остало'))
 THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_CATALOG_DATA_INCOMPATIBLE'; END IF;
END $preflight$;
-- private.taxonomy_risk_triage_v1__04db07c98c7ffbd6.sql md5 a6736188c3d61a12bb47df00b969d0e1
CREATE OR REPLACE FUNCTION private.taxonomy_risk_triage_v1(p_label text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_key text;
BEGIN
 v_key:=private.taxonomy_normalize_v1(p_label);
 -- Screening is not semantic classification or proof of safety. Apply the
 -- enabled server rules before ambiguity checks so broad or single-word
 -- labels cannot hide a regulated/prohibited meaning behind CLARIFY.
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_risk_rules
            WHERE enabled AND decision='BLOCKED' AND v_key ~ pattern)
 THEN RETURN 'BLOCKED'; END IF;
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_risk_rules
            WHERE enabled AND decision='REVIEW_REQUIRED' AND v_key ~ pattern)
 THEN RETURN 'REVIEW_REQUIRED'; END IF;
 IF p_label IS NULL OR char_length(btrim(p_label)) NOT BETWEEN 3 AND 120
    OR p_label ~ '[<>{}\\]' OR p_label ~ '[[:cntrl:]]'
    OR v_key IS NULL OR char_length(v_key)<3 OR v_key !~ '^[[:alnum:]]'
    OR v_key !~ '[[:alpha:]]' THEN
   RETURN 'NEEDS_CLARIFICATION';
 END IF;
 -- ROOT MASTER 09.12.2026 (tačka 31): safety is the enabled risk-rule table and input validity above; whether a
 -- name is too vague is Gemini's semantic decision (NEEDS_CLARIFICATION/AMBIGUOUS), not a hardcoded word list.
 -- Only a catch-all node stays structurally refused: the catalog has no Ostalo/Razno/anything bucket.
 IF v_key ~ '(^|[[:space:]])(ostalo|drugo|razno|sve|svasta)($|[[:space:]])' OR v_key IN ('bilo sta','bilo sto')
 THEN RETURN 'NEEDS_CLARIFICATION'; END IF;
 -- Natural noun phrases (3D stampa, casovi engleskog, setnja pasa) must not
 -- depend on the first word being in a small Serbian action-verb allowlist.
 -- Existing model semantic/safety review and owner-signed Save are still
 -- required. A candidate result grants no competence or catalog authority.
 RETURN 'LOW_RISK_CANDIDATE';
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_risk_triage_v1(text) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_risk_triage_v1(text) TO postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_risk_triage_v1(text) TO service_role;
-- private.taxonomy_preview_v1__7427de4ded4929e4.sql md5 621eecb4c5c3493212aa5eb6a347d7a6
CREATE OR REPLACE FUNCTION private.taxonomy_preview_v1(p_label text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_key text;
 v_risk text;
 v_ids uuid[];
 v_version bigint;
 v_auto_enabled boolean;
BEGIN
 IF p_label IS NULL OR char_length(btrim(p_label)) NOT BETWEEN 3 AND 120
    OR p_label ~ '[<>{}\\]' OR p_label ~ '[[:cntrl:]]'
 THEN RETURN jsonb_build_object('action','CLARIFY','reason','INVALID_LABEL',
                                'notificationAuthority','NONE'); END IF;
 v_key:=private.taxonomy_normalize_v1(p_label);
 v_risk:=private.taxonomy_risk_triage_v1(p_label);
 IF v_risk='BLOCKED' THEN
  RETURN jsonb_build_object('action','REJECT','reason','PROHIBITED_WORK',
                            'notificationAuthority','NONE');
 ELSIF v_risk='REVIEW_REQUIRED' THEN
  RETURN jsonb_build_object('action','SAFETY_REVIEW','reason','REGULATED_OR_RISKY_WORK',
                            'notificationAuthority','NONE');
 END IF;
 -- Do not use a narrow action-verb vocabulary to hide ALREADY ESTABLISHED work.
 -- Only exact registered category identity or a STORED alias may bypass it.
 -- Semantic/meaning hints are considered only for independently low-risk labels.
 SELECT catalog_version,auto_registration_enabled
 INTO v_version,v_auto_enabled
 FROM private.work_taxonomy_control WHERE singleton=true;
 IF NOT FOUND THEN
  RETURN jsonb_build_object('action','UNAVAILABLE','reason','CATALOG_UNAVAILABLE',
                            'notificationAuthority','NONE');
 END IF;
 SELECT array_agg(DISTINCT t.category_id)
 INTO v_ids FROM (
   SELECT c.id AS category_id FROM private.work_taxonomy_categories c
    WHERE c.canonical_key=v_key AND c.state<>'RETIRED'
   UNION
   SELECT a.category_id FROM private.work_taxonomy_aliases a
   JOIN private.work_taxonomy_categories c
     ON c.id=a.category_id
   WHERE a.normalized_key=v_key AND c.state<>'RETIRED'
   UNION
   SELECT unnest(private.taxonomy_service_meaning_ids_v1(p_label))
   WHERE v_risk='LOW_RISK_CANDIDATE'
 ) t;
 IF coalesce(cardinality(v_ids),0)>1 THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','AMBIGUOUS_ALIAS_COLLISION',
                             'catalogVersion',v_version,'notificationAuthority','NONE');
 END IF;
 IF coalesce(cardinality(v_ids),0)=1 THEN
   RETURN jsonb_build_object('action','REUSE_EXISTING','categoryId',v_ids[1],
                             'catalogVersion',v_version,'requiresRequesterReview',true,
                             'notificationAuthority','NONE');
 END IF;
 IF v_risk<>'LOW_RISK_CANDIDATE' THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','WORK_MEANING_UNCLEAR',
                             'notificationAuthority','NONE');
 END IF;
 IF private.taxonomy_service_needs_disambiguation_v1(p_label) THEN
   RETURN jsonb_build_object('action','CLARIFY',
                             'reason','POSSIBLE_EXISTING_SERVICE',
                             'catalogVersion',v_version,
                             'notificationAuthority','NONE');
 END IF;
 -- Candidate ID is never invented by the model or this preview.
 -- This preview cannot commit even if the operator enables auto-registration.
 RETURN jsonb_build_object(
   'action','PROPOSE_AUTO_PROVISIONAL',
   'normalizedKey',v_key,'catalogVersion',v_version,
   'requiresRequesterReview',true,'requiresServerAdmission',true,
   'registrationEnabled',v_auto_enabled,'notificationAuthority','NONE');
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_preview_v1(text) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_preview_v1(text) TO postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_preview_v1(text) TO service_role;
-- private.taxonomy_register_low_risk_v1__faafbe52fd245b51.sql md5 e923f45d281d6f73b7b245997213679c
CREATE OR REPLACE FUNCTION private.taxonomy_register_low_risk_v1(p_label text, p_policy_decision text, p_requester_reviewed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_key text;
 v_id uuid;
 v_version bigint;
 v_hourly_cap integer;
 v_inserted integer;
 v_alias_owner uuid;
 v_existing_ids uuid[];
BEGIN
 IF NOT EXISTS (SELECT 1 FROM private.work_taxonomy_control
                WHERE singleton AND auto_registration_enabled) THEN
   RAISE EXCEPTION 'TAXONOMY_AUTO_REGISTRATION_DISABLED';
 END IF;
 IF p_policy_decision IS DISTINCT FROM 'LOW_RISK_VERIFIED'
    OR p_requester_reviewed IS DISTINCT FROM true THEN
   RAISE EXCEPTION 'TAXONOMY_ADMISSION_REFUSED';
 END IF;
 IF p_label IS NULL OR char_length(btrim(p_label)) NOT BETWEEN 3 AND 120
    OR p_label ~ '[<>{}\\]' OR p_label ~ '[[:cntrl:]]'
    OR p_label !~ '^[[:alpha:][:digit:]]'
 THEN RAISE EXCEPTION 'TAXONOMY_INVALID_LABEL'; END IF;
 v_key := private.taxonomy_normalize_v1(p_label);
 IF v_key IN ('ostalo','drugo','razno') OR char_length(v_key) < 3 THEN
   RAISE EXCEPTION 'TAXONOMY_AMBIGUOUS_LABEL';
 END IF;
 -- A caller-provided risk decision NEVER suffices for admission.
 IF private.taxonomy_risk_triage_v1(p_label) = 'BLOCKED' THEN
   RAISE EXCEPTION 'TAXONOMY_UNSAFE_LABEL';
 ELSIF private.taxonomy_risk_triage_v1(p_label) <> 'LOW_RISK_CANDIDATE' THEN
   RAISE EXCEPTION 'TAXONOMY_REVIEW_REQUIRED';
 END IF;
 -- A short-lived lock serializes admission, version and rate budget.
 SELECT catalog_version,max_auto_creates_per_hour
 INTO STRICT v_version,v_hourly_cap
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'TAXONOMY_LEGACY_REGISTRATION_RETIRED' USING errcode='42501'; END IF;
 -- Identity reuse MUST be consistent with cross-locale preview. Never
 -- create a new ID when an alias in another script/locale already identifies it.
 SELECT array_agg(DISTINCT t.category_id) INTO v_existing_ids FROM (
   SELECT c.id AS category_id FROM private.work_taxonomy_categories c
    WHERE c.canonical_key=v_key AND c.state<>'RETIRED'
   UNION
   SELECT a.category_id FROM private.work_taxonomy_aliases a
   JOIN private.work_taxonomy_categories c ON c.id=a.category_id
    WHERE a.normalized_key=v_key AND c.state<>'RETIRED'
   UNION
   SELECT unnest(private.taxonomy_service_meaning_ids_v1(p_label))
 ) t;
 IF coalesce(cardinality(v_existing_ids),0)>1 THEN
   RAISE EXCEPTION 'TAXONOMY_ALIAS_COLLISION';
 END IF;
 v_id:=v_existing_ids[1];
 IF v_id IS NOT NULL THEN
   INSERT INTO private.work_taxonomy_audit
     (action,category_id,normalized_key,catalog_version)
   VALUES ('EXISTING_REUSED',v_id,v_key,v_version);
   RETURN jsonb_build_object('action','REUSE_EXISTING','categoryId',v_id,
           'catalogVersion',v_version,'notificationAuthority','NONE');
 END IF;
 -- The task may mention a different ROOM/PROJECT SCOPE for a known
 -- service. An unverified scope is NOT automatically a new work kind.
 -- Refuse and request clarification, rather than pollute the category catalog.
 IF private.taxonomy_service_needs_disambiguation_v1(p_label) THEN
   RAISE EXCEPTION 'TAXONOMY_POSSIBLE_EXISTING_SERVICE';
 END IF;
 -- Reusing aliases is always allowed; only new identities consume budget.
 -- The lock above makes concurrent rate accounting serial and deterministic.
 IF (SELECT count(*) FROM private.work_taxonomy_categories
     WHERE created_at > now() - interval '1 hour') >= v_hourly_cap THEN
   RAISE EXCEPTION 'TAXONOMY_AUTO_RATE_LIMITED';
 END IF;
 INSERT INTO private.work_taxonomy_categories
   (canonical_key,label,source,catalog_version)
 VALUES (v_key,btrim(p_label),'AI_REVIEWED',v_version + 1)
 ON CONFLICT(canonical_key) DO NOTHING
 RETURNING id INTO v_id;
 GET DIAGNOSTICS v_inserted = ROW_COUNT;
 IF v_inserted = 0 THEN
   SELECT id INTO STRICT v_id
   FROM private.work_taxonomy_categories
   WHERE canonical_key=v_key AND state <> 'RETIRED';
 ELSE
   UPDATE private.work_taxonomy_control
     SET catalog_version=v_version + 1,updated_at=now() WHERE singleton;
   v_version := v_version + 1;
 END IF;
 -- Unique alias assignment cannot silently rebind a term to another category.
 INSERT INTO private.work_taxonomy_aliases(category_id,locale,label)
 VALUES (v_id,'sr',btrim(p_label)) ON CONFLICT(locale,normalized_key) DO NOTHING;
 SELECT category_id INTO v_alias_owner FROM private.work_taxonomy_aliases
  WHERE locale='sr' AND normalized_key=v_key;
 IF v_alias_owner IS DISTINCT FROM v_id THEN
   RAISE EXCEPTION 'TAXONOMY_ALIAS_COLLISION';
 END IF;
 INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version)
 VALUES (CASE WHEN v_inserted=1 THEN 'AUTO_CREATED' ELSE 'EXISTING_REUSED' END,
         v_id,v_key,v_version);
 RETURN jsonb_build_object(
   'action',CASE WHEN v_inserted=1 THEN 'CREATE_AUTO_PROVISIONAL'
                 ELSE 'REUSE_EXISTING' END,
   'categoryId',v_id,'catalogVersion',v_version,
   'notificationAuthority','NONE');
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_register_low_risk_v1(text,text,boolean) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_register_low_risk_v1(text,text,boolean) TO postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_register_low_risk_v1(text,text,boolean) TO service_role;
-- private.taxonomy_resolve_turn_catalog_v1__b14b70000a7b4e0e.sql md5 d814157d31f569f59b8f15026e89a958
CREATE OR REPLACE FUNCTION private.taxonomy_resolve_turn_catalog_v1(p_hint_id uuid, p_input_digest text, p_anchors jsonb, p_safety text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE h private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 p jsonb;a jsonb;item jsonb;items jsonb:='[]'::jsonb;result jsonb;
 c private.work_taxonomy_categories%ROWTYPE;anchor_id uuid;parent uuid;category uuid;
 version bigint;label text;key text;mode text;action text;identity text;reason text;
 i integer;j integer;matches integer;last_step integer;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'TURN_CATALOG_DENIED' USING errcode='42501'; END IF;
 SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1 WHERE id=p_hint_id FOR UPDATE;
 IF NOT FOUND OR p_input_digest IS NULL OR p_input_digest !~ '^[0-9a-f]{64}$'
 OR jsonb_typeof(p_anchors) IS DISTINCT FROM 'array' OR jsonb_array_length(p_anchors)>384 THEN
  RAISE EXCEPTION 'TURN_CATALOG_INVALID' USING errcode='22023'; END IF;
 PERFORM private.closure_assert_open(h.account_id);
 IF h.catalog_resolution IS NOT NULL THEN
  IF h.catalog_resolution->>'inputDigest' IS DISTINCT FROM p_input_digest THEN
   RAISE EXCEPTION 'TURN_CATALOG_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  RETURN h.catalog_resolution;
 END IF;
 -- An ordinary CLARIFY question is not a safety concern. REVIEW/BLOCK (and any
 -- unknown value) stay deferred; per-label risk triage below remains the gate.
 IF p_safety IS NULL OR p_safety NOT IN('ALLOW','CLARIFY') THEN
  result:=jsonb_build_object('state','DEFERRED','inputDigest',p_input_digest,'code','SAFETY_UNRESOLVED');
 ELSE
  BEGIN
   SELECT catalog_version INTO version FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'TURN_LEGACY_CATALOG_RETIRED' USING errcode='42501'; END IF;
   IF version IS NULL OR version<h.catalog_version THEN
    RAISE EXCEPTION 'CATALOG_CHANGED' USING errcode='PT409'; END IF;
   -- Anchors are derived by Edge from its verified snapshot, not the model.
   FOR a IN SELECT value FROM jsonb_array_elements(p_anchors) LOOP
    IF jsonb_typeof(a) IS DISTINCT FROM 'object' OR NOT(a ?& array['categoryId','label','parentId'])
    OR a-array['categoryId','label','parentId']<>'{}'::jsonb THEN
     RAISE EXCEPTION 'TURN_CATALOG_INVALID_ANCHOR' USING errcode='22023'; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories node
     WHERE node.id::text=a->>'categoryId' AND node.state='ESTABLISHED'
      AND to_jsonb(node.label)=a->'label'
      AND coalesce(to_jsonb(node.parent_id),'null'::jsonb)=a->'parentId'
      AND private.taxonomy_turn_category_identity_v1(node.id) IS NOT NULL) THEN
     RAISE EXCEPTION 'CATALOG_CHANGED' USING errcode='PT409'; END IF;
   END LOOP;
   FOR i IN 0..jsonb_array_length(h.proposals)-1 LOOP
    p:=h.proposals->i;mode:=p->>'mode';action:=p->>'action';
    key:=private.taxonomy_normalize_v1(p->>'service');
    IF private.taxonomy_risk_triage_v1(p->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE' THEN
     RAISE EXCEPTION 'CATALOG_SAFETY' USING errcode='PT409'; END IF;
    anchor_id:=CASE WHEN action IN('REUSE_EXISTING','EXTEND_MODE') THEN (p->>'categoryId')::uuid
      WHEN action='CREATE_CHILD' THEN (p->>'parentId')::uuid END;
    IF anchor_id IS NOT NULL THEN
     SELECT count(*) INTO matches FROM jsonb_array_elements(p_anchors) x
      WHERE x->>'categoryId'=anchor_id::text;
     IF matches<>1 THEN RAISE EXCEPTION 'TURN_CATALOG_ANCHOR_MISSING' USING errcode='22023'; END IF;
    END IF;
    IF action IN('REUSE_EXISTING','EXTEND_MODE') THEN
     category:=anchor_id;
     SELECT * INTO c FROM private.work_taxonomy_categories WHERE id=category AND state='ESTABLISHED';
     IF NOT FOUND OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
       WHERE child.parent_id=c.id AND child.state='ESTABLISHED') THEN
      RAISE EXCEPTION 'CATALOG_CHANGED' USING errcode='PT409'; END IF;
     IF private.taxonomy_risk_triage_v1(c.label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE' THEN
      RAISE EXCEPTION 'CATALOG_SAFETY' USING errcode='PT409'; END IF;
     -- A natural synonym need not be stored as a global alias. An explicit
     -- conflicting canonical identity is not permission to merge two services.
     IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories other WHERE other.state<>'RETIRED'
       AND other.id<>category AND (other.canonical_key=key OR EXISTS(
        SELECT 1 FROM private.work_taxonomy_aliases alias WHERE alias.category_id=other.id AND alias.normalized_key=key))) THEN
      RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
     IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
       WHERE m.category_id=category AND m.execution_scope=mode) THEN
      IF action<>'EXTEND_MODE' THEN RAISE EXCEPTION 'MODE_UNRESOLVED' USING errcode='PT409'; END IF;
      UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
       WHERE singleton RETURNING catalog_version INTO version;
      INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
       VALUES(category,mode,'TURN_CATALOG_V1');
      INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
       VALUES('CORRECTED',category,c.canonical_key,version,'TURN_CATALOG_V1:'||h.id::text);
     END IF;
    ELSIF action IN('CREATE_CHILD','CREATE_NEW_BRANCH') THEN
     parent:=anchor_id;last_step:=jsonb_array_length(p->'proposedPath')-1;
     IF last_step NOT BETWEEN 0 AND 11 OR private.taxonomy_normalize_v1(p->'proposedPath'->>last_step) IS DISTINCT FROM key THEN
      RAISE EXCEPTION 'TURN_CATALOG_INVALID_PATH' USING errcode='22023'; END IF;
     FOR j IN 0..last_step LOOP
      label:=btrim(p->'proposedPath'->>j);key:=private.taxonomy_normalize_v1(label);
      IF jsonb_typeof(p->'proposedPath'->j) IS DISTINCT FROM 'string'
       OR char_length(label) NOT BETWEEN 3 AND 120 OR label ~ '[<>{}\\]' OR label ~ '[[:cntrl:]]'
       OR char_length(key) NOT BETWEEN 3 AND 160 OR key !~ '[[:alpha:]]'
       OR private.taxonomy_risk_triage_v1(label) IN('BLOCKED','REVIEW_REQUIRED')
       OR (j=last_step AND private.taxonomy_risk_triage_v1(label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE') THEN
       RAISE EXCEPTION 'CATALOG_SAFETY' USING errcode='PT409'; END IF;
      IF EXISTS(SELECT 1 FROM private.work_taxonomy_aliases alias WHERE alias.normalized_key=key) THEN
       RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
      SELECT * INTO c FROM private.work_taxonomy_categories WHERE canonical_key=key FOR UPDATE;
      IF FOUND THEN
       IF c.state<>'ESTABLISHED' OR c.parent_id IS DISTINCT FROM parent THEN
        RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
       category:=c.id;
       IF j=last_step AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
         WHERE m.category_id=category AND m.execution_scope=mode) THEN
        -- BOTH within this turn, or a concurrent creation after the snapshot.
        -- An older known category needs the explicit EXTEND_MODE action.
        IF c.catalog_version<=h.catalog_version THEN
         RAISE EXCEPTION 'MODE_UNRESOLVED' USING errcode='PT409'; END IF;
        UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
         WHERE singleton RETURNING catalog_version INTO version;
        INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
         VALUES(category,mode,'TURN_CATALOG_V1');
        INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
         VALUES('CORRECTED',category,key,version,'TURN_CATALOG_V1:'||h.id::text);
       END IF;
      ELSE
       UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
        WHERE singleton RETURNING catalog_version INTO version;
       INSERT INTO private.work_taxonomy_categories(canonical_key,label,parent_id,state,source,catalog_version)
        VALUES(key,label,parent,'ESTABLISHED','AI_REVIEWED',version) RETURNING id INTO category;
       INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
        VALUES(category,mode,'TURN_CATALOG_V1');
       INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
        VALUES('AUTO_CREATED',category,key,version,'TURN_CATALOG_V1:'||h.id::text);
      END IF;
      parent:=category;
     END LOOP;
    ELSE RAISE EXCEPTION 'TURN_CATALOG_INVALID_ACTION' USING errcode='22023'; END IF;
    IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=category AND child.state='ESTABLISHED') THEN
     RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
    FOR j IN 0..jsonb_array_length(items)-1 LOOP
     item:=items->j;
     IF (private.taxonomy_normalize_v1(h.proposals->j->>'service')=private.taxonomy_normalize_v1(p->>'service')
          AND item->>'categoryId'<>category::text)
       OR (item->>'categoryId'=category::text AND h.proposals->j->>'mode'=mode
         AND NOT (
          -- Distinct reviewed offers may share one existing worker capability.
          -- Every original label has already passed independent risk triage.
          h.purpose IS NOT DISTINCT FROM 'WORKER_CAPABILITY'
          AND action IS NOT DISTINCT FROM 'REUSE_EXISTING'
          AND h.proposals->j->>'action' IS NOT DISTINCT FROM 'REUSE_EXISTING'
          AND private.taxonomy_normalize_v1(h.proposals->j->>'service')
              IS DISTINCT FROM private.taxonomy_normalize_v1(p->>'service')
          AND h.proposals->j->'handoff' IS NOT DISTINCT FROM p->'handoff'
         )) THEN
      RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
    END LOOP;
    identity:=private.taxonomy_turn_category_identity_v1(category);
    IF identity IS NULL THEN RAISE EXCEPTION 'CATALOG_CHANGED' USING errcode='PT409'; END IF;
    items:=items||jsonb_build_array(jsonb_build_object('categoryId',category,'identity',identity));
   END LOOP;
   -- A later path in this same response must not turn an earlier service into
   -- a grouping node. Roll the entire catalog batch back on that conflict.
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(items) x JOIN private.work_taxonomy_categories child
      ON child.parent_id=(x->>'categoryId')::uuid AND child.state='ESTABLISHED') THEN
    RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
   result:=jsonb_build_object('state','RESOLVED','inputDigest',p_input_digest,'catalogVersion',version,'items',items);
  EXCEPTION WHEN SQLSTATE 'PT409' THEN
   GET STACKED DIAGNOSTICS reason=MESSAGE_TEXT;
   IF reason NOT IN('CATALOG_CHANGED','CATALOG_CONFLICT','CATALOG_SAFETY','MODE_UNRESOLVED') THEN RAISE; END IF;
   -- This subtransaction rolls back every catalog write, but keeps the owned
   -- dialogue and captured decision. Never spend another Gemini call here.
   result:=jsonb_build_object('state','DEFERRED','inputDigest',p_input_digest,'code',reason);
  END;
 END IF;
 UPDATE private.work_taxonomy_gemini_turn_hints_v1 SET catalog_resolution=result WHERE id=h.id;
 RETURN result;
END $function$;
REVOKE ALL ON FUNCTION private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text) TO postgres;
-- private.taxonomy_resolved_turn_proposals_v1__e31a4262839dd4b0.sql md5 18d93f4c4efe56bf6e7b8fd1acaf4fea
CREATE OR REPLACE FUNCTION private.taxonomy_resolved_turn_proposals_v1(h private.work_taxonomy_gemini_turn_hints_v1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE version bigint;i integer;p jsonb;item jsonb;v_category_id uuid;answer jsonb:='[]'::jsonb;
BEGIN
 -- V1 readers must not reinterpret a V2 proposal as a resolved leaf ID.
 IF h.proposals#>>'{0,schema}'='CATALOG_PROPOSAL_V2' THEN RETURN '[]'::jsonb; END IF;
 IF h.catalog_resolution IS NULL THEN RETURN h.proposals; END IF;
 IF h.catalog_resolution->>'state' IS DISTINCT FROM 'RESOLVED'
 OR jsonb_array_length(h.catalog_resolution->'items') IS DISTINCT FROM jsonb_array_length(h.proposals) THEN RETURN '[]'::jsonb; END IF;
 SELECT catalog_version INTO version FROM private.work_taxonomy_control WHERE singleton;
 IF version IS NULL THEN RETURN '[]'::jsonb; END IF;
 FOR i IN 0..jsonb_array_length(h.proposals)-1 LOOP
  p:=h.proposals->i;item:=h.catalog_resolution->'items'->i;v_category_id:=(item->>'categoryId')::uuid;
  IF private.taxonomy_turn_category_identity_v1(v_category_id) IS DISTINCT FROM item->>'identity'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=v_category_id AND m.execution_scope=p->>'mode')
   OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=v_category_id AND child.state='ESTABLISHED')
   OR private.taxonomy_risk_triage_v1(p->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id=v_category_id
      AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE') THEN RETURN '[]'::jsonb; END IF;
  answer:=answer||jsonb_build_array(p||jsonb_build_object('action','REUSE_EXISTING','categoryId',v_category_id,
   'parentId','','proposedPath','[]'::jsonb,'catalogVersion',version));
 END LOOP;
 RETURN answer;
END $function$;
REVOKE ALL ON FUNCTION private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1) TO postgres;
-- Restore the exact V1 reader only after its helper is back in place.
CREATE VIEW private.work_taxonomy_turn_hints_resolved_v1 WITH (security_invoker=true) AS
 SELECT id, purpose, account_id, conversation_id, client_request_id, turn_id,
  attempt_id, source_fingerprint,
  CASE WHEN catalog_resolution IS NOT NULL
   THEN (SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton)
   ELSE catalog_version END AS catalog_version,
  private.taxonomy_resolved_turn_proposals_v1(h.*) AS proposals,
  payload_digest, created_at, catalog_resolution
 FROM private.work_taxonomy_gemini_turn_hints_v1 h;
REVOKE ALL ON private.work_taxonomy_turn_hints_resolved_v1 FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT ALL ON private.work_taxonomy_turn_hints_resolved_v1 TO postgres;
-- private.taxonomy_review_exact_projection_v1__b7b7dc4eb4c34699.sql md5 094cfe33485fb920faa2ced366d458c5
CREATE OR REPLACE FUNCTION private.taxonomy_review_exact_projection_v1(p_purpose text, p_services jsonb, p_service_modes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_version bigint;v_fingerprint text;v_after text;v_version_after bigint;
 v_item jsonb;v_service text;v_mode text;v_key text;v_identity text;
 v_services text[]:=ARRAY[]::text[];v_modes text[]:=ARRAY[]::text[];
 v_refs text[]:=ARRAY[]::text[];v_plan jsonb;v_results jsonb:='[]'::jsonb;
 v_visible jsonb:='[]'::jsonb;v_reviewed_modes jsonb:='[]'::jsonb;
 v_category uuid;v_matches integer;v_idx integer;v_service_key text;v_scope_count integer;
 v_status text:='READY';
BEGIN
 IF p_purpose IS NULL OR p_purpose NOT IN ('WORKER_CAPABILITY','NEED_SERVICE')
    OR jsonb_typeof(p_services) IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_services) NOT BETWEEN 1 AND 100
    OR jsonb_typeof(p_service_modes) IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_service_modes) NOT BETWEEN 1 AND 200
    OR pg_column_size(p_services)>32768 OR pg_column_size(p_service_modes)>65536 THEN
   v_status:='REVIEW_REQUIRED';
 ELSE
   FOR v_item IN SELECT value FROM jsonb_array_elements(p_services) LOOP
     IF jsonb_typeof(v_item) <> 'string'
       OR char_length(btrim(v_item#>>'{}')) NOT BETWEEN 3 AND 120
       OR v_item#>>'{}' ~ '[[:cntrl:]<>]' THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_key:=private.taxonomy_normalize_v1(v_item#>>'{}');
     IF v_key=ANY(v_services) OR char_length(v_key) NOT BETWEEN 3 AND 160 THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_services:=array_append(v_services,v_key);
   END LOOP;
   IF p_purpose='NEED_SERVICE' AND jsonb_array_length(p_services)<>1 THEN
     v_status:='REVIEW_REQUIRED';
   END IF;
 END IF;
 IF v_status='READY' THEN
   FOR v_item IN SELECT value FROM jsonb_array_elements(p_service_modes) LOOP
     IF jsonb_typeof(v_item)<>'object'
       OR NOT(v_item ?& array['service','mode'])
       OR (SELECT count(*) FROM jsonb_object_keys(v_item))<>2
       OR jsonb_typeof(v_item->'service')<>'string'
       OR jsonb_typeof(v_item->'mode')<>'string'
       OR (v_item->>'mode') NOT IN('ON_SITE','REMOTE') THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_key:=private.taxonomy_normalize_v1(v_item->>'service');
     v_mode:=v_item->>'mode';
     v_identity:=v_key||'|'||v_mode;
     IF NOT(v_key=ANY(v_services)) OR v_identity=ANY(v_modes) THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_modes:=array_append(v_modes,v_identity);
     v_service:=(
       SELECT x.value#>>'{}' FROM jsonb_array_elements(p_services) AS x(value)
       WHERE private.taxonomy_normalize_v1(x.value#>>'{}')=v_key LIMIT 1);
     v_visible:=v_visible||jsonb_build_array(
       jsonb_build_object('service',v_service,'mode',v_mode));
   END LOOP;
   IF p_purpose='NEED_SERVICE' AND jsonb_array_length(v_visible)<>1 THEN
     v_status:='REVIEW_REQUIRED';
   END IF;
   IF EXISTS (SELECT 1 FROM unnest(v_services) AS s(value)
       WHERE NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_visible) AS m(value)
        WHERE private.taxonomy_normalize_v1(m.value->>'service')=s.value)) THEN
     v_status:='SERVICE_MODE_CONFIRMATION_REQUIRED';
   END IF;
 END IF;
 IF v_status='READY' THEN
   SELECT catalog_version INTO v_version
     FROM private.work_taxonomy_control WHERE singleton=true;
   v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
   IF v_version IS NULL OR v_fingerprint IS NULL THEN v_status:='CATALOG_UNAVAILABLE'; END IF;
 END IF;
 IF v_status='READY' THEN
   FOR v_item IN SELECT value FROM jsonb_array_elements(v_visible) LOOP
     v_service:=v_item->>'service';
     v_mode:=v_item->>'mode';
     v_key:=private.taxonomy_normalize_v1(v_service);
     -- Only the server's established canonical identity / stored aliases.
     -- Any semantic relation, parent or AI confidence is NOT an identity.
     SELECT count(DISTINCT c.id),min(c.id::text)::uuid INTO v_matches,v_category
       FROM private.work_taxonomy_categories c
       JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
       WHERE c.state='ESTABLISHED' AND m.execution_scope=v_mode
         AND (c.canonical_key=v_key OR EXISTS(
           SELECT 1 FROM private.work_taxonomy_aliases a
           WHERE a.category_id=c.id AND a.normalized_key=v_key));
     IF v_matches<>1 THEN v_status:='PENDING_CLASSIFICATION';EXIT; END IF;
     v_identity:=v_category::text||'|'||v_mode;
     IF v_identity=ANY(v_refs) THEN
       -- Multiple distinct human offers may resolve to one existing worker
       -- capability. Keep each original label, with independent risk checks.
       -- Literal duplicates were already rejected in v_services/v_modes.
       IF p_purpose IS DISTINCT FROM 'WORKER_CAPABILITY'
         OR private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
         OR NOT private.taxonomy_category_path_valid_v1(v_category)
         OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
           WHERE c.id=v_category AND c.state='ESTABLISHED'
             AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE'
             AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
               WHERE child.parent_id=c.id AND child.state='ESTABLISHED'))
         OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_results) previous(plan)
           WHERE previous.plan->>'categoryId'=v_category::text AND previous.plan->>'mode'=v_mode
             AND private.taxonomy_risk_triage_v1(previous.plan->>'service')
                 IS DISTINCT FROM 'LOW_RISK_CANDIDATE')
       THEN v_status:='REVIEW_REQUIRED';EXIT; END IF;
     END IF;
     v_refs:=array_append(v_refs,v_identity);
     v_plan:=jsonb_build_object(
       'action','REUSE_EXISTING','service',v_service,'mode',v_mode,
       'categoryId',v_category,'catalogVersion',v_version,
       'reason','Verified existing canonical identity or registered server alias');
     v_results:=v_results||jsonb_build_array(v_plan);
   END LOOP;
 END IF;
 IF v_status='READY' THEN
   SELECT catalog_version INTO v_version_after FROM private.work_taxonomy_control WHERE singleton=true;
   v_after:=private.taxonomy_admission_fingerprint_v1();
   IF v_version IS DISTINCT FROM v_version_after OR v_fingerprint IS DISTINCT FROM v_after THEN
     v_status:='STALE_CATALOG';
   END IF;
 END IF;
 IF v_status<>'READY' THEN
   -- An incomplete projection cannot produce a half-authoritative subset.
   RETURN jsonb_build_object('status',v_status,'classificationCandidates','[]'::jsonb,
     'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
     'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
 END IF;
 IF p_purpose='WORKER_CAPABILITY' THEN v_reviewed_modes:=v_visible; END IF;
 RETURN jsonb_build_object('status','READY','classificationCandidates',v_results,
   'reviewedServiceModes',v_reviewed_modes,'visibleServices',v_visible,
   'classificationCatalogVersion',v_version,
   'classificationCatalogFingerprint',v_fingerprint);
END $function$;
REVOKE ALL ON FUNCTION private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb) TO postgres;
-- public.rpc_taxonomy_commit_reviewed_batch_service__bbead4ec694f839d.sql md5 a3c9dc7734dab385d4d538d8ad69d8d0
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_commit_reviewed_batch_service(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plans jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_id uuid;v_old private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_review jsonb;v_review_digest text;v_computed_digest text;
 v_expiry timestamptz;v_saved_at timestamptz;v_review_fingerprint text;
 v_version bigint;v_review_version bigint;v_fingerprint text;v_plans_digest text;
 v_catalog_changed boolean;
 v_plan jsonb;v_service text;v_mode text;v_action text;
 v_parent uuid;v_category uuid;v_canonical uuid;v_current_parent uuid;
 v_label text;v_key text;v_ref text;v_count integer;v_created integer:=0;
 v_index integer;v_step integer;v_duplicate text;
 v_seen_services text[]:=ARRAY[]::text[];
 v_seen_targets text[]:=ARRAY[]::text[];
 v_created_ids uuid[]:=ARRAY[]::uuid[];
 v_bound boolean;v_visible_mode boolean;v_found boolean;
 v_items jsonb:='[]'::jsonb;v_result jsonb;
BEGIN
 PERFORM private.closure_assert_open(p_owner_account_id);
 IF p_owner_account_id IS NULL OR p_request_key IS NULL OR p_source_review_id IS NULL
    OR p_purpose NOT IN ('WORKER_CAPABILITY','NEED_SERVICE')
    OR jsonb_typeof(p_plans)<>'array'
    OR (p_purpose='WORKER_CAPABILITY' AND jsonb_array_length(p_plans) NOT BETWEEN 1 AND 200)
    OR (p_purpose='NEED_SERVICE' AND jsonb_array_length(p_plans)<>1)
    OR pg_column_size(p_plans)>262144
 THEN RAISE EXCEPTION 'BATCH_INPUT_INVALID' USING errcode='22023'; END IF;
 v_plans_digest:=encode(extensions.digest(convert_to(p_plans::text,'UTF8'),'sha256'),'hex');

 SELECT * INTO v_old FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
  IF v_old.purpose<>p_purpose OR v_old.source_review_id<>p_source_review_id
    OR v_old.plans_digest<>v_plans_digest OR v_old.plans IS DISTINCT FROM p_plans
  THEN RAISE EXCEPTION 'BATCH_REQUEST_KEY_REUSED' USING errcode='22023'; END IF;
  RETURN v_old.result;
 END IF;

 IF p_purpose='WORKER_CAPABILITY' THEN
  SELECT w.envelope,w.envelope->>'displayedContentDigest',w.expires_at,
   encode(extensions.digest(((w.envelope-'displayedContentDigest')
     ||jsonb_build_object('baseHash',w.base_hash))::text,'sha256'),'hex')
    INTO v_review,v_review_digest,v_expiry,v_computed_digest
   FROM private.worker_ai_reviews w
   WHERE w.id=p_source_review_id AND w.account_id=p_owner_account_id FOR SHARE;
  SELECT min(s.created_at) INTO v_saved_at FROM private.worker_ai_saves s
    WHERE s.review_id=p_source_review_id AND s.account_id=p_owner_account_id
      AND s.client_request_id=p_request_key;
  v_bound:=v_saved_at IS NOT NULL;
 ELSE
  SELECT t.envelope,t.envelope->>'displayedContentDigest',t.expires_at,
   encode(extensions.digest(jsonb_build_object('envelope',
     t.envelope-'displayedContentDigest','policy',t.policy_binding)::text,'sha256'),'hex')
    INTO v_review,v_review_digest,v_expiry,v_computed_digest
   FROM private.ai_task_reviews t
   WHERE t.id=p_source_review_id AND t.account_id=p_owner_account_id FOR SHARE;
  SELECT min(c.created_at) INTO v_saved_at FROM private.ai_task_review_commands c
    WHERE c.review_id=p_source_review_id AND c.account_id=p_owner_account_id
      AND c.client_request_id=p_request_key
      AND c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED');
  v_bound:=v_saved_at IS NOT NULL;
 END IF;
 IF NOT coalesce(v_bound,false) THEN
  RAISE EXCEPTION 'BATCH_EXISTING_USER_SAVE_REQUIRED' USING errcode='42501'; END IF;
 -- Approval must have happened WHILE the review was valid.
 -- Outbox retries may run later; expiring the review AFTER a successful human
 -- Save/Accept must not silently discard a confirmed service.
 IF v_review IS NULL OR v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
    OR v_saved_at>v_expiry OR v_review_digest IS NULL
    OR v_review_digest !~ '^[0-9a-f]{64}$'
    OR v_computed_digest IS DISTINCT FROM v_review_digest
    OR v_review->'classificationCandidates' IS DISTINCT FROM p_plans
 THEN RAISE EXCEPTION 'BATCH_REVIEW_NOT_BOUND' USING errcode='42501'; END IF;
 v_review_fingerprint:=v_review->>'classificationCatalogFingerprint';
 IF v_review_fingerprint IS NULL OR
    v_review_fingerprint !~ '^[0-9a-f]{32}$' THEN
   RAISE EXCEPTION 'BATCH_CATALOG_FINGERPRINT_REQUIRED' USING errcode='42501'; END IF;

 -- Single serialized admission pass: intermediate catalog bumps do NOT make
 -- later items in the SAME reviewed batch stale.
 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control
  WHERE singleton FOR UPDATE;
 IF v_version IS NULL THEN RAISE EXCEPTION 'BATCH_CATALOG_MISSING'; END IF;
 -- Once typed catalog is active, old asynchronous admission cannot mutate it.
 -- Exact committed request replay returned above, before this write boundary.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'BATCH_LEGACY_CATALOG_RETIRED' USING errcode='42501'; END IF;
 -- The immutable signed plan keeps its original version. A successful Save
 -- remains authority after an unrelated catalog write, but every identity,
 -- mode and path below must still validate against the locked CURRENT catalog.
 -- Never rewrite the review, its fingerprint or the reviewed semantic plan.
 IF jsonb_typeof(v_review->'classificationCatalogVersion') IS DISTINCT FROM 'number' THEN
   RAISE EXCEPTION 'BATCH_REVIEW_CATALOG_VERSION_INVALID' USING errcode='42501'; END IF;
 v_review_version:=(v_review->>'classificationCatalogVersion')::bigint;
 v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
 IF v_review_version<1 OR v_version<v_review_version OR v_fingerprint IS NULL THEN
   RAISE EXCEPTION 'BATCH_STALE_CATALOG' USING errcode='PT409'; END IF;
 v_catalog_changed:=v_fingerprint IS DISTINCT FROM v_review_fingerprint
   OR v_version IS DISTINCT FROM v_review_version;
 FOR v_index IN 0..jsonb_array_length(p_plans)-1 LOOP
  v_plan:=p_plans->v_index;
  IF jsonb_typeof(v_plan)<>'object'
     OR v_plan ?& array['action','service','mode','catalogVersion','reason'] IS NOT TRUE
     OR jsonb_typeof(v_plan->'catalogVersion')<>'number'
     OR (v_plan->>'catalogVersion')::bigint<> (v_review->>'classificationCatalogVersion')::bigint
     OR (v_plan->>'catalogVersion')::bigint<>v_review_version
     OR jsonb_typeof(v_plan->'reason')<>'string'
     OR char_length(btrim(v_plan->>'reason')) NOT BETWEEN 10 AND 1000
  THEN RAISE EXCEPTION 'BATCH_INVALID_OR_STALE_PLAN' USING errcode='22023'; END IF;
  v_service:=btrim(v_plan->>'service');
  v_mode:=v_plan->>'mode';
  v_action:=v_plan->>'action';
  IF char_length(v_service) NOT BETWEEN 3 AND 120 OR
     v_mode NOT IN ('ON_SITE','REMOTE') OR
     v_action NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
  THEN RAISE EXCEPTION 'BATCH_SCOPE_OR_SERVICE_INVALID' USING errcode='22023'; END IF;
  IF v_plan?'handoff' AND (v_mode<>'REMOTE'
     OR NOT private.taxonomy_handoff_valid_v1(v_plan->'handoff')) THEN
    RAISE EXCEPTION 'BATCH_HANDOFF_INVALID' USING errcode='22023'; END IF;
  v_key:=private.taxonomy_normalize_v1(v_service);
  v_duplicate:=v_key||'|'||v_mode;
  IF v_duplicate=ANY(v_seen_services) THEN
   RAISE EXCEPTION 'BATCH_DUPLICATE_SERVICE' USING errcode='22023'; END IF;
  v_seen_services:=array_append(v_seen_services,v_duplicate);

  -- Require the service to be a HUMAN-REVIEWED meaning in the existing
  -- profile/need content. A model may not add undeclared worker skills.
  IF p_purpose='WORKER_CAPABILITY' THEN
    v_found:=EXISTS(SELECT 1 FROM jsonb_array_elements_text(
       coalesce(v_review#>'{profile,skills}','[]'::jsonb)) x(service)
       WHERE private.taxonomy_normalize_v1(x.service)=v_key);
    v_visible_mode:=EXISTS(SELECT 1 FROM jsonb_array_elements(
      coalesce(v_review->'reviewedServiceModes','[]'::jsonb)) x(item)
       WHERE private.taxonomy_normalize_v1(x.item->>'service')=v_key
         AND x.item->>'mode'=v_mode);
  ELSE
    v_found:=EXISTS(SELECT 1 FROM jsonb_array_elements(
       coalesce(v_review->'publicProjection','[]'::jsonb)) x(fact)
       WHERE x.fact->>'key'='need.category'
         AND private.taxonomy_normalize_v1(x.fact->>'value')=v_key);
    v_visible_mode:=(CASE v_review#>>'{location,geography,mode}'
      WHEN 'REMOTE' THEN 'REMOTE'
      WHEN 'STATIONARY' THEN 'ON_SITE'
      WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
      WHEN 'MULTI_STOP' THEN 'ON_SITE'
      WHEN 'AREA_BASED' THEN 'ON_SITE'
      ELSE 'UNCONFIRMED' END)=v_mode;
  END IF;
  IF NOT coalesce(v_found,false) OR NOT coalesce(v_visible_mode,false)
   THEN RAISE EXCEPTION 'BATCH_SERVICE_OR_MODE_NOT_REVIEWED' USING errcode='42501'; END IF;

  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   IF (v_plan->>'categoryId') IS NULL OR
      v_plan ? 'parentId' OR v_plan ? 'path' THEN
    RAISE EXCEPTION 'BATCH_REUSE_STRUCTURE_INVALID' USING errcode='22023'; END IF;
   v_category:=(v_plan->>'categoryId')::uuid;
   PERFORM 1 FROM private.work_taxonomy_categories c
    WHERE c.id=v_category AND c.state='ESTABLISHED'
      AND (v_action='EXTEND_MODE' OR EXISTS(
        SELECT 1 FROM private.work_taxonomy_category_modes m
        WHERE m.category_id=c.id AND m.execution_scope=v_mode));
   IF NOT FOUND THEN RAISE EXCEPTION 'BATCH_CATEGORY_OR_MODE_MISSING' USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '22023' END; END IF;

   SELECT count(DISTINCT c.id),min(c.id::text)::uuid INTO v_count,v_canonical
     FROM private.work_taxonomy_categories c
     WHERE c.state<>'RETIRED' AND (c.canonical_key=v_key OR EXISTS (
       SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=c.id AND a.normalized_key=v_key));

   IF v_action = 'REUSE_EXISTING' AND (v_plan ? 'categoryLabel' OR v_plan ? 'categoryParentId') THEN
     IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.id = v_category
         AND (NOT v_plan ? 'categoryLabel' OR c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel')
         AND (NOT v_plan ? 'categoryParentId' OR coalesce(to_jsonb(c.parent_id),'null'::jsonb) IS NOT DISTINCT FROM v_plan->'categoryParentId')
         AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
           WHERE child.parent_id = c.id AND child.state = 'ESTABLISHED')
     ) THEN
       RAISE EXCEPTION 'BATCH_CATEGORY_IDENTITY_CHANGED' USING errcode='PT409';
     END IF;
   END IF;

   IF v_count = 1 AND v_canonical = v_category THEN
     NULL;
   ELSIF v_action IN ('REUSE_EXISTING', 'EXTEND_MODE') AND v_count = 0 THEN
     -- Human-reviewed semantic synonym reuse or mode extension of an established leaf.
     -- Verified through safety triage and valid category path.
     -- Logged in audit as EXISTING_REUSED without creating a global alias.
     IF jsonb_typeof(v_plan->'categoryLabel') IS DISTINCT FROM 'string'
       OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
         WHERE c.id = v_category
           AND c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel'
           AND (NOT v_plan ? 'categoryParentId' OR coalesce(to_jsonb(c.parent_id),'null'::jsonb) IS NOT DISTINCT FROM v_plan->'categoryParentId')
           AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
             WHERE child.parent_id = c.id AND child.state = 'ESTABLISHED')
       ) THEN
       RAISE EXCEPTION 'BATCH_CATEGORY_IDENTITY_CHANGED' USING errcode='PT409';
     END IF;
     IF private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
       OR private.taxonomy_risk_triage_v1(v_plan->>'categoryLabel') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
       OR NOT private.taxonomy_category_path_valid_v1(v_category) THEN
       RAISE EXCEPTION 'BATCH_SEMANTIC_SAFETY_REVIEW_REQUIRED' USING errcode='42501';
     END IF;
     IF v_action = 'REUSE_EXISTING' THEN
       INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
         VALUES('EXISTING_REUSED',v_category,v_key,v_version,'REVIEWED_BATCH:'||p_request_key::text);
     END IF;
   ELSE
     RAISE EXCEPTION 'BATCH_SEMANTIC_IDENTITY_MISMATCH'
       USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '42501' END;
   END IF;

   IF v_action='EXTEND_MODE' THEN
     IF jsonb_typeof(v_plan->'categoryLabel') IS DISTINCT FROM 'string'
       OR NOT(v_plan?'categoryParentId')
       OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
         WHERE c.id=v_category AND c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel'
           AND coalesce(to_jsonb(c.parent_id),'null'::jsonb) IS NOT DISTINCT FROM v_plan->'categoryParentId')
       OR NOT private.taxonomy_category_path_valid_v1(v_category) THEN
       RAISE EXCEPTION 'BATCH_EXTENSION_IDENTITY_CHANGED' USING errcode='PT409'; END IF;
     -- SQL screens risk and signed identity; it does not prove physical
     -- feasibility. The captured AI reason + visible owner review are retained.
     IF private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
       OR private.taxonomy_risk_triage_v1(v_plan->>'categoryLabel') IS DISTINCT FROM 'LOW_RISK_CANDIDATE' THEN
       RAISE EXCEPTION 'BATCH_EXTENSION_SAFETY_REVIEW_REQUIRED' USING errcode='42501'; END IF;
     IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes
       WHERE category_id=v_category AND execution_scope=v_mode) THEN
       UPDATE private.work_taxonomy_control
         SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
         WHERE singleton RETURNING catalog_version INTO v_version;
       INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
         VALUES(v_category,v_mode,'REVIEWED_MODE_EXTENSION_V1');
       INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
         VALUES('CORRECTED',v_category,private.taxonomy_normalize_v1(v_plan->>'categoryLabel'),v_version,
           'REVIEWED_MODE_EXTENSION_V1:'||p_request_key::text);
     ELSIF NOT v_catalog_changed THEN
       RAISE EXCEPTION 'BATCH_EXTENSION_MODE_ALREADY_PRESENT' USING errcode='22023';
     END IF;
   END IF;
  ELSE
   IF v_plan ? 'categoryId' OR jsonb_typeof(v_plan->'path')<>'array'
      OR jsonb_array_length(v_plan->'path')<1
      OR (v_action='CREATE_CHILD' AND (v_plan->>'parentId') IS NULL)
      OR (v_action='CREATE_NEW_BRANCH' AND
          (v_plan->'parentId' IS DISTINCT FROM 'null'::jsonb
           OR v_plan->'parentLabel' IS DISTINCT FROM 'null'::jsonb)) THEN
    RAISE EXCEPTION 'BATCH_CHILD_STRUCTURE_INVALID' USING errcode='22023'; END IF;
   -- A newly created leaf must be exactly the reviewed human service meaning.
   IF private.taxonomy_normalize_v1(v_plan->'path'->>(jsonb_array_length(v_plan->'path')-1))
       <>private.taxonomy_normalize_v1(v_service) THEN
      RAISE EXCEPTION 'BATCH_SERVICE_LEAF_MISMATCH' USING errcode='42501'; END IF;
   IF v_action='CREATE_CHILD' THEN
     v_parent:=(v_plan->>'parentId')::uuid;
     PERFORM 1 FROM private.work_taxonomy_categories c
      WHERE c.id=v_parent AND c.state='ESTABLISHED'
        AND private.taxonomy_category_path_valid_v1(c.id);
     IF NOT FOUND THEN RAISE EXCEPTION 'BATCH_PARENT_OR_MODE_MISSING'
       USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '22023' END; END IF;
     -- The signed parent label anchors the reviewed organization as well as UUID.
     IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.id=v_parent AND c.label IS NOT DISTINCT FROM v_plan->>'parentLabel') THEN
       RAISE EXCEPTION 'BATCH_PARENT_IDENTITY_CHANGED' USING errcode='PT409'; END IF;
   ELSE
     v_parent:=NULL;
   END IF;
   FOR v_step IN 0..jsonb_array_length(v_plan->'path')-1 LOOP
    v_label:=btrim(v_plan->'path'->>v_step);
    IF jsonb_typeof(v_plan->'path'->v_step) IS DISTINCT FROM 'string' OR
       char_length(v_label) NOT BETWEEN 3 AND 120 OR
       v_label ~ '[<>{}\\]' OR v_label ~ '[[:cntrl:]]' OR
       private.taxonomy_risk_triage_v1(v_label) IN ('BLOCKED','REVIEW_REQUIRED')
    THEN RAISE EXCEPTION 'BATCH_UNSAFE_CATEGORY' USING errcode='42501'; END IF;
    IF v_step=jsonb_array_length(v_plan->'path')-1 AND
       private.taxonomy_risk_triage_v1(v_label)<>'LOW_RISK_CANDIDATE'
    THEN RAISE EXCEPTION 'BATCH_SAFETY_REVIEW_REQUIRED' USING errcode='42501'; END IF;
    v_key:=private.taxonomy_normalize_v1(v_label);
    IF char_length(v_key) NOT BETWEEN 3 AND 160 OR v_key !~ '[[:alpha:]]' OR
       EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
          WHERE a.normalized_key=v_key)
    THEN RAISE EXCEPTION 'BATCH_ALIAS_OR_KEY_COLLISION'
      USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '22023' END; END IF;
    v_category:=NULL;v_current_parent:=NULL;
    SELECT c.id,c.parent_id INTO v_category,v_current_parent
      FROM private.work_taxonomy_categories c WHERE c.canonical_key=v_key
      FOR UPDATE;
    IF FOUND THEN
     IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.id=v_category AND c.state='ESTABLISHED') THEN
       RAISE EXCEPTION 'BATCH_PATH_CATEGORY_RETIRED' USING errcode='PT409'; END IF;
     IF v_current_parent IS DISTINCT FROM v_parent THEN
       RAISE EXCEPTION 'BATCH_SEMANTIC_OR_MODE_COLLISION'
         USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '22023' END;
     END IF;
     IF v_step=jsonb_array_length(v_plan->'path')-1 AND
       NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes
       WHERE category_id=v_category AND execution_scope=v_mode) THEN
       -- Only nodes born in THIS atomic, owner-signed batch may receive a
       -- second explicitly reviewed scope. Older catalog entries remain closed.
       IF NOT (v_category=ANY(v_created_ids)) THEN
         RAISE EXCEPTION 'BATCH_SEMANTIC_OR_MODE_COLLISION'
         USING errcode=CASE WHEN v_catalog_changed THEN 'PT409' ELSE '22023' END;
       END IF;
       INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
         VALUES(v_category,v_mode,'REVIEWED_BATCH_V1');
     END IF;
    ELSE
     UPDATE private.work_taxonomy_control
      SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
      WHERE singleton RETURNING catalog_version INTO v_version;
     INSERT INTO private.work_taxonomy_categories
       (canonical_key,label,parent_id,state,source,catalog_version)
     VALUES(v_key,v_label,v_parent,'ESTABLISHED','AI_REVIEWED',v_version)
      RETURNING id INTO v_category;
     INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
      VALUES(v_category,v_mode,'REVIEWED_BATCH_V1');
     INSERT INTO private.work_taxonomy_audit
      (action,category_id,normalized_key,catalog_version,source_ref)
      VALUES('AUTO_CREATED',v_category,v_key,v_version,
        'REVIEWED_BATCH_V1:'||p_request_key::text);
     v_created:=v_created+1;
     v_created_ids:=array_append(v_created_ids,v_category);
    END IF;
    v_parent:=v_category;
   END LOOP;
  END IF;
  v_ref:=v_category::text||'|'||v_mode;
  IF v_ref=ANY(v_seen_targets) THEN
    -- Preserve every signed service item. Reuse of one worker capability is
    -- allowed only for distinct safe labels with the SAME existing mode and
    -- handoff; create/extension proposals never receive this exemption.
    IF p_purpose IS DISTINCT FROM 'WORKER_CAPABILITY'
      OR v_action IS DISTINCT FROM 'REUSE_EXISTING'
      OR private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
      OR NOT private.taxonomy_category_path_valid_v1(v_category)
      OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
        WHERE c.id=v_category AND c.state='ESTABLISHED'
          AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE'
          AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
            WHERE child.parent_id=c.id AND child.state='ESTABLISHED'))
      OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_items)
           WITH ORDINALITY previous(item,ordinal)
        WHERE previous.item->>'categoryId'=v_category::text
          AND previous.item->>'mode'=v_mode
          AND (
            p_plans->(previous.ordinal::integer-1)->>'action' IS DISTINCT FROM 'REUSE_EXISTING'
            OR p_plans->(previous.ordinal::integer-1)->'handoff' IS DISTINCT FROM v_plan->'handoff'
            OR private.taxonomy_risk_triage_v1(previous.item->>'service')
                IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
          ))
    THEN RAISE EXCEPTION 'BATCH_DUPLICATE_CANONICAL_ID' USING errcode='22023'; END IF;
  END IF;
  v_seen_targets:=array_append(v_seen_targets,v_ref);
  v_items:=v_items||jsonb_build_array(jsonb_build_object(
    'service',v_service,'mode',v_mode,'categoryId',v_category));
 END LOOP;
 -- All category changes and ONE receipt share the same DB transaction.
 v_result:=jsonb_build_object('status','COMMITTED','items',v_items,
  'createdCount',v_created,'catalogVersion',v_version,
  'capabilityAuthority','NONE','needRevisionAuthority','NONE',
  'notificationAuthority','NONE','requiresBinding',true);
 INSERT INTO private.work_taxonomy_review_batches_v1
 (owner_account_id,request_key,purpose,source_review_id,review_digest,
  plans_digest,plans,catalog_version,result)
 VALUES(p_owner_account_id,p_request_key,p_purpose,p_source_review_id,
  v_review_digest,v_plans_digest,p_plans,v_version,v_result);
 RETURN v_result;
END $function$;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb) TO service_role;
-- public.rpc_taxonomy_prepare_admission_service__b307b168987f2b7f.sql md5 ce94de53f9cd3ec99e430df58c6f42db
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_prepare_admission_service(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plan jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_review_digest text;v_expiry timestamptz;v_version bigint;
 v_review_plan jsonb;v_expected_review_digest text;
 v_plan_digest text;v_id uuid;v_existing private.work_taxonomy_admissions_v1%ROWTYPE;
 v_action text;v_mode text;v_parent uuid;v_category uuid;
BEGIN
 PERFORM private.closure_assert_open(p_owner_account_id);
 IF p_owner_account_id IS NULL OR p_request_key IS NULL OR p_source_review_id IS NULL
 OR p_plan IS NULL OR jsonb_typeof(p_plan)<>'object'
 OR p_purpose NOT IN ('WORKER_CAPABILITY','NEED_SERVICE') THEN
  RAISE EXCEPTION 'ADMISSION_INPUT_INVALID' USING errcode='22023'; END IF;
 IF pg_column_size(p_plan)>12000 THEN RAISE EXCEPTION 'ADMISSION_PLAN_TOO_LARGE' USING errcode='22023'; END IF;
 v_action:=p_plan->>'action';v_mode:=p_plan->>'mode';
 IF v_action NOT IN ('REUSE_EXISTING','CREATE_CHILD') OR v_mode NOT IN ('ON_SITE','REMOTE')
 OR jsonb_typeof(p_plan->'catalogVersion')<>'number'
 OR jsonb_typeof(p_plan->'reason')<>'string'
 OR char_length(btrim(p_plan->>'reason')) NOT BETWEEN 10 AND 1000
 THEN RAISE EXCEPTION 'ADMISSION_PLAN_REVIEW_REQUIRED' USING errcode='22023'; END IF;
 IF p_purpose='WORKER_CAPABILITY' THEN
  SELECT w.envelope->>'displayedContentDigest',w.expires_at,
         w.envelope->'classificationProposal',
         encode(extensions.digest(
          ((w.envelope - 'displayedContentDigest') ||
           jsonb_build_object('baseHash',w.base_hash))::text,'sha256'),'hex')
    INTO v_review_digest,v_expiry,v_review_plan,v_expected_review_digest
  FROM private.worker_ai_reviews w
  WHERE w.id=p_source_review_id AND w.account_id=p_owner_account_id
    AND (w.envelope->>'canAccept')::boolean IS TRUE AND w.expires_at>statement_timestamp();
 ELSE
  SELECT t.envelope->>'displayedContentDigest',t.expires_at,
         t.envelope->'classificationProposal',
         encode(extensions.digest(
            jsonb_build_object('envelope',t.envelope - 'displayedContentDigest',
                               'policy',t.policy_binding)::text,'sha256'),'hex')
    INTO v_review_digest,v_expiry,v_review_plan,v_expected_review_digest
  FROM private.ai_task_reviews t
  WHERE t.id=p_source_review_id AND t.account_id=p_owner_account_id
    AND (t.envelope->>'canAccept')::boolean IS TRUE AND t.expires_at>statement_timestamp();
 END IF;
 -- Fail closed for legacy reviews: the classification must be part of the
 -- SAME server-owned payload that the owner actually reviewed.
 IF v_review_digest IS NULL OR v_review_digest !~ '^[0-9a-f]{64}$'
    OR v_review_plan IS NULL OR v_review_plan IS DISTINCT FROM p_plan
    OR v_review_digest IS DISTINCT FROM v_expected_review_digest THEN
  RAISE EXCEPTION 'ADMISSION_REVIEW_PLAN_NOT_DISPLAYED' USING errcode='42501';
 END IF;
 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control WHERE singleton;
 IF v_version IS NULL OR (p_plan->>'catalogVersion')::bigint <> v_version THEN
  RAISE EXCEPTION 'ADMISSION_STALE_CATALOG' USING errcode='PT409'; END IF;
 IF v_action='REUSE_EXISTING' THEN
   IF (p_plan->>'categoryId') IS NULL THEN RAISE EXCEPTION 'ADMISSION_ID_REQUIRED'; END IF;
   v_category:=(p_plan->>'categoryId')::uuid;
   PERFORM 1 FROM private.work_taxonomy_categories c
    JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
    WHERE c.id=v_category AND c.state='ESTABLISHED' AND m.execution_scope=v_mode;
   IF NOT FOUND THEN RAISE EXCEPTION 'ADMISSION_UNKNOWN_CATEGORY_OR_MODE'; END IF;
 ELSE
   IF jsonb_typeof(p_plan->'path')<>'array'
      OR jsonb_array_length(p_plan->'path')<1
      OR (p_plan->>'parentId') IS NULL THEN
    RAISE EXCEPTION 'ADMISSION_PATH_INVALID' USING errcode='22023'; END IF;
   v_parent:=(p_plan->>'parentId')::uuid;
   PERFORM 1 FROM private.work_taxonomy_categories c
     WHERE c.id=v_parent AND c.state='ESTABLISHED'
       AND private.taxonomy_category_path_valid_v1(c.id);
   IF NOT FOUND THEN RAISE EXCEPTION 'ADMISSION_UNKNOWN_PARENT_OR_MODE'; END IF;
   -- New root or subtree restructure always requires a separate operator gate.
   IF EXISTS (SELECT 1 FROM jsonb_array_elements_text(p_plan->'path') t(label)
      WHERE char_length(btrim(t.label)) NOT BETWEEN 3 AND 120
        OR btrim(t.label) ~ '[<>{}\\]' OR btrim(t.label) ~ '[[:cntrl:]]')
     THEN RAISE EXCEPTION 'ADMISSION_NODE_INVALID' USING errcode='22023'; END IF;
   IF EXISTS (SELECT 1 FROM jsonb_array_elements(p_plan->'path') t(label)
      WHERE jsonb_typeof(t.label) IS DISTINCT FROM 'string'
        OR private.taxonomy_normalize_v1(t.label#>>'{}') !~ '[[:alpha:]]')
     THEN RAISE EXCEPTION 'ADMISSION_NODE_INVALID' USING errcode='22023'; END IF;
   -- Every new level is screened; a safe leaf cannot hide an unsafe ancestor.
   IF EXISTS (SELECT 1 FROM jsonb_array_elements_text(p_plan->'path') t(label)
      WHERE private.taxonomy_risk_triage_v1(t.label) IN ('BLOCKED','REVIEW_REQUIRED'))
     THEN RAISE EXCEPTION 'ADMISSION_SAFETY_REVIEW_REQUIRED' USING errcode='42501'; END IF;
   -- Server risk triage is a risk gate, NOT a semantic classifier.
   IF private.taxonomy_risk_triage_v1(p_plan->'path'->>(jsonb_array_length(p_plan->'path')-1))
      <> 'LOW_RISK_CANDIDATE'
     THEN RAISE EXCEPTION 'ADMISSION_SAFETY_REVIEW_REQUIRED' USING errcode='42501'; END IF;
 END IF;
 v_plan_digest:=encode(extensions.digest(convert_to(p_plan::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_existing FROM private.work_taxonomy_admissions_v1
 WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key;
 IF FOUND THEN
  IF v_existing.plan_digest<>v_plan_digest OR v_existing.source_review_id<>p_source_review_id
      OR v_existing.purpose<>p_purpose THEN
   RAISE EXCEPTION 'ADMISSION_REQUEST_REUSED' USING errcode='22023'; END IF;
  RETURN jsonb_build_object('admissionId',v_existing.id,'planDigest',v_existing.plan_digest,
    'status',v_existing.status,'catalogVersion',v_existing.catalog_version);
 END IF;
 INSERT INTO private.work_taxonomy_admissions_v1
 (owner_account_id,request_key,purpose,source_review_id,source_review_digest,plan,
  plan_digest,catalog_version,catalog_fingerprint,expires_at)
 VALUES(p_owner_account_id,p_request_key,p_purpose,p_source_review_id,v_review_digest,p_plan,
 v_plan_digest,v_version,private.taxonomy_admission_fingerprint_v1(),
 least(v_expiry,statement_timestamp()+interval '30 minutes'))
 RETURNING id INTO v_id;
 RETURN jsonb_build_object('admissionId',v_id,'planDigest',v_plan_digest,
  'status','PENDING','catalogVersion',v_version);
END $function$;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb) TO service_role;
-- public.rpc_taxonomy_commit_admission_service__833c0cf8e9f6977b.sql md5 0e7a1f4f6b143ef82d1e6605a6a6a5f2
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_commit_admission_service(p_admission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v private.work_taxonomy_admissions_v1%ROWTYPE;v_version bigint;
 v_action text;v_mode text;v_parent uuid;v_id uuid;v_label text;v_key text;
 v_existing_parent uuid;v_scope_exists boolean;v_added integer:=0;v_receipt jsonb;
 i integer;v_node_count integer;
BEGIN
 PERFORM private.closure_assert_open(owner_account_id) FROM private.work_taxonomy_admissions_v1 WHERE id=p_admission_id;
 SELECT * INTO v FROM private.work_taxonomy_admissions_v1 WHERE id=p_admission_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'ADMISSION_NOT_FOUND' USING errcode='22023'; END IF;
 IF v.status='COMMITTED' THEN RETURN v.result; END IF;
 IF v.plan_digest IS DISTINCT FROM
    encode(extensions.digest(convert_to(v.plan::text,'UTF8'),'sha256'),'hex') THEN
  RAISE EXCEPTION 'ADMISSION_PLAN_TAMPERED' USING errcode='42501'; END IF;
 IF v.status<>'APPROVED' OR v.approved_at IS NULL THEN
  RAISE EXCEPTION 'ADMISSION_OWNER_APPROVAL_REQUIRED' USING errcode='42501'; END IF;
 IF v.expires_at<=statement_timestamp() THEN RAISE EXCEPTION 'ADMISSION_EXPIRED'; END IF;
 -- Serialize admission writers. Old unsafe writers must be retired before live enable.
 SELECT catalog_version INTO v_version
  FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'ADMISSION_LEGACY_CATALOG_RETIRED' USING errcode='42501'; END IF;
 IF v_version<>v.catalog_version OR
    private.taxonomy_admission_fingerprint_v1()<>v.catalog_fingerprint THEN
  RAISE EXCEPTION 'ADMISSION_STALE_CATALOG_REPLAN' USING errcode='PT409'; END IF;
 v_action:=v.plan->>'action';v_mode:=v.plan->>'mode';
 IF v_action='REUSE_EXISTING' THEN
  v_id:=(v.plan->>'categoryId')::uuid;
  PERFORM 1 FROM private.work_taxonomy_categories c
    JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
    WHERE c.id=v_id AND c.state='ESTABLISHED' AND m.execution_scope=v_mode;
  IF NOT FOUND THEN RAISE EXCEPTION 'ADMISSION_CATEGORY_CHANGED'; END IF;
 ELSE
  IF v_action<>'CREATE_CHILD' OR jsonb_typeof(v.plan->'path')<>'array' THEN
    RAISE EXCEPTION 'ADMISSION_ACTION_UNSUPPORTED'; END IF;
  v_parent:=(v.plan->>'parentId')::uuid;
  v_node_count:=jsonb_array_length(v.plan->'path');
  IF v_node_count<1 OR pg_column_size(v.plan)>12000 THEN RAISE EXCEPTION 'ADMISSION_PATH_INVALID'; END IF;
  PERFORM 1 FROM private.work_taxonomy_categories c
   WHERE c.id=v_parent AND c.state='ESTABLISHED'
     AND private.taxonomy_category_path_valid_v1(c.id);
  IF NOT FOUND THEN RAISE EXCEPTION 'ADMISSION_PARENT_CHANGED'; END IF;
  IF private.taxonomy_risk_triage_v1(v.plan->'path'->>(v_node_count-1))
     <> 'LOW_RISK_CANDIDATE' THEN RAISE EXCEPTION 'ADMISSION_SAFETY_REVIEW_REQUIRED'; END IF;
  FOR i IN 0..v_node_count-1 LOOP
   v_label:=btrim(v.plan->'path'->>i);
   IF jsonb_typeof(v.plan->'path'->i) IS DISTINCT FROM 'string'
      OR char_length(v_label) NOT BETWEEN 3 AND 120
      OR v_label ~ '[<>{}\\]' OR v_label ~ '[[:cntrl:]]' THEN
      RAISE EXCEPTION 'ADMISSION_NODE_INVALID' USING errcode='22023'; END IF;
   IF private.taxonomy_risk_triage_v1(v_label) IN ('BLOCKED','REVIEW_REQUIRED') THEN
     RAISE EXCEPTION 'ADMISSION_SAFETY_REVIEW_REQUIRED' USING errcode='42501'; END IF;
   v_key:=private.taxonomy_normalize_v1(v_label);
   IF char_length(v_key) NOT BETWEEN 3 AND 160 OR v_key !~ '[[:alpha:]]' THEN
      RAISE EXCEPTION 'ADMISSION_NORMALIZATION_INVALID'; END IF;
   IF EXISTS (SELECT 1 FROM private.work_taxonomy_aliases a
     WHERE a.normalized_key=v_key) THEN
     RAISE EXCEPTION 'ADMISSION_ALIAS_COLLISION_REVIEW_REQUIRED'; END IF;
   v_id:=NULL;
   SELECT c.id,c.parent_id INTO v_id,v_existing_parent
   FROM private.work_taxonomy_categories c WHERE c.canonical_key=v_key
   FOR UPDATE;
   IF FOUND THEN
    IF v_existing_parent IS DISTINCT FROM v_parent
       OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE id=v_id AND state='ESTABLISHED')
       OR (i=v_node_count-1 AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes
        WHERE category_id=v_id AND execution_scope=v_mode)) THEN
      RAISE EXCEPTION 'ADMISSION_MEANING_OR_MODE_COLLISION_REVIEW_REQUIRED'; END IF;
   ELSE
    UPDATE private.work_taxonomy_control
      SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
      WHERE singleton RETURNING catalog_version INTO v_version;
    INSERT INTO private.work_taxonomy_categories
      (canonical_key,label,parent_id,state,source,catalog_version)
    VALUES(v_key,v_label,v_parent,'ESTABLISHED','AI_REVIEWED',v_version)
    RETURNING id INTO v_id;
    INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
     VALUES(v_id,v_mode,'OWNER_APPROVED_ADMISSION_V1');
    INSERT INTO private.work_taxonomy_audit
      (action,category_id,normalized_key,catalog_version,source_ref)
    VALUES('AUTO_CREATED',v_id,v_key,v_version,'OWNER_APPROVED_ADMISSION_V1:'||v.id::text);
    v_added:=v_added+1;
   END IF;
   v_parent:=v_id;
  END LOOP;
 END IF;
 v_receipt:=jsonb_build_object('admissionId',v.id,'categoryId',v_id,
   'catalogVersion',v_version,'createdCount',v_added,'status','COMMITTED',
   'capabilityAuthority','NONE','notificationAuthority','NONE',
   'requiresPostSaveBinding',true);
 UPDATE private.work_taxonomy_admissions_v1
  SET status='COMMITTED',committed_at=statement_timestamp(),result=v_receipt
  WHERE id=v.id;
 RETURN v_receipt;
END $function$;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_commit_admission_service(uuid) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_commit_admission_service(uuid) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_commit_admission_service(uuid) TO service_role;
-- public.rpc_taxonomy_approve_admission__ff081e7177eff60f.sql md5 963b73f123fa18ac0d3725eb0688e6da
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
END $function$;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_approve_admission(uuid,text,text) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_approve_admission(uuid,text,text) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_approve_admission(uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_approve_admission(uuid,text,text) TO service_role;
-- private.taxonomy_existing_ai_category_preview_v1__2355a1946433071c.sql md5 a248f6e7556debf9db5ddab6956460ed
CREATE OR REPLACE FUNCTION private.taxonomy_existing_ai_category_preview_v1(p_ai_category text, p_public_description text, p_explicit_required_skills text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_label text;
 v_result jsonb;
 v_kind text;
 v_normalized_description text;
BEGIN
 IF p_ai_category IS NULL OR char_length(btrim(p_ai_category)) NOT BETWEEN 3 AND 120
    OR p_ai_category ~ '[<>{}\\]' OR p_ai_category ~ '[[:cntrl:]]'
 THEN RETURN jsonb_build_object(
   'action','CLARIFY','reason','INVALID_CATEGORY_LABEL',
   'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 v_label:=btrim(p_ai_category);
 v_normalized_description:=private.taxonomy_normalize_v1(coalesce(p_public_description,''));
 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_risk_rules r
  WHERE r.enabled AND r.decision='BLOCKED'
    AND (v_normalized_description ~ r.pattern
         OR private.taxonomy_normalize_v1(v_label) ~ r.pattern)
 ) THEN RETURN jsonb_build_object(
   'action','REJECT','reason','POSSIBLY_PROHIBITED_CONTENT',
   'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_risk_rules r
  WHERE r.enabled AND r.decision='REVIEW_REQUIRED'
    AND (v_normalized_description ~ r.pattern
         OR private.taxonomy_normalize_v1(v_label) ~ r.pattern)
 ) THEN RETURN jsonb_build_object(
   'action','SAFETY_REVIEW','reason','POSSIBLY_REGULATED_CONTENT',
   'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 v_result:=private.taxonomy_preview_v1(v_label);
 v_kind:=v_result->>'action';
 IF v_kind='REJECT' OR v_kind='SAFETY_REVIEW' THEN
  RETURN jsonb_build_object(
    'action',v_kind,
    'reason',coalesce(v_result->>'reason','CATALOG_RISK_POLICY'),
    'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 IF v_kind='CLARIFY' THEN
  RETURN jsonb_build_object(
    'action','CLARIFY','reason',coalesce(v_result->>'reason','UNVERIFIED_WORK_MEANING'),
    'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 IF v_kind='REUSE_EXISTING' THEN
  RETURN jsonb_build_object(
    'action','SUGGEST_EXISTING_SERVICE',
    'categoryId',v_result->'categoryId',
    'canonicalLabel',(SELECT label FROM private.work_taxonomy_categories WHERE id = (v_result->>'categoryId')::uuid),
    'catalogVersion',v_result->'catalogVersion',
    'requiresRequesterReview',true,
    'requiresTaskRevisionBinding',true,
    'requiresFullEligibility',true,
    'explicitRequiredSkillsPresent',cardinality(p_explicit_required_skills)>0,
    'descriptionSemanticallyVerified',false,
    'classificationAuthority','NONE',
    'notificationAuthority','NONE');
 END IF;
 IF v_kind='PROPOSE_AUTO_PROVISIONAL' THEN
  RETURN jsonb_build_object(
    'action','NOVEL_SERVICE_REVIEW',
    'reason','SERVER_SEMANTIC_ADMISSION_PENDING',
    'normalizedKey',v_result->'normalizedKey',
    'catalogVersion',v_result->'catalogVersion',
    'requiresRequesterReview',true,
    'requiresSemanticDeduplication',true,
    'requiresSafetyReview',true,
    'classificationAuthority','NONE',
    'notificationAuthority','NONE');
 END IF;
 RETURN jsonb_build_object(
  'action','CLARIFY','reason','CATALOG_LOOKUP_UNAVAILABLE',
  'classificationAuthority','NONE','notificationAuthority','NONE');
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_existing_ai_category_preview_v1(text,text,text[]) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_existing_ai_category_preview_v1(text,text,text[]) TO postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_existing_ai_category_preview_v1(text,text,text[]) TO service_role;
-- private.taxonomy_existing_ai_scoped_preview_v1__a37ee6a00ce3fe03.sql md5 e6fbbc401ec1e598d6abcc34707b9941
CREATE OR REPLACE FUNCTION private.taxonomy_existing_ai_scoped_preview_v1(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_scope text;
 v_raw jsonb;
 v_cat_id uuid;
 v_action text;
BEGIN
 v_scope:=private.taxonomy_execution_scope_v1(p_execution_location_mode);
 IF v_scope IS NULL THEN
  RETURN jsonb_build_object('action','CLARIFY','reason','EXECUTION_MODE_REQUIRED',
    'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;

 v_raw:=private.taxonomy_existing_ai_category_preview_v1(
   p_ai_category,p_public_description,p_explicit_required_skills);
 v_action:=v_raw->>'action';

 -- No speculative mode is ever substituted for a model suggestion.
 -- The claimed kind can reuse an established category ONLY if verified
 -- category-mode record exists for the relevant execution branch.
 IF v_action='SUGGEST_EXISTING_SERVICE' THEN
  BEGIN
   v_cat_id:=(v_raw->>'categoryId')::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CATALOG_ID_INVALID',
     'executionScope',v_scope,'classificationAuthority','NONE',
     'notificationAuthority','NONE');
  END;
  IF NOT EXISTS (
   SELECT 1 FROM private.work_taxonomy_category_modes m
   JOIN private.work_taxonomy_categories c ON c.id=m.category_id
   WHERE m.category_id=v_cat_id AND m.execution_scope=v_scope
     AND c.state<>'RETIRED'
  ) THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CATEGORY_NOT_IN_EXECUTION_SCOPE',
     'executionScope',v_scope,'requiresRequesterReview',true,
     'classificationAuthority','NONE','notificationAuthority','NONE');
  END IF;
  -- Parent/family names cannot be auto-interpreted as specific competencies.
  IF EXISTS (SELECT 1 FROM private.work_taxonomy_legacy_kind_map
             WHERE category_id=v_cat_id AND family_only)
    OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE id=v_cat_id AND parent_id IS NULL)
    OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE parent_id=v_cat_id AND state<>'RETIRED')
  THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CHOOSE_SPECIFIC_SERVICE',
     'executionScope',v_scope,'requiresRequesterReview',true,
     'classificationAuthority','NONE','notificationAuthority','NONE');
  END IF;
 END IF;

 -- For novel labels, the desired mode becomes a mandatory future binding,
 -- never a second free-floating category that the app cannot browse.
 -- Registration remains OFF and this function performs zero writes.
 RETURN v_raw || jsonb_build_object(
  'executionScope',v_scope,'requiresModeBinding',true,
  'requiresRequesterReview',true,'classificationAuthority','NONE',
  'notificationAuthority','NONE');
END $function$;
REVOKE ALL ON FUNCTION private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[]) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[]) TO postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[]) TO service_role;
-- public.rpc_taxonomy_ai_scoped_preview_service__0637f54814f8631f.sql md5 520bcfceddaf1938b1a5d8aced58d64a
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_ai_scoped_preview_service(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT private.taxonomy_existing_ai_scoped_preview_v1(
   p_execution_location_mode,p_ai_category,p_public_description,p_explicit_required_skills)
$function$;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[]) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[]) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[]) TO service_role;
-- private.taxonomy_worker_scoped_capability_preview_v1__0ac5b398cbd36473.sql md5 1805854b5d80c4122bd152a619c1ad4e
CREATE OR REPLACE FUNCTION private.taxonomy_worker_scoped_capability_preview_v1(p_execution_location_mode text, p_skill_label text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_scope text;
 v_preview jsonb;
 v_id uuid;
BEGIN
 v_scope:=private.taxonomy_execution_scope_v1(p_execution_location_mode);
 IF v_scope IS NULL THEN
  RETURN jsonb_build_object('action','CLARIFY','reason','WORKER_MODE_REQUIRED',
   'capabilityAuthority','NONE','notificationAuthority','NONE');
 END IF;
 v_preview:=private.taxonomy_preview_v1(p_skill_label);
 IF v_preview->>'action'='REUSE_EXISTING' THEN
  BEGIN v_id:=(v_preview->>'categoryId')::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CATALOG_ID_INVALID',
    'executionScope',v_scope,'capabilityAuthority','NONE','notificationAuthority','NONE');
  END;
  IF NOT EXISTS(
    SELECT 1 FROM private.work_taxonomy_category_modes m
    JOIN private.work_taxonomy_categories c ON c.id=m.category_id
    WHERE m.category_id=v_id AND m.execution_scope=v_scope AND c.state<>'RETIRED'
  ) THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','SKILL_NOT_IN_WORKER_MODE',
    'executionScope',v_scope,'capabilityAuthority','NONE','notificationAuthority','NONE');
  END IF;
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_legacy_kind_map
     WHERE category_id=v_id AND family_only)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE id=v_id AND parent_id IS NULL)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE parent_id=v_id AND state<>'RETIRED')
  THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CONFIRM_SPECIFIC_WORK_TYPE',
    'executionScope',v_scope,'capabilityAuthority','NONE','notificationAuthority','NONE');
  END IF;
 END IF;
 RETURN v_preview || jsonb_build_object(
  'executionScope',v_scope,'requiresWorkerReview',true,
  'requiresExplicitWorkerConfirmation',true,
  'capabilityAuthority','NONE','notificationAuthority','NONE');
END $function$;
REVOKE ALL ON FUNCTION private.taxonomy_worker_scoped_capability_preview_v1(text,text) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_worker_scoped_capability_preview_v1(text,text) TO postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_worker_scoped_capability_preview_v1(text,text) TO service_role;
-- public.rpc_taxonomy_worker_scoped_preview_service__906ce24798a1f379.sql md5 33233a1e0bd7d178fc665d5711dc37d9
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_worker_scoped_preview_service(p_execution_location_mode text, p_skill_label text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT private.taxonomy_worker_scoped_capability_preview_v1(
   p_execution_location_mode,p_skill_label)
$function$;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_worker_scoped_preview_service(text,text) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_worker_scoped_preview_service(text,text) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_worker_scoped_preview_service(text,text) TO service_role;
-- private.taxonomy_first_plan_complete_receipt_v1__fe3fd7877180900e.sql md5 7e8342ceb347cd2c8cdf306c604c4f1a
CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_complete_receipt_v1(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_safety text, p_turn jsonb, p_taxonomy_plan jsonb, p_completion_digest text, p_was_completed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE h private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE; captured jsonb;resolved jsonb;
 v_turn_id uuid;v_version bigint;v_proposals jsonb;v_digest text;
 v_input_digest text;
 v_category jsonb;v_geography jsonb;v_handoff jsonb;v_mode text;v_count integer;
 v_typed boolean;v_expected jsonb;v_capture jsonb;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_DENIED' USING errcode='42501'; END IF;
 IF p_turn->>'conversationId' IS DISTINCT FROM p_conversation_id::text
 OR p_turn->>'clientRequestId' IS DISTINCT FROM p_client_request_id::text
 OR (p_purpose='WORKER_CAPABILITY' AND p_turn->>'attemptId' IS DISTINCT FROM p_attempt_id::text) THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 IF p_turn->>'state' IS DISTINCT FROM 'SUCCEEDED' THEN
  RETURN jsonb_build_object('state','NOT_ELIGIBLE','authority','NONE'); END IF;
 v_turn_id:=(p_turn->>'turnId')::uuid;
 IF v_turn_id IS NULL OR p_was_completed IS NULL OR p_completion_digest IS NULL
 OR p_completion_digest !~ '^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 -- Need's public receipt deliberately has no attemptId. Bind it to the exact
 -- durable command instead of demanding a Worker-only field from the receipt.
 IF p_purpose='NEED_SERVICE' THEN
  IF NOT EXISTS(SELECT 1 FROM private.ai_need_turn_commands t
    WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
      AND t.client_request_id=p_client_request_id AND t.turn_id=v_turn_id
      AND t.attempt_id=p_attempt_id AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL)
   OR p_turn IS DISTINCT FROM private.ai_need_turn_status(p_account_id,p_conversation_id,p_client_request_id) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 ELSIF p_purpose='WORKER_CAPABILITY' THEN
  IF NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t
    WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
      AND t.client_request_id=p_client_request_id AND t.turn_id=v_turn_id
      AND t.attempt_id=p_attempt_id AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL)
   OR p_turn IS DISTINCT FROM private.worker_ai_turn_document(v_turn_id) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 ELSE RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 IF p_purpose='NEED_SERVICE' AND p_turn#>>'{receipt,safety}' IS DISTINCT FROM p_safety THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 IF p_safety IS NULL OR p_safety NOT IN('ALLOW','CLARIFY') THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_SAFETY_INVALID' USING errcode='22023'; END IF;
 v_typed:=p_taxonomy_plan->>'schema' IS NOT DISTINCT FROM 'CATALOG_CAPTURE_V2';
 IF v_typed THEN
  IF jsonb_typeof(p_taxonomy_plan) IS DISTINCT FROM 'object'
   OR NOT(p_taxonomy_plan ?& ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals'])
   OR p_taxonomy_plan-ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals']<>'{}'::jsonb
   OR p_taxonomy_plan->>'purpose' IS DISTINCT FROM p_purpose
   OR jsonb_typeof(p_taxonomy_plan->'catalogVersion') IS DISTINCT FROM 'number'
   OR (p_taxonomy_plan->>'catalogVersion')!~'^[1-9][0-9]{0,15}$'
   OR jsonb_typeof(p_taxonomy_plan->'catalogFingerprint') IS DISTINCT FROM 'string'
   OR (p_taxonomy_plan->>'catalogFingerprint')!~'^[0-9a-f]{64}$'
   OR jsonb_typeof(p_taxonomy_plan->'proposals') IS DISTINCT FROM 'array'
   OR pg_column_size(p_taxonomy_plan)>262144
  THEN RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 ELSIF jsonb_typeof(p_taxonomy_plan) IS DISTINCT FROM 'object'
 OR NOT(p_taxonomy_plan ?& array['catalogVersion','proposals','anchors'])
 OR p_taxonomy_plan-array['catalogVersion','proposals','anchors']<>'{}'::jsonb
 OR jsonb_typeof(p_taxonomy_plan->'catalogVersion') IS DISTINCT FROM 'number'
 OR (p_taxonomy_plan->>'catalogVersion') !~ '^[1-9][0-9]*$'
 OR jsonb_typeof(p_taxonomy_plan->'proposals') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_taxonomy_plan->'anchors') IS DISTINCT FROM 'array'
 OR pg_column_size(p_taxonomy_plan)>262144 THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 v_version:=(p_taxonomy_plan->>'catalogVersion')::bigint;
 v_proposals:=p_taxonomy_plan->'proposals';
 IF jsonb_array_length(v_proposals)<1 THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 v_digest:=encode(extensions.digest(v_proposals::text,'sha256'),'hex');
 v_input_digest:=encode(extensions.digest(p_taxonomy_plan::text,'sha256'),'hex');
 SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1
  WHERE account_id=p_account_id AND purpose=p_purpose AND turn_id=v_turn_id;
 IF FOUND THEN
  IF h.conversation_id IS DISTINCT FROM p_conversation_id
  OR h.client_request_id IS DISTINCT FROM p_client_request_id
  OR h.attempt_id IS DISTINCT FROM p_attempt_id
  OR h.catalog_version IS DISTINCT FROM v_version OR h.payload_digest IS DISTINCT FROM v_digest
  OR h.proposals IS DISTINCT FROM v_proposals THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  -- A legacy completed hint cannot acquire new catalog authority on replay.
  IF h.catalog_resolution IS NULL THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_MISSING' USING errcode='PT409'; END IF;
  IF h.catalog_resolution->>'inputDigest' IS DISTINCT FROM v_input_digest
  OR h.catalog_resolution->>'completionDigest' IS DISTINCT FROM p_completion_digest THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  resolved:=h.catalog_resolution;
  RETURN jsonb_build_object('state',resolved->>'state','authority',
   CASE WHEN NOT v_typed AND resolved->>'state'='RESOLVED' THEN 'CATALOG_ONLY' ELSE 'NONE' END,'applicability','NOT_EVALUATED')
   ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
 END IF;
 IF p_was_completed THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_MISSING' USING errcode='PT409'; END IF;
 IF p_purpose='NEED_SERVICE' THEN
  SELECT count(*) INTO v_count FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.category';
  IF v_count<>1 OR (NOT v_typed AND jsonb_array_length(v_proposals)<>1) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
  SELECT fact_value INTO v_category FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.category';
  SELECT fact_value INTO v_geography FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.task_geography';
  SELECT fact_value INTO v_handoff FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.handoff';
  v_mode:=CASE WHEN v_geography->>'mode'='REMOTE' THEN 'REMOTE'
   WHEN v_geography->>'mode' IN('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END;
  IF v_typed THEN
   -- Reuse the already existing explicit geography fact. Neither category
   -- choices nor the model's plan may invent a second execution option.
   IF jsonb_typeof(v_category) IS DISTINCT FROM 'string' OR v_mode IS NULL
    OR (v_geography?'acceptsRemote' AND jsonb_typeof(v_geography->'acceptsRemote') IS DISTINCT FROM 'boolean')
    OR (v_geography->'acceptsRemote'='true'::jsonb AND v_geography->>'mode' NOT IN ('STATIONARY','AREA_BASED'))
   THEN RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
   v_expected:=jsonb_build_array(jsonb_build_object('service',v_category,'mode',v_mode));
   IF v_geography->'acceptsRemote'='true'::jsonb THEN
    v_expected:=v_expected||jsonb_build_array(jsonb_build_object('service',v_category,'mode','REMOTE'));
   END IF;
   IF jsonb_array_length(v_proposals)<>jsonb_array_length(v_expected)
    OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_proposals) plan
     WHERE NOT v_expected @> jsonb_build_array(jsonb_build_object('service',plan->'service','mode',plan->'mode'))
      OR (plan->>'mode'='REMOTE' AND (private.taxonomy_handoff_valid_v1(v_handoff) IS NOT TRUE
        OR plan->'handoff' IS DISTINCT FROM v_handoff))
      OR (plan->>'mode'='ON_SITE' AND plan?'handoff'))
   THEN RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
  ELSIF jsonb_typeof(v_category) IS DISTINCT FROM 'string' OR v_mode IS NULL
  OR private.taxonomy_normalize_v1(v_proposals#>>'{0,service}') IS DISTINCT FROM private.taxonomy_normalize_v1(v_category#>>'{}')
  OR v_proposals#>>'{0,mode}' IS DISTINCT FROM v_mode
  OR coalesce(v_proposals#>'{0,handoff}','null'::jsonb) IS DISTINCT FROM
     coalesce(CASE WHEN v_mode='REMOTE' THEN v_handoff END,'null'::jsonb) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
 END IF;
 IF v_typed AND p_purpose='WORKER_CAPABILITY' THEN
  -- Existing capture writer independently checks current owned offered skills.
  -- These are proposals, never saved mode or legal-capacity consent.
  SELECT coalesce(jsonb_agg(jsonb_build_object('service',p->'service','mode',p->'mode') ORDER BY ord),'[]'::jsonb)
  INTO v_expected FROM jsonb_array_elements(v_proposals) WITH ORDINALITY x(p,ord);
 END IF;
 -- Existing writer owns bounded shape, USER-offered worker skills, source hash,
 -- completed attempt, lifecycle lock, idempotency and persistent hint storage.
 captured:=public.rpc_taxonomy_capture_gemini_turn_hints_service(p_account_id,p_conversation_id,
  p_client_request_id,v_turn_id,p_attempt_id,p_purpose,v_version,v_proposals);
 IF captured->>'action' IS DISTINCT FROM 'HINT_CAPTURED' OR captured->>'authority' IS DISTINCT FROM 'NONE' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_CAPTURE_RECEIPT_INVALID' USING errcode='55000'; END IF;
 SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1
  WHERE account_id=p_account_id AND purpose=p_purpose AND turn_id=v_turn_id;
 IF v_typed THEN
  SELECT p_taxonomy_plan||jsonb_build_object('proposals',coalesce(jsonb_agg(p-'handoff' ORDER BY ord),'[]'::jsonb))
   INTO v_capture FROM jsonb_array_elements(v_proposals) WITH ORDINALITY x(p,ord);
  -- The turn's existing receipt is sufficient: no catalog mutation, aliases,
  -- lexical resolver, new table or provider request before owner confirmation.
  BEGIN
   PERFORM private.taxonomy_validate_capture_v2(v_capture,p_purpose,v_expected);
   resolved:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED',
     'inputDigest',v_input_digest,'catalogFingerprint',p_taxonomy_plan->>'catalogFingerprint');
   IF p_purpose='NEED_SERVICE' THEN
    resolved:=resolved||jsonb_build_object('classificationInputDigest',
      private.taxonomy_need_classification_digest_v2(p_account_id,p_conversation_id));
   END IF;
  EXCEPTION WHEN serialization_failure THEN
   IF SQLERRM IS DISTINCT FROM 'CATALOG_V2_BINDING_STALE' THEN RAISE; END IF;
   resolved:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','DEFERRED','code','CATALOG_CHANGED',
     'inputDigest',v_input_digest,'catalogFingerprint',p_taxonomy_plan->>'catalogFingerprint');
  END;
 ELSE
  resolved:=private.taxonomy_resolve_turn_catalog_v1(h.id,v_input_digest,p_taxonomy_plan->'anchors',p_safety);
 END IF;
 resolved:=resolved||jsonb_build_object('completionDigest',p_completion_digest);
 UPDATE private.work_taxonomy_gemini_turn_hints_v1 SET catalog_resolution=resolved WHERE id=h.id;
 RETURN jsonb_build_object('state',resolved->>'state','authority',
  CASE WHEN NOT v_typed AND resolved->>'state'='RESOLVED' THEN 'CATALOG_ONLY' ELSE 'NONE' END,'applicability','NOT_EVALUATED')
  ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
END; $function$;
REVOKE ALL ON FUNCTION private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean) TO postgres;
-- public.rpc_taxonomy_capture_gemini_turn_hints_service__99384f568bc7ea91.sql md5 6219f1a3be192e34507e20ee8a5983a7
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_capture_gemini_turn_hints_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_turn_id uuid, p_attempt_id uuid, p_purpose text, p_catalog_version bigint, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_source text;v_digest text;v_existing private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 v_row jsonb;v_count integer;v_seen text[]:=ARRAY[]::text[];v_normalized text;v_typed boolean;
BEGIN
 PERFORM private.closure_assert_open(p_account_id);
 -- Definer privileges alone are not authorization; require the actual JWT role.
 IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_DENIED' USING errcode='42501';
 END IF;
 IF p_account_id IS NULL OR p_conversation_id IS NULL OR
    p_client_request_id IS NULL OR p_turn_id IS NULL OR p_attempt_id IS NULL OR
    p_purpose NOT IN ('WORKER_CAPABILITY','NEED_SERVICE') OR
    coalesce(p_catalog_version,0) < 1 OR
    jsonb_typeof(p_proposals) IS DISTINCT FROM 'array' OR
    pg_column_size(p_proposals)>262144 THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_INVALID' USING errcode='22023';
 END IF;
 v_count:=jsonb_array_length(p_proposals);
 v_typed:=p_proposals#>>'{0,schema}' IS NOT DISTINCT FROM 'CATALOG_PROPOSAL_V2';
 IF (p_purpose='WORKER_CAPABILITY' AND v_count NOT BETWEEN 1 AND 200)
    OR (p_purpose='NEED_SERVICE' AND v_count NOT BETWEEN 1 AND (CASE WHEN v_typed THEN 2 ELSE 6 END)) THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_INVALID' USING errcode='22023';
 END IF;
 FOR v_row IN SELECT value FROM jsonb_array_elements(p_proposals) LOOP
   IF v_typed THEN
    -- Only a bounded untrusted hint here. Full structural validation belongs
    -- to the existing owned completion and final signed Save, not a second resolver.
    IF jsonb_typeof(v_row) IS DISTINCT FROM 'object'
     OR v_row->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2'
     OR v_row->'version' IS DISTINCT FROM to_jsonb(p_catalog_version)
     OR jsonb_typeof(v_row->'catalogFingerprint') IS DISTINCT FROM 'string'
     OR (v_row->>'catalogFingerprint')!~'^[0-9a-f]{64}$'
     OR jsonb_typeof(v_row->'service') IS DISTINCT FROM 'string'
     OR char_length(v_row->>'service') NOT BETWEEN 3 AND 120
     OR v_row->>'service'<>btrim(v_row->>'service')
     OR v_row->>'mode' IS NULL OR v_row->>'mode' NOT IN ('ON_SITE','REMOTE')
     OR (v_row?'handoff' AND (v_row->>'mode'<>'REMOTE' OR private.taxonomy_handoff_valid_v1(v_row->'handoff') IS NOT TRUE))
    THEN RAISE EXCEPTION 'TAXONOMY_CAPTURE_PLAN_INVALID' USING errcode='22023'; END IF;
   ELSIF jsonb_typeof(v_row)<>'object'
      OR NOT (v_row ?& array['service','mode','action','categoryId','parentId','proposedPath','reason','catalogVersion'])
      OR (v_row-array['service','mode','action','categoryId','parentId','proposedPath','reason','catalogVersion','handoff'])<>'{}'::jsonb
      OR (v_row?'handoff' AND (v_row->>'mode'<>'REMOTE'
          OR NOT private.taxonomy_handoff_valid_v1(v_row->'handoff')))
      OR jsonb_typeof(v_row->'service') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'reason') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'mode') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'action') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'categoryId') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'parentId') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'catalogVersion') IS DISTINCT FROM 'number'
      OR char_length(btrim(v_row->>'service')) NOT BETWEEN 3 AND 120
      OR char_length(btrim(v_row->>'reason')) NOT BETWEEN 10 AND 1000
      OR v_row->>'mode' NOT IN ('REMOTE','ON_SITE')
      OR v_row->>'action' NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
      OR (v_row->>'catalogVersion')::bigint IS DISTINCT FROM p_catalog_version
      OR jsonb_typeof(v_row->'proposedPath')<>'array'
      OR (v_row->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') AND
          (v_row->>'categoryId' IS NULL OR v_row->>'categoryId'=''
           OR v_row->>'parentId'<>'' OR jsonb_array_length(v_row->'proposedPath')<>0))
      OR (v_row->>'action'='CREATE_CHILD' AND
          (v_row->>'categoryId'<>'' OR v_row->>'parentId' IS NULL
           OR v_row->>'parentId'='' OR jsonb_array_length(v_row->'proposedPath')<1))
      OR (v_row->>'action'='CREATE_NEW_BRANCH' AND
          (v_row->>'categoryId'<>'' OR v_row->>'parentId'<>''
           OR jsonb_array_length(v_row->'proposedPath')<1))
   THEN RAISE EXCEPTION 'TAXONOMY_CAPTURE_PLAN_INVALID' USING errcode='22023'; END IF;
   -- Identity duplicates cannot be used to smuggle another mode/service.
   -- The canonical normalizer collapses Serbian Cyrillic/Latin variants.
   v_normalized:=private.taxonomy_normalize_v1(v_row->>'service');
   IF p_purpose='WORKER_CAPABILITY' OR v_typed THEN v_normalized:=v_normalized||'|'||(v_row->>'mode'); END IF;
   IF v_normalized IS NULL OR char_length(v_normalized)<3 OR v_normalized=ANY(v_seen) THEN
     RAISE EXCEPTION 'TAXONOMY_CAPTURE_DUPLICATE_OR_INVALID_SERVICE' USING errcode='22023';
   END IF;
   v_seen:=array_append(v_seen,v_normalized);
 END LOOP;

 -- Only a DURABLY COMPLETED turn with the exact owner/attempt identity
 -- can produce a hint. A claimed/failed/cancelled or forged turn cannot.
 IF p_purpose='WORKER_CAPABILITY' THEN
   -- Completion takes this same lock before revision + 1. Hold it until the
   -- hint is inserted so a later completion cannot lend its source hash to
   -- an older succeeded turn.
   PERFORM 1 FROM private.worker_ai_sessions
    WHERE account_id=p_account_id AND conversation_id=p_conversation_id FOR UPDATE;
   SELECT encode(extensions.digest(
     convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex')
   INTO v_source
   FROM private.worker_ai_turns t
   JOIN private.worker_ai_sessions s
     ON s.account_id=t.account_id AND s.conversation_id=t.conversation_id
   WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
     AND t.client_request_id=p_client_request_id
     AND t.turn_id=p_turn_id AND t.attempt_id=p_attempt_id
     AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL
     AND t.completion_hash ~ '^[0-9a-f]{64}$'
     AND t.source_revision+1=s.revision;
 ELSE
   -- Need completion serializes on the owned conversation. Its durable
   -- receipt names the assistant message produced by that exact completion.
   -- Refuse a late capture after another turn/message, or during a new turn.
   PERFORM 1 FROM public.ai_conversations
    WHERE id=p_conversation_id AND account_id=p_account_id FOR UPDATE;
   SELECT encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex')
   INTO v_source
   FROM private.ai_need_turn_commands t
   JOIN public.ai_conversations c ON c.id=t.conversation_id
   JOIN public.ai_messages message ON message.conversation_id=c.id
     AND message.account_id=p_account_id AND message.role='ASSISTANT'
     AND message.id::text=t.receipt->>'assistantMessageId'
   WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
     AND t.client_request_id=p_client_request_id
     AND t.turn_id=p_turn_id AND t.attempt_id=p_attempt_id
     AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL AND c.account_id=p_account_id
     AND c.purpose='NEED_INTAKE'
     AND t.receipt->'authoritative'='true'::jsonb
     AND t.receipt->>'schemaVersion'='NEED_FACT_V2'
     AND NOT EXISTS(SELECT 1 FROM public.ai_messages newer
       WHERE newer.conversation_id=c.id AND newer.sequence_no>message.sequence_no)
     AND NOT EXISTS(SELECT 1 FROM private.ai_need_turn_commands newer
       WHERE newer.conversation_id=c.id AND newer.account_id=p_account_id
         AND (newer.state='PROCESSING' OR
           (newer.state='SUCCEEDED' AND newer.updated_at>t.updated_at)));
 END IF;
 IF v_source IS NULL THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_TURN_UNCONFIRMED' USING errcode='42501';
 END IF;
 -- A succeeded LLM turn is NOT proof that any named service is in the current
 -- worker profile. The candidate's saved skills must contain every proposed
 -- service now, including after a later correction/removal in the same turn.
 -- A partial set is permitted as an untrusted hint, but the eventual owner
 -- review will refuse READY unless it covers ALL current services.
 IF p_purpose='WORKER_CAPABILITY' AND EXISTS(
    SELECT 1 FROM jsonb_array_elements(p_proposals) proposal(value)
    WHERE NOT EXISTS(
      SELECT 1 FROM private.worker_ai_sessions s,
        LATERAL jsonb_array_elements_text(s.candidate->'skills') offered(skill)
      WHERE s.account_id=p_account_id AND s.conversation_id=p_conversation_id
        AND (CASE WHEN v_typed THEN offered.skill=proposal.value->>'service'
          ELSE private.taxonomy_normalize_v1(offered.skill)=private.taxonomy_normalize_v1(proposal.value->>'service') END)
    )
 ) THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_WORKER_SERVICE_NOT_OFFERED' USING errcode='22023';
 END IF;
 v_digest:=encode(extensions.digest(p_proposals::text,'sha256'),'hex');
 INSERT INTO private.work_taxonomy_gemini_turn_hints_v1(
   purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,
   source_fingerprint,catalog_version,proposals,payload_digest)
 VALUES(p_purpose,p_account_id,p_conversation_id,p_client_request_id,
   p_turn_id,p_attempt_id,v_source,p_catalog_version,p_proposals,v_digest)
 ON CONFLICT(purpose,account_id,turn_id) DO NOTHING;
 SELECT * INTO v_existing FROM private.work_taxonomy_gemini_turn_hints_v1
   WHERE purpose=p_purpose AND account_id=p_account_id AND turn_id=p_turn_id;
 IF NOT FOUND OR v_existing.client_request_id<>p_client_request_id
   OR v_existing.attempt_id<>p_attempt_id
   OR v_existing.conversation_id<>p_conversation_id
   OR v_existing.source_fingerprint<>v_source
   OR v_existing.catalog_version<>p_catalog_version
   OR v_existing.payload_digest<>v_digest
   OR v_existing.proposals IS DISTINCT FROM p_proposals THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_REPLAY_CONFLICT' USING errcode='22023';
 END IF;
 RETURN jsonb_build_object('action','HINT_CAPTURED','authority','NONE');
END $function$;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb) TO service_role;
-- private.taxonomy_validate_capture_v2__71e318b781b782fd.sql md5 2d2a9d7d2cd5d7f87261813b29079c9e
CREATE OR REPLACE FUNCTION private.taxonomy_validate_capture_v2(p_capture jsonb, p_purpose text, p_expected jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_env jsonb; v_version bigint; v_fp text; v_p jsonb; v_slot jsonb;
 v_seen jsonb:='[]'; v_expected jsonb:='[]'; v_identities jsonb:='{}';
 v_reverse jsonb:='{}'; v_new_keys jsonb:='{}'; v_identity jsonb;
 v_node jsonb; v_parent jsonb; v_part jsonb; v_prefix jsonb; v_last jsonb;
 v_action text; v_service text; v_mode text; v_key text; v_existing boolean;
 v_count integer;
BEGIN
 IF p_purpose IS NULL OR p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY')
  OR jsonb_typeof(p_capture) IS DISTINCT FROM 'object'
  OR NOT (p_capture ?& ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals'])
  OR p_capture-ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals']<>'{}'
  OR p_capture->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
  OR p_capture->>'purpose' IS DISTINCT FROM p_purpose
  OR jsonb_typeof(p_capture->'catalogVersion') IS DISTINCT FROM 'number'
  OR (p_capture->>'catalogVersion') !~ '^[1-9][0-9]{0,15}$'
  OR jsonb_typeof(p_capture->'catalogFingerprint') IS DISTINCT FROM 'string'
  OR jsonb_typeof(p_capture->'proposals') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_expected) IS DISTINCT FROM 'array'
  OR octet_length(p_capture::text)>262144 THEN
  RAISE EXCEPTION 'CATALOG_V2_CAPTURE_INVALID' USING ERRCODE='22023';
 END IF;
 v_count:=jsonb_array_length(p_expected);
 IF v_count NOT BETWEEN 1 AND 200 OR jsonb_array_length(p_capture->'proposals')<>v_count THEN
  RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
 END IF;
 FOR v_slot IN SELECT value FROM jsonb_array_elements(p_expected) LOOP
  IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
   OR NOT (v_slot ?& ARRAY['service','mode']) OR v_slot-ARRAY['service','mode']<>'{}'
   OR jsonb_typeof(v_slot->'service') IS DISTINCT FROM 'string'
   OR char_length(v_slot->>'service') NOT BETWEEN 3 AND 120
   OR v_slot->>'service'<>btrim(v_slot->>'service')
   OR (v_slot->>'service')~'[[:cntrl:]]'
   OR jsonb_typeof(v_slot->'mode') IS DISTINCT FROM 'string'
   OR v_slot->>'mode' NOT IN ('ON_SITE','REMOTE')
   OR v_expected @> jsonb_build_array(v_slot) THEN
   RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
  END IF;
  v_expected:=v_expected||jsonb_build_array(v_slot);
 END LOOP;
 IF p_purpose='NEED_SERVICE' AND (SELECT count(DISTINCT e->>'service') FROM jsonb_array_elements(v_expected) e)<>1 THEN
  RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
 END IF;
 v_version:=(p_capture->>'catalogVersion')::bigint;
 v_fp:=p_capture->>'catalogFingerprint';
 v_env:=private.taxonomy_lock_bound_catalog_v2(v_version,v_fp);
 FOR v_p IN SELECT value FROM jsonb_array_elements(p_capture->'proposals') LOOP
  IF jsonb_typeof(v_p) IS DISTINCT FROM 'object'
   OR NOT (v_p ?& ARRAY['schema','version','catalogFingerprint','action','service','mode'])
   OR v_p->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2'
   OR v_p->'version' IS DISTINCT FROM to_jsonb(v_version)
   OR v_p->>'catalogFingerprint' IS DISTINCT FROM v_fp THEN
   RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
  END IF;
  v_service:=v_p->>'service'; v_mode:=v_p->>'mode'; v_action:=v_p->>'action';
  v_slot:=jsonb_build_object('service',v_p->'service','mode',v_p->'mode');
  IF NOT v_expected @> jsonb_build_array(v_slot) OR v_seen @> jsonb_build_array(v_slot) THEN
   RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
  END IF;
  v_seen:=v_seen||jsonb_build_array(v_slot);
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   IF NOT (v_p ? 'categoryId') OR v_p-ARRAY['schema','version','catalogFingerprint','action','service','mode','categoryId']<>'{}'
    OR jsonb_typeof(v_p->'categoryId') IS DISTINCT FROM 'string'
    OR (v_p->>'categoryId') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN
    RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
   END IF;
   SELECT n INTO v_node FROM jsonb_array_elements(v_env->'snapshot'->'nodes') n WHERE n->>'id'=v_p->>'categoryId';
   IF v_node->>'kind' IS DISTINCT FROM 'SERVICE'
    OR (v_action='REUSE_EXISTING') IS DISTINCT FROM (v_node->'modes' ? v_mode) THEN
    RAISE EXCEPTION 'CATALOG_V2_SERVICE_MODE_INVALID' USING ERRCODE='22023';
   END IF;
   v_identity:=jsonb_build_array('ID',v_p->'categoryId');
  ELSIF v_action IN ('CREATE_CHILD','CREATE_NEW_BRANCH') THEN
   IF NOT (v_p ?& ARRAY['parentId','path']) OR v_p-ARRAY['schema','version','catalogFingerprint','action','service','mode','parentId','path']<>'{}'
    OR jsonb_typeof(v_p->'parentId') IS DISTINCT FROM 'string'
    OR (v_p->>'parentId') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
    OR jsonb_typeof(v_p->'path') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
   END IF;
   IF jsonb_array_length(v_p->'path') NOT BETWEEN 1 AND 32 THEN
    RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
   END IF;
   SELECT n INTO v_parent FROM jsonb_array_elements(v_env->'snapshot'->'nodes') n WHERE n->>'id'=v_p->>'parentId';
   IF v_parent IS NULL OR (v_action='CREATE_NEW_BRANCH') IS DISTINCT FROM (v_parent->>'kind'='ROOT') THEN
    RAISE EXCEPTION 'CATALOG_V2_PARENT_INVALID' USING ERRCODE='22023';
   END IF;
   v_prefix:=jsonb_build_array(v_p->'parentId');
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    IF jsonb_typeof(v_part) IS DISTINCT FROM 'object'
     OR NOT (v_part ?& ARRAY['kind','label','modes']) OR v_part-ARRAY['kind','label','modes']<>'{}'
     OR jsonb_typeof(v_part->'kind') IS DISTINCT FROM 'string'
     OR v_part->>'kind' NOT IN ('GROUP','SERVICE')
     OR jsonb_typeof(v_part->'label') IS DISTINCT FROM 'string'
     OR char_length(v_part->>'label') NOT BETWEEN 3 AND 120
     OR v_part->>'label'<>btrim(v_part->>'label') OR (v_part->>'label')~'[[:cntrl:]]|^[[:space:]]|[[:space:]]$'
     OR jsonb_typeof(v_part->'modes') IS DISTINCT FROM 'array' THEN
     RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
    END IF;
    IF (v_part->>'kind'='GROUP' AND jsonb_array_length(v_part->'modes')<>0)
     OR (v_part->>'kind'='SERVICE' AND jsonb_array_length(v_part->'modes') NOT BETWEEN 1 AND 2)
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_part->'modes') m WHERE m NOT IN ('"ON_SITE"'::jsonb,'"REMOTE"'::jsonb))
     OR (SELECT count(DISTINCT m) FROM jsonb_array_elements(v_part->'modes') m)<>jsonb_array_length(v_part->'modes') THEN
     RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
    END IF;
    v_key:=private.taxonomy_normalize_v1(v_part->>'label');
    IF v_key IS NULL OR char_length(v_key) NOT BETWEEN 3 AND 160 OR v_key='ostalo'
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.canonical_key=v_key)
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.normalized_key=v_key) THEN
     RAISE EXCEPTION 'CATALOG_V2_IDENTITY_REVIEW_REQUIRED' USING ERRCODE='22023';
    END IF;
    -- Existing canonical/alias rows are never silently merged. Shared new
    -- path prefixes are allowed only when their complete typed path agrees.
    v_prefix:=v_prefix||jsonb_build_array(v_part);
    IF v_new_keys ? v_key AND v_new_keys->v_key IS DISTINCT FROM v_prefix THEN
     RAISE EXCEPTION 'CATALOG_V2_IDENTITY_REVIEW_REQUIRED' USING ERRCODE='22023';
    END IF;
    v_new_keys:=v_new_keys||jsonb_build_object(v_key,v_prefix);
    v_last:=v_part;
   END LOOP;
   IF v_last->>'kind' IS DISTINCT FROM 'SERVICE' OR NOT (v_last->'modes' ? v_mode) THEN
    RAISE EXCEPTION 'CATALOG_V2_SERVICE_MODE_INVALID' USING ERRCODE='22023';
   END IF;
   v_identity:=jsonb_build_array('PATH',v_action,v_p->'parentId',v_p->'path');
  ELSE
   RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
  END IF;
  IF (v_identities ? v_service AND v_identities->v_service IS DISTINCT FROM v_identity)
   OR (v_reverse ? (v_identity::text) AND v_reverse->>(v_identity::text) IS DISTINCT FROM v_service) THEN
   RAISE EXCEPTION 'CATALOG_V2_IDENTITY_CONFLICT' USING ERRCODE='22023';
  END IF;
  v_identities:=v_identities||jsonb_build_object(v_service,v_identity);
  v_reverse:=v_reverse||jsonb_build_object(v_identity::text,v_service);
 END LOOP;
 -- 09.12.2026: a new SERVICE may list every mode the work can be done in, and a
 -- new path may contain a broader SERVICE ancestor. Only the requested slot is
 -- the person's request; catalog structure grants no capability or consent.
 -- Returning the original capture is not a grant or a new signed envelope.
 RETURN p_capture;
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) TO postgres;
-- private.taxonomy_apply_reviewed_capture_v2__8a42e4363e21c133.sql md5 037c6897e18b147f2e9deb78f4238486
CREATE OR REPLACE FUNCTION private.taxonomy_apply_reviewed_capture_v2(p_capture jsonb, p_purpose text, p_expected jsonb, p_request_key uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_capture jsonb; v_p jsonb; v_part jsonb; v_mode text; v_action text;
 v_category uuid; v_parent uuid; v_key text; v_label text; v_kind text;
 v_service text; v_ref text; v_version bigint; v_changed boolean;
 v_created integer:=0; v_extended integer:=0; v_created_ids jsonb:='{}';
 v_items jsonb:='[]'; v_post jsonb; v_risk text;
BEGIN
 IF p_request_key IS NULL THEN
  RAISE EXCEPTION 'CATALOG_V2_REQUEST_REQUIRED' USING ERRCODE='22023';
 END IF;
 v_capture:=private.taxonomy_validate_capture_v2(p_capture,p_purpose,p_expected);
 SELECT catalog_version INTO STRICT v_version FROM private.work_taxonomy_control WHERE singleton;
 v_ref:='REVIEWED_BATCH_V2:'||p_request_key::text;
 -- Preserve current admission safety. Do not replace it with semantic
 -- keyword matching; the existing risk triage is a separate safety gate.
 FOR v_p IN SELECT value FROM jsonb_array_elements(v_capture->'proposals') LOOP
  v_action:=v_p->>'action'; v_service:=v_p->>'service';
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   -- An existing SERVICE chosen by ID needs no lexical check of the task's own words.
   NULL;
  ELSE
   -- The new service's canonical label need not repeat the task's own title.
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    v_label:=v_part->>'label'; v_kind:=v_part->>'kind';
    v_risk:=private.taxonomy_risk_triage_v1(v_label);
    -- Safety rules stay; the old list of "vague" words was a lexical classifier.
    IF v_risk IS NULL OR v_risk IN ('BLOCKED','REVIEW_REQUIRED')
     OR v_label~'[<>{}\\]' OR private.taxonomy_normalize_v1(v_label)!~'[[:alpha:]]' THEN
     RAISE EXCEPTION 'CATALOG_V2_SAFETY_REVIEW_REQUIRED' USING ERRCODE='42501';
    END IF;
   END LOOP;
  END IF;
 END LOOP;
 SELECT EXISTS(SELECT 1 FROM jsonb_array_elements(v_capture->'proposals') p
  WHERE p->>'action'<>'REUSE_EXISTING') INTO v_changed;
 IF v_changed THEN
  IF v_version>=9007199254740991 THEN
   RAISE EXCEPTION 'CATALOG_V2_VERSION_LIMIT' USING ERRCODE='55000';
  END IF;
  UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
   WHERE singleton RETURNING catalog_version INTO STRICT v_version;
 END IF;
 FOR v_p IN SELECT value FROM jsonb_array_elements(v_capture->'proposals') LOOP
  v_action:=v_p->>'action'; v_service:=v_p->>'service'; v_mode:=v_p->>'mode';
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   v_category:=(v_p->>'categoryId')::uuid;
   SELECT canonical_key INTO STRICT v_key FROM private.work_taxonomy_categories WHERE id=v_category;
   IF v_action='EXTEND_MODE' THEN
    INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
     VALUES(v_category,v_mode,v_ref);
    v_extended:=v_extended+1;
    INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
     VALUES('CORRECTED',v_category,v_key,v_version,v_ref);
   ELSE
    INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
     VALUES('EXISTING_REUSED',v_category,v_key,v_version,v_ref);
   END IF;
  ELSE
   v_parent:=(v_p->>'parentId')::uuid;
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    v_label:=v_part->>'label'; v_kind:=v_part->>'kind';
    v_key:=private.taxonomy_normalize_v1(v_label);
    IF v_created_ids ? v_key THEN
     -- Only a prefix proven identical in THIS prevalidated batch is reused.
     v_category:=(v_created_ids->>v_key)::uuid;
    ELSE
     INSERT INTO private.work_taxonomy_categories(canonical_key,label,parent_id,state,source,catalog_version,node_kind)
      VALUES(v_key,v_label,v_parent,'ESTABLISHED','AI_REVIEWED',v_version,v_kind)
      RETURNING id INTO v_category;
     INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
      SELECT v_category,m,v_ref FROM jsonb_array_elements_text(v_part->'modes') m;
     INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
      VALUES('AUTO_CREATED',v_category,v_key,v_version,v_ref);
     v_created_ids:=v_created_ids||jsonb_build_object(v_key,v_category);
     v_created:=v_created+1;
    END IF;
    v_parent:=v_category;
   END LOOP;
  END IF;
  v_items:=v_items||jsonb_build_array(jsonb_build_object('service',v_service,'mode',v_mode,'categoryId',v_category));
 END LOOP;
 -- A bad postflight aborts the entire transaction, including audit/version.
 v_post:=private.taxonomy_catalog_snapshot_v2();
 IF (v_post->'snapshot'->>'version')::bigint IS DISTINCT FROM v_version
  THEN
  RAISE EXCEPTION 'CATALOG_V2_POSTFLIGHT_INVALID' USING ERRCODE='55000';
 END IF;
 -- Internal result, not an idempotency receipt, not capability authority.
 RETURN jsonb_build_object('schema','CATALOG_APPLIED_V2','items',v_items,
  'createdCount',v_created,'extendedCount',v_extended,'catalogVersion',v_version,
  'catalogFingerprint',v_post->>'catalogFingerprint','requiresBinding',true);
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid) TO postgres;
-- private.taxonomy_catalog_snapshot_v2__147e30e0b4dfc2e7.sql md5 0bd7cbf5e210f90daf7ed9ab2d57c187
CREATE OR REPLACE FUNCTION private.taxonomy_catalog_snapshot_v2()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_version bigint; v_root uuid; v_count bigint; v_reached bigint; v_nodes jsonb; v_snapshot jsonb;
BEGIN
 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control WHERE singleton;
 IF v_version IS NULL OR v_version NOT BETWEEN 1 AND 9007199254740991 THEN
  RAISE EXCEPTION 'CATALOG_V2_VERSION_INVALID' USING ERRCODE='55000'; END IF;
 SELECT count(*) INTO v_count FROM private.work_taxonomy_categories WHERE state='ESTABLISHED';
 IF v_count NOT BETWEEN 1 AND 100000 OR EXISTS(
  SELECT 1 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED'
   AND (c.node_kind IS NULL OR c.label<>btrim(c.label) OR char_length(c.label) NOT BETWEEN 3 AND 120
    OR c.label~'[[:cntrl:]]' OR c.label~'^[[:space:]]|[[:space:]]$' OR lower(c.label) IN ('ostalo','остало')
    OR (c.node_kind='SERVICE') IS DISTINCT FROM EXISTS(
     SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id))) THEN
  RAISE EXCEPTION 'CATALOG_V2_NODE_INVALID' USING ERRCODE='55000'; END IF;
 SELECT id INTO v_root FROM private.work_taxonomy_categories
 WHERE state='ESTABLISHED' AND node_kind='ROOT' AND parent_id IS NULL;
 IF v_root IS NULL OR (SELECT count(*) FROM private.work_taxonomy_categories
   WHERE state='ESTABLISHED' AND parent_id IS NULL)<>1 THEN
  RAISE EXCEPTION 'CATALOG_V2_ROOT_INVALID' USING ERRCODE='55000'; END IF;
 WITH RECURSIVE reachable(id) AS (
  SELECT v_root UNION
  SELECT c.id FROM reachable r JOIN private.work_taxonomy_categories c
    ON c.parent_id=r.id AND c.state='ESTABLISHED'
 ) SELECT count(*) INTO v_reached FROM reachable;
 IF v_reached<>v_count THEN
  RAISE EXCEPTION 'CATALOG_V2_DISCONNECTED' USING ERRCODE='55000'; END IF;
 SELECT jsonb_agg(jsonb_build_object(
   'id',c.id,'parentId',c.parent_id,'kind',c.node_kind,'label',c.label,
   'modes',coalesce((SELECT jsonb_agg(m.execution_scope ORDER BY m.execution_scope COLLATE "C")
    FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id),'[]'::jsonb)
  ) ORDER BY c.id) INTO v_nodes
 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED';
 IF octet_length(v_nodes::text)>4194304 THEN
  RAISE EXCEPTION 'CATALOG_V2_TOO_LARGE' USING ERRCODE='54000'; END IF;
 v_snapshot:=jsonb_build_object('version',v_version,'rootId',v_root,'nodes',v_nodes);
 -- One deterministic, server-owned binding over the complete typed snapshot.
 -- Stable node/mode order above; the PostgreSQL JSONB representation is the
 -- canonical byte sequence for this contract. Consumers treat it as opaque.
 RETURN jsonb_build_object('schema','CATALOG_TREE_V2','snapshot',v_snapshot,
  'catalogFingerprint',encode(sha256(convert_to(v_snapshot::text,'UTF8')),'hex'));
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_catalog_snapshot_v2() FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.taxonomy_catalog_snapshot_v2() TO postgres, service_role;
DO $postflight$ BEGIN
 IF to_regprocedure('private.taxonomy_catalog_snapshot_v2()') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_catalog_snapshot_v2()'))) IS DISTINCT FROM '0bd7cbf5e210f90daf7ed9ab2d57c187'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_catalog_snapshot_v2()')) IS DISTINCT FROM 'postgres'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_catalog_snapshot_v2()')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_SNAPSHOT_PREIMAGE_MISMATCH'; END IF;

 IF to_regprocedure('private.taxonomy_risk_triage_v1(text)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_risk_triage_v1(text)'))) IS DISTINCT FROM 'a6736188c3d61a12bb47df00b969d0e1' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_risk_triage_v1(text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_risk_triage_v1(text)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_risk_triage_v1(text)'; END IF;
 IF to_regprocedure('private.taxonomy_preview_v1(text)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_preview_v1(text)'))) IS DISTINCT FROM '621eecb4c5c3493212aa5eb6a347d7a6' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_preview_v1(text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_preview_v1(text)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_preview_v1(text)'; END IF;
 IF to_regprocedure('private.taxonomy_register_low_risk_v1(text,text,boolean)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_register_low_risk_v1(text,text,boolean)'))) IS DISTINCT FROM 'e923f45d281d6f73b7b245997213679c' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_register_low_risk_v1(text,text,boolean)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_register_low_risk_v1(text,text,boolean)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_register_low_risk_v1(text,text,boolean)'; END IF;
 IF to_regprocedure('private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)'))) IS DISTINCT FROM 'd814157d31f569f59b8f15026e89a958' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)'; END IF;
 IF to_regprocedure('private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)'))) IS DISTINCT FROM '18d93f4c4efe56bf6e7b8fd1acaf4fea' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)'; END IF;
 IF to_regclass('private.work_taxonomy_turn_hints_resolved_v1') IS NULL
  OR md5(pg_get_viewdef('private.work_taxonomy_turn_hints_resolved_v1'::regclass,true)) IS DISTINCT FROM 'f17fec7b4c7e4c411abd0c6eef8b2432'
  OR (SELECT c.reloptions::text FROM pg_class c WHERE c.oid=to_regclass('private.work_taxonomy_turn_hints_resolved_v1')) IS DISTINCT FROM '{security_invoker=true}'
  OR (SELECT c.relacl::text FROM pg_class c WHERE c.oid=to_regclass('private.work_taxonomy_turn_hints_resolved_v1')) IS DISTINCT FROM '{postgres=arwdDxtm/postgres}'
 THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_VIEW_MISMATCH'; END IF;
 IF to_regprocedure('private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)'))) IS DISTINCT FROM '094cfe33485fb920faa2ced366d458c5' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)'))) IS DISTINCT FROM 'a3c9dc7734dab385d4d538d8ad69d8d0' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)'))) IS DISTINCT FROM 'ce94de53f9cd3ec99e430df58c6f42db' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_commit_admission_service(uuid)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_commit_admission_service(uuid)'))) IS DISTINCT FROM '0e7a1f4f6b143ef82d1e6605a6a6a5f2' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_commit_admission_service(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_commit_admission_service(uuid)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: public.rpc_taxonomy_commit_admission_service(uuid)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_approve_admission(uuid,text,text)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_approve_admission(uuid,text,text)'))) IS DISTINCT FROM '963b73f123fa18ac0d3725eb0688e6da' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_approve_admission(uuid,text,text)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_approve_admission(uuid,text,text)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: public.rpc_taxonomy_approve_admission(uuid,text,text)'; END IF;
 IF to_regprocedure('private.taxonomy_existing_ai_category_preview_v1(text,text,text[])') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_existing_ai_category_preview_v1(text,text,text[])'))) IS DISTINCT FROM 'a248f6e7556debf9db5ddab6956460ed' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_existing_ai_category_preview_v1(text,text,text[])')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_existing_ai_category_preview_v1(text,text,text[])')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_existing_ai_category_preview_v1(text,text,text[])'; END IF;
 IF to_regprocedure('private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])'))) IS DISTINCT FROM 'e6fbbc401ec1e598d6abcc34707b9941' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])') IS NULL OR md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])'))) IS DISTINCT FROM '520bcfceddaf1938b1a5d8aced58d64a' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])'; END IF;
 IF to_regprocedure('private.taxonomy_worker_scoped_capability_preview_v1(text,text)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_worker_scoped_capability_preview_v1(text,text)'))) IS DISTINCT FROM '1805854b5d80c4122bd152a619c1ad4e' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_worker_scoped_capability_preview_v1(text,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_worker_scoped_capability_preview_v1(text,text)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_worker_scoped_capability_preview_v1(text,text)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_worker_scoped_preview_service(text,text)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_worker_scoped_preview_service(text,text)'))) IS DISTINCT FROM '33233a1e0bd7d178fc665d5711dc37d9' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_worker_scoped_preview_service(text,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_worker_scoped_preview_service(text,text)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: public.rpc_taxonomy_worker_scoped_preview_service(text,text)'; END IF;
 IF to_regprocedure('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)'))) IS DISTINCT FROM '7e8342ceb347cd2c8cdf306c604c4f1a' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)'; END IF;
 IF to_regprocedure('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)'))) IS DISTINCT FROM '6219f1a3be192e34507e20ee8a5983a7' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)'; END IF;
 IF to_regprocedure('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'))) IS DISTINCT FROM '2d2a9d7d2cd5d7f87261813b29079c9e' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'; END IF;
 IF to_regprocedure('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)'))) IS DISTINCT FROM '037c6897e18b147f2e9deb78f4238486' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_V1_ROLLBACK_PREIMAGE_MISMATCH: private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)'; END IF;
END $postflight$;
COMMIT;
