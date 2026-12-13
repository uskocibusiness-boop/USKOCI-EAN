-- REVIEW DRAFT: native retention PASS and fresh exact LAB773 preflight are required before application.
BEGIN;
SET LOCAL search_path=pg_catalog;
DO $environment$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR current_setting('server_version_num')::integer/10000<>17
  OR to_regclass('uskoci_lab.environment_marker') IS NULL
 THEN RAISE EXCEPTION 'SQL006_WRONG_LAB'; END IF;
 IF (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'SQL006_WRONG_LAB'; END IF;
END $environment$;
DO $integral_shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>773
 THEN RAISE EXCEPTION 'INTEGRAL_ROUTINE_SHAPE_DRIFT';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>169
 THEN RAISE EXCEPTION 'INTEGRAL_RELATION_SHAPE_DRIFT';END IF;
 IF current_setting('check_function_bodies')<>'on' THEN RAISE EXCEPTION 'INTEGRAL_FUNCTION_BODY_CHECKS_REQUIRED';END IF;
END $integral_shape$;
DO $integral_pins$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_location_turn_document(uuid,uuid,uuid)')
  AND md5(p.prosrc)='b6c73a1b905df8925ff476c26a163847'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ca4ae4095b5aa3d144a0fced003d6c3f'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='3ba7dc5844be00aae37bc3c78d75a6c3'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.ai_location_turn_document(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_need_turn_status(uuid,uuid,uuid)')
  AND md5(p.prosrc)='ee2ee08b805a98127427f0515c2c6b04'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='68c05b5edd5265cd6a8782762321af56'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='94ab62337fc8f8c53aa706358bae7ed9'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.ai_need_turn_status(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_task_review_immutable()')
  AND md5(p.prosrc)='54bfc8e4ce0c8fb732897bff5926eeed'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='1d8a898da488db23c65c7debd9c0ebfb'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.ai_task_review_immutable()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.claim_retention_job(uuid)')
  AND md5(p.prosrc)='4888ae9195e7732cf81a24d649723db8'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='04653994ee00e5ed734132cc9c0bdc0a'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='33ac4cedaf477bad24053517d9a154e5'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.claim_retention_job(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_binding_v5()')
  AND md5(p.prosrc)='4c0b3152eeb1a42441eb534554ab6355'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='36c7ad59ca022c85a9abee2f7e0d3aec') THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_binding_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_blockers_v5(uuid)')
  AND md5(p.prosrc)='57a95d1a1161cc533a2acb295b9f3b28'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c70a308100f8124d9c526233f55286c5'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='text[]'
  AND md5(pg_get_function_arguments(p.oid))='a63a5719f2c8fbae2466a888852d7aff'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_blockers_v5(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_binding_v5()')
  AND md5(p.prosrc)='d6d7e7f6f108fff45a4df5126949fa04'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='6c1b9fa576fcba9754f19be2ecdf0fb5') THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_binding_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_program_digest_v5()')
  AND md5(p.prosrc)='6d884c4048ce596a1d7ccb2e779fed32'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='4b0d4060c6392019afd5e0fb45ec5bff'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_program_digest_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)')
  AND md5(p.prosrc)='114d3b099d5141f465985b6066a0bd9c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='0cc38408b9d0c7e38ad637b04eac8fc2'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_relations_v5()')
  AND md5(p.prosrc)='e818295e22b8bd67157f985230bfcd95'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='4eb076e12dfe4e8c61e61d7c734e61ad'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text[]'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_relations_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_scope_v5(text)')
  AND md5(p.prosrc)='5d08d3f89406f81eab1d92745a98c119'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='0d763efc2315318b08fc1d67b0dd287e'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d0584cba9f7db3ca0129712839ff7ab2'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_scope_v5(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_schema_digest_v5_139()')
  AND md5(p.prosrc)='988b9d3ab9c0dc7341cd30a391184e40'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='5165a1c4787401db76b0a5cc894731e0'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_schema_digest_v5_139()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_source_digest_v5()')
  AND md5(p.prosrc)='f96789aa80b4cdf6121c1b0ec8da33cb'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='8a0135e041cc570e688e753475842447'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_source_digest_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)')
  AND md5(p.prosrc)='a59e63ce33eee55244a2a3807a4fa626'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='f66f1239ac0b967f1b1ac36bab3a9631'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_dataset_catalog()')
  AND md5(p.prosrc)='d19c8c80c717300496ea0c64c34a6cc1'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='726a36c84e1351d16a526ca3f3793e55'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_dataset_catalog()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_descriptor(uuid,uuid)')
  AND md5(p.prosrc)='9161d0d82dbec76acade05edbf581e65'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c8204bbca9f6206708b8f883ffac5ed7'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='0b5968971621bb558cf9638902965405'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_descriptor(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_lock(uuid,uuid,boolean)')
  AND md5(p.prosrc)='01fcd1415e5d629b4df7497a23a17bd5'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='6b458ec41e1fdfe827e6f8a9e5ae8042'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=2
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='public.data_export_requests'
  AND md5(pg_get_function_arguments(p.oid))='afd8165f02c10f48a9012d769a573258'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_lock(uuid,uuid,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_maintenance(integer)')
  AND md5(p.prosrc)='95448ab2792ff3ff1929c39c33166993'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='2940da7f1dda6bd525e6eba4ca226405'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='eee42f2dc56a7d965d786ab2a725f71f'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_maintenance(integer)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_policy_binding()')
  AND md5(p.prosrc)='c7db43a70eb279ce95b09d75088f6d19'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='31cbd5894731a788c035acd73fd8b6c4'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_policy_binding()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_projection_sha_v5()')
  AND md5(p.prosrc)='b4c0e954204449333f77a2dbe7e1652c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='2c94b84a9d00dbc9a6d08c8cd47a8c21'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_projection_sha_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)')
  AND md5(p.prosrc)='3579a6e99208b3b3031560f38da87918'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='b0bcd22c8733b2c734e05685f24700f0'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='dde1336b0cee84a51b7bad410324a2b4'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.dispatch_match_fact_capture_v1()')
  AND md5(p.prosrc)='c626a23138a7172a9c2accdbdd3d325a'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='b4e2ee610203d1fec04287af51ec63aa'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.dispatch_match_fact_capture_v1()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.edge_worker_tick_v5(timestamp with time zone)')
  AND md5(p.prosrc)='7d03dc2c31a629785b5f222786bf4dd9'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c6b2cf8d36c802efe40cab630b0efdb9'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='c699db0922e2afe451babe22eed336ac'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.edge_worker_tick_v5(timestamp with time zone)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.execute_retention_job(uuid,uuid)')
  AND md5(p.prosrc)='2842dd02281aa105962a323bd0cd9a86'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='87fae594af1e9c1f86991c100819407c'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='99a69588c16da7abd5bed7ec0cf4762e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.execute_retention_job(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_ai_fact_schema()')
  AND md5(p.prosrc)='58c5a40f731b3aef845691668ec1f2d4'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='bed688638896a53573132af845a54eb2'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_ai_fact_schema()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_ai_fact_write()')
  AND md5(p.prosrc)='f9972cfc47af0358a9f4f03c2e43fe63'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='514f47ceede169dbf0279e5bf1e8f364'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_ai_fact_write()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_media_evidence_asset_v5()')
  AND md5(p.prosrc)='3c07e648ae3aebe3a5bbc4cfd7f365ed'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='53f453283b48934e997115d66c49adf0'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_media_evidence_asset_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_need_edit_base_marker()')
  AND md5(p.prosrc)='a88fa97fe58cab5b374d99eb9ee2c9af'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='903f80c9b2ac6f65cb20a2aa5c423d89'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_need_edit_base_marker()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_need_write()')
  AND md5(p.prosrc)='851e954a95285d561cf263abf523012a'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='d5c2a3a832642225d42763b1773d7987'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_need_write()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_profile_write()')
  AND md5(p.prosrc)='c6abad78fff1d354e858512dc5627a1d'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cd040e6e6282cdaa99971867f66c494f'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_profile_write()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_remaining_search_close_fields()')
  AND md5(p.prosrc)='ce59ad1cdee98518950e289aa5c329a4'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='3f8cded2ed60affbe7e3f7ba1a7c3b05'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_remaining_search_close_fields()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_retention_ai_origin()')
  AND md5(p.prosrc)='f378d9640f366416fc277a4753ec5fe4'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cbaa2a0ca12bcf431bd61cea7be01d78'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_retention_ai_origin()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.media_refs_ready(uuid,text[])')
  AND md5(p.prosrc)='8ea1151e0da7f885daaa3f422fe618fa'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cae65e78fd1324f5a1de9ef71d67b52d'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='5adc96baee99fad5c6715abcee303469'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.media_refs_ready(uuid,text[])';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.media_write_task_refs(public.ai_conversations,text[])')
  AND md5(p.prosrc)='fc5cdbf6500529daa8e9d694360f2ec9'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ba055b838caec44fd1425cb7e05ca65a'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='void'
  AND md5(pg_get_function_arguments(p.oid))='219cefb669b06af07a9308ce0be8b06c'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.media_write_task_refs(public.ai_conversations,text[])';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.push_suppression(public.notification_deliveries)')
  AND md5(p.prosrc)='8404411a7c856627ece2c28f5b3cc350'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='a2b177bde20eecef405892a39e247f30') THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.push_suppression(public.notification_deliveries)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.reject_need_publication_decision_mutation()')
  AND md5(p.prosrc)='b0885f470325a6f9aa36900e75bfe355'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='45e629031b73b572efcfba50948b3183'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.reject_need_publication_decision_mutation()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_ai_source_ready()')
  AND md5(p.prosrc)='24a8a72354859d4663ef30b98d0c1761'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c8de604af7087b8a83a711df88eff371'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_ai_source_ready()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_execution_binding()')
  AND md5(p.prosrc)='24adda1c25a113b458c0209cdf91065a'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c04a26e2707913990c4a1d74bb17e49f'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_execution_binding()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_maintenance(integer)')
  AND md5(p.prosrc)='ceee19079bba714fd2b02b438c7eac86'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c74e0db537eb4fe9ebb6e41fd4a69244'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='eee42f2dc56a7d965d786ab2a725f71f'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_maintenance(integer)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.revoke_data_export_receipt(uuid,uuid)')
  AND md5(p.prosrc)='b82aa0230c4cd57e9c3aca39eb8412e7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='02e4bddfa04261917016558f6b1971db'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='0b5968971621bb558cf9638902965405'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.revoke_data_export_receipt(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.set_updated_at()')
  AND md5(p.prosrc)='d2ba7342ae061b491b5ec4bb74fb81c4'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='e137434a4d058542d12ff640326bf6cb'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.set_updated_at()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.support_capture_media_v5(uuid,integer,jsonb)')
  AND md5(p.prosrc)='ad74c4fb596f2dadd5e9df18283e0e7f'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='4ef441d70ef89b9dd84725a7f166890f'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='void'
  AND md5(pg_get_function_arguments(p.oid))='b4a259c559282b02e8c0291b7d5648ad'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='private.support_capture_media_v5(uuid,integer,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_ai_need_review_v2(uuid)')
  AND md5(p.prosrc)='1e6b3f195bb47e09a7bb7887f087b9cd'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='7bc5907f46f15a637817e5c244a74651'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_ai_need_review_v2(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_authorize_data_export_download(uuid,uuid)')
  AND md5(p.prosrc)='22825b5b7314449ce6f66e52baca1115'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='71105d7d888ed5a564bf78727d975234'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='ec3c0dd7549d066dbc8b6f6b72e25afe'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_authorize_data_export_download(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_account_closure_action_service(uuid,uuid)')
  AND md5(p.prosrc)='77cfe95fb38a5008131ec667f6519810'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='bc055eaf4aae16f5621287318e56ed62'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='84370c79b93d7ee027f7c472f34c360f'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_account_closure_action_service(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_data_export(uuid,uuid)')
  AND md5(p.prosrc)='10f6b04f90bd008cd95ede956c1eedb7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='be3be2ec7a260fea8d149e02bdd6e7ab'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=2
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='1133b1c6fa61f3b0157fed409041fde3'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_data_export(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_data_export_cleanup(uuid,uuid)')
  AND md5(p.prosrc)='9d4ff0a063106235761626263f005cfd'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='05ba32f7b165c4ef562cae63b6fc18d8'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=2
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='1133b1c6fa61f3b0157fed409041fde3'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_data_export_cleanup(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_data_export(uuid,uuid,bigint,text)')
  AND md5(p.prosrc)='daabd6980eadec386d900078b5263b2c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='e2ccc1df6d7c1671cff562d0b88a91a3'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='09a92b5a4e3f0c57172b2a46658612aa'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_data_export(uuid,uuid,bigint,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)')
  AND md5(p.prosrc)='1a922ab9e75a15db8faf2b380f330777'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='34e50148d10b3eb4451bf53be01b41fb'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='16cbece6f25b1d2595487a695d4eec2b'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_confirm_data_export_download(uuid,uuid)')
  AND md5(p.prosrc)='286253d57fbf131d423dfc8e713228d7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='e09eee28c47ff9e40f745649cdb088fe'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='87ce43e0d409985272e384828b6fa2e0'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_confirm_data_export_download(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_fail_data_export(uuid,uuid,text,boolean)')
  AND md5(p.prosrc)='dda6e789d66e2dbdbe99cf437fd46537'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='f3cdb6b5abb7667848827d68eac58bf1'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='8aff37afab01d93ca28859cef8b22888'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_fail_data_export(uuid,uuid,text,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')
  AND md5(p.prosrc)='bde34d16e4abcddabf545b7eb21046a8'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='45264355e10702f7db6b727878099ae4'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_ai_confirmed_pin_state(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_data_export_status()')
  AND md5(p.prosrc)='ecf0c54d28e3c3bc6b206e79acc923df'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='026205e5e77b85ab975845b9ae731736'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_data_export_status()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_need_location_review(uuid)')
  AND md5(p.prosrc)='8ae51c72e19c5ba1e7dc719146062605'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='2059457f12dcf833875e6cfcf8e178bc'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_need_location_review(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_retention_execution_status()')
  AND md5(p.prosrc)='6ca839739111fa16ab18fa01f503a834'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='a3db652a1044053ba982fdb24fbf9f50'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_retention_execution_status()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)')
  AND md5(p.prosrc)='f7e9160f6467549680dfc7633315c41c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='874c24def907a1dfeda4831e502c7c8d') THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)')
  AND md5(p.prosrc)='37c01cd28eb1f97eb4b3f1c610787f9c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='a1094b2edadd41b98ec6182024cb08be') THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)')
  AND md5(p.prosrc)='beb50b98627e9d83ac5b17b8288b63d7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='811b63e3f8276b77122a8d87fefda45d') THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_read_task(uuid)')
  AND md5(p.prosrc)='32b21c7c2dfff6d9f1a3a6448687de22'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='981bd828f6f02a7068f0f0024dc64c60'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='1f8e42b207c2f299d6eb8f4e9c0fb794'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_read_task(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)')
  AND md5(p.prosrc)='567d2d33a4b6f1cec57b1b99c0fc81d7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='4f6629cbd1d9d3b33594a28e29af7e8c'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=5
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='b00df68017af4bf08878c3cc7968e674'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_renew_data_export_lease(uuid,uuid)')
  AND md5(p.prosrc)='1e57fb6da9412b1d40a09a324164a03c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c7915a2f01244838cd30bc8571003fba'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='43d7975cc43dc69c310827d71f8f3899'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_renew_data_export_lease(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_request_data_export(text)')
  AND md5(p.prosrc)='1276797dea9502ea261e2dead96ba9ff'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='18b93809f994d2dce6a9e097af96d99d'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='4cb930d936fee50f2f88af3dd7923625'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_request_data_export(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_resolve_data_export_download(uuid,uuid,uuid)')
  AND md5(p.prosrc)='784675d211635f66518e86e0e0629fe8'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='f2c423ce7d6d0315a101201b897aa04e'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='a1c699a430de7e0fa196328d1f64a6e7'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_resolve_data_export_download(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)')
  AND md5(p.prosrc)='e2755ce19088aa0ceb20a07d78b65f31'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='5e713e6c8ca3febbc6072e67385c4918'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='ae93fedf73320248b661a2d2c8e6988c'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)')
  AND md5(p.prosrc)='6ef68d66a3757f2171f84fe69ba719c1'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='bcf6614534775ff118b8a0c905d38d95') THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)')
  AND md5(p.prosrc)='84798e203eab301fb84f85091cd6bb76'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='58cae721504111f202d8d0cc3faadf1a') THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)')
  AND md5(p.prosrc)='1e7dc99ab6a175643c5862d89693c40b'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='811be5774e6ba0f7ee25f2c52ed9a184') THEN RAISE EXCEPTION 'INTEGRAL_PREIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)';END IF;
END $integral_pins$;
DO $integral_absent$ BEGIN
 IF to_regprocedure('private.claim_need_retention_job(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.data_export_part_document(private.data_export_artifacts)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.execute_need_retention_job(uuid,uuid)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_assert_media_path_available(text)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_account_held(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_binding()') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_candidate(uuid,timestamp with time zone)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_conversation_held(uuid,uuid)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_conversations(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_ids(jsonb,text)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_media_exclusive(uuid,uuid)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_patch(text,jsonb,text)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_relations()') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_row_blocker(private.retention_jobs,text,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_scope(text)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_scope_snapshot(uuid,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_need_terminal_clock()') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_storage_path_retired(text)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('private.retention_storage_write_fence()') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('public.rpc_claim_retention_storage_action_service()') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('rls_private.retention_need_source_visible(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_NEW_ROUTINE_PRESENT';END IF;
END $integral_absent$;
DO $integral_pending$ BEGIN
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

 IF to_regclass('private.retention_storage_actions') IS NOT NULL OR EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.needs'::regclass AND NOT attisdropped AND attname IN('retention_terminal_at','retention_terminal_clock_source','retention_location_erased_at','retention_content_erased_at')) THEN RAISE EXCEPTION 'INTEGRAL_RETENTION_ALREADY_PRESENT';END IF;
END $integral_pending$;
DO $integral_reference$ BEGIN IF (SELECT jsonb_agg(to_jsonb(t) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 t) IS DISTINCT FROM (SELECT jsonb_agg(v ORDER BY v->>'data_class') FROM jsonb_array_elements('[
  {
    "relations": [
      "public.app_accounts"
    ],
    "data_class": "ACCOUNT_IDENTITY"
  },
  {
    "relations": [
      "public.agreements",
      "public.agreement_versions",
      "public.agreement_change_proposals",
      "public.agreement_execution",
      "private.connection_activations",
      "private.group_conversations_v5",
      "private.group_memberships_v5"
    ],
    "data_class": "AGREEMENT_CORE"
  },
  {
    "relations": [
      "public.agreement_messages",
      "private.group_messages_v5",
      "private.group_message_visibility_v5",
      "public.agreement_invalidations_v1"
    ],
    "data_class": "AGREEMENT_MESSAGES"
  },
  {
    "relations": [
      "private.agreement_reviews",
      "private.agreement_review_comments_v1"
    ],
    "data_class": "AGREEMENT_REVIEWS"
  },
  {
    "relations": [
      "public.ai_conversations",
      "public.ai_messages",
      "public.ai_structured_facts",
      "public.ai_action_proposals",
      "private.ai_task_reviews",
      "private.worker_ai_sessions",
      "private.worker_ai_turns",
      "private.worker_ai_reviews",
      "private.work_taxonomy_gemini_turn_hints_v1",
      "private.classification_turn_hints",
      "private.ai_task_review_pre_evaluations",
      "private.ai_confirmed_pin_pending",
      "private.ai_confirmed_pin_results"
    ],
    "data_class": "AI_VOLATILE"
  },
  {
    "relations": [
      "private.marketplace_audit_log",
      "public.user_activity_events",
      "private.account_blocks",
      "private.safety_reports",
      "private.retention_holds",
      "private.retention_jobs",
      "private.ai_test_accounts_v5",
      "private.ai_test_reservations_v5",
      "private.support_cases_v5",
      "private.support_events_v5",
      "private.support_decisions_v5",
      "private.support_appeals_v5",
      "private.support_evidence_v5",
      "private.support_operator_grants_v5",
      "private.support_operator_audit_v5",
      "private.ai_test_usage_v5",
      "private.account_lineage_v5",
      "private.account_lineage_events_v5"
    ],
    "data_class": "AUDIT_SECURITY_LOGS"
  },
  {
    "relations": [
      "private.need_draft_save_commands",
      "private.need_edit_commands",
      "private.need_publish_commands",
      "private.need_publication_decisions",
      "private.response_submit_commands",
      "private.response_withdraw_commands",
      "private.response_revision_resolution_commands",
      "private.selection_commands",
      "private.remaining_search_close_commands",
      "private.requester_identity_commands",
      "private.preselection_qa_commands",
      "private.ai_need_open_commands",
      "private.ai_need_turn_commands",
      "private.ai_task_review_commands",
      "private.worker_ai_saves",
      "private.account_block_commands",
      "private.account_closure_requests",
      "private.account_closure_commands",
      "public.data_export_requests",
      "private.data_export_artifacts",
      "private.closure_executions_v5",
      "private.closure_actions_v5",
      "private.closure_start_commands_v5",
      "private.qa_ai_commands",
      "private.agreement_location_commands",
      "private.support_commands_v5",
      "private.support_grant_commands_v5",
      "private.closure_redaction_certificate_v5",
      "private.closure_redaction_steps_v5",
      "private.closure_scope_sources_v5",
      "private.work_taxonomy_admissions_v1",
      "private.work_taxonomy_review_batches_v1",
      "private.work_taxonomy_need_bindings_v1",
      "private.work_taxonomy_worker_bindings_v1",
      "private.response_decline_commands",
      "private.retention_scan_cursors"
    ],
    "data_class": "COMMAND_LEDGERS"
  },
  {
    "relations": [
      "public.account_legal_acceptance_events"
    ],
    "data_class": "LEGAL_CONSENT"
  },
  {
    "relations": [
      "private.owned_media_assets",
      "private.agreement_media_snapshots_v5",
      "private.media_evidence_refs_v5",
      "private.media_evidence_gaps_v5",
      "private.agreement_photo_uploads_v5",
      "private.agreement_voice_uploads_v1",
      "private.group_media_uploads_v5"
    ],
    "data_class": "MEDIA_OBJECTS"
  },
  {
    "relations": [
      "public.needs",
      "public.need_requirement_details",
      "private.need_revision_events",
      "private.need_fact_registry",
      "private.work_taxonomy_need_skills",
      "private.work_taxonomy_need_snapshots"
    ],
    "data_class": "NEED_PUBLIC"
  },
  {
    "relations": [
      "public.need_sensitive",
      "public.need_geography",
      "public.access_grants",
      "private.agreement_location_points",
      "private.geo_privacy_20261121_preimage"
    ],
    "data_class": "NEED_SENSITIVE"
  },
  {
    "relations": [
      "public.notification_preferences",
      "public.notification_deliveries",
      "public.notification_push_devices",
      "public.notification_push_attempts",
      "public.opportunity_deliveries",
      "public.dispatch_rounds",
      "private.dispatch_schedule",
      "private.support_read_markers_v5"
    ],
    "data_class": "NOTIFICATION_DELIVERY"
  },
  {
    "relations": [
      "private.preselection_qa_questions",
      "private.preselection_qa_answer_versions",
      "private.preselection_qa_materiality_decisions",
      "private.preselection_qa_policy_decisions"
    ],
    "data_class": "PRESELECTION_QA"
  },
  {
    "relations": [
      "public.app_profiles",
      "public.worker_match_preferences",
      "private.worker_calendar_events",
      "private.worker_calendar_serialization",
      "private.work_taxonomy_related_acceptances",
      "private.taxonomy_confirmed_worker_modes_v1",
      "private.work_taxonomy_worker_capabilities",
      "private.worker_execution_mode_choices",
      "private.agreement_personal_periods",
      "private.provider_capacity_declarations_v1"
    ],
    "data_class": "PROFILE_DATA"
  },
  {
    "relations": [
      "public.marketplace_responses",
      "public.marketplace_response_versions",
      "private.response_application_snapshots",
      "public.need_selections"
    ],
    "data_class": "RESPONSES_SELECTION"
  }
]
'::jsonb) v) THEN RAISE EXCEPTION 'INTEGRAL_REFERENCE_PREIMAGE_DRIFT';END IF;END $integral_reference$;
DO $integral_ledger_pre$ BEGIN IF EXISTS(SELECT 1 FROM supabase_migrations.schema_migrations WHERE name='terminal_task_retention_integral_20261213') THEN RAISE EXCEPTION 'INTEGRAL_LEDGER_ALREADY_PRESENT';END IF;END $integral_ledger_pre$;
SELECT jsonb_build_object('phase','INITIAL_773','expectedRoutineCount',773,'expectedRelationCount',169,'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),'retentionAiSourceReady',private.retention_ai_source_ready(),'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL,'checkFunctionBodies',current_setting('check_function_bodies'));

-- Original reviewed SQL006 forward, outer transaction only removed.
-- SQL-006. LAB fvyqqudqvizjrxaflhex only. DEV is read-only.
-- No business writer, command journal, legal policy or readiness pin changes.
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL search_path=pg_catalog;
DO $environment$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR current_setting('server_version_num')::integer/10000<>17
  OR to_regclass('uskoci_lab.environment_marker') IS NULL
 THEN RAISE EXCEPTION 'SQL006_WRONG_LAB'; END IF;
 IF (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'SQL006_WRONG_LAB'; END IF;
END $environment$;
LOCK TABLE private.closure_source_v5,private.closure_erasure_source_v5,private.closure_executions_v5 IN SHARE ROW EXCLUSIVE MODE;
DO $preflight$ BEGIN
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
  OR EXISTS(SELECT 1 FROM private.closure_source_v5)
  OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
  OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
  OR EXISTS(SELECT 1 FROM private.account_closure_requests WHERE state IN ('READY','EXECUTING','FAILED'))
 THEN RAISE EXCEPTION 'SQL006_R10_GATES_NOT_CLOSED'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.closure_binding_v5()","definition_md5":"36c7ad59ca022c85a9abee2f7e0d3aec","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_erasure_binding_v5()","definition_md5":"6c1b9fa576fcba9754f19be2ecdf0fb5","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_erasure_program_digest_v5()","definition_md5":"4b0d4060c6392019afd5e0fb45ec5bff","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_schema_digest_v5_139()","definition_md5":"5165a1c4787401db76b0a5cc894731e0","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_source_digest_v5()","definition_md5":"8a0135e041cc570e688e753475842447","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.data_export_policy_binding()","definition_md5":"31cbd5894731a788c035acd73fd8b6c4","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.push_suppression(public.notification_deliveries)","definition_md5":"a2b177bde20eecef405892a39e247f30","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.retention_ai_source_ready()","definition_md5":"c8de604af7087b8a83a711df88eff371","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.retention_execution_binding()","definition_md5":"c04a26e2707913990c4a1d74bb17e49f","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)","definition_md5":"874c24def907a1dfeda4831e502c7c8d","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)","definition_md5":"a1094b2edadd41b98ec6182024cb08be","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"signature":"public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)","definition_md5":"811b63e3f8276b77122a8d87fefda45d","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"signature":"public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)","definition_md5":"bcf6614534775ff118b8a0c905d38d95","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}"},{"signature":"public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)","definition_md5":"58cae721504111f202d8d0cc3faadf1a","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"signature":"public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)","definition_md5":"811be5774e6ba0f7ee25f2c52ed9a184","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"}]'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
  WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM x->>'definition_md5'
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x->>'owner' OR p.proacl::text IS DISTINCT FROM x->>'acl')
 THEN RAISE EXCEPTION 'SQL006_PREIMAGE_DRIFT'; END IF;
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '2ebabe721cbb92bf9ea7a57985d9a45574b73c60e9c176495df894dbb76cd01c'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM 'bc738509b0c85c9c933acb085ce8f22c25e163ee625c06291e4701b33c222445'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '91171275dc809a537dd2446bfdbd2ab4682bf9ec73b9797ba973f056642aca84'
 THEN RAISE EXCEPTION 'SQL006_R10_DIGEST_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM pg_depend WHERE refclassid='pg_proc'::regclass AND refobjid IN (to_regprocedure('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)'),to_regprocedure('public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)'),to_regprocedure('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)'),to_regprocedure('public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)')))
  OR EXISTS(SELECT 1 FROM cron.job WHERE command ~ '\mrpc_(submit_response|read_response_submit_result)(_with_capacity_v1)?\M')
  OR EXISTS(SELECT 1 FROM pg_proc WHERE prosrc ~ '\mrpc_(submit_response|read_response_submit_result)(_with_capacity_v1)?\M' AND oid NOT IN (to_regprocedure('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)'),to_regprocedure('public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)'),to_regprocedure('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)'),to_regprocedure('public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)'),to_regprocedure('private.closure_erasure_program_digest_v5()'),to_regprocedure('private.push_suppression(public.notification_deliveries)')))
 THEN RAISE EXCEPTION 'SQL006_UNREVIEWED_CALLER'; END IF;
END $preflight$;
-- BEGIN SQL006 CHANGE
CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[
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
DROP FUNCTION public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text);
DROP FUNCTION public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer);
DROP FUNCTION public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text);
DROP FUNCTION public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer);
-- END SQL006 CHANGE
DO $postflight$ BEGIN
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
  OR EXISTS(SELECT 1 FROM private.closure_source_v5)
  OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
  OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
  OR EXISTS(SELECT 1 FROM private.account_closure_requests WHERE state IN ('READY','EXECUTING','FAILED'))
 THEN RAISE EXCEPTION 'SQL006_R10_GATES_NOT_CLOSED'; END IF;
 IF to_regprocedure('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)') IS NOT NULL OR to_regprocedure('public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)') IS NOT NULL OR to_regprocedure('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)') IS NOT NULL OR to_regprocedure('public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)') IS NOT NULL THEN RAISE EXCEPTION 'SQL006_RETIRED_FUNCTION_PRESENT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.closure_binding_v5()","definition_md5":"36c7ad59ca022c85a9abee2f7e0d3aec","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_erasure_binding_v5()","definition_md5":"6c1b9fa576fcba9754f19be2ecdf0fb5","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_schema_digest_v5_139()","definition_md5":"5165a1c4787401db76b0a5cc894731e0","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_source_digest_v5()","definition_md5":"8a0135e041cc570e688e753475842447","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.data_export_policy_binding()","definition_md5":"31cbd5894731a788c035acd73fd8b6c4","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.push_suppression(public.notification_deliveries)","definition_md5":"a2b177bde20eecef405892a39e247f30","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.retention_ai_source_ready()","definition_md5":"c8de604af7087b8a83a711df88eff371","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.retention_execution_binding()","definition_md5":"c04a26e2707913990c4a1d74bb17e49f","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)","definition_md5":"811b63e3f8276b77122a8d87fefda45d","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"signature":"public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)","definition_md5":"811be5774e6ba0f7ee25f2c52ed9a184","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"signature":"private.closure_erasure_program_digest_v5()","definition_md5":"3bee3afe46330eec5c0dd795f8cf8795","owner":"postgres","acl":"{postgres=X/postgres}"}]'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
  WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM x->>'definition_md5'
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x->>'owner' OR p.proacl::text IS DISTINCT FROM x->>'acl')
 THEN RAISE EXCEPTION 'SQL006_POSTIMAGE_DRIFT'; END IF;
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '2ebabe721cbb92bf9ea7a57985d9a45574b73c60e9c176495df894dbb76cd01c'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '449fb49d3063be004adc6b8852f0b958c5c46ebddb0080014e3207e47512003d'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '63ce6a46dfe1bdeccff2797050811b5a1ce379e02e2fefa89dcb703c310d6798'
 THEN RAISE EXCEPTION 'SQL006_R10_DIGEST_DRIFT'; END IF;
END $postflight$;
SET LOCAL check_function_bodies=on;
DO $integral_shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>769
 THEN RAISE EXCEPTION 'INTEGRAL_ROUTINE_SHAPE_DRIFT';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>169
 THEN RAISE EXCEPTION 'INTEGRAL_RELATION_SHAPE_DRIFT';END IF;
 IF current_setting('check_function_bodies')<>'on' THEN RAISE EXCEPTION 'INTEGRAL_FUNCTION_BODY_CHECKS_REQUIRED';END IF;
END $integral_shape$;
SELECT jsonb_build_object('phase','SQL006_769','expectedRoutineCount',769,'expectedRelationCount',169,'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),'retentionAiSourceReady',private.retention_ai_source_ready(),'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL,'checkFunctionBodies',current_setting('check_function_bodies'));

-- Original reviewed WI70 forward, outer transaction only removed.
-- LAB-only reviewed candidate. No policy, paid provider, DEV or public-PROD mutation.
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
DO $integral_shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>771
 THEN RAISE EXCEPTION 'INTEGRAL_ROUTINE_SHAPE_DRIFT';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>169
 THEN RAISE EXCEPTION 'INTEGRAL_RELATION_SHAPE_DRIFT';END IF;
 IF current_setting('check_function_bodies')<>'on' THEN RAISE EXCEPTION 'INTEGRAL_FUNCTION_BODY_CHECKS_REQUIRED';END IF;
END $integral_shape$;
SELECT jsonb_build_object('phase','WI70_771','expectedRoutineCount',771,'expectedRelationCount',169,'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),'retentionAiSourceReady',private.retention_ai_source_ready(),'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL,'checkFunctionBodies',current_setting('check_function_bodies'));

