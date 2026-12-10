CREATE OR REPLACE FUNCTION private.retention_ai_candidate(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;messages jsonb;
begin
 select * into c from public.ai_conversations where id=p_conversation_id;
 if not found or c.status<>'ABANDONED' or c.purpose<>'NEED_INTAKE' or c.bound_need_id is not null or c.need_edit_base_fingerprint is not null
 or not c.retention_unbound_origin or c.retention_abandoned_at is null
 or exists(select 1 from public.ai_structured_facts where conversation_id=c.id)
 or exists(select 1 from public.ai_action_proposals where conversation_id=c.id)
 or exists(select 1 from private.need_draft_save_commands where conversation_id=c.id)
 -- Non-FK durable commands, reviews and media remain outside the old volatile dataset.
 or exists(select 1 from private.ai_need_open_commands where conversation_id=c.id)
 or exists(select 1 from private.ai_need_turn_commands where conversation_id=c.id)
 or exists(select 1 from private.ai_task_reviews where conversation_id=c.id)
 or exists(select 1 from private.worker_ai_sessions where conversation_id=c.id)
 or exists(select 1 from private.worker_ai_turns where conversation_id=c.id)
 or exists(select 1 from private.worker_ai_reviews where conversation_id=c.id)
 or exists(select 1 from private.classification_turn_hints where conversation_id=c.id)
 or exists(select 1 from private.owned_media_assets where conversation_id=c.id)
 or exists(select 1 from public.ai_messages where conversation_id=c.id and (account_id<>c.account_id or cardinality(proposed_fact_ids)>0 or safety in('REVIEW','BLOCK')))
 or (select count(*) from (select 1 from public.ai_messages where conversation_id=c.id limit 101) bounded_messages)>100
 then return null;end if;
 select coalesce(jsonb_agg(to_jsonb(m) order by m.sequence_no),'[]'::jsonb) into messages from public.ai_messages m where conversation_id=c.id;
 return jsonb_build_object('accountId',c.account_id,'abandonedAt',c.retention_abandoned_at,'messageCount',jsonb_array_length(messages),
 'sha256',encode(extensions.digest(convert_to(jsonb_build_object('conversation',to_jsonb(c),'messages',messages)::text,'UTF8'),'sha256'),'hex'));
end $function$
