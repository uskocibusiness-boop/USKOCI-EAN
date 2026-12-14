-- Test-only. Render the three UUID placeholders from one explicitly owned,
-- synthetic, valid EXECUTING closure whose Auth action was dispatched but not
-- sent and whose dispatch clock is >15 minutes old. No real account is eligible.
-- Issue this entire batch on connection A, concurrently with observer.sql.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='15s';
DO $target$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR private.closure_source_digest_v5()<>'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 THEN RAISE EXCEPTION 'PRIVACY_AUTH_RACE_WRONG_TARGET';END IF;
 IF NOT EXISTS(SELECT 1 FROM private.closure_executions_v5 e JOIN private.closure_actions_v5 a ON a.generation=e.generation
  WHERE e.account_id='__ACCOUNT_UUID__'::uuid AND e.generation='__GENERATION_UUID__'::uuid AND e.state='EXECUTING'
  AND a.kind='AUTH_IDENTITY_ERASE' AND a.state='DISPATCHED' AND a.attempt_id='__ATTEMPT_UUID__'::uuid
  AND a.dispatched_at<=clock_timestamp()-interval '15 minutes') THEN RAISE EXCEPTION 'PRIVACY_AUTH_RACE_FIXTURE_NOT_READY';END IF;
 PERFORM 1 FROM auth.users WHERE id='__ACCOUNT_UUID__'::uuid AND deleted_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'PRIVACY_AUTH_RACE_SUBJECT_NOT_LIVE';END IF;
 -- Acquire after the row; observer must actually observe this granted marker.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:privacy-recovery:auth-row-held:__ACCOUNT_UUID__',0)&9223372036854775807);
END $target$;
SELECT pg_sleep(8);
SELECT jsonb_build_object('kind','AUTH_ROW_HELD_THEN_RELEASED','holderPid',pg_backend_pid()) AS evidence;
ROLLBACK;
