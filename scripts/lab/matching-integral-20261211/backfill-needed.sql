-- Run read-only after prepare-reference.sql, before activate-after-backfill.sql.
-- The result contains public reference IDs, never account IDs or addresses.
BEGIN READ ONLY;
DO $target$ BEGIN
 IF current_user<>'postgres' OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_M01_WRONG_TARGET'; END IF;
END $target$;
WITH refs AS (
 SELECT a->>'sourceRef' AS source_ref FROM public.app_profiles p
 CROSS JOIN LATERAL jsonb_array_elements(private.worker_saved_areas_v1(p.account_id)) a
 WHERE p.kind='WORKER' AND a->>'kind'='CITY'
 UNION
 SELECT a->>'sourceRef' FROM private.worker_ai_sessions s
 CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.candidate->'workAreas','[]'::jsonb)) a WHERE a->>'kind'='CITY'
)
SELECT jsonb_build_object('schema','USKOCI_M01_BACKFILL_V1','targetProjectRef','fvyqqudqvizjrxaflhex',
 'sourceRefs',coalesce(jsonb_agg(source_ref ORDER BY source_ref),'[]'::jsonb)) AS backfill_input
FROM refs WHERE NOT EXISTS(SELECT 1 FROM private.locality_boundaries_v1 b WHERE b.source_ref=refs.source_ref);
COMMIT;
