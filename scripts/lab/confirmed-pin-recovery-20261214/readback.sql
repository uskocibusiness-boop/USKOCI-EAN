-- Read-only exact postimage. No secrets or conversation contents.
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
 IF private.closure_source_digest_v5() IS DISTINCT FROM '10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '4b8d9d58b4c9fbae11479db74fe3c6bfb6831378d155b69ac76bbbd49137d4ab'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '95ae94dd7b107d52eacc7d4ecdd14a45d827da12356717dc11465d10dc29c2c9'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'
 OR private.closure_erasure_binding_v5()->>'provenance' IS DISTINCT FROM 'OWNER_AF_D22'
 OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb
 OR private.closure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NULL
 OR (SELECT count(*) FROM private.closure_source_v5)<>0
 OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1
 OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM '10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'::regprocedure) IS DISTINCT FROM 'a1d33612f97b51e3b1cf32d4ad39c57a'
 OR EXISTS(SELECT 1 FROM (VALUES ('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)','d08db53bfe8ba6896df45b3921a739fa','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)','5affffc8942cb11de1d5a4e85800089a','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('private.retention_ai_source_ready()','9dc731e6181f56d836143a73335b2314','{postgres=X/postgres}','postgres')) x(signature,body_md5,acl,owner) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR NOT p.prosecdef
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'PIN_RECOVERY_POSTIMAGE_DRIFT';END IF;
END $guard$;
SELECT jsonb_build_object('observedAt',clock_timestamp(),'sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'sourceReady',private.retention_ai_source_ready(),'eventErasureBound',private.closure_erasure_binding_v5() IS NOT NULL,
 'exportBound',private.data_export_policy_binding() IS NOT NULL,
 'changedFunctions',(SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'bodyMd5',md5(p.prosrc),'owner',pg_get_userbyid(p.proowner),'acl',p.proacl::text)) FROM pg_proc p WHERE p.oid IN ('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)'::regprocedure,'public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'::regprocedure,'private.retention_ai_source_ready()'::regprocedure)),
 'completeBodyMd5',(SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'::regprocedure),
 'pendingPins',(SELECT count(*) FROM private.ai_confirmed_pin_pending),'preparedPins',(SELECT count(*) FROM private.ai_confirmed_pin_results)) AS readback;
ROLLBACK;
