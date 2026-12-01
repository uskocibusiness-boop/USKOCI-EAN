BEGIN;
DO $preflight$
BEGIN
 IF to_regprocedure('public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)') IS NOT NULL THEN RAISE EXCEPTION 'CONDITIONAL_SNAPSHOT_ALREADY_EXISTS'; END IF;
 IF NOT has_schema_privilege('service_role','private','USAGE') OR NOT has_function_privilege('service_role','public.rpc_taxonomy_fetch_snapshot_v1(integer)','EXECUTE') THEN RAISE EXCEPTION 'CONDITIONAL_SNAPSHOT_PRECONDITION'; END IF;
END;
$preflight$;
CREATE FUNCTION public.rpc_taxonomy_fetch_snapshot_if_changed_v1(p_known_content_stamp text DEFAULT NULL)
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

DO $qualification$
DECLARE cold jsonb; warm jsonb; legacy jsonb; rejected boolean := false;
BEGIN
 IF has_function_privilege('anon','public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)','EXECUTE') OR has_function_privilege('authenticated','public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)','EXECUTE') OR NOT has_function_privilege('service_role','public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)','EXECUTE') THEN RAISE EXCEPTION 'CONDITIONAL_SNAPSHOT_ACL_FAILURE'; END IF;
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 cold := public.rpc_taxonomy_fetch_snapshot_if_changed_v1(NULL);
 legacy := public.rpc_taxonomy_fetch_snapshot_v1(1);
 IF cold->'snapshot' IS DISTINCT FROM legacy OR cold->>'notModified' IS DISTINCT FROM 'false' OR coalesce(cold->>'contentStamp','') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'CONDITIONAL_SNAPSHOT_COLD_FAILURE'; END IF;
 warm := public.rpc_taxonomy_fetch_snapshot_if_changed_v1(cold->>'contentStamp');
 IF warm->>'notModified' IS DISTINCT FROM 'true' OR warm->'snapshot' IS DISTINCT FROM 'null'::jsonb OR warm->>'contentStamp' IS DISTINCT FROM cold->>'contentStamp' THEN RAISE EXCEPTION 'CONDITIONAL_SNAPSHOT_WARM_FAILURE'; END IF;
 BEGIN PERFORM public.rpc_taxonomy_fetch_snapshot_if_changed_v1('invalid'); EXCEPTION WHEN SQLSTATE '22023' THEN rejected:=true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'CONDITIONAL_SNAPSHOT_INVALID_ACCEPTED'; END IF;
 rejected:=false;
 PERFORM set_config('request.jwt.claims','{"role":"authenticated"}',true);
 BEGIN PERFORM public.rpc_taxonomy_fetch_snapshot_if_changed_v1(NULL); EXCEPTION WHEN SQLSTATE '42501' THEN rejected:=true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'CONDITIONAL_SNAPSHOT_ROLE_ACCEPTED'; END IF;
END;
$qualification$;
COMMIT;
