CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if not exists(select 1 from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid())
 then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 return private.worker_ai_document(p_conversation_id);
end $function$
