-- Always run after this exact probe, including a failed/absent overlap.
-- JOB_ID comes from the guarded schedule response, never a guessed Cron ID.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL statement_timeout='5s';
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'PRIVACY_AUTH_CLEANUP_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM cron.job WHERE jobid=__JOB_ID__
  AND (jobname<>'uskoci_privacy_auth_lock_20261214_fd05' OR username<>'postgres'))
 THEN RAISE EXCEPTION 'PRIVACY_AUTH_CLEANUP_JOB_IDENTITY_CHANGED';END IF;
END $guard$;
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobid=__JOB_ID__
 AND jobname='uskoci_privacy_auth_lock_20261214_fd05' AND username='postgres';
SELECT jsonb_build_object('kind','OWNED_AUTH_CONCURRENCY_JOB_REMOVED','jobId',__JOB_ID__,
 'remainingJobs',(SELECT count(*) FROM cron.job WHERE jobid=__JOB_ID__ OR jobname='uskoci_privacy_auth_lock_20261214_fd05'),
 'existingWorkerActive',(SELECT active FROM cron.job WHERE jobname='uskoci_edge_workers'),
 'observedAt',clock_timestamp()) AS evidence;
COMMIT;
