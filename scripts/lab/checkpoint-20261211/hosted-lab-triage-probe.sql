-- LAB-only native taxonomy probe; original SOURCE_ONLY candidate remains fenced.

-- Exact source SHA256: c548a844bfb6454b0fa4d4cb176ef8eed38955c171e225dc1c9700e1b0bdb730

BEGIN;

SET LOCAL statement_timeout='120s';

SET LOCAL lock_timeout='5s';

DO $lab_triage$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 7
    OR NOT EXISTS (SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage=7 AND source_sha256='d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d')
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
    OR md5(pg_get_functiondef('private.worker_ai_initial(uuid)'::regprocedure))
       IS DISTINCT FROM '70dc67f07c511a5f6a50395424ff8fbf'
    OR to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') IS NOT NULL
    OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_TRIAGE_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_triage$;

DO $pre$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_risk_triage_v1(text)'::regprocedure))
    IS DISTINCT FROM 'a6736188c3d61a12bb47df00b969d0e1' THEN
   RAISE EXCEPTION 'RISK_TRIAGE_PREIMAGE_MISMATCH';
 END IF;
 IF md5(pg_get_functiondef('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'::regprocedure))
    IS DISTINCT FROM '2d2a9d7d2cd5d7f87261813b29079c9e' THEN
   RAISE EXCEPTION 'V2_CAPTURE_VALIDATOR_PREIMAGE_MISMATCH';
 END IF;
 IF md5(pg_get_functiondef('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)'::regprocedure))
    IS DISTINCT FROM '037c6897e18b147f2e9deb78f4238486' THEN
   RAISE EXCEPTION 'V2_CAPTURE_PREIMAGE_MISMATCH';
 END IF;
 IF to_regprocedure('private.taxonomy_catalog_snapshot_v2()') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_catalog_snapshot_v2()'))) IS DISTINCT FROM '0bd7cbf5e210f90daf7ed9ab2d57c187'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_catalog_snapshot_v2()')) IS DISTINCT FROM 'postgres'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_catalog_snapshot_v2()')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 THEN RAISE EXCEPTION 'V2_CATALOG_SNAPSHOT_PREIMAGE_MISMATCH'; END IF;
END $pre$;

CREATE OR REPLACE FUNCTION private.taxonomy_risk_triage_v1(p_label text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_key text;
BEGIN
 v_key := private.taxonomy_normalize_v1(p_label);
 IF EXISTS (
   SELECT 1 FROM private.work_taxonomy_risk_rules
   WHERE enabled AND decision = 'BLOCKED' AND v_key ~ pattern
 ) THEN
   RETURN 'BLOCKED';
 END IF;
 IF EXISTS (
   SELECT 1 FROM private.work_taxonomy_risk_rules
   WHERE enabled AND decision = 'REVIEW_REQUIRED' AND v_key ~ pattern
 ) THEN
   RETURN 'REVIEW_REQUIRED';
 END IF;
 IF p_label IS NULL OR char_length(btrim(p_label)) NOT BETWEEN 3 AND 120
    OR p_label ~ '[<>{}\\]' OR p_label ~ '[[:cntrl:]]'
    OR v_key IS NULL OR char_length(v_key) < 3
    OR v_key !~ '^[[:alnum:]]' OR v_key !~ '[[:alpha:]]' THEN
   RETURN 'NEEDS_CLARIFICATION';
 END IF;
 RETURN 'LOW_RISK_CANDIDATE';
END
$function$;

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
   -- EXTEND keeps the same signed ID/mode if another confirmed request has
   -- already fulfilled it. REUSE still requires an existing catalog mode.
   IF v_node->>'kind' IS DISTINCT FROM 'SERVICE'
    OR (v_action='REUSE_EXISTING' AND NOT (v_node->'modes' ? v_mode)) THEN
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
    IF v_key IS NULL OR char_length(v_key) NOT BETWEEN 3 AND 160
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
 v_items jsonb:='[]'; v_post jsonb;
BEGIN
 IF p_request_key IS NULL THEN
  RAISE EXCEPTION 'CATALOG_V2_REQUEST_REQUIRED' USING ERRCODE='22023';
 END IF;
 v_capture:=private.taxonomy_validate_capture_v2(p_capture,p_purpose,p_expected);
 SELECT catalog_version INTO STRICT v_version FROM private.work_taxonomy_control WHERE singleton;
 v_ref:='REVIEWED_BATCH_V2:'||p_request_key::text;
 -- Preserve current admission safety using the existing risk-rule table.
 -- The V2 writer does not call the V1 lexical triage helper.
 FOR v_p IN SELECT value FROM jsonb_array_elements(v_capture->'proposals') LOOP
  v_action:=v_p->>'action'; v_service:=v_p->>'service';
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   -- An existing SERVICE chosen by ID needs no lexical check of the task's own words.
   NULL;
  ELSE
   -- The new service's canonical label need not repeat the task's own title.
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    v_label:=v_part->>'label'; v_kind:=v_part->>'kind';
    v_key:=private.taxonomy_normalize_v1(v_label);
    -- The typed capture validator owns structure. These are only the existing
    -- prohibited/regulated-work rules and technical label syntax, never a
    -- second semantic clarification of the signed Need or Worker wording.
    IF v_label~'[<>{}\\]' OR v_key!~'[[:alpha:]]'
      OR EXISTS(SELECT 1 FROM private.work_taxonomy_risk_rules r
        WHERE r.enabled AND r.decision IN ('BLOCKED','REVIEW_REQUIRED')
          AND v_key ~ r.pattern) THEN
     RAISE EXCEPTION 'CATALOG_V2_SAFETY_REVIEW_REQUIRED' USING ERRCODE='42501';
    END IF;
   END LOOP;
  END IF;
 END LOOP;
 -- Only actual catalog changes advance its version. The shared catalog fence
 -- held by validation also protects the fulfilled-extension no-op path.
 SELECT EXISTS(SELECT 1 FROM jsonb_array_elements(v_capture->'proposals') p
  WHERE p->>'action' IN ('CREATE_CHILD','CREATE_NEW_BRANCH')
    OR (p->>'action'='EXTEND_MODE' AND NOT EXISTS(
      SELECT 1 FROM private.work_taxonomy_category_modes m
      WHERE m.category_id=(p->>'categoryId')::uuid AND m.execution_scope=p->>'mode'))
 ) INTO v_changed;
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
   IF v_action='EXTEND_MODE' AND NOT EXISTS(
    SELECT 1 FROM private.work_taxonomy_category_modes m
    WHERE m.category_id=v_category AND m.execution_scope=v_mode) THEN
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
    OR c.label~'[[:cntrl:]]' OR c.label~'^[[:space:]]|[[:space:]]$'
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

DO $postflight$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'::regprocedure)) IS DISTINCT FROM 'd97efd18e450f9983838162586d18923'
  OR md5(pg_get_functiondef('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)'::regprocedure)) IS DISTINCT FROM '18841c7815d7fe6d5dd045d20f24fe64'
 THEN RAISE EXCEPTION 'V2_CAPTURE_POSTIMAGE_MISMATCH'; END IF;
 IF to_regprocedure('private.taxonomy_catalog_snapshot_v2()') IS NULL OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_catalog_snapshot_v2()'))) IS DISTINCT FROM '2da320be09d2d64d6cace898db035967'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_catalog_snapshot_v2()')) IS DISTINCT FROM 'postgres'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_catalog_snapshot_v2()')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 THEN RAISE EXCEPTION 'V2_CATALOG_SNAPSHOT_POSTIMAGE_MISMATCH'; END IF;
END $postflight$;

COMMIT;
