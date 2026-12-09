-- 09.12.2026 — Classification contract V2: remove barriers that rejected semantically valid Gemini decisions.
-- Forensics (conversation f266be19…): every review stayed PENDING_CLASSIFICATION. Barriers removed here (SQL side):
--  1. validate: a new SERVICE had to have a separately reviewed slot for EVERY catalog mode and every SERVICE ancestor
--     (CATALOG_V2_NEW_SCOPE_NOT_REVIEWED). Catalog modes are capability of the service, not the person's request.
--  2. apply: the new service's canonical label had to equal the task's own wording (CATALOG_V2_NEW_SERVICE_NOT_REVIEWED).
--  3. apply: REUSE of an existing ID ran keyword triage and a lexical identity check on the task's wording.
--  4. apply: the hard-coded "vague words" list rejected new SERVICE labels (lexical classifier); BLOCKED and
--     REVIEW_REQUIRED safety rules are kept.
--  5. lock/projection: any catalog change anywhere made a classification stale (global version equality). Plans keep
--     their own version and are revalidated against the current catalog (IDs, parent, kind, mode, no duplicate label).
-- Kept: ownership, signatures, request keys, slot correlation to the person's facts, path integrity, duplicate
-- prevention, BLOCKED/REVIEW_REQUIRED, atomic apply with version increment and postflight.
BEGIN;
DO $pre$
BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_lock_bound_catalog_v2(bigint,text)'::regprocedure)) IS DISTINCT FROM '632756ebf440223d341d653bf1e69c87' THEN RAISE EXCEPTION 'CLASSIFICATION_CONTRACT_PREIMAGE_MISMATCH: lock_bound_catalog_v2'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'::regprocedure)) IS DISTINCT FROM '6befe3b15b8906d206a5daad84ec5670' THEN RAISE EXCEPTION 'CLASSIFICATION_CONTRACT_PREIMAGE_MISMATCH: validate_capture_v2'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)'::regprocedure)) IS DISTINCT FROM '35d70840198a9b81923400ba6fa4360c' THEN RAISE EXCEPTION 'CLASSIFICATION_CONTRACT_PREIMAGE_MISMATCH: apply_reviewed_capture_v2'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)'::regprocedure)) IS DISTINCT FROM 'b49c4177fcb16501f90760d9f7f4b4c0' THEN RAISE EXCEPTION 'CLASSIFICATION_CONTRACT_PREIMAGE_MISMATCH: review_candidate_projection_v2'; END IF;
END $pre$;
CREATE OR REPLACE FUNCTION private.taxonomy_lock_bound_catalog_v2(p_version bigint, p_fingerprint text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_version bigint; v_envelope jsonb;
BEGIN
 IF p_version IS NULL OR p_version NOT BETWEEN 1 AND 9007199254740991
   OR p_fingerprint IS NULL OR p_fingerprint !~ '^[0-9a-f]{64}$' THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_INVALID' USING ERRCODE='22023';
 END IF;
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 -- 09.12.2026: an unrelated catalog change is not staleness. The caller validates
 -- every referenced ID, parent, kind and mode against this fresh snapshot.
 IF v_version < p_version THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_INVALID' USING ERRCODE='22023';
 END IF;
 v_envelope:=private.taxonomy_catalog_snapshot_v2();
 RETURN v_envelope;
END
$function$
;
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
  OR octet_length(p_capture::text)>24576 THEN
  RAISE EXCEPTION 'CATALOG_V2_CAPTURE_INVALID' USING ERRCODE='22023';
 END IF;
 v_count:=jsonb_array_length(p_expected);
 IF v_count NOT BETWEEN 1 AND 24 OR jsonb_array_length(p_capture->'proposals')<>v_count THEN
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
$function$
;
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
$function$
;
CREATE OR REPLACE FUNCTION private.taxonomy_review_candidate_projection_v2(p_purpose text, p_services jsonb, p_service_modes jsonb, p_owner_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_exact jsonb;v_one jsonb;v_hint private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 v_source text;v_version bigint;v_fingerprint text;v_item jsonb;v_proposal jsonb;
 v_service text;v_mode text;v_key text;v_parent uuid;v_parent_label text;
 v_category uuid;v_category_parent uuid;v_category_label text;v_plan jsonb;
 v_matches integer;v_path jsonb;v_label text;v_step integer;
 v_plans jsonb:='[]'::jsonb;v_visible jsonb:='[]'::jsonb;
 v_semantic jsonb:='[]'::jsonb;
 v_snapshot jsonb;v_pending jsonb;v_context jsonb;v_saved jsonb;
BEGIN
 IF p_owner_account_id IS NULL OR p_conversation_id IS NULL
   OR p_owner_account_id IS DISTINCT FROM auth.uid() THEN
   RAISE EXCEPTION 'TAXONOMY_REVIEW_OWNER_MISMATCH' USING errcode='42501';
 END IF;
 -- The typed tree uses the existing completed-turn witness, not a second
 -- semantic classifier. A missing/stale decision is not permission to infer
 -- a category or restore a superseded service/mode choice.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   v_pending:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
    'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,'classificationCatalogSchema','CATALOG_TREE_V2',
    'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
   IF p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY')
     OR jsonb_typeof(p_services) IS DISTINCT FROM 'array' OR jsonb_typeof(p_service_modes) IS DISTINCT FROM 'array'
   THEN RETURN v_pending; END IF;
   IF jsonb_array_length(p_services) NOT BETWEEN 1 AND 12 OR jsonb_array_length(p_service_modes) NOT BETWEEN 1 AND 24
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_services) x WHERE jsonb_typeof(x) IS DISTINCT FROM 'string'
       OR char_length(x#>>'{}') NOT BETWEEN 3 AND 120)
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements(p_services) x)<>jsonb_array_length(p_services)
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements(p_service_modes) x)<>jsonb_array_length(p_service_modes)
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_service_modes) x WHERE jsonb_typeof(x) IS DISTINCT FROM 'object'
       OR x-ARRAY['service','mode']<>'{}' OR NOT (p_services @> jsonb_build_array(x->'service'))
       OR coalesce(x->>'mode','') NOT IN ('ON_SITE','REMOTE'))
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_services) x WHERE NOT EXISTS(
       SELECT 1 FROM jsonb_array_elements(p_service_modes) m WHERE m->'service'=x))
   THEN RETURN v_pending; END IF;
   v_snapshot:=private.taxonomy_catalog_snapshot_v2();
   v_version:=(v_snapshot#>>'{snapshot,version}')::bigint;
   v_fingerprint:=v_snapshot->>'catalogFingerprint';
   IF p_purpose='WORKER_CAPABILITY' THEN
     SELECT encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex')
      INTO v_source FROM private.worker_ai_sessions s
      WHERE s.account_id=p_owner_account_id AND s.conversation_id=p_conversation_id
       AND s.candidate->'skills'=p_services;
     IF v_source IS NOT NULL THEN
       v_context:=private.worker_ai_service_mode_context_v1(p_owner_account_id,p_conversation_id);
     END IF;
   ELSE
     SELECT encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex')
      INTO v_source FROM public.ai_conversations c WHERE c.account_id=p_owner_account_id AND c.id=p_conversation_id
       AND c.purpose='NEED_INTAKE';
   END IF;
   IF v_source IS NULL THEN RETURN v_pending; END IF;
   SELECT * INTO v_hint FROM private.work_taxonomy_gemini_turn_hints_v1 h
    WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id AND h.conversation_id=p_conversation_id
     AND h.source_fingerprint=v_source ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
   IF NOT FOUND AND p_purpose='NEED_SERVICE' THEN
     -- A new price/date/pin or ordinary acknowledgement changes the full
     -- signed review source, not the actual service. Only the newest owned
     -- completed typed witness may survive; never fall back past a stale
     -- or different classification to an older matching label.
     SELECT * INTO v_hint FROM private.work_taxonomy_gemini_turn_hints_v1 h
      WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id
       AND h.conversation_id=p_conversation_id
      ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
     IF NOT FOUND OR v_hint.catalog_resolution->>'classificationInputDigest'
       IS DISTINCT FROM private.taxonomy_need_classification_digest_v2(p_owner_account_id,p_conversation_id)
     THEN RETURN v_pending; END IF;
   END IF;
   IF FOUND AND (v_hint.catalog_version>v_version
     OR v_hint.catalog_resolution->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
     OR v_hint.catalog_resolution->>'state' IS DISTINCT FROM 'RESOLVED'
     OR jsonb_typeof(v_hint.proposals) IS DISTINCT FROM 'array')
   THEN RETURN v_pending; END IF;
   -- 09.12.2026: a later, unrelated catalog change does not retire a classification.
   -- The batch keeps the version its plans were made for; each referenced ID,
   -- parent and mode is checked against the current catalog below and again at commit.
   IF FOUND THEN
     v_version:=v_hint.catalog_version;
     v_fingerprint:=v_hint.catalog_resolution->>'catalogFingerprint';
   END IF;
   FOR v_item IN SELECT value FROM jsonb_array_elements(p_service_modes) LOOP
     v_service:=v_item->>'service';v_mode:=v_item->>'mode';
     SELECT count(*),(jsonb_agg(x))->0 INTO v_matches,v_plan FROM jsonb_array_elements(coalesce(v_hint.proposals,'[]'::jsonb)) x
      WHERE x->>'service'=v_service AND x->>'mode'=v_mode;
     IF v_matches=0 AND p_purpose='WORKER_CAPABILITY' THEN
       -- Only a durable saved ID, with no conflicting conversation decision,
       -- can survive an unrelated edit. Never use label/alias as a substitute.
       IF EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 h,
         LATERAL jsonb_array_elements(h.proposals) x
         WHERE h.account_id=p_owner_account_id AND h.conversation_id=p_conversation_id
          AND h.purpose=p_purpose AND x->>'service'=v_service) THEN RETURN v_pending; END IF;
       SELECT count(*),(jsonb_agg(x))->0 INTO v_matches,v_saved FROM jsonb_array_elements(coalesce(v_context->'savedServices','[]'::jsonb)) x
        WHERE x->>'service'=v_service AND x->>'mode'=v_mode;
       IF v_matches<>1 THEN RETURN v_pending; END IF;
       v_plan:=jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',v_version,'catalogFingerprint',v_fingerprint,
        'action','REUSE_EXISTING','service',v_service,'mode',v_mode,'categoryId',v_saved->>'categoryId');
       IF v_saved?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_saved->'handoff'); END IF;
     ELSIF v_matches<>1 THEN RETURN v_pending; END IF;
     IF v_plan->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2' OR v_plan->'version' IS DISTINCT FROM to_jsonb(v_version)
      OR v_plan->>'catalogFingerprint' IS DISTINCT FROM v_fingerprint
      OR (v_plan?'handoff' AND (v_mode<>'REMOTE' OR NOT private.taxonomy_handoff_valid_v1(v_plan->'handoff')))
     THEN RETURN v_pending; END IF;
     IF (CASE WHEN v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') THEN NOT EXISTS(
          SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id::text=v_plan->>'categoryId'
           AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
           AND (v_plan->>'action'='EXTEND_MODE' OR EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
             WHERE m.category_id=c.id AND m.execution_scope=v_mode)))
        ELSE NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id::text=v_plan->>'parentId'
           AND c.state='ESTABLISHED')
          OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plan->'path') part, private.work_taxonomy_categories c
           WHERE c.canonical_key=private.taxonomy_normalize_v1(part->>'label')) END)
     THEN RETURN v_pending; END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
   END LOOP;
   -- Do not drop a mode from a fresh, completed proposal set.
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v_hint.proposals,'[]'::jsonb)) x
      WHERE NOT p_service_modes @> jsonb_build_array(jsonb_build_object('service',x->'service','mode',x->'mode')))
      OR pg_column_size(v_plans)>16000 THEN RETURN v_pending; END IF;
   RETURN jsonb_build_object('status','READY','classificationCandidates',v_plans,'reviewedServiceModes',p_service_modes,
    'visibleServices',p_service_modes,'classificationCatalogSchema','CATALOG_TREE_V2',
    'classificationCatalogVersion',v_version,'classificationCatalogFingerprint',v_fingerprint);
 END IF;
 -- The existing projection validates the complete service/mode selection and
 -- returns the trusted exact/alias plan when the entire request already maps.
 v_exact:=private.taxonomy_review_exact_projection_v1(
   p_purpose,p_services,p_service_modes);
 
 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control
   WHERE singleton=true;
 v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
 IF v_version IS NULL OR v_fingerprint IS NULL THEN RETURN v_exact; END IF;
 IF p_purpose='WORKER_CAPABILITY' THEN
   SELECT encode(extensions.digest(
     convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),
     'sha256'),'hex') INTO v_source
   FROM private.worker_ai_sessions s
   WHERE s.account_id=p_owner_account_id AND s.conversation_id=p_conversation_id;
 ELSE
   SELECT encode(extensions.digest(private.ai_task_review_source(c.id)::text,
     'sha256'),'hex') INTO v_source
   FROM public.ai_conversations c
   WHERE c.account_id=p_owner_account_id AND c.id=p_conversation_id
     AND c.purpose='NEED_INTAKE';
 END IF;
 IF v_source IS NULL THEN RETURN v_exact; END IF;
 SELECT * INTO v_hint FROM private.work_taxonomy_turn_hints_resolved_v1 h
   WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id
     AND h.conversation_id=p_conversation_id
     AND h.source_fingerprint=v_source AND h.catalog_version=v_version
   ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
 IF NOT FOUND AND p_purpose='NEED_SERVICE' THEN
   -- A later turn without a decision changes the conversation source. Reuse only
   -- the latest server-RESOLVED decision of this owner's conversation that covers
   -- every requested normalized service+mode exactly once. The resolved view
   -- revalidates the bound identity, mode, leaf and risk against the current
   -- catalog (same lineage); an invalid binding yields [] and is skipped.
   SELECT * INTO v_hint FROM private.work_taxonomy_turn_hints_resolved_v1 h
     WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id
       AND h.conversation_id=p_conversation_id AND h.catalog_version=v_version
       AND h.catalog_resolution->>'state'='RESOLVED'
       AND jsonb_typeof(h.proposals)='array' AND jsonb_array_length(h.proposals)>0
       AND jsonb_typeof(p_service_modes)='array' AND jsonb_array_length(p_service_modes)>0
       AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(p_service_modes) want(value)
         WHERE (SELECT count(*) FROM jsonb_array_elements(h.proposals) p(value)
           WHERE private.taxonomy_normalize_v1(p.value->>'service')
               =private.taxonomy_normalize_v1(want.value->>'service')
             AND p.value->>'mode'=want.value->>'mode')<>1)
     ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
   IF NOT FOUND THEN RETURN v_exact; END IF;
   -- Fail closed: any later decision (resolved, deferred or pending) for a
   -- requested service+mode supersedes it, and two resolved decisions with
   -- different categories for the same service+mode are ambiguous.
   IF EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 later
       CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(later.proposals)='array'
         THEN later.proposals ELSE '[]'::jsonb END) lp(value)
       JOIN jsonb_array_elements(p_service_modes) want(value)
         ON private.taxonomy_normalize_v1(lp.value->>'service')
           =private.taxonomy_normalize_v1(want.value->>'service')
        AND lp.value->>'mode'=want.value->>'mode'
       WHERE later.purpose=p_purpose AND later.account_id=p_owner_account_id
         AND later.conversation_id=p_conversation_id
         AND (later.created_at,later.id)>(v_hint.created_at,v_hint.id))
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_turn_hints_resolved_v1 other
       CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(other.proposals)='array'
         THEN other.proposals ELSE '[]'::jsonb END) op(value)
       JOIN jsonb_array_elements(v_hint.proposals) mine(value)
         ON private.taxonomy_normalize_v1(op.value->>'service')
           =private.taxonomy_normalize_v1(mine.value->>'service')
        AND op.value->>'mode'=mine.value->>'mode'
       WHERE other.purpose=p_purpose AND other.account_id=p_owner_account_id
         AND other.conversation_id=p_conversation_id
         AND other.catalog_resolution->>'state'='RESOLVED'
         AND op.value->>'categoryId' IS DISTINCT FROM mine.value->>'categoryId')
   THEN RETURN v_exact; END IF;
 ELSIF NOT FOUND THEN RETURN v_exact; END IF;
     IF v_hint.catalog_resolution IS NOT NULL AND v_hint.proposals='[]'::jsonb THEN
      RETURN jsonb_build_object('status',CASE
       WHEN v_hint.catalog_resolution->>'state'='RESOLVED'
         OR v_hint.catalog_resolution->>'code'='CATALOG_CHANGED' THEN 'STALE_CATALOG'
       ELSE 'REVIEW_REQUIRED' END,'classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
     END IF;
     IF v_exact->>'status' NOT IN ('READY','PENDING_CLASSIFICATION') THEN RETURN v_exact; END IF;
 FOR v_item IN SELECT value FROM jsonb_array_elements(p_service_modes) LOOP
   v_mode:=v_item->>'mode';
   v_key:=private.taxonomy_normalize_v1(v_item->>'service');
   SELECT x.value#>>'{}' INTO v_service FROM jsonb_array_elements(p_services) x(value)
     WHERE private.taxonomy_normalize_v1(x.value#>>'{}')=v_key LIMIT 1;
   v_visible:=v_visible||jsonb_build_array(jsonb_build_object(
     'service',v_service,'mode',v_mode));
   SELECT count(*),(jsonb_agg(p.value))->0 INTO v_matches,v_proposal
     FROM jsonb_array_elements(v_hint.proposals) p(value)
     WHERE private.taxonomy_normalize_v1(p.value->>'service')=v_key
       AND p.value->>'mode'=v_mode;
   -- Preserve the exact source-bound handoff value even for canonical/alias reuse.
   -- No default shipping or profile-city inference is permitted.
   IF v_matches=1 AND v_proposal?'handoff' AND
      (v_mode<>'REMOTE' OR NOT private.taxonomy_handoff_valid_v1(v_proposal->'handoff'))
   THEN RAISE EXCEPTION 'TAXONOMY_REVIEW_HANDOFF_INVALID' USING errcode='42501'; END IF;
   v_one:=private.taxonomy_review_exact_projection_v1(p_purpose,
     jsonb_build_array(v_service),jsonb_build_array(
       jsonb_build_object('service',v_service,'mode',v_mode)));
   IF v_one->>'status'='READY' THEN
     v_plan:=v_one#>'{classificationCandidates,0}';
     IF v_hint.catalog_resolution->>'state'='RESOLVED' AND (v_matches<>1 OR
       v_plan->>'categoryId' IS DISTINCT FROM v_proposal->>'categoryId') THEN
      RETURN jsonb_build_object('status','STALE_CATALOG','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
     END IF;
     -- The same worker skill cannot have two different leaf IDs across modes.
     IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_semantic) x(value)
       WHERE private.taxonomy_normalize_v1(x.value->>'service')=v_key
         AND x.value->>'categoryId' IS DISTINCT FROM v_plan->>'categoryId')
     THEN RETURN v_exact; END IF;
     IF v_matches=1 AND v_proposal?'handoff' THEN
       v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff');
     END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
     CONTINUE;
   END IF;
   IF v_one->>'status'<>'PENDING_CLASSIFICATION' THEN RETURN v_exact; END IF;
   -- Model-proposed unregistered semantic reuse is verified against safety screening.
   -- Low-risk candidates form a valid plan; sensitive/regulated items enter semantic comparison.
   IF v_matches=1 AND v_proposal->>'action'='REUSE_EXISTING' THEN
     IF jsonb_typeof(v_proposal->'catalogVersion') IS DISTINCT FROM 'number'
       OR (v_proposal->>'catalogVersion')::bigint IS DISTINCT FROM v_version
       OR jsonb_typeof(v_proposal->'categoryId') IS DISTINCT FROM 'string'
       OR (v_proposal->>'categoryId') !~
         '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       OR v_proposal->>'parentId' IS DISTINCT FROM ''
       OR v_proposal->'proposedPath' IS DISTINCT FROM '[]'::jsonb
       OR char_length(btrim(v_proposal->>'reason')) NOT BETWEEN 10 AND 1000
       OR private.taxonomy_risk_triage_v1(v_service) IN ('BLOCKED','NEEDS_CLARIFICATION')
     THEN RETURN v_exact; END IF;
     v_category:=(v_proposal->>'categoryId')::uuid;
     -- A canonical/alias spelling anywhere is not a new synonym; it must go
     -- through exact identity or the existing explicit EXTEND_MODE path.
     IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.state<>'RETIRED' AND (c.canonical_key=v_key OR EXISTS(
         SELECT 1 FROM private.work_taxonomy_aliases a
           WHERE a.category_id=c.id AND a.normalized_key=v_key)))
     THEN RETURN v_exact; END IF;
     v_category_label:=NULL;v_category_parent:=NULL;
     SELECT c.label,c.parent_id INTO v_category_label,v_category_parent
       FROM private.work_taxonomy_categories c
       JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
         AND m.execution_scope=v_mode
       WHERE c.id=v_category AND c.state='ESTABLISHED'
         AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
           WHERE child.parent_id=c.id AND child.state='ESTABLISHED');
     IF v_category_label IS NULL
       OR private.taxonomy_risk_triage_v1(v_category_label) IN ('BLOCKED','NEEDS_CLARIFICATION')
       OR NOT private.taxonomy_category_path_valid_v1(v_category)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_semantic) x(value)
         WHERE private.taxonomy_normalize_v1(x.value->>'service')=v_key
           AND x.value->>'categoryId' IS DISTINCT FROM v_category::text)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plans) x(value)
         WHERE private.taxonomy_normalize_v1(x.value->>'service')=v_key
           AND x.value->>'categoryId' IS DISTINCT FROM v_category::text)
     THEN RETURN v_exact; END IF;
     IF private.taxonomy_risk_triage_v1(v_service) = 'REVIEW_REQUIRED'
        OR private.taxonomy_risk_triage_v1(v_category_label) = 'REVIEW_REQUIRED' THEN
       v_semantic:=v_semantic||jsonb_build_array(jsonb_build_object(
         'service',v_service,'mode',v_mode,'categoryId',v_category,
         'categoryLabel',v_category_label,'categoryParentId',v_category_parent,
         'reason',v_proposal->>'reason','catalogVersion',v_version));
     ELSE
       v_plan:=jsonb_build_object('action','REUSE_EXISTING','service',v_service,'mode',v_mode,
         'categoryId',v_category,'categoryLabel',v_category_label,'categoryParentId',v_category_parent,
         'reason',v_proposal->>'reason','catalogVersion',v_version);
       IF v_proposal?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff'); END IF;
       v_plans:=v_plans||jsonb_build_array(v_plan);
     END IF;
     CONTINUE;
   END IF;
   IF v_matches=1 AND v_proposal->>'action'='EXTEND_MODE' THEN
     IF (v_proposal->>'catalogVersion')::bigint<>v_version
       OR v_proposal->>'categoryId' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       OR v_proposal->>'parentId'<>''
       OR v_proposal->'proposedPath' IS DISTINCT FROM '[]'::jsonb
       OR char_length(btrim(v_proposal->>'reason')) NOT BETWEEN 10 AND 1000
       OR private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
     THEN RETURN v_exact; END IF;
     v_category:=(v_proposal->>'categoryId')::uuid;
     SELECT count(DISTINCT c.id) INTO v_matches FROM private.work_taxonomy_categories c
       WHERE c.state<>'RETIRED' AND (c.canonical_key=v_key OR EXISTS(
         SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.category_id=c.id AND a.normalized_key=v_key));
     SELECT c.label,c.parent_id INTO v_category_label,v_category_parent
       FROM private.work_taxonomy_categories c WHERE c.id=v_category AND c.state='ESTABLISHED'
       AND (v_matches=0 OR c.canonical_key=v_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
         WHERE a.category_id=c.id AND a.normalized_key=v_key));
     -- An explicit current-source ID may extend a semantic synonym too. A
     -- conflicting/ambiguous canonical or alias identity still cannot be replaced.
     IF v_matches NOT IN (0,1) OR v_category_label IS NULL
       OR private.taxonomy_risk_triage_v1(v_category_label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
       OR NOT private.taxonomy_category_path_valid_v1(v_category)
       OR (v_matches=0 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
         WHERE child.parent_id=v_category AND child.state='ESTABLISHED'))
       OR EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes
         WHERE category_id=v_category AND execution_scope=v_mode)
     THEN RETURN v_exact; END IF;
     -- Proposal only: admission still requires the exact signed Save below.
     v_plan:=jsonb_build_object('action','EXTEND_MODE','service',v_service,'mode',v_mode,
       'categoryId',v_category,'categoryLabel',v_category_label,'categoryParentId',v_category_parent,
       'reason',v_proposal->>'reason','catalogVersion',v_version);
     IF v_proposal?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff'); END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
     CONTINUE;
   END IF;
   IF v_matches<>1 OR v_proposal->>'action' NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH')
      OR v_proposal->>'categoryId'<>''
      OR (v_proposal->>'catalogVersion')::bigint<>v_version
      OR (v_proposal->>'action'='CREATE_CHILD' AND (v_proposal->>'parentId') !~
        '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
      OR (v_proposal->>'action'='CREATE_NEW_BRANCH' AND v_proposal->>'parentId'<>'')
   THEN RETURN v_exact; END IF;
   v_path:=v_proposal->'proposedPath';
   IF jsonb_typeof(v_path)<>'array' OR jsonb_array_length(v_path)<1
      OR private.taxonomy_normalize_v1(v_path->>(jsonb_array_length(v_path)-1))<>v_key
      OR char_length(btrim(v_proposal->>'reason')) NOT BETWEEN 10 AND 1000
   THEN RETURN v_exact; END IF;
   -- Store the exact owner-reviewed wording as the leaf. The model may have
   -- used another Serbian script, but it cannot change the visible meaning.
   v_path:=jsonb_set(v_path,ARRAY[(jsonb_array_length(v_path)-1)::text],
     to_jsonb(v_service),false);
   IF v_proposal->>'action'='CREATE_CHILD' THEN
     v_parent:=(v_proposal->>'parentId')::uuid;
     SELECT c.label INTO v_parent_label FROM private.work_taxonomy_categories c
       WHERE c.id=v_parent AND c.state='ESTABLISHED';
     IF v_parent_label IS NULL OR NOT private.taxonomy_category_path_valid_v1(v_parent)
     THEN RETURN v_exact; END IF;
   ELSE
     v_parent:=NULL;v_parent_label:=NULL;
     IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.canonical_key=private.taxonomy_normalize_v1(v_path->>0))
     THEN RETURN v_exact; END IF;
   END IF;
   FOR v_step IN 0..jsonb_array_length(v_path)-1 LOOP
     v_label:=btrim(v_path->>v_step);
     IF jsonb_typeof(v_path->v_step) IS DISTINCT FROM 'string'
        OR char_length(v_label) NOT BETWEEN 3 AND 120
        OR v_label ~ '[<>{}\\]' OR v_label ~ '[[:cntrl:]]'
        OR private.taxonomy_risk_triage_v1(v_label) IN ('BLOCKED','REVIEW_REQUIRED')
        OR (v_step=jsonb_array_length(v_path)-1 AND
            private.taxonomy_risk_triage_v1(v_label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE')
        OR char_length(private.taxonomy_normalize_v1(v_label)) NOT BETWEEN 3 AND 160
        OR private.taxonomy_normalize_v1(v_label) !~ '[[:alpha:]]'
        OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
          WHERE a.normalized_key=private.taxonomy_normalize_v1(v_label))
     THEN RETURN v_exact; END IF;
   END LOOP;
   v_plan:=jsonb_build_object(
     'action',v_proposal->>'action','service',v_service,'mode',v_mode,
     'parentId',v_parent,'parentLabel',v_parent_label,'path',v_path,
     'reason',v_proposal->>'reason','catalogVersion',v_version);
   IF v_proposal?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff'); END IF;
   v_plans:=v_plans||jsonb_build_array(v_plan);
 END LOOP;
 -- A deep path is bounded by the writer's byte budget, not an arbitrary
 -- number of levels. Never display READY for a batch the writer cannot accept.
 IF pg_column_size(v_plans)>16000 THEN RETURN v_exact; END IF;
 -- The batch writer checks the same fingerprint under a catalog row lock.
 -- Here it protects the owner from accepting a mixed-version review.
 IF v_version IS DISTINCT FROM (SELECT catalog_version
      FROM private.work_taxonomy_control WHERE singleton=true)
    OR v_fingerprint IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1()
 THEN RETURN v_exact; END IF;
 IF v_semantic<>'[]'::jsonb THEN
   -- Never present a sensitive semantic comparison as accepted. The user must compare and
   -- expressly confirm the exact meaning in a separately signed review.
   RETURN jsonb_build_object('status','REVIEW_REQUIRED',
     'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'semanticReviewCandidates',v_semantic,'visibleServices',v_visible,
     'classificationCatalogVersion',v_version,
     'classificationCatalogFingerprint',v_fingerprint,
     'classificationAuthority','NONE','capabilityAuthority','NONE',
     'notificationAuthority','NONE');
 END IF;
 RETURN jsonb_build_object('status','READY','classificationCandidates',v_plans,
   'reviewedServiceModes',CASE WHEN p_purpose='WORKER_CAPABILITY'
     THEN v_visible ELSE '[]'::jsonb END,
   'visibleServices',v_visible,'classificationCatalogVersion',v_version,
   'classificationCatalogFingerprint',v_fingerprint);
END $function$
;
DO $post$
BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_lock_bound_catalog_v2(bigint,text)'::regprocedure)) = '632756ebf440223d341d653bf1e69c87' THEN RAISE EXCEPTION 'CLASSIFICATION_CONTRACT_NOT_APPLIED: lock_bound_catalog_v2'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'::regprocedure)) = '6befe3b15b8906d206a5daad84ec5670' THEN RAISE EXCEPTION 'CLASSIFICATION_CONTRACT_NOT_APPLIED: validate_capture_v2'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)'::regprocedure)) = '35d70840198a9b81923400ba6fa4360c' THEN RAISE EXCEPTION 'CLASSIFICATION_CONTRACT_NOT_APPLIED: apply_reviewed_capture_v2'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)'::regprocedure)) = 'b49c4177fcb16501f90760d9f7f4b4c0' THEN RAISE EXCEPTION 'CLASSIFICATION_CONTRACT_NOT_APPLIED: review_candidate_projection_v2'; END IF;
END $post$;
COMMIT;
