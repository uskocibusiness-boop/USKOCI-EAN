-- AI-13.5 SOURCE ONLY. Existing canonical table, no parallel catalog.
-- No live data conversion, no API promotion, no new matching grants.
BEGIN;
DO $ai13_source_only$ BEGIN RAISE EXCEPTION 'AI13_SOURCE_ONLY_INTEGRAL_REVIEW_REQUIRED'; END; $ai13_source_only$;
ALTER TABLE private.work_taxonomy_categories ADD COLUMN node_kind text;
ALTER TABLE private.work_taxonomy_categories ADD CONSTRAINT taxonomy_node_kind_v2_check
 CHECK (node_kind IS NULL OR (node_kind IN ('ROOT','GROUP','SERVICE')
   AND ((node_kind='ROOT')=(parent_id IS NULL))));
-- Null allows historical rows to remain readable by V1 until a coordinated
-- conversion. V2 refuses ANY untyped established row; never infer kind.
CREATE UNIQUE INDEX taxonomy_established_root_v2_idx
 ON private.work_taxonomy_categories ((1))
 WHERE state='ESTABLISHED' AND node_kind='ROOT';
CREATE INDEX taxonomy_established_parent_v2_idx
 ON private.work_taxonomy_categories(parent_id,id) WHERE state='ESTABLISHED';

CREATE FUNCTION private.taxonomy_catalog_snapshot_v2()
 RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY INVOKER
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

-- IDs and direct modes only. No global aliases, no worker consent, no eligibility.
-- Walk through GROUP nodes; stop only at root, not at an arbitrary depth.
CREATE FUNCTION private.taxonomy_service_path_witness_v2(p_category_id uuid,p_scope text)
 RETURNS TABLE(category_id uuid,depth integer,mode_supported boolean,path_fingerprint text)
 LANGUAGE sql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE chain(id,parent_id,node_kind,d,visited,path_doc) AS (
   SELECT c.id,c.parent_id,c.node_kind,0,ARRAY[c.id],
    jsonb_build_array(jsonb_build_object('id',c.id,'parentId',c.parent_id,'kind',c.node_kind,'label',c.label))
   FROM private.work_taxonomy_categories c
   WHERE c.id=p_category_id AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
    AND p_scope IN ('ON_SITE','REMOTE') AND EXISTS(
     SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id AND m.execution_scope=p_scope)
   UNION ALL
   SELECT p.id,p.parent_id,p.node_kind,c.d+1,c.visited||p.id,
    c.path_doc||jsonb_build_array(jsonb_build_object('id',p.id,'parentId',p.parent_id,'kind',p.node_kind,'label',p.label))
   FROM chain c JOIN private.work_taxonomy_categories p ON p.id=c.parent_id
    AND p.state='ESTABLISHED' AND p.node_kind IS NOT NULL
   WHERE NOT p.id=ANY(c.visited)
 ), valid AS (
   SELECT 1 FROM chain WHERE node_kind='ROOT' AND parent_id IS NULL
 )
 SELECT c.id,c.d,EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
  WHERE m.category_id=c.id AND m.execution_scope=p_scope),
  encode(sha256(convert_to(jsonb_build_object('mode',p_scope,'path',c.path_doc)::text,'UTF8')),'hex')
 FROM chain c WHERE c.node_kind='SERVICE' AND EXISTS(SELECT 1 FROM valid)
 ORDER BY c.d
$function$;

-- Compatibility projection for existing structural consumers. The path
-- walker above is the sole ancestry mechanism in the V2 candidate.
CREATE FUNCTION private.taxonomy_service_ancestors_v2(p_category_id uuid,p_scope text)
 RETURNS TABLE(category_id uuid,depth integer,mode_supported boolean)
 LANGUAGE sql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT w.category_id,w.depth,w.mode_supported
 FROM private.taxonomy_service_path_witness_v2(p_category_id,p_scope) w
 ORDER BY w.depth
$function$;

