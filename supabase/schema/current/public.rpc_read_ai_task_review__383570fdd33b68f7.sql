CREATE OR REPLACE FUNCTION public.rpc_read_ai_task_review(p_review_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r private.ai_task_reviews;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=auth.uid();
 if not found or not exists(select 1 from public.ai_conversations where id=r.conversation_id and account_id=auth.uid())
 then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 return jsonb_build_object('review',r.envelope,'command',private.ai_task_review_command_document(r.id));
end $function$
