-- SOURCE ONLY: retire orphaned weekly-window/time-admission helpers after the Worker
-- time-tier and availability RPC cutovers. No tables or business data change.
-- Restore these helpers before any rollback to the historical weekly matcher.
DO $source_only$ BEGIN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_RETIREMENT_SOURCE_ONLY'; END $source_only$;
BEGIN;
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
COMMIT;