-- Snapshot the exact directional coverage of the explicitly reviewed
-- service and mode. Unrelated catalog version changes do not invalidate it.
-- A later new/reparented/renamed service has no matching witness until review.
CREATE FUNCTION private.taxonomy_review_scope_witness_v2(p_source_id uuid,p_scope text)
 RETURNS jsonb
 LANGUAGE sql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE descendants(id) AS (
  SELECT c.id FROM private.work_taxonomy_categories c
  WHERE c.id=p_source_id AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
   AND EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
    WHERE m.category_id=c.id AND m.execution_scope=p_scope)
  UNION
  SELECT c.id FROM descendants d JOIN private.work_taxonomy_categories c
   ON c.parent_id=d.id AND c.state='ESTABLISHED' AND c.node_kind IS NOT NULL
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object('categoryId',d.id,'pathFingerprint',w.path_fingerprint)
  ORDER BY d.id),'[]'::jsonb)
 FROM descendants d CROSS JOIN LATERAL private.taxonomy_service_path_witness_v2(d.id,p_scope) w
 WHERE w.category_id=p_source_id AND w.mode_supported
$function$;

REVOKE ALL ON FUNCTION private.taxonomy_service_path_witness_v2(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.taxonomy_review_scope_witness_v2(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

REVOKE ALL ON FUNCTION private.taxonomy_catalog_snapshot_v2() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.taxonomy_service_ancestors_v2(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

-- AI-13.9: use the existing taxonomy control-row writer fence. This guard
-- MUST be called inside the owned Save transaction after its ownership and
-- idempotency checks and before catalog changes; all catalog writers must
-- take the same control lock before mutation. No direct RPC or grant.
CREATE FUNCTION private.taxonomy_lock_bound_catalog_v2(p_version bigint,p_fingerprint text)
 RETURNS jsonb
 LANGUAGE plpgsql VOLATILE SECURITY INVOKER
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
 IF v_version IS DISTINCT FROM p_version THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_STALE' USING ERRCODE='40001';
 END IF;
 -- VOLATILE caller takes a fresh snapshot after obtaining the row lock.
 -- This is not a signature or proof of consent; those gates stay separate.
 v_envelope:=private.taxonomy_catalog_snapshot_v2();
 IF (v_envelope->'snapshot'->>'version')::bigint IS DISTINCT FROM p_version
   OR v_envelope->>'catalogFingerprint' IS DISTINCT FROM p_fingerprint THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_STALE' USING ERRCODE='40001';
 END IF;
 RETURN v_envelope;
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_lock_bound_catalog_v2(bigint,text) FROM PUBLIC,anon,authenticated,service_role;


-- AI-14.1: structural preflight for the complete V2 capture. The caller
-- MUST obtain expected slots independently from owned reviewed business
-- facts. This function grants no consent, does not sign or persist anything.
-- Keep the existing owned transaction, digest, expiry and replay gates.
CREATE FUNCTION private.taxonomy_validate_capture_v2(p_capture jsonb,p_purpose text,p_expected jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql VOLATILE SECURITY INVOKER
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
 -- A novel SERVICE node and every one of its modes must be covered by
 -- an independently reviewed slot in this same batch. Intermediate GROUP
 -- nodes need no separate capability. Do not silently admit broader
 -- services or an unrequested mode just because the model listed a path.
 FOR v_p IN SELECT value FROM jsonb_array_elements(p_capture->'proposals') LOOP
  IF v_p->>'action' NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH') THEN CONTINUE; END IF;
  v_prefix:='[]'::jsonb;
  FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
   v_prefix:=v_prefix||jsonb_build_array(v_part);
   IF v_part->>'kind'<>'SERVICE' THEN CONTINUE; END IF;
   IF EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_part->'modes') m
     WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(p_capture->'proposals') proposed
       WHERE proposed->>'action'=v_p->>'action'
        AND proposed->'parentId'=v_p->'parentId'
        AND proposed->'path'=v_prefix AND proposed->>'mode'=m)) THEN
    RAISE EXCEPTION 'CATALOG_V2_NEW_SCOPE_NOT_REVIEWED' USING ERRCODE='42501';
   END IF;
  END LOOP;
 END LOOP;
 -- Returning the original capture is not a grant or a new signed envelope.
 RETURN p_capture;
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;


-- AI-14.2: internal atomic catalog mutation primitive for the EXISTING
-- signed review transaction. No standalone call, no client grant.
-- Caller must prove ownership, reviewed facts, safety policy, signed digest,
-- revision, expiry and idempotency in the existing Save/receipt flow.
-- The full batch is validated against ONE locked snapshot before writes.
CREATE FUNCTION private.taxonomy_apply_reviewed_capture_v2(
 p_capture jsonb,p_purpose text,p_expected jsonb,p_request_key uuid)
 RETURNS jsonb
 LANGUAGE plpgsql VOLATILE SECURITY INVOKER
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
 v_version:=(v_capture->>'catalogVersion')::bigint;
 v_ref:='REVIEWED_BATCH_V2:'||p_request_key::text;
 -- Preserve current admission safety. Do not replace it with semantic
 -- keyword matching; the existing risk triage is a separate safety gate.
 FOR v_p IN SELECT value FROM jsonb_array_elements(v_capture->'proposals') LOOP
  v_action:=v_p->>'action'; v_service:=v_p->>'service';
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   SELECT canonical_key,label INTO STRICT v_key,v_label
    FROM private.work_taxonomy_categories WHERE id=(v_p->>'categoryId')::uuid;
   IF v_action='EXTEND_MODE' OR v_key IS DISTINCT FROM private.taxonomy_normalize_v1(v_service) THEN
    IF private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
     OR private.taxonomy_risk_triage_v1(v_label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE' THEN
     RAISE EXCEPTION 'CATALOG_V2_SAFETY_REVIEW_REQUIRED' USING ERRCODE='42501';
    END IF;
   END IF;
   -- During transition, known legacy identity conflicts remain closed.
   IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
      WHERE c.state<>'RETIRED' AND c.id<>(v_p->>'categoryId')::uuid
       AND (c.canonical_key=private.taxonomy_normalize_v1(v_service)
        OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
          WHERE a.category_id=c.id AND a.normalized_key=private.taxonomy_normalize_v1(v_service)))) THEN
    RAISE EXCEPTION 'CATALOG_V2_IDENTITY_REVIEW_REQUIRED' USING ERRCODE='42501';
   END IF;
  ELSE
   IF private.taxonomy_normalize_v1(v_p->'path'->-1->>'label')
      IS DISTINCT FROM private.taxonomy_normalize_v1(v_service) THEN
    RAISE EXCEPTION 'CATALOG_V2_NEW_SERVICE_NOT_REVIEWED' USING ERRCODE='42501';
   END IF;
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    v_label:=v_part->>'label'; v_kind:=v_part->>'kind';
    v_risk:=private.taxonomy_risk_triage_v1(v_label);
    IF v_risk IS NULL OR v_risk IN ('BLOCKED','REVIEW_REQUIRED')
     OR (v_kind='SERVICE' AND v_risk IS DISTINCT FROM 'LOW_RISK_CANDIDATE')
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
  OR (NOT v_changed AND v_post->>'catalogFingerprint' IS DISTINCT FROM v_capture->>'catalogFingerprint') THEN
  RAISE EXCEPTION 'CATALOG_V2_POSTFLIGHT_INVALID' USING ERRCODE='55000';
 END IF;
 -- Internal result, not an idempotency receipt, not capability authority.
 RETURN jsonb_build_object('schema','CATALOG_APPLIED_V2','items',v_items,
  'createdCount',v_created,'extendedCount',v_extended,'catalogVersion',v_version,
  'catalogFingerprint',v_post->>'catalogFingerprint','requiresBinding',true);
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid) FROM PUBLIC,anon,authenticated,service_role;


