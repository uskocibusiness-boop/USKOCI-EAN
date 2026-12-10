CREATE OR REPLACE FUNCTION private.media_assert_task_edit(aid uuid, cid uuid)
 RETURNS ai_conversations
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;
begin
 perform private.closure_assert_open(aid);
 select * into c from public.ai_conversations where id=cid and account_id=aid for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if c.status<>'OPEN' then raise exception 'MEDIA_NOT_EDITABLE' using errcode='55000'; end if;
 if exists(select 1 from private.ai_need_turn_commands where conversation_id=cid and state='PROCESSING') then raise exception 'MEDIA_TURN_PENDING' using errcode='55000'; end if;
 return c;
end $function$
