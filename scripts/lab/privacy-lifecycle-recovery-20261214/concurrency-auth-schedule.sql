-- One explicitly owned hosted qualification subject, not a production job.
-- Render UUIDs from its real current closure. The one-second cadence is used
-- only to start once; the first committed statement removes this exact job.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='5s';
DO $guard$
BEGIN
 IF current_user<>'postgres'
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR private.closure_source_digest_v5()<>'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR '__ACCOUNT_UUID__'<>'00000000-0000-4000-8000-00000000fd05'
 OR NOT EXISTS(SELECT 1 FROM auth.users WHERE id='__ACCOUNT_UUID__'::uuid AND deleted_at IS NULL
  AND email LIKE 'lab-privacy-auth-race-%@uskoci.invalid')
 OR NOT EXISTS(SELECT 1 FROM private.closure_executions_v5 e JOIN private.closure_actions_v5 a ON a.generation=e.generation
  WHERE e.account_id='__ACCOUNT_UUID__'::uuid AND e.generation='__GENERATION_UUID__'::uuid AND e.state='EXECUTING'
  AND a.kind='AUTH_IDENTITY_ERASE' AND a.state='DISPATCHED' AND a.attempt_id='__ATTEMPT_UUID__'::uuid)
 OR EXISTS(SELECT 1 FROM cron.job WHERE jobname='uskoci_privacy_auth_lock_20261214_fd05')
 THEN RAISE EXCEPTION 'PRIVACY_AUTH_ONESHOT_NOT_READY';END IF;
 -- Keep the probe away from the existing minute-boundary worker dispatch.
 -- A refusal changes nothing and is not an application concurrency result.
 IF extract(second FROM clock_timestamp()) NOT BETWEEN 8 AND 40
 THEN RAISE EXCEPTION 'PRIVACY_AUTH_ONESHOT_WAIT_FOR_SAFE_SECOND';END IF;
 UPDATE private.closure_actions_v5 SET dispatched_at=clock_timestamp()-interval '16 minutes'
 WHERE account_id='__ACCOUNT_UUID__'::uuid AND generation='__GENERATION_UUID__'::uuid
  AND kind='AUTH_IDENTITY_ERASE' AND state='DISPATCHED' AND attempt_id='__ATTEMPT_UUID__'::uuid;
 IF NOT FOUND THEN RAISE EXCEPTION 'PRIVACY_AUTH_ONESHOT_FIXTURE_CHANGED';END IF;
END $guard$;
SELECT jsonb_build_object('kind','OWNED_AUTH_CONCURRENCY_JOB_SCHEDULED',
 'jobId',cron.schedule('uskoci_privacy_auth_lock_20261214_fd05','1 second',$job$
BEGIN;
SET LOCAL search_path=pg_catalog;
DO $once$ BEGIN
 IF NOT cron.unschedule('uskoci_privacy_auth_lock_20261214_fd05')
 THEN RAISE EXCEPTION 'PRIVACY_AUTH_ONESHOT_SELF_UNSCHEDULE_FAILED';END IF;
END $once$;
COMMIT;
-- The command above commits independently of this rollback-only holder.
__HOLDER_SQL__
$job$),'scheduledAt',clock_timestamp()) AS evidence;
COMMIT;