-- NEED mode consent is independent of geography. The physical anchor is
-- retained when both modes are chosen. No new table or extra mode authority:
-- the existing signed review slots and current-revision binding are enough.
CREATE FUNCTION private.taxonomy_need_review_facts_v2(p_review jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_service text; v_anchor text; v_slot jsonb; v_modes text[]:=ARRAY[]::text[];
 v_handoff jsonb; v_slots jsonb;
BEGIN
 IF p_review->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
  OR jsonb_typeof(p_review->'publicProjection') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_review->'reviewedServiceModes') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM jsonb_array_elements(p_review->'publicProjection') f
    WHERE f->>'key'='need.category' AND f->>'status'<>'UNKNOWN')<>1
  OR jsonb_array_length(p_review->'reviewedServiceModes') NOT BETWEEN 1 AND 2
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 SELECT f->>'value' INTO v_service FROM jsonb_array_elements(p_review->'publicProjection') f
  WHERE f->>'key'='need.category' AND f->>'status'<>'UNKNOWN' AND jsonb_typeof(f->'value')='string';
 IF v_service IS NULL OR char_length(v_service) NOT BETWEEN 3 AND 120 OR v_service<>btrim(v_service)
  OR v_service~'[[:cntrl:]]'
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 v_slots:=p_review->'reviewedServiceModes';
 FOR v_slot IN SELECT value FROM jsonb_array_elements(v_slots) LOOP
  IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
   OR v_slot-ARRAY['service','mode']<>'{}'::jsonb
   OR v_slot->'service' IS DISTINCT FROM to_jsonb(v_service)
   OR coalesce(v_slot->>'mode','') NOT IN ('ON_SITE','REMOTE')
   OR v_slot->>'mode'=ANY(v_modes)
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
  v_modes:=array_append(v_modes,v_slot->>'mode');
 END LOOP;
 SELECT array_agg(m ORDER BY m) INTO v_modes FROM unnest(v_modes) m;
 v_anchor:=p_review#>>'{location,geography,mode}';
 -- Reuse the already existing guarded geography option, not the model's
 -- classification slots as independent consent. A mixed review must display
 -- and sign acceptsRemote=true; absence/false means single physical scope.
 IF (p_review#>'{location,geography}' ? 'acceptsRemote'
     AND jsonb_typeof(p_review#>'{location,geography,acceptsRemote}') IS DISTINCT FROM 'boolean')
  OR (('ON_SITE'=ANY(v_modes) AND 'REMOTE'=ANY(v_modes)) IS DISTINCT FROM
       (p_review#>'{location,geography,acceptsRemote}' IS NOT DISTINCT FROM 'true'::jsonb))
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF (v_anchor='REMOTE' AND v_modes<>ARRAY['REMOTE']::text[])
  OR (v_anchor IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') AND NOT ('ON_SITE'=ANY(v_modes)))
  OR (v_anchor IN ('POINT_TO_POINT','MULTI_STOP') AND 'REMOTE'=ANY(v_modes))
  OR coalesce(v_anchor,'') NOT IN ('REMOTE','STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF 'REMOTE'=ANY(v_modes) THEN
  IF (SELECT count(*) FROM jsonb_array_elements(p_review->'publicProjection') f
   WHERE f->>'key'='need.handoff' AND f->>'status'<>'UNKNOWN')<>1
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
  SELECT f->'value' INTO v_handoff FROM jsonb_array_elements(p_review->'publicProjection') f
   WHERE f->>'key'='need.handoff' AND f->>'status'<>'UNKNOWN';
  IF private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 END IF;
 RETURN jsonb_build_object('slots',v_slots,'scopes',to_jsonb(v_modes),'handoff',v_handoff,'geographyMode',v_anchor);
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_need_review_facts_v2(jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- AI-14.4: bridge to EXISTING owned review/save tables and batch receipt.
-- No RPC, no new table, no client-supplied plans. The existing authorized
-- Save/Accept must invoke this in the same transaction after checking
-- revision, policy, eligibility, displayed digest and creating its command.
-- Explicit NEED scope and REMOTE handoff are read only from reviewed facts.
-- The active Prepare/Accept and consumers still require coordinated cutover.
CREATE FUNCTION private.taxonomy_commit_signed_capture_v2(
 p_owner_account_id uuid,p_request_key uuid,p_purpose text,p_source_review_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql VOLATILE SECURITY INVOKER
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
  IF jsonb_array_length(v_review#>'{profile,skills}') NOT BETWEEN 1 AND 24
   OR jsonb_array_length(v_review->'reviewedServiceModes') NOT BETWEEN 1 AND 24 THEN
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
   v_coverage:=private.taxonomy_review_scope_witness_v2((v_item->>'categoryId')::uuid,v_item->>'mode');
   IF NOT v_coverage @> jsonb_build_array(jsonb_build_object('categoryId',v_item->'categoryId')) THEN
    RAISE EXCEPTION 'CATALOG_V2_SCOPE_WITNESS_INVALID' USING ERRCODE='55000';
   END IF;
   v_item:=v_item||jsonb_build_object('scopeWitness',v_coverage);
  END IF;
  v_items:=v_items||jsonb_build_array(v_item);
 END LOOP;
 IF octet_length(v_items::text)>4194304 THEN
  RAISE EXCEPTION 'CATALOG_V2_SCOPE_WITNESS_TOO_LARGE' USING ERRCODE='54000';
 END IF;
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
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_commit_signed_capture_v2(uuid,uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;


-- AI-15.1: one source-only taxonomy fit for the current NEED revision and
-- human-confirmed worker service. This is NOT the full worker_need_fit
-- replacement: account/profile eligibility, privacy, geography, time, seats,
-- blocking, application state and dispatch policy stay in the existing caller.
-- V2 binding statuses must be produced only by the eventual owned binders.
-- Geography remains a single anchor; V2 explicit execution scopes are
-- authoritative in the same current-revision binding receipt.
-- One current revision receipt check for V2 matching and readback.
-- Restrictive marker only: a signed mixed revision cannot silently become
-- an unscoped single-mode application when one admitted alternative is lost.
-- This is not authority to grant either scope; use scope_admitted for that.
CREATE FUNCTION private.taxonomy_need_mixed_declared_v2(p_need_id uuid)
 RETURNS boolean LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN EXISTS(SELECT 1 FROM public.needs n
  JOIN private.work_taxonomy_need_bindings_v1 b ON b.need_id=n.id
   AND b.need_revision=n.revision AND b.owner_account_id=n.requester_account_id
   AND b.category_id=n.category_id
  WHERE n.id=p_need_id AND n.execution_location_mode IN ('STATIONARY','AREA_BASED')
   AND b.result->>'status'='BOUND_NEED_REVISION_V2'
   AND b.result->'executionScopes'='["ON_SITE","REMOTE"]'::jsonb);
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_need_mixed_declared_v2(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.taxonomy_need_scope_admitted_v2(p_need_id uuid,p_scope text)
 RETURNS boolean LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_category uuid;v_revision integer;v_owner uuid;v_scope text;v_handoff jsonb;v_anchor text;
BEGIN
 IF p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE') THEN RETURN false; END IF;
 SELECT n.category_id,n.revision,n.requester_account_id,
 CASE n.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE' WHEN 'STATIONARY' THEN 'ON_SITE'
 WHEN 'POINT_TO_POINT' THEN 'ON_SITE' WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE' END,d.handoff
 ,n.execution_location_mode INTO v_category,v_revision,v_owner,v_scope,v_handoff,v_anchor FROM public.needs n
 LEFT JOIN public.need_requirement_details d ON d.need_id=n.id WHERE n.id=p_need_id;
 IF NOT FOUND OR v_category IS NULL OR v_revision IS NULL OR v_owner IS NULL OR v_scope IS NULL
 OR (p_scope='ON_SITE' AND v_scope<>'ON_SITE')
 OR (p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true) THEN RETURN false; END IF;
 -- A current receipt cannot admit a detached service or one below a retired
 -- ancestor. Use the same rooted path authority as the worker scope matcher.
 IF NOT EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(v_category,p_scope) path
 WHERE path.depth=0 AND path.mode_supported) THEN RETURN false; END IF;
 RETURN EXISTS(
  SELECT 1 FROM private.work_taxonomy_need_snapshots s
  JOIN private.work_taxonomy_need_bindings_v1 b ON b.need_id=s.need_id AND b.need_revision=s.need_revision
   AND b.category_id=s.category_id AND b.catalog_version=s.catalog_version AND b.owner_account_id=v_owner
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=b.owner_account_id
   AND batch.request_key=b.request_key AND batch.source_review_id=b.source_review_id
   AND batch.purpose='NEED_SERVICE' AND batch.catalog_version=b.catalog_version
  JOIN private.ai_task_review_commands cmd ON cmd.review_id=b.source_review_id AND cmd.account_id=b.owner_account_id
   AND cmd.client_request_id=b.request_key AND cmd.need_id=b.need_id AND cmd.need_revision=b.need_revision
  WHERE s.need_id=p_need_id AND s.need_revision=v_revision AND s.category_id=v_category
   AND s.reviewed_by_requester AND s.classification_state='CONFIRMED'
   AND b.result->>'status'='BOUND_NEED_REVISION_V2'
   AND b.result->'executionScopes' IN ('["ON_SITE"]'::jsonb,'["REMOTE"]'::jsonb,'["ON_SITE","REMOTE"]'::jsonb)
   AND b.result->'executionScopes' ? p_scope
   AND b.result->'executionScopes' ? v_scope
   AND (v_scope<>'REMOTE' OR b.result->'executionScopes'='["REMOTE"]'::jsonb)
   AND (v_anchor NOT IN ('POINT_TO_POINT','MULTI_STOP') OR b.result->'executionScopes'='["ON_SITE"]'::jsonb)
   AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
    WHERE item->>'categoryId'=v_category::text AND item->>'mode'=p_scope
     AND (p_scope='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM v_handoff))
   AND cmd.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
 );
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_need_scope_admitted_v2(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.taxonomy_scope_fit_v2(p_need_id uuid,p_worker_account_id uuid,p_scope text)
 RETURNS text
 LANGUAGE plpgsql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_category uuid; v_revision integer; v_owner uuid; v_scope text; v_handoff jsonb; v_depth integer;
BEGIN
 IF p_need_id IS NULL OR p_worker_account_id IS NULL OR p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE') THEN
  RETURN 'NO_SAFE_MATCH';
 END IF;
 SELECT n.category_id,n.revision,n.requester_account_id,
  CASE n.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE'
   WHEN 'STATIONARY' THEN 'ON_SITE' WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
   WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE' ELSE NULL END,
  d.handoff
 INTO v_category,v_revision,v_owner,v_scope,v_handoff
 FROM public.needs n LEFT JOIN public.need_requirement_details d ON d.need_id=n.id WHERE n.id=p_need_id;
 IF NOT FOUND OR v_category IS NULL OR v_revision IS NULL OR v_owner IS NULL
  OR v_owner=p_worker_account_id OR v_scope IS NULL
  OR (p_scope='ON_SITE' AND v_scope<>'ON_SITE') THEN RETURN 'NO_SAFE_MATCH'; END IF;
 IF p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true THEN
  RETURN 'NO_SAFE_MATCH';
 END IF;
 -- The existing revision snapshot, binding receipt, committed typed batch
 -- and owner command must all refer to the SAME task/revision/category.
 IF private.taxonomy_need_scope_admitted_v2(p_need_id,p_scope) IS NOT TRUE THEN RETURN 'NO_SAFE_MATCH'; END IF;
 -- One directional path computation for this task. Match exact first,
 -- otherwise the closest currently valid ancestor with a frozen reviewed
 -- path, active saved mode and no explicit exclusion along that route.
 WITH path AS MATERIALIZED (
  SELECT * FROM private.taxonomy_service_path_witness_v2(v_category,p_scope)
 )
 SELECT min(w.depth) INTO v_depth
 FROM path w
 JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id=w.category_id
  AND m.worker_account_id=p_worker_account_id AND m.execution_scope=p_scope AND m.active
 JOIN private.work_taxonomy_worker_capabilities cap ON cap.worker_account_id=m.worker_account_id
  AND cap.category_id=m.category_id AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED'
  AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
 JOIN private.worker_ai_saves saved ON saved.account_id=m.worker_account_id
  AND saved.review_id=m.source_review_id AND saved.client_request_id=m.source_request_key
 JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=m.worker_account_id
  AND batch.request_key=m.source_request_key AND batch.source_review_id=m.source_review_id
  AND batch.purpose='WORKER_CAPABILITY'
 JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=m.worker_account_id
  AND b.request_key=m.source_request_key AND b.source_review_id=m.source_review_id
  AND b.catalog_version=batch.catalog_version AND b.bound_at=m.confirmed_at
 JOIN public.app_profiles profile ON profile.id=b.profile_id AND profile.account_id=m.worker_account_id
  AND profile.kind='WORKER' AND profile.profile_status='ACTIVE'
 JOIN private.worker_execution_mode_choices choice ON choice.worker_profile_id=b.profile_id
  AND choice.worker_account_id=m.worker_account_id
 WHERE w.mode_supported AND choice.consent_source='EXPLICIT_PROFILE_REVIEW'
  AND choice.confirmed_at=m.confirmed_at AND p_scope=ANY(choice.modes)
  AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
  AND saved.receipt->>'profileStatus'='ACTIVE' AND saved.receipt->>'profileId'=b.profile_id::text
  AND b.bound_at>=saved.created_at
  AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
  AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
  AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer
   WHERE newer.account_id=saved.account_id AND newer.review_id<>saved.review_id
    AND newer.receipt->>'profileId'=b.profile_id::text AND newer.created_at>=saved.created_at)
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
   WHERE item->>'categoryId'=w.category_id::text AND item->>'mode'=p_scope
    AND (p_scope='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM m.handoff)
    AND item->'scopeWitness' @> jsonb_build_array(jsonb_build_object(
     'categoryId',v_category,'pathFingerprint',w.path_fingerprint)))
  AND NOT EXISTS(SELECT 1 FROM path blocked
   JOIN private.work_taxonomy_worker_capabilities exclusion
    ON exclusion.category_id=blocked.category_id AND exclusion.worker_account_id=p_worker_account_id AND exclusion.excluded
   WHERE blocked.depth<=w.depth)
  AND (p_scope='ON_SITE' OR private.taxonomy_handoff_compatible_v1(v_handoff,m.handoff) IS TRUE);
 RETURN CASE WHEN v_depth=0 THEN 'EXACT' WHEN v_depth>0 THEN 'INHERITED_STANDARD' ELSE 'NO_SAFE_MATCH' END;
END
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_scope_fit_v2(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;

COMMIT;
