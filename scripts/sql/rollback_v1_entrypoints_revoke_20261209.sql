GRANT EXECUTE ON FUNCTION public.rpc_prepare_ai_task_review(uuid,timestamp with time zone,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_prepare_ai_task_review_deadline(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_prepare_worker_ai_review(uuid,integer,boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_read_worker_ai(uuid) TO authenticated;
