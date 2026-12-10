CREATE OR REPLACE FUNCTION public.rpc_read_latest_ai_task_review(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare rid uuid;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if not exists(select 1 from public.ai_conversations where id=p_conversation_id and account_id=auth.uid())
 then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 -- A committed owner command wins over a newer abandoned/prefetched review.
 select r.id into rid from private.ai_task_reviews r left join private.ai_task_review_commands c on c.review_id=r.id
 where r.account_id=auth.uid() and r.conversation_id=p_conversation_id order by (c.review_id is not null) desc,r.created_at desc,r.id limit 1;
 if rid is null then return null; end if;
 return public.rpc_read_ai_task_review(rid);
end $function$
