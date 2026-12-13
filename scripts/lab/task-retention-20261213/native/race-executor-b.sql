BEGIN;
SET LOCAL search_path=pg_catalog;SET LOCAL lock_timeout='15s';SET LOCAL statement_timeout='30s';
DO $context$ DECLARE deadline timestamptz:=clock_timestamp()+interval '20 seconds';BEGIN
 PERFORM set_config('application_name','uskoci_o10_executor_b',true);
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 WHILE NOT EXISTS(SELECT 1 FROM pg_stat_activity WHERE application_name='uskoci_o10_executor_a' AND wait_event='PgSleep' AND backend_xid IS NOT NULL) LOOP
  IF clock_timestamp()>deadline THEN RAISE EXCEPTION 'O10_NATIVE_DRUGA_SESIJA_NIJE_VIDELA_PRVU';END IF;
  PERFORM pg_stat_clear_snapshot();
  PERFORM pg_sleep(0.05);
 END LOOP;
END $context$;
CREATE TEMP TABLE o10_race_job ON COMMIT DROP AS SELECT id,attempt_id FROM private.retention_jobs WHERE need_id='00000000-0000-4000-8000-00000000d150';
CREATE TEMP TABLE o10_race_observation(value jsonb) ON COMMIT DROP;
GRANT SELECT ON pg_temp.o10_race_job TO service_role;
GRANT INSERT ON pg_temp.o10_race_observation TO service_role;
SET LOCAL ROLE service_role;
DO $execute$ DECLARE began timestamptz:=clock_timestamp();r jsonb;j record;BEGIN
 SELECT * INTO STRICT j FROM pg_temp.o10_race_job;
 r:=public.rpc_execute_retention_job(j.id,j.attempt_id);
 INSERT INTO pg_temp.o10_race_observation VALUES(jsonb_build_object('session','b','backendPid',pg_backend_pid(),
  'elapsedMilliseconds',extract(epoch FROM(clock_timestamp()-began))*1000,'result',r));
END $execute$;
RESET ROLE;
SELECT value FROM pg_temp.o10_race_observation;
COMMIT;
