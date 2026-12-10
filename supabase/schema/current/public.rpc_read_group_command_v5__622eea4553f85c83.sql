CREATE OR REPLACE FUNCTION public.rpc_read_group_command_v5(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();g private.group_conversations_v5;m private.group_messages_v5;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_group_id is null or p_client_request_id is null then raise exception 'GROUP_MESSAGE_INVALID' using errcode='22023';end if;
 select * into g from private.group_conversations_v5 where id=p_group_id;
 if not found or not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select * into m from private.group_messages_v5 where group_id=g.id and sender_account_id=u and client_request_id=p_client_request_id;
 return jsonb_build_object('accountId',u,'groupId',g.id,'clientRequestId',p_client_request_id,'found',found,
  'receipt',case when found then private.group_message_receipt_v5(m,true) end,'authoritative',true);
end $function$
