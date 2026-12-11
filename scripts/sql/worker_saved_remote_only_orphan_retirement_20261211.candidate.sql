-- SOURCE ONLY: the saved V1 remote-only classifier has no caller in the captured
-- current-schema SQL, active client/Edge, or recorded Cron command. The function
-- is executable only by postgres. Coordinate with the final R10 schema digest.
DO $source_only$ BEGIN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_RETIREMENT_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ DECLARE v_cron boolean; BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_OWNER_REQUIRED'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('private.worker_saved_remote_only_v1(uuid)')))
      IS DISTINCT FROM '0f273cb6745398934896618f73497931'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_saved_remote_only_v1(uuid)'))
      IS DISTINCT FROM '{postgres=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_saved_remote_only_v1(uuid)'))
      IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_PREIMAGE_MISMATCH'; END IF;
 IF EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname NOT IN ('pg_catalog','information_schema') AND p.prokind IN ('f','p')
     AND p.oid <> 'private.worker_saved_remote_only_v1(uuid)'::regprocedure
     AND p.prosrc ~* 'worker_saved_remote_only_v1')
 THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_CALLER_PRESENT'; END IF;
 IF to_regclass('cron.job') IS NOT NULL THEN
  EXECUTE 'SELECT EXISTS (SELECT 1 FROM cron.job WHERE command ~* ''worker_saved_remote_only_v1'')' INTO v_cron;
  IF v_cron THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_CRON_CALLER'; END IF;
 END IF;
END $preflight$;

DROP FUNCTION private.worker_saved_remote_only_v1(uuid) RESTRICT;

DO $postflight$ BEGIN
 IF to_regprocedure('private.worker_saved_remote_only_v1(uuid)') IS NOT NULL
 THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_REMAINS'; END IF;
END $postflight$;
COMMIT;
