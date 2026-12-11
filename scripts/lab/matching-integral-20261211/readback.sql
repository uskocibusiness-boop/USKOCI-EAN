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
 IF EXISTS (SELECT 1 FROM jsonb_array_elements('[{"signature":"private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"],"source_md5":"fb48916a3ccd49d442c2baab24becdc0"},{"signature":"private.worker_need_geo_area_v1(public.needs,public.app_profiles)","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"],"source_md5":"20145d224f3a40c0f382bd5be73b1104"}]'::jsonb) v
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM v->>'source_md5'
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner'
   OR p.proacl::text IS DISTINCT FROM v->>'acl'
   OR to_jsonb(p.proconfig) IS DISTINCT FROM v->'config') THEN
   RAISE EXCEPTION 'LAB_M01_POST_DRIFT';
 END IF;
END $m01_pin$;
DO $m01_pin$ BEGIN
 IF EXISTS (SELECT 1 FROM jsonb_array_elements('[{"signature":"public.rpc_read_locality_boundaries_service(text[])","source_md5":"1a834ea68a4d65d5ea7f780603125fea","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"public.rpc_store_locality_boundary_service(text,text,text,jsonb)","source_md5":"6fa59ec85640a2ceb790a8306973554d","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","config":["search_path=pg_catalog"]}]'::jsonb) v
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM v->>'source_md5'
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner'
   OR p.proacl::text IS DISTINCT FROM v->>'acl'
   OR to_jsonb(p.proconfig) IS DISTINCT FROM v->'config') THEN
   RAISE EXCEPTION 'LAB_M01_REFERENCE_DRIFT';
 END IF;
END $m01_pin$;
DO $m01_reference_security$ BEGIN
  IF NOT EXISTS(SELECT 1 FROM pg_class c WHERE c.oid=to_regclass('private.locality_boundaries_v1')
    AND c.relkind='r' AND c.relrowsecurity AND pg_get_userbyid(c.relowner)='postgres')
   OR EXISTS(SELECT 1 FROM (VALUES('anon'),('authenticated'),('service_role')) r(name)
    WHERE has_table_privilege(r.name,'private.locality_boundaries_v1','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'))
   OR EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) a
    WHERE c.oid=to_regclass('private.locality_boundaries_v1') AND a.grantee=0) THEN
   RAISE EXCEPTION 'LAB_M01_REFERENCE_ACCESS_DRIFT'; END IF;
 END $m01_reference_security$;
DO $m01_ready$ BEGIN
 -- An upgrade cannot turn an existing valid CITY into an unresolvable empty
 -- area. Prepare public references and backfill exact OSM IDs before cutover.
 IF EXISTS (SELECT 1 FROM public.app_profiles p
  CROSS JOIN LATERAL jsonb_array_elements(private.worker_saved_areas_v1(p.account_id)) a
  WHERE p.kind='WORKER' AND a->>'kind'='CITY'
   AND NOT EXISTS(SELECT 1 FROM private.locality_boundaries_v1 b WHERE b.source_ref=a->>'sourceRef'))
 OR EXISTS (SELECT 1 FROM private.worker_ai_sessions s
  CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.candidate->'workAreas','[]'::jsonb)) a
  WHERE a->>'kind'='CITY' AND NOT EXISTS(SELECT 1 FROM private.locality_boundaries_v1 b WHERE b.source_ref=a->>'sourceRef'))
 OR EXISTS (SELECT 1 FROM public.app_profiles p LEFT JOIN public.worker_match_preferences pref ON pref.worker_profile_id=p.id
  WHERE p.kind='WORKER' AND p.profile_status='ACTIVE' AND cardinality(p.skills)>0
   AND btrim(coalesce(p.city,''))<>''
   AND jsonb_array_length(private.worker_saved_areas_v1(p.account_id))=0
   AND (pref.approximate_lat IS NULL OR pref.approximate_lng IS NULL)) THEN
  RAISE EXCEPTION 'LAB_M01_EXISTING_AREA_REQUIRES_RESOLUTION'; END IF;
 IF EXISTS(SELECT 1 FROM public.needs n LEFT JOIN public.need_sensitive s ON s.need_id=n.id
   LEFT JOIN public.need_geography g ON g.need_id=n.id
   WHERE n.status IN ('PUBLISHED','SELECTION','ACTIVE') AND n.execution_location_mode<>'REMOTE'
   AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(s.resolved_location#>'{value,points}','[]'::jsonb)) point
    WHERE point->>'slot'=CASE WHEN n.execution_location_mode='AREA_BASED' AND g.public_topology ? 'serviceArea'
      THEN 'serviceArea' ELSE 'start' END)) THEN
  RAISE EXCEPTION 'LAB_M01_PUBLISHED_LOCATION_REQUIRES_CONFIRMATION'; END IF;
END $m01_ready$;
SELECT jsonb_build_object('target','fvyqqudqvizjrxaflhex','reference_rows',(SELECT count(*) FROM private.locality_boundaries_v1),
 'r10_source',private.closure_source_digest_v5(),'r10_erasure',private.closure_erasure_program_digest_v5(),
 'r10_schema',private.closure_schema_digest_v5_139(),'r10_qualification','NOT_ACTIVATED') AS m01_readback;
COMMIT;
