-- Read-only exact source/authority gate.
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::integer/10000<>17
 OR current_setting('check_function_bodies')<>'on'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'PIN_RECOVERY_WRONG_TARGET';END IF;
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
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'::regprocedure) IS DISTINCT FROM 'a1d33612f97b51e3b1cf32d4ad39c57a'
 OR EXISTS(SELECT 1 FROM (VALUES ('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)','46101124fb8000dfb38c2e0199f15d4f','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)','b3f2f286555ff7790352fabb27659a33','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('private.retention_ai_source_ready()','5e1883719e94a82faca31ea232384d4d','{postgres=X/postgres}','postgres')) x(signature,body_md5,acl,owner) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR NOT p.prosecdef
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'PIN_RECOVERY_PREIMAGE_DRIFT';END IF;
END $guard$;
SELECT jsonb_build_object('kind','PIN_RECOVERY_PREFLIGHT_PASS','observedAt',clock_timestamp(),'sourceDigest',private.closure_source_digest_v5(),'sourceReady',private.retention_ai_source_ready()) AS preflight;
ROLLBACK;