-- Original reviewed O10 forward, outer transaction only removed.
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'NEED_RETENTION_WRONG_TARGET';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'NEED_RETENTION_REQUIRES_UNBOUND_SOURCE';END IF;
END $target$;
DO $pins$ BEGIN
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_location_turn_document(uuid,uuid,uuid)') AND md5(p.prosrc)='b6c73a1b905df8925ff476c26a163847' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='3ba7dc5844be00aae37bc3c78d75a6c3') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.ai_location_turn_document(uuid,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_need_turn_status(uuid,uuid,uuid)') AND md5(p.prosrc)='ee2ee08b805a98127427f0515c2c6b04' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=false AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='94ab62337fc8f8c53aa706358bae7ed9') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.ai_need_turn_status(uuid,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_task_review_immutable()') AND md5(p.prosrc)='54bfc8e4ce0c8fb732897bff5926eeed' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=false AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.ai_task_review_immutable()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.claim_retention_job(uuid)') AND md5(p.prosrc)='4888ae9195e7732cf81a24d649723db8' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=1 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='33ac4cedaf477bad24053517d9a154e5') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.claim_retention_job(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_program_digest_v5()') AND md5(p.prosrc)='9204f67972a136cf0939ce645292475b' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_program_digest_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)') AND md5(p.prosrc)='23ecffcb454ce09ad1c5ff0c8de3cfeb' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_relations_v5()') AND md5(p.prosrc)='e818295e22b8bd67157f985230bfcd95' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='i' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text[]' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_relations_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_scope_v5(text)') AND md5(p.prosrc)='5d08d3f89406f81eab1d92745a98c119' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='i' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d0584cba9f7db3ca0129712839ff7ab2') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_scope_v5(text)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_schema_digest_v5_139()') AND md5(p.prosrc)='988b9d3ab9c0dc7341cd30a391184e40' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_schema_digest_v5_139()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_source_digest_v5()') AND md5(p.prosrc)='00089183e9037d21e263156a4e76bbd1' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_source_digest_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)') AND md5(p.prosrc)='a59e63ce33eee55244a2a3807a4fa626' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_dataset_catalog()') AND md5(p.prosrc)='d19c8c80c717300496ea0c64c34a6cc1' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='i' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.data_export_dataset_catalog()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)') AND md5(p.prosrc)='3579a6e99208b3b3031560f38da87918' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='dde1336b0cee84a51b7bad410324a2b4') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.dispatch_match_fact_capture_v1()') AND md5(p.prosrc)='c626a23138a7172a9c2accdbdd3d325a' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.dispatch_match_fact_capture_v1()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.edge_worker_tick_v5(timestamp with time zone)') AND md5(p.prosrc)='7d03dc2c31a629785b5f222786bf4dd9' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=1 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='c699db0922e2afe451babe22eed336ac') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.edge_worker_tick_v5(timestamp with time zone)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.execute_retention_job(uuid,uuid)') AND md5(p.prosrc)='2842dd02281aa105962a323bd0cd9a86' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='99a69588c16da7abd5bed7ec0cf4762e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.execute_retention_job(uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_ai_fact_schema()') AND md5(p.prosrc)='58c5a40f731b3aef845691668ec1f2d4' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_ai_fact_schema()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_ai_fact_write()') AND md5(p.prosrc)='f9972cfc47af0358a9f4f03c2e43fe63' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_ai_fact_write()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_media_evidence_asset_v5()') AND md5(p.prosrc)='3c07e648ae3aebe3a5bbc4cfd7f365ed' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_media_evidence_asset_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_need_edit_base_marker()') AND md5(p.prosrc)='a88fa97fe58cab5b374d99eb9ee2c9af' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_need_edit_base_marker()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_need_write()') AND md5(p.prosrc)='851e954a95285d561cf263abf523012a' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_need_write()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_profile_write()') AND md5(p.prosrc)='c6abad78fff1d354e858512dc5627a1d' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_profile_write()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_remaining_search_close_fields()') AND md5(p.prosrc)='ce59ad1cdee98518950e289aa5c329a4' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_remaining_search_close_fields()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_retention_ai_origin()') AND md5(p.prosrc)='f378d9640f366416fc277a4753ec5fe4' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_retention_ai_origin()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.media_refs_ready(uuid,text[])') AND md5(p.prosrc)='8ea1151e0da7f885daaa3f422fe618fa' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='boolean' AND md5(pg_get_function_arguments(p.oid))='5adc96baee99fad5c6715abcee303469') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.media_refs_ready(uuid,text[])';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.media_write_task_refs(public.ai_conversations,text[])') AND md5(p.prosrc)='fc5cdbf6500529daa8e9d694360f2ec9' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='void' AND md5(pg_get_function_arguments(p.oid))='219cefb669b06af07a9308ce0be8b06c') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.media_write_task_refs(public.ai_conversations,text[])';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.reject_need_publication_decision_mutation()') AND md5(p.prosrc)='b0885f470325a6f9aa36900e75bfe355' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.reject_need_publication_decision_mutation()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_ai_source_ready()') AND md5(p.prosrc)='24a8a72354859d4663ef30b98d0c1761' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='boolean' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.retention_ai_source_ready()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_execution_binding()') AND md5(p.prosrc)='24adda1c25a113b458c0209cdf91065a' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.retention_execution_binding()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_maintenance(integer)') AND md5(p.prosrc)='ceee19079bba714fd2b02b438c7eac86' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=1 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='eee42f2dc56a7d965d786ab2a725f71f') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.retention_maintenance(integer)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.set_updated_at()') AND md5(p.prosrc)='d2ba7342ae061b491b5ec4bb74fb81c4' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=false AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.set_updated_at()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.support_capture_media_v5(uuid,integer,jsonb)') AND md5(p.prosrc)='ad74c4fb596f2dadd5e9df18283e0e7f' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='void' AND md5(pg_get_function_arguments(p.oid))='b4a259c559282b02e8c0291b7d5648ad') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.support_capture_media_v5(uuid,integer,jsonb)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_ai_need_review_v2(uuid)') AND md5(p.prosrc)='1e6b3f195bb47e09a7bb7887f087b9cd' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_ai_need_review_v2(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)') AND md5(p.prosrc)='bde34d16e4abcddabf545b7eb21046a8' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_get_ai_confirmed_pin_state(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_need_location_review(uuid)') AND md5(p.prosrc)='8ae51c72e19c5ba1e7dc719146062605' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_get_need_location_review(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_retention_execution_status()') AND md5(p.prosrc)='6ca839739111fa16ab18fa01f503a834' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_get_retention_execution_status()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_read_task(uuid)') AND md5(p.prosrc)='32b21c7c2dfff6d9f1a3a6448687de22' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}' AND p.prosecdef=false AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='1f8e42b207c2f299d6eb8f4e9c0fb794') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_read_task(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)') AND md5(p.prosrc)='567d2d33a4b6f1cec57b1b99c0fc81d7' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=5 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='b00df68017af4bf08878c3cc7968e674') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)';END IF;
IF to_regprocedure('private.retention_need_terminal_clock()') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_binding()') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_candidate(uuid,timestamp with time zone)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_conversations(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('rls_private.retention_need_source_visible(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_account_held(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_conversation_held(uuid,uuid)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.claim_need_retention_job(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.execute_need_retention_job(uuid,uuid)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_ids(jsonb,text)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_scope_snapshot(uuid,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_relations()') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_scope(text)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_patch(text,jsonb,text)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_row_blocker(private.retention_jobs,text,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_need_media_exclusive(uuid,uuid)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_storage_path_retired(text)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_assert_media_path_available(text)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_storage_write_fence()') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('public.rpc_claim_retention_storage_action_service()') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF to_regprocedure('public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)') IS NOT NULL THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_ROUTINE_ALREADY_PRESENT';END IF;
IF (SELECT relations FROM private.closure_dataset_catalog_v5 WHERE data_class='COMMAND_LEDGERS') IS DISTINCT FROM ARRAY['private.need_draft_save_commands','private.need_edit_commands','private.need_publish_commands','private.need_publication_decisions','private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands','private.selection_commands','private.remaining_search_close_commands','private.requester_identity_commands','private.preselection_qa_commands','private.ai_need_open_commands','private.ai_need_turn_commands','private.ai_task_review_commands','private.worker_ai_saves','private.account_block_commands','private.account_closure_requests','private.account_closure_commands','public.data_export_requests','private.data_export_artifacts','private.closure_executions_v5','private.closure_actions_v5','private.closure_start_commands_v5','private.qa_ai_commands','private.agreement_location_commands','private.support_commands_v5','private.support_grant_commands_v5','private.closure_redaction_certificate_v5','private.closure_redaction_steps_v5','private.closure_scope_sources_v5','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1','private.response_decline_commands','private.retention_scan_cursors']::text[] THEN RAISE EXCEPTION 'NEED_RETENTION_DATASET_CATALOG_DRIFT';END IF;
IF (SELECT jsonb_agg(to_jsonb(t) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 t) IS DISTINCT FROM (SELECT jsonb_agg(v ORDER BY v->>'data_class') FROM jsonb_array_elements('[{"relations":["public.app_accounts"],"data_class":"ACCOUNT_IDENTITY"},{"relations":["public.agreements","public.agreement_versions","public.agreement_change_proposals","public.agreement_execution","private.connection_activations","private.group_conversations_v5","private.group_memberships_v5"],"data_class":"AGREEMENT_CORE"},{"relations":["public.agreement_messages","private.group_messages_v5","private.group_message_visibility_v5","public.agreement_invalidations_v1"],"data_class":"AGREEMENT_MESSAGES"},{"relations":["private.agreement_reviews","private.agreement_review_comments_v1"],"data_class":"AGREEMENT_REVIEWS"},{"relations":["public.ai_conversations","public.ai_messages","public.ai_structured_facts","public.ai_action_proposals","private.ai_task_reviews","private.worker_ai_sessions","private.worker_ai_turns","private.worker_ai_reviews","private.work_taxonomy_gemini_turn_hints_v1","private.classification_turn_hints","private.ai_task_review_pre_evaluations","private.ai_confirmed_pin_pending","private.ai_confirmed_pin_results"],"data_class":"AI_VOLATILE"},{"relations":["private.marketplace_audit_log","public.user_activity_events","private.account_blocks","private.safety_reports","private.retention_holds","private.retention_jobs","private.ai_test_accounts_v5","private.ai_test_reservations_v5","private.support_cases_v5","private.support_events_v5","private.support_decisions_v5","private.support_appeals_v5","private.support_evidence_v5","private.support_operator_grants_v5","private.support_operator_audit_v5","private.ai_test_usage_v5","private.account_lineage_v5","private.account_lineage_events_v5"],"data_class":"AUDIT_SECURITY_LOGS"},{"relations":["private.need_draft_save_commands","private.need_edit_commands","private.need_publish_commands","private.need_publication_decisions","private.response_submit_commands","private.response_withdraw_commands","private.response_revision_resolution_commands","private.selection_commands","private.remaining_search_close_commands","private.requester_identity_commands","private.preselection_qa_commands","private.ai_need_open_commands","private.ai_need_turn_commands","private.ai_task_review_commands","private.worker_ai_saves","private.account_block_commands","private.account_closure_requests","private.account_closure_commands","public.data_export_requests","private.data_export_artifacts","private.closure_executions_v5","private.closure_actions_v5","private.closure_start_commands_v5","private.qa_ai_commands","private.agreement_location_commands","private.support_commands_v5","private.support_grant_commands_v5","private.closure_redaction_certificate_v5","private.closure_redaction_steps_v5","private.closure_scope_sources_v5","private.work_taxonomy_admissions_v1","private.work_taxonomy_review_batches_v1","private.work_taxonomy_need_bindings_v1","private.work_taxonomy_worker_bindings_v1","private.response_decline_commands","private.retention_scan_cursors"],"data_class":"COMMAND_LEDGERS"},{"relations":["public.account_legal_acceptance_events"],"data_class":"LEGAL_CONSENT"},{"relations":["private.owned_media_assets","private.agreement_media_snapshots_v5","private.media_evidence_refs_v5","private.media_evidence_gaps_v5","private.agreement_photo_uploads_v5","private.agreement_voice_uploads_v1","private.group_media_uploads_v5"],"data_class":"MEDIA_OBJECTS"},{"relations":["public.needs","public.need_requirement_details","private.need_revision_events","private.need_fact_registry","private.work_taxonomy_need_skills","private.work_taxonomy_need_snapshots"],"data_class":"NEED_PUBLIC"},{"relations":["public.need_sensitive","public.need_geography","public.access_grants","private.agreement_location_points","private.geo_privacy_20261121_preimage"],"data_class":"NEED_SENSITIVE"},{"relations":["public.notification_preferences","public.notification_deliveries","public.notification_push_devices","public.notification_push_attempts","public.opportunity_deliveries","public.dispatch_rounds","private.dispatch_schedule","private.support_read_markers_v5"],"data_class":"NOTIFICATION_DELIVERY"},{"relations":["private.preselection_qa_questions","private.preselection_qa_answer_versions","private.preselection_qa_materiality_decisions","private.preselection_qa_policy_decisions"],"data_class":"PRESELECTION_QA"},{"relations":["public.app_profiles","public.worker_match_preferences","private.worker_calendar_events","private.worker_calendar_serialization","private.work_taxonomy_related_acceptances","private.taxonomy_confirmed_worker_modes_v1","private.work_taxonomy_worker_capabilities","private.worker_execution_mode_choices","private.agreement_personal_periods","private.provider_capacity_declarations_v1"],"data_class":"PROFILE_DATA"},{"relations":["public.marketplace_responses","public.marketplace_response_versions","private.response_application_snapshots","public.need_selections"],"data_class":"RESPONSES_SELECTION"}]'::jsonb) v) THEN RAISE EXCEPTION 'NEED_RETENTION_FULL_DATASET_CATALOG_DRIFT';END IF;
END $pins$;
DO $shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>771
 THEN RAISE EXCEPTION 'NEED_RETENTION_ROUTINE_SHAPE_MISMATCH';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>169
 THEN RAISE EXCEPTION 'NEED_RETENTION_RELATION_SHAPE_MISMATCH';END IF;
END $shape$;
-- NEED_PUBLIC / O-10. This extends the existing retention job ledger; it does
-- not publish a policy, attest a source, schedule a new Cron, or start a worker.
ALTER TABLE public.needs
  ADD COLUMN retention_terminal_at timestamptz,
  ADD COLUMN retention_terminal_clock_source text,
  ADD COLUMN retention_location_erased_at timestamptz,
  ADD COLUMN retention_content_erased_at timestamptz;
ALTER TABLE public.needs ADD CONSTRAINT needs_retention_terminal_clock_check
  CHECK ((retention_terminal_at IS NULL AND retention_terminal_clock_source IS NULL)
    OR (retention_terminal_at IS NOT NULL AND status IN ('CANCELLED','EXPIRED')
      AND retention_terminal_clock_source IN ('TRANSITION','OBSERVED_TERMINAL')));
ALTER TABLE public.needs ADD CONSTRAINT needs_retention_location_clock_check
  CHECK (retention_location_erased_at IS NULL OR
    (retention_terminal_at IS NOT NULL AND retention_location_erased_at >= retention_terminal_at));
ALTER TABLE public.needs ADD CONSTRAINT needs_retention_content_clock_check
  CHECK (retention_content_erased_at IS NULL OR
    (retention_terminal_at IS NOT NULL AND retention_content_erased_at>=retention_terminal_at+interval '2592000 seconds'));
CREATE INDEX needs_retention_terminal_pending_idx ON public.needs(retention_terminal_at,id)
  WHERE status IN ('CANCELLED','EXPIRED') AND retention_terminal_at IS NOT NULL;
GRANT SELECT(retention_terminal_at,retention_terminal_clock_source,retention_location_erased_at,retention_content_erased_at)
  ON public.needs TO authenticated;

ALTER TABLE private.retention_jobs ALTER COLUMN conversation_id DROP NOT NULL;
ALTER TABLE private.retention_jobs ADD COLUMN need_id uuid,
  ADD COLUMN phase text NOT NULL DEFAULT 'RETENTION_END',
  ADD COLUMN source_scope jsonb,
  ADD COLUMN mutation_certificate jsonb;
ALTER TABLE private.retention_jobs DROP CONSTRAINT retention_jobs_dataset_check;
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_dataset_check
  CHECK (dataset IN ('AI_ABANDONED_UNBOUND','NEED_TERMINAL_UNAGREED'));
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_subject_check
  CHECK ((dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL AND phase='RETENTION_END')
    OR (dataset='NEED_TERMINAL_UNAGREED' AND conversation_id IS NULL AND need_id IS NOT NULL
      AND phase IN ('PURPOSE_END','RETENTION_END')));
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_need_id_key UNIQUE(need_id);
ALTER TABLE private.retention_jobs DROP CONSTRAINT retention_jobs_attempt_number_check;
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_attempt_number_check
  CHECK (attempt_number>=1 AND (dataset='NEED_TERMINAL_UNAGREED' OR attempt_number<=5));
ALTER TABLE private.retention_jobs DROP CONSTRAINT retention_jobs_status_check;
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_status_check
  CHECK (status IN ('CLAIMED','SUCCEEDED','BLOCKED','FAILED','WAITING'));
ALTER TABLE private.retention_jobs DROP CONSTRAINT retention_jobs_last_code_check;
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_last_code_check
  CHECK (last_code IN ('HELD','POLICY_CHANGED','SOURCE_CHANGED','LEASE_EXPIRED','EXECUTION_FAILED',
    'SHARED_REFERENCE','PRODUCER_UNSETTLED','STORAGE_PENDING','TERMINAL_CLOCK_MISSING'));
ALTER TABLE private.retention_jobs ADD CONSTRAINT retention_jobs_mutation_certificate_check
  CHECK (mutation_certificate IS NULL OR
    (dataset='NEED_TERMINAL_UNAGREED' AND status='CLAIMED' AND jsonb_typeof(mutation_certificate)='object'
      AND octet_length(mutation_certificate::text)<=8192));

-- One immutable path per job, with the same dispatch/reconciliation boundary
-- used by account closure. No byte payload or user narrative is copied here.
CREATE TABLE private.retention_storage_actions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  job_id uuid NOT NULL REFERENCES private.retention_jobs(id) ON DELETE CASCADE,
  account_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  asset_id uuid NOT NULL,
  bucket text NOT NULL CHECK(bucket='profile-media'),
  object_path text NOT NULL,
  state text NOT NULL DEFAULT 'PENDING' CHECK(state IN ('PENDING','DISPATCHED','VERIFIED')),
  attempt_id uuid NOT NULL DEFAULT gen_random_uuid(),
  first_dispatched_at timestamptz,
  dispatched_at timestamptz,
  verified_at timestamptz,
  last_checked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  UNIQUE(job_id,bucket,object_path),
  CHECK(object_path LIKE account_id::text||'/%'),
  CHECK((state='PENDING' AND dispatched_at IS NULL AND verified_at IS NULL)
    OR (state='DISPATCHED' AND first_dispatched_at IS NOT NULL AND dispatched_at IS NOT NULL AND verified_at IS NULL)
    OR (state='VERIFIED' AND first_dispatched_at IS NOT NULL AND dispatched_at IS NOT NULL AND verified_at IS NOT NULL))
);
ALTER TABLE private.retention_storage_actions ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.retention_storage_actions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.retention_storage_actions FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE private.retention_scan_cursors ADD COLUMN next_dataset text NOT NULL DEFAULT 'NEED_TERMINAL_UNAGREED'
  CHECK(next_dataset IN ('NEED_TERMINAL_UNAGREED','AI_ABANDONED_UNBOUND'));

-- Holds retain their existing meaning: account-wide or one conversation.
-- Need-specific safety/support evidence is read through its existing immutable
-- need/reference scope. No new hold type silently widens another lifecycle.
UPDATE private.closure_dataset_catalog_v5 SET relations=ARRAY['private.need_draft_save_commands','private.need_edit_commands','private.need_publish_commands','private.need_publication_decisions','private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands','private.selection_commands','private.remaining_search_close_commands','private.requester_identity_commands','private.preselection_qa_commands','private.ai_need_open_commands','private.ai_need_turn_commands','private.ai_task_review_commands','private.worker_ai_saves','private.account_block_commands','private.account_closure_requests','private.account_closure_commands','public.data_export_requests','private.data_export_artifacts','private.closure_executions_v5','private.closure_actions_v5','private.closure_start_commands_v5','private.qa_ai_commands','private.agreement_location_commands','private.support_commands_v5','private.support_grant_commands_v5','private.closure_redaction_certificate_v5','private.closure_redaction_steps_v5','private.closure_scope_sources_v5','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1','private.response_decline_commands','private.retention_scan_cursors','private.retention_storage_actions'] WHERE data_class='COMMAND_LEDGERS';
SET LOCAL check_function_bodies=off;
CREATE OR REPLACE FUNCTION private.retention_need_terminal_clock()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.retention_terminal_at IS NOT NULL OR NEW.retention_terminal_clock_source IS NOT NULL
  OR NEW.retention_location_erased_at IS NOT NULL OR NEW.retention_content_erased_at IS NOT NULL
  THEN RAISE EXCEPTION 'RETENTION_CLOCK_SERVER_OWNED' USING ERRCODE='42501';END IF;
  RETURN NEW;
 END IF;
 IF private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),to_jsonb(NEW)) THEN RETURN NEW;END IF;
 IF NEW.retention_terminal_at IS DISTINCT FROM OLD.retention_terminal_at
 OR NEW.retention_terminal_clock_source IS DISTINCT FROM OLD.retention_terminal_clock_source
 OR NEW.retention_location_erased_at IS DISTINCT FROM OLD.retention_location_erased_at
 OR NEW.retention_content_erased_at IS DISTINCT FROM OLD.retention_content_erased_at
 THEN RAISE EXCEPTION 'RETENTION_CLOCK_SERVER_OWNED' USING ERRCODE='42501';END IF;
 IF NEW.status IN ('CANCELLED','EXPIRED') AND OLD.status IS DISTINCT FROM NEW.status THEN
  -- The preceding canonical lifecycle guard admits exactly one irreversible
  -- transition. No generic updated_at, task start/end or client date is used.
  NEW.retention_terminal_at:=clock_timestamp();
  NEW.retention_terminal_clock_source:='TRANSITION';
 END IF;
 RETURN NEW;
END $function$;
CREATE OR REPLACE FUNCTION private.retention_need_binding()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE b jsonb; m jsonb;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 SELECT retention_execution->'needTerminal' INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF jsonb_typeof(m) IS DISTINCT FROM 'object'
 OR m-ARRAY['schemaVersion','adapterVersion','dataset','dataClass','action','trigger','retentionSeconds','preciseLocationAction','subject']<>'{}'::jsonb
 OR NOT(m ?& ARRAY['schemaVersion','adapterVersion','dataset','dataClass','action','trigger','retentionSeconds','preciseLocationAction','subject'])
 OR m->'schemaVersion' IS DISTINCT FROM '1'::jsonb
 OR m->>'adapterVersion' IS DISTINCT FROM 'O10_NEED_TERMINAL_UNAGREED_V1'
 OR m->>'dataset' IS DISTINCT FROM 'NEED_TERMINAL_UNAGREED'
 OR m->>'dataClass' IS DISTINCT FROM 'NEED_PUBLIC'
 OR m->>'action' IS DISTINCT FROM 'DELETE'
 OR m->>'trigger' IS DISTINCT FROM 'SERVER_TERMINAL_TRANSITION'
 OR m->'retentionSeconds' IS DISTINCT FROM '2592000'::jsonb
 OR m->>'preciseLocationAction' IS DISTINCT FROM 'PURPOSE_END'
 OR m->>'subject' IS DISTINCT FROM 'NEVER_AGREED'
 OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes WHERE code='NEED_PUBLIC' AND active AND required)
 THEN RETURN NULL;END IF;
 RETURN b||jsonb_build_object('retentionSeconds',2592000,'dataset','NEED_TERMINAL_UNAGREED');
END $function$;
CREATE OR REPLACE FUNCTION private.retention_need_candidate(p_need_id uuid,p_at timestamptz DEFAULT clock_timestamp())
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE n public.needs; phase text; due timestamptz; material jsonb;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=p_need_id;
 IF NOT FOUND OR n.status NOT IN ('CANCELLED','EXPIRED') OR n.retention_terminal_at IS NULL
 OR EXISTS(SELECT 1 FROM public.agreements WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM public.need_selections WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.selection_commands WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.connection_activations WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.group_conversations_v5 WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE need_id=n.id)
 THEN RETURN NULL;END IF;
 phase:=CASE WHEN n.retention_location_erased_at IS NULL AND p_at<n.retention_terminal_at+interval '2592000 seconds'
   THEN 'PURPOSE_END' ELSE 'RETENTION_END' END;
 due:=CASE WHEN phase='PURPOSE_END' THEN n.retention_terminal_at ELSE n.retention_terminal_at+interval '2592000 seconds' END;
 material:=jsonb_build_object('schema','O10_NEED_TERMINAL_UNAGREED_V1','needId',n.id,
  'accountId',n.requester_account_id,'status',n.status,'revision',n.revision,
  'terminalAt',n.retention_terminal_at,'terminalClockSource',n.retention_terminal_clock_source,
  'locationErasedAt',n.retention_location_erased_at,'contentErasedAt',n.retention_content_erased_at);
 RETURN jsonb_build_object('needId',n.id,'accountId',n.requester_account_id,'phase',phase,
  'terminalAt',n.retention_terminal_at,'dueAt',due,'due',due<=p_at,
  'sha256',encode(extensions.digest(material::text,'sha256'),'hex'));
END $function$;
CREATE OR REPLACE FUNCTION private.retention_need_mutation_allowed(rel oid,op text,before_row jsonb,after_row jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE c jsonb;
BEGIN
 -- Only the private executor can mint the certificate, inside its current
 -- locked transaction. GUCs, caller relation names and caller patches are not
 -- mutation authority. The certificate contains only this exact row's hash.
 SELECT mutation_certificate INTO c FROM private.retention_jobs
 WHERE dataset='NEED_TERMINAL_UNAGREED' AND status='CLAIMED'
 AND mutation_certificate->>'backendPid'=pg_backend_pid()::text
 AND mutation_certificate->>'transactionId'=txid_current()::text
 AND mutation_certificate->>'relationOid'=rel::text
 AND mutation_certificate->>'operation'=op
 AND mutation_certificate->>'beforeSha256'=encode(extensions.digest(before_row::text,'sha256'),'hex');
 IF NOT FOUND OR c IS NULL THEN RETURN false;END IF;
 IF op='DELETE' THEN RETURN after_row IS NULL AND c->'afterSha256'='null'::jsonb;END IF;
 RETURN op='UPDATE' AND after_row IS NOT NULL
  AND encode(extensions.digest((CASE WHEN rel='public.needs'::regclass THEN after_row-'approx_geog' ELSE after_row END)::text,'sha256'),'hex')=c->>'afterSha256';
END $function$;
CREATE OR REPLACE FUNCTION private.retention_need_conversations(p_need_id uuid)
RETURNS TABLE(id uuid,account_id uuid,exclusive boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT c.id,c.account_id,
  c.account_id=n.requester_account_id AND c.purpose='NEED_INTAKE'
  AND (c.bound_need_id IS NULL OR c.bound_need_id=n.id)
  AND NOT EXISTS(SELECT 1 FROM private.need_draft_save_commands d WHERE d.conversation_id=c.id AND d.need_id<>n.id)
  AND NOT EXISTS(SELECT 1 FROM public.ai_structured_facts f WHERE f.conversation_id=c.id AND f.subject_need_id IS NOT NULL AND f.subject_need_id<>n.id)
  AND NOT EXISTS(SELECT 1 FROM private.ai_task_review_commands x JOIN private.ai_task_reviews r ON r.id=x.review_id
    WHERE r.conversation_id=c.id AND x.need_id<>n.id)
  AND NOT EXISTS(SELECT 1 FROM private.worker_ai_sessions WHERE conversation_id=c.id)
  AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE conversation_id=c.id)
  AND NOT EXISTS(SELECT 1 FROM private.worker_ai_reviews WHERE conversation_id=c.id)
 FROM public.needs n JOIN public.ai_conversations c ON c.bound_need_id=n.id
  OR EXISTS(SELECT 1 FROM private.need_draft_save_commands d WHERE d.conversation_id=c.id AND d.need_id=n.id)
  OR EXISTS(SELECT 1 FROM public.ai_structured_facts f WHERE f.conversation_id=c.id AND f.subject_need_id=n.id)
 WHERE n.id=p_need_id;
$function$;
CREATE OR REPLACE FUNCTION rls_private.retention_need_source_visible(cid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT NOT EXISTS(SELECT 1 FROM private.retention_jobs j
  WHERE j.dataset='NEED_TERMINAL_UNAGREED' AND j.account_id=auth.uid()
   AND cid=ANY(private.retention_need_ids(j.source_scope,'conversations')));
$function$;
CREATE OR REPLACE FUNCTION private.retention_need_account_held(p_account_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.retention_holds WHERE account_id=p_account_id AND active AND conversation_id IS NULL);
$function$;
CREATE OR REPLACE FUNCTION private.retention_need_conversation_held(p_account_id uuid,p_conversation_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.retention_holds WHERE account_id=p_account_id AND active
  AND (conversation_id IS NULL OR conversation_id=p_conversation_id));
$function$;
CREATE OR REPLACE FUNCTION private.retention_need_apply_row(jid uuid,r text,row_tid tid,before_row jsonb,action jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE j private.retention_jobs;rel regclass;op text:=action->>'operation';p jsonb:=action->'patch';assignment text;after_row jsonb;changed integer;
BEGIN
 SELECT * INTO j FROM private.retention_jobs WHERE id=jid FOR UPDATE;
 IF NOT FOUND OR j.dataset<>'NEED_TERMINAL_UNAGREED' OR j.status<>'CLAIMED'
 OR NOT(r=ANY(private.retention_need_relations())) OR op NOT IN('UPDATE','DELETE') OR jsonb_typeof(p)<>'object'
 THEN RAISE EXCEPTION 'RETENTION_MUTATION_INVALID' USING ERRCODE='42501';END IF;
 rel:=r::regclass;
 after_row:=CASE WHEN op='UPDATE' THEN before_row||p END;
 UPDATE private.retention_jobs SET mutation_certificate=jsonb_build_object('backendPid',pg_backend_pid(),
  'transactionId',txid_current()::text,'relationOid',rel::oid::text,'operation',op,
  'beforeSha256',encode(extensions.digest(before_row::text,'sha256'),'hex'),
  'afterSha256',CASE WHEN op='UPDATE' THEN encode(extensions.digest((CASE WHEN r='public.needs' THEN after_row-'approx_geog' ELSE after_row END)::text,'sha256'),'hex') END)
  WHERE id=j.id;
 BEGIN
  IF op='DELETE' THEN
   EXECUTE format('DELETE FROM %s t WHERE ctid=$1 AND to_jsonb(t)=$2',rel) USING row_tid,before_row;
  ELSE
   SELECT string_agg(format('%1$I=x.%1$I',key),',' ORDER BY key) INTO assignment FROM jsonb_object_keys(p) x(key);
   IF assignment IS NULL THEN RAISE EXCEPTION 'RETENTION_EMPTY_PATCH';END IF;
   EXECUTE format('UPDATE %s t SET %s FROM jsonb_populate_record(NULL::%s,$3) x WHERE t.ctid=$1 AND to_jsonb(t)=$2',rel,assignment,rel)
    USING row_tid,before_row,after_row;
  END IF;
  GET DIAGNOSTICS changed=ROW_COUNT;
 EXCEPTION WHEN foreign_key_violation THEN
  -- Keep the exact source while a genuine shared/held dependency still owns
  -- it. Other unrelated rows in this job can finish; no global bypass exists.
  changed:=0;
 END;
 UPDATE private.retention_jobs SET mutation_certificate=NULL WHERE id=j.id;
 RETURN changed=1;
END $function$;
CREATE OR REPLACE FUNCTION private.claim_need_retention_job(p_account_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE b jsonb;n public.needs;j private.retention_jobs;v jsonb;now_at timestamptz;token uuid;old_row jsonb;old_tid tid;
BEGIN
 b:=private.retention_need_binding();IF b IS NULL THEN RETURN jsonb_build_object('kind','NONE');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NONE');END IF;
 FOR n IN SELECT n0.* FROM public.needs n0 LEFT JOIN private.retention_jobs j0 ON j0.need_id=n0.id
  WHERE n0.status IN('CANCELLED','EXPIRED') AND (p_account_id IS NULL OR n0.requester_account_id=p_account_id)
  AND NOT private.closure_account_restricted(n0.requester_account_id)
  AND NOT EXISTS(SELECT 1 FROM public.agreements WHERE need_id=n0.id)
  AND NOT EXISTS(SELECT 1 FROM public.need_selections WHERE need_id=n0.id)
  AND NOT EXISTS(SELECT 1 FROM private.selection_commands WHERE need_id=n0.id)
  AND NOT EXISTS(SELECT 1 FROM private.connection_activations WHERE need_id=n0.id)
  AND NOT EXISTS(SELECT 1 FROM private.group_conversations_v5 WHERE need_id=n0.id)
  AND NOT EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE need_id=n0.id)
  AND (j0.id IS NULL OR (j0.status<>'SUCCEEDED' AND coalesce(j0.next_attempt_at,'-infinity'::timestamptz)<=clock_timestamp()
   AND (j0.status<>'CLAIMED' OR j0.lease_until<=clock_timestamp())))
  ORDER BY coalesce(j0.next_attempt_at,n0.retention_terminal_at,n0.created_at),n0.id LIMIT 100 LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(n.requester_account_id))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||n.requester_account_id::text,0)) THEN CONTINUE;END IF;
  SELECT n0.* INTO n FROM public.needs n0 WHERE n0.id=n.id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR n.status NOT IN('CANCELLED','EXPIRED') OR private.closure_account_restricted(n.requester_account_id)
   OR EXISTS(SELECT 1 FROM public.agreements WHERE need_id=n.id)
   OR EXISTS(SELECT 1 FROM public.need_selections WHERE need_id=n.id)
   OR EXISTS(SELECT 1 FROM private.selection_commands WHERE need_id=n.id)
   OR EXISTS(SELECT 1 FROM private.connection_activations WHERE need_id=n.id)
   OR EXISTS(SELECT 1 FROM private.group_conversations_v5 WHERE need_id=n.id)
   OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE need_id=n.id)
  THEN CONTINUE;END IF;
  now_at:=clock_timestamp();SELECT * INTO j FROM private.retention_jobs WHERE need_id=n.id FOR UPDATE;
  IF FOUND AND (j.status='SUCCEEDED' OR j.next_attempt_at>now_at OR (j.status='CLAIMED' AND j.lease_until>now_at)) THEN CONTINUE;END IF;
  v:=private.retention_need_candidate(n.id);
  IF n.retention_terminal_at IS NOT NULL AND (v IS NULL OR v->'due'<>'true'::jsonb) THEN CONTINUE;END IF;
  token:=gen_random_uuid();
  INSERT INTO private.retention_jobs(account_id,conversation_id,need_id,dataset,phase,status,attempt_id,attempt_number,lease_until,
   policy_id,policy_sha256,source_sha256,source_scope,due_at)
  VALUES(n.requester_account_id,NULL,n.id,'NEED_TERMINAL_UNAGREED',coalesce(v->>'phase','PURPOSE_END'),'CLAIMED',token,1,now_at+interval '120 seconds',
   (b->>'policyId')::uuid,b->>'sha256',coalesce(v->>'sha256',encode(extensions.digest(to_jsonb(n)::text,'sha256'),'hex')),
   private.retention_need_scope_snapshot(n.id,coalesce(j.source_scope,'{}'::jsonb)),coalesce((v->>'dueAt')::timestamptz,now_at))
  ON CONFLICT(need_id) DO UPDATE SET phase=excluded.phase,status='CLAIMED',attempt_id=excluded.attempt_id,
   attempt_number=retention_jobs.attempt_number+1,lease_until=excluded.lease_until,policy_id=excluded.policy_id,
   policy_sha256=excluded.policy_sha256,source_sha256=excluded.source_sha256,source_scope=excluded.source_scope,due_at=excluded.due_at,
   next_attempt_at=NULL,last_code=NULL,result=NULL,mutation_certificate=NULL,updated_at=now_at RETURNING * INTO j;
  IF n.retention_terminal_at IS NULL THEN
   -- Legacy terminal data has no trustworthy historical transition clock.
   -- Record the first actual server observation, label it honestly, clear
   -- precise location now, and conservatively start its30d period here.
   SELECT ctid,to_jsonb(n0) INTO old_tid,old_row FROM public.needs n0 WHERE id=n.id;
   PERFORM private.retention_need_apply_row(j.id,'public.needs',old_tid,old_row,
    jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('retention_terminal_at',now_at,'retention_terminal_clock_source','OBSERVED_TERMINAL')));
   v:=private.retention_need_candidate(n.id);
   IF v IS NULL THEN RAISE EXCEPTION 'RETENTION_TERMINAL_OBSERVATION_FAILED';END IF;
   UPDATE private.retention_jobs SET source_sha256=v->>'sha256',due_at=(v->>'dueAt')::timestamptz WHERE id=j.id RETURNING * INTO j;
  END IF;
  RETURN jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,
   'dataset',j.dataset,'phase',j.phase,'policyVersion',b->>'policyVersion');
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;
CREATE OR REPLACE FUNCTION private.execute_need_retention_job(p_job_id uuid,p_attempt_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;n public.needs;account uuid;r text;item record;action jsonb;
 changed integer:=0;blocked text[]:='{}';row_blockers text[];code text;pending boolean:=false;remaining boolean:=false;v_result jsonb;own uuid;
 old_row jsonb;old_tid tid;new_clock timestamptz;location_remaining boolean:=false;row_accounts uuid[];
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT account_id INTO account FROM private.retention_jobs WHERE id=p_job_id;
 IF account IS NULL THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(account));
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF j.dataset<>'NEED_TERMINAL_UNAGREED' OR j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 SELECT * INTO n FROM public.needs WHERE id=j.need_id FOR UPDATE;
 b:=private.retention_need_binding();v:=private.retention_need_candidate(j.need_id);
 code:=CASE WHEN j.lease_until<=clock_timestamp() THEN 'LEASE_EXPIRED'
  WHEN b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 THEN 'POLICY_CHANGED'
  WHEN NOT coalesce(private.retention_ai_source_ready(),false) OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256
   OR v->>'phase' IS DISTINCT FROM j.phase OR v->'due'<>'true'::jsonb OR private.closure_account_restricted(account) THEN 'SOURCE_CHANGED'
  WHEN private.retention_need_account_held(account) THEN 'HELD' END;
 IF code IS NOT NULL THEN
  v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'phase',j.phase,'status','BLOCKED','code',code,'rowsChanged',0,'idempotentReplay',false);
  UPDATE private.retention_jobs SET status='BLOCKED',last_code=code,result=v_result,next_attempt_at=clock_timestamp()+interval '60 seconds' WHERE id=j.id;
  RETURN v_result;
 END IF;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 j.source_scope:=private.retention_need_scope_snapshot(n.id,j.source_scope);
 UPDATE private.retention_jobs SET source_scope=j.source_scope WHERE id=j.id;
 -- Each bounded batch makes durable progress. Holds/shared sources skip only
 -- their precise rows; there is no lifetime attempt cap for this dataset.
 FOREACH r IN ARRAY private.retention_need_relations() LOOP
  -- Reuse M02's publication/GC fence only for its exact task-owned history.
  -- A busy snapshot defers these facts; independent rows still make progress.
  IF r='private.dispatch_match_facts_v1' AND j.phase='RETENTION_END'
   AND NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:dispatch-fact-gc:v1',0)) THEN
   blocked:=array_append(blocked,'PRODUCER_UNSETTLED');CONTINUE;END IF;
  FOR item IN EXECUTE format('SELECT t.ctid AS row_tid,to_jsonb(t) AS document FROM %s t WHERE (%s) AND private.retention_need_patch($3,to_jsonb(t),$4) IS NOT NULL AND ($3=''public.needs'' OR private.retention_need_row_blocker($5,$3,to_jsonb(t)) IS NULL) ORDER BY t.ctid LIMIT 100 FOR UPDATE OF t SKIP LOCKED',r::regclass,private.retention_need_scope(r))
   USING j.need_id,j.source_scope,r,j.phase,j LOOP
   own:=nullif(coalesce(item.document->>'account_id',item.document->>'worker_account_id',item.document->>'asker_account_id',
    item.document->>'answered_by_account_id',item.document->>'actor_account_id',item.document->>'recipient_user_id',item.document->>'owner_account_id'),'')::uuid;
   IF r='public.notification_push_attempts' THEN
    SELECT recipient_user_id INTO own FROM public.notification_deliveries WHERE id=(item.document->>'delivery_id')::uuid;
   ELSIF r='public.marketplace_response_versions' THEN
    SELECT worker_account_id INTO own FROM public.marketplace_responses WHERE id=(item.document->>'response_id')::uuid;
   END IF;
   row_accounts:=array_remove(ARRAY[own,CASE WHEN r='private.dispatch_match_facts_v1'
    THEN nullif(item.document->>'peer_account_id','')::uuid END],NULL::uuid);
   code:=NULL;
   FOREACH own IN ARRAY row_accounts LOOP
    IF own<>account AND (NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(own))
     OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||own::text,0))) THEN
     code:='HELD';blocked:=array_append(blocked,code);EXIT;END IF;
   END LOOP;
   IF code IS NOT NULL THEN CONTINUE;END IF;
   code:=private.retention_need_row_blocker(j,r,item.document);
   IF r='public.needs' AND j.phase='RETENTION_END' AND code='SHARED_REFERENCE'
    AND item.document->'retention_content_erased_at'='null'::jsonb
    AND NOT EXISTS(SELECT 1 FROM public.need_sensitive WHERE need_id=j.need_id AND resolved_location IS NOT NULL) THEN
    -- Only the opaque FK parent stays for a scoped retained dependency. Its
    -- unrelated ordinary public content does not acquire that longer purpose.
    action:=jsonb_build_object('operation','UPDATE','patch',jsonb_build_object(
     'title','Podaci zadatka uklonjeni','description','Podaci su uklonjeni po isteku roka čuvanja.','category','OBRISANO','category_id',null,
     'approximate_city','','approximate_area','','approximate_lat',null,'approximate_lng',null,
     'starts_at',null,'ends_at',null,'required_skills','[]'::jsonb,'required_tools','[]'::jsonb,
     'required_vehicles','[]'::jsonb,'required_licenses','[]'::jsonb,'public_photo_paths','[]'::jsonb,
     'requester_price_rsd',null,'urgent',false,'urgent_activated_at',null,'urgent_expires_at',null,
     'urgent_policy_version',null,'remaining_search_close_reason',null,'retention_content_erased_at',clock_timestamp()));
    IF private.retention_need_apply_row(j.id,r,item.row_tid,item.document,action) THEN changed:=changed+1;END IF;
   END IF;
   IF code IS NOT NULL THEN blocked:=array_append(blocked,code);CONTINUE;END IF;
   action:=private.retention_need_patch(r,item.document,j.phase);
   IF private.retention_need_apply_row(j.id,r,item.row_tid,item.document,action) THEN changed:=changed+1;
   ELSE blocked:=array_append(blocked,'SHARED_REFERENCE');END IF;
  END LOOP;
 END LOOP;
 -- The marker is authoritative only after every admitted private-location
 -- carrier is empty/redacted. Shared/held sources are reported, not guessed.
 IF EXISTS(SELECT 1 FROM public.needs WHERE id=j.need_id) THEN
  FOREACH r IN ARRAY private.retention_need_relations() LOOP
   EXECUTE format('SELECT coalesce(bool_or(private.retention_need_patch($3,to_jsonb(t),''PURPOSE_END'') IS NOT NULL),false),array_agg(DISTINCT private.retention_need_row_blocker($4,$3,to_jsonb(t))) FILTER(WHERE private.retention_need_patch($3,to_jsonb(t),$5) IS NOT NULL) FROM %s t WHERE (%s)',r::regclass,private.retention_need_scope(r))
    INTO pending,row_blockers USING j.need_id,j.source_scope,r,j,j.phase;
   location_remaining:=location_remaining OR pending;
   blocked:=blocked||coalesce(row_blockers,'{}'::text[]);
  END LOOP;
  IF NOT location_remaining THEN
   SELECT ctid,to_jsonb(n0) INTO old_tid,old_row FROM public.needs n0 WHERE id=j.need_id;
   IF old_row->'retention_location_erased_at'='null'::jsonb THEN
    new_clock:=clock_timestamp();
    PERFORM private.retention_need_apply_row(j.id,'public.needs',old_tid,old_row,
     jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('retention_location_erased_at',new_clock)));
   END IF;
  END IF;
  v:=private.retention_need_candidate(j.need_id);
  UPDATE private.retention_jobs SET source_sha256=v->>'sha256' WHERE id=j.id RETURNING * INTO j;
 END IF;
 IF j.phase='RETENTION_END' AND EXISTS(SELECT 1 FROM public.needs WHERE id=j.need_id) THEN
  INSERT INTO private.retention_storage_actions(job_id,account_id,asset_id,bucket,object_path)
  SELECT j.id,account,m.id,'profile-media',m.storage_path FROM private.owned_media_assets m
  WHERE m.conversation_id=ANY(private.retention_need_ids(j.source_scope,'conversations'))
   AND m.account_id=account AND m.scope='TASK' AND m.storage_path IS NOT NULL
   AND m.dispatch_state<>'DISPATCHING' AND m.state<>'PROCESSING'
   AND private.retention_need_media_exclusive(j.need_id,m.id)
   AND NOT private.closure_erasure_media_protected_v5(account,m.storage_path)
  ON CONFLICT(job_id,bucket,object_path) DO NOTHING;
 END IF;
 SELECT EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND state<>'VERIFIED') INTO pending;
 remaining:=EXISTS(SELECT 1 FROM public.needs WHERE id=j.need_id);
 code:=CASE WHEN pending THEN 'STORAGE_PENDING' WHEN 'HELD'=ANY(blocked) THEN 'HELD'
  WHEN 'PRODUCER_UNSETTLED'=ANY(blocked) THEN 'PRODUCER_UNSETTLED' WHEN 'SHARED_REFERENCE'=ANY(blocked) THEN 'SHARED_REFERENCE' END;
 v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'phase',j.phase,
  'status',CASE WHEN NOT remaining THEN 'SUCCEEDED' ELSE 'WAITING' END,'code',code,'rowsChanged',changed,
  'locationErased',NOT location_remaining,'deletedNeed',NOT remaining,'storagePending',pending,'idempotentReplay',false);
 UPDATE private.retention_jobs SET status=CASE WHEN NOT remaining THEN 'SUCCEEDED' ELSE 'WAITING' END,
  last_code=code,result=v_result,mutation_certificate=NULL,
  next_attempt_at=CASE WHEN NOT remaining THEN NULL WHEN j.phase='PURPOSE_END' AND NOT location_remaining
   THEN greatest(clock_timestamp(),n.retention_terminal_at+interval '2592000 seconds') ELSE clock_timestamp()+interval '60 seconds' END,
  updated_at=clock_timestamp() WHERE id=j.id;
 RETURN v_result;
