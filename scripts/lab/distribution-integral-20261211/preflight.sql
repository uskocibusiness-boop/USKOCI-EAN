BEGIN READ ONLY;
DO $m02_target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF EXISTS(SELECT 1 FROM net.http_request_queue) OR EXISTS(SELECT 1 FROM cron.job WHERE active
  AND jobname NOT IN ('uskoci_marketplace_tick','uskoci_dispatch_drain','uskoci_cron_log_cleanup')) THEN RAISE EXCEPTION 'M02_EXTERNAL_EFFECT_NOT_ISOLATED'; END IF;
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'M02_R10_ALREADY_BOUND'; END IF;
END $m02_target$;
DO $m02_pin$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.dispatch_candidates_v2(uuid,integer)","source_md5":"37ddf513dc8519835ccf0475b5f76f53","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.dispatch_cheap_candidate_admitted(uuid,uuid)","source_md5":"bef52250dc03c1f7ea546a58b34b20f8","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.enqueue_on_need_change()","source_md5":"e990bb08e96acdf8f05e2a779f0e29a7","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.taxonomy_scope_fit_v2(uuid,uuid,text)","source_md5":"aa5a2cd6b1e236260467a17d34a292c2","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.worker_need_fit_v1(uuid,uuid,boolean)","source_md5":"c2794453fc59fe770c714ae5af5bd440","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]}]'::jsonb) v
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM v->>'source_md5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner'
 OR p.proacl::text IS DISTINCT FROM v->>'acl' OR to_jsonb(p.proconfig) IS DISTINCT FROM v->'config') THEN
 RAISE EXCEPTION 'M02_PREIMAGE_DRIFT'; END IF; END $m02_pin$;
SELECT 'M02_NATIVE_MEASUREMENT_ONLY' AS status;
COMMIT;
