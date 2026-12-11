-- Resolved against native LAB 2026-12-11. Preserve idempotent EXTEND_MODE and
-- retired lexical grammar; add only typed empty Worker signed-withdrawal capture.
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
 IF (v_count=0 AND p_purpose<>'WORKER_CAPABILITY') OR v_count>200
  OR jsonb_array_length(p_capture->'proposals')<>v_count THEN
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
