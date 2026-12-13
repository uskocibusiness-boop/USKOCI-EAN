-- LAB-only reviewed candidate. No policy, paid provider, DEV or public-PROD mutation.
BEGIN READ ONLY;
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
SELECT count(*) AS existing_artifacts, count(*) FILTER(WHERE byte_length>8388608) AS large_artifacts FROM private.data_export_artifacts;
COMMIT;
