BEGIN READ ONLY;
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
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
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
DO $integral_ledger_post$ BEGIN IF (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name='terminal_task_retention_integral_20261213')<>1 THEN RAISE EXCEPTION 'INTEGRAL_ONE_MIGRATION_LEDGER_REQUIRED';END IF;END $integral_ledger_post$;
SELECT jsonb_build_object('phase','FINAL_797_READ_ONLY','expectedRoutineCount',797,'expectedRelationCount',170,'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),'retentionAiSourceReady',private.retention_ai_source_ready(),'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL,'checkFunctionBodies',current_setting('check_function_bodies'));
SELECT jsonb_build_object('status','INTEGRAL_SUBSUMED_OBJECTS_AND_LEDGER_VERIFIED','migrationName','terminal_task_retention_integral_20261213','ledger',(SELECT jsonb_build_object('version',version,'name',name) FROM supabase_migrations.schema_migrations WHERE name='terminal_task_retention_integral_20261213'),'subsumedPackages',jsonb_build_array('SQL006','WI70','O10'),'separateHistoricalLedgerRowsRequired',false);
ROLLBACK;
