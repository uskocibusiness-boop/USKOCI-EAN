BEGIN READ ONLY;
DO $m01_environment$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
    WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_M01_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM net.http_request_queue) OR EXISTS(SELECT 1 FROM cron.job
   WHERE active AND jobname NOT IN ('uskoci_marketplace_tick','uskoci_dispatch_drain','uskoci_cron_log_cleanup')) THEN
  RAISE EXCEPTION 'LAB_M01_EXTERNAL_EFFECT_NOT_ISOLATED'; END IF;
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'LAB_M01_R10_ALREADY_BOUND'; END IF;
END $m01_environment$;
DO $m01_pin$ BEGIN
 IF EXISTS (SELECT 1 FROM jsonb_array_elements('[{"signature":"private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"],"source_md5":"9cb9babbdafee1111d41f66cfa35ed6b"},{"signature":"private.worker_need_geo_area_v1(public.needs,public.app_profiles)","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"],"source_md5":"e86303dfd39c69e65f76d996dce95a95"}]'::jsonb) v
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM v->>'source_md5'
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner'
   OR p.proacl::text IS DISTINCT FROM v->>'acl'
   OR to_jsonb(p.proconfig) IS DISTINCT FROM v->'config') THEN
   RAISE EXCEPTION 'LAB_M01_PRE_DRIFT';
 END IF;
END $m01_pin$;
SELECT 'LAB_M01_PREIMAGE_PASS' AS result;
COMMIT;
