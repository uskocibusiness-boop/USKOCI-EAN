-- Test-only connection B. Same rendered UUIDs as holder.sql. An absent holder,
-- reused backend, wrong action or changed token FAILS; sequential calls cannot pass.
BEGIN;
SET LOCAL search_path=pg_catalog;
-- Synchronize the two independent requests before timing the real claim.
-- This bounded barrier cannot make a serialized Management transport pass:
-- the actual claim still requires the same other backend's live marker.
SET LOCAL statement_timeout='6s';
DO $barrier$
DECLARE marker bigint:=hashtextextended('uskoci:privacy-recovery:auth-row-held:__ACCOUNT_UUID__',0)&9223372036854775807;
 until_at timestamptz:=clock_timestamp()+interval '5 seconds';
BEGIN
 LOOP
  EXIT WHEN EXISTS(SELECT 1 FROM pg_locks WHERE locktype='advisory' AND granted AND mode='ExclusiveLock'
   AND pid<>pg_backend_pid() AND classid=(marker>>32)::oid AND objid=(marker&4294967295)::oid AND objsubid=1);
  IF clock_timestamp()>=until_at THEN RAISE EXCEPTION 'PRIVACY_AUTH_RACE_NO_CONCURRENT_HOLDER';END IF;
  PERFORM pg_sleep(0.05);
 END LOOP;
END $barrier$;
SET LOCAL statement_timeout='2s';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
DO $probe$
DECLARE marker bigint:=hashtextextended('uskoci:privacy-recovery:auth-row-held:__ACCOUNT_UUID__',0)&9223372036854775807;
 holder integer; result jsonb; started timestamptz:=clock_timestamp();
BEGIN
 IF private.closure_source_digest_v5()<>'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true THEN RAISE EXCEPTION 'PRIVACY_AUTH_RACE_WRONG_SOURCE';END IF;
 SELECT pid INTO holder FROM pg_locks WHERE locktype='advisory' AND granted AND mode='ExclusiveLock'
  AND classid=(marker>>32)::oid AND objid=(marker&4294967295)::oid AND objsubid=1;
 IF holder IS NULL OR holder=pg_backend_pid() THEN RAISE EXCEPTION 'PRIVACY_AUTH_RACE_NO_CONCURRENT_HOLDER';END IF;
 result:=public.rpc_claim_account_closure_action_service('__ACCOUNT_UUID__'::uuid,'__GENERATION_UUID__'::uuid);
 IF result->>'kind' IS DISTINCT FROM 'AUTH_IDENTITY_ERASE' OR result->>'state' IS DISTINCT FROM 'DISPATCHED'
  OR result->>'attemptId' IS DISTINCT FROM '__ATTEMPT_UUID__' THEN RAISE EXCEPTION 'PRIVACY_AUTH_RACE_BUSY_SUBJECT_ROTATED';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_locks WHERE locktype='advisory' AND granted AND pid=holder
  AND classid=(marker>>32)::oid AND objid=(marker&4294967295)::oid AND objsubid=1)
 THEN RAISE EXCEPTION 'PRIVACY_AUTH_RACE_HOLDER_ENDED_BEFORE_OBSERVATION';END IF;
 PERFORM set_config('uskoci.privacy_recovery_race_proof',jsonb_build_object('kind','AUTH_BUSY_ROW_SKIPPED_WITHOUT_ROTATION',
  'holderPid',holder,'observerPid',pg_backend_pid(),'elapsedMs',extract(epoch FROM clock_timestamp()-started)*1000,
  'sameAttempt',true,'state',result->>'state')::text,true);
END $probe$;
SELECT current_setting('uskoci.privacy_recovery_race_proof')::jsonb AS evidence;
ROLLBACK;
