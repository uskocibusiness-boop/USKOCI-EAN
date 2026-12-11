-- Exact LAB-only composition. Source candidates remain intentionally fenced.

DO $pre$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
                 WHERE project_ref='fvyqqudqvizjrxaflhex')
    OR (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
        WHERE n.nspname IN ('public','private') AND p.prokind IN ('f','p')) <> 762
    OR private.closure_source_digest_v5() IS DISTINCT FROM 'd01e9d45ddd50a4a121c2a893983ef8d849c0c25ac7f30786ae6336774d14384'
    OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '92d636202d67022442b68b73addff21b6a075f4984489814a1ce9bb95b5f5add'
    OR private.closure_schema_digest_v5_139() IS DISTINCT FROM 'a2c8a02d236d44e578f39b4b76343de32445f2e167f725e4272817e58e11310a'
  THEN RAISE EXCEPTION 'LAB_WORKER_AVAILABILITY_PRE'; END IF;
END $pre$;
-- SOURCE ONLY: remove the retired weekly-availability read, dead writer and
-- their private document after the integrated Worker V2 cutover. The active
-- Worker source/initial functions no longer call the document. No table or
-- test business data is touched. The final R10 package must admit this step.
DO $preflight$ DECLARE v_cron boolean; BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_OWNER_REQUIRED'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('private.worker_ai_source(uuid)'))) IS DISTINCT FROM 'fd9b2f0e982016647251848740ba6b86'
  OR md5(pg_get_functiondef(to_regprocedure('private.worker_ai_initial(uuid)'))) IS DISTINCT FROM '70dc67f07c511a5f6a50395424ff8fbf'
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_V2_PREREQUISITE_MISSING'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_R10_GATES_OPEN'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('public.rpc_get_worker_availability()'))) IS DISTINCT FROM 'f81ec2c27fe5468885ad99ee7d01e313'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_worker_availability()'))
    IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_worker_availability()'))
    IS DISTINCT FROM 'postgres'
  OR md5(pg_get_functiondef(to_regprocedure('public.rpc_save_worker_availability(text,jsonb)'))) IS DISTINCT FROM 'e86abfee414e3ef314a5d68574b76067'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_save_worker_availability(text,jsonb)'))
    IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_save_worker_availability(text,jsonb)'))
    IS DISTINCT FROM 'postgres'
  OR md5(pg_get_functiondef(to_regprocedure('private.worker_availability_document(uuid)'))) IS DISTINCT FROM 'c9aa32104844874a5552a32661faf27c'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_availability_document(uuid)'))
    IS DISTINCT FROM '{postgres=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_availability_document(uuid)'))
    IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_PREIMAGE_MISMATCH'; END IF;
 IF to_regclass('cron.job') IS NOT NULL THEN
  EXECUTE 'SELECT EXISTS (SELECT 1 FROM cron.job WHERE command ~* ''(rpc_(get|save)_worker_availability|worker_availability_document)'')' INTO v_cron;
  IF v_cron THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_CRON_CALLER'; END IF;
 END IF;
END $preflight$;

DROP FUNCTION public.rpc_get_worker_availability() RESTRICT;
DROP FUNCTION public.rpc_save_worker_availability(text,jsonb) RESTRICT;
DROP FUNCTION private.worker_availability_document(uuid) RESTRICT;

DO $postflight$ BEGIN
 IF to_regprocedure('public.rpc_get_worker_availability()') IS NOT NULL
  OR to_regprocedure('public.rpc_save_worker_availability(text,jsonb)') IS NOT NULL
  OR to_regprocedure('private.worker_availability_document(uuid)') IS NOT NULL
  OR EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname IN ('public','private') AND p.prokind IN ('f','p')
      AND p.prosrc ~* '(rpc_(get|save)_worker_availability|worker_availability_document)')
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_CALLER_REMAINS'; END IF;
END $postflight$;

