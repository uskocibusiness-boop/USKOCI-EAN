BEGIN;
SET LOCAL search_path=pg_catalog;SET LOCAL lock_timeout='15s';SET LOCAL statement_timeout='30s';
DO $context$ BEGIN
 PERFORM set_config('application_name','uskoci_o10_executor_a',true);
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key('00000000-0000-4000-8000-00000000d101'));
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:retention:00000000-0000-4000-8000-00000000d101',0));
END $context$;
CREATE TEMP TABLE o10_race_job ON COMMIT DROP AS SELECT id,attempt_id FROM private.retention_jobs WHERE need_id='00000000-0000-4000-8000-00000000d150';
GRANT SELECT ON pg_temp.o10_race_job TO service_role;
SET LOCAL ROLE service_role;
SELECT jsonb_build_object('session','a','backendPid',pg_backend_pid(),'result',public.rpc_execute_retention_job(id,attempt_id)) FROM pg_temp.o10_race_job;
DO $overlap$ BEGIN PERFORM pg_sleep(6);END $overlap$;
RESET ROLE;
COMMIT;
