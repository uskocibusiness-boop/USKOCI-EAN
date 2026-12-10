CREATE OR REPLACE FUNCTION public.rpc_mark_group_messages_read_v5(p_expected_user_id uuid, p_group_id uuid, p_message_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();g private.group_conversations_v5;changed integer;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_message_ids is null or cardinality(p_message_ids) not between 1 and 50 or array_position(p_message_ids,null) is not null then raise exception 'GROUP_MESSAGE_INVALID' using errcode='22023';end if;
 perform private.closure_assert_open(u);
 select * into g from private.group_conversations_v5 where id=p_group_id;
 if not found or not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 update private.group_message_visibility_v5 v set read_at=clock_timestamp() from private.group_messages_v5 m
 where v.message_id=m.id and m.group_id=g.id and v.account_id=u and v.message_id=any(p_message_ids) and v.read_at is null;
 get diagnostics changed=row_count;
 return jsonb_build_object('accountId',u,'groupId',g.id,'markedCount',changed,'authoritative',true);
end $function$
