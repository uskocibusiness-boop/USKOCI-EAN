-- Read-only; aborts on any captured source/privilege/target drift.
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::integer/10000<>17
 OR current_setting('check_function_bodies')<>'on'
 OR NOT has_table_privilege('postgres','auth.users','SELECT') OR NOT has_table_privilege('postgres','auth.users','UPDATE')
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'PRIVACY_RECOVERY_WRONG_TARGET';END IF;
END $target$;
DO $guard$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM 'dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM 'da045a1c29a888ab255e1782f67d6ef49bbb1e6880664c530ca41c9a0e080b99'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '5138e7eff0a29a4700764062863a68dd96ca35da1eb551d21c1691b234fb79a0'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'
 OR private.closure_erasure_binding_v5()->>'provenance' IS DISTINCT FROM 'OWNER_AF_D22'
 OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb
 OR private.closure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NULL
 OR (SELECT count(*) FROM private.closure_source_v5)<>0
 OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1
 OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM 'dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc'
 OR EXISTS(SELECT 1 FROM (VALUES ('public.rpc_claim_account_closure_action_service(uuid,uuid)','6eaede9bed7eea0ddfbbdb1962230c39','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('private.retention_storage_write_fence()','e09c67883663d18497c56c7c785225c7','{postgres=X/postgres}','postgres'),
('public.rpc_claim_data_export_cleanup(uuid,uuid)','89b9b8d1565a30e5fb8ea287f8ddce3c','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','90c59e434ce06d03399f2543053046e1','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('private.edge_worker_tick_v5(timestamp with time zone)','0780a64a254d680ec1ecdfa1d4f5ed21','{postgres=X/postgres}','postgres'),
('private.retention_ai_source_ready()','eb54ea79ecfc43fc5ee03d66bd5a092d','{postgres=X/postgres}','postgres')) x(signature,body_md5,acl,owner) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR NOT p.prosecdef
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'PRIVACY_RECOVERY_PREIMAGE_DRIFT';END IF;
END $guard$;
SELECT jsonb_build_object('kind','PRIVACY_RECOVERY_PREFLIGHT_PASS','observedAt',clock_timestamp(),'sourceDigest',private.closure_source_digest_v5(),'sourceReady',private.retention_ai_source_ready()) AS preflight;
ROLLBACK;
