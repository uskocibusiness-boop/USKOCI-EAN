CREATE OR REPLACE FUNCTION public.rpc_ai_recover_need_turn_v2(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a uuid:=auth.uid();c public.ai_conversations;t private.ai_need_turn_commands;turn_value jsonb;
begin
 if a is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 turn_value:=private.ai_need_turn_status(a,p_conversation_id,p_client_request_id);
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=a;
 select * into t from private.ai_need_turn_commands where account_id=a and client_request_id=p_client_request_id;
 return jsonb_build_object('accountId',a,'conversationId',c.id,'clientRequestId',p_client_request_id,'conversationStatus',c.status,
  'turn',turn_value,'providerDispatched',coalesce(t.provider_dispatched,false),'cancelled',t.cancelled_at is not null,
  'canCancel',c.status='OPEN' and not private.closure_account_restricted(a) and t.cancelled_at is null
  and (t.turn_id is null or t.state='PROCESSING' or (not t.provider_dispatched and t.state='FAILED')),
  'authoritative',true);
end $function$
