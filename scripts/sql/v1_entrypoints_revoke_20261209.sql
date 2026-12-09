-- V2 is the only review architecture (owner, 08.12.2026). The app calls only the signed taxonomy readers/prepares;
-- the V1 entry points stay installed for internal use by their owner but are no longer callable by app users,
-- so no client can bypass the signed V2 review. Rollback: rollback_v1_entrypoints_revoke_20261209.sql.
DO $preflight$ BEGIN
 IF NOT has_function_privilege('authenticated','public.rpc_prepare_ai_task_review_taxonomy(uuid,timestamp with time zone,jsonb)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.rpc_read_worker_ai_taxonomy(uuid)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.rpc_prepare_ai_task_review_deadline_taxonomy(uuid,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'V1_REVOKE_V2_ENTRYPOINT_MISSING'; END IF;
END $preflight$;
REVOKE EXECUTE ON FUNCTION public.rpc_prepare_ai_task_review(uuid,timestamp with time zone,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.rpc_prepare_ai_task_review_deadline(uuid,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.rpc_prepare_worker_ai_review(uuid,integer,boolean) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.rpc_read_worker_ai(uuid) FROM PUBLIC, anon, authenticated;
