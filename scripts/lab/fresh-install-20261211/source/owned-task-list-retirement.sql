-- LAB only: the Home summary and paged owner reader replace the unbounded owner RPC.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE owned_task_list_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
       private.closure_erasure_program_digest_v5() erasure_digest,
       private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$
BEGIN
  IF to_regprocedure('public.rpc_home_owned_tasks_summary_v1()') IS NULL
     OR to_regprocedure('public.rpc_list_my_needs_page(text,integer,timestamp with time zone,uuid)') IS NULL
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_my_tasks()'))
        IS DISTINCT FROM '2a8ff0fa8a1211414e5e1fc69c6fb4f7'
     OR EXISTS (SELECT 1 FROM pg_depend WHERE refobjid=to_regprocedure('public.rpc_list_my_tasks()'))
  THEN RAISE EXCEPTION 'OWNED_TASK_LIST_RETIREMENT_PREFLIGHT_FAILED'; END IF;
END $preflight$;
DROP FUNCTION public.rpc_list_my_tasks();
DO $postflight$
BEGIN
  IF to_regprocedure('public.rpc_list_my_tasks()') IS NOT NULL
     OR EXISTS (
       SELECT 1 FROM owned_task_list_r10_before b
       WHERE b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
          OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
          OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139()
     )
  THEN RAISE EXCEPTION 'OWNED_TASK_LIST_RETIREMENT_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
SELECT jsonb_build_object('status','OWNED_TASK_LIST_RETIREMENT_PASS',
  'oldReader',to_regprocedure('public.rpc_list_my_tasks()'),
  'homeReader',to_regprocedure('public.rpc_home_owned_tasks_summary_v1()')::text,
  'pagedReader',to_regprocedure('public.rpc_list_my_needs_page(text,integer,timestamp with time zone,uuid)')::text,
  'sourceDigest',private.closure_source_digest_v5(),
  'erasureDigest',private.closure_erasure_program_digest_v5(),
  'schemaDigest',private.closure_schema_digest_v5_139());
COMMIT;