END $function$;
CREATE OR REPLACE FUNCTION private.retention_need_ids(s jsonb,k text)
RETURNS uuid[] LANGUAGE sql IMMUTABLE SET search_path=pg_catalog
AS $function$
 SELECT coalesce(array_agg(v::uuid ORDER BY v),'{}'::uuid[])
 FROM jsonb_array_elements_text(coalesce(s->k,'[]'::jsonb)) x(v);
$function$;
CREATE OR REPLACE FUNCTION private.retention_need_scope_snapshot(nid uuid,previous jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 WITH c AS (SELECT id FROM private.retention_need_conversations(nid)
   UNION SELECT unnest(private.retention_need_ids(previous,'conversations'))),
 r AS (SELECT id FROM private.ai_task_reviews WHERE conversation_id IN(SELECT id FROM c)
   UNION SELECT source_review_id FROM private.work_taxonomy_need_bindings_v1 WHERE need_id=nid
   UNION SELECT unnest(private.retention_need_ids(previous,'reviews'))),
 q AS (SELECT id FROM private.preselection_qa_questions WHERE need_id=nid
   UNION SELECT unnest(private.retention_need_ids(previous,'questions'))),
 a AS (SELECT id FROM public.marketplace_responses WHERE need_id=nid
   UNION SELECT unnest(private.retention_need_ids(previous,'responses'))),
 bs AS (SELECT private.dispatch_match_fact_key_v1(7::smallint,to_jsonb(batch)) AS key,batch.source_review_id AS review_id
   FROM private.work_taxonomy_review_batches_v1 batch JOIN public.needs n ON n.id=nid
   WHERE batch.purpose='NEED_SERVICE' AND batch.owner_account_id=n.requester_account_id
    AND batch.source_review_id IN(SELECT id FROM r)
   UNION SELECT f.entity_key,(f.payload->>'source_review_id')::uuid FROM private.dispatch_match_facts_v1 f JOIN public.needs n ON n.id=nid
   WHERE f.source_kind=7 AND f.owner_account_id=n.requester_account_id
    AND f.payload->>'purpose'='NEED_SERVICE' AND f.payload->>'source_review_id' IN(SELECT id::text FROM r)),
 b AS (SELECT key FROM bs
   UNION SELECT jsonb_array_elements_text(coalesce(previous->'batchKeys','[]'::jsonb))),
 br AS (SELECT bs.key,review.id AS review_id,review.conversation_id FROM bs JOIN private.ai_task_reviews review ON review.id=bs.review_id
   UNION SELECT value->>'key',(value->>'reviewId')::uuid,(value->>'conversationId')::uuid
   FROM jsonb_array_elements(coalesce(previous->'batchReferences','[]'::jsonb)))
 SELECT jsonb_build_object('conversations',(SELECT coalesce(jsonb_agg(id ORDER BY id),'[]'::jsonb) FROM c),
  'reviews',(SELECT coalesce(jsonb_agg(id ORDER BY id),'[]'::jsonb) FROM r),
  'questions',(SELECT coalesce(jsonb_agg(id ORDER BY id),'[]'::jsonb) FROM q),
  'responses',(SELECT coalesce(jsonb_agg(id ORDER BY id),'[]'::jsonb) FROM a),
  'batchKeys',(SELECT coalesce(jsonb_agg(key ORDER BY key),'[]'::jsonb) FROM b),
  'batchReferences',(SELECT coalesce(jsonb_agg(jsonb_build_object('key',key,'reviewId',review_id,'conversationId',conversation_id)
    ORDER BY key,review_id,conversation_id),'[]'::jsonb) FROM br));
$function$;
CREATE OR REPLACE FUNCTION private.retention_need_relations()
RETURNS text[] LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT ARRAY[
  'private.classification_turn_hints','private.work_taxonomy_gemini_turn_hints_v1',
  'private.work_taxonomy_need_bindings_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_admissions_v1',
  'private.ai_task_review_pre_evaluations','private.ai_task_review_commands','private.ai_task_reviews',
  'private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.ai_need_turn_commands','private.ai_need_open_commands',
  'private.need_draft_save_commands','public.ai_action_proposals','public.ai_structured_facts','public.ai_messages',
  'private.owned_media_assets','public.ai_conversations',
  'private.geo_privacy_20261121_preimage','private.need_edit_commands','private.need_publish_commands',
  'private.need_revision_events','private.need_publication_decisions','private.remaining_search_close_commands',
  'private.qa_ai_commands','private.preselection_qa_commands','private.preselection_qa_answer_versions',
  'private.preselection_qa_materiality_decisions','private.preselection_qa_policy_decisions','private.preselection_qa_questions',
  'private.response_decline_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.response_application_snapshots','public.marketplace_response_versions',
  'public.marketplace_responses','private.dispatch_publication_members_v1','private.dispatch_publications_v1',
  'private.dispatch_schedule','public.opportunity_deliveries','public.dispatch_rounds',
  'public.notification_push_attempts','public.notification_deliveries','public.user_activity_events',
  'private.dispatch_match_facts_v1',
  'private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots',
  'public.need_sensitive','public.need_geography','public.need_requirement_details','public.needs']::text[];
$function$;
CREATE OR REPLACE FUNCTION private.retention_need_scope(r text)
RETURNS text LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
BEGIN
 IF NOT(r=ANY(private.retention_need_relations())) THEN RAISE EXCEPTION 'RETENTION_RELATION_NOT_ADMITTED';END IF;
 RETURN CASE
 WHEN r='public.needs' THEN 't.id=$1'
 WHEN r='public.ai_conversations' THEN 't.id=any(private.retention_need_ids($2,''conversations''))'
 WHEN r IN('private.classification_turn_hints','private.work_taxonomy_gemini_turn_hints_v1',
  'private.ai_task_reviews','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results',
  'private.ai_need_turn_commands','private.ai_need_open_commands','public.ai_action_proposals',
  'public.ai_structured_facts','public.ai_messages','private.owned_media_assets')
 THEN 't.conversation_id=any(private.retention_need_ids($2,''conversations''))'
 WHEN r='private.ai_task_review_pre_evaluations' THEN 't.review_id=any(private.retention_need_ids($2,''reviews''))'
 WHEN r IN('private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1')
 THEN 't.purpose=''NEED_SERVICE'' and t.source_review_id=any(private.retention_need_ids($2,''reviews''))'
 WHEN r='private.preselection_qa_commands' THEN 't.result->>''questionId''=any(select x::text from unnest(private.retention_need_ids($2,''questions'')) x)'
 WHEN r='private.preselection_qa_answer_versions' THEN 't.question_id=any(private.retention_need_ids($2,''questions''))'
 WHEN r IN('private.response_decline_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.response_application_snapshots','public.marketplace_response_versions')
 THEN 't.response_id=any(private.retention_need_ids($2,''responses''))'
 WHEN r='public.user_activity_events' THEN '(t.entity_type=''NEED'' and t.entity_id=$1) or (t.entity_type=''RESPONSE'' and t.entity_id=any(private.retention_need_ids($2,''responses''))) or (t.entity_type=''CLARIFICATION'' and t.entity_id=any(private.retention_need_ids($2,''questions'')))'
 WHEN r='public.notification_deliveries' THEN 't.event_id in(select id from public.user_activity_events e where (e.entity_type=''NEED'' and e.entity_id=$1) or (e.entity_type=''RESPONSE'' and e.entity_id=any(private.retention_need_ids($2,''responses''))) or (e.entity_type=''CLARIFICATION'' and e.entity_id=any(private.retention_need_ids($2,''questions''))))'
 WHEN r='public.notification_push_attempts' THEN 't.delivery_id in(select d.id from public.notification_deliveries d join public.user_activity_events e on e.id=d.event_id where (e.entity_type=''NEED'' and e.entity_id=$1) or (e.entity_type=''RESPONSE'' and e.entity_id=any(private.retention_need_ids($2,''responses''))) or (e.entity_type=''CLARIFICATION'' and e.entity_id=any(private.retention_need_ids($2,''questions''))))'
 WHEN r='private.dispatch_match_facts_v1' THEN '(t.source_kind in(13,14) and t.need_id=$1) or (t.source_kind=7 and t.entity_key=any(array(select jsonb_array_elements_text(coalesce($2->''batchKeys'',''[]''::jsonb))))
  and not exists(select 1 from private.dispatch_match_facts_v1 other where other.source_kind=7 and other.entity_key=t.entity_key and other.payload is not null
   and (other.payload->>''purpose'' is distinct from ''NEED_SERVICE'' or (other.payload->>''source_review_id'' is not null
    and not(other.payload->>''source_review_id''=any(array(select x::text from unnest(private.retention_need_ids($2,''reviews'')) x))))))
  and not exists(select 1 from private.work_taxonomy_review_batches_v1 batch
   where private.dispatch_match_fact_key_v1(7::smallint,to_jsonb(batch))=t.entity_key
    and (batch.purpose is distinct from ''NEED_SERVICE'' or batch.source_review_id is null
     or not(batch.source_review_id=any(private.retention_need_ids($2,''reviews''))))))'
 ELSE 't.need_id=$1' END;
END $function$;
CREATE OR REPLACE FUNCTION private.retention_need_patch(r text,t jsonb,phase text)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE p jsonb:='{}'::jsonb; k text; marker jsonb:='{"erasedBy":"O10_PURPOSE_END"}'::jsonb;
BEGIN
 IF NOT(r=ANY(private.retention_need_relations())) OR phase NOT IN('PURPOSE_END','RETENTION_END')
 THEN RAISE EXCEPTION 'RETENTION_PATCH_NOT_ADMITTED';END IF;
 -- Unlink the known immutable fact chain before deleting it. A foreign chain
 -- is a shared-reference exception, never an implicit cascading rewrite.
 IF r='public.ai_structured_facts' AND t->'superseded_by'<>'null'::jsonb THEN
  RETURN jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('superseded_by',null));
 END IF;
 IF phase='RETENTION_END' THEN RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);END IF;
 IF r IN('public.need_sensitive','private.geo_privacy_20261121_preimage','public.ai_messages',
  'public.ai_structured_facts','public.ai_action_proposals','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results')
 THEN RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);END IF;
 IF r='private.need_revision_events' THEN
  p:=jsonb_build_object('previous_material_snapshot',(t->'previous_material_snapshot')-'privateLocation',
   'new_material_snapshot',(t->'new_material_snapshot')-'privateLocation');
 ELSIF r='private.ai_task_reviews' THEN p:=jsonb_build_object('envelope',marker);
 ELSIF r='private.ai_task_review_commands' THEN
  FOREACH k IN ARRAY ARRAY['evaluation_binding','evaluation','published'] LOOP
   IF t->k<>'null'::jsonb THEN p:=p||jsonb_build_object(k,marker);END IF;
  END LOOP;
 ELSIF r='private.ai_need_turn_commands' THEN
  p:=jsonb_build_object('prepared_input',null,'prepared_input_sha256',null);
  IF t->'receipt'<>'null'::jsonb THEN p:=p||jsonb_build_object('receipt',marker);END IF;
 ELSIF r IN('private.need_draft_save_commands','private.need_edit_commands') THEN
  p:=jsonb_build_object('result',marker);
 ELSIF r='public.ai_conversations' THEN
  -- The opaque conversation identity remains while its media/retry ledger is
  -- required. Its private payload has been erased as whole typed records.
  p:=jsonb_build_object('status','COMPLETED','retention_unbound_origin',false,
   'need_edit_base_fingerprint',null);
 END IF;
 -- Each changed column must equal its complete replacement. JSON containment
 -- would accept an old snapshot that still has the removed privateLocation
 -- key, or a marker object that still carries additional private fields.
 IF p='{}'::jsonb OR NOT EXISTS(SELECT 1 FROM jsonb_each(p) x
  WHERE t->x.key IS DISTINCT FROM x.value) THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('operation','UPDATE','patch',p);
END $function$;
CREATE OR REPLACE FUNCTION private.retention_need_row_blocker(j private.retention_jobs,r text,t jsonb)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE cid uuid; own uuid; peer uuid; rid uuid; path text; child text; more boolean;
BEGIN
 IF private.retention_need_account_held(j.account_id) THEN RETURN 'HELD';END IF;
 own:=nullif(coalesce(t->>'account_id',t->>'worker_account_id',t->>'asker_account_id',
  t->>'answered_by_account_id',t->>'actor_account_id',t->>'recipient_user_id',t->>'owner_account_id'),'')::uuid;
 -- These children carry only their immutable parent key. Their parent's
 -- account hold/closure fence protects the same personal copy, not all rows
 -- of this task. A missing parent is not permission to erase an unknown owner.
 IF r='public.notification_push_attempts' THEN
  SELECT recipient_user_id INTO own FROM public.notification_deliveries WHERE id=(t->>'delivery_id')::uuid;
  IF NOT FOUND THEN RETURN 'SHARED_REFERENCE';END IF;
 ELSIF r='public.marketplace_response_versions' THEN
  SELECT worker_account_id INTO own FROM public.marketplace_responses WHERE id=(t->>'response_id')::uuid;
  IF NOT FOUND THEN RETURN 'SHARED_REFERENCE';END IF;
 END IF;
 peer:=CASE WHEN r='private.dispatch_match_facts_v1' THEN nullif(t->>'peer_account_id','')::uuid END;
 FOREACH own IN ARRAY array_remove(ARRAY[own,peer],NULL::uuid) LOOP
  IF private.retention_need_account_held(own) THEN RETURN 'HELD';END IF;
  IF private.closure_account_restricted(own) THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 END LOOP;
 IF r='private.dispatch_match_facts_v1' AND t->>'source_kind'='7' THEN
  -- A tombstone has no payload. Keep the exact review/conversation mapping
  -- captured before parent cleanup so a later scoped hold still owns its key.
  FOR cid IN SELECT DISTINCT (value->>'conversationId')::uuid
   FROM jsonb_array_elements(coalesce(j.source_scope->'batchReferences','[]'::jsonb))
   WHERE value->>'key'=t->>'entity_key' LOOP
   IF private.retention_need_conversation_held(j.account_id,cid) THEN RETURN 'HELD';END IF;
   IF EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=cid)
    AND NOT EXISTS(SELECT 1 FROM private.retention_need_conversations(j.need_id) c WHERE c.id=cid AND c.exclusive)
   THEN RETURN 'SHARED_REFERENCE';END IF;
  END LOOP;
 END IF;
 cid:=CASE WHEN r='public.ai_conversations' THEN (t->>'id')::uuid ELSE nullif(t->>'conversation_id','')::uuid END;
 IF r IN('private.ai_task_review_commands','private.ai_task_review_pre_evaluations') THEN
  SELECT conversation_id INTO cid FROM private.ai_task_reviews WHERE id=(t->>'review_id')::uuid;
 END IF;
 IF r IN('private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_need_bindings_v1') THEN
  SELECT conversation_id INTO cid FROM private.ai_task_reviews WHERE id=(t->>'source_review_id')::uuid;
 END IF;
 IF cid IS NOT NULL THEN
  IF NOT EXISTS(SELECT 1 FROM private.retention_need_conversations(j.need_id) c WHERE c.id=cid AND c.exclusive)
   THEN RETURN 'SHARED_REFERENCE';END IF;
  IF private.retention_need_conversation_held(j.account_id,cid) THEN RETURN 'HELD';END IF;
  IF EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE conversation_id=cid AND state='PROCESSING')
   THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 END IF;
 -- A classifier flag is not an account/conversation legal hold. Only that
 -- concrete security message is restricted for the approved90d security
 -- period; unrelated text/facts/location copies continue to be erased.
 IF r='public.ai_messages' AND t->>'safety' IN('REVIEW','BLOCK')
 AND (t->>'created_at')::timestamptz+interval '7776000 seconds'>clock_timestamp()
 THEN RETURN 'HELD';END IF;
 IF r IN('private.ai_task_review_commands','private.ai_task_review_pre_evaluations','private.qa_ai_commands')
 AND t->>'state' IN('PROCESSING','EVALUATING') THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF r='public.ai_structured_facts' AND EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE superseded_by=(t->>'id')::uuid)
 AND t->'superseded_by'='null'::jsonb THEN RETURN 'SHARED_REFERENCE';END IF;
 IF r='private.dispatch_publications_v1' THEN
  IF t->'audience_completed_at'='null'::jsonb AND t->'stopped_at'='null'::jsonb THEN RETURN 'PRODUCER_UNSETTLED';END IF;
  IF EXISTS(SELECT 1 FROM private.dispatch_publication_members_v1 m WHERE m.need_id=j.need_id
    AND private.retention_need_account_held(m.worker_account_id)) THEN RETURN 'HELD';END IF;
 END IF;
 IF r='private.dispatch_match_facts_v1' AND EXISTS(SELECT 1 FROM private.dispatch_publications_v1
  WHERE need_id=j.need_id AND audience_completed_at IS NULL AND stopped_at IS NULL)
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF r='private.owned_media_assets' THEN
  IF t->>'scope'<>'TASK' OR own IS DISTINCT FROM j.account_id THEN RETURN 'SHARED_REFERENCE';END IF;
  IF t->>'dispatch_state'='DISPATCHING' OR t->>'state'='PROCESSING' THEN RETURN 'PRODUCER_UNSETTLED';END IF;
  path:=t->>'storage_path';
  IF path IS NOT NULL THEN
   IF private.closure_erasure_media_protected_v5(j.account_id,path) THEN RETURN 'HELD';END IF;
   IF NOT private.retention_need_media_exclusive(j.need_id,(t->>'id')::uuid) THEN RETURN 'SHARED_REFERENCE';END IF;
   IF NOT EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND asset_id=(t->>'id')::uuid
     AND object_path=path AND state='VERIFIED') OR EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='profile-media' AND name=path)
   THEN RETURN 'STORAGE_PENDING';END IF;
  END IF;
 END IF;
 IF r='public.ai_conversations' AND j.phase='RETENTION_END'
 AND EXISTS(SELECT 1 FROM private.owned_media_assets WHERE conversation_id=cid) THEN RETURN 'STORAGE_PENDING';END IF;
 IF r='public.ai_conversations' AND j.phase='RETENTION_END' AND (
  EXISTS(SELECT 1 FROM private.ai_task_reviews WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_need_open_commands WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.need_draft_save_commands WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.classification_turn_hints WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM public.ai_messages WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM public.ai_action_proposals WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_pending WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_results WHERE conversation_id=cid)
 ) THEN RETURN 'SHARED_REFERENCE';END IF;
 IF r IN('public.needs','public.need_sensitive','private.need_publication_decisions')
 AND EXISTS(SELECT 1 FROM private.safety_reports WHERE need_id=j.need_id) THEN RETURN 'HELD';END IF;
 IF r='public.needs' AND j.phase='RETENTION_END' THEN
  FOREACH child IN ARRAY private.retention_need_relations() LOOP
   IF child='public.needs' THEN CONTINUE;END IF;
   EXECUTE format('SELECT EXISTS(SELECT 1 FROM %s t WHERE (%s))',child::regclass,private.retention_need_scope(child))
    INTO more USING j.need_id,j.source_scope;
   IF more THEN RETURN 'SHARED_REFERENCE';END IF;
  END LOOP;
 END IF;
 RETURN NULL;
END $function$;
CREATE OR REPLACE FUNCTION private.retention_need_media_exclusive(nid uuid,aid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT coalesce((SELECT m.scope='TASK' AND m.account_id=n.requester_account_id
  AND m.storage_path=m.account_id::text||'/v5/'||m.id::text||'/'||m.sanitized_sha256||'.jpg'
  AND EXISTS(SELECT 1 FROM private.retention_need_conversations(n.id) c WHERE c.id=m.conversation_id AND c.exclusive)
  AND NOT EXISTS(SELECT 1 FROM public.needs other WHERE other.id<>n.id AND m.storage_path=ANY(other.public_photo_paths))
  AND NOT EXISTS(SELECT 1 FROM private.need_publication_decisions d WHERE d.need_id<>n.id AND m.storage_path=ANY(d.public_media_refs))
  AND NOT EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.avatar_path=m.storage_path
    OR jsonb_path_exists(to_jsonb(p.portfolio),'$.** ? (@ == $path)',jsonb_build_object('path',m.storage_path)))
  AND NOT EXISTS(SELECT 1 FROM public.ai_structured_facts f WHERE f.fact_key='need.public_photo_paths'
    AND jsonb_path_exists(f.fact_value,'$.** ? (@ == $path)',jsonb_build_object('path',m.storage_path))
    AND NOT EXISTS(SELECT 1 FROM private.retention_need_conversations(n.id) c WHERE c.id=f.conversation_id AND c.exclusive))
  AND NOT EXISTS(SELECT 1 FROM private.owned_media_assets other WHERE other.id<>m.id AND other.storage_path=m.storage_path)
 FROM private.owned_media_assets m JOIN public.needs n ON n.id=nid WHERE m.id=aid),false);
$function$;
CREATE OR REPLACE FUNCTION private.retention_storage_path_retired(p_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.retention_storage_actions
  WHERE bucket='profile-media' AND object_path=p_path AND first_dispatched_at IS NOT NULL);
$function$;
CREATE OR REPLACE FUNCTION private.retention_assert_media_path_available(p_path text)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE account uuid;
BEGIN
 -- The canonical owner is in the immutable task-photo path even before its
 -- first retention action exists. Taking this lock only after finding an
 -- action would miss a concurrent first dispatch/new reference transaction.
 IF p_path IS NULL OR p_path !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/v5/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/[0-9a-f]{64}[.]jpg$'
 THEN RETURN;END IF;
 account:=split_part(p_path,'/',1)::uuid;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 -- This VOLATILE helper reads after the lock, not from a pre-wait statement
 -- snapshot. first_dispatched_at survives retry and VERIFIED reconciliation.
 IF private.retention_storage_path_retired(p_path) THEN
  RAISE EXCEPTION 'RETENTION_STORAGE_PATH_RETIRED' USING ERRCODE='55000';
 END IF;
END $function$;
CREATE OR REPLACE FUNCTION private.retention_storage_write_fence()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
BEGIN
 -- A rename/update must not move a dispatched object outside the exact path
 -- the worker is reconciling. DELETE remains the existing Storage operation.
 IF TG_OP='UPDATE' AND OLD.bucket_id='profile-media' THEN
  PERFORM private.retention_assert_media_path_available(OLD.name);
 END IF;
 IF NEW.bucket_id='profile-media' THEN
  PERFORM private.retention_assert_media_path_available(NEW.name);
 END IF;
 RETURN NEW;
END $function$;
CREATE OR REPLACE FUNCTION private.retention_storage_document(a private.retention_storage_actions,j private.retention_jobs)
RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog
AS $function$
 SELECT jsonb_build_object('jobId',a.job_id,'actionId',a.id,'attemptId',a.attempt_id,'accountId',a.account_id,
  'kind','STORAGE_DELETE','state',a.state,'bucket',a.bucket,'objectPath',a.object_path,'policySha256',j.policy_sha256);
$function$;
CREATE OR REPLACE FUNCTION private.retention_storage_authorized(j private.retention_jobs,a private.retention_storage_actions)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE b jsonb;v jsonb;m private.owned_media_assets;
BEGIN
 IF j.id IS NULL OR a.job_id IS DISTINCT FROM j.id OR a.account_id IS DISTINCT FROM j.account_id
 OR j.dataset IS DISTINCT FROM 'NEED_TERMINAL_UNAGREED' OR j.phase IS DISTINCT FROM 'RETENTION_END'
 OR j.status IS DISTINCT FROM 'WAITING' OR j.last_code IS DISTINCT FROM 'STORAGE_PENDING'
 OR a.bucket IS DISTINCT FROM 'profile-media' THEN RETURN false;END IF;
 b:=private.retention_need_binding();v:=private.retention_need_candidate(j.need_id);
 IF b IS NULL OR b->>'policyId' IS DISTINCT FROM j.policy_id::text
 OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 OR NOT coalesce(private.retention_ai_source_ready(),false)
 OR v IS NULL OR v->>'phase' IS DISTINCT FROM 'RETENTION_END' OR v->'due' IS DISTINCT FROM 'true'::jsonb
 OR v->>'accountId' IS DISTINCT FROM j.account_id::text
 OR v->>'sha256' IS DISTINCT FROM j.source_sha256 OR private.closure_account_restricted(j.account_id)
 THEN RETURN false;END IF;
 SELECT * INTO m FROM private.owned_media_assets WHERE id=a.asset_id;
 RETURN FOUND AND m.account_id=j.account_id AND m.storage_path=a.object_path
  AND m.dispatch_state<>'DISPATCHING' AND m.state<>'PROCESSING'
  AND coalesce(private.retention_need_media_exclusive(j.need_id,m.id),false)
  AND private.closure_erasure_media_protected_v5(j.account_id,m.storage_path) IS false;
END $function$;
CREATE OR REPLACE FUNCTION public.rpc_claim_retention_storage_action_service()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE candidate record;j private.retention_jobs;a private.retention_storage_actions;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 IF private.retention_need_binding() IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');END IF;
 FOR candidate IN SELECT a0.id,a0.account_id,a0.job_id FROM private.retention_storage_actions a0
  WHERE a0.state<>'VERIFIED' ORDER BY coalesce(a0.last_checked_at,a0.created_at),a0.id LIMIT 100 LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id)) THEN CONTINUE;END IF;
  IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||candidate.account_id::text,0)) THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE id=candidate.job_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE;END IF;
  PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN CONTINUE;END IF;
  IF NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(j.account_id)) THEN CONTINUE;END IF;
  SELECT * INTO a FROM private.retention_storage_actions WHERE id=candidate.id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR a.state='VERIFIED' THEN CONTINUE;END IF;
  PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE;END IF;
  UPDATE private.retention_storage_actions SET last_checked_at=clock_timestamp() WHERE id=a.id;
  IF private.retention_storage_authorized(j,a) IS NOT true THEN CONTINUE;END IF;
  -- Same F-325 recovery as closure: a genuinely present immutable object after
  -- the bounded dispatch lease gets a new attempt. Unknown is never absence.
  IF a.state='DISPATCHED' AND a.dispatched_at<=clock_timestamp()-interval '15 minutes'
   AND EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path) THEN
   UPDATE private.retention_storage_actions SET state='PENDING',attempt_id=gen_random_uuid(),dispatched_at=NULL
    WHERE id=a.id RETURNING * INTO a;
  END IF;
  RETURN private.retention_storage_document(a,j);
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;
CREATE OR REPLACE FUNCTION public.rpc_dispatch_retention_storage_action_service(p_job_id uuid,p_action_id uuid,p_attempt_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE j private.retention_jobs;a private.retention_storage_actions;account uuid;admitted boolean:=false;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';END IF;
 IF p_job_id IS NULL OR p_action_id IS NULL OR p_attempt_id IS NULL
 THEN RAISE EXCEPTION 'RETENTION_INPUT_INVALID' USING ERRCODE='22023';END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT account_id INTO account FROM private.retention_jobs WHERE id=p_job_id;
 IF account IS NULL THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(account));
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF NOT FOUND OR j.account_id IS DISTINCT FROM account THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
 IF NOT FOUND OR a.attempt_id IS DISTINCT FROM p_attempt_id OR a.account_id IS DISTINCT FROM j.account_id
 THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF a.state='VERIFIED' THEN RETURN jsonb_build_object('admitted',false,'action',private.retention_storage_document(a,j));END IF;
 PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE;
 IF private.retention_storage_authorized(j,a) IS NOT true THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 IF a.state='PENDING' THEN
  UPDATE private.retention_storage_actions SET state='DISPATCHED',first_dispatched_at=coalesce(first_dispatched_at,clock_timestamp()),
   dispatched_at=clock_timestamp(),last_checked_at=clock_timestamp()
   WHERE id=a.id RETURNING * INTO a;admitted:=true;
 END IF;
 RETURN jsonb_build_object('admitted',admitted,'action',private.retention_storage_document(a,j));
