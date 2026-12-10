CREATE OR REPLACE FUNCTION private.classification_conversation_revision_v1(cid uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select case c.purpose
  when 'PROFILE' then (select s.revision::bigint from private.worker_ai_sessions s
    where s.conversation_id=c.id and s.account_id=c.account_id)
  when 'NEED_INTAKE' then (select coalesce(max(m.sequence_no),0)::bigint from public.ai_messages m
    where m.conversation_id=c.id and m.account_id=c.account_id)
  else null end
 from public.ai_conversations c
 where c.id=cid and c.status='OPEN' and c.purpose in('PROFILE','NEED_INTAKE');
$function$
