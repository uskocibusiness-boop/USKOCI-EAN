CREATE OR REPLACE FUNCTION private.ai_task_review_source_before_media(cid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('conversation',jsonb_build_object('id',c.id,'accountId',c.account_id,
  'purpose',c.purpose,'status',c.status,'boundNeedId',c.bound_need_id,'schemaVersion',c.fact_schema_version,'editBase',c.need_edit_base_fingerprint),
  'need',case when c.bound_need_id is null then null else (select jsonb_build_object('id',n.id,'revision',n.revision,'status',n.status,
    'marker',private.need_edit_base_marker(n.id)) from public.needs n where n.id=c.bound_need_id) end,
  'facts',coalesce((select jsonb_agg(to_jsonb(f) order by f.fact_key,f.id) from public.ai_structured_facts f
   where f.conversation_id=c.id and f.superseded_at is null),'[]'::jsonb),
  'messages',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'sequence',m.sequence_no,'safety',m.safety)
   order by m.sequence_no) from public.ai_messages m where m.conversation_id=c.id),'[]'::jsonb),
  'turns',coalesce((select jsonb_agg(jsonb_build_object('id',t.turn_id,'state',t.state,'attempt',t.attempt_id)
   order by t.turn_id) from private.ai_need_turn_commands t where t.conversation_id=c.id),'[]'::jsonb))
 from public.ai_conversations c where c.id=cid;
$function$
