-- SOURCE ONLY: remove the retired weekly-availability read, dead writer and
-- their private document after the integrated Worker V2 cutover. The active
-- Worker source/initial functions no longer call the document. No table or
-- test business data is touched. The final R10 package must admit this step.
DO $source_only$ BEGIN RAISE EXCEPTION 'WORKER_AVAILABILITY_RPC_RETIREMENT_SOURCE_ONLY'; END $source_only$;
BEGIN;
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
COMMIT;