END $function$;
CREATE OR REPLACE FUNCTION public.rpc_complete_retention_storage_action_service(p_job_id uuid,p_action_id uuid,p_attempt_id uuid,p_evidence text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE j private.retention_jobs;a private.retention_storage_actions;account uuid;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';END IF;
 IF p_job_id IS NULL OR p_action_id IS NULL OR p_attempt_id IS NULL
 THEN RAISE EXCEPTION 'RETENTION_INPUT_INVALID' USING ERRCODE='22023';END IF;
 IF p_evidence IS DISTINCT FROM 'STORAGE_OBJECT_ABSENT' THEN RAISE EXCEPTION 'RETENTION_EVIDENCE_INVALID' USING ERRCODE='22023';END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT account_id INTO account FROM private.retention_jobs WHERE id=p_job_id;
 IF account IS NULL THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(account));
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF NOT FOUND OR j.account_id IS DISTINCT FROM account THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
 IF NOT FOUND OR a.attempt_id IS DISTINCT FROM p_attempt_id OR a.account_id IS DISTINCT FROM j.account_id
 THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF a.state='PENDING' THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_DISPATCHED' USING ERRCODE='PT409';END IF;
 IF a.state='VERIFIED' THEN RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);END IF;
 PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE;
 IF private.retention_storage_authorized(j,a) IS NOT true THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 IF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path)
 THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_ABSENT' USING ERRCODE='55000';END IF;
 UPDATE private.retention_storage_actions SET state='VERIFIED',verified_at=clock_timestamp(),last_checked_at=clock_timestamp()
  WHERE id=a.id RETURNING * INTO a;
 UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp() WHERE id=j.id;
 RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);
END $function$;
CREATE OR REPLACE FUNCTION private.guard_need_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  token text := current_setting('uskoci.need_lifecycle', true);
  material boolean;
begin
 IF TG_OP='INSERT' OR NEW.public_photo_paths IS DISTINCT FROM OLD.public_photo_paths THEN
  PERFORM private.retention_assert_media_path_available(p) FROM unnest(NEW.public_photo_paths) p;
 END IF;

 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if (tg_op='INSERT' and (new.task_country_code is not null or new.task_timezone is not null))
    or (tg_op='UPDATE' and (new.task_country_code is distinct from old.task_country_code or new.task_timezone is distinct from old.task_timezone)) then
    if current_setting('uskoci.need_region',true) is distinct from 'CONFIRMED_REVIEW' then
      raise exception 'NEED_COUNTRY_REQUIRES_CONFIRMED_REVIEW' using errcode='42501';
    end if;
    perform private.require_location_country(to_jsonb(new.task_country_code));
    if new.task_timezone is distinct from (select default_timezone from private.location_market_configs where country_code=new.task_country_code) then
      raise exception 'NEED_COUNTRY_TIMEZONE_MISMATCH' using errcode='22023';
    end if;
  end if;
  if not exists (
    select 1 from public.app_profiles p
     where p.id = new.requester_profile_id
       and p.account_id = new.requester_account_id
       and p.kind = 'REQUESTER'
  ) then
    raise exception using errcode='42501', message='PROFILE_NOT_OWNED_BY_ACCOUNT';
  end if;

  if tg_op = 'INSERT' then
    if new.status <> 'DRAFT'
       and not (new.status = 'PUBLISHED' and token = 'PUBLISH') then
      raise exception using errcode='22023', message='NEED_MUST_START_AS_DRAFT';
    end if;
    if token is null then
      new.urgent := false;
      new.urgent_activated_at := null;
      new.urgent_expires_at := null;
      new.urgent_policy_version := null;
      new.published_at := null;
    end if;
    return new;
  end if;

  if old.status in ('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')
     and (
       (to_jsonb(new) - array['urgent','updated_at'])
         is distinct from
       (to_jsonb(old) - array['urgent','updated_at'])
       or (not coalesce(old.urgent, false) and coalesce(new.urgent, false))
     ) then
    raise exception using errcode='22023', message='NEED_TERMINAL_IMMUTABLE';
  end if;

  if new.requester_account_id <> old.requester_account_id then
    raise exception using errcode='42501', message='NEED_OWNER_IMMUTABLE';
  end if;

  material :=
       new.task_country_code is distinct from old.task_country_code
    or new.task_timezone is distinct from old.task_timezone
    or
       new.title is distinct from old.title
    or new.description is distinct from old.description
    or new.category is distinct from old.category
    or new.required_slots is distinct from old.required_slots
    or new.mode is distinct from old.mode
    or new.requester_price_rsd is distinct from old.requester_price_rsd
    or new.price_basis is distinct from old.price_basis
    or new.required_skills is distinct from old.required_skills
    or new.required_tools is distinct from old.required_tools
    or new.required_vehicles is distinct from old.required_vehicles
    or new.required_licenses is distinct from old.required_licenses
    or new.minimum_experience_years is distinct from old.minimum_experience_years
    or new.verified_identity_required is distinct from old.verified_identity_required
    or new.schedule_kind is distinct from old.schedule_kind
    or new.starts_at is distinct from old.starts_at
    or new.ends_at is distinct from old.ends_at
    or new.execution_location_mode is distinct from old.execution_location_mode
    or new.approximate_lat is distinct from old.approximate_lat
    or new.approximate_lng is distinct from old.approximate_lng
    or new.approximate_city is distinct from old.approximate_city
    or new.approximate_area is distinct from old.approximate_area
    or new.public_photo_paths is distinct from old.public_photo_paths;

  if token = 'CONFIRM_EDIT' then
    if old.status not in ('DRAFT','PUBLISHED','SELECTION') or new.status <> 'DRAFT' then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_STATUS_INVALID';
    end if;
    if new.revision <> old.revision + 1 then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_REVISION_INVALID';
    end if;
    if exists (select 1 from public.agreements a where a.need_id = old.id)
       or exists (select 1 from public.need_selections s where s.need_id = old.id)
       or exists (select 1 from public.marketplace_responses r where r.need_id = old.id and r.status = 'SELECTED') then
      raise exception using errcode='P0001', message='NEED_EDIT_LOCKED_AFTER_FIRST_DOGOVOR';
    end if;
    if new.published_at is not null then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_PUBLICATION_METADATA_NOT_CLEARED';
    end if;
    if coalesce(new.urgent, false)
       or new.urgent_activated_at is not null
       or new.urgent_expires_at is not null
       or new.urgent_policy_version is not null then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_URGENT_METADATA_NOT_CLEARED';
    end if;
    return new;
  end if;

  -- R09: the publication/revision witness cannot be refreshed by an empty
  -- or unrelated lifecycle token. CONFIRM_EDIT and authorized closure return
  -- above; the only remaining publication writer is canonical DRAFT->PUBLISHED.
  if new.revision is distinct from old.revision then
    raise exception 'NEED_REVISION_IS_SERVER_OWNED' using errcode='42501';
  end if;
  if new.published_at is distinct from old.published_at
     and (token is distinct from 'PUBLISH' or old.status <> 'DRAFT' or new.status <> 'PUBLISHED') then
    raise exception 'PUBLISHED_AT_IS_SERVER_OWNED' using errcode='42501';
  end if;

  if new.status is distinct from old.status then
    if not (
         (token = 'PUBLISH' and old.status = 'DRAFT' and new.status = 'PUBLISHED')
      or (token = 'SELECT' and old.status in ('PUBLISHED','SELECTION') and new.status in ('SELECTION','ACTIVE'))
      or (token = 'CANCEL_NEED' and old.status in ('DRAFT','PUBLISHED','SELECTION') and new.status = 'CANCELLED')
      or (token = 'CANCEL_AGREEMENT' and old.status in ('ACTIVE','SELECTION') and new.status = 'SELECTION')
      or (token = 'EXPIRE' and old.status in ('PUBLISHED','SELECTION') and new.status = 'EXPIRED')
      or (token = 'COMPLETE' and old.status in ('ACTIVE','SELECTION') and new.status = 'COMPLETED')
    ) then
      raise exception using errcode='22023', message='NEED_STATUS_TRANSITION_REQUIRES_RPC';
    end if;
  end if;

  if token is null then
    if new.revision is distinct from old.revision then
      raise exception using errcode='42501', message='NEED_REVISION_IS_SERVER_OWNED';
    end if;
    if new.urgent is distinct from old.urgent then raise exception using errcode='42501', message='URGENT_IS_SERVER_OWNED'; end if;
    if new.urgent_activated_at is distinct from old.urgent_activated_at then raise exception using errcode='42501', message='URGENT_ACTIVATED_AT_IS_SERVER_OWNED'; end if;
    if new.urgent_expires_at is distinct from old.urgent_expires_at then raise exception using errcode='42501', message='URGENT_EXPIRES_AT_IS_SERVER_OWNED'; end if;
    if new.urgent_policy_version is distinct from old.urgent_policy_version then raise exception using errcode='42501', message='URGENT_POLICY_VERSION_IS_SERVER_OWNED'; end if;
    if new.published_at is distinct from old.published_at then raise exception using errcode='42501', message='PUBLISHED_AT_IS_SERVER_OWNED'; end if;
  end if;

  if material then
    if old.status in ('PUBLISHED','SELECTION') then
      raise exception using errcode='22023', message='PUBLIC_NEED_EDIT_REQUIRES_CONFIRM_COMMAND';
    elsif old.status <> 'DRAFT' then
      raise exception using errcode='P0001', message='NEED_NOT_EDITABLE';
    end if;
  end if;

  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION private.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  new.updated_at := statement_timestamp();
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION private.ai_task_review_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;
 raise exception 'TASK_REVIEW_IMMUTABLE' using errcode='55000'; end $function$;
CREATE OR REPLACE FUNCTION private.reject_need_publication_decision_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  raise exception 'PUBLICATION_DECISION_IMMUTABLE' using errcode='55000';
end;
$function$;
CREATE OR REPLACE FUNCTION private.guard_ai_fact_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_role text:=auth.role();
  v_only_subject_binding boolean;
  v_only_supersede_start boolean;
  v_only_supersede_link boolean;
  v_need_owner uuid;
  v_need_status text;
  v_conv_account uuid;
  v_conv_schema text;
  v_conv_status text;
  v_conv_bound_need uuid;
begin
 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  -- This trigger guards UPDATE only.
  if tg_op<>'UPDATE' then return new; end if;

  -- ------------------------------------------------------------
  -- 1) RU-2 canonical DRAFT binding.
  -- Exactly one field may change: subject_need_id NULL -> one newly selected
  -- DRAFT Need owned by the same account. The V2 conversation must still be
  -- OPEN and unbound; rpc_save_need_draft_from_review binds the conversation
  -- only after every fact has passed this guard.
  -- ------------------------------------------------------------
  v_only_subject_binding:=
       old.fact_schema_version='NEED_FACT_V2'
   and new.fact_schema_version='NEED_FACT_V2'
   and old.subject_need_id is null
   and new.subject_need_id is not null
   and (to_jsonb(new)-'subject_need_id') is not distinct from (to_jsonb(old)-'subject_need_id');

  if v_only_subject_binding then
    if v_uid is null or new.account_id is distinct from v_uid then
      raise exception 'FACT_SUBJECT_BIND_REQUIRES_OWNER_COMMAND' using errcode='42501';
    end if;

    select n.requester_account_id,n.status
      into v_need_owner,v_need_status
      from public.needs n
     where n.id=new.subject_need_id;
    if not found
       or v_need_owner is distinct from new.account_id
       or v_need_status<>'DRAFT' then
      raise exception 'FACT_SUBJECT_BIND_TARGET_INVALID' using errcode='42501';
    end if;

    select c.account_id,c.fact_schema_version,c.status,c.bound_need_id
      into v_conv_account,v_conv_schema,v_conv_status,v_conv_bound_need
      from public.ai_conversations c
     where c.id=new.conversation_id;
    if not found
       or v_conv_account is distinct from new.account_id
       or v_conv_schema<>'NEED_FACT_V2'
       or v_conv_status<>'OPEN'
       or v_conv_bound_need is not null then
      raise exception 'FACT_SUBJECT_BIND_CONVERSATION_INVALID' using errcode='42501';
    end if;

    return new;
  end if;

  -- ------------------------------------------------------------
  -- 2) Supersession start.
  -- Old live fact becomes superseded. No content/provenance field may change.
  -- This is used both by owner typed correction and the service-only V2 writer.
  -- ------------------------------------------------------------
  v_only_supersede_start:=
       old.superseded_at is null
   and new.superseded_at is not null
   and new.superseded_by is not distinct from old.superseded_by
   and (to_jsonb(new)-'superseded_at'-'superseded_by')
       is not distinct from
       (to_jsonb(old)-'superseded_at'-'superseded_by');

  if v_only_supersede_start then
    if not (
      (v_uid is not null and new.account_id=v_uid)
      or v_role='service_role'
    ) then
      raise exception 'FACT_SUPERSEDE_REQUIRES_OWNER_OR_SERVICE' using errcode='42501';
    end if;
    return new;
  end if;

  -- ------------------------------------------------------------
  -- 3) Supersession link.
  -- After the replacement fact exists, the already-superseded row may receive
  -- only superseded_by, and that target must be the live replacement for the
  -- same account/conversation/key/schema.
  -- ------------------------------------------------------------
  v_only_supersede_link:=
       old.superseded_at is not null
   and new.superseded_at is not distinct from old.superseded_at
   and old.superseded_by is null
   and new.superseded_by is not null
   and (to_jsonb(new)-'superseded_by') is not distinct from (to_jsonb(old)-'superseded_by');

  if v_only_supersede_link then
    if not (
      (v_uid is not null and new.account_id=v_uid)
      or v_role='service_role'
    ) then
      raise exception 'FACT_SUPERSEDE_LINK_REQUIRES_OWNER_OR_SERVICE' using errcode='42501';
    end if;
    if not exists (
      select 1
        from public.ai_structured_facts r
       where r.id=new.superseded_by
         and r.account_id=new.account_id
         and r.conversation_id=new.conversation_id
         and r.fact_key=new.fact_key
         and r.fact_schema_version=new.fact_schema_version
         and r.superseded_at is null
    ) then
      raise exception 'FACT_SUPERSEDE_LINK_TARGET_INVALID' using errcode='42501';
    end if;
    return new;
  end if;

  -- ------------------------------------------------------------
  -- 4) Human confirmation. Existing semantics preserved: owner only, immutable
  -- fact content, one allowed status transition, confirmation metadata derived.
  -- ------------------------------------------------------------
  if new.account_id is distinct from v_uid then
    raise exception 'FACT_NOT_OWNED_BY_CALLER' using errcode='42501';
  end if;

  if new.fact_key is distinct from old.fact_key then raise exception 'FACT_KEY_IMMUTABLE' using errcode='42501'; end if;
  if new.fact_value is distinct from old.fact_value then raise exception 'FACT_VALUE_IMMUTABLE' using errcode='42501'; end if;
  if new.source is distinct from old.source then raise exception 'FACT_SOURCE_IMMUTABLE' using errcode='42501'; end if;
  if new.evidence_excerpt is distinct from old.evidence_excerpt then raise exception 'FACT_EVIDENCE_IMMUTABLE' using errcode='42501'; end if;
  if new.scope is distinct from old.scope then raise exception 'FACT_SCOPE_IMMUTABLE' using errcode='42501'; end if;
  if new.confidence is distinct from old.confidence then raise exception 'FACT_CONFIDENCE_IMMUTABLE' using errcode='42501'; end if;
  if new.conversation_id is distinct from old.conversation_id then raise exception 'FACT_CONVERSATION_IMMUTABLE' using errcode='42501'; end if;
  if new.subject_need_id is distinct from old.subject_need_id then raise exception 'FACT_SUBJECT_IMMUTABLE' using errcode='42501'; end if;
  if new.fact_schema_version is distinct from old.fact_schema_version then raise exception 'FACT_SCHEMA_IMMUTABLE' using errcode='42501'; end if;
  if new.value_type is distinct from old.value_type then raise exception 'FACT_VALUE_TYPE_IMMUTABLE' using errcode='42501'; end if;
  if new.display_value is distinct from old.display_value then raise exception 'FACT_DISPLAY_IMMUTABLE' using errcode='42501'; end if;
  if new.superseded_at is distinct from old.superseded_at
     or new.superseded_by is distinct from old.superseded_by then
    raise exception 'FACT_SUPERSESSION_REQUIRES_CANONICAL_PATH' using errcode='42501';
  end if;

  if new.status is distinct from old.status then
    if not (old.status in ('NEEDS_CONFIRMATION','INFERRED','UNKNOWN') and new.status='CONFIRMED') then
      raise exception 'INVALID_FACT_STATUS_TRANSITION'
        using errcode='22023',detail=old.status||' -> '||new.status;
    end if;
    new.confirmed_by_user_id:=v_uid;
    new.confirmed_at:=statement_timestamp();
  elsif new.confirmed_at is distinct from old.confirmed_at
     or new.confirmed_by_user_id is distinct from old.confirmed_by_user_id then
    raise exception 'CONFIRMED_METADATA_REQUIRES_STATUS_TRANSITION' using errcode='42501';
  end if;

  return new;
end
$function$;
CREATE OR REPLACE FUNCTION private.guard_need_edit_base_marker()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;
begin
 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if tg_op='UPDATE' then
    if new.need_edit_base_fingerprint is distinct from old.need_edit_base_fingerprint
       or (old.need_edit_base_fingerprint is not null and (
         new.bound_need_id is distinct from old.bound_need_id or new.account_id is distinct from old.account_id
         or new.purpose is distinct from old.purpose or new.fact_schema_version is distinct from old.fact_schema_version)) then
      raise exception 'EDIT_BASE_CONTEXT_SERVER_OWNED' using errcode='42501';
    end if;
    return new;
  end if;
  if new.need_edit_base_fingerprint is not null then raise exception 'EDIT_BASE_CONTEXT_SERVER_OWNED' using errcode='42501'; end if;
  if new.bound_need_id is not null and new.purpose='NEED_INTAKE' and new.fact_schema_version='NEED_FACT_V2' then
    select * into n from public.needs where id=new.bound_need_id for update;
    if found and n.status in('DRAFT','PUBLISHED','SELECTION') then
      if auth.uid() is null or n.requester_account_id is distinct from auth.uid() or new.account_id is distinct from auth.uid()
         or new.status<>'OPEN' then raise exception 'EDIT_BASE_CONTEXT_SERVER_OWNED' using errcode='42501'; end if;
      perform 1 from public.need_geography where need_id=n.id for share;
      perform 1 from public.need_sensitive where need_id=n.id for share;
      perform 1 from public.need_requirement_details where need_id=n.id for share;
      new.need_edit_base_fingerprint:=private.need_edit_base_marker(n.id);
    end if;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION private.guard_retention_ai_origin()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_op='INSERT' then
   new.retention_unbound_origin:=new.purpose='NEED_INTAKE' and new.bound_need_id is null and new.need_edit_base_fingerprint is null;
   new.retention_abandoned_at:=case when new.status='ABANDONED' then clock_timestamp() else null end;
 else
   new.retention_unbound_origin:=old.retention_unbound_origin and new.retention_unbound_origin
     and new.account_id=old.account_id and new.purpose=old.purpose and new.bound_need_id is null and new.need_edit_base_fingerprint is null;
   new.retention_abandoned_at:=case when new.status<>'ABANDONED' then null
     when old.status='ABANDONED' then old.retention_abandoned_at else clock_timestamp() end;
 end if;
 return new;
end $function$;
CREATE OR REPLACE FUNCTION private.dispatch_match_fact_capture_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE spec jsonb;kind smallint;old_doc jsonb;new_doc jsonb;image jsonb;current_doc jsonb;
 old_key text;new_key text;predicate text;owned uuid;peer uuid;profile uuid;need uuid;
BEGIN
 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 -- R10's exact row certificate owns authorized source erasure. Never turn its
 -- redaction into a fresh, personal journal tombstone after the journal step.
 IF TG_OP IN('UPDATE','DELETE') AND private.closure_redaction_allowed_v5(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) ELSE NULL END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD; END IF; RETURN NEW;
 END IF;
 SELECT s INTO spec FROM jsonb_array_elements(private.dispatch_match_fact_sources_v1()) s
 WHERE s->>'relation'=TG_TABLE_SCHEMA||'.'||TG_TABLE_NAME;
 IF spec IS NULL OR TG_OP NOT IN('INSERT','UPDATE','DELETE') THEN RAISE EXCEPTION 'DISPATCH_FACT_SOURCE_NOT_ADMITTED'; END IF;
 kind:=(spec->>'source_kind')::smallint;
 IF TG_OP<>'INSERT' THEN old_doc:=to_jsonb(OLD);old_key:=private.dispatch_match_fact_key_v1(kind,old_doc);END IF;
 IF TG_OP<>'DELETE' THEN new_doc:=to_jsonb(NEW);new_key:=private.dispatch_match_fact_key_v1(kind,new_doc);END IF;
 IF TG_OP='UPDATE' AND old_key=new_key
  AND private.dispatch_match_fact_project_v1(kind,old_doc)=private.dispatch_match_fact_project_v1(kind,new_doc) THEN RETURN NEW; END IF;
 SELECT string_agg(format('t.%I=v.%I',k,k),' AND ') INTO predicate FROM jsonb_array_elements_text(spec->'key') k;
 -- Read the current row by its verified primary/unique key. An AFTER trigger can
 -- have recursively changed it; writing stale outer NEW would lose that fact.
 FOR image IN SELECT d FROM (VALUES(old_doc),(new_doc)) docs(d)
  WHERE d IS NOT NULL AND (TG_OP<>'UPDATE' OR d=new_doc OR old_key IS DISTINCT FROM new_key) LOOP
  EXECUTE format('SELECT to_jsonb(t) FROM %I.%I t CROSS JOIN LATERAL jsonb_populate_record(NULL::%I.%I,$1) v WHERE %s',
   TG_TABLE_SCHEMA,TG_TABLE_NAME,TG_TABLE_SCHEMA,TG_TABLE_NAME,predicate) INTO current_doc USING image;
  owned:=((coalesce(current_doc,image))->>(spec->>'export_owner'))::uuid;
  peer:=((coalesce(current_doc,image))->>(spec->>'peer_column'))::uuid;
  profile:=((coalesce(current_doc,image))->>(spec->>'profile_column'))::uuid;
  need:=((coalesce(current_doc,image))->>(spec->>'need_column'))::uuid;
  INSERT INTO private.dispatch_match_facts_v1(source_kind,entity_key,owner_account_id,peer_account_id,worker_profile_id,need_id,deleted,payload)
  VALUES(kind,private.dispatch_match_fact_key_v1(kind,image),owned,peer,profile,need,current_doc IS NULL,
   private.dispatch_match_fact_project_v1(kind,current_doc));
 END LOOP;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;RETURN NEW;
END $function$;
CREATE OR REPLACE FUNCTION private.guard_remaining_search_close_fields()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 IF current_user='postgres' AND TG_OP IN('UPDATE','DELETE')
 AND private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.remaining_search_closed_at is distinct from old.remaining_search_closed_at
     or new.remaining_search_closed_by_account_id is distinct from old.remaining_search_closed_by_account_id
     or new.remaining_search_close_reason is distinct from old.remaining_search_close_reason then
    if current_setting('uskoci.need_lifecycle', true) is distinct from 'CLOSE_REMAINING_SEARCH' then
      raise exception 'REMAINING_SEARCH_STATE_IS_SERVER_OWNED' using errcode='42501';
    end if;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION private.guard_ai_fact_schema()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_conversation_schema text;
  v_registry_type text;
begin
 IF NEW.fact_key='need.public_photo_paths' AND jsonb_typeof(NEW.fact_value)='array' THEN
  PERFORM private.retention_assert_media_path_available(p) FROM jsonb_array_elements_text(NEW.fact_value) p;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  select fact_schema_version
    into v_conversation_schema
    from public.ai_conversations
   where id=new.conversation_id;

  if not found then
    raise exception 'AI_CONVERSATION_NOT_FOUND' using errcode='23503';
  end if;

  if v_conversation_schema is distinct from new.fact_schema_version then
    raise exception 'AI_FACT_SCHEMA_MISMATCH' using errcode='22023';
  end if;

  if new.fact_schema_version='NEED_FACT_V2' then
    select value_type into v_registry_type
      from private.need_fact_registry
     where fact_key=new.fact_key;
    if not found or v_registry_type is distinct from new.value_type then
      raise exception 'V2_FACT_REGISTRY_MISMATCH' using errcode='22023',detail=new.fact_key;
    end if;
    if coalesce(char_length(btrim(new.display_value)),0)<1 then
      raise exception 'V2_FACT_DISPLAY_REQUIRED' using errcode='22023',detail=new.fact_key;
    end if;
    perform private.validate_need_v2_fact(new.fact_key,new.fact_value);
    if new.fact_key='need.verified_identity_required' and new.fact_value='true'::jsonb
     and (tg_op='INSERT' or new.fact_key is distinct from old.fact_key or new.fact_value is distinct from old.fact_value
      or new.conversation_id is distinct from old.conversation_id or new.fact_schema_version is distinct from old.fact_schema_version)
     and (tg_op='INSERT' and new.source='SYSTEM_DERIVED' and new.status='CONFIRMED'
      and new.confirmed_by_user_id=new.account_id and new.confirmed_at is not null
      and exists(select 1 from public.ai_conversations c join public.needs n on n.id=c.bound_need_id
       where c.id=new.conversation_id and c.account_id=new.account_id and n.requester_account_id=c.account_id
        and n.id=new.subject_need_id and n.verified_identity_required and c.purpose='NEED_INTAKE'
        and c.fact_schema_version='NEED_FACT_V2' and c.status='OPEN')) is not true
    then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
  end if;

  return new;
end
$function$;
CREATE OR REPLACE FUNCTION private.guard_profile_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  token text := nullif(
    current_setting('uskoci.profile_mutation', true),
    ''
  );
