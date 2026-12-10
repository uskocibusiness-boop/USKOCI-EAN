CREATE OR REPLACE FUNCTION public.rpc_ai_apply_legacy_need_turn_service(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;
begin
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'LEGACY_TEXT_V1' or c.status<>'OPEN'
 then raise exception 'LEGACY_CONVERSATION_REQUIRED' using errcode='P0001';end if;
 return public.rpc_ai_apply_interview_turn_service(p_account_id,p_conversation_id,p_user_message,p_assistant_message,p_safety,p_proposals);
end $function$
