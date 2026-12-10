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
$function$
