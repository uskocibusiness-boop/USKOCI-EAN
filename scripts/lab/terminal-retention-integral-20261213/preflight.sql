BEGIN READ ONLY;
SET LOCAL search_path=pg_catalog;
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
SELECT jsonb_build_object('phase','PREFLIGHT_773_READ_ONLY','expectedRoutineCount',773,'expectedRelationCount',169,'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),'retentionAiSourceReady',private.retention_ai_source_ready(),'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL,'checkFunctionBodies',current_setting('check_function_bodies'));
ROLLBACK;
