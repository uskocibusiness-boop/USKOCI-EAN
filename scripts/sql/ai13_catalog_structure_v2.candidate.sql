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
CREATE FUNCTION private.taxonomy_service_ancestors_v2(p_category_id uuid,p_scope text)
 RETURNS TABLE(category_id uuid,depth integer,mode_supported boolean)
 LANGUAGE sql STABLE SECURITY INVOKER
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE chain(id,parent_id,node_kind,d,visited) AS (
   SELECT c.id,c.parent_id,c.node_kind,0,ARRAY[c.id]
   FROM private.work_taxonomy_categories c
   WHERE c.id=p_category_id AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
    AND p_scope IN ('ON_SITE','REMOTE') AND EXISTS(
     SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id AND m.execution_scope=p_scope)
   UNION ALL
   SELECT p.id,p.parent_id,p.node_kind,c.d+1,c.visited||p.id
   FROM chain c JOIN private.work_taxonomy_categories p ON p.id=c.parent_id
    AND p.state='ESTABLISHED' AND p.node_kind IS NOT NULL
   WHERE NOT p.id=ANY(c.visited)
 ), valid AS (
   SELECT 1 FROM chain WHERE node_kind='ROOT' AND parent_id IS NULL
 )
 SELECT c.id,c.d,EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
  WHERE m.category_id=c.id AND m.execution_scope=p_scope)
 FROM chain c WHERE c.node_kind='SERVICE' AND EXISTS(SELECT 1 FROM valid)
 ORDER BY c.d
$function$;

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

COMMIT;
