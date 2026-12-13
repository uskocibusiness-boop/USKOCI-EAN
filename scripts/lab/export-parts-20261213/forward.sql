-- LAB-only reviewed candidate. No policy, paid provider, DEV or public-PROD mutation.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
DO $preflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_WRONG_TARGET'; END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_READINESS_NOT_CLOSED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_blockers_v5(uuid)')
 AND md5(p.prosrc)='57a95d1a1161cc533a2acb295b9f3b28' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text[]' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='a63a5719f2c8fbae2466a888852d7aff'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.closure_blockers_v5(uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_program_digest_v5()')
 AND md5(p.prosrc)='1d54148bf58d66685ae2bd2a85cf289d' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_program_digest_v5()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)')
 AND md5(p.prosrc)='114d3b099d5141f465985b6066a0bd9c' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_source_digest_v5()')
 AND md5(p.prosrc)='f96789aa80b4cdf6121c1b0ec8da33cb' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.closure_source_digest_v5()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_descriptor(uuid,uuid)')
 AND md5(p.prosrc)='9161d0d82dbec76acade05edbf581e65' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='0b5968971621bb558cf9638902965405'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_descriptor(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_lock(uuid,uuid,boolean)')
 AND md5(p.prosrc)='01fcd1415e5d629b4df7497a23a17bd5' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='public.data_export_requests' AND p.pronargdefaults=2
 AND md5(pg_get_function_arguments(p.oid))='afd8165f02c10f48a9012d769a573258'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_lock(uuid,uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_maintenance(integer)')
 AND md5(p.prosrc)='95448ab2792ff3ff1929c39c33166993' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=1
 AND md5(pg_get_function_arguments(p.oid))='eee42f2dc56a7d965d786ab2a725f71f'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_maintenance(integer)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_policy_binding()')
 AND md5(p.prosrc)='c7db43a70eb279ce95b09d75088f6d19' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_policy_binding()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_projection_sha_v5()')
 AND md5(p.prosrc)='b4c0e954204449333f77a2dbe7e1652c' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_projection_sha_v5()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)')
 AND md5(p.prosrc)='3579a6e99208b3b3031560f38da87918' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='dde1336b0cee84a51b7bad410324a2b4'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.revoke_data_export_receipt(uuid,uuid)')
 AND md5(p.prosrc)='b82aa0230c4cd57e9c3aca39eb8412e7' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='0b5968971621bb558cf9638902965405'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.revoke_data_export_receipt(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_authorize_data_export_download(uuid,uuid)')
 AND md5(p.prosrc)='22825b5b7314449ce6f66e52baca1115' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='ec3c0dd7549d066dbc8b6f6b72e25afe'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_authorize_data_export_download(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_account_closure_action_service(uuid,uuid)')
 AND md5(p.prosrc)='77cfe95fb38a5008131ec667f6519810' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='84370c79b93d7ee027f7c472f34c360f'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_account_closure_action_service(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_data_export(uuid,uuid)')
 AND md5(p.prosrc)='10f6b04f90bd008cd95ede956c1eedb7' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=2
 AND md5(pg_get_function_arguments(p.oid))='1133b1c6fa61f3b0157fed409041fde3'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_data_export(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_data_export_cleanup(uuid,uuid)')
 AND md5(p.prosrc)='9d4ff0a063106235761626263f005cfd' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=2
 AND md5(pg_get_function_arguments(p.oid))='1133b1c6fa61f3b0157fed409041fde3'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_data_export_cleanup(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_data_export(uuid,uuid,bigint,text)')
 AND md5(p.prosrc)='daabd6980eadec386d900078b5263b2c' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='09a92b5a4e3f0c57172b2a46658612aa'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_data_export(uuid,uuid,bigint,text)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)')
 AND md5(p.prosrc)='1a922ab9e75a15db8faf2b380f330777' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='16cbece6f25b1d2595487a695d4eec2b'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_confirm_data_export_download(uuid,uuid)')
 AND md5(p.prosrc)='286253d57fbf131d423dfc8e713228d7' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='boolean' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='87ce43e0d409985272e384828b6fa2e0'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_confirm_data_export_download(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_fail_data_export(uuid,uuid,text,boolean)')
 AND md5(p.prosrc)='dda6e789d66e2dbdbe99cf437fd46537' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='8aff37afab01d93ca28859cef8b22888'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_fail_data_export(uuid,uuid,text,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_data_export_status()')
 AND md5(p.prosrc)='ecf0c54d28e3c3bc6b206e79acc923df' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_get_data_export_status()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_renew_data_export_lease(uuid,uuid)')
 AND md5(p.prosrc)='1e57fb6da9412b1d40a09a324164a03c' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='43d7975cc43dc69c310827d71f8f3899'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_renew_data_export_lease(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_request_data_export(text)')
 AND md5(p.prosrc)='1276797dea9502ea261e2dead96ba9ff' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='4cb930d936fee50f2f88af3dd7923625'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_request_data_export(text)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_resolve_data_export_download(uuid,uuid,uuid)')
 AND md5(p.prosrc)='784675d211635f66518e86e0e0629fe8' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='a1c699a430de7e0fa196328d1f64a6e7'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_resolve_data_export_download(uuid,uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)')
 AND md5(p.prosrc)='e2755ce19088aa0ceb20a07d78b65f31' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='ae93fedf73320248b661a2d2c8e6988c'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_schema_digest_v5_139()')
 AND md5(p.prosrc)='988b9d3ab9c0dc7341cd30a391184e40' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.closure_schema_digest_v5_139()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_dataset_catalog()')
 AND md5(p.prosrc)='d19c8c80c717300496ea0c64c34a6cc1' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='i' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_dataset_catalog()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_ai_source_ready()')
 AND md5(p.prosrc)='24a8a72354859d4663ef30b98d0c1761' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='boolean' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.retention_ai_source_ready()'; END IF;
 IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='private' AND p.proname='data_export_part_document') THEN RAISE EXCEPTION 'LAB_EXPORT_PARTS_NEW_FUNCTION_EXISTS'; END IF;
 IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='rpc_record_data_export_part') THEN RAISE EXCEPTION 'LAB_EXPORT_PARTS_NEW_FUNCTION_EXISTS'; END IF;
 IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='private' AND table_name='data_export_artifacts'
 AND column_name IN ('part_sha256','uploaded_part_count','worker_claim_id')) THEN RAISE EXCEPTION 'LAB_EXPORT_PARTS_COLUMNS_EXIST'; END IF;
 IF EXISTS(SELECT 1 FROM private.data_export_artifacts a JOIN public.data_export_requests r ON r.active_export_attempt_id=a.id
 WHERE r.status='PROCESSING' AND a.verified_at IS NULL AND a.lease_until>clock_timestamp()) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_WORKER_IN_FLIGHT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='data-export-artifacts' AND name=id AND NOT public
 AND file_size_limit=8388608 AND allowed_mime_types=ARRAY['application/json']) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_BUCKET_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='private.data_export_artifacts'::regclass
 AND relrowsecurity AND relforcerowsecurity AND pg_get_userbyid(relowner)='postgres'
 AND relacl::text='{postgres=arwdDxtm/postgres}') THEN RAISE EXCEPTION 'LAB_EXPORT_PARTS_TABLE_AUTHORITY_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='private.data_export_artifacts'::regclass
 AND conname='data_export_artifacts_byte_length_check' AND convalidated
 AND pg_get_constraintdef(oid,true)='CHECK (byte_length >= 1 AND byte_length <= 8388608)') THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_OLD_BYTE_BOUND_DRIFT'; END IF;
END $preflight$;
ALTER TABLE private.data_export_artifacts
 ADD COLUMN part_sha256 text[],
 ADD COLUMN uploaded_part_count integer NOT NULL DEFAULT 0,
 ADD COLUMN worker_claim_id uuid;
-- Existing admitted artifacts have one part and keep their original exact object path.
UPDATE private.data_export_artifacts SET part_sha256=ARRAY[sha256],
 uploaded_part_count=CASE WHEN verified_at IS NOT NULL THEN 1 ELSE 0 END,worker_claim_id=id;
ALTER TABLE private.data_export_artifacts
 ALTER COLUMN part_sha256 SET NOT NULL,
 DROP CONSTRAINT data_export_artifacts_byte_length_check,
 ADD CONSTRAINT data_export_artifacts_byte_length_check CHECK (byte_length>0),
 ADD CONSTRAINT export_artifact_parts_shape CHECK (
   array_ndims(part_sha256)=1 AND array_lower(part_sha256,1)=1
   AND cardinality(part_sha256)=(byte_length-1)/8388608+1
   AND array_position(part_sha256,NULL) IS NULL
   AND array_to_string(part_sha256,',') ~ '^[a-f0-9]{64}(,[a-f0-9]{64})*$'
   AND uploaded_part_count BETWEEN 0 AND cardinality(part_sha256));
-- A bounded raw part may split a UTF8 character; it is not an independent JSON document.
UPDATE storage.buckets SET allowed_mime_types=ARRAY['application/octet-stream'] WHERE id='data-export-artifacts';
CREATE OR REPLACE FUNCTION private.data_export_part_document(a private.data_export_artifacts)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
declare i integer:=a.uploaded_part_count; n integer:=cardinality(a.part_sha256); payload bytea;
begin
 if i<n then
   if a.snapshot_text is null then raise exception 'EXPORT_SNAPSHOT_EXPIRED' using errcode='PT409'; end if;
   -- Split encoded bytes, including inside a UTF8 codepoint. Only the final file is JSON.
   payload:=substring(convert_to(a.snapshot_text,'UTF8') from i*8388608+1 for 8388608);
 end if;
 return jsonb_build_object('kind',case when i<n then 'CLAIMED' else 'UPLOADED' end,
   'receiptId',a.receipt_id,'accountId',a.account_id,'artifactGeneration',a.id,'attemptId',a.worker_claim_id,
   'leaseExpiresAt',a.lease_until,'byteLength',a.byte_length,'sha256',a.sha256,'md5',a.md5,
   'bucket','data-export-artifacts','objectPath',a.object_path,'artifactExpiresAt',a.artifact_expires_at,
   'partCount',n,'partIndex',case when i<n then i end,'partByteLength',octet_length(payload),
   'partSha256',case when i<n then a.part_sha256[i+1] end,
   'partBase64',replace(encode(payload,'base64'),E'\n',''));
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_claim_data_export(p_receipt_id uuid DEFAULT NULL::uuid, p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; target uuid; snap text; payload bytea;
 v_now timestamptz; aid uuid; token uuid; retry boolean; part_hashes text[];
 global_claim boolean:=p_receipt_id is null and p_account_id is null;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 for target in select d.id from public.data_export_requests d left join private.data_export_artifacts x on x.id=d.active_export_attempt_id
 where (p_receipt_id is null or d.id=p_receipt_id) and (p_account_id is null or d.account_id=p_account_id) and d.export_revoked_at is null
 and (d.status='REQUESTED' or (d.status='PROCESSING' and x.lease_until<=clock_timestamp()))
 and (d.export_next_attempt_at is null or d.export_next_attempt_at<=clock_timestamp())
 order by d.requested_at,d.id limit 32 loop
   r:=private.data_export_lock(target,p_account_id,global_claim);v_now:=clock_timestamp();
   if r.id is null then continue; end if;
   if global_claim then
     select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update skip locked;
     if r.active_export_attempt_id is not null and not found then continue; end if;
   else select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update; end if;
   if r.export_revoked_at is not null or r.status not in ('REQUESTED','PROCESSING')
     or (r.status='PROCESSING' and (a.id is null or a.lease_until>v_now)) or r.export_next_attempt_at>v_now then continue; end if;
   b:=private.data_export_policy_binding();
   if b is null then return jsonb_build_object('kind','NOT_READY','code','EXPORT_POLICY_NOT_READY'); end if;
   -- A generation is immutable. Never rebuild part N from later live rows or extend its retention clock.
   if a.id is not null and (a.artifact_expires_at<=v_now
     or (a.uploaded_part_count<cardinality(a.part_sha256) and (a.snapshot_expires_at<=v_now or a.snapshot_text is null))
     or a.deleted_at is not null or a.cleanup_attempt_id is not null or a.policy_sha256<>b->>'sha256') then
     update private.data_export_artifacts set snapshot_text=null,worker_claim_id=null,
       cleanup_not_before=greatest(lease_until,v_now),download_grant_id=null,download_grant_expires_at=null where id=a.id;
     update public.data_export_requests set status='EXPIRED',completed_at=v_now,cancelled_at=null,
       failure_code=null,export_next_attempt_at=null,updated_at=v_now where id=r.id;
     perform private.audit_marketplace(r.account_id,'DATA_EXPORT_EXPIRED','SYSTEM',r.id,null,'{}'::jsonb);
     if global_claim then continue; end if;
     return jsonb_build_object('kind','NOT_READY','code','EXPORT_ACCOUNT_UNAVAILABLE');
   end if;
   -- Voluntary bounded progress releases its claim token. Only a failed/unknown claim consumes another attempt.
   retry:=a.id is not null and (r.status='REQUESTED' or a.worker_claim_id is not null)
     and a.uploaded_part_count<cardinality(a.part_sha256);
   if r.export_attempt_count>=5 and (a.id is null or retry) then
     if a.id is not null then update private.data_export_artifacts set snapshot_text=null,worker_claim_id=null,
       cleanup_not_before=greatest(lease_until,v_now),download_grant_id=null,download_grant_expires_at=null where id=a.id; end if;
     update public.data_export_requests set status='FAILED',completed_at=v_now,failure_code='EXPORT_WORKER_FAILED',
       updated_at=v_now,export_next_attempt_at=null where id=r.id;
     continue;
   end if;
   token:=gen_random_uuid();
   if a.id is null then
     snap:=private.data_export_snapshot(r.account_id,r.id,b,v_now);
     if snap is null then
       if global_claim then continue; end if;
       return jsonb_build_object('kind','NOT_READY','code','EXPORT_ACCOUNT_UNAVAILABLE');
     end if;
     payload:=convert_to(snap,'UTF8');aid:=gen_random_uuid();
     select array_agg(encode(extensions.digest(substring(payload from i*8388608+1 for 8388608),'sha256'),'hex') order by i)
       into part_hashes from generate_series(0,(octet_length(payload)-1)/8388608) i;
     v_now:=clock_timestamp();
     insert into private.data_export_artifacts(id,receipt_id,account_id,attempt_number,policy_id,policy_sha256,policy_binding,
       snapshot_text,byte_length,sha256,md5,object_path,created_at,lease_until,artifact_expires_at,snapshot_expires_at,
       cleanup_not_before,part_sha256,uploaded_part_count,worker_claim_id)
     values(aid,r.id,r.account_id,r.export_attempt_count+1,(b->>'policyId')::uuid,b->>'sha256',b,snap,octet_length(payload),
       encode(extensions.digest(payload,'sha256'),'hex'),md5(snap),r.account_id::text||'/'||r.id::text||'/'||aid::text||'.json',v_now,
       least(v_now+interval '120 seconds',v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer),
         v_now+make_interval(secs=>(b#>>'{delivery,snapshotLifetimeSeconds}')::integer)),
       v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer),
       v_now+make_interval(secs=>(b#>>'{delivery,snapshotLifetimeSeconds}')::integer),
       v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer),part_hashes,0,token) returning * into a;
     retry:=true;
   else
     update private.data_export_artifacts set worker_claim_id=token,attempt_number=attempt_number+case when retry then 1 else 0 end,
       lease_until=least(v_now+interval '120 seconds',artifact_expires_at,
         case when uploaded_part_count<cardinality(part_sha256) then snapshot_expires_at else artifact_expires_at end) where id=a.id returning * into a;
   end if;
   update public.data_export_requests set status='PROCESSING',completed_at=null,cancelled_at=null,failure_code=null,updated_at=v_now,
     active_export_attempt_id=a.id,export_attempt_count=export_attempt_count+case when retry then 1 else 0 end,export_next_attempt_at=null where id=r.id;
   perform private.audit_marketplace(r.account_id,'DATA_EXPORT_PROCESSING','SYSTEM',r.id,null,
     jsonb_build_object('attempt',r.export_attempt_count+case when retry then 1 else 0 end));
   return private.data_export_part_document(a);
 end loop;
 return jsonb_build_object('kind','NONE');
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_record_data_export_part(p_receipt_id uuid,p_attempt_id uuid,p_part_index integer,
 p_byte_length integer,p_sha256 text,p_continue boolean)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=r.active_export_attempt_id and receipt_id=r.id for update;
 if not found or p_attempt_id is null or a.worker_claim_id is distinct from p_attempt_id or r.status<>'PROCESSING'
   or r.export_revoked_at is not null or a.deleted_at is not null or a.lease_until<=v_now
   or a.artifact_expires_at<=v_now or a.snapshot_expires_at<=v_now or a.snapshot_text is null then
   raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 b:=private.data_export_policy_binding();
 if b is null or b->>'sha256'<>a.policy_sha256 then raise exception 'EXPORT_POLICY_CHANGED' using errcode='PT409'; end if;
 if p_part_index is null or p_part_index<0 or p_part_index>=cardinality(a.part_sha256) or p_continue is null
   or p_byte_length is distinct from least(8388608::bigint,a.byte_length-p_part_index::bigint*8388608)
   or p_sha256 is distinct from a.part_sha256[p_part_index+1] or p_part_index>a.uploaded_part_count then
   raise exception 'EXPORT_ARTIFACT_MISMATCH' using errcode='22023'; end if;
 -- Idempotent ACK of an already verified prefix; no leap over an unverified part.
 update private.data_export_artifacts set uploaded_part_count=greatest(uploaded_part_count,p_part_index+1),
   worker_claim_id=case when p_continue or p_part_index+1=cardinality(part_sha256) then worker_claim_id end,
   lease_until=case when p_continue or p_part_index+1=cardinality(part_sha256)
     then least(v_now+interval '120 seconds',artifact_expires_at,
       case when greatest(uploaded_part_count,p_part_index+1)<cardinality(part_sha256) then snapshot_expires_at else artifact_expires_at end)
     else v_now end where id=a.id returning * into a;
 if a.worker_claim_id is null then return jsonb_build_object('kind','YIELDED','receiptId',r.id,'artifactGeneration',a.id); end if;
 return private.data_export_part_document(a);
end $function$;
CREATE OR REPLACE FUNCTION private.data_export_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
declare candidate record; r public.data_export_requests; v_now timestamptz; purged integer:=0; expired integer:=0; n integer;
begin
 for candidate in select d.id,d.account_id from public.data_export_requests d where exists(
   select 1 from private.data_export_artifacts a where a.receipt_id=d.id and (
     (a.snapshot_text is not null and (a.snapshot_expires_at<=clock_timestamp() or a.verified_at is not null or d.export_revoked_at is not null))
     or (a.id=d.active_export_attempt_id and d.status in ('REQUESTED','PROCESSING','READY') and (
       a.artifact_expires_at<=clock_timestamp() or (a.verified_at is null and a.uploaded_part_count<cardinality(a.part_sha256) and a.snapshot_expires_at<=clock_timestamp())))))
   order by d.id limit greatest(1,least(coalesce(p_batch,25),100)) loop
   -- The same closure -> export -> receipt lock order owns expiry and claim/complete.
   r:=private.data_export_lock(candidate.id,candidate.account_id,true);if r.id is null then continue;end if;v_now:=clock_timestamp();
   update private.data_export_artifacts set snapshot_text=null where receipt_id=r.id and snapshot_text is not null
     and (snapshot_expires_at<=v_now or verified_at is not null or r.export_revoked_at is not null);
   get diagnostics n=row_count;purged:=purged+n;
   if r.status in ('REQUESTED','PROCESSING','READY') and exists(select 1 from private.data_export_artifacts where id=r.active_export_attempt_id
     and (artifact_expires_at<=v_now or (verified_at is null and uploaded_part_count<cardinality(part_sha256) and snapshot_expires_at<=v_now))) then
     update public.data_export_requests set status='EXPIRED',completed_at=coalesce(completed_at,v_now),cancelled_at=null,
       failure_code=null,export_next_attempt_at=null,updated_at=v_now where id=r.id;
     update private.data_export_artifacts set snapshot_text=null,worker_claim_id=null,download_grant_id=null,download_grant_expires_at=null,
       cleanup_not_before=greatest(lease_until,v_now) where id=r.active_export_attempt_id;
     perform private.audit_marketplace(r.account_id,'DATA_EXPORT_EXPIRED','SYSTEM',r.id,null,'{}'::jsonb);expired:=expired+1;
   end if;
 end loop;
 return jsonb_build_object('expiredRequests',expired,'temporarySnapshotsPurged',purged,'storageWorkerRequired',true,'storageDeletionPerformed',false);
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_complete_data_export(p_receipt_id uuid, p_attempt_id uuid, p_byte_length bigint, p_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=r.active_export_attempt_id and receipt_id=r.id and worker_claim_id=p_attempt_id for update;
 if not found or r.active_export_attempt_id is distinct from a.id or r.export_revoked_at is not null or a.deleted_at is not null or a.artifact_expires_at<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 if p_byte_length is distinct from a.byte_length or p_sha256 is distinct from a.sha256
   or a.uploaded_part_count<>cardinality(a.part_sha256) then raise exception 'EXPORT_ARTIFACT_MISMATCH' using errcode='22023'; end if;
 b:=private.data_export_policy_binding();if b is null or b->>'sha256'<>a.policy_sha256 then raise exception 'EXPORT_POLICY_CHANGED' using errcode='PT409'; end if;
 if r.status='READY' and a.verified_at is not null then return jsonb_build_object('receiptId',r.id,'status','READY','artifactGeneration',a.id,'idempotentReplay',true); end if;
 if r.status<>'PROCESSING' or a.lease_until<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 update private.data_export_artifacts set verified_at=v_now,snapshot_text=null where id=a.id;
 update public.data_export_requests set status='READY',completed_at=v_now,failure_code=null,updated_at=v_now where id=r.id;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_READY','SYSTEM',r.id,null,jsonb_build_object('attempt',a.attempt_number,'byteLength',a.byte_length));
 return jsonb_build_object('receiptId',r.id,'status','READY','artifactGeneration',a.id,'idempotentReplay',false);
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_fail_data_export(p_receipt_id uuid, p_attempt_id uuid, p_failure_code text, p_retryable boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; retry boolean; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_failure_code is null or p_failure_code not in ('EXPORT_STORAGE_UNAVAILABLE','EXPORT_UPLOAD_FAILED','EXPORT_VERIFY_FAILED','EXPORT_WORKER_FAILED') or p_retryable is null then raise exception 'EXPORT_FAILURE_CODE_INVALID' using errcode='22023'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=r.active_export_attempt_id and receipt_id=r.id and worker_claim_id=p_attempt_id for update;
 if not found or r.active_export_attempt_id is distinct from a.id or r.export_revoked_at is not null or r.status<>'PROCESSING' or a.lease_until<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 retry:=p_retryable and (r.export_attempt_count<5 or a.uploaded_part_count=cardinality(a.part_sha256));
 update private.data_export_artifacts set cleanup_not_before=case when retry then cleanup_not_before else greatest(lease_until,v_now) end,
 snapshot_text=case when retry then snapshot_text end,worker_claim_id=null,
 download_grant_id=null,download_grant_expires_at=null where id=a.id;
 update public.data_export_requests set status=case when retry then 'REQUESTED' else 'FAILED' end,completed_at=case when retry then null else v_now end,
 failure_code=case when retry then null else p_failure_code end,export_next_attempt_at=case when retry then v_now+make_interval(secs=>30*r.export_attempt_count) else null end,updated_at=v_now where id=r.id;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_ATTEMPT_FAILED','SYSTEM',r.id,null,jsonb_build_object('attempt',a.attempt_number,'code',p_failure_code,'retryScheduled',retry));
 return jsonb_build_object('receiptId',r.id,'status',case when retry then 'REQUESTED' else 'FAILED' end,'retryScheduled',retry);
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_renew_data_export_lease(p_receipt_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=r.active_export_attempt_id and receipt_id=r.id and worker_claim_id=p_attempt_id for update;
 if not found or r.active_export_attempt_id is distinct from a.id or r.status<>'PROCESSING' or r.export_revoked_at is not null or a.lease_until<=v_now or a.artifact_expires_at<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 b:=private.data_export_policy_binding();if b is null or b->>'sha256'<>a.policy_sha256 then raise exception 'EXPORT_POLICY_CHANGED' using errcode='PT409'; end if;
 update private.data_export_artifacts set lease_until=least(v_now+interval '120 seconds',artifact_expires_at,case when uploaded_part_count<cardinality(part_sha256) then snapshot_expires_at else artifact_expires_at end) where id=a.id returning * into a;
 return jsonb_build_object('receiptId',r.id,'attemptId',a.worker_claim_id,'leaseExpiresAt',a.lease_until);
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_resolve_data_export_download(p_receipt_id uuid, p_download_grant_id uuid, p_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_account_id is null or p_download_grant_id is null then raise exception 'EXPORT_GRANT_EXPIRED' using errcode='55000'; end if;
 r:=private.data_export_lock(p_receipt_id,p_account_id);
 if private.data_export_descriptor(r.id,r.account_id) is null then raise exception 'EXPORT_NOT_READY' using errcode='55000'; end if;
 select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update;
 if a.download_grant_id is distinct from p_download_grant_id or a.download_grant_expires_at<=clock_timestamp() then raise exception 'EXPORT_GRANT_EXPIRED' using errcode='55000'; end if;
 return jsonb_build_object('receiptId',r.id,'accountId',r.account_id,'downloadGrantId',a.download_grant_id,'artifactGeneration',a.id,'expiresAt',least(a.download_grant_expires_at,a.artifact_expires_at),'artifactExpiresAt',a.artifact_expires_at,'bucket','data-export-artifacts','objectPath',a.object_path,'byteLength',a.byte_length,'sha256',a.sha256,'md5',a.md5,'partSha256',a.part_sha256);
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_claim_data_export_cleanup(p_receipt_id uuid DEFAULT NULL::uuid, p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; candidate record; token uuid:=gen_random_uuid(); v_now timestamptz; global_claim boolean:=p_receipt_id is null and p_account_id is null;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 for candidate in select x.id,x.receipt_id from private.data_export_artifacts x where (p_receipt_id is null or x.receipt_id=p_receipt_id) and (p_account_id is null or x.account_id=p_account_id)
 and x.cleanup_not_before<=clock_timestamp() and x.lease_until<=clock_timestamp()
 and (x.cleanup_lease_until is null or x.cleanup_lease_until<=clock_timestamp()) and (x.cleanup_next_at is null or x.cleanup_next_at<=clock_timestamp())
 order by coalesce(x.cleanup_next_at,x.cleanup_not_before),x.id limit 32 loop
 r:=private.data_export_lock(candidate.receipt_id,p_account_id,global_claim);v_now:=clock_timestamp();
 if r.id is null then continue; end if;
 if global_claim then select * into a from private.data_export_artifacts where id=candidate.id for update skip locked;
 else select * into a from private.data_export_artifacts where id=candidate.id for update; end if;
 if not found then continue; end if;
 if a.cleanup_not_before>v_now or a.lease_until>v_now or a.cleanup_lease_until>v_now or a.cleanup_next_at>v_now then continue; end if;
 if r.active_export_attempt_id=a.id and r.status='READY' and r.export_revoked_at is null and a.artifact_expires_at>v_now then continue; end if;
 update private.data_export_artifacts set snapshot_text=null,worker_claim_id=null,cleanup_attempt_id=token,cleanup_deleted=null,cleanup_lease_until=v_now+interval '120 seconds',download_grant_id=null,download_grant_expires_at=null where id=a.id;
 if r.active_export_attempt_id=a.id and r.status in ('REQUESTED','PROCESSING','READY') then
   update public.data_export_requests set status='EXPIRED',completed_at=coalesce(completed_at,v_now),cancelled_at=null,
   failure_code=null,export_next_attempt_at=null,updated_at=v_now where id=r.id; end if;
 return jsonb_build_object('kind','CLAIMED','receiptId',r.id,'accountId',r.account_id,'artifactGeneration',a.id,'cleanupAttemptId',token,'leaseExpiresAt',v_now+interval '120 seconds','bucket','data-export-artifacts','objectPath',a.object_path,'byteLength',a.byte_length,'partCount',cardinality(a.part_sha256));
 end loop;
 return jsonb_build_object('kind','NONE');
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_complete_data_export_cleanup(p_receipt_id uuid, p_artifact_generation uuid, p_cleanup_attempt_id uuid, p_deleted boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_deleted is null then raise exception 'EXPORT_CLEANUP_RESULT_INVALID' using errcode='22023'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=p_artifact_generation and receipt_id=r.id for update;
 if not found or a.cleanup_attempt_id is distinct from p_cleanup_attempt_id or p_cleanup_attempt_id is null then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 if a.cleanup_lease_until is null and a.cleanup_deleted is not distinct from p_deleted then return jsonb_build_object('receiptId',r.id,'artifactGeneration',a.id,'deleted',p_deleted); end if;
 if a.cleanup_lease_until is null or a.cleanup_lease_until<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 -- Sixty seconds is technical reconciliation cadence, not approved metadata retention.
 -- Keep each exact retired path eligible after an absence observation for late commits.
 update private.data_export_artifacts set deleted_at=case when p_deleted then v_now else deleted_at end,cleanup_lease_until=null,cleanup_deleted=p_deleted,
 cleanup_next_at=v_now+interval '60 seconds',
 snapshot_text=null,worker_claim_id=null where id=a.id;
 perform private.audit_marketplace(r.account_id,case when p_deleted then 'DATA_EXPORT_ARTIFACT_DELETED' else 'DATA_EXPORT_CLEANUP_RETRY' end,'SYSTEM',r.id,null,'{}'::jsonb);
 return jsonb_build_object('receiptId',r.id,'artifactGeneration',a.id,'deleted',p_deleted);
end $function$;
CREATE OR REPLACE FUNCTION private.revoke_data_export_receipt(p_receipt_id uuid, p_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; v_now timestamptz; next_status text;
begin
 if p_account_id is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 r:=private.data_export_lock(p_receipt_id,p_account_id);v_now:=clock_timestamp();
 if r.export_revoked_at is not null then return jsonb_build_object('receiptId',r.id,'status',r.status,'revoked',true,'idempotentReplay',true); end if;
 next_status:=case when r.status in ('REQUESTED','CANCELLED') then 'CANCELLED' else 'EXPIRED' end;
 update public.data_export_requests set export_revoked_at=v_now,status=next_status,cancelled_at=case when next_status='CANCELLED' then coalesce(cancelled_at,v_now) else null end,
 completed_at=case when next_status='EXPIRED' then coalesce(completed_at,v_now) else null end,failure_code=null,export_next_attempt_at=null,updated_at=v_now where id=r.id;
 update private.data_export_artifacts set snapshot_text=null,worker_claim_id=null,download_grant_id=null,download_grant_expires_at=null,cleanup_not_before=greatest(lease_until,v_now) where receipt_id=r.id and deleted_at is null;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_REVOKED','SYSTEM',r.id,null,'{}'::jsonb);
 return jsonb_build_object('receiptId',r.id,'status',next_status,'revoked',true,'idempotentReplay',false);
end $function$;
CREATE OR REPLACE FUNCTION private.closure_redaction_patch_v5(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p jsonb:='{}';k text;h text;ag public.agreements;terms jsonb;
begin
 if r is null or t is null or a is null or g is null or not(r=any(private.closure_redaction_relations_v5()))
 then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 if r=ANY(ARRAY['private.dispatch_publication_members_v1','private.dispatch_publications_v1','private.dispatch_match_facts_v1']::text[]) then
  -- Only an original as-of fact or a row of this pending publication can
  -- still be needed. An unrelated pending task must not stall account closure.
  if exists(select 1 from private.dispatch_publications_v1 p
   where p.audience_completed_at is null and p.stopped_at is null
    and ((r in('private.dispatch_publications_v1','private.dispatch_publication_members_v1')
      and p.need_id=(t->>'need_id')::uuid)
     or (r='private.dispatch_match_facts_v1' and (t->>'revision')::bigint<p.fact_barrier
      and ((t->>'writer_xid')::xid8=p.publisher_xid
       or pg_visible_in_snapshot((t->>'writer_xid')::xid8,p.publication_snapshot)))))
  then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from private.retention_holds h where h.active and h.account_id in(a,
     nullif(t->>'owner_account_id','')::uuid,nullif(t->>'peer_account_id','')::uuid))
  then return null;end if;
  if r='private.dispatch_publications_v1' and exists(
   select 1 from private.dispatch_publication_members_v1 m join private.retention_holds h
   on h.account_id=m.worker_account_id and h.active where m.need_id=(t->>'need_id')::uuid)
  then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r=ANY(ARRAY['private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_patch_v1(r,t,a,g);end if;
 if r='private.geo_privacy_20261121_preimage' then
  if not exists(select 1 from public.needs n where n.id=(t->>'need_id')::uuid and n.requester_account_id=a) then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or exists(select 1 from public.ai_conversations c where c.id=h.conversation_id and c.account_id=a and c.bound_need_id=(t->>'need_id')::uuid))) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.retention_scan_cursors' then
  if t->>'scope_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  if t->>'scope_id'='00000000-0000-0000-0000-000000000000' and exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a) then
   return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('abandoned_at',null,'conversation_id',null));end if;
  return null;
 end if;
 if r='private.ai_task_review_pre_evaluations' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null;end if;
  if exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=v.conversation_id) where v.id=(t->>'review_id')::uuid and v.account_id=a) then return null;end if;
  if t->>'state'='EVALUATING' and (t->>'lease_expires_at')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.response_decline_commands' then
  if t->>'requester_account_id' IS DISTINCT FROM a::text then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.classification_turn_hints' then
  if not exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a)
   or exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.provider_capacity_declarations_v1' then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and h.conversation_id is null) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results') then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if r='private.ai_confirmed_pin_results' and exists(
    select 1 from private.retention_holds h where h.account_id=a and h.active
      and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)
  ) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.agreement_personal_periods' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null; end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.agreement_invalidations_v1' then
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
 h:=encode(extensions.digest(convert_to('AF-D22:ERASED:'||r||':'||coalesce(t->>'id',t->>'client_request_id',t->>'conversation_id',t->>'review_id',t->>'account_id','subject'),'UTF8'),'sha256'),'hex');
 -- Support command receipts are metadata only. A related scoped case keeps its
 -- exact recovery/hash contract until that exception is resolved; no narrative
 -- is copied into the redaction ledger. Cancelled opaque tombstones stay usable.
 if r in('private.support_commands_v5','private.support_grant_commands_v5') then return null;end if;
 if r in('public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.worker_ai_sessions','private.ai_task_reviews','private.worker_ai_reviews','private.need_draft_save_commands')
 and exists(select 1 from private.retention_holds where account_id=a and active and conversation_id=
  case when r='public.ai_conversations' then (t->>'id')::uuid else (t->>'conversation_id')::uuid end) then return null;end if;
 if r='private.ai_task_review_commands' and exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='private.worker_ai_saves' and exists(select 1 from private.worker_ai_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='public.ai_structured_facts' then
  if t->'superseded_by'<>'null'::jsonb then return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('superseded_by',null));end if;
  if exists(select 1 from public.ai_structured_facts where superseded_by=(t->>'id')::uuid) then return null;end if;
 end if;
 if r in('public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'public.need_sensitive','public.need_geography','public.need_requirement_details',
  'private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries',
  'public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries',
  'private.dispatch_schedule','public.access_grants',
  'public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization',
  'private.support_read_markers_v5','private.group_message_visibility_v5','private.agreement_review_comments_v1') then
  if r='private.data_export_artifacts' and exists(select 1 from storage.objects where bucket_id='data-export-artifacts'
    and (name=t->>'object_path' or left(name,length(t->>'object_path')+1)=(t->>'object_path')||'.'))
  then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.group_media_uploads_v5' then
   if t->>'dispatch_state'='DISPATCHING' and (t->>'dispatch_deadline')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
   if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
   if exists(select 1 from storage.objects where bucket_id=case t->>'kind' when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
   return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
  end if;
  if r='private.agreement_voice_uploads_v1' then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from storage.objects where bucket_id='agreement-voice' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.owned_media_assets','private.agreement_photo_uploads_v5') then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
  if exists(select 1 from storage.objects where bucket_id='profile-media' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.app_accounts' then p:=jsonb_build_object('email','','phone','','full_name','','city','');
 elsif r='public.app_profiles' then p:=jsonb_build_object('display_name','','city','','headline','','bio','','avatar_path',null,
  'portfolio','[]'::jsonb,'skills','[]'::jsonb,'tools','[]'::jsonb,'licenses','[]'::jsonb,'vehicles','[]'::jsonb,'exclusions','[]'::jsonb,
  'years_experience',0,'radius_km',1,'available_now',false,'available_now_expires_at',null,'team_capacity',1,
  'minimum_fee_rsd',0,'rating_requester',null,'rating_worker',null,'operating_country_code',null,'profile_status','CLOSED',
  'worker_dispatch_eligible_since',null,'worker_dispatch_clock_source',null);
 elsif r='public.needs' then p:=jsonb_build_object('title','Obrisan zadatak','description','Sadržaj uklonjen pri zatvaranju naloga.','category','OBRISANO',
  'approximate_city','','approximate_area','','approximate_lat',null,'approximate_lng',null,
  'starts_at',null,'ends_at',null,'required_skills','[]'::jsonb,'required_tools','[]'::jsonb,'required_vehicles','[]'::jsonb,'required_licenses','[]'::jsonb,
  'public_photo_paths','[]'::jsonb,'requester_price_rsd',null,'urgent',false,
  'urgent_activated_at',null,'urgent_expires_at',null,'urgent_policy_version',null,'remaining_search_close_reason',null);
 elsif r in('private.ai_task_reviews','private.worker_ai_reviews') then p:=jsonb_build_object('envelope',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'),'provider_capacity_draft','[]'::jsonb);
 elsif r='private.ai_task_review_commands' then
  foreach k in array array['evaluation_binding','evaluation','published'] loop
   if t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 elsif r='private.need_revision_events' then p:=jsonb_build_object('previous_material_snapshot',jsonb_build_object('erasedBy','AF-D22'),'new_material_snapshot',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='public.data_export_requests' then p:=jsonb_build_object('active_export_attempt_id',null,
  'export_revoked_at',coalesce(nullif(t->'export_revoked_at','null'::jsonb),to_jsonb((select requested_at from private.closure_executions_v5 where generation=g and account_id=a))));
 elsif r='private.need_publication_decisions' then p:=jsonb_build_object('public_geography_snapshot',jsonb_build_object('erasedBy','AF-D22'),'public_media_refs','[]'::jsonb,'reviewer_provenance','{}'::jsonb,'service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.preselection_qa_questions' then p:=jsonb_build_object('question_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r='private.preselection_qa_answer_versions' then p:=jsonb_build_object('answer_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r in('private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions') then
  if exists(select 1 from private.qa_ai_commands q where q.account_id<>a and
   (case when r='private.preselection_qa_policy_decisions' then q.policy_decision_id else q.materiality_decision_id end)=(t->>'id')::uuid
   and not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
    where e.account_id=q.account_id and ac.kind='RELATIONAL_REDACT' and ac.state='VERIFIED')) then return null;end if;
  p:=jsonb_build_object('service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.response_application_snapshots' then
  p:=jsonb_build_object('worker_skills','[]'::jsonb,'worker_tools','[]'::jsonb,'worker_licenses','[]'::jsonb,'worker_vehicles','[]'::jsonb);
  if not exists(select 1 from public.agreements x where x.selected_response_id=(t->>'response_id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then
    p:=p||jsonb_build_object('provider_capacity',null,'provider_capacity_revision',null,'provider_capacity_category_id',null);
  end if;
 elsif r in('public.marketplace_responses','public.marketplace_response_versions') then
  if exists(select 1 from public.agreements x where x.selected_response_id=coalesce(t->>'response_id',t->>'id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then return null;end if;
  p:=jsonb_build_object('scope_note','');if t?'bounded_message' then p:=p||jsonb_build_object('bounded_message','');end if;
 elsif r='public.agreement_messages' then
  -- A selected Support copy survives in its immutable scoped snapshot. The
  -- original ordinary chat row does not need the same plaintext forever.
  p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','photo_asset_ids','[]'::jsonb,'voice_asset_id',null);
 elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','media_asset_id',null);
 elsif r in('public.agreement_versions','public.agreement_change_proposals') then
  if private.closure_erasure_agreement_protected_v5((t->>'agreement_id')::uuid) then return null;end if;
  k:=case when r='public.agreement_versions' then 'terms' else 'proposed_terms' end;
  if exists(select 1 from private.closure_scope_sources_v5 where account_id=a and generation=g and agreement_id=(t->>'agreement_id')::uuid
   and source_kind=case when r='public.agreement_versions' then 'VERSION' else 'PROPOSAL' end
   and source_id=case when r='public.agreement_versions' then t->>'version' else t->>'id' end and scope_author=a) then
   terms:=(t->k)||jsonb_build_object('scope_note','');p:=jsonb_build_object(k,terms);
  end if;
  if r='public.agreement_change_proposals' and t->>'proposed_by_account_id'=a::text then p:=p||jsonb_build_object('reason','Sadržaj uklonjen pri zatvaranju naloga.');end if;
  if p='{}'::jsonb then return null;end if;
 elsif r='public.agreement_execution' then
  -- The source problem itself is an unresolved evidence exception.
  if t->'problem_opened_at'<>'null'::jsonb then return null;end if;
  p:=jsonb_build_object('problem_narrative',null);
 elsif r='private.agreement_location_points' then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 elsif r='public.user_activity_events' then
  if t->>'recipient_user_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  p:=jsonb_build_object('payload',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.marketplace_audit_log' then p:=jsonb_build_object('detail',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.retention_holds' then
  if t->'active'='true'::jsonb then return null;end if;
  p:=jsonb_build_object('hold_key','AF-D22:'||(t->>'id'));
 elsif r='private.ai_test_accounts_v5' then
  if t->'retired_at'='null'::jsonb then p:=jsonb_build_object('retired_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 elsif r='private.support_operator_grants_v5' then
  if t->'active'='true'::jsonb then p:=jsonb_build_object('active',false,'revision',(t->>'revision')::integer+1,'updated_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 end if;
 -- Content-derived request hashes are no longer original-content proofs after
 -- erasure. Policy/document/source-program digests and charged units are kept.
 foreach k in array array['request_hash','input_hash','input_sha256','text_sha256','semantic_hash','content_fingerprint',
  'question_fingerprint','answer_fingerprint','context_hash','body_hash','body_sha256','completion_hash','source_hash','base_hash',
  'canonical_fingerprint','private_materiality_marker','content_hash','evaluation_result_hash','need_edit_base_fingerprint'] loop
  if t?k and jsonb_typeof(t->k)='string' then p:=p||jsonb_build_object(k,h);end if;
 end loop;
 -- These JSON command results are private source copies, not immutable legal
 -- terms. Keep identity/state columns for anti-replay, never old narrative JSON.
 if r in('private.requester_identity_commands','private.worker_ai_saves','private.need_draft_save_commands',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.qa_ai_commands',
  'private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands',
  'private.account_block_commands','private.retention_jobs','private.support_commands_v5','private.support_grant_commands_v5') then
  foreach k in array array['receipt','result'] loop
   if t?k and t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 end if;
 if r in('private.ai_need_turn_commands','private.worker_ai_turns') and t?'prepared_input' then
  p:=p||jsonb_build_object('prepared_input',null,'prepared_input_sha256',null);
 end if;
 -- An operator's note about a person is not audit metadata the subject must live with. The
 -- lineage class, its revision and its timestamps stay; the free text becomes a fixed code.
 if r in('private.account_lineage_v5','private.account_lineage_events_v5') then
  p:=p||jsonb_build_object('reason','CLOSURE_ERASED_OPERATOR_NOTE','source_ref','CLOSURE_ERASED_SOURCE_REF');
 end if;
 if r='public.needs' then p:=p||jsonb_build_object('category_id',null);end if;
 if p='{}'::jsonb or t@>p then return null;end if;
 return jsonb_build_object('operation','UPDATE','patch',p);
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_start_account_closure_execution(p_expected_user_id uuid, p_request_id uuid, p_expected_revision integer, p_client_request_id uuid, p_policy_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();b jsonb;r private.account_closure_requests;e private.closure_executions_v5;c private.closure_start_commands_v5;h text;receipt jsonb;redaction_id uuid;begin
 if u is null or u is distinct from p_expected_user_id or auth.role() is distinct from 'authenticated' then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='42501';end if;
 if p_request_id is null or p_client_request_id is null or p_expected_revision is null or p_expected_revision<1 or p_expected_revision>=2147483646 or coalesce(p_policy_sha256,'')!~'^[a-f0-9]{64}$' then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_erasure_lock_v5(u);
 h:=encode(extensions.digest(jsonb_build_array(u,p_request_id,p_expected_revision,p_policy_sha256)::text,'sha256'),'hex');
 select * into c from private.closure_start_commands_v5 where account_id=u and client_request_id=p_client_request_id;
 if found then if c.input_sha256<>h then raise exception 'REQUEST_ID_REUSED' using errcode='22023';end if;return c.receipt||jsonb_build_object('idempotentReplay',true);end if;
 -- Exact existing metadata replay survives Auth erasure. Only a fresh start
 -- requires a still-live human session, as in every narrative-producing seam.
 perform private.support_auth_v5(p_expected_user_id);
 select * into r from private.account_closure_requests where account_id=u;
 if r.id is distinct from p_request_id or r.revision is distinct from p_expected_revision then raise exception 'CLOSURE_REVISION_CONFLICT' using errcode='PT409';end if;
 if private.closure_account_restricted(u) then raise exception 'ACCOUNT_CLOSING' using errcode='42501';end if;
 b:=private.closure_erasure_binding_v5();
 if b is null or b->>'sha256' is distinct from p_policy_sha256 then raise exception 'CLOSURE_POLICY_NOT_READY' using errcode='55000';end if;
 if cardinality(private.closure_erasure_hard_blockers_v5(u))>0 then raise exception 'CLOSURE_BLOCKED' using errcode='55000';end if;
 insert into private.closure_executions_v5(account_id,request_id,policy_id,policy_sha256,binding) values(u,r.id,null,p_policy_sha256,b) returning * into e;
 update private.account_closure_requests set state='EXECUTING',revision=revision+1,updated_at=clock_timestamp() where account_id=u;
 -- Freeze field attribution before any hash/content is changed. Only source
 -- identities are retained here; no free text or original-content hash copy.
 insert into private.closure_scope_sources_v5(account_id,generation,agreement_id,source_kind,source_id,scope_author)
 select u,e.generation,v.agreement_id,'VERSION',v.version::text,private.closure_erasure_scope_author_v5(v.agreement_id,v.version)
 from public.agreement_versions v join public.agreements ag on ag.id=v.agreement_id where u in(ag.requester_account_id,ag.worker_account_id)
 union all
 select u,e.generation,p.agreement_id,'PROPOSAL',p.id::text,
 coalesce((select ss.scope_author from private.closure_scope_sources_v5 ss join private.closure_executions_v5 ce on ce.generation=ss.generation
  where ss.agreement_id=p.agreement_id and ss.source_kind='PROPOSAL' and ss.source_id=p.id::text and ss.scope_author is not null order by ce.requested_at,ss.generation limit 1),
 case when jsonb_typeof(p.proposed_terms->'scope_note') is distinct from 'string' or v.agreement_id is null then null
  when p.proposed_terms->'scope_note' is not distinct from v.terms->'scope_note' then private.closure_erasure_scope_author_v5(p.agreement_id,p.base_version) else p.proposed_by_account_id end
 )
 from public.agreement_change_proposals p join public.agreements ag on ag.id=p.agreement_id left join public.agreement_versions v on v.agreement_id=p.agreement_id and v.version=p.base_version where u in(ag.requester_account_id,ag.worker_account_id);
 insert into private.closure_actions_v5(generation,account_id,kind,bucket,object_path)
 select e.generation,u,'STORAGE_DELETE',x.bucket,x.path from (
  select bucket_id bucket,name path from storage.objects where split_part(name,'/',1)=u::text
  union select 'profile-media',storage_path from private.owned_media_assets where account_id=u and storage_path is not null
  union select 'profile-media',storage_path from private.agreement_photo_uploads_v5 where account_id=u and storage_path is not null
  union select 'agreement-voice',storage_path from private.agreement_voice_uploads_v1 where account_id=u and storage_path is not null
  union select case kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end,storage_path from private.group_media_uploads_v5 where account_id=u and storage_path is not null
  union select 'data-export-artifacts',case when export_part.i=0 then export_artifact.object_path else export_artifact.object_path||'.'||export_part.i::text||'.part' end
   from private.data_export_artifacts export_artifact cross join lateral generate_series(0,cardinality(export_artifact.part_sha256)-1) export_part(i)
   where export_artifact.account_id=u) x
 where x.bucket not in('profile-media','agreement-voice') or not private.closure_erasure_media_protected_v5(u,x.path)
 on conflict(generation,bucket,object_path) do nothing;
 insert into private.closure_actions_v5(generation,account_id,kind) values(e.generation,u,'RELATIONAL_REDACT') returning id into redaction_id;
 insert into private.closure_redaction_steps_v5(action_id,account_id,generation,ordinal,relation_name)
 select redaction_id,u,e.generation,ord,rn from unnest(private.closure_redaction_relations_v5()) with ordinality x(rn,ord);
 insert into private.closure_actions_v5(generation,account_id,kind) values(e.generation,u,'AUTH_IDENTITY_ERASE');
 receipt:=jsonb_build_object('accountId',u,'requestId',r.id,'generation',e.generation,'state','EXECUTING','clientRequestId',p_client_request_id,'policySha256',p_policy_sha256,'idempotentReplay',false,'authoritative',true);
 insert into private.closure_start_commands_v5 values(u,p_client_request_id,h,receipt);return receipt;
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_claim_account_closure_action_service(p_account_id uuid, p_generation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;a private.closure_actions_v5;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_generation is null then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 if not found then raise exception 'CLOSURE_GENERATION_STALE' using errcode='PT409';end if;
 if e.state='CLOSED' then return jsonb_build_object('kind','CLOSED','receipt',e.receipt);end if;
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then perform private.closure_erasure_assert_current_v5(e);else perform private.closure_assert_current_v5(e);end if;
 update private.closure_executions_v5 set last_checked_at=clock_timestamp() where account_id=e.account_id;
 -- A scoped evidence hold can defer an owned object at start. When that hold
 -- is legitimately resolved, schedule its same-path deletion before reopening
 -- relational steps. The unique generation/bucket/path identity preserves all
 -- prior VERIFIED and unknown outcomes and never creates a second dispatch.
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1'
 and not private.closure_auth_dispatched_v5(e.account_id) then
 insert into private.closure_actions_v5(generation,account_id,kind,bucket,object_path)
 select e.generation,e.account_id,'STORAGE_DELETE',x.bucket,x.path from (
  select bucket_id bucket,name path from storage.objects where split_part(name,'/',1)=e.account_id::text
  union select 'profile-media',storage_path from private.owned_media_assets where account_id=e.account_id and storage_path is not null
  union select 'profile-media',storage_path from private.agreement_photo_uploads_v5 where account_id=e.account_id and storage_path is not null
  union select 'agreement-voice',storage_path from private.agreement_voice_uploads_v1 where account_id=e.account_id and storage_path is not null
  union select case kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end,storage_path from private.group_media_uploads_v5 where account_id=e.account_id and storage_path is not null
  union select 'data-export-artifacts',case when export_part.i=0 then export_artifact.object_path else export_artifact.object_path||'.'||export_part.i::text||'.part' end
   from private.data_export_artifacts export_artifact cross join lateral generate_series(0,cardinality(export_artifact.part_sha256)-1) export_part(i)
   where export_artifact.account_id=e.account_id) x
 where x.bucket not in('profile-media','agreement-voice') or not private.closure_erasure_media_protected_v5(e.account_id,x.path)
 on conflict(generation,bucket,object_path) do nothing;
 end if;
 -- WI-12 / F-325: a STORAGE_DELETE admitted (DISPATCHED) whose worker stopped before the DELETE request leaves the object in place,
 -- and the worker never re-sends a destructive request for a DISPATCHED action: the step stayed CLOSURE_OUTCOME_UNKNOWN forever.
 -- After 15 minutes with the exact object still present, return it to PENDING under a new attempt. The next pass re-admits it
 -- (media protection re-checked) and re-sends the same exact-path delete; deleting one path twice is idempotent and the old
 -- attempt can no longer complete. AUTH_IDENTITY_ERASE and RELATIONAL_REDACT are not touched.
 update private.closure_actions_v5 x set state='PENDING',dispatched_at=null,attempt_id=gen_random_uuid()
  where x.generation=e.generation and x.kind='STORAGE_DELETE' and x.state='DISPATCHED' and x.dispatched_at<=clock_timestamp()-interval '15 minutes'
   and exists(select 1 from storage.objects o where o.bucket_id=x.bucket and o.name=x.object_path);
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and not exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED')
 and not private.closure_auth_dispatched_v5(e.account_id) then perform private.closure_erasure_refresh_steps_v5(e);end if;
 select * into a from private.closure_actions_v5 where generation=e.generation and state<>'VERIFIED' order by case kind when 'STORAGE_DELETE' then 0 when 'RELATIONAL_REDACT' then 1 else 2 end,id limit 1;
 if not found then return jsonb_build_object('kind','FINALIZE','accountId',e.account_id,'generation',e.generation);end if;
 if a.kind='AUTH_IDENTITY_ERASE' and e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and cardinality(private.closure_erasure_exceptions_v5(e.account_id))>0 then
  return jsonb_build_object('kind','EXCEPTIONS_PENDING','progress',private.closure_erasure_progress_v5(e));end if;
 return private.closure_action_document_v5(a,e);
end $function$;
CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[
  'private.data_export_descriptor(uuid,uuid)',
  'private.data_export_lock(uuid,uuid,boolean)',
  'private.data_export_maintenance(integer)',
  'private.data_export_part_document(private.data_export_artifacts)',
  'private.revoke_data_export_receipt(uuid,uuid)',
  'public.rpc_authorize_data_export_download(uuid,uuid)',
  'public.rpc_claim_data_export(uuid,uuid)',
  'public.rpc_claim_data_export_cleanup(uuid,uuid)',
  'public.rpc_complete_data_export(uuid,uuid,bigint,text)',
  'public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)',
  'public.rpc_confirm_data_export_download(uuid,uuid)',
  'public.rpc_fail_data_export(uuid,uuid,text,boolean)',
  'public.rpc_get_data_export_status()',
  'public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)',
  'public.rpc_renew_data_export_lease(uuid,uuid)',
  'public.rpc_request_data_export(text)',
  'public.rpc_resolve_data_export_download(uuid,uuid,uuid)',
  'private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)',
  'private.taxonomy_validate_capture_v2(jsonb, text, jsonb)',
  'private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)',
  'public.rpc_save_need_location_review(uuid, text, jsonb, boolean)',
  'private.ai_pin_guard_review()',
  'public.rpc_get_ai_confirmed_pin_state(uuid)',
  'public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)',
  'public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)',
  'public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)',
  'private.worker_provider_capacity_bind_review_v1()',
  'private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)',
  'private.worker_provider_capacity_context_v1(uuid,uuid,jsonb)',
  'private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)',
  'private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)',
  'public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)',
  'public.rpc_get_worker_execution_modes(uuid,boolean)',
  'private.application_capacity_declare_v1(uuid,uuid,text)',
  'public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)',
  'public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)',
  'public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)',
  'private.stale_response_capacity_v1(uuid,uuid,integer,uuid)',
  'public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer)',
  'private.data_export_worker_provider_capacities_v1(jsonb)',
  'public.rpc_read_worker_ai_context_service(uuid,uuid)',
  'public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)',
  'public.rpc_patch_worker_ai(uuid,integer,jsonb)',
  'public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)',
  'public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)',
  'public.rpc_save_worker_ai_review(uuid,text,uuid)',
  'public.rpc_prepare_worker_ai_review(uuid,integer,boolean)',
  'public.rpc_complete_worker_profile(uuid)',
  'public.rpc_complete_worker_ai_turn_with_first_plan_service(uuid,uuid,uuid,uuid,jsonb,jsonb)',
  'private.account_closure_preparation(uuid)',
  'private.provider_capacity_actor_v1()',
  'private.provider_service_categories_v1(uuid)',
  'public.rpc_list_need_candidates(uuid)',
  'public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)',
  'private.provider_service_capacity_snapshot_v1(uuid, uuid)',
  'public.rpc_list_my_service_capacity_v1()',
  'public.rpc_declare_my_service_capacity_v1(uuid, text, integer, uuid)',
  'private.provider_capacity_snapshot_v1(uuid)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid, integer, integer, text, text, integer, integer, timestamp with time zone, timestamp with time zone, text)',
  'public.rpc_get_my_provider_capacity_v1()',
  'public.rpc_declare_my_provider_capacity_v1(text, integer, uuid)',
  'private.ai_account_eligible_v1(uuid)',
  'private.claim_retention_job(uuid)',
  'private.classification_conversation_revision_v1(uuid)',
  'private.classification_hint_owner_open_v1(uuid)',
  'private.closure_account_key(uuid)',
  'private.closure_account_restricted(uuid)',
  'private.closure_assert_open(uuid, uuid)',
  'private.data_export_array_v5(jsonb, text)',
  'private.data_export_scalar_v5(jsonb, text)',
  'private.data_export_task_facts_v5(jsonb)',
  'private.data_export_worker_areas_v5(jsonb)',
  'private.data_export_worker_candidate_v5(jsonb)',
  'private.execute_retention_job(uuid, uuid)',
  'private.public_location_point_sanitize(jsonb)',
  'private.public_location_text_sanitize(text)',
  'private.public_topology_sanitize(jsonb)',
  'private.retention_ai_candidate(uuid)',
  'private.retention_execution_binding()',
  'private.sanitize_need_geography_public_topology()',
  'private.validate_worker_areas_v1(jsonb)',
  'public.rpc_ai_dispatch_prepared_input_service(uuid, uuid, uuid, uuid, text, text)',
  'public.rpc_ai_prepare_input_service(uuid, uuid, uuid, uuid, text, jsonb)',
  'public.rpc_ai_test_budget_reserve_service(uuid, uuid, text, bigint)',
  'public.rpc_claim_ai_task_review_pre_evaluation_service(uuid, uuid, text, text)',
  'public.rpc_clear_my_agreement_period(uuid)',
  'public.rpc_complete_ai_task_review_pre_evaluation_service(uuid, text, uuid, text, text[], text[], text)',
  'public.rpc_decline_response(uuid, integer, integer, text)',
  'public.rpc_get_my_agreement_periods(timestamp with time zone, timestamp with time zone)',
  'public.rpc_prepare_account_closure(uuid, integer, uuid)',
  'public.rpc_read_ai_task_review_pre_evaluation_service(uuid, text, text)',
  'public.rpc_set_my_agreement_period(uuid, timestamp with time zone, timestamp with time zone)',
  'public.rpc_set_retention_hold(uuid, uuid, text, boolean, bigint)',
  'public.rpc_taxonomy_consume_turn_hint_revision_service(uuid, bigint, text)',
  'public.rpc_taxonomy_consume_turn_hint_service(uuid, text)',
  'public.rpc_taxonomy_get_unconsumed_turn_hint_service(uuid, bigint)',
  'public.rpc_taxonomy_store_classification_turn_hint_service(uuid, bigint, text, text, text, text)'
 ,
  'private.agreement_voice_storage_guard_v1()',
  'private.closure_blockers_v5(uuid)',
  'private.closure_erasure_media_protected_v5(uuid,text)',
  'private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)',
  'private.closure_redaction_relations_v5()',
  'private.closure_redaction_scope_v5(text)',
  'private.data_export_dataset_catalog()',
  'private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)',
  'private.group_can_send_v5(private.group_conversations_v5,uuid)',
  'private.group_media_document_v5(private.group_media_uploads_v5)',
  'private.group_media_link_guard_v5()',
  'private.group_media_message_guard_v5()',
  'private.group_media_metadata_v5(private.group_media_uploads_v5)',
  'private.group_media_storage_guard_v5()',
  'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
  'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
  'private.initialize_auth_account_v1(uuid,boolean)',
  'private.notification_preferences_settings(public.notification_preferences)',
  'private.support_capture_media_v5(uuid,integer,jsonb)',
  'private.support_reference_v5(uuid,jsonb)',
  'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
  'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
  'public.handle_uskoci_auth_user_created()',
  'public.rpc_agreement_mutual_cancel_v1(uuid)',
  'public.rpc_cancel_agreement(uuid,text)',
  'public.rpc_complete_google_registration_v1(uuid,boolean)',
  'public.rpc_get_notification_preferences(uuid,text)',
  'public.rpc_get_public_profile(uuid)',
  'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
  'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
  'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
  'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
  'public.rpc_read_locality_boundaries_service(text[])',
  'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
  'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
  'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
  'public.rpc_store_locality_boundary_service(text,text,text,jsonb)',
  'public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)'
 ]::text[]) signature)
 select encode(extensions.digest(convert_to(jsonb_build_object(
 'functions',(select jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'source',md5(p.prosrc),'owner',p.proowner,'acl',p.proacl::text,'definer',p.prosecdef,'strict',p.proisstrict,'volatility',p.provolatile,'language',p.prolang,'config',p.proconfig,'args',p.proargtypes::text,'result',p.prorettype) order by p.oid::regprocedure::text)
 from pg_proc p where p.oid in(select to_regprocedure(x) from unnest('{"private.capture_agreement_media_v5(uuid,integer,boolean)","private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)",private.media_owner_protected_v5(uuid),private.media_evidence_key_v5(uuid),private.closure_blockers_v5(uuid),"private.resolve_media_snapshot_v5(uuid,jsonb)",private.support_auth_v5(uuid),private.support_operator_key_v5(),"private.support_command_key_v5(uuid,uuid)","private.support_safe_exit_v5(uuid,uuid)",private.support_operator_revision_v5(uuid),private.support_immutable_v5(),private.support_case_guard_v5(),"private.support_command_document_v5(uuid,uuid)","public.rpc_support_read_command_v5(uuid,uuid)","public.rpc_support_cancel_command_v5(uuid,uuid)","private.support_reference_v5(uuid,jsonb)","private.support_capture_media_v5(uuid,integer,jsonb)","private.support_safety_case_v5(private.safety_reports,boolean)",private.support_safety_capture_v5(),private.support_safety_closure_v5(),private.support_event_document_v5(private.support_events_v5),private.support_decision_document_v5(private.support_decisions_v5),"private.support_allowed_actions_v5(private.support_cases_v5,uuid,integer)","public.rpc_support_set_operator_service_v5(uuid,boolean,integer,uuid)","public.rpc_support_submit_v5(uuid,uuid,text,uuid,integer,text)",public.rpc_support_capabilities_v5(uuid),"public.rpc_support_inbox_v5(uuid,text,text)","public.rpc_support_detail_v5(uuid,uuid,text)","public.rpc_support_mark_read_v5(uuid,uuid,text)","public.rpc_support_find_context_v5(uuid,text,uuid)","public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)",public.rpc_closure_api_guard(),private.agreement_photo_key_v5(uuid),"private.agreement_photo_context_v5(uuid,uuid,integer,boolean)",private.agreement_photo_document_v5(private.agreement_photo_uploads_v5),private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5),private.agreement_photo_message_guard_v5(),private.agreement_photo_link_guard_v5(),private.agreement_photo_asset_guard_v5(),private.agreement_photo_storage_guard_v5(),"public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)","public.rpc_agreement_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)","public.rpc_send_agreement_photo_message_v5(uuid,uuid,integer,text,text,uuid[])","public.rpc_read_agreement_photo_messages_v5(uuid,uuid,uuid[])","private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)",private.closure_redaction_relations_v5(),"private.closure_erasure_media_protected_v5(uuid,text)",private.closure_erasure_agreement_protected_v5(uuid),"private.closure_erasure_scope_author_v5(uuid,integer)",private.closure_erasure_exceptions_v5(uuid),private.closure_redaction_scope_v5(text),"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)",private.closure_erasure_lock_v5(uuid),private.closure_erasure_hard_blockers_v5(uuid),private.closure_erasure_binding_v5(),private.closure_erasure_assert_current_v5(private.closure_executions_v5),private.closure_erasure_progress_v5(private.closure_executions_v5),private.closure_erasure_refresh_steps_v5(private.closure_executions_v5),private.closure_auth_dispatched_v5(uuid),"private.closure_support_source_fence_v5(uuid,text,uuid)","public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)",public.rpc_review_account_closure_execution(uuid),"public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)","public.rpc_claim_account_closure_action_service(uuid,uuid)","public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)","public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)","public.rpc_finalize_account_closure_service(uuid,uuid)","public.rpc_read_account_closure_execution(uuid,uuid)",public.rpc_list_account_closure_work_service(integer),public.handle_uskoci_auth_user_updated(),private.closure_assert_current_v5(private.closure_executions_v5),private.closure_source_digest_v5(),private.closure_erasure_program_digest_v5(),private.agreement_voice_key_v1(uuid),"private.agreement_voice_context_v1(uuid,uuid,integer,boolean)",private.agreement_voice_document_v1(private.agreement_voice_uploads_v1),private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1),private.agreement_voice_message_guard_v1(),private.agreement_voice_link_guard_v1(),private.agreement_voice_asset_guard_v1(),private.agreement_voice_storage_guard_v1(),"public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)","public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)","public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)",private.agreement_voice_surface_v1(),private.ai_location_context_valid(jsonb),"private.ai_location_request_hash(uuid,text,jsonb)","private.ai_location_review_matches(uuid,jsonb)","private.ai_location_turn_document(uuid,uuid,uuid)","private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)","public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)","public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)","public.rpc_ai_read_need_location_turn_v1(uuid,uuid)","public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)","public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)","private.ai_need_turn_status(uuid,uuid,uuid)","public.rpc_claim_push_transport(text)","public.rpc_begin_push_send(uuid,uuid)","public.rpc_complete_push_transport(uuid,uuid,text,text)","private.push_session_valid(uuid,uuid)","private.push_suppression(public.notification_deliveries)","private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)","public.rpc_claim_push_single_target(uuid)","public.rpc_claim_push_single_target_receipt(uuid)","private.revoke_push_single_target_v1(uuid)"}'::text[]) x)
 or p.oid in(select to_regprocedure(x) from unnest(ARRAY['private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','private.closure_redaction_scope_v5(text)','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','private.closure_redaction_relations_v5()','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)']::text[]) x)
 or p.oid in(select oid from extra_required)
 or p.oid in(select tgfoid from pg_trigger where not tgisinternal and tgrelid in(select unnest(private.closure_redaction_relations_v5())::regclass))),
 'tables',(select jsonb_agg(jsonb_build_array(c.oid::regclass::text,c.relowner,c.relacl::text,c.relrowsecurity,c.relforcerowsecurity) order by c.oid::regclass::text)
 from pg_class c where c.relnamespace in('private'::regnamespace,'public'::regnamespace) and c.relkind in('r','p')),
 'datasetCatalog',(select jsonb_agg(jsonb_build_object('class',data_class,'relations',relations) order by data_class) from private.closure_dataset_catalog_v5),
 'rowPolicies',(select jsonb_agg(jsonb_build_object('table',c.oid::regclass::text,'name',pol.polname,'command',pol.polcmd,'permissive',pol.polpermissive,'roles',pol.polroles,'using',pg_get_expr(pol.polqual,pol.polrelid),'check',pg_get_expr(pol.polwithcheck,pol.polrelid)) order by c.oid::regclass::text,pol.polname) from pg_policy pol join pg_class c on c.oid=pol.polrelid where c.relnamespace in('private'::regnamespace,'public'::regnamespace) or c.oid='storage.objects'::regclass),
 'triggerState',(select jsonb_agg(jsonb_build_array(t.tgrelid::regclass::text,t.tgname,t.tgenabled) order by t.tgrelid::regclass::text,t.tgname)
 from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal
 and (c.relnamespace in('private'::regnamespace,'public'::regnamespace) or t.tgrelid='storage.objects'::regclass))
 )::text,'UTF8'),'sha256'),'hex')
 where not exists(select 1 from extra_required where oid is null)
 $function$;
CREATE OR REPLACE FUNCTION private.closure_source_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(private.closure_schema_digest_v5_139()||':'||private.closure_erasure_program_digest_v5()||':'||private.agreement_invalidation_surface_v1()||':'||private.agreement_voice_surface_v1()||':'||string_agg(signature||':'||md5(p.prosrc),E'\n' order by signature),'UTF8'),'sha256'),'hex')
 from unnest(array['private.data_export_descriptor(uuid,uuid)','private.data_export_lock(uuid,uuid,boolean)','private.data_export_maintenance(integer)','private.data_export_part_document(private.data_export_artifacts)','private.revoke_data_export_receipt(uuid,uuid)','public.rpc_authorize_data_export_download(uuid,uuid)','public.rpc_claim_data_export(uuid,uuid)','public.rpc_claim_data_export_cleanup(uuid,uuid)','public.rpc_complete_data_export(uuid,uuid,bigint,text)','public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','public.rpc_confirm_data_export_download(uuid,uuid)','public.rpc_fail_data_export(uuid,uuid,text,boolean)','public.rpc_get_data_export_status()','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','public.rpc_renew_data_export_lease(uuid,uuid)','public.rpc_request_data_export(text)','public.rpc_resolve_data_export_download(uuid,uuid,uuid)','private.capture_agreement_media_v5(uuid,integer,boolean)','private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)',
 'private.media_owner_protected_v5(uuid)','private.media_evidence_key_v5(uuid)','private.closure_blockers_v5(uuid)','private.resolve_media_snapshot_v5(uuid,jsonb)',
 'private.support_auth_v5(uuid)','private.support_operator_key_v5()','private.support_command_key_v5(uuid,uuid)',
 'private.support_safe_exit_v5(uuid,uuid)','private.support_operator_revision_v5(uuid)','private.support_immutable_v5()',
 'private.support_case_guard_v5()','private.support_command_document_v5(uuid,uuid)',
 'public.rpc_support_read_command_v5(uuid,uuid)','public.rpc_support_cancel_command_v5(uuid,uuid)',
 'private.support_reference_v5(uuid,jsonb)','private.support_capture_media_v5(uuid,integer,jsonb)',
 'private.support_safety_case_v5(private.safety_reports,boolean)','private.support_safety_capture_v5()','private.support_safety_closure_v5()',
 'private.support_event_document_v5(private.support_events_v5)','private.support_decision_document_v5(private.support_decisions_v5)',
 'private.support_allowed_actions_v5(private.support_cases_v5,uuid,integer)',
 'public.rpc_support_set_operator_service_v5(uuid,boolean,integer,uuid)','public.rpc_support_submit_v5(uuid,uuid,text,uuid,integer,text)',
 'public.rpc_support_capabilities_v5(uuid)','public.rpc_support_inbox_v5(uuid,text,text)',
 'public.rpc_support_detail_v5(uuid,uuid,text)','public.rpc_support_mark_read_v5(uuid,uuid,text)',
 'public.rpc_support_find_context_v5(uuid,text,uuid)','public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)',
 'public.rpc_closure_api_guard()',
 'private.agreement_photo_key_v5(uuid)','private.agreement_photo_context_v5(uuid,uuid,integer,boolean)',
 'private.agreement_photo_document_v5(private.agreement_photo_uploads_v5)','private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5)',
 'private.agreement_photo_message_guard_v5()','private.agreement_photo_link_guard_v5()','private.agreement_photo_asset_guard_v5()','private.agreement_photo_storage_guard_v5()',
 'public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_send_agreement_photo_message_v5(uuid,uuid,integer,text,text,uuid[])','public.rpc_read_agreement_photo_messages_v5(uuid,uuid,uuid[])','private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)','private.closure_redaction_relations_v5()','private.closure_erasure_media_protected_v5(uuid,text)','private.closure_erasure_agreement_protected_v5(uuid)','private.closure_erasure_scope_author_v5(uuid,integer)','private.closure_erasure_exceptions_v5(uuid)','private.closure_redaction_scope_v5(text)','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','private.closure_erasure_lock_v5(uuid)','private.closure_erasure_hard_blockers_v5(uuid)','private.closure_erasure_binding_v5()','private.closure_erasure_assert_current_v5(private.closure_executions_v5)','private.closure_erasure_progress_v5(private.closure_executions_v5)','private.closure_erasure_refresh_steps_v5(private.closure_executions_v5)','private.closure_auth_dispatched_v5(uuid)','private.closure_support_source_fence_v5(uuid,text,uuid)','public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)','public.rpc_review_account_closure_execution(uuid)','public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)','public.rpc_claim_account_closure_action_service(uuid,uuid)','public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)','public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)','public.rpc_finalize_account_closure_service(uuid,uuid)','public.rpc_read_account_closure_execution(uuid,uuid)','public.rpc_list_account_closure_work_service(integer)','public.handle_uskoci_auth_user_updated()','private.closure_assert_current_v5(private.closure_executions_v5)',
 'public.rpc_agreement_invalidation_visible_v1(uuid)','private.agreement_message_invalidate_v1()',
 'private.agreement_invalidation_cleanup_v1()','private.agreement_invalidation_surface_v1()','private.agreement_voice_key_v1(uuid)','private.agreement_voice_context_v1(uuid,uuid,integer,boolean)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_message_guard_v1()','private.agreement_voice_link_guard_v1()','private.agreement_voice_asset_guard_v1()','private.agreement_voice_storage_guard_v1()','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)','public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)','private.agreement_voice_surface_v1()','private.ai_location_context_valid(jsonb)','private.ai_location_request_hash(uuid,text,jsonb)','private.ai_location_review_matches(uuid,jsonb)','private.ai_location_turn_document(uuid,uuid,uuid)','private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)','public.rpc_ai_read_need_location_turn_v1(uuid,uuid)','public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)','public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)','private.ai_need_turn_status(uuid,uuid,uuid)','public.rpc_claim_push_transport(text)','public.rpc_begin_push_send(uuid,uuid)','public.rpc_complete_push_transport(uuid,uuid,text,text)','private.push_session_valid(uuid,uuid)','private.push_suppression(public.notification_deliveries)','private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)','public.rpc_claim_push_single_target(uuid)','public.rpc_claim_push_single_target_receipt(uuid)','private.revoke_push_single_target_v1(uuid)','private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)',
 'private.group_can_send_v5(private.group_conversations_v5,uuid)',
 'private.group_media_document_v5(private.group_media_uploads_v5)',
 'private.group_media_link_guard_v5()',
 'private.group_media_message_guard_v5()',
 'private.group_media_metadata_v5(private.group_media_uploads_v5)',
 'private.group_media_storage_guard_v5()',
 'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
 'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
 'private.initialize_auth_account_v1(uuid,boolean)',
 'private.notification_preferences_settings(public.notification_preferences)',
 'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
 'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
 'public.handle_uskoci_auth_user_created()',
 'public.rpc_agreement_mutual_cancel_v1(uuid)',
 'public.rpc_cancel_agreement(uuid,text)',
 'public.rpc_complete_google_registration_v1(uuid,boolean)',
 'public.rpc_get_notification_preferences(uuid,text)',
 'public.rpc_get_public_profile(uuid)',
 'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
 'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
 'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
 'public.rpc_read_locality_boundaries_service(text[])',
 'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
 'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
 'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
 'public.rpc_store_locality_boundary_service(text,text,text,jsonb)']) signature
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=181
$function$;
ALTER FUNCTION private.data_export_part_document(private.data_export_artifacts) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.data_export_part_document(private.data_export_artifacts) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean) TO service_role;
DO $postflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_WRONG_TARGET'; END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_READINESS_NOT_CLOSED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_blockers_v5(uuid)')
 AND md5(p.prosrc)='57a95d1a1161cc533a2acb295b9f3b28' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text[]' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='a63a5719f2c8fbae2466a888852d7aff'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.closure_blockers_v5(uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_program_digest_v5()')
 AND md5(p.prosrc)='9204f67972a136cf0939ce645292475b' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_program_digest_v5()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)')
 AND md5(p.prosrc)='23ecffcb454ce09ad1c5ff0c8de3cfeb' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_source_digest_v5()')
 AND md5(p.prosrc)='00089183e9037d21e263156a4e76bbd1' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.closure_source_digest_v5()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_descriptor(uuid,uuid)')
 AND md5(p.prosrc)='9161d0d82dbec76acade05edbf581e65' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='0b5968971621bb558cf9638902965405'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_descriptor(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_lock(uuid,uuid,boolean)')
 AND md5(p.prosrc)='01fcd1415e5d629b4df7497a23a17bd5' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='public.data_export_requests' AND p.pronargdefaults=2
 AND md5(pg_get_function_arguments(p.oid))='afd8165f02c10f48a9012d769a573258'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_lock(uuid,uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_maintenance(integer)')
 AND md5(p.prosrc)='9404a5684e4470a3532f33a28f8dd89d' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=1
 AND md5(pg_get_function_arguments(p.oid))='eee42f2dc56a7d965d786ab2a725f71f'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_maintenance(integer)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_policy_binding()')
 AND md5(p.prosrc)='c7db43a70eb279ce95b09d75088f6d19' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_policy_binding()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_projection_sha_v5()')
 AND md5(p.prosrc)='b4c0e954204449333f77a2dbe7e1652c' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_projection_sha_v5()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)')
 AND md5(p.prosrc)='3579a6e99208b3b3031560f38da87918' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='dde1336b0cee84a51b7bad410324a2b4'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.revoke_data_export_receipt(uuid,uuid)')
 AND md5(p.prosrc)='ce08864dcb43907ce9d5b11373f849e3' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='0b5968971621bb558cf9638902965405'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.revoke_data_export_receipt(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_authorize_data_export_download(uuid,uuid)')
 AND md5(p.prosrc)='22825b5b7314449ce6f66e52baca1115' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='ec3c0dd7549d066dbc8b6f6b72e25afe'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_authorize_data_export_download(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_account_closure_action_service(uuid,uuid)')
 AND md5(p.prosrc)='6eaede9bed7eea0ddfbbdb1962230c39' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='84370c79b93d7ee027f7c472f34c360f'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_account_closure_action_service(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_data_export(uuid,uuid)')
 AND md5(p.prosrc)='e756c199dc01ffd649d4dd9704acb926' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=2
 AND md5(pg_get_function_arguments(p.oid))='1133b1c6fa61f3b0157fed409041fde3'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_data_export(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_data_export_cleanup(uuid,uuid)')
 AND md5(p.prosrc)='89b9b8d1565a30e5fb8ea287f8ddce3c' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=2
 AND md5(pg_get_function_arguments(p.oid))='1133b1c6fa61f3b0157fed409041fde3'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_data_export_cleanup(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_data_export(uuid,uuid,bigint,text)')
 AND md5(p.prosrc)='6a4f9a17cc3cd31f14e412eed1263984' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='09a92b5a4e3f0c57172b2a46658612aa'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_data_export(uuid,uuid,bigint,text)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)')
 AND md5(p.prosrc)='90c59e434ce06d03399f2543053046e1' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='16cbece6f25b1d2595487a695d4eec2b'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_confirm_data_export_download(uuid,uuid)')
 AND md5(p.prosrc)='286253d57fbf131d423dfc8e713228d7' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='boolean' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='87ce43e0d409985272e384828b6fa2e0'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_confirm_data_export_download(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_fail_data_export(uuid,uuid,text,boolean)')
 AND md5(p.prosrc)='63e33be6cd2953bfe04a6fe06cde5440' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='8aff37afab01d93ca28859cef8b22888'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_fail_data_export(uuid,uuid,text,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_data_export_status()')
 AND md5(p.prosrc)='ecf0c54d28e3c3bc6b206e79acc923df' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_get_data_export_status()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_renew_data_export_lease(uuid,uuid)')
 AND md5(p.prosrc)='60a2d5c82d38c4372a88f34467c41007' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='43d7975cc43dc69c310827d71f8f3899'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_renew_data_export_lease(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_request_data_export(text)')
 AND md5(p.prosrc)='1276797dea9502ea261e2dead96ba9ff' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='4cb930d936fee50f2f88af3dd7923625'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_request_data_export(text)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_resolve_data_export_download(uuid,uuid,uuid)')
 AND md5(p.prosrc)='3a23c90cc15883cfd08ee5330f148174' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='a1c699a430de7e0fa196328d1f64a6e7'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_resolve_data_export_download(uuid,uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)')
 AND md5(p.prosrc)='bf96a8529a12393d656b19a4e9637f60' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='v' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='ae93fedf73320248b661a2d2c8e6988c'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='plpgsql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_schema_digest_v5_139()')
 AND md5(p.prosrc)='988b9d3ab9c0dc7341cd30a391184e40' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='text' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.closure_schema_digest_v5_139()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_dataset_catalog()')
 AND md5(p.prosrc)='d19c8c80c717300496ea0c64c34a6cc1' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='i' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='jsonb' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.data_export_dataset_catalog()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_ai_source_ready()')
 AND md5(p.prosrc)='24a8a72354859d4663ef30b98d0c1761' AND pg_get_userbyid(p.proowner)='postgres'
 AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
 AND p.prosecdef=true AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']
 AND p.prokind='f' AND p.provolatile='s' AND p.proparallel='u'
 AND p.proisstrict=false AND p.proretset=false AND p.proleakproof=false
 AND pg_get_function_result(p.oid)='boolean' AND p.pronargdefaults=0
 AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
 AND p.procost=100 AND p.prorows=0
 AND EXISTS(SELECT 1 FROM pg_language l WHERE l.oid=p.prolang AND l.lanname='sql')) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_SOURCE_DRIFT' USING DETAIL='private.retention_ai_source_ready()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_part_document(private.data_export_artifacts)') AND md5(p.prosrc)='012d26bd1d03f885577d419c5ace6ee7'
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}' AND p.prosecdef
 AND p.proconfig=ARRAY['search_path=pg_catalog']) THEN RAISE EXCEPTION 'LAB_EXPORT_PARTS_NEW_SOURCE_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)') AND md5(p.prosrc)='1b21eff70e2e5d424a72a86e5deaadcf'
 AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}' AND p.prosecdef
 AND p.proconfig=ARRAY['search_path=pg_catalog']) THEN RAISE EXCEPTION 'LAB_EXPORT_PARTS_NEW_SOURCE_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='data-export-artifacts' AND name=id AND NOT public
 AND file_size_limit=8388608 AND allowed_mime_types=ARRAY['application/octet-stream']) THEN
 RAISE EXCEPTION 'LAB_EXPORT_PARTS_BUCKET_DRIFT'; END IF;
END $postflight$;
COMMIT;
