-- Read-only; exact installed postimage and authority checks. No secret values or personal rows.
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
 IF private.closure_source_digest_v5() IS DISTINCT FROM 'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '4b8d9d58b4c9fbae11479db74fe3c6bfb6831378d155b69ac76bbbd49137d4ab'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '92ca0a2108749be5597fa044003fa5f93b8fe784bbbc0015dda527121fc74e61'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'
 OR private.closure_erasure_binding_v5()->>'provenance' IS DISTINCT FROM 'OWNER_AF_D22'
 OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb
 OR private.closure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NULL
 OR (SELECT count(*) FROM private.closure_source_v5)<>0
 OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1
 OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM 'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 OR EXISTS(SELECT 1 FROM (VALUES ('public.rpc_claim_account_closure_action_service(uuid,uuid)','fd94f7333ef141b081c5530dd511f415','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('private.retention_storage_write_fence()','e6855ad18d1cc4cfc415ebd83a6b8cc2','{postgres=X/postgres}','postgres'),
('public.rpc_claim_data_export_cleanup(uuid,uuid)','26ee6bdfb4b36dcc83e6014e9f56eed3','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','03583307239776379d18bff31489daa6','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('private.edge_worker_tick_v5(timestamp with time zone)','f0e6b081ddc8a224f37eb34a7661ca1e','{postgres=X/postgres}','postgres'),
('private.retention_ai_source_ready()','5e1883719e94a82faca31ea232384d4d','{postgres=X/postgres}','postgres')) x(signature,body_md5,acl,owner) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR NOT p.prosecdef
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'PRIVACY_RECOVERY_POSTIMAGE_DRIFT';END IF;
END $guard$;
SELECT jsonb_build_object('observedAt',clock_timestamp(),'sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'sourceReady',private.retention_ai_source_ready(),'eventErasureBound',private.closure_erasure_binding_v5() IS NOT NULL,
 'exportBound',private.data_export_policy_binding() IS NOT NULL,
 'closureExecuting',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING'),
 'exportTerminal',(SELECT count(*) FROM private.data_export_artifacts WHERE cleanup_deleted IS TRUE AND cleanup_next_at IS NULL),
 'exportRetryPending',(SELECT count(*) FROM private.data_export_artifacts WHERE cleanup_deleted IS DISTINCT FROM true OR cleanup_next_at IS NOT NULL)) AS readback;
ROLLBACK;