-- SOURCE ONLY: retire orphaned weekly-window/time-admission helpers after the Worker
-- time-tier and availability RPC cutovers. No tables or business data change.
-- Restore these helpers before any rollback to the historical weekly matcher.
DO $preflight$ DECLARE v_cron boolean; BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_OWNER_REQUIRED'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('private.worker_need_time_tier_v1(uuid,uuid)')))
      IS DISTINCT FROM '7100e0d2c47d1472331de7de4d9b6126'
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_NEW_TIME_TIER_REQUIRED'; END IF;
 IF to_regprocedure('private.worker_availability_document(uuid)') IS NOT NULL
  OR to_regprocedure('public.rpc_get_worker_availability()') IS NOT NULL
  OR to_regprocedure('public.rpc_save_worker_availability(text,jsonb)') IS NOT NULL
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_RPC_CUTOVER_REQUIRED'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_R10_GATES_OPEN'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)')))
      IS DISTINCT FROM 'fc3a38b1737a359bdcb90af1c4c27e71'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)'))
      IS DISTINCT FROM '{postgres=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)'))
      IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_PREIMAGE_MISMATCH'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('private.worker_dispatch_time_admitted(uuid,uuid)')))
      IS DISTINCT FROM '6159b02ac0280b9a89c3433ad2c5596c'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_dispatch_time_admitted(uuid,uuid)'))
      IS DISTINCT FROM '{postgres=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_dispatch_time_admitted(uuid,uuid)'))
      IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_TIME_WRAPPER_PREIMAGE_MISMATCH'; END IF;
 IF to_regclass('cron.job') IS NOT NULL THEN
  EXECUTE 'SELECT EXISTS (SELECT 1 FROM cron.job WHERE command ~* ''(availability_is_future|worker_dispatch_time_admitted)'')' INTO v_cron;
  IF v_cron THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_CRON_CALLER'; END IF;
 END IF;
END $preflight$;

DROP FUNCTION private.worker_dispatch_time_admitted(uuid,uuid) RESTRICT;
DROP FUNCTION private.availability_is_future(text,timestamptz,timestamptz,timestamptz) RESTRICT;

DO $postflight$ BEGIN
 IF to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)') IS NOT NULL
  OR to_regprocedure('private.worker_dispatch_time_admitted(uuid,uuid)') IS NOT NULL
  OR EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname NOT IN ('pg_catalog','information_schema') AND p.prokind IN ('f','p')
      AND p.prosrc ~* '(availability_is_future|worker_dispatch_time_admitted)')
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_CALLER_REMAINS'; END IF;
END $postflight$;

DO $post$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
                 WHERE project_ref='fvyqqudqvizjrxaflhex')
    OR (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
        WHERE n.nspname IN ('public','private') AND p.prokind IN ('f','p')) <> 757
    OR private.closure_source_digest_v5() IS DISTINCT FROM 'd01e9d45ddd50a4a121c2a893983ef8d849c0c25ac7f30786ae6336774d14384'
    OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '92d636202d67022442b68b73addff21b6a075f4984489814a1ce9bb95b5f5add'
    OR private.closure_schema_digest_v5_139() IS DISTINCT FROM 'a2c8a02d236d44e578f39b4b76343de32445f2e167f725e4272817e58e11310a'
  THEN RAISE EXCEPTION 'LAB_WORKER_AVAILABILITY_POST'; END IF;
END $post$;

DO $absence$ BEGIN
 IF to_regprocedure('public.rpc_get_worker_availability()') IS NOT NULL
 OR to_regprocedure('public.rpc_save_worker_availability(text,jsonb)') IS NOT NULL
 OR to_regprocedure('private.worker_availability_document(uuid)') IS NOT NULL
 OR to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)') IS NOT NULL
 OR to_regprocedure('private.worker_dispatch_time_admitted(uuid,uuid)') IS NOT NULL
 THEN RAISE EXCEPTION 'LAB_WORKER_AVAILABILITY_NOT_RETIRED'; END IF;
END $absence$;
