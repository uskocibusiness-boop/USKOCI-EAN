-- Restore only the exact retired owner reader if the new client cutover is rolled back.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE owned_task_list_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
       private.closure_erasure_program_digest_v5() erasure_digest,
       private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$
BEGIN
  IF to_regprocedure('public.rpc_list_my_tasks()') IS NOT NULL
  THEN RAISE EXCEPTION 'OWNED_TASK_LIST_ROLLBACK_PREFLIGHT_FAILED'; END IF;
END $preflight$;
CREATE FUNCTION public.rpc_list_my_tasks()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare actor uuid:=auth.uid(); result jsonb;
begin
  if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if not public.rpc_storage_account_open() then raise exception 'ACCOUNT_NOT_OPEN' using errcode='42501'; end if;
  -- The only elevated reader: no caller-supplied account; enumerate ONLY this account's own tasks.
  -- Its document reader omits internal account IDs, close reason and private location data.
  select coalesce(jsonb_agg(public.rpc_read_task(n.id) order by n.created_at desc, n.id desc), '[]'::jsonb)
    into result from public.needs n where n.requester_account_id=actor;
  return result;
end;
$function$;
REVOKE ALL ON FUNCTION public.rpc_list_my_tasks() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.rpc_list_my_tasks() TO authenticated, service_role;
DO $postflight$
BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_my_tasks()'))
       IS DISTINCT FROM '2a8ff0fa8a1211414e5e1fc69c6fb4f7'
     OR EXISTS (
       SELECT 1 FROM owned_task_list_r10_before b
       WHERE b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
          OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
          OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139()
     )
  THEN RAISE EXCEPTION 'OWNED_TASK_LIST_ROLLBACK_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
SELECT jsonb_build_object('status','OWNED_TASK_LIST_ROLLBACK_PASS',
  'bodyMd5','2a8ff0fa8a1211414e5e1fc69c6fb4f7');
COMMIT;
