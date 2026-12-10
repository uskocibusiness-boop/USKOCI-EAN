CREATE OR REPLACE FUNCTION public.rpc_abandon_worker_ai(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 perform 1 from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 update public.ai_conversations set status='ABANDONED',completed_at=clock_timestamp() where id=p_conversation_id and account_id=auth.uid() and status='OPEN';
 -- PKG-027b: leaving the conversation also ends its unfinished turn, as leaving an intake conversation does.
 update private.worker_ai_turns set state='FAILED' where conversation_id=p_conversation_id and account_id=auth.uid() and state='PROCESSING';
 return private.worker_ai_document(p_conversation_id);
end $function$
