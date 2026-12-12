-- LAB rollback for the bounded Home owner summary. Restore only the exact forward body.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE home_owned_tasks_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
       private.closure_erasure_program_digest_v5() erasure_digest,
       private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$
BEGIN
  IF to_regprocedure('public.rpc_home_owned_tasks_summary_v1()') IS NULL
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_home_owned_tasks_summary_v1()'))
        IS DISTINCT FROM '7e697409d8d111de9d59a1eb8a2a5ddb'
  THEN RAISE EXCEPTION 'HOME_OWNED_TASKS_ROLLBACK_PREFLIGHT_FAILED'; END IF;
END $preflight$;
DROP FUNCTION public.rpc_home_owned_tasks_summary_v1();
DO $postflight$
BEGIN
  IF to_regprocedure('public.rpc_home_owned_tasks_summary_v1()') IS NOT NULL
     OR EXISTS (
       SELECT 1 FROM home_owned_tasks_r10_before b
       WHERE b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
          OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
          OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139()
     )
  THEN RAISE EXCEPTION 'HOME_OWNED_TASKS_ROLLBACK_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
COMMIT;
