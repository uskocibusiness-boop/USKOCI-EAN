-- Rollback of wi62_dead_intake_delete_20261210.sql (restores the function and its grants as they were)
begin;
CREATE OR REPLACE FUNCTION public.rpc_delete_abandoned_intake_conversation(p_conversation_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_catalog'
AS $function$ DECLARE v_conv RECORD; BEGIN IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode = '28000'; END IF; SELECT * INTO v_conv FROM public.ai_conversations WHERE id = p_conversation_id AND account_id = auth.uid(); IF NOT FOUND THEN RAISE EXCEPTION 'CONVERSATION_NOT_FOUND' USING errcode = 'P0002'; END IF; IF v_conv.bound_need_id IS NOT NULL THEN IF EXISTS (SELECT 1 FROM public.needs WHERE id = v_conv.bound_need_id AND status IN ('PUBLISHED', 'SELECTION', 'ACCEPTED', 'COMPLETED')) THEN RAISE EXCEPTION 'CANNOT_DELETE_PUBLISHED_TASK_CONVERSATION' USING errcode = '22000'; END IF; END IF; DELETE FROM public.need_facts_v2 WHERE conversation_id = p_conversation_id; DELETE FROM public.ai_conversation_messages WHERE conversation_id = p_conversation_id; DELETE FROM public.ai_conversations WHERE id = p_conversation_id; RETURN true; END; $function$;
revoke all on function public.rpc_delete_abandoned_intake_conversation(uuid) from public;
grant execute on function public.rpc_delete_abandoned_intake_conversation(uuid) to authenticated, service_role;
commit;
