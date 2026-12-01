-- SOURCE-ONLY CANDIDATE. Do not apply until DEV/CI and permission qualification.
-- The admission fingerprint remains unchanged; this content stamp has no write authority.
-- STABLE calls share the calling statement's MVCC snapshot.
DO $source_only$
BEGIN
  RAISE EXCEPTION 'AI_CATALOG_CONDITIONAL_SNAPSHOT_SOURCE_ONLY';
END;
$source_only$;
BEGIN;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_fetch_snapshot_if_changed_v1(p_known_content_stamp text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path TO 'pg_catalog'
SET statement_timeout TO '5s'
AS $function$
DECLARE
  v_version bigint;
  v_stamp text;
  v_snapshot jsonb;
BEGIN
  IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
    RAISE EXCEPTION 'TAXONOMY_CONDITIONAL_SNAPSHOT_DENIED' USING errcode='42501';
  END IF;
  IF p_known_content_stamp IS NOT NULL AND p_known_content_stamp !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'TAXONOMY_CONDITIONAL_SNAPSHOT_INVALID' USING errcode='22023';
  END IF;
  SELECT catalog_version INTO v_version FROM private.work_taxonomy_control WHERE singleton;
  IF v_version IS NULL OR v_version < 1 THEN
    RAISE EXCEPTION 'TAXONOMY_CONDITIONAL_SNAPSHOT_UNAVAILABLE' USING errcode='55000';
  END IF;
  -- Include every source attribute that influences the V1 snapshot and its
  -- admission metadata; display labels/aliases are intentionally included.
  -- Conservative extra invalidation (e.g. a retired category change) is safe.
  SELECT encode(sha256(convert_to(jsonb_build_object(
    'schema',1,
    'version',v_version,
    'categories',coalesce((SELECT jsonb_agg(jsonb_build_array(c.id,c.canonical_key,c.label,c.parent_id,c.state,c.catalog_version)
       ORDER BY c.id) FROM private.work_taxonomy_categories c),'[]'::jsonb),
    'modes',coalesce((SELECT jsonb_agg(jsonb_build_array(m.category_id,m.execution_scope)
       ORDER BY m.category_id,m.execution_scope COLLATE "C") FROM private.work_taxonomy_category_modes m),'[]'::jsonb),
    'aliases',coalesce((SELECT jsonb_agg(jsonb_build_array(a.category_id,a.locale,a.normalized_key,a.label)
       ORDER BY a.category_id,a.locale COLLATE "C",a.normalized_key COLLATE "C",a.label COLLATE "C")
       FROM private.work_taxonomy_aliases a),'[]'::jsonb)
  )::text,'UTF8')),'hex') INTO v_stamp;

  IF p_known_content_stamp = v_stamp THEN
    RETURN jsonb_build_object('schemaVersion','TAXONOMY_CATALOG_CONDITIONAL_SNAPSHOT_V1',
      'contentStamp',v_stamp,'notModified',true,'snapshot',NULL);
  END IF;
  v_snapshot := public.rpc_taxonomy_fetch_snapshot_v1(1);
  IF v_snapshot IS NULL OR v_snapshot->>'catalogVersion' IS DISTINCT FROM v_version::text THEN
    RAISE EXCEPTION 'TAXONOMY_CONDITIONAL_SNAPSHOT_INCONSISTENT' USING errcode='55000';
  END IF;
  RETURN jsonb_build_object('schemaVersion','TAXONOMY_CATALOG_CONDITIONAL_SNAPSHOT_V1',
    'contentStamp',v_stamp,'notModified',false,'snapshot',v_snapshot);
END;
$function$;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text) TO service_role;
COMMIT;
