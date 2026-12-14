-- LAB ONLY fvyqqudqvizjrxaflhex. Optional bounded stop of the same existing transport.
-- Stops future schedule/wake admissions. Does not cancel already queued HTTP or reverse business work.
-- Trigger state changes source/erasure digests; any later source activation needs independent review.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL search_path=pg_catalog,public;
SET LOCAL timezone='UTC';
DO $stop_workers$
BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
    OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
    OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
       AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
   RAISE EXCEPTION 'LAB_WORKER_STOP_WRONG_TARGET';
 END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:lab-runtime-jobs:20261211',0)) THEN
   RAISE EXCEPTION 'LAB_WORKER_STOP_BUSY';
 END IF;
 IF (SELECT count(*) FROM cron.job WHERE jobid=4 AND jobname='uskoci_edge_workers'
      AND schedule='* * * * *' AND command='select private.edge_worker_tick_v5()'
      AND username='postgres' AND database='postgres' AND nodename='localhost' AND nodeport=5432)<>1
    OR (SELECT count(*) FROM cron.job WHERE jobname='uskoci_edge_workers')<>1
    OR (SELECT count(*) FROM pg_trigger
      WHERE tgrelid='public.notification_deliveries'::regclass AND tgname='trg_wake_push_on_delivery'
      AND tgenabled IN('O','D') AND tgfoid='private.trg_wake_push_worker_on_delivery()'::regprocedure)<>1 THEN
   RAISE EXCEPTION 'LAB_WORKER_STOP_TARGET_DRIFT';
 END IF;
 LOCK TABLE public.notification_deliveries IN SHARE ROW EXCLUSIVE MODE;
 PERFORM cron.alter_job(job_id=>4,active=>false);
 ALTER TABLE public.notification_deliveries DISABLE TRIGGER trg_wake_push_on_delivery;
 IF (SELECT active FROM cron.job WHERE jobid=4) IS DISTINCT FROM false
    OR (SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
        AND tgname='trg_wake_push_on_delivery') IS DISTINCT FROM 'D' THEN
   RAISE EXCEPTION 'LAB_WORKER_STOP_STATE_INVALID';
 END IF;
END $stop_workers$;
SELECT jsonb_build_object('status','LAB_WORKER_STOP_PASS','observed_at',clock_timestamp(),
 'edge_schedule_active',(SELECT active FROM cron.job WHERE jobid=4),
 'push_wake',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
    AND tgname='trg_wake_push_on_delivery'),
 'pending_http',(SELECT count(*) FROM net.http_request_queue),
 'source_digest',private.closure_source_digest_v5(),
 'erasure_digest',private.closure_erasure_program_digest_v5(),
 'source_ready',private.retention_ai_source_ready()) AS worker_stop_readback;
COMMIT;