begin
 IF TG_OP='INSERT' OR NEW.avatar_path IS DISTINCT FROM OLD.avatar_path THEN
  IF NEW.avatar_path IS NOT NULL THEN PERFORM private.retention_assert_media_path_available(NEW.avatar_path);END IF;
 END IF;
 IF TG_OP='INSERT' OR NEW.portfolio IS DISTINCT FROM OLD.portfolio THEN
  PERFORM private.retention_assert_media_path_available(v#>>'{}')
  FROM jsonb_path_query(to_jsonb(NEW.portfolio),'$.** ? (@.type() == "string")') v
  WHERE v#>>'{}' ~ '^[a-f0-9-]{36}/v5/[a-f0-9-]{36}/[a-f0-9]{64}\.jpg$';
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if (tg_op='INSERT' and new.operating_country_code is not null)
    or (tg_op='UPDATE' and new.operating_country_code is distinct from old.operating_country_code) then
    if token is distinct from 'LOCATION_REVIEW' or new.kind is distinct from 'WORKER' then
      raise exception 'PROFILE_COUNTRY_REQUIRES_LOCATION_REVIEW' using errcode='42501';
    end if;
    perform private.require_location_country(to_jsonb(new.operating_country_code));
  end if;

  if tg_op = 'INSERT' then
    new.profile_status := case
      when new.kind = 'REQUESTER' then 'ACTIVE'
      when new.kind = 'WORKER' then 'DRAFT'
      else 'DRAFT'
    end;
    new.account_type := 'INDIVIDUAL';
    new.rating_requester := null;
    new.rating_worker := null;
    return new;
  end if;

  if new.account_id is distinct from old.account_id
     or new.kind is distinct from old.kind then
    raise exception 'PROFILE_IDENTITY_IMMUTABLE'
      using errcode = '42501';
  end if;

  if new.profile_status is distinct from old.profile_status then
    if token is distinct from 'COMPLETE_WORKER_PROFILE'
       or old.kind is distinct from 'WORKER'
       or old.profile_status is distinct from 'DRAFT'
       or new.profile_status is distinct from 'ACTIVE' then
      raise exception 'PROFILE_STATUS_IS_SERVER_DERIVED'
        using errcode = '42501';
    end if;
  end if;

  if new.account_type is distinct from old.account_type then
    raise exception 'ACCOUNT_TYPE_IS_SERVER_DERIVED'
      using errcode = '42501';
  end if;

  if new.rating_requester is distinct from old.rating_requester then
    raise exception 'RATING_REQUESTER_IS_SERVER_DERIVED'
      using errcode = '42501';
  end if;

  if new.rating_worker is distinct from old.rating_worker then
    raise exception 'RATING_WORKER_IS_SERVER_DERIVED'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION private.guard_media_evidence_asset_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin
 IF TG_OP='UPDATE' AND NEW.storage_path IS NOT NULL
 AND (NEW.scope,NEW.conversation_id,NEW.profile_id,NEW.storage_path) IS DISTINCT FROM (OLD.scope,OLD.conversation_id,OLD.profile_id,OLD.storage_path)
 THEN PERFORM private.retention_assert_media_path_available(NEW.storage_path);END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 perform pg_advisory_xact_lock(private.media_evidence_key_v5(old.account_id));
 if (exists(select 1 from private.media_evidence_refs_v5 where asset_id=old.id)
 or exists(select 1 from private.media_evidence_gaps_v5 where account_id=old.account_id)
 or exists(select 1 from private.agreement_media_snapshots_v5 where account_id=old.account_id and state='UNRESOLVED')) and
 (tg_op='DELETE' or (new.id,new.account_id,new.scope,new.conversation_id,new.profile_id) is distinct from (old.id,old.account_id,old.scope,old.conversation_id,old.profile_id)
 or (old.storage_path is not null and (new.storage_path,new.sanitized_sha256,new.width,new.height,new.byte_size) is distinct from (old.storage_path,old.sanitized_sha256,old.width,old.height,old.byte_size))
 or (old.state='READY' and new.state is distinct from old.state))
 then raise exception 'MEDIA_EVIDENCE_IMMUTABLE' using errcode='55000';end if;
 return case when tg_op='DELETE' then old else new end;
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_record_need_publication_decision_service(p_need_id uuid, p_expected_revision integer, p_policy_id text, p_jurisdiction text, p_outcome text, p_rule_ids text[], p_decision_source text, p_safe_reason_codes text[] DEFAULT '{}'::text[], p_provider_ref text DEFAULT NULL::text, p_model_ref text DEFAULT NULL::text, p_reviewer_provenance jsonb DEFAULT '{}'::jsonb, p_service_provenance jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_need public.needs%rowtype;
  v_bundle_id uuid;
  v_policy_id text;
  v_policy_version integer;
  v_jurisdiction text;
  v_rule_ids text[];
  v_safe_reason_codes text[];
  v_rule_count integer;
  v_rule_snapshot jsonb;
  v_fp jsonb;
  v_identity_payload jsonb;
  v_identity text;
  v_decision_id uuid;
  v_sequence bigint;
  v_context jsonb;
  v_decision_at timestamptz;
begin
  if p_need_id is null or p_expected_revision is null then
    raise exception 'DECISION_NEED_REVISION_REQUIRED' using errcode='22004';
  end if;
  if coalesce(btrim(p_policy_id), '') = ''
     or coalesce(btrim(p_jurisdiction), '') = '' then
    raise exception 'POLICY_ID_JURISDICTION_REQUIRED' using errcode='22023';
  end if;
  if p_outcome is null or p_outcome not in ('ALLOW','CLARIFY','REVIEW','BLOCK') then
    raise exception 'DECISION_OUTCOME_INVALID' using errcode='22023';
  end if;
  if p_decision_source is distinct from 'PUBLICATION_EVALUATOR_V1' then
    raise exception 'DECISION_SOURCE_REQUIRED' using errcode='22023';
  end if;
  if jsonb_typeof(coalesce(p_reviewer_provenance, 'null'::jsonb)) <> 'object'
     or jsonb_typeof(coalesce(p_service_provenance, 'null'::jsonb)) <> 'object'
     or coalesce(p_service_provenance, '{}'::jsonb) = '{}'::jsonb then
    raise exception 'DECISION_PROVENANCE_INVALID' using errcode='22023';
  end if;

  if p_rule_ids is null or cardinality(p_rule_ids) not between 1 and 64 or array_ndims(p_rule_ids)<>1
     or exists(select 1 from unnest(p_rule_ids) r where r is null or r !~ '^[A-Z][A-Z0-9_-]{0,63}$')
     or (select count(distinct r) from unnest(p_rule_ids) r)<>cardinality(p_rule_ids)
     or p_safe_reason_codes is null or cardinality(p_safe_reason_codes)>64 or coalesce(array_ndims(p_safe_reason_codes),1)<>1
     or exists(select 1 from unnest(p_safe_reason_codes) r where r is null or r !~ '^[A-Z][A-Z0-9_-]{0,63}$')
     or (select count(distinct r) from unnest(p_safe_reason_codes) r)<>cardinality(p_safe_reason_codes)
     or octet_length(p_service_provenance::text)>65536 or octet_length(p_reviewer_provenance::text)>8192 then
    raise exception 'DECISION_OUTPUT_INVALID' using errcode='22023';
  end if;
  v_context:=private.need_publication_context(p_need_id,p_expected_revision,null);
  if v_context->>'kind'<>'READY' then raise exception 'PUBLICATION_CONTEXT_NOT_READY' using errcode='P0001',detail=v_context->>'code'; end if;
  if p_service_provenance is distinct from jsonb_build_object('evaluationContext',v_context->'binding') then
    raise exception 'PUBLICATION_CONTEXT_STALE' using errcode='PT409';
  end if;
  if p_policy_id is distinct from v_context#>>'{binding,policyId}' or p_jurisdiction is distinct from v_context#>>'{binding,jurisdiction}' then
    raise exception 'PUBLICATION_POLICY_STALE' using errcode='PT409';
  end if;
  if exists(select 1 from unnest(p_rule_ids) id where not exists(
       select 1 from jsonb_array_elements(v_context#>'{policy,rules}') r where r->>'ruleId'=id and (r->'outcomes') ? p_outcome))
     or exists(select 1 from unnest(p_safe_reason_codes) code where not exists(
       select 1 from jsonb_array_elements(v_context#>'{policy,rules}') r where r->>'ruleId'=any(p_rule_ids) and (r->'safeReasonCodes') ? code)) then
    raise exception 'DECISION_OUTPUT_NOT_IN_POLICY' using errcode='22023';
  end if;

  select * into v_need
    from public.needs
   where id = p_need_id
   for update;
  if not found then
    raise exception 'NEED_NOT_FOUND' using errcode='P0002';
  end if;
  if v_need.status <> 'DRAFT' then
    raise exception 'NEED_NOT_DRAFT' using errcode='P0001';
  end if;
  if v_need.revision <> p_expected_revision then
    raise exception 'NEED_REVISION_STALE' using errcode='PT409';
  end if;

  if not exists (
    select 1 from public.need_geography g
     where g.need_id = p_need_id
       and jsonb_typeof(g.public_topology) = 'object'
  ) then
    raise exception 'PUBLIC_GEOGRAPHY_NOT_CANONICAL' using errcode='P0001';
  end if;

  perform private.retention_assert_media_path_available(path) from unnest(v_need.public_photo_paths) path;
  if not private.media_refs_ready(v_need.requester_account_id,v_need.public_photo_paths) then
    raise exception 'PUBLIC_MEDIA_REVIEW_AUTHORITY_NOT_READY' using errcode='P0001';
  end if;

  v_bundle_id := private.current_publication_policy_bundle(
    btrim(p_policy_id),
    btrim(p_jurisdiction),
    clock_timestamp()
  );
  if v_bundle_id is null then
    raise exception 'POLICY_BUNDLE_NOT_READY' using errcode='P0001';
  end if;

  select b.policy_id, b.version, b.jurisdiction
    into v_policy_id, v_policy_version, v_jurisdiction
    from private.publication_policy_bundles b
   where b.id = v_bundle_id;

  select coalesce(array_agg(x.rule_id order by x.rule_id), '{}'::text[])
    into v_rule_ids
    from (
      select distinct btrim(rid) as rule_id
        from unnest(coalesce(p_rule_ids, '{}'::text[])) rid
       where btrim(rid) <> ''
    ) x;

  if cardinality(v_rule_ids) = 0 then
    raise exception 'RULE_PROVENANCE_REQUIRED' using errcode='22023';
  end if;

  select count(*)::integer,
         coalesce(
           jsonb_agg(
             jsonb_build_object(
               'ruleId', r.rule_id,
               'provenance', r.rule_provenance
             ) order by r.rule_id
           ),
           '[]'::jsonb
         )
    into v_rule_count, v_rule_snapshot
    from private.publication_policy_rule_refs r
   where r.bundle_id = v_bundle_id
     and r.rule_id = any(v_rule_ids);

  if v_rule_count <> cardinality(v_rule_ids) then
    raise exception 'RULE_PROVENANCE_MISMATCH' using errcode='P0001';
  end if;

  select coalesce(array_agg(x.reason_code order by x.reason_code), '{}'::text[])
    into v_safe_reason_codes
    from (
      select distinct btrim(rc) as reason_code
        from unnest(coalesce(p_safe_reason_codes, '{}'::text[])) rc
       where btrim(rc) <> ''
    ) x;

  v_fp := private.need_publication_fingerprint_snapshot(p_need_id);
  if (v_fp->>'needRevision')::integer <> p_expected_revision then
    raise exception 'NEED_REVISION_STALE' using errcode='PT409';
  end if;

  v_identity_payload := jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_expected_revision,
    'canonicalFingerprint', v_fp->>'canonicalFingerprint',
    'policyBundleId', v_bundle_id,
    'policyId', v_policy_id,
    'policyVersion', v_policy_version,
    'jurisdiction', v_jurisdiction,
    'ruleIds', to_jsonb(v_rule_ids),
    'outcome', p_outcome,
    'safeReasonCodes', to_jsonb(v_safe_reason_codes),
    'decisionSource', btrim(p_decision_source),
    'providerRef', nullif(btrim(coalesce(p_provider_ref,'')),''),
    'modelRef', nullif(btrim(coalesce(p_model_ref,'')),''),
    'reviewerProvenance', p_reviewer_provenance,
    'serviceProvenance', p_service_provenance
  );
  v_identity := encode(
    extensions.digest(convert_to(v_identity_payload::text, 'UTF8'), 'sha256'),
    'hex'
  );

  if not private.publication_policy_bundle_ready(v_bundle_id,v_jurisdiction,clock_timestamp()) then raise exception 'POLICY_BUNDLE_NOT_READY' using errcode='P0001'; end if;

  -- REVIEW and BLOCK are final for this Need revision. Only the exact replay of
  -- that stored decision is returned; another outcome needs a new revision.
  if exists(select 1 from private.need_publication_decisions final
             where final.need_id=p_need_id and final.need_revision=p_expected_revision
               and final.outcome in('REVIEW','BLOCK') and final.decision_identity<>v_identity) then
    raise exception 'PUBLICATION_DECISION_FINAL' using errcode='P0001';
  end if;

  insert into private.need_publication_decisions(
    need_id,
    need_revision,
    fingerprint_schema_version,
    canonical_fingerprint,
    private_materiality_marker,
    public_geography_snapshot,
    public_media_refs,
    policy_bundle_id,
    policy_id,
    policy_version,
    jurisdiction,
    rule_ids,
    rule_provenance_snapshot,
    outcome,
    safe_reason_codes,
    decision_source,
    provider_ref,
    model_ref,
    reviewer_provenance,
    service_provenance,
    decision_identity
  ) values (
    p_need_id,
    p_expected_revision,
    'NEED_PUBLICATION_FINGERPRINT_V1',
    v_fp->>'canonicalFingerprint',
    v_fp->>'privateMaterialityMarker',
    v_fp->'publicGeography',
    array(select jsonb_array_elements_text(v_fp->'publicMediaRefs')),
    v_bundle_id,
    v_policy_id,
    v_policy_version,
    v_jurisdiction,
    v_rule_ids,
    v_rule_snapshot,
    p_outcome,
    v_safe_reason_codes,
    btrim(p_decision_source),
    nullif(btrim(coalesce(p_provider_ref,'')),''),
    nullif(btrim(coalesce(p_model_ref,'')),''),
    p_reviewer_provenance,
    p_service_provenance,
    v_identity
  )
  on conflict (decision_identity) do nothing
  returning id, decision_sequence, created_at into v_decision_id, v_sequence, v_decision_at;

  if v_decision_id is null then
    select d.id, d.decision_sequence, d.created_at
      into v_decision_id, v_sequence, v_decision_at
      from private.need_publication_decisions d
     where d.decision_identity = v_identity;
  end if;

  return jsonb_build_object(
    'decisionId', v_decision_id,
    'decisionSequence', v_sequence,
    'needId', p_need_id,
    'needRevision', p_expected_revision,
    'canonicalFingerprint', v_fp->>'canonicalFingerprint',
    'policyBundleId', v_bundle_id,
    'policyVersion', v_policy_version,
    'jurisdiction', v_jurisdiction,
    'outcome', p_outcome,
    'decisionAt', v_decision_at,
    'ruleIds', to_jsonb(v_rule_ids),
    'safeReasonCodes', to_jsonb(v_safe_reason_codes),
    'publishable', p_outcome='ALLOW',
    'authoritative', true
  );
end;
$function$;
CREATE OR REPLACE FUNCTION private.support_capture_media_v5(cid uuid, ver integer, snapshot jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare x jsonb;m private.owned_media_assets;p private.agreement_photo_uploads_v5;gm private.group_media_uploads_v5;begin
 for x in select value from jsonb_array_elements(coalesce(snapshot#>'{content,media}','[]')) loop
  if snapshot->>'kind'='GROUP_MESSAGE' then
   select * into gm from private.group_media_uploads_v5 where id=(x->>'assetId')::uuid and attached_message_id=(snapshot->>'id')::uuid;
   if not found then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   perform pg_advisory_xact_lock(private.media_evidence_key_v5(gm.account_id));
   if gm.state<>'READY' or gm.sanitized_sha256 is distinct from x->>'sha256' or not exists(select 1 from storage.objects where bucket_id=case gm.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=gm.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(gm.id,gm.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;
   continue;
  end if;
  if snapshot->>'kind'='AGREEMENT_MESSAGE' then
   select * into p from private.agreement_photo_uploads_v5 where id=(x->>'assetId')::uuid and attached_message_id=(snapshot->>'id')::uuid and agreement_version=(snapshot->>'revision')::integer;
   if not found then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   perform pg_advisory_xact_lock(private.media_evidence_key_v5(p.account_id));
   if p.state<>'READY' or p.sanitized_sha256 is distinct from x->>'sha256' or not exists(select 1 from storage.objects where bucket_id='profile-media' and name=p.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(p.id,p.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;
   continue;
  end if;
  select * into m from private.owned_media_assets where id=(x->>'assetId')::uuid;
  if m.id is null then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(m.account_id));
  select * into m from private.owned_media_assets where id=m.id and state='READY' and sanitized_sha256=x->>'sha256';
  if not found or not exists(select 1 from storage.objects where bucket_id='profile-media' and name=m.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
  perform private.retention_assert_media_path_available(m.storage_path);
  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(m.id,m.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;
 end loop;
end $function$;
CREATE OR REPLACE FUNCTION private.retention_ai_source_ready()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:57c374edac340755d033506c92a5eec1',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:7ac64bd041337bed63050ab1d685caf1',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:da806150d17097506a9545731f95c4f3',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:f13117fd601dcb82de423b78f25acb4f',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:57c374edac340755d033506c92a5eec1',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:f13117fd601dcb82de423b78f25acb4f',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:5d8d1a2fb5bc8d5d7cdb93ce686ed49b',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:a12fe88a4e6e77821eaf87454dd24ab6',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:57c374edac340755d033506c92a5eec1',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:f13117fd601dcb82de423b78f25acb4f'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and private.closure_source_digest_v5()='b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c';
$function$;
CREATE OR REPLACE FUNCTION private.retention_execution_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p private.retention_policy_sets;m jsonb;privacy private.legal_document_versions;rules jsonb;binding jsonb;
begin
 select * into p from private.retention_policy_sets where retired_at is null and effective_at<=statement_timestamp();
 if not found or p.retention_execution is null then return null;end if;m:=p.retention_execution;
 if m-'needTerminal'-ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256']<>'{}'::jsonb
 or not(m ?& ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256'])
 or m->'schemaVersion' is distinct from '1'::jsonb or m->>'adapterVersion' is distinct from 'P3_AI_ABANDONED_UNBOUND_V1'
 or m->>'dataClass' is distinct from 'AI_VOLATILE' or m->>'dataset' is distinct from 'AI_ABANDONED_UNBOUND'
 or m->>'action' is distinct from 'DELETE' or m->>'trigger' is distinct from 'OBSERVED_ABANDONMENT'
 or jsonb_typeof(m->'retentionSeconds') is distinct from 'number' or (m->>'retentionSeconds')!~'^[1-9][0-9]{0,9}$'
 or coalesce(m->>'privacyDocumentId','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 or coalesce(m->>'privacyContentSha256','')!~'^[a-f0-9]{64}$' or coalesce(m->>'contentSha256','')!~'^[a-f0-9]{64}$'
 then return null;end if;
 if (m->>'retentionSeconds')::numeric>2147483647 then return null;end if;
 if encode(extensions.digest(convert_to((m-'contentSha256')::text,'UTF8'),'sha256'),'hex')<>m->>'contentSha256' then return null;end if;
 select * into privacy from private.legal_document_versions where id=(m->>'privacyDocumentId')::uuid and document_kind='PRIVACY'
 and is_active and published_at<=statement_timestamp() and effective_at<=statement_timestamp() and content_sha256=m->>'privacyContentSha256';
 if not found or not exists(select 1 from private.retention_data_classes where code='AI_VOLATILE' and active and required)
 or exists(select 1 from private.retention_data_classes d where d.active and d.required and not exists(select 1 from private.retention_policy_rules r where r.policy_id=p.id and r.data_class=d.code))
 then return null;end if;
 select jsonb_agg(to_jsonb(r) order by r.data_class) into rules from private.retention_policy_rules r where policy_id=p.id;
 binding:=jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'effectiveAt',p.effective_at,'counselReference',p.counsel_reference,
 'rules',rules,'execution',m,'privacy',jsonb_build_object('id',privacy.id,'contentSha256',privacy.content_sha256,'version',privacy.version_label));
 return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'retentionSeconds',m->'retentionSeconds',
 'sha256',encode(extensions.digest(convert_to(binding::text,'UTF8'),'sha256'),'hex'));
end $function$;
CREATE OR REPLACE FUNCTION private.claim_retention_job(p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;candidate record;c public.ai_conversations;v jsonb;j private.retention_jobs;now_at timestamptz;due timestamptz;token uuid;
 scan private.retention_scan_cursors;scope uuid:=coalesce(p_account_id,'00000000-0000-0000-0000-000000000000'::uuid);
begin
 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 b:=private.retention_execution_binding();if b is null then return jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');end if;
 if not coalesce(private.retention_ai_source_ready(),false) then return jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');end if;
 if p_account_id is not null then
  if not pg_try_advisory_xact_lock_shared(private.closure_account_key(p_account_id)) then return jsonb_build_object('kind','NONE');end if;
  if private.closure_account_restricted(p_account_id) then return jsonb_build_object('kind','NONE');end if;
 end if;
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:retention-scan:'||scope::text,0)) then return jsonb_build_object('kind','NONE');end if;
 insert into private.retention_scan_cursors(scope_id) values(scope) on conflict do nothing;
 select * into scan from private.retention_scan_cursors where scope_id=scope for update;
 if scan.next_dataset='NEED_TERMINAL_UNAGREED' then
  v:=private.claim_need_retention_job(p_account_id);
  if v->>'kind'='CLAIMED' then
   update private.retention_scan_cursors set next_dataset='AI_ABANDONED_UNBOUND' where scope_id=scope;return v;
  end if;
 end if;
 now_at:=clock_timestamp();
 if scan.abandoned_at is not null and not exists(select 1 from public.ai_conversations c0 where c0.status='ABANDONED' and c0.retention_unbound_origin
  and not private.closure_account_restricted(c0.account_id) and c0.retention_abandoned_at is not null and (p_account_id is null or c0.account_id=p_account_id)
  and (c0.retention_abandoned_at,c0.id)>(scan.abandoned_at,scan.conversation_id)
  and c0.retention_abandoned_at<=now_at-make_interval(secs=>(b->>'retentionSeconds')::integer)) then
  scan.abandoned_at:=null;scan.conversation_id:=null;
 end if;
 for candidate in select c0.id,c0.account_id,c0.retention_abandoned_at from public.ai_conversations c0 where c0.status='ABANDONED' and c0.retention_unbound_origin and c0.retention_abandoned_at is not null
 and not private.closure_account_restricted(c0.account_id) and (p_account_id is null or c0.account_id=p_account_id) and c0.retention_abandoned_at<=now_at-make_interval(secs=>(b->>'retentionSeconds')::integer)
 and (scan.abandoned_at is null or (c0.retention_abandoned_at,c0.id)>(scan.abandoned_at,scan.conversation_id))
 order by c0.retention_abandoned_at,c0.id limit 100 loop
   -- Closure always precedes retention and parent locks. Busy/restricted accounts
   -- are skipped; no new CLAIMED row can deadlock its closure guard.
   if not pg_try_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id)) then continue;end if;
   if private.closure_account_restricted(candidate.account_id) then continue;end if;
   update private.retention_scan_cursors set abandoned_at=candidate.retention_abandoned_at,conversation_id=candidate.id where scope_id=scope;
   if not pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||candidate.account_id::text,0)) then continue;end if;
   select * into c from public.ai_conversations where id=candidate.id for update skip locked;if not found then continue;end if;
   now_at:=clock_timestamp();v:=private.retention_ai_candidate(c.id);if v is null then continue;end if;
   due:=(v->>'abandonedAt')::timestamptz+make_interval(secs=>(b->>'retentionSeconds')::integer);if due>now_at then continue;end if;
   if exists(select 1 from private.retention_holds where account_id=c.account_id and active and (conversation_id is null or conversation_id=c.id)) then continue;end if;
   select * into j from private.retention_jobs where conversation_id=c.id for update;
   if found and (j.status='SUCCEEDED' or j.attempt_number>=5 or (j.status='CLAIMED' and j.lease_until>now_at) or j.next_attempt_at>now_at) then continue;end if;
   token:=gen_random_uuid();
   insert into private.retention_jobs(account_id,conversation_id,status,attempt_id,attempt_number,lease_until,policy_id,policy_sha256,source_sha256,due_at)
   values(c.account_id,c.id,'CLAIMED',token,1,now_at+interval '120 seconds',(b->>'policyId')::uuid,b->>'sha256',v->>'sha256',due)
   on conflict(conversation_id) do update set status='CLAIMED',attempt_id=excluded.attempt_id,attempt_number=retention_jobs.attempt_number+1,
    lease_until=excluded.lease_until,policy_id=excluded.policy_id,policy_sha256=excluded.policy_sha256,source_sha256=excluded.source_sha256,due_at=excluded.due_at,
    next_attempt_at=null,last_code=null,result=null,updated_at=now_at returning * into j;
   perform private.audit_marketplace(null,'RETENTION_JOB_CLAIMED','SYSTEM',j.id,null,jsonb_build_object('attempt',j.attempt_number,'policyId',j.policy_id,'dataset',j.dataset));
   update private.retention_scan_cursors set next_dataset='NEED_TERMINAL_UNAGREED' where scope_id=scope;
   return jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,'dataset',j.dataset,'policyVersion',b->>'policyVersion');
 end loop;
 if scan.next_dataset='AI_ABANDONED_UNBOUND' then
  v:=private.claim_need_retention_job(p_account_id);
  if v->>'kind'='CLAIMED' then return v;end if;
 end if;
 return jsonb_build_object('kind','NONE');
end $function$;
CREATE OR REPLACE FUNCTION private.execute_retention_job(p_job_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare j private.retention_jobs;b jsonb;v jsonb;now_at timestamptz;code text;v_result jsonb;message_count integer:=0;account uuid;
begin
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=p_job_id AND dataset='NEED_TERMINAL_UNAGREED') THEN
  RETURN private.execute_need_retention_job(p_job_id,p_attempt_id);
 END IF;

 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 select account_id into account from private.retention_jobs where id=p_job_id;if not found then raise exception 'RETENTION_JOB_NOT_FOUND';end if;
 -- Preserve immutable result replay; acquire the shared closure fence first.
 perform pg_advisory_xact_lock_shared(private.closure_account_key(account));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 select * into j from private.retention_jobs where id=p_job_id for update;
 if p_attempt_id is null or j.attempt_id<>p_attempt_id then raise exception 'RETENTION_ATTEMPT_STALE' using errcode='PT409';end if;
 if j.result is not null then return j.result||jsonb_build_object('idempotentReplay',true);end if;
 perform 1 from public.ai_conversations where id=j.conversation_id for update;
 now_at:=clock_timestamp();b:=private.retention_execution_binding();v:=private.retention_ai_candidate(j.conversation_id);
 code:=case when j.lease_until<=now_at then 'LEASE_EXPIRED'
   when exists(select 1 from private.retention_holds where account_id=j.account_id and active and (conversation_id is null or conversation_id=j.conversation_id)) then 'HELD'
   when b is null or b->>'sha256'<>j.policy_sha256 then 'POLICY_CHANGED'
   when not coalesce(private.retention_ai_source_ready(),false) or v is null or v->>'sha256'<>j.source_sha256 or j.due_at>now_at then 'SOURCE_CHANGED' else null end;
 if code is null then
   begin
     -- No network or Storage work: final hold check and complete deletion commit
     -- atomically under the account+parent locks. The candidate has no facts,
     -- proposals, draft receipts or links to Need/edit evidence.
     message_count:=(v->>'messageCount')::integer;
     delete from public.ai_conversations where id=j.conversation_id;
     if not found then raise exception 'RETENTION_SOURCE_DISAPPEARED';end if;
     v_result:=jsonb_build_object('jobId',j.id,'status','SUCCEEDED','deletedConversation',true,'deletedMessages',message_count,'idempotentReplay',false);
     update private.retention_jobs set status='SUCCEEDED',result=v_result,last_code=null,next_attempt_at=null,updated_at=clock_timestamp() where id=j.id;
     perform private.audit_marketplace(null,'RETENTION_DELETE_COMPLETED','SYSTEM',j.id,null,jsonb_build_object('dataset',j.dataset,'policyId',j.policy_id,'deletedMessages',message_count));
     return v_result;
   exception when others then
     -- Subtransaction rollback restores every deleted row before recording a
     -- bounded technical retry. Never expose exception text or private content.
     code:='EXECUTION_FAILED';
   end;
 end if;
 v_result:=jsonb_build_object('jobId',j.id,'status',case when code='EXECUTION_FAILED' then 'FAILED' else 'BLOCKED' end,
 'code',code,'deletedConversation',false,'deletedMessages',0,'idempotentReplay',false);
 update private.retention_jobs set status=case when code='EXECUTION_FAILED' then 'FAILED' else 'BLOCKED' end,last_code=code,result=v_result,
  next_attempt_at=case when attempt_number<5 then clock_timestamp()+interval '60 seconds' else null end,updated_at=clock_timestamp() where id=j.id;
 perform private.audit_marketplace(null,'RETENTION_DELETE_DEFERRED','SYSTEM',j.id,null,jsonb_build_object('code',code,'attempt',j.attempt_number));
 return v_result;
end $function$;
CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE i integer;j jsonb;r jsonb;deleted integer:=0;needs integer:=0;deferred integer:=0;
BEGIN
 FOR i IN 1..greatest(1,least(coalesce(p_batch,25),25)) LOOP
  j:=private.claim_retention_job();IF j->>'kind'<>'CLAIMED' THEN EXIT;END IF;
  r:=private.execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
  IF r->>'status'='SUCCEEDED' THEN
   IF j->>'dataset'='NEED_TERMINAL_UNAGREED' THEN needs:=needs+1;ELSE deleted:=deleted+1;END IF;
  ELSE deferred:=deferred+1;END IF;
 END LOOP;
 RETURN jsonb_build_object('deletedConversations',deleted,'deletedNeeds',needs,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','storageCleanup','TASK_OWNED_MEDIA_ONLY');
END $function$;
CREATE OR REPLACE FUNCTION private.edge_worker_tick_v5(p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_base text;
  v_key text;
  v_workers jsonb := '{}'::jsonb;
  w record;
begin
  -- Close provider tickets older than the 24h receipt window even when
  -- Expo transport is disabled. The previous expiration lived only inside
  -- rpc_claim_push_transport, which an inactive transport never reaches.
  -- No new sends, claims, provider calls or ticket replays are created here.
  UPDATE public.notification_push_attempts a
     SET transport_state='UNKNOWN', outcome='FATAL',
         error_code='RECEIPT_UNAVAILABLE', lease_id=NULL, lease_until=NULL
   WHERE a.transport_state='TICKET_PENDING'
     AND a.ticket_received_at IS NOT NULL
     AND a.ticket_received_at <= p_at - interval '24 hours'
     AND (a.lease_until IS NULL OR a.lease_until <= p_at);
  select s.decrypted_secret into v_base from vault.decrypted_secrets s where s.name = 'uskoci_edge_base_url';
  select s.decrypted_secret into v_key from vault.decrypted_secrets s where s.name = 'uskoci_edge_worker_key';
  -- Only a Supabase project address over HTTPS, or the disposable local stack's own gateway.
  if v_base is null or v_base !~ '^(https://[a-z0-9]{20}\.supabase\.co|http://supabase_kong_[a-z0-9_-]+:8000)$' then
    return jsonb_build_object('kind', 'NOT_CONFIGURED', 'missing', 'BASE_URL');
  end if;
  -- The shape of a server key, a legacy JWT or a secret key (the length is checked apart: a regular expression
  -- repetition count cannot exceed 255). The key itself is never returned or logged.
  if v_key is null or length(v_key) not between 16 and 4096 or v_key !~ '^[A-Za-z0-9._~-]+$' then
    return jsonb_build_object('kind', 'NOT_CONFIGURED', 'missing', 'WORKER_KEY');
  end if;
  -- One call a minute per worker, and only when it has work. Every worker finishes or gives up inside
  -- 55 seconds, so two calls to the same worker never overlap. "Has work" may be wider than what a worker
  -- would take, never narrower: a wasted call is harmless, a skipped one leaves the work where it is.
  for w in
    select * from (values
      ('PUSH', 'uskoci-push-transport', '{"action":"tick"}'::jsonb,
        exists (select 1 from public.notification_deliveries d
                 where d.channel = 'PUSH' and d.push_started_at is null
                   and d.state in ('CREATED', 'QUEUED', 'FAILED_RETRYABLE'))
        or exists (select 1 from public.notification_push_attempts a
                    where a.transport_state in ('PENDING', 'RETRYABLE', 'SEND_LEASED', 'SEND_STARTED',
                                                'TICKET_PENDING', 'RECEIPT_LEASED'))),
      ('DATA_EXPORT', 'uskoci-data-export-worker', '{"action":"tick"}'::jsonb,
        (private.data_export_policy_binding() is not null
          and exists (select 1 from public.data_export_requests r
                       where r.export_revoked_at is null and r.status in ('REQUESTED', 'PROCESSING')))
        or exists (select 1 from private.data_export_artifacts x where x.cleanup_not_before <= p_at)),
      ('ACCOUNT_CLOSURE', 'uskoci-account-closure-worker', '{"action":"maintenance","maxSteps":8}'::jsonb,
        (private.closure_erasure_binding_v5() is not null
        and exists (select 1 from private.closure_executions_v5 e where e.state = 'EXECUTING'))
        or (private.retention_need_binding() is not null and coalesce(private.retention_ai_source_ready(),false)
        and exists(select 1 from private.retention_storage_actions where state<>'VERIFIED')))
    ) x(worker, slug, body, has_work)
  loop
    if w.has_work then
      v_workers := v_workers || jsonb_build_object(w.worker, jsonb_build_object('requestId',
        net.http_post(
          url := v_base || '/functions/v1/' || w.slug,
          body := w.body,
          -- PKG-030a: on apikey. A secret key (sb_secret_) is not a JWT, so as a Bearer it never passes the gateway.
          headers := jsonb_build_object('Content-Type', 'application/json', 'apikey', v_key),
          timeout_milliseconds := 60000)));
    else
      v_workers := v_workers || jsonb_build_object(w.worker, 'IDLE');
    end if;
  end loop;
  return jsonb_build_object('kind', 'TICKED', 'workers', v_workers);
end
$function$;
CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;n jsonb;s boolean;unsupported jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000';END IF;
 b:=private.retention_execution_binding();n:=private.retention_need_binding();s:=coalesce(private.retention_ai_source_ready(),false);
 SELECT coalesce(jsonb_agg(code ORDER BY code),'[]'::jsonb) INTO unsupported FROM private.retention_data_classes
  WHERE active AND code NOT IN('AI_VOLATILE','NEED_PUBLIC');
 RETURN jsonb_build_object('engineVersion','O10_RETENTION_V2','executionAdmitted',s AND (b IS NOT NULL OR n IS NOT NULL),
  'policyVersion',b->>'policyVersion','datasets',jsonb_build_array(
   jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',s AND b IS NOT NULL,
    'reason',CASE WHEN b IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','NEED_TERMINAL_UNAGREED','dataClass','NEED_PUBLIC','action','DELETE','ready',s AND n IS NOT NULL,
    'reason',CASE WHEN n IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END)),
  'unsupportedDataClasses',unsupported,'storageCleanup','TASK_OWNED_MEDIA_ONLY');
END $function$;
CREATE OR REPLACE FUNCTION public.rpc_read_task(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare result jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  -- RLS remains the authority for the task and all embedded relations.
  -- Composite computed fields receive ONLY an ID, never a whole-row reference.
  select jsonb_build_object(
    'id', n.id,
    'requester_profile_id', n.requester_profile_id,
    'status', n.status,
    'title', n.title,
    'description', n.description,
    'category', n.category,
    'approximate_city', n.approximate_city,
    'approximate_area', n.approximate_area,
    'approximate_lat', n.approximate_lat,
    'approximate_lng', n.approximate_lng,
    'schedule_kind', n.schedule_kind,
    'starts_at', n.starts_at,
    'ends_at', n.ends_at,
    'required_slots', n.required_slots,
    'mode', n.mode,
    'requester_price_rsd', n.requester_price_rsd,
    'required_skills', n.required_skills,
    'required_tools', n.required_tools,
    'required_vehicles', n.required_vehicles,
    'verified_identity_required', n.verified_identity_required,

    'public_photo_paths', n.public_photo_paths,
    'revision', n.revision,
    'published_at', n.published_at,
    'created_at', n.created_at,
    'updated_at', n.updated_at,
    'data_retention',jsonb_build_object('terminalAt',n.retention_terminal_at,'clockSource',n.retention_terminal_clock_source,
      'locationErasedAt',n.retention_location_erased_at,'contentErasedAt',n.retention_content_erased_at),
    'response_deadline', null,



    'minimum_experience_years', n.minimum_experience_years,
    'execution_location_mode', n.execution_location_mode,
    'required_licenses', n.required_licenses,
    'remaining_search_closed_at', n.remaining_search_closed_at,
    'task_country_code', n.task_country_code,
    'task_timezone', n.task_timezone,
    'price_basis', n.price_basis,
    'covered_slots', public.covered_slots(jsonb_populate_record(null::public.needs, jsonb_build_object('id', n.id))),
    'selectable_application_count', public.selectable_application_count(jsonb_populate_record(null::public.needs, jsonb_build_object('id', n.id))),
    'marketplace_responses', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id) order by r.id), '[]'::jsonb) from public.marketplace_responses r where r.need_id=n.id),
    'need_geography', (select jsonb_build_object('public_topology', g.public_topology) from public.need_geography g where g.need_id=n.id),
    'need_requirement_details', (select jsonb_build_object('critical_conditions', d.critical_conditions) from public.need_requirement_details d where d.need_id=n.id)
  ) into result from public.needs n where n.id=p_need_id;
  return result;
end;
$function$;
CREATE OR REPLACE FUNCTION private.ai_need_turn_status(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;t private.ai_need_turn_commands;ready boolean;state_value text;
begin
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for share;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2'
 then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 IF EXISTS(SELECT 1 FROM private.retention_jobs j WHERE j.dataset='NEED_TERMINAL_UNAGREED'
 AND c.id=ANY(private.retention_need_ids(j.source_scope,'conversations'))) THEN
  RAISE EXCEPTION 'TASK_PRIVATE_SOURCE_RETIRED' USING ERRCODE='55000';END IF;
 if p_client_request_id is null then raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';end if;
 select * into t from private.ai_need_turn_commands where account_id=p_account_id and client_request_id=p_client_request_id;
 if found and t.conversation_id<>c.id then raise exception 'AI_REQUEST_ID_REUSED' using errcode='22023';end if;
 ready:=c.status='OPEN' and not exists(select 1 from private.ai_need_turn_commands x where x.conversation_id=c.id
  and x.client_request_id<>p_client_request_id and x.state='PROCESSING' and (x.lease_expires_at is null or x.lease_expires_at > clock_timestamp()));
 state_value:=case when t.turn_id is null then 'ABSENT' else t.state end;
 return jsonb_build_object('conversationId',c.id,'clientRequestId',p_client_request_id,'state',state_value,'turnId',t.turn_id,
  'retryAllowed',ready and (state_value='ABSENT' or (state_value='FAILED' and not t.provider_dispatched and t.cancelled_at is null and t.prepared_at is null)),
  'receipt',t.receipt-'location');
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_get_need_location_review(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if not exists(select 1 from public.ai_conversations where id=p_conversation_id and account_id=auth.uid()
    and purpose='NEED_INTAKE' and fact_schema_version='NEED_FACT_V2') then
    raise exception 'LOCATION_REVIEW_NOT_FOUND' using errcode='42501';
  end if;
 IF EXISTS(SELECT 1 FROM private.retention_jobs j WHERE j.dataset='NEED_TERMINAL_UNAGREED'
 AND p_conversation_id=ANY(private.retention_need_ids(j.source_scope,'conversations'))) THEN
  RAISE EXCEPTION 'TASK_PRIVATE_SOURCE_RETIRED' USING ERRCODE='55000';END IF;
  return private.need_location_review_document(p_conversation_id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.rpc_ai_need_review_v2(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_conv public.ai_conversations%rowtype;
  v_facts jsonb;
  v_missing jsonb;
  v_safety text;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;

  select * into v_conv
    from public.ai_conversations
   where id=p_conversation_id
   for share;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if v_conv.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  IF NOT rls_private.retention_need_source_visible(p_conversation_id) THEN RAISE EXCEPTION 'TASK_PRIVATE_SOURCE_RETIRED' USING ERRCODE='55000';END IF;
  if v_conv.purpose<>'NEED_INTAKE' then raise exception 'CONVERSATION_PURPOSE_MISMATCH' using errcode='P0001'; end if;

  -- Ignore null/unsupported rows so they cannot clear an earlier BLOCK.
  -- No supported decision retains the existing conservative REVIEW fallback.
  select coalesce((
    select m.safety from public.ai_messages m
     where m.conversation_id=p_conversation_id
       and m.role='ASSISTANT'
       and m.safety in ('ALLOW','CLARIFY','REVIEW','BLOCK')
     order by m.sequence_no desc
     limit 1
  ),'REVIEW') into v_safety;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id',f.id,
      'key',f.fact_key,
      'value',f.fact_value,
      'displayValue',coalesce(f.display_value,
        case when jsonb_typeof(f.fact_value)='string' then f.fact_value#>>'{}' else f.fact_value::text end),
      'status',f.status,
      'source',f.source,
      'evidence',f.evidence_excerpt,
      'schemaVersion',f.fact_schema_version,
      'valueType',f.value_type,
      'privacyClass',coalesce(r.privacy_class,'PRIVATE'),
      'requiredForDraft',coalesce(r.required_for_draft,false),
      'material',coalesce(r.material,true)
    ) order by f.created_at,f.fact_key
  ),'[]'::jsonb)
    into v_facts
    from public.ai_structured_facts f
    left join private.need_fact_registry r
      on r.fact_key=f.fact_key and f.fact_schema_version='NEED_FACT_V2'
   where f.conversation_id=p_conversation_id
     and f.superseded_at is null;

  if v_conv.fact_schema_version='NEED_FACT_V2' then
    select coalesce(jsonb_agg(r.fact_key order by r.fact_key),'[]'::jsonb)
      into v_missing
      from private.need_fact_registry r
     where r.required_for_draft
       and not exists (
         select 1 from public.ai_structured_facts f
          where f.conversation_id=p_conversation_id
            and f.fact_key=r.fact_key
            and f.fact_schema_version='NEED_FACT_V2'
            and f.status='CONFIRMED'
            and f.superseded_at is null
       );
  else
    v_missing:='[]'::jsonb;
  end if;

  return jsonb_build_object(
    'conversationId',v_conv.id,
    'schemaVersion',v_conv.fact_schema_version,
    'status',v_conv.status,
    'boundNeedId',v_conv.bound_need_id,
    'facts',v_facts,
    'missingRequired',v_missing,
    'safety',v_safety,
    'canSaveDraft',
      v_conv.fact_schema_version='NEED_FACT_V2'
      and v_conv.status='OPEN'
      and jsonb_array_length(v_missing)=0
      and v_safety<>'BLOCK'
  );
end
$function$;
CREATE OR REPLACE FUNCTION public.rpc_get_ai_confirmed_pin_state(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; review jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=auth.uid();
  if not found or c.purpose<>'NEED_INTAKE' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  IF NOT rls_private.retention_need_source_visible(p_conversation_id) THEN RAISE EXCEPTION 'TASK_PRIVATE_SOURCE_RETIRED' USING ERRCODE='55000';END IF;
  if not exists(select 1 from private.ai_confirmed_pin_pending
    where conversation_id=c.id) then
    return jsonb_build_object('state','SETTLED');
  end if;
  review:=private.need_location_review_document(c.id);
  return jsonb_build_object('state','PENDING','revision',case when review->'confirmed'='true'::jsonb
    and review->>'revision'=(select p.location_revision from private.ai_confirmed_pin_pending p where p.conversation_id=c.id)
    then review->>'revision' else null end);
end $function$;
CREATE OR REPLACE FUNCTION private.data_export_dataset_catalog()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select '[{"key":"account","fields":["activeMode","city","createdAt","email","fullName","id","phone"],"dataClass":"ACCOUNT_IDENTITY","ownershipFilter":"t.id=REQUEST_ACCOUNT"},{"key":"profiles","fields":["bio","city","displayName","headline","id","kind","operatingCountryCode","skills","status","dispatchEligibleSince","dispatchClockSource"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"calendar","fields":["agreementId","endsAt","startsAt","state"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"needs","fields":["countryCode","description","endsAt","executionMode","id","requiredSlots","revision","startsAt","status","timezone","title"],"dataClass":"NEED_PUBLIC","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"needPrivate","fields":["accessNotes","exactAddress","latitude","longitude","needId","resolvedPoints"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"},{"key":"responses","fields":["coveredSlots","createdAt","id","kind","message","needId","needRevision","priceRsd","scopeNote","status"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownQuestions","fields":["createdAt","id","needId","question","status"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.asker_account_id=REQUEST_ACCOUNT"},{"key":"ownAnswers","fields":["answer","createdAt","id","questionId","version"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.answered_by_account_id=REQUEST_ACCOUNT"},{"key":"agreements","fields":["createdAt","currentVersion","id","needId","status"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementMessages","fields":["agreementId","body","createdAt","id","agreementVersion","assetIds","voiceAssetId"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"consent","fields":["acceptedAt","id","privacySha256","privacyVersion","termsSha256","termsVersion"],"dataClass":"LEGAL_CONSENT","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"notifications","fields":["body","channel","createdAt","id","readAt","role","state","title"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.recipient_user_id=REQUEST_ACCOUNT"},{"key":"aiMessages","fields":["content","conversationId","createdAt","id","pinEventRevision","role"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"mediaMetadata","fields":["bytesIncluded","createdAt","name"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.bucket_id=''profile-media'' and split_part(t.name,''/'',1)=REQUEST_ACCOUNT::text"},{"key":"exportRequests","fields":["completedAt","id","kind","requestedAt","status"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAudit","fields":["createdAt","entityId","entityType","eventType","id"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.actor_user_id=REQUEST_ACCOUNT"},{"key":"ownAgreementReviews","fields":["agreementId","createdAt","id","rating","tags","comment"],"dataClass":"AGREEMENT_REVIEWS","ownershipFilter":"t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"ownSafetyReports","fields":["agreementId","category","createdAt","id","narrative","needId","reason","status"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.reporter_account_id=REQUEST_ACCOUNT"},{"key":"ownBlocks","fields":["active","revision","targetAccountId","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.blocker_account_id=REQUEST_ACCOUNT"},{"key":"workerAiDrafts","fields":["conversationId","createdAt","profile","profileId","revision","safety","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiReviews","fields":["activate","conversationId","createdAt","id","profile","revision","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiReviews","fields":["conversationId","createdAt","draftId","draftRevision","id","privateFacts","publicFacts","responseDeadline"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiFacts","fields":["conversationId","facts","id"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"workerAiSaves","fields":["createdAt","reviewId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskReviewCommands","fields":["createdAt","needId","needRevision","reviewId","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaClassifications","fields":["createdAt","id","materiality","needId","needRevision","outcome","questionId","state","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaCommands","fields":["createdAt","questionId","status","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT"},{"key":"ownedMediaAssets","fields":["byteSize","bytesIncluded","conversationId","createdAt","height","id","profileId","scope","selected","state","width"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAdmission","fields":["admittedAt","retiredAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureRequests","fields":["closedAt","id","preparedAt","requestedAt","revision","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureExecution","fields":["closedAt","requestId","requestedAt","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureActions","fields":["dispatchedAt","evidence","kind","state","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMessages","fields":["id","groupId","body","createdAt"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMemberships","fields":["groupId","agreementId","joinedAt","endedAt"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownLocationSnapshots","fields":["agreementId","agreementVersion","latitude","longitude","accuracyMeters","capturedAt","sharedAt"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownLocationCommands","fields":["agreementId","agreementVersion","kind","state","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"},{"key":"ownAcceptedTaskMedia","fields":["agreementId","agreementVersion","needId","needRevision","state","assets","capturedAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCases","fields":["id","caseNumber","channel","topic","title","desiredOutcome","context","status","revision","createdAt","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvents","fields":["id","caseId","sequence","kind","authorRole","body","decisionId","appealId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportDecisions","fields":["id","caseId","caseRevision","outcome","reasonCode","explanation","effect","evidenceIds","priorDecisionId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportAppeals","fields":["id","caseId","decisionId","status","decisionResultId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvidence","fields":["id","caseId","eventId","reference","createdAt","bytesIncluded"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCommands","fields":["kind","state","caseId","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportReadMarkers","fields":["caseId","sequence","updatedAt"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementPhotos","fields":["id","agreementId","agreementVersion","messageId","state","width","height","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownErasureSteps","fields":["generation","ordinal","state","rowsChanged","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementVoice","fields":["id","agreementId","agreementVersion","messageId","state","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || private.closure_taxonomy_export_catalog_v1() || '[{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]'::jsonb || '[{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"}]'::jsonb || '[{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"aiPinPending","fields":["conversationId","locationRevision","changedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"aiPinResults","fields":["conversationId","locationRevision","assistantMessage","title","description","createdAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownGroupMedia","fields":["id","groupId","messageId","kind","state","width","height","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"dispatchMatchingFacts","fields":["revision","sourceKind","entityKey","recordedAt","deleted","payload"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.owner_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnPublications","fields":["needId","needRevision","publishedAt","audienceCompletedAt","distributionCompletedAt","stoppedAt","memberCount"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnMemberships","fields":["needId","needRevision","recordedAt","checkedAt","outcome","reasonCodes"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownRetentionJobs","fields":["id","needId","conversationId","dataset","phase","status","dueAt","lastCode","createdAt","updatedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownRetentionStorageActions","fields":["id","jobId","assetId","state","createdAt","firstDispatchedAt","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb; $function$;
CREATE OR REPLACE FUNCTION private.data_export_snapshot(p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 with configured as (select value as config from jsonb_array_elements(p_binding#>'{delivery,datasets}')),
 owned_rows as materialized (select 'account' as key,jsonb_build_object('id',t.id,'email',t.email,'fullName',t.full_name,'city',t.city,'phone',t.phone,'activeMode',t.active_mode,'createdAt',t.created_at) as value from public.app_accounts t where t.id=p_account_id
union all
select 'profiles' as key,jsonb_build_object('id',t.id,'kind',t.kind,'displayName',t.display_name,'city',t.city,'headline',t.headline,'bio',t.bio,'status',t.profile_status,'skills',t.skills,'operatingCountryCode',t.operating_country_code,'dispatchEligibleSince',t.worker_dispatch_eligible_since,'dispatchClockSource',t.worker_dispatch_clock_source) as value from public.app_profiles t where t.account_id=p_account_id
union all
select 'calendar' as key,jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.state) as value from private.worker_calendar_events t where t.worker_account_id=p_account_id
union all
select 'needs' as key,jsonb_build_object('id',t.id,'title',t.title,'description',t.description,'status',t.status,'revision',t.revision,'countryCode',t.task_country_code,'timezone',t.task_timezone,'executionMode',t.execution_location_mode,'startsAt',t.starts_at,'endsAt',t.ends_at,'requiredSlots',t.required_slots) as value from public.needs t where t.requester_account_id=p_account_id
union all
select 'needPrivate' as key,jsonb_build_object('needId',t.need_id,'exactAddress',t.exact_address,'accessNotes',t.access_notes,'latitude',t.exact_lat,'longitude',t.exact_lng,'resolvedPoints',coalesce((select jsonb_agg(jsonb_build_object('slot',v->'slot','latitudeE6',v->'latitudeE6','longitudeE6',v->'longitudeE6','address',v->'address','accessNotes',v->'accessNotes') order by v->>'slot') from jsonb_array_elements(t.resolved_location#>'{value,points}') v),'[]'::jsonb)) as value from public.need_sensitive t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
union all
select 'responses' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'kind',t.response_kind,'status',t.status,'needRevision',t.submitted_against_need_revision,'priceRsd',t.price_rsd,'coveredSlots',t.covered_slots,'scopeNote',t.scope_note,'message',t.bounded_message,'createdAt',t.created_at) as value from public.marketplace_responses t where t.worker_account_id=p_account_id
union all
select 'ownQuestions' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'question',t.question_text,'status',t.status,'createdAt',t.created_at) as value from private.preselection_qa_questions t where t.asker_account_id=p_account_id
union all
select 'ownAnswers' as key,jsonb_build_object('id',t.id,'questionId',t.question_id,'version',t.answer_version,'answer',t.answer_text,'createdAt',t.created_at) as value from private.preselection_qa_answer_versions t where t.answered_by_account_id=p_account_id
union all
select 'agreements' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'status',t.status,'currentVersion',t.current_version,'createdAt',t.created_at) as value from public.agreements t where t.requester_account_id=p_account_id or t.worker_account_id=p_account_id
union all
select 'ownAgreementMessages' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'body',t.body,'createdAt',t.created_at,'agreementVersion',t.agreement_version,'assetIds',to_jsonb(t.photo_asset_ids),'voiceAssetId',t.voice_asset_id) as value from public.agreement_messages t join public.agreements a on a.id=t.agreement_id where t.sender_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'consent' as key,jsonb_build_object('id',t.id,'termsVersion',t.terms_version_label,'termsSha256',t.terms_content_sha256,'privacyVersion',t.privacy_version_label,'privacySha256',t.privacy_content_sha256,'acceptedAt',t.accepted_at) as value from public.account_legal_acceptance_events t where t.account_id=p_account_id
union all
select 'notifications' as key,jsonb_build_object('id',t.id,'role',t.recipient_role,'channel',t.channel,'state',t.state,'title',t.title,'body',t.body,'createdAt',t.created_at,'readAt',t.read_at) as value from public.notification_deliveries t where t.recipient_user_id=p_account_id
union all
select 'aiMessages' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'role',t.role,'content',t.body,'pinEventRevision',t.pin_event_revision,'createdAt',t.created_at) as value from public.ai_messages t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinPending' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,'changedAt',t.changed_at) as value
 from private.ai_confirmed_pin_pending t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinResults' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,
 'assistantMessage',t.assistant_message,'title',t.title,'description',t.description,'createdAt',t.created_at) as value
 from private.ai_confirmed_pin_results t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'mediaMetadata' as key,jsonb_build_object('name',t.name,'createdAt',t.created_at,'bytesIncluded',false) as value from storage.objects t where t.bucket_id='profile-media' and split_part(t.name,'/',1)=p_account_id::text
union all
select 'exportRequests' as key,jsonb_build_object('id',t.id,'kind',t.request_kind,'status',t.status,'requestedAt',t.requested_at,'completedAt',t.completed_at) as value from public.data_export_requests t where t.account_id=p_account_id
union all
select 'ownAudit' as key,jsonb_build_object('id',t.id,'eventType',t.event_type,'entityType',t.entity_type,'entityId',t.entity_id,'createdAt',t.created_at) as value from private.marketplace_audit_log t where t.actor_user_id=p_account_id
union all
select 'ownAgreementReviews' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'rating',t.rating,'tags',t.tags,'createdAt',t.created_at,'comment',(select c.comment from private.agreement_review_comments_v1 c where c.review_id=t.id)) as value from private.agreement_reviews t join public.agreements a on a.id=t.agreement_id where t.reviewer_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'ownSafetyReports' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'agreementId',t.agreement_id,'category',t.category,'reason',t.reason,'narrative',t.narrative,'status',t.status,'createdAt',t.created_at) as value from private.safety_reports t where t.reporter_account_id=p_account_id
union all
select 'ownBlocks' as key,jsonb_build_object('targetAccountId',t.blocked_account_id,'active',t.active,'revision',t.revision,'updatedAt',t.updated_at) as value from private.account_blocks t where t.blocker_account_id=p_account_id
union all
select 'workerAiDrafts' as key,jsonb_build_object('conversationId',t.conversation_id,'profileId',t.profile_id,'revision',t.revision,'safety',t.safety,'profile',private.data_export_worker_candidate_v5(t.candidate),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.provider_capacity_draft),'createdAt',t.created_at) as value from private.worker_ai_sessions t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'workerAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'revision',t.revision,'activate',private.data_export_scalar_v5(t.envelope->'activate','boolean'),'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.envelope->'reviewedProviderCapacities'),'createdAt',t.created_at) as value from private.worker_ai_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'draftId',private.data_export_scalar_v5(t.envelope->'draftId','string'),'draftRevision',private.data_export_scalar_v5(t.envelope->'draftRevision','number'),'responseDeadline',private.data_export_scalar_v5(t.envelope->'responseDeadline','string'),'publicFacts',private.data_export_task_facts_v5(t.envelope->'publicProjection'),'privateFacts',private.data_export_task_facts_v5(t.envelope->'ownerPrivateProjection'),'createdAt',t.created_at) as value from private.ai_task_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiFacts' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'facts',private.data_export_task_facts_v5(jsonb_build_array(jsonb_build_object('key',t.fact_key,'value',t.fact_value,'displayValue',t.display_value,'status',t.status)))) as value from public.ai_structured_facts t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
union all
select 'workerAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.worker_ai_turns t where t.account_id=p_account_id
union all
select 'workerAiSaves' as key,jsonb_build_object('reviewId',t.review_id,'createdAt',t.created_at) as value from private.worker_ai_saves t where t.account_id=p_account_id
union all
select 'taskReviewCommands' as key,jsonb_build_object('reviewId',t.review_id,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'createdAt',t.created_at) as value from private.ai_task_review_commands t where t.account_id=p_account_id
union all
select 'taskAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'cancelledAt',t.cancelled_at,'createdAt',t.created_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.ai_need_turn_commands t where t.account_id=p_account_id
union all
select 'qaClassifications' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'needRevision',t.need_revision,'questionId',t.question_id,'type',t.command_type,'state',t.state,'outcome',t.outcome,'materiality',t.materiality,'createdAt',t.created_at) as value from private.qa_ai_commands t where t.account_id=p_account_id
union all
select 'qaCommands' as key,jsonb_build_object('type',t.command_type,'questionId',private.data_export_scalar_v5(t.result->'questionId','string'),'status',private.data_export_scalar_v5(t.result->'status','string'),'createdAt',t.created_at) as value from private.preselection_qa_commands t where t.actor_account_id=p_account_id
union all
select 'ownedMediaAssets' as key,jsonb_build_object('id',t.id,'scope',t.scope,'conversationId',t.conversation_id,'profileId',t.profile_id,'state',t.state,'selected',t.selected,'width',t.width,'height',t.height,'byteSize',t.byte_size,'bytesIncluded',false,'createdAt',t.created_at) as value from private.owned_media_assets t where t.account_id=p_account_id
union all
select 'testAdmission' as key,jsonb_build_object('admittedAt',t.admitted_at,'retiredAt',t.retired_at) as value from private.ai_test_accounts_v5 t where t.account_id=p_account_id
union all
select 'testAllocations' as key,jsonb_build_object('kind',t.kind,'allocatedMaximumMicrousd',t.max_cost_microusd,'measuredProviderCharge',coalesce(t.settlement_basis='MEASURED',false),'settledMicrousd',t.settled_microusd,'settlementBasis',t.settlement_basis,'settledAt',t.settled_at,'createdAt',t.created_at,
 'model',case when char_length(u.model) between 1 and 100 and char_length(btrim(u.model))>0 then u.model else null end,
 'promptTokens',case when u.prompt_tokens between 0 and 10000000 then u.prompt_tokens else null end,
 'outputTokens',case when u.output_tokens between 0 and 10000000 then u.output_tokens else null end,
 'totalTokens',case when u.total_tokens between 0 and 20000000 then u.total_tokens else null end,
 'usageRecordedAt',case when isfinite(u.recorded_at) then u.recorded_at else null end,
 'measuredAudioBytes',case when t.kind='STT' and t.measured_audio_bytes>0 then t.measured_audio_bytes::text else null end,
 'measuredTranscriptChars',case when t.kind='STT' and t.measured_transcript_chars>=0 then t.measured_transcript_chars else null end
 ) as value from private.ai_test_reservations_v5 t
 left join private.ai_test_usage_v5 u on u.operation_id=t.operation_id and u.account_id=t.account_id
 where t.account_id=p_account_id
union all
select 'closureRequests' as key,jsonb_build_object('id',t.id,'state',t.state,'revision',t.revision,'requestedAt',t.requested_at,'preparedAt',t.prepared_at,'closedAt',t.closed_at) as value from private.account_closure_requests t where t.account_id=p_account_id
union all
select 'closureExecution' as key,jsonb_build_object('requestId',t.request_id,'state',t.state,'requestedAt',t.requested_at,'closedAt',t.closed_at) as value from private.closure_executions_v5 t where t.account_id=p_account_id
union all
select 'closureActions' as key,jsonb_build_object('kind',t.kind,'state',t.state,'dispatchedAt',t.dispatched_at,'verifiedAt',t.verified_at,'evidence',t.evidence) as value from private.closure_actions_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMessages' as key,jsonb_build_object('id',t.id,'groupId',t.group_id,'body',t.body,'createdAt',t.created_at) as value
 from private.group_messages_v5 t where t.sender_account_id=p_account_id
union all
select 'ownGroupMemberships' as key,jsonb_build_object('groupId',t.group_id,'agreementId',t.agreement_id,'joinedAt',t.joined_at,'endedAt',t.ended_at) as value
 from private.group_memberships_v5 t where t.account_id=p_account_id
union all
select 'ownLocationSnapshots' as key,jsonb_build_object('agreementId',c.agreement_id,'agreementVersion',c.agreement_version,
 'latitude',t.latitude,'longitude',t.longitude,'accuracyMeters',t.accuracy_meters,'capturedAt',t.captured_at,'sharedAt',t.shared_at) as value
 from private.agreement_location_points t join private.agreement_location_commands c using(actor_account_id,client_request_id)
 join public.agreements a on a.id=c.agreement_id where t.actor_account_id=p_account_id and a.worker_account_id=p_account_id and c.kind='SHARE' and c.state='COMMITTED'
union all
select 'ownLocationCommands' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'kind',t.kind,'state',t.state,'createdAt',t.created_at) as value
 from private.agreement_location_commands t join public.agreements a on a.id=t.agreement_id where t.actor_account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
union all
select 'ownAcceptedTaskMedia' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'capturedAt',t.captured_at,'bytesIncluded',false,
 'assets',(select coalesce(jsonb_agg(jsonb_build_object('assetId',x->>'assetId','width',private.data_export_scalar_v5(x->'width','number'),'height',private.data_export_scalar_v5(x->'height','number'),'byteSize',private.data_export_scalar_v5(x->'byteSize','number')) order by ordinal),'[]') from jsonb_array_elements(t.assets) with ordinality as j(x,ordinal))) as value
 from private.agreement_media_snapshots_v5 t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and a.requester_account_id=p_account_id
union all
select 'ownSupportCases',jsonb_build_object('id',t.id,'caseNumber',t.case_number::text,'channel',t.channel,'topic',t.topic,'title',t.title,'desiredOutcome',t.desired_outcome,'context',t.context,'status',t.status,'revision',t.revision,'createdAt',t.created_at,'updatedAt',t.updated_at) from private.support_cases_v5 t where t.account_id=p_account_id
union all
select 'ownSupportEvents',jsonb_build_object('id',t.id,'caseId',t.case_id,'sequence',t.sequence::text,'kind',t.kind,'authorRole',t.author_role,'body',case when t.kind='SAFETY_REPORT' then (select narrative from private.safety_reports where id=c.safety_report_id) else t.body end,'decisionId',t.decision_id,'appealId',t.appeal_id,'createdAt',t.created_at) from private.support_events_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportDecisions',jsonb_build_object('id',t.id,'caseId',t.case_id,'caseRevision',t.case_revision,'outcome',t.outcome,'reasonCode',t.reason_code,'explanation',t.explanation,'effect',t.effect,'evidenceIds',to_jsonb(t.evidence_ids),'priorDecisionId',t.prior_decision_id,'createdAt',t.created_at) from private.support_decisions_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportAppeals',jsonb_build_object('id',t.id,'caseId',t.case_id,'decisionId',t.decision_id,'status',t.status,'decisionResultId',t.decision_result_id,'createdAt',t.created_at) from private.support_appeals_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportEvidence',jsonb_build_object('id',t.id,'caseId',t.case_id,'eventId',t.event_id,'reference',t.snapshot,'createdAt',t.created_at,'bytesIncluded',false) from private.support_evidence_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.submitted_by_account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportCommands',jsonb_build_object('kind',t.kind,'state',t.state,'caseId',t.case_id,'createdAt',t.created_at) from private.support_commands_v5 t where t.account_id=p_account_id
union all
select 'ownSupportReadMarkers',jsonb_build_object('caseId',t.case_id,'sequence',t.sequence::text,'updatedAt',t.updated_at) from private.support_read_markers_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementPhotos',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'width',t.width,'height',t.height,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_photo_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMedia',jsonb_build_object('id',t.id,'groupId',t.group_id,'messageId',t.attached_message_id,'kind',t.kind,'state',t.state,'width',t.width,'height',t.height,'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.admitted_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.group_media_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementVoice',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_voice_uploads_v1 t where t.account_id=p_account_id
union all
select 'ownErasureSteps',jsonb_build_object('generation',t.generation,'ordinal',t.ordinal,'state',t.state,'rowsChanged',t.affected_rows,'verifiedAt',t.verified_at) from private.closure_redaction_steps_v5 t where t.account_id=p_account_id
 union all select 'ownLocationMigrationPreimage',jsonb_build_object('needId',t.need_id,'capturedAt',t.captured_at,'confirmedAt',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then private.data_export_scalar_v5(t.resolved_location->'confirmedAt','string') else null end,'points',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then (select coalesce(jsonb_agg(jsonb_build_object('slot',private.data_export_scalar_v5(pt->'slot','string'),'address',private.data_export_scalar_v5(pt->'address','string'),'latitudeE6',private.data_export_scalar_v5(pt->'latitudeE6','number'),'longitudeE6',private.data_export_scalar_v5(pt->'longitudeE6','number')) order by ord),'[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(t.resolved_location#>'{value,points}')='array' then t.resolved_location#>'{value,points}' else '[]'::jsonb end) with ordinality as points(pt,ord) where jsonb_typeof(pt)='object') else '[]'::jsonb end) from private.geo_privacy_20261121_preimage t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'ownRetentionCursor',jsonb_build_object('abandonedAt',t.abandoned_at,'conversationId',t.conversation_id) from private.retention_scan_cursors t where t.scope_id=p_account_id and t.scope_id<>'00000000-0000-0000-0000-000000000000'::uuid
 union all select 'ownTaskPreEvaluations',jsonb_build_object('reviewId',t.review_id,'state',t.state,'outcome',t.outcome,'createdAt',t.created_at,'settledAt',t.settled_at) from private.ai_task_review_pre_evaluations t where t.account_id=p_account_id
 union all select 'ownResponseDeclines',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'status',t.result->>'status','createdAt',t.created_at) from private.response_decline_commands t where t.requester_account_id=p_account_id
 union all select 'ownClassificationHints',jsonb_build_object('conversationId',t.conversation_id,'draftRevision',t.draft_revision,'service',t.service,'mode',t.mode,'ambiguityPrompt',t.ambiguity_prompt,'reason',t.reason,'createdAt',t.created_at,'consumedAt',t.consumed_at) from private.classification_turn_hints t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
 union all select 'ownApplicationCapacitySnapshots',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'capacity',t.provider_capacity,'declarationRevision',t.provider_capacity_revision,'createdAt',t.created_at,'categoryId',t.provider_capacity_category_id) from private.response_application_snapshots t join public.marketplace_responses r on r.id=t.response_id where r.worker_account_id=p_account_id and t.provider_capacity_revision is not null
 union all select 'ownProviderCapacityDeclarations',jsonb_build_object('revision',t.revision,'capacity',t.capacity,'declaredAt',t.declared_at,'categoryId',t.category_id,'declarationScope',t.declaration_scope) from private.provider_capacity_declarations_v1 t where t.account_id=p_account_id
 union all select 'ownAgreementPersonalPeriods',jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'updatedAt',t.updated_at) from private.agreement_personal_periods t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
 union all select key,value from private.closure_taxonomy_export_rows_v1(p_account_id) union all select 'needRequirements',jsonb_build_object('needId',t.need_id,'criticalConditions',t.critical_conditions,'handoff',t.handoff) from public.need_requirement_details t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'dispatchMatchingFacts',jsonb_build_object('revision',t.revision,'sourceKind',t.source_kind,
  'entityKey',t.entity_key,'recordedAt',t.recorded_at,'deleted',t.deleted,'payload',t.payload)
  from private.dispatch_match_facts_v1 t where t.owner_account_id=p_account_id
 union all select 'dispatchOwnPublications',jsonb_build_object('needId',t.need_id,'needRevision',t.captured_revision,
  'publishedAt',t.published_at,'audienceCompletedAt',t.audience_completed_at,
  'distributionCompletedAt',t.distribution_completed_at,'stoppedAt',t.stopped_at,'memberCount',t.member_count)
  from private.dispatch_publications_v1 t where t.requester_account_id=p_account_id
 union all select 'dispatchOwnMemberships',jsonb_build_object('needId',t.need_id,'needRevision',t.captured_revision,
  'recordedAt',t.recorded_at,'checkedAt',t.delivery_checked_at,
  'outcome',t.delivery_outcome,'reasonCodes',t.delivery_reason_codes)
  from private.dispatch_publication_members_v1 t where t.worker_account_id=p_account_id
 union all select 'ownRetentionJobs',jsonb_build_object('id',t.id,'needId',t.need_id,'conversationId',t.conversation_id,
  'dataset',t.dataset,'phase',t.phase,'status',t.status,'dueAt',t.due_at,'lastCode',t.last_code,'createdAt',t.created_at,'updatedAt',t.updated_at)
  from private.retention_jobs t where t.account_id=p_account_id
 union all select 'ownRetentionStorageActions',jsonb_build_object('id',t.id,'jobId',t.job_id,'assetId',t.asset_id,'state',t.state,
  'createdAt',t.created_at,'firstDispatchedAt',t.first_dispatched_at,'verifiedAt',t.verified_at)
  from private.retention_storage_actions t where t.account_id=p_account_id),
 projected as (select r.key,(select jsonb_object_agg(field,r.value->field order by field) from jsonb_array_elements_text(c.config->'fields') field) as value
 from owned_rows r join configured c on c.config->>'key'=r.key and c.config->>'mode'='INCLUDE'),
 grouped as (select c.config->>'key' as key,coalesce(jsonb_agg(p.value order by p.value::text) filter(where p.key is not null),'[]'::jsonb) as rows
 from configured c left join projected p on p.key=c.config->>'key' where c.config->>'mode'='INCLUDE' group by c.config->>'key')
 select jsonb_build_object('schemaVersion','USKOCI_DATA_EXPORT_V2','receiptId',p_receipt_id,'accountId',p_account_id,'snapshotAt',p_cutoff,
 'projectionVersion','OWN_ACCOUNT_V5_20','policy',jsonb_build_object('policyId',p_binding->'policyId','policyVersion',p_binding->'policyVersion','privacyDocumentId',p_binding->'privacyDocumentId','privacyContentSha256',p_binding->'privacyContentSha256','sha256',p_binding->'sha256'),
 'datasets',(select jsonb_object_agg(key,rows order by key) from grouped),
 'datasetCounts',(select jsonb_object_agg(key,jsonb_array_length(rows) order by key) from grouped),
 'reviewedOmissions',(select coalesce(jsonb_agg(config order by config->>'key'),'[]'::jsonb) from configured where config->>'mode'='EXCLUDE'))::text
 where exists(select 1 from public.app_accounts where id=p_account_id);
$function$;
CREATE OR REPLACE FUNCTION private.closure_redaction_relations_v5()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ SELECT ARRAY['private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1','private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews','private.worker_ai_sessions','public.ai_action_proposals','public.ai_structured_facts','public.ai_messages','private.geo_privacy_20261121_preimage','private.retention_scan_cursors','private.classification_turn_hints','private.ai_task_review_pre_evaluations','private.response_decline_commands','private.ai_need_turn_commands','private.worker_ai_turns','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','public.ai_conversations','private.need_draft_save_commands','private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands','private.qa_ai_commands','private.need_publication_decisions','private.need_revision_events','private.preselection_qa_answer_versions','private.preselection_qa_questions','private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions','private.response_application_snapshots','public.marketplace_response_versions','public.marketplace_responses','public.agreement_invalidations_v1','public.agreement_messages','private.group_messages_v5','public.agreement_versions','public.agreement_change_proposals','public.agreement_execution','private.agreement_location_points','private.agreement_location_commands','public.need_sensitive','public.need_geography','public.need_requirement_details','public.needs','public.data_export_requests','private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries','public.user_activity_events','public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries','private.dispatch_schedule','public.dispatch_rounds','public.access_grants','public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization','private.support_read_markers_v5','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.group_media_uploads_v5','private.account_block_commands','private.marketplace_audit_log','private.retention_storage_actions','private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5','private.account_lineage_events_v5','private.account_lineage_v5','private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','public.app_profiles','public.app_accounts','private.agreement_review_comments_v1','private.agreement_personal_periods','private.provider_capacity_declarations_v1','private.dispatch_publication_members_v1','private.dispatch_publications_v1','private.dispatch_match_facts_v1']::text[]; $function$;
CREATE OR REPLACE FUNCTION private.closure_redaction_scope_v5(r text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 IF r='private.retention_storage_actions' THEN RETURN 't.account_id=$1';END IF;

 if r='private.dispatch_match_facts_v1' then return 't.owner_account_id=$1 or t.peer_account_id=$1';end if;
 if r='private.dispatch_publications_v1' then return 't.requester_account_id=$1';end if;
 if r='private.dispatch_publication_members_v1' then return 't.worker_account_id=$1';end if;
 if r=ANY(ARRAY['private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_scope_v1(r);end if;
 if not(r=any(private.closure_redaction_relations_v5())) then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 return case
 when r='public.agreement_invalidations_v1' then
  't.agreement_id in(select id from public.agreements where requester_account_id=$1 or worker_account_id=$1)'
 when r='private.geo_privacy_20261121_preimage' then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.retention_scan_cursors' then '(t.scope_id=$1 or (t.scope_id=''00000000-0000-0000-0000-000000000000''::uuid and t.conversation_id in(select id from public.ai_conversations where account_id=$1)))'
 when r='private.ai_task_review_pre_evaluations' then 't.account_id=$1'
 when r='private.response_decline_commands' then 't.requester_account_id=$1'
 when r='private.classification_turn_hints' then 't.conversation_id in(select id from public.ai_conversations where account_id=$1)'
 when r='private.provider_capacity_declarations_v1' then 't.account_id=$1'
 when r='private.agreement_personal_periods' then 't.account_id=$1'
 when r='public.app_accounts' then 't.id=$1'
 when r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','public.app_profiles','public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews',
  'private.worker_ai_sessions','private.ai_need_turn_commands','private.worker_ai_turns','private.need_draft_save_commands','private.qa_ai_commands',
  'private.data_export_artifacts','public.data_export_requests','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.group_media_uploads_v5',
  'private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5',
  'private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','private.support_read_markers_v5','private.account_lineage_v5','private.account_lineage_events_v5') then 't.account_id=$1'
 when r='private.agreement_review_comments_v1' then 't.author_account_id=$1' when r in('private.need_edit_commands','private.need_publish_commands','private.remaining_search_close_commands') then 't.requester_account_id=$1'
 when r in('private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands',
  'public.marketplace_responses','public.worker_match_preferences','private.worker_calendar_events','public.opportunity_deliveries') then 't.worker_account_id=$1'
 when r='private.worker_calendar_serialization' then 't.worker_profile_id in(select id from public.app_profiles where account_id=$1)'
 when r in('public.need_sensitive','public.need_geography','public.need_requirement_details','private.need_revision_events','private.need_publication_decisions',
  'private.dispatch_schedule','public.dispatch_rounds') then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='public.needs' then 't.requester_account_id=$1'
 when r in('private.response_application_snapshots','public.marketplace_response_versions') then 't.response_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 when r='private.preselection_qa_questions' then 't.asker_account_id=$1'
 when r='private.preselection_qa_answer_versions' then 't.answered_by_account_id=$1'
 when r='private.preselection_qa_policy_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select policy_decision_id from private.qa_ai_commands where account_id=$1))'
 when r='private.preselection_qa_materiality_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select materiality_decision_id from private.qa_ai_commands where account_id=$1))'
 when r in('private.preselection_qa_commands','private.account_block_commands','private.agreement_location_commands','private.agreement_location_points') then 't.actor_account_id=$1'
 when r in('public.agreement_messages','private.group_messages_v5') then 't.sender_account_id=$1'
 when r='public.agreement_change_proposals' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_versions' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_execution' then 't.problem_opened_by=$1'
 when r='public.access_grants' then '$1 in(t.granted_by_account_id,t.granted_to_account_id)'
 when r in('public.notification_preferences','public.notification_push_devices') then 't.user_id=$1'
 when r='public.notification_push_attempts' then 't.delivery_id in(select id from public.notification_deliveries where recipient_user_id=$1) or t.device_id in(select id from public.notification_push_devices where user_id=$1)'
 when r='public.notification_deliveries' then 't.recipient_user_id=$1'
 when r='public.user_activity_events' then 't.recipient_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.marketplace_audit_log' then 't.actor_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1) or t.entity_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 else null end;
end $function$;
CREATE OR REPLACE FUNCTION private.closure_redaction_patch_v5(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p jsonb:='{}';k text;h text;ag public.agreements;terms jsonb;
begin
 IF r='private.retention_storage_actions' THEN
  IF t->>'account_id' IS DISTINCT FROM a::text THEN RETURN NULL;END IF;
  IF private.closure_erasure_media_protected_v5(a,t->>'object_path') THEN RETURN NULL;END IF;
  IF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='profile-media' AND name=t->>'object_path')
   THEN RAISE EXCEPTION 'ERASURE_STORAGE_NOT_CLEAN';END IF;
  RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 END IF;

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
 elsif r='private.retention_jobs' then p:=jsonb_build_object('source_scope',null,'mutation_certificate',null);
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
 if p='{}'::jsonb or NOT EXISTS(SELECT 1 FROM jsonb_each(p) x WHERE t->x.key IS DISTINCT FROM x.value) then return null;end if;
 return jsonb_build_object('operation','UPDATE','patch',p);
end $function$;
CREATE OR REPLACE FUNCTION private.closure_taxonomy_patch_v1(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE p jsonb;h text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x WHERE x->>'relation'=r)
 OR t IS NULL OR a IS NULL OR g IS NULL THEN RAISE EXCEPTION 'F01_PATCH_CONTEXT_INVALID';END IF;
 IF private.closure_taxonomy_held_v1(r,t,a) THEN RETURN NULL;END IF;
 h:=encode(extensions.digest(convert_to('AF-D22:F01:'||r||':'||coalesce(t->>'id',t->>'request_key',a::text),'UTF8'),'sha256'),'hex');
 IF r='private.work_taxonomy_review_batches_v1' THEN
  p:=jsonb_build_object('plans','[]'::jsonb,'review_digest',h,'plans_digest',h,'result',jsonb_build_object('erasedBy','AF-D22'));
 ELSIF r='private.work_taxonomy_admissions_v1' THEN
  p:=jsonb_build_object('plan','{}'::jsonb,'source_review_digest',h,'plan_digest',h);
  IF t->'result'<>'null'::jsonb THEN p:=p||jsonb_build_object('result',jsonb_build_object('erasedBy','AF-D22'));END IF;

 ELSE RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 END IF;
 IF NOT EXISTS(SELECT 1 FROM jsonb_each(p) x WHERE t->x.key IS DISTINCT FROM x.value) THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('operation','UPDATE','patch',p);
END $function$;
CREATE OR REPLACE FUNCTION private.closure_source_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(private.closure_schema_digest_v5_139()||':'||private.closure_erasure_program_digest_v5()||':'||private.agreement_invalidation_surface_v1()||':'||private.agreement_voice_surface_v1()||':'||string_agg(signature||':'||md5(p.prosrc),E'\n' order by signature),'UTF8'),'sha256'),'hex')
 from unnest(array['private.ai_task_review_immutable()','private.claim_need_retention_job(uuid)','private.claim_retention_job(uuid)','private.dispatch_match_fact_capture_v1()','private.edge_worker_tick_v5(timestamp with time zone)','private.execute_need_retention_job(uuid,uuid)','private.execute_retention_job(uuid,uuid)','private.guard_ai_fact_schema()','private.guard_ai_fact_write()','private.guard_media_evidence_asset_v5()','private.guard_need_edit_base_marker()','private.guard_need_write()','private.guard_profile_write()','private.guard_remaining_search_close_fields()','private.guard_retention_ai_origin()','private.reject_need_publication_decision_mutation()','private.retention_assert_media_path_available(text)','private.retention_execution_binding()','private.retention_maintenance(integer)','private.retention_need_account_held(uuid)','private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)','private.retention_need_binding()','private.retention_need_candidate(uuid,timestamp with time zone)','private.retention_need_conversation_held(uuid,uuid)','private.retention_need_conversations(uuid)','private.retention_need_ids(jsonb,text)','private.retention_need_media_exclusive(uuid,uuid)','private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_need_patch(text,jsonb,text)','private.retention_need_relations()','private.retention_need_row_blocker(private.retention_jobs,text,jsonb)','private.retention_need_scope(text)','private.retention_need_scope_snapshot(uuid,jsonb)','private.retention_need_terminal_clock()','private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)','private.retention_storage_path_retired(text)','private.retention_storage_write_fence()','private.set_updated_at()','public.rpc_ai_need_review_v2(uuid)','public.rpc_claim_retention_storage_action_service()','public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)','public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)','public.rpc_get_ai_confirmed_pin_state(uuid)','public.rpc_get_need_location_review(uuid)','public.rpc_get_retention_execution_status()','public.rpc_read_task(uuid)','public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)','rls_private.retention_need_source_visible(uuid)','private.data_export_descriptor(uuid,uuid)','private.data_export_lock(uuid,uuid,boolean)','private.data_export_maintenance(integer)','private.data_export_part_document(private.data_export_artifacts)','private.revoke_data_export_receipt(uuid,uuid)','public.rpc_authorize_data_export_download(uuid,uuid)','public.rpc_claim_data_export(uuid,uuid)','public.rpc_claim_data_export_cleanup(uuid,uuid)','public.rpc_complete_data_export(uuid,uuid,bigint,text)','public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','public.rpc_confirm_data_export_download(uuid,uuid)','public.rpc_fail_data_export(uuid,uuid,text,boolean)','public.rpc_get_data_export_status()','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','public.rpc_renew_data_export_lease(uuid,uuid)','public.rpc_request_data_export(text)','public.rpc_resolve_data_export_download(uuid,uuid,uuid)','private.capture_agreement_media_v5(uuid,integer,boolean)','private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)',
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
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=230
$function$;
CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[
'private.ai_need_turn_status(uuid,uuid,uuid)','private.ai_task_review_immutable()','private.claim_need_retention_job(uuid)','private.dispatch_match_fact_capture_v1()','private.edge_worker_tick_v5(timestamp with time zone)','private.execute_need_retention_job(uuid,uuid)','private.guard_ai_fact_schema()','private.guard_ai_fact_write()','private.guard_media_evidence_asset_v5()','private.guard_need_edit_base_marker()','private.guard_need_write()','private.guard_profile_write()','private.guard_remaining_search_close_fields()','private.guard_retention_ai_origin()','private.reject_need_publication_decision_mutation()','private.retention_assert_media_path_available(text)','private.retention_maintenance(integer)','private.retention_need_account_held(uuid)','private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)','private.retention_need_binding()','private.retention_need_candidate(uuid,timestamp with time zone)','private.retention_need_conversation_held(uuid,uuid)','private.retention_need_conversations(uuid)','private.retention_need_ids(jsonb,text)','private.retention_need_media_exclusive(uuid,uuid)','private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_need_patch(text,jsonb,text)','private.retention_need_relations()','private.retention_need_row_blocker(private.retention_jobs,text,jsonb)','private.retention_need_scope(text)','private.retention_need_scope_snapshot(uuid,jsonb)','private.retention_need_terminal_clock()','private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)','private.retention_storage_path_retired(text)','private.retention_storage_write_fence()','private.set_updated_at()','public.rpc_ai_need_review_v2(uuid)','public.rpc_claim_retention_storage_action_service()','public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)','public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)','public.rpc_get_need_location_review(uuid)','public.rpc_get_retention_execution_status()','public.rpc_read_task(uuid)','public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)','rls_private.retention_need_source_visible(uuid)',  'private.data_export_descriptor(uuid,uuid)',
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
ALTER FUNCTION private.retention_need_terminal_clock() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_terminal_clock() FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_binding() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_binding() FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_candidate(uuid,timestamp with time zone) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_candidate(uuid,timestamp with time zone) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_mutation_allowed(oid,text,jsonb,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_mutation_allowed(oid,text,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_conversations(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_conversations(uuid) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION rls_private.retention_need_source_visible(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION rls_private.retention_need_source_visible(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION rls_private.retention_need_source_visible(uuid) TO authenticated;
ALTER FUNCTION private.retention_need_account_held(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_account_held(uuid) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_conversation_held(uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_conversation_held(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.claim_need_retention_job(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.claim_need_retention_job(uuid) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.execute_need_retention_job(uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.execute_need_retention_job(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_ids(jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_ids(jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_scope_snapshot(uuid,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_scope_snapshot(uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_relations() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_relations() FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_scope(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_scope(text) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_patch(text,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_patch(text,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_row_blocker(private.retention_jobs,text,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_row_blocker(private.retention_jobs,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_need_media_exclusive(uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_need_media_exclusive(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_storage_path_retired(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_storage_path_retired(text) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_assert_media_path_available(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_assert_media_path_available(text) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_storage_write_fence() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_storage_write_fence() FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_storage_document(private.retention_storage_actions,private.retention_jobs) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_storage_document(private.retention_storage_actions,private.retention_jobs) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION public.rpc_claim_retention_storage_action_service() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.rpc_claim_retention_storage_action_service() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_claim_retention_storage_action_service() TO service_role;
ALTER FUNCTION public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid) TO service_role;
ALTER FUNCTION public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text) TO service_role;
CREATE TRIGGER z_retention_need_terminal_clock BEFORE INSERT OR UPDATE ON public.needs
 FOR EACH ROW EXECUTE FUNCTION private.retention_need_terminal_clock();
CREATE TRIGGER retention_storage_write_fence BEFORE INSERT OR UPDATE ON storage.objects
 FOR EACH ROW EXECUTE FUNCTION private.retention_storage_write_fence();
CREATE POLICY retention_task_private_source_visible ON public.ai_conversations AS RESTRICTIVE FOR SELECT TO authenticated USING(rls_private.retention_need_source_visible(id));
CREATE POLICY retention_task_private_source_visible ON public.ai_messages AS RESTRICTIVE FOR SELECT TO authenticated USING(rls_private.retention_need_source_visible(conversation_id));
CREATE POLICY retention_task_private_source_visible ON public.ai_structured_facts AS RESTRICTIVE FOR SELECT TO authenticated USING(rls_private.retention_need_source_visible(conversation_id));
CREATE POLICY retention_task_private_source_visible ON public.ai_action_proposals AS RESTRICTIVE FOR SELECT TO authenticated USING(rls_private.retention_need_source_visible(conversation_id));
SET LOCAL check_function_bodies=on;
DO $pins$ BEGIN
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_location_turn_document(uuid,uuid,uuid)') AND md5(p.prosrc)='b6c73a1b905df8925ff476c26a163847' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='3ba7dc5844be00aae37bc3c78d75a6c3') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.ai_location_turn_document(uuid,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_need_turn_status(uuid,uuid,uuid)') AND md5(p.prosrc)='b3a76ce842a8e4f7812cdaf93f514550' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=false AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='94ab62337fc8f8c53aa706358bae7ed9') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.ai_need_turn_status(uuid,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_task_review_immutable()') AND md5(p.prosrc)='74be5b3155a3e0b3ae3f9ee6d4afca24' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=false AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.ai_task_review_immutable()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.claim_retention_job(uuid)') AND md5(p.prosrc)='aa3252aaf050455a3c8cd58ccd3f604e' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=1 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='33ac4cedaf477bad24053517d9a154e5') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.claim_retention_job(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_program_digest_v5()') AND md5(p.prosrc)='9a03299b43bf2631b75ed4b913c13040' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_program_digest_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)') AND md5(p.prosrc)='532ad7a7f9e30ee39a6851742a459647' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_relations_v5()') AND md5(p.prosrc)='67cd5c875b8d444c11ea4190e672ed8e' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='i' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text[]' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_relations_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_scope_v5(text)') AND md5(p.prosrc)='16ccc2ec3d705766eeb4e391a07e5632' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='i' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d0584cba9f7db3ca0129712839ff7ab2') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_scope_v5(text)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_schema_digest_v5_139()') AND md5(p.prosrc)='988b9d3ab9c0dc7341cd30a391184e40' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_schema_digest_v5_139()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_source_digest_v5()') AND md5(p.prosrc)='d1e37e318067cfda25d02299cd15ee11' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_source_digest_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)') AND md5(p.prosrc)='9d3d5e9735be4c60ccd0a1fc6331e935' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_dataset_catalog()') AND md5(p.prosrc)='3d40433254bbfd348bd06037e0dd0e63' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='i' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.data_export_dataset_catalog()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)') AND md5(p.prosrc)='708613dfd674fdab760bf7c114846963' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='dde1336b0cee84a51b7bad410324a2b4') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.dispatch_match_fact_capture_v1()') AND md5(p.prosrc)='a4d1d6161889884cce166bf97562d129' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.dispatch_match_fact_capture_v1()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.edge_worker_tick_v5(timestamp with time zone)') AND md5(p.prosrc)='15a7feabb57209948ccf4e7bae39e988' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=1 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='c699db0922e2afe451babe22eed336ac') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.edge_worker_tick_v5(timestamp with time zone)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.execute_retention_job(uuid,uuid)') AND md5(p.prosrc)='92accf403d079d260e14e9da2d1bdaab' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='99a69588c16da7abd5bed7ec0cf4762e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.execute_retention_job(uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_ai_fact_schema()') AND md5(p.prosrc)='5d8d1a2fb5bc8d5d7cdb93ce686ed49b' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_ai_fact_schema()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_ai_fact_write()') AND md5(p.prosrc)='a12fe88a4e6e77821eaf87454dd24ab6' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_ai_fact_write()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_media_evidence_asset_v5()') AND md5(p.prosrc)='7c49cee119533053c23b93451acef5ec' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_media_evidence_asset_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_need_edit_base_marker()') AND md5(p.prosrc)='7ac64bd041337bed63050ab1d685caf1' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_need_edit_base_marker()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_need_write()') AND md5(p.prosrc)='72c5895cf030c8ea6babc9186cff103d' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_need_write()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_profile_write()') AND md5(p.prosrc)='d41436f7de13299ea5997ffe255e20dd' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_profile_write()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_remaining_search_close_fields()') AND md5(p.prosrc)='cc1a446c74613fb4a4876356ca4260af' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_remaining_search_close_fields()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_retention_ai_origin()') AND md5(p.prosrc)='da806150d17097506a9545731f95c4f3' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.guard_retention_ai_origin()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.media_refs_ready(uuid,text[])') AND md5(p.prosrc)='8ea1151e0da7f885daaa3f422fe618fa' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='boolean' AND md5(pg_get_function_arguments(p.oid))='5adc96baee99fad5c6715abcee303469') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.media_refs_ready(uuid,text[])';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.media_write_task_refs(public.ai_conversations,text[])') AND md5(p.prosrc)='fc5cdbf6500529daa8e9d694360f2ec9' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='void' AND md5(pg_get_function_arguments(p.oid))='219cefb669b06af07a9308ce0be8b06c') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.media_write_task_refs(public.ai_conversations,text[])';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.reject_need_publication_decision_mutation()') AND md5(p.prosrc)='a458d349c76f6ca9cb463af86ea76362' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.reject_need_publication_decision_mutation()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_ai_source_ready()') AND md5(p.prosrc)='23a5b8292ccf21bf94245916c0ef79f6' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='boolean' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.retention_ai_source_ready()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_execution_binding()') AND md5(p.prosrc)='cd27c9fb59ff6989f0d3484e3cb9889a' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.retention_execution_binding()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_maintenance(integer)') AND md5(p.prosrc)='86fc69889b9dda5a94964f9454acacc3' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=1 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='eee42f2dc56a7d965d786ab2a725f71f') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.retention_maintenance(integer)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.set_updated_at()') AND md5(p.prosrc)='c122d230a666cff8702e0baa5febf1d5' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=false AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.set_updated_at()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.support_capture_media_v5(uuid,integer,jsonb)') AND md5(p.prosrc)='353be4be5e45addd7712ec81c7c5c361' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='void' AND md5(pg_get_function_arguments(p.oid))='b4a259c559282b02e8c0291b7d5648ad') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='private.support_capture_media_v5(uuid,integer,jsonb)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_ai_need_review_v2(uuid)') AND md5(p.prosrc)='b058b4902d40adb54fd9fb41de2956df' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_ai_need_review_v2(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)') AND md5(p.prosrc)='2c07dc528f68becd040445b63f03141e' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_get_ai_confirmed_pin_state(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_need_location_review(uuid)') AND md5(p.prosrc)='93208acb6f6c0ebf0186d00ca9d9d083' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_get_need_location_review(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_retention_execution_status()') AND md5(p.prosrc)='31290f5119203f622c3580dafa5af13d' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.prosecdef=true AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_get_retention_execution_status()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_read_task(uuid)') AND md5(p.prosrc)='56cbc025f52ba50c4d5b36ea455324af' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}' AND p.prosecdef=false AND p.provolatile='s' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='1f8e42b207c2f299d6eb8f4e9c0fb794') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_read_task(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)') AND md5(p.prosrc)='475e02206f2ae9d13593af9114fbdf7a' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' AND p.prosecdef=true AND p.provolatile='v' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog'] AND p.prokind='f' AND p.proretset=false AND p.proisstrict=false AND p.proleakproof=false AND p.proparallel='u' AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=5 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='b00df68017af4bf08878c3cc7968e674') THEN RAISE EXCEPTION 'NEED_RETENTION_SOURCE_DRIFT' USING DETAIL='public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_terminal_clock()') AND md5(p.prosrc)='7220a6811ab1b92deefb6067be801945' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_terminal_clock()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_binding()') AND md5(p.prosrc)='f176193b2af6ea5d470281e2f7e7dcaf' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_binding()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_candidate(uuid,timestamp with time zone)') AND md5(p.prosrc)='e90d81d0bc01ae4bca5d91a9fc2225aa' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_candidate(uuid,timestamp with time zone)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)') AND md5(p.prosrc)='c5cf516bb59d36989502115e2e13c6ca' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_conversations(uuid)') AND md5(p.prosrc)='c34feec17874fa91e81584ccff46d063' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_conversations(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('rls_private.retention_need_source_visible(uuid)') AND md5(p.prosrc)='4fa02c18c182d7de0db4bb490b98c0d3' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='rls_private.retention_need_source_visible(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_account_held(uuid)') AND md5(p.prosrc)='abf0ebf17b06805f983721eb4ce6db36' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_account_held(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_conversation_held(uuid,uuid)') AND md5(p.prosrc)='42eb08dff250505ab710aafe73603e6b' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_conversation_held(uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)') AND md5(p.prosrc)='6955e2bde3548cbfdc38d6a3084fa0a4' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.claim_need_retention_job(uuid)') AND md5(p.prosrc)='78a5408c4b89e0a766002cb4a0ab237c' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.claim_need_retention_job(uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.execute_need_retention_job(uuid,uuid)') AND md5(p.prosrc)='92ab63757eb3e8cc5ac4379c7ad0d169' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.execute_need_retention_job(uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_ids(jsonb,text)') AND md5(p.prosrc)='66344a735d7abb94d492e8f11e377d4e' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_ids(jsonb,text)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_scope_snapshot(uuid,jsonb)') AND md5(p.prosrc)='72e39fa61678e132e71def87a3f9337b' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_scope_snapshot(uuid,jsonb)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_relations()') AND md5(p.prosrc)='3ca9a21708c8bd0163ca0f6b70888bd8' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_relations()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_scope(text)') AND md5(p.prosrc)='3d8d5665052cf0414ec3083b7c719a30' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_scope(text)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_patch(text,jsonb,text)') AND md5(p.prosrc)='b5b4c2995cc8ec5fd9b7e65641a6ce2f' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_patch(text,jsonb,text)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_row_blocker(private.retention_jobs,text,jsonb)') AND md5(p.prosrc)='16f6fe27a03f00aebea36ce653ddea84' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_row_blocker(private.retention_jobs,text,jsonb)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_media_exclusive(uuid,uuid)') AND md5(p.prosrc)='de204c03c7594eb54e34ce1b1685ad2d' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_need_media_exclusive(uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_path_retired(text)') AND md5(p.prosrc)='2c3788e450221f1ef0e3991840fda6f7' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_storage_path_retired(text)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_assert_media_path_available(text)') AND md5(p.prosrc)='5e3e9bb63a95ee3283811c7c2a208ad9' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_assert_media_path_available(text)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_write_fence()') AND md5(p.prosrc)='446870458b3e5d57204fa48ea35586ae' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_storage_write_fence()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)') AND md5(p.prosrc)='1d7555aca99e1c270dc43f2fe27319a4' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)') AND md5(p.prosrc)='97cc377a485b4d4914651361615e7fe4' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_retention_storage_action_service()') AND md5(p.prosrc)='c97d0c342c4c5adc6a11286aeba48b13' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_retention_storage_action_service()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)') AND md5(p.prosrc)='2b1b6b0e6176fb9863ca7c3968b22231' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)') AND md5(p.prosrc)='e65607989f98316f30c915fb015ee129' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') THEN RAISE EXCEPTION 'NEED_RETENTION_NEW_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)';END IF;
IF (SELECT relations FROM private.closure_dataset_catalog_v5 WHERE data_class='COMMAND_LEDGERS') IS DISTINCT FROM ARRAY['private.need_draft_save_commands','private.need_edit_commands','private.need_publish_commands','private.need_publication_decisions','private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands','private.selection_commands','private.remaining_search_close_commands','private.requester_identity_commands','private.preselection_qa_commands','private.ai_need_open_commands','private.ai_need_turn_commands','private.ai_task_review_commands','private.worker_ai_saves','private.account_block_commands','private.account_closure_requests','private.account_closure_commands','public.data_export_requests','private.data_export_artifacts','private.closure_executions_v5','private.closure_actions_v5','private.closure_start_commands_v5','private.qa_ai_commands','private.agreement_location_commands','private.support_commands_v5','private.support_grant_commands_v5','private.closure_redaction_certificate_v5','private.closure_redaction_steps_v5','private.closure_scope_sources_v5','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1','private.response_decline_commands','private.retention_scan_cursors','private.retention_storage_actions']::text[] THEN RAISE EXCEPTION 'NEED_RETENTION_DATASET_CATALOG_DRIFT';END IF;
IF (SELECT jsonb_agg(to_jsonb(t) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 t) IS DISTINCT FROM (SELECT jsonb_agg(v ORDER BY v->>'data_class') FROM jsonb_array_elements('[{"relations":["public.app_accounts"],"data_class":"ACCOUNT_IDENTITY"},{"relations":["public.agreements","public.agreement_versions","public.agreement_change_proposals","public.agreement_execution","private.connection_activations","private.group_conversations_v5","private.group_memberships_v5"],"data_class":"AGREEMENT_CORE"},{"relations":["public.agreement_messages","private.group_messages_v5","private.group_message_visibility_v5","public.agreement_invalidations_v1"],"data_class":"AGREEMENT_MESSAGES"},{"relations":["private.agreement_reviews","private.agreement_review_comments_v1"],"data_class":"AGREEMENT_REVIEWS"},{"relations":["public.ai_conversations","public.ai_messages","public.ai_structured_facts","public.ai_action_proposals","private.ai_task_reviews","private.worker_ai_sessions","private.worker_ai_turns","private.worker_ai_reviews","private.work_taxonomy_gemini_turn_hints_v1","private.classification_turn_hints","private.ai_task_review_pre_evaluations","private.ai_confirmed_pin_pending","private.ai_confirmed_pin_results"],"data_class":"AI_VOLATILE"},{"relations":["private.marketplace_audit_log","public.user_activity_events","private.account_blocks","private.safety_reports","private.retention_holds","private.retention_jobs","private.ai_test_accounts_v5","private.ai_test_reservations_v5","private.support_cases_v5","private.support_events_v5","private.support_decisions_v5","private.support_appeals_v5","private.support_evidence_v5","private.support_operator_grants_v5","private.support_operator_audit_v5","private.ai_test_usage_v5","private.account_lineage_v5","private.account_lineage_events_v5"],"data_class":"AUDIT_SECURITY_LOGS"},{"relations":["private.need_draft_save_commands","private.need_edit_commands","private.need_publish_commands","private.need_publication_decisions","private.response_submit_commands","private.response_withdraw_commands","private.response_revision_resolution_commands","private.selection_commands","private.remaining_search_close_commands","private.requester_identity_commands","private.preselection_qa_commands","private.ai_need_open_commands","private.ai_need_turn_commands","private.ai_task_review_commands","private.worker_ai_saves","private.account_block_commands","private.account_closure_requests","private.account_closure_commands","public.data_export_requests","private.data_export_artifacts","private.closure_executions_v5","private.closure_actions_v5","private.closure_start_commands_v5","private.qa_ai_commands","private.agreement_location_commands","private.support_commands_v5","private.support_grant_commands_v5","private.closure_redaction_certificate_v5","private.closure_redaction_steps_v5","private.closure_scope_sources_v5","private.work_taxonomy_admissions_v1","private.work_taxonomy_review_batches_v1","private.work_taxonomy_need_bindings_v1","private.work_taxonomy_worker_bindings_v1","private.response_decline_commands","private.retention_scan_cursors","private.retention_storage_actions"],"data_class":"COMMAND_LEDGERS"},{"relations":["public.account_legal_acceptance_events"],"data_class":"LEGAL_CONSENT"},{"relations":["private.owned_media_assets","private.agreement_media_snapshots_v5","private.media_evidence_refs_v5","private.media_evidence_gaps_v5","private.agreement_photo_uploads_v5","private.agreement_voice_uploads_v1","private.group_media_uploads_v5"],"data_class":"MEDIA_OBJECTS"},{"relations":["public.needs","public.need_requirement_details","private.need_revision_events","private.need_fact_registry","private.work_taxonomy_need_skills","private.work_taxonomy_need_snapshots"],"data_class":"NEED_PUBLIC"},{"relations":["public.need_sensitive","public.need_geography","public.access_grants","private.agreement_location_points","private.geo_privacy_20261121_preimage"],"data_class":"NEED_SENSITIVE"},{"relations":["public.notification_preferences","public.notification_deliveries","public.notification_push_devices","public.notification_push_attempts","public.opportunity_deliveries","public.dispatch_rounds","private.dispatch_schedule","private.support_read_markers_v5"],"data_class":"NOTIFICATION_DELIVERY"},{"relations":["private.preselection_qa_questions","private.preselection_qa_answer_versions","private.preselection_qa_materiality_decisions","private.preselection_qa_policy_decisions"],"data_class":"PRESELECTION_QA"},{"relations":["public.app_profiles","public.worker_match_preferences","private.worker_calendar_events","private.worker_calendar_serialization","private.work_taxonomy_related_acceptances","private.taxonomy_confirmed_worker_modes_v1","private.work_taxonomy_worker_capabilities","private.worker_execution_mode_choices","private.agreement_personal_periods","private.provider_capacity_declarations_v1"],"data_class":"PROFILE_DATA"},{"relations":["public.marketplace_responses","public.marketplace_response_versions","private.response_application_snapshots","public.need_selections"],"data_class":"RESPONSES_SELECTION"}]'::jsonb) v) THEN RAISE EXCEPTION 'NEED_RETENTION_FULL_DATASET_CATALOG_DRIFT';END IF;
END $pins$;
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'NEED_RETENTION_WRONG_TARGET';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'NEED_RETENTION_REQUIRES_UNBOUND_SOURCE';END IF;
END $target$;
DO $shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>797
 THEN RAISE EXCEPTION 'NEED_RETENTION_ROUTINE_SHAPE_MISMATCH';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>170
 THEN RAISE EXCEPTION 'NEED_RETENTION_RELATION_SHAPE_MISMATCH';END IF;
END $shape$;
SELECT jsonb_build_object('status','NEED_RETENTION_SOURCE_INSTALLED_NOT_ACTIVATED',
 'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),'retentionAiSourceReady',private.retention_ai_source_ready(),
 'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL
  AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL);
DO $integral_pins$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_location_turn_document(uuid,uuid,uuid)')
  AND md5(p.prosrc)='b6c73a1b905df8925ff476c26a163847'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ca4ae4095b5aa3d144a0fced003d6c3f'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='3ba7dc5844be00aae37bc3c78d75a6c3'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.ai_location_turn_document(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_need_turn_status(uuid,uuid,uuid)')
  AND md5(p.prosrc)='b3a76ce842a8e4f7812cdaf93f514550'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='f9fe62655de2748b1a103f6aef2803dd'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='94ab62337fc8f8c53aa706358bae7ed9'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.ai_need_turn_status(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_task_review_immutable()')
  AND md5(p.prosrc)='74be5b3155a3e0b3ae3f9ee6d4afca24'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='68ef233bada2d6f9b55084d81fc39959'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.ai_task_review_immutable()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.claim_need_retention_job(uuid)')
  AND md5(p.prosrc)='78a5408c4b89e0a766002cb4a0ab237c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='48c4219186357c0edeb5e2035803599d'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='33ac4cedaf477bad24053517d9a154e5'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.claim_need_retention_job(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.claim_retention_job(uuid)')
  AND md5(p.prosrc)='aa3252aaf050455a3c8cd58ccd3f604e'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='efd0f5d02faa4e350c6f25f9f3563be3'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='33ac4cedaf477bad24053517d9a154e5'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.claim_retention_job(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_binding_v5()')
  AND md5(p.prosrc)='4c0b3152eeb1a42441eb534554ab6355'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='36c7ad59ca022c85a9abee2f7e0d3aec') THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_binding_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_blockers_v5(uuid)')
  AND md5(p.prosrc)='57a95d1a1161cc533a2acb295b9f3b28'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c70a308100f8124d9c526233f55286c5'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='text[]'
  AND md5(pg_get_function_arguments(p.oid))='a63a5719f2c8fbae2466a888852d7aff'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_blockers_v5(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_binding_v5()')
  AND md5(p.prosrc)='d6d7e7f6f108fff45a4df5126949fa04'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='6c1b9fa576fcba9754f19be2ecdf0fb5') THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_binding_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_program_digest_v5()')
  AND md5(p.prosrc)='9a03299b43bf2631b75ed4b913c13040'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='635a910da862d8215c0911d141591cef'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_program_digest_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)')
  AND md5(p.prosrc)='532ad7a7f9e30ee39a6851742a459647'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='213f32e49dc4da04cd9188f25a8dfd5f'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_relations_v5()')
  AND md5(p.prosrc)='67cd5c875b8d444c11ea4190e672ed8e'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='6a68bcc885b2ecd68e3267f0d40bcec2'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text[]'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_relations_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_scope_v5(text)')
  AND md5(p.prosrc)='16ccc2ec3d705766eeb4e391a07e5632'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c12e222c1749fe5d5c576f0d6ebc8ab2'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d0584cba9f7db3ca0129712839ff7ab2'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_scope_v5(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_schema_digest_v5_139()')
  AND md5(p.prosrc)='988b9d3ab9c0dc7341cd30a391184e40'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='5165a1c4787401db76b0a5cc894731e0'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_schema_digest_v5_139()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_source_digest_v5()')
  AND md5(p.prosrc)='d1e37e318067cfda25d02299cd15ee11'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='b9c089059970c920d145e3e461055998'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_source_digest_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)')
  AND md5(p.prosrc)='9d3d5e9735be4c60ccd0a1fc6331e935'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='d36a1b821c0f0e10f2ce6df43d73d5a0'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_dataset_catalog()')
  AND md5(p.prosrc)='3d40433254bbfd348bd06037e0dd0e63'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='9a24f02beb264e4dec1e1e5aafe3e063'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_dataset_catalog()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_descriptor(uuid,uuid)')
  AND md5(p.prosrc)='9161d0d82dbec76acade05edbf581e65'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c8204bbca9f6206708b8f883ffac5ed7'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='0b5968971621bb558cf9638902965405'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_descriptor(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_lock(uuid,uuid,boolean)')
  AND md5(p.prosrc)='01fcd1415e5d629b4df7497a23a17bd5'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='6b458ec41e1fdfe827e6f8a9e5ae8042'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=2
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='public.data_export_requests'
  AND md5(pg_get_function_arguments(p.oid))='afd8165f02c10f48a9012d769a573258'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_lock(uuid,uuid,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_maintenance(integer)')
  AND md5(p.prosrc)='9404a5684e4470a3532f33a28f8dd89d'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='eee42f2dc56a7d965d786ab2a725f71f'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_maintenance(integer)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_part_document(private.data_export_artifacts)')
  AND md5(p.prosrc)='012d26bd1d03f885577d419c5ace6ee7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND p.prosecdef=true
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_part_document(private.data_export_artifacts)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_policy_binding()')
  AND md5(p.prosrc)='c7db43a70eb279ce95b09d75088f6d19'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='31cbd5894731a788c035acd73fd8b6c4'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_policy_binding()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_projection_sha_v5()')
  AND md5(p.prosrc)='b4c0e954204449333f77a2dbe7e1652c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='2c94b84a9d00dbc9a6d08c8cd47a8c21'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_projection_sha_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)')
  AND md5(p.prosrc)='708613dfd674fdab760bf7c114846963'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='9a0b1658ff7cfaf4103e868408da2cab'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='dde1336b0cee84a51b7bad410324a2b4'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.dispatch_match_fact_capture_v1()')
  AND md5(p.prosrc)='a4d1d6161889884cce166bf97562d129'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cb510aa3a08eb9092a1f1808ee3da195'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.dispatch_match_fact_capture_v1()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.edge_worker_tick_v5(timestamp with time zone)')
  AND md5(p.prosrc)='15a7feabb57209948ccf4e7bae39e988'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='81d02720e1f9d11f0a265f0f0eea4152'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='c699db0922e2afe451babe22eed336ac'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.edge_worker_tick_v5(timestamp with time zone)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.execute_need_retention_job(uuid,uuid)')
  AND md5(p.prosrc)='92ab63757eb3e8cc5ac4379c7ad0d169'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='b5e040c758a24a6d34e5781433be7468'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='99a69588c16da7abd5bed7ec0cf4762e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.execute_need_retention_job(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.execute_retention_job(uuid,uuid)')
  AND md5(p.prosrc)='92accf403d079d260e14e9da2d1bdaab'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cabcf398298c1f40695cbb1ba662207f'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='99a69588c16da7abd5bed7ec0cf4762e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.execute_retention_job(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_ai_fact_schema()')
  AND md5(p.prosrc)='5d8d1a2fb5bc8d5d7cdb93ce686ed49b'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='4be46b3157309c0b1a957a598e3825a8'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_ai_fact_schema()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_ai_fact_write()')
  AND md5(p.prosrc)='a12fe88a4e6e77821eaf87454dd24ab6'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='9b6e9fdb229acc7a447be106f8184774'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_ai_fact_write()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_media_evidence_asset_v5()')
  AND md5(p.prosrc)='7c49cee119533053c23b93451acef5ec'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='2acc8da71a0079fa8f73410cfc29076c'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_media_evidence_asset_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_need_edit_base_marker()')
  AND md5(p.prosrc)='7ac64bd041337bed63050ab1d685caf1'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='4cc8e2bc1c99850a48951e556dbab7cd'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_need_edit_base_marker()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_need_write()')
  AND md5(p.prosrc)='72c5895cf030c8ea6babc9186cff103d'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='86055642c532e0431999f37739abe228'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_need_write()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_profile_write()')
  AND md5(p.prosrc)='d41436f7de13299ea5997ffe255e20dd'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='d520a9ad8ec5da565d240bee8128e62c'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_profile_write()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_remaining_search_close_fields()')
  AND md5(p.prosrc)='cc1a446c74613fb4a4876356ca4260af'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c162a684bf0ac975dc382ea589b17fe7'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_remaining_search_close_fields()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_retention_ai_origin()')
  AND md5(p.prosrc)='da806150d17097506a9545731f95c4f3'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='af1d455a6d32e785182b40e811af2703'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_retention_ai_origin()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.media_refs_ready(uuid,text[])')
  AND md5(p.prosrc)='8ea1151e0da7f885daaa3f422fe618fa'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cae65e78fd1324f5a1de9ef71d67b52d'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='5adc96baee99fad5c6715abcee303469'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.media_refs_ready(uuid,text[])';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.media_write_task_refs(public.ai_conversations,text[])')
  AND md5(p.prosrc)='fc5cdbf6500529daa8e9d694360f2ec9'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ba055b838caec44fd1425cb7e05ca65a'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='void'
  AND md5(pg_get_function_arguments(p.oid))='219cefb669b06af07a9308ce0be8b06c'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.media_write_task_refs(public.ai_conversations,text[])';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.push_suppression(public.notification_deliveries)')
  AND md5(p.prosrc)='8404411a7c856627ece2c28f5b3cc350'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='a2b177bde20eecef405892a39e247f30') THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.push_suppression(public.notification_deliveries)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.reject_need_publication_decision_mutation()')
  AND md5(p.prosrc)='a458d349c76f6ca9cb463af86ea76362'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='9fb9e0fcf79f0b206425be84f824866a'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.reject_need_publication_decision_mutation()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_ai_source_ready()')
  AND md5(p.prosrc)='23a5b8292ccf21bf94245916c0ef79f6'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='19bd3ada0f736987ed45f52941414598'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_ai_source_ready()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_assert_media_path_available(text)')
  AND md5(p.prosrc)='5e3e9bb63a95ee3283811c7c2a208ad9'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='f4b9409b76b164364e9ced8c8a160c08'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='void'
  AND md5(pg_get_function_arguments(p.oid))='7561f8fca156acdd65afd7c1ebed227b'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_assert_media_path_available(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_execution_binding()')
  AND md5(p.prosrc)='cd27c9fb59ff6989f0d3484e3cb9889a'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='352948e5bdb4ebdce0a5dd6d38e3423a'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_execution_binding()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_maintenance(integer)')
  AND md5(p.prosrc)='86fc69889b9dda5a94964f9454acacc3'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='7d95e758537e91c0750f5d268b03ea10'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='eee42f2dc56a7d965d786ab2a725f71f'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_maintenance(integer)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_account_held(uuid)')
  AND md5(p.prosrc)='abf0ebf17b06805f983721eb4ce6db36'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='57c48e8f481988f5255be6936a2d012c'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='1fb7b376cc8564f7cf666de9c6880cfd'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_account_held(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)')
  AND md5(p.prosrc)='6955e2bde3548cbfdc38d6a3084fa0a4'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='828978f95571a2ba9e06e5872537f976'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='1300b55fa04534aedf39fb3dd4f5c739'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_binding()')
  AND md5(p.prosrc)='f176193b2af6ea5d470281e2f7e7dcaf'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='b8e6c91e074eb17ab7c3d2f705befc58'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_binding()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_candidate(uuid,timestamp with time zone)')
  AND md5(p.prosrc)='e90d81d0bc01ae4bca5d91a9fc2225aa'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='08c5422513b57029576e25a3d053a8d9'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='7126b6d3848362fd7491bb4fb9ad3ab5'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_candidate(uuid,timestamp with time zone)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_conversation_held(uuid,uuid)')
  AND md5(p.prosrc)='42eb08dff250505ab710aafe73603e6b'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ff1c2b0143f8721e14c5f675cb0eec9f'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='7001aac4b5b7ff59ec89eadcff110716'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_conversation_held(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_conversations(uuid)')
  AND md5(p.prosrc)='c34feec17874fa91e81584ccff46d063'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='263aac3dd28f0b1dd31718acf70889d1'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=true
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=1000
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='TABLE(id uuid, account_id uuid, exclusive boolean)'
  AND md5(pg_get_function_arguments(p.oid))='1f8e42b207c2f299d6eb8f4e9c0fb794'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_conversations(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_ids(jsonb,text)')
  AND md5(p.prosrc)='66344a735d7abb94d492e8f11e377d4e'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ecafe6f1bc44221165e62cf4f305e05e'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='uuid[]'
  AND md5(pg_get_function_arguments(p.oid))='60e17863b115ac9436c3c26c969b6252'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_ids(jsonb,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_media_exclusive(uuid,uuid)')
  AND md5(p.prosrc)='de204c03c7594eb54e34ce1b1685ad2d'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='f1179fdf467868948d7e000614e025e5'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='696b5041ce19f46855b3e8c5cec06718'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_media_exclusive(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)')
  AND md5(p.prosrc)='c5cf516bb59d36989502115e2e13c6ca'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='7748208aa7900127147d4a3f283cb75e'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='5004eace688d98a3d6ab3614aabb2801'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_patch(text,jsonb,text)')
  AND md5(p.prosrc)='b5b4c2995cc8ec5fd9b7e65641a6ce2f'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='94d8d890ffe3dac6b4e53fc716e70522'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d555d14798f7a694f69072092ddcebe0'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_patch(text,jsonb,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_relations()')
  AND md5(p.prosrc)='3ca9a21708c8bd0163ca0f6b70888bd8'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='9dab3beab27252aee96e4bb837205bcc'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text[]'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_relations()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_row_blocker(private.retention_jobs,text,jsonb)')
  AND md5(p.prosrc)='16f6fe27a03f00aebea36ce653ddea84'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ffa8e5a38ea98bbce4b3bbafffde1d7a'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d2b903325bbf83da2e04a34e1617d0bc'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_row_blocker(private.retention_jobs,text,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_scope(text)')
  AND md5(p.prosrc)='3d8d5665052cf0414ec3083b7c719a30'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='0f867145d84f4970ccc33b8fce6a3256'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d0584cba9f7db3ca0129712839ff7ab2'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_scope(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_scope_snapshot(uuid,jsonb)')
  AND md5(p.prosrc)='72e39fa61678e132e71def87a3f9337b'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c13db57cfce60a474b9c86f4989530c9'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='44e4d9a1a99e8ca81c86b911251a73f7'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_scope_snapshot(uuid,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_terminal_clock()')
  AND md5(p.prosrc)='7220a6811ab1b92deefb6067be801945'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='2132efaffcf7398dabc19a3433d46e79'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_terminal_clock()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)')
  AND md5(p.prosrc)='97cc377a485b4d4914651361615e7fe4'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c18dc5a9582c9de81439ccdc31969f29'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='9690575800005909b225cd74e801a611'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)')
  AND md5(p.prosrc)='1d7555aca99e1c270dc43f2fe27319a4'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c838a401f81fc247ff52e505db8bb347'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='06b8c897a815b343033b87df35365f98'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_path_retired(text)')
  AND md5(p.prosrc)='2c3788e450221f1ef0e3991840fda6f7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='60c211f190c506e5c28f64349bea4a23'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='7561f8fca156acdd65afd7c1ebed227b'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_storage_path_retired(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_write_fence()')
  AND md5(p.prosrc)='446870458b3e5d57204fa48ea35586ae'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='75cdeb99556bebdc59ee836204197d00'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_storage_write_fence()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.revoke_data_export_receipt(uuid,uuid)')
  AND md5(p.prosrc)='ce08864dcb43907ce9d5b11373f849e3'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='0b5968971621bb558cf9638902965405'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.revoke_data_export_receipt(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.set_updated_at()')
  AND md5(p.prosrc)='c122d230a666cff8702e0baa5febf1d5'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ae1c32ea04e51d1a1d251fdf1b4b9be7'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.set_updated_at()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.support_capture_media_v5(uuid,integer,jsonb)')
  AND md5(p.prosrc)='353be4be5e45addd7712ec81c7c5c361'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='278ea13aefb56baa5d8853196a2b680d'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='void'
  AND md5(pg_get_function_arguments(p.oid))='b4a259c559282b02e8c0291b7d5648ad'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.support_capture_media_v5(uuid,integer,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_ai_need_review_v2(uuid)')
  AND md5(p.prosrc)='b058b4902d40adb54fd9fb41de2956df'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='81fac455a9b7852502d3da6c3696f9c6'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_ai_need_review_v2(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_authorize_data_export_download(uuid,uuid)')
  AND md5(p.prosrc)='22825b5b7314449ce6f66e52baca1115'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='71105d7d888ed5a564bf78727d975234'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='ec3c0dd7549d066dbc8b6f6b72e25afe'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_authorize_data_export_download(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_account_closure_action_service(uuid,uuid)')
  AND md5(p.prosrc)='6eaede9bed7eea0ddfbbdb1962230c39'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='84370c79b93d7ee027f7c472f34c360f'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_account_closure_action_service(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_data_export(uuid,uuid)')
  AND md5(p.prosrc)='e756c199dc01ffd649d4dd9704acb926'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=2
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='1133b1c6fa61f3b0157fed409041fde3'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_data_export(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_data_export_cleanup(uuid,uuid)')
  AND md5(p.prosrc)='89b9b8d1565a30e5fb8ea287f8ddce3c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=2
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='1133b1c6fa61f3b0157fed409041fde3'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_data_export_cleanup(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_retention_storage_action_service()')
  AND md5(p.prosrc)='c97d0c342c4c5adc6a11286aeba48b13'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='814708b2e3df497bd370ebaf4562ffe8'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_retention_storage_action_service()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_data_export(uuid,uuid,bigint,text)')
  AND md5(p.prosrc)='6a4f9a17cc3cd31f14e412eed1263984'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='09a92b5a4e3f0c57172b2a46658612aa'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_data_export(uuid,uuid,bigint,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)')
  AND md5(p.prosrc)='90c59e434ce06d03399f2543053046e1'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='16cbece6f25b1d2595487a695d4eec2b'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)')
  AND md5(p.prosrc)='e65607989f98316f30c915fb015ee129'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='169f9a6e0ae062cc674f5d1760f3e45a'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='877e3cdcecf6c9ee779d671f971b0e2a'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_confirm_data_export_download(uuid,uuid)')
  AND md5(p.prosrc)='286253d57fbf131d423dfc8e713228d7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='e09eee28c47ff9e40f745649cdb088fe'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='87ce43e0d409985272e384828b6fa2e0'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_confirm_data_export_download(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)')
  AND md5(p.prosrc)='2b1b6b0e6176fb9863ca7c3968b22231'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='3ec4cac245c8d0fe3a18bf4d9ad3b4e1'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='5100c1fb216c503b4bd768aad5ae87d6'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_fail_data_export(uuid,uuid,text,boolean)')
  AND md5(p.prosrc)='63e33be6cd2953bfe04a6fe06cde5440'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='8aff37afab01d93ca28859cef8b22888'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_fail_data_export(uuid,uuid,text,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')
  AND md5(p.prosrc)='2c07dc528f68becd040445b63f03141e'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='194d023f037a357d1ef9d9ca9d3868db'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_ai_confirmed_pin_state(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_data_export_status()')
  AND md5(p.prosrc)='ecf0c54d28e3c3bc6b206e79acc923df'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='026205e5e77b85ab975845b9ae731736'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_data_export_status()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_need_location_review(uuid)')
  AND md5(p.prosrc)='93208acb6f6c0ebf0186d00ca9d9d083'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='6ddc5ab5ad76a1490703ceda0b01143f'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_need_location_review(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_retention_execution_status()')
  AND md5(p.prosrc)='31290f5119203f622c3580dafa5af13d'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='838bd678cb3c2987f167492328c42d57'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_retention_execution_status()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)')
  AND md5(p.prosrc)='beb50b98627e9d83ac5b17b8288b63d7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='811b63e3f8276b77122a8d87fefda45d') THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_read_task(uuid)')
  AND md5(p.prosrc)='56cbc025f52ba50c4d5b36ea455324af'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cd716bb317e9d73ed2dd1c64bcb83aea'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='1f8e42b207c2f299d6eb8f4e9c0fb794'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_read_task(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)')
  AND md5(p.prosrc)='1b21eff70e2e5d424a72a86e5deaadcf'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prosecdef=true
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)')
  AND md5(p.prosrc)='475e02206f2ae9d13593af9114fbdf7a'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='de34bbd9ae5c1599d4aa01472a45b6ea'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=5
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='b00df68017af4bf08878c3cc7968e674'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_renew_data_export_lease(uuid,uuid)')
  AND md5(p.prosrc)='60a2d5c82d38c4372a88f34467c41007'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='43d7975cc43dc69c310827d71f8f3899'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_renew_data_export_lease(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_request_data_export(text)')
  AND md5(p.prosrc)='1276797dea9502ea261e2dead96ba9ff'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='18b93809f994d2dce6a9e097af96d99d'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='4cb930d936fee50f2f88af3dd7923625'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_request_data_export(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_resolve_data_export_download(uuid,uuid,uuid)')
  AND md5(p.prosrc)='3a23c90cc15883cfd08ee5330f148174'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='a1c699a430de7e0fa196328d1f64a6e7'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_resolve_data_export_download(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)')
  AND md5(p.prosrc)='bf96a8529a12393d656b19a4e9637f60'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='ae93fedf73320248b661a2d2c8e6988c'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)')
  AND md5(p.prosrc)='1e7dc99ab6a175643c5862d89693c40b'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='811be5774e6ba0f7ee25f2c52ed9a184') THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('rls_private.retention_need_source_visible(uuid)')
  AND md5(p.prosrc)='4fa02c18c182d7de0db4bb490b98c0d3'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='b2c357f5d97972c21a8071a49b28226d'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='164e420fec0d61cbb8230897fa41eec7'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='rls_private.retention_need_source_visible(uuid)';END IF;
END $integral_pins$;
SET LOCAL check_function_bodies=on;
DO $integral_compile_final$ DECLARE f record;BEGIN
 FOR f IN SELECT pg_get_functiondef(to_regprocedure(s)) definition FROM unnest(ARRAY['private.ai_need_turn_status(uuid,uuid,uuid)','private.ai_task_review_immutable()','private.claim_need_retention_job(uuid)','private.claim_retention_job(uuid)','private.closure_erasure_program_digest_v5()','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','private.closure_redaction_relations_v5()','private.closure_redaction_scope_v5(text)','private.closure_source_digest_v5()','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.data_export_dataset_catalog()','private.data_export_maintenance(integer)','private.data_export_part_document(private.data_export_artifacts)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','private.dispatch_match_fact_capture_v1()','private.edge_worker_tick_v5(timestamp with time zone)','private.execute_need_retention_job(uuid,uuid)','private.execute_retention_job(uuid,uuid)','private.guard_ai_fact_schema()','private.guard_ai_fact_write()','private.guard_media_evidence_asset_v5()','private.guard_need_edit_base_marker()','private.guard_need_write()','private.guard_profile_write()','private.guard_remaining_search_close_fields()','private.guard_retention_ai_origin()','private.reject_need_publication_decision_mutation()','private.retention_ai_source_ready()','private.retention_assert_media_path_available(text)','private.retention_execution_binding()','private.retention_maintenance(integer)','private.retention_need_account_held(uuid)','private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)','private.retention_need_binding()','private.retention_need_candidate(uuid,timestamp with time zone)','private.retention_need_conversation_held(uuid,uuid)','private.retention_need_conversations(uuid)','private.retention_need_ids(jsonb,text)','private.retention_need_media_exclusive(uuid,uuid)','private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_need_patch(text,jsonb,text)','private.retention_need_relations()','private.retention_need_row_blocker(private.retention_jobs,text,jsonb)','private.retention_need_scope(text)','private.retention_need_scope_snapshot(uuid,jsonb)','private.retention_need_terminal_clock()','private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)','private.retention_storage_path_retired(text)','private.retention_storage_write_fence()','private.revoke_data_export_receipt(uuid,uuid)','private.set_updated_at()','private.support_capture_media_v5(uuid,integer,jsonb)','public.rpc_ai_need_review_v2(uuid)','public.rpc_claim_account_closure_action_service(uuid,uuid)','public.rpc_claim_data_export(uuid,uuid)','public.rpc_claim_data_export_cleanup(uuid,uuid)','public.rpc_claim_retention_storage_action_service()','public.rpc_complete_data_export(uuid,uuid,bigint,text)','public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)','public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)','public.rpc_fail_data_export(uuid,uuid,text,boolean)','public.rpc_get_ai_confirmed_pin_state(uuid)','public.rpc_get_need_location_review(uuid)','public.rpc_get_retention_execution_status()','public.rpc_read_task(uuid)','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)','public.rpc_renew_data_export_lease(uuid,uuid)','public.rpc_resolve_data_export_download(uuid,uuid,uuid)','public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)','rls_private.retention_need_source_visible(uuid)']::text[]) x(s) LOOP
  IF f.definition IS NULL THEN RAISE EXCEPTION 'INTEGRAL_COMPILE_SOURCE_MISSING';END IF;
  EXECUTE f.definition;
 END LOOP;
END $integral_compile_final$;
DO $environment$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR current_setting('server_version_num')::integer/10000<>17
  OR to_regclass('uskoci_lab.environment_marker') IS NULL
 THEN RAISE EXCEPTION 'SQL006_WRONG_LAB'; END IF;
 IF (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'SQL006_WRONG_LAB'; END IF;
END $environment$;
DO $integral_pins$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_location_turn_document(uuid,uuid,uuid)')
  AND md5(p.prosrc)='b6c73a1b905df8925ff476c26a163847'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ca4ae4095b5aa3d144a0fced003d6c3f'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='3ba7dc5844be00aae37bc3c78d75a6c3'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.ai_location_turn_document(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_need_turn_status(uuid,uuid,uuid)')
  AND md5(p.prosrc)='b3a76ce842a8e4f7812cdaf93f514550'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='f9fe62655de2748b1a103f6aef2803dd'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='94ab62337fc8f8c53aa706358bae7ed9'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.ai_need_turn_status(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_task_review_immutable()')
  AND md5(p.prosrc)='74be5b3155a3e0b3ae3f9ee6d4afca24'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='68ef233bada2d6f9b55084d81fc39959'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.ai_task_review_immutable()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.claim_need_retention_job(uuid)')
  AND md5(p.prosrc)='78a5408c4b89e0a766002cb4a0ab237c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='48c4219186357c0edeb5e2035803599d'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='33ac4cedaf477bad24053517d9a154e5'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.claim_need_retention_job(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.claim_retention_job(uuid)')
  AND md5(p.prosrc)='aa3252aaf050455a3c8cd58ccd3f604e'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='efd0f5d02faa4e350c6f25f9f3563be3'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='33ac4cedaf477bad24053517d9a154e5'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.claim_retention_job(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_binding_v5()')
  AND md5(p.prosrc)='4c0b3152eeb1a42441eb534554ab6355'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='36c7ad59ca022c85a9abee2f7e0d3aec') THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_binding_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_blockers_v5(uuid)')
  AND md5(p.prosrc)='57a95d1a1161cc533a2acb295b9f3b28'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c70a308100f8124d9c526233f55286c5'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='text[]'
  AND md5(pg_get_function_arguments(p.oid))='a63a5719f2c8fbae2466a888852d7aff'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_blockers_v5(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_binding_v5()')
  AND md5(p.prosrc)='d6d7e7f6f108fff45a4df5126949fa04'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='6c1b9fa576fcba9754f19be2ecdf0fb5') THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_binding_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_program_digest_v5()')
  AND md5(p.prosrc)='9a03299b43bf2631b75ed4b913c13040'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='635a910da862d8215c0911d141591cef'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_program_digest_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)')
  AND md5(p.prosrc)='532ad7a7f9e30ee39a6851742a459647'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='213f32e49dc4da04cd9188f25a8dfd5f'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_relations_v5()')
  AND md5(p.prosrc)='67cd5c875b8d444c11ea4190e672ed8e'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='6a68bcc885b2ecd68e3267f0d40bcec2'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text[]'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_relations_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_scope_v5(text)')
  AND md5(p.prosrc)='16ccc2ec3d705766eeb4e391a07e5632'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c12e222c1749fe5d5c576f0d6ebc8ab2'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d0584cba9f7db3ca0129712839ff7ab2'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_scope_v5(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_schema_digest_v5_139()')
  AND md5(p.prosrc)='988b9d3ab9c0dc7341cd30a391184e40'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='5165a1c4787401db76b0a5cc894731e0'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_schema_digest_v5_139()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_source_digest_v5()')
  AND md5(p.prosrc)='d1e37e318067cfda25d02299cd15ee11'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='b9c089059970c920d145e3e461055998'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_source_digest_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)')
  AND md5(p.prosrc)='9d3d5e9735be4c60ccd0a1fc6331e935'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='d36a1b821c0f0e10f2ce6df43d73d5a0'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_dataset_catalog()')
  AND md5(p.prosrc)='3d40433254bbfd348bd06037e0dd0e63'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='9a24f02beb264e4dec1e1e5aafe3e063'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_dataset_catalog()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_descriptor(uuid,uuid)')
  AND md5(p.prosrc)='9161d0d82dbec76acade05edbf581e65'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c8204bbca9f6206708b8f883ffac5ed7'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='0b5968971621bb558cf9638902965405'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_descriptor(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_lock(uuid,uuid,boolean)')
  AND md5(p.prosrc)='01fcd1415e5d629b4df7497a23a17bd5'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='6b458ec41e1fdfe827e6f8a9e5ae8042'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=2
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='public.data_export_requests'
  AND md5(pg_get_function_arguments(p.oid))='afd8165f02c10f48a9012d769a573258'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_lock(uuid,uuid,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_maintenance(integer)')
  AND md5(p.prosrc)='9404a5684e4470a3532f33a28f8dd89d'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='eee42f2dc56a7d965d786ab2a725f71f'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_maintenance(integer)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_part_document(private.data_export_artifacts)')
  AND md5(p.prosrc)='012d26bd1d03f885577d419c5ace6ee7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND p.prosecdef=true
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_part_document(private.data_export_artifacts)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_policy_binding()')
  AND md5(p.prosrc)='c7db43a70eb279ce95b09d75088f6d19'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='31cbd5894731a788c035acd73fd8b6c4'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_policy_binding()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_projection_sha_v5()')
  AND md5(p.prosrc)='b4c0e954204449333f77a2dbe7e1652c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='2c94b84a9d00dbc9a6d08c8cd47a8c21'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_projection_sha_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)')
  AND md5(p.prosrc)='708613dfd674fdab760bf7c114846963'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='9a0b1658ff7cfaf4103e868408da2cab'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='dde1336b0cee84a51b7bad410324a2b4'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.dispatch_match_fact_capture_v1()')
  AND md5(p.prosrc)='a4d1d6161889884cce166bf97562d129'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cb510aa3a08eb9092a1f1808ee3da195'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.dispatch_match_fact_capture_v1()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.edge_worker_tick_v5(timestamp with time zone)')
  AND md5(p.prosrc)='15a7feabb57209948ccf4e7bae39e988'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='81d02720e1f9d11f0a265f0f0eea4152'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='c699db0922e2afe451babe22eed336ac'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.edge_worker_tick_v5(timestamp with time zone)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.execute_need_retention_job(uuid,uuid)')
  AND md5(p.prosrc)='92ab63757eb3e8cc5ac4379c7ad0d169'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='b5e040c758a24a6d34e5781433be7468'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='99a69588c16da7abd5bed7ec0cf4762e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.execute_need_retention_job(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.execute_retention_job(uuid,uuid)')
  AND md5(p.prosrc)='92accf403d079d260e14e9da2d1bdaab'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cabcf398298c1f40695cbb1ba662207f'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='99a69588c16da7abd5bed7ec0cf4762e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.execute_retention_job(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_ai_fact_schema()')
  AND md5(p.prosrc)='5d8d1a2fb5bc8d5d7cdb93ce686ed49b'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='4be46b3157309c0b1a957a598e3825a8'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_ai_fact_schema()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_ai_fact_write()')
  AND md5(p.prosrc)='a12fe88a4e6e77821eaf87454dd24ab6'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='9b6e9fdb229acc7a447be106f8184774'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_ai_fact_write()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_media_evidence_asset_v5()')
  AND md5(p.prosrc)='7c49cee119533053c23b93451acef5ec'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='2acc8da71a0079fa8f73410cfc29076c'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_media_evidence_asset_v5()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_need_edit_base_marker()')
  AND md5(p.prosrc)='7ac64bd041337bed63050ab1d685caf1'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='4cc8e2bc1c99850a48951e556dbab7cd'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_need_edit_base_marker()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_need_write()')
  AND md5(p.prosrc)='72c5895cf030c8ea6babc9186cff103d'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='86055642c532e0431999f37739abe228'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_need_write()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_profile_write()')
  AND md5(p.prosrc)='d41436f7de13299ea5997ffe255e20dd'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='d520a9ad8ec5da565d240bee8128e62c'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_profile_write()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_remaining_search_close_fields()')
  AND md5(p.prosrc)='cc1a446c74613fb4a4876356ca4260af'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c162a684bf0ac975dc382ea589b17fe7'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_remaining_search_close_fields()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_retention_ai_origin()')
  AND md5(p.prosrc)='da806150d17097506a9545731f95c4f3'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='af1d455a6d32e785182b40e811af2703'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.guard_retention_ai_origin()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.media_refs_ready(uuid,text[])')
  AND md5(p.prosrc)='8ea1151e0da7f885daaa3f422fe618fa'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cae65e78fd1324f5a1de9ef71d67b52d'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='5adc96baee99fad5c6715abcee303469'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.media_refs_ready(uuid,text[])';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.media_write_task_refs(public.ai_conversations,text[])')
  AND md5(p.prosrc)='fc5cdbf6500529daa8e9d694360f2ec9'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ba055b838caec44fd1425cb7e05ca65a'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='void'
  AND md5(pg_get_function_arguments(p.oid))='219cefb669b06af07a9308ce0be8b06c'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.media_write_task_refs(public.ai_conversations,text[])';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.push_suppression(public.notification_deliveries)')
  AND md5(p.prosrc)='8404411a7c856627ece2c28f5b3cc350'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='a2b177bde20eecef405892a39e247f30') THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.push_suppression(public.notification_deliveries)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.reject_need_publication_decision_mutation()')
  AND md5(p.prosrc)='a458d349c76f6ca9cb463af86ea76362'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='9fb9e0fcf79f0b206425be84f824866a'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.reject_need_publication_decision_mutation()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_ai_source_ready()')
  AND md5(p.prosrc)='23a5b8292ccf21bf94245916c0ef79f6'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='19bd3ada0f736987ed45f52941414598'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_ai_source_ready()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_assert_media_path_available(text)')
  AND md5(p.prosrc)='5e3e9bb63a95ee3283811c7c2a208ad9'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='f4b9409b76b164364e9ced8c8a160c08'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='void'
  AND md5(pg_get_function_arguments(p.oid))='7561f8fca156acdd65afd7c1ebed227b'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_assert_media_path_available(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_execution_binding()')
  AND md5(p.prosrc)='cd27c9fb59ff6989f0d3484e3cb9889a'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='352948e5bdb4ebdce0a5dd6d38e3423a'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_execution_binding()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_maintenance(integer)')
  AND md5(p.prosrc)='86fc69889b9dda5a94964f9454acacc3'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='7d95e758537e91c0750f5d268b03ea10'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='eee42f2dc56a7d965d786ab2a725f71f'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_maintenance(integer)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_account_held(uuid)')
  AND md5(p.prosrc)='abf0ebf17b06805f983721eb4ce6db36'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='57c48e8f481988f5255be6936a2d012c'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='1fb7b376cc8564f7cf666de9c6880cfd'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_account_held(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)')
  AND md5(p.prosrc)='6955e2bde3548cbfdc38d6a3084fa0a4'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='828978f95571a2ba9e06e5872537f976'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='1300b55fa04534aedf39fb3dd4f5c739'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_binding()')
  AND md5(p.prosrc)='f176193b2af6ea5d470281e2f7e7dcaf'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='b8e6c91e074eb17ab7c3d2f705befc58'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_binding()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_candidate(uuid,timestamp with time zone)')
  AND md5(p.prosrc)='e90d81d0bc01ae4bca5d91a9fc2225aa'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='08c5422513b57029576e25a3d053a8d9'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='7126b6d3848362fd7491bb4fb9ad3ab5'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_candidate(uuid,timestamp with time zone)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_conversation_held(uuid,uuid)')
  AND md5(p.prosrc)='42eb08dff250505ab710aafe73603e6b'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ff1c2b0143f8721e14c5f675cb0eec9f'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='7001aac4b5b7ff59ec89eadcff110716'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_conversation_held(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_conversations(uuid)')
  AND md5(p.prosrc)='c34feec17874fa91e81584ccff46d063'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='263aac3dd28f0b1dd31718acf70889d1'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=true
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=1000
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='TABLE(id uuid, account_id uuid, exclusive boolean)'
  AND md5(pg_get_function_arguments(p.oid))='1f8e42b207c2f299d6eb8f4e9c0fb794'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_conversations(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_ids(jsonb,text)')
  AND md5(p.prosrc)='66344a735d7abb94d492e8f11e377d4e'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ecafe6f1bc44221165e62cf4f305e05e'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='uuid[]'
  AND md5(pg_get_function_arguments(p.oid))='60e17863b115ac9436c3c26c969b6252'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_ids(jsonb,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_media_exclusive(uuid,uuid)')
  AND md5(p.prosrc)='de204c03c7594eb54e34ce1b1685ad2d'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='f1179fdf467868948d7e000614e025e5'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='696b5041ce19f46855b3e8c5cec06718'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_media_exclusive(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)')
  AND md5(p.prosrc)='c5cf516bb59d36989502115e2e13c6ca'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='7748208aa7900127147d4a3f283cb75e'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='5004eace688d98a3d6ab3614aabb2801'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_patch(text,jsonb,text)')
  AND md5(p.prosrc)='b5b4c2995cc8ec5fd9b7e65641a6ce2f'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='94d8d890ffe3dac6b4e53fc716e70522'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d555d14798f7a694f69072092ddcebe0'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_patch(text,jsonb,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_relations()')
  AND md5(p.prosrc)='3ca9a21708c8bd0163ca0f6b70888bd8'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='9dab3beab27252aee96e4bb837205bcc'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='text[]'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_relations()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_row_blocker(private.retention_jobs,text,jsonb)')
  AND md5(p.prosrc)='16f6fe27a03f00aebea36ce653ddea84'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ffa8e5a38ea98bbce4b3bbafffde1d7a'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d2b903325bbf83da2e04a34e1617d0bc'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_row_blocker(private.retention_jobs,text,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_scope(text)')
  AND md5(p.prosrc)='3d8d5665052cf0414ec3083b7c719a30'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='0f867145d84f4970ccc33b8fce6a3256'
  AND p.prokind='f'
  AND p.provolatile='i'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='text'
  AND md5(pg_get_function_arguments(p.oid))='d0584cba9f7db3ca0129712839ff7ab2'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_scope(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_scope_snapshot(uuid,jsonb)')
  AND md5(p.prosrc)='72e39fa61678e132e71def87a3f9337b'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c13db57cfce60a474b9c86f4989530c9'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=1
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='44e4d9a1a99e8ca81c86b911251a73f7'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_scope_snapshot(uuid,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_need_terminal_clock()')
  AND md5(p.prosrc)='7220a6811ab1b92deefb6067be801945'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='2132efaffcf7398dabc19a3433d46e79'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_need_terminal_clock()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)')
  AND md5(p.prosrc)='97cc377a485b4d4914651361615e7fe4'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c18dc5a9582c9de81439ccdc31969f29'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='9690575800005909b225cd74e801a611'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)')
  AND md5(p.prosrc)='1d7555aca99e1c270dc43f2fe27319a4'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='c838a401f81fc247ff52e505db8bb347'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='06b8c897a815b343033b87df35365f98'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_path_retired(text)')
  AND md5(p.prosrc)='2c3788e450221f1ef0e3991840fda6f7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='60c211f190c506e5c28f64349bea4a23'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='7561f8fca156acdd65afd7c1ebed227b'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_storage_path_retired(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_storage_write_fence()')
  AND md5(p.prosrc)='446870458b3e5d57204fa48ea35586ae'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='75cdeb99556bebdc59ee836204197d00'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.retention_storage_write_fence()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.revoke_data_export_receipt(uuid,uuid)')
  AND md5(p.prosrc)='ce08864dcb43907ce9d5b11373f849e3'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='0b5968971621bb558cf9638902965405'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.revoke_data_export_receipt(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.set_updated_at()')
  AND md5(p.prosrc)='c122d230a666cff8702e0baa5febf1d5'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='ae1c32ea04e51d1a1d251fdf1b4b9be7'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='trigger'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.set_updated_at()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.support_capture_media_v5(uuid,integer,jsonb)')
  AND md5(p.prosrc)='353be4be5e45addd7712ec81c7c5c361'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='278ea13aefb56baa5d8853196a2b680d'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='void'
  AND md5(pg_get_function_arguments(p.oid))='b4a259c559282b02e8c0291b7d5648ad'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='private.support_capture_media_v5(uuid,integer,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_ai_need_review_v2(uuid)')
  AND md5(p.prosrc)='b058b4902d40adb54fd9fb41de2956df'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='81fac455a9b7852502d3da6c3696f9c6'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_ai_need_review_v2(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_authorize_data_export_download(uuid,uuid)')
  AND md5(p.prosrc)='22825b5b7314449ce6f66e52baca1115'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='71105d7d888ed5a564bf78727d975234'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='ec3c0dd7549d066dbc8b6f6b72e25afe'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_authorize_data_export_download(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_account_closure_action_service(uuid,uuid)')
  AND md5(p.prosrc)='6eaede9bed7eea0ddfbbdb1962230c39'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='84370c79b93d7ee027f7c472f34c360f'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_account_closure_action_service(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_data_export(uuid,uuid)')
  AND md5(p.prosrc)='e756c199dc01ffd649d4dd9704acb926'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=2
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='1133b1c6fa61f3b0157fed409041fde3'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_data_export(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_data_export_cleanup(uuid,uuid)')
  AND md5(p.prosrc)='89b9b8d1565a30e5fb8ea287f8ddce3c'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=2
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='1133b1c6fa61f3b0157fed409041fde3'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_data_export_cleanup(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_claim_retention_storage_action_service()')
  AND md5(p.prosrc)='c97d0c342c4c5adc6a11286aeba48b13'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='814708b2e3df497bd370ebaf4562ffe8'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_claim_retention_storage_action_service()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_data_export(uuid,uuid,bigint,text)')
  AND md5(p.prosrc)='6a4f9a17cc3cd31f14e412eed1263984'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='09a92b5a4e3f0c57172b2a46658612aa'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_data_export(uuid,uuid,bigint,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)')
  AND md5(p.prosrc)='90c59e434ce06d03399f2543053046e1'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='16cbece6f25b1d2595487a695d4eec2b'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)')
  AND md5(p.prosrc)='e65607989f98316f30c915fb015ee129'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='169f9a6e0ae062cc674f5d1760f3e45a'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='877e3cdcecf6c9ee779d671f971b0e2a'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_confirm_data_export_download(uuid,uuid)')
  AND md5(p.prosrc)='286253d57fbf131d423dfc8e713228d7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='e09eee28c47ff9e40f745649cdb088fe'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='87ce43e0d409985272e384828b6fa2e0'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_confirm_data_export_download(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)')
  AND md5(p.prosrc)='2b1b6b0e6176fb9863ca7c3968b22231'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='3ec4cac245c8d0fe3a18bf4d9ad3b4e1'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='5100c1fb216c503b4bd768aad5ae87d6'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_fail_data_export(uuid,uuid,text,boolean)')
  AND md5(p.prosrc)='63e33be6cd2953bfe04a6fe06cde5440'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='8aff37afab01d93ca28859cef8b22888'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_fail_data_export(uuid,uuid,text,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')
  AND md5(p.prosrc)='2c07dc528f68becd040445b63f03141e'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='194d023f037a357d1ef9d9ca9d3868db'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_ai_confirmed_pin_state(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_data_export_status()')
  AND md5(p.prosrc)='ecf0c54d28e3c3bc6b206e79acc923df'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='026205e5e77b85ab975845b9ae731736'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_data_export_status()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_need_location_review(uuid)')
  AND md5(p.prosrc)='93208acb6f6c0ebf0186d00ca9d9d083'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='6ddc5ab5ad76a1490703ceda0b01143f'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='21a169ea62c9e08c8943acf079463408'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_need_location_review(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_retention_execution_status()')
  AND md5(p.prosrc)='31290f5119203f622c3580dafa5af13d'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='838bd678cb3c2987f167492328c42d57'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_get_retention_execution_status()';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)')
  AND md5(p.prosrc)='beb50b98627e9d83ac5b17b8288b63d7'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='811b63e3f8276b77122a8d87fefda45d') THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_read_task(uuid)')
  AND md5(p.prosrc)='56cbc025f52ba50c4d5b36ea455324af'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='cd716bb317e9d73ed2dd1c64bcb83aea'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=false
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='1f8e42b207c2f299d6eb8f4e9c0fb794'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_read_task(uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)')
  AND md5(p.prosrc)='1b21eff70e2e5d424a72a86e5deaadcf'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prosecdef=true
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)')
  AND md5(p.prosrc)='475e02206f2ae9d13593af9114fbdf7a'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='de34bbd9ae5c1599d4aa01472a45b6ea'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=5
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='b00df68017af4bf08878c3cc7968e674'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_renew_data_export_lease(uuid,uuid)')
  AND md5(p.prosrc)='60a2d5c82d38c4372a88f34467c41007'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='43d7975cc43dc69c310827d71f8f3899'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_renew_data_export_lease(uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_request_data_export(text)')
  AND md5(p.prosrc)='1276797dea9502ea261e2dead96ba9ff'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='18b93809f994d2dce6a9e097af96d99d'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='4cb930d936fee50f2f88af3dd7923625'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_request_data_export(text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_resolve_data_export_download(uuid,uuid,uuid)')
  AND md5(p.prosrc)='3a23c90cc15883cfd08ee5330f148174'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='a1c699a430de7e0fa196328d1f64a6e7'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_resolve_data_export_download(uuid,uuid,uuid)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)')
  AND md5(p.prosrc)='bf96a8529a12393d656b19a4e9637f60'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND p.prokind='f'
  AND p.provolatile='v'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql'
  AND pg_get_function_result(p.oid)='jsonb'
  AND md5(pg_get_function_arguments(p.oid))='ae93fedf73320248b661a2d2c8e6988c'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)')
  AND md5(p.prosrc)='1e7dc99ab6a175643c5862d89693c40b'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='811be5774e6ba0f7ee25f2c52ed9a184') THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('rls_private.retention_need_source_visible(uuid)')
  AND md5(p.prosrc)='4fa02c18c182d7de0db4bb490b98c0d3'
  AND pg_get_userbyid(p.proowner)='postgres'
  AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
  AND md5(pg_get_functiondef(p.oid))='b2c357f5d97972c21a8071a49b28226d'
  AND p.prokind='f'
  AND p.provolatile='s'
  AND p.proparallel='u'
  AND p.proisstrict=false
  AND p.proretset=false
  AND p.proleakproof=false
  AND p.prosecdef=true
  AND p.procost=100
  AND p.prorows=0
  AND p.pronargdefaults=0
  AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql'
  AND pg_get_function_result(p.oid)='boolean'
  AND md5(pg_get_function_arguments(p.oid))='164e420fec0d61cbb8230897fa41eec7'
  AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND p.prosupport=0) THEN RAISE EXCEPTION 'INTEGRAL_POSTIMAGE_SOURCE_DRIFT' USING DETAIL='rls_private.retention_need_source_visible(uuid)';END IF;
END $integral_pins$;
DO $integral_shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>797
 THEN RAISE EXCEPTION 'INTEGRAL_ROUTINE_SHAPE_DRIFT';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>170
 THEN RAISE EXCEPTION 'INTEGRAL_RELATION_SHAPE_DRIFT';END IF;
 IF current_setting('check_function_bodies')<>'on' THEN RAISE EXCEPTION 'INTEGRAL_FUNCTION_BODY_CHECKS_REQUIRED';END IF;
END $integral_shape$;
DO $integral_retired$ BEGIN
 IF to_regprocedure('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_RETIRED_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_RETIRED_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_RETIRED_ROUTINE_PRESENT';END IF;
 IF to_regprocedure('public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)') IS NOT NULL THEN RAISE EXCEPTION 'INTEGRAL_RETIRED_ROUTINE_PRESENT';END IF;
END $integral_retired$;
DO $integral_bucket$ BEGIN IF NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='data-export-artifacts' AND name=id AND NOT public AND file_size_limit=8388608 AND allowed_mime_types=ARRAY['application/octet-stream']) THEN RAISE EXCEPTION 'INTEGRAL_EXPORT_BUCKET_POSTIMAGE_DRIFT';END IF;END $integral_bucket$;
SELECT jsonb_build_object('phase','FINAL_797','expectedRoutineCount',797,'expectedRelationCount',170,'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),'retentionAiSourceReady',private.retention_ai_source_ready(),'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL,'checkFunctionBodies',current_setting('check_function_bodies'));
COMMIT;
