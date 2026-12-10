CREATE OR REPLACE FUNCTION public.rpc_mark_displayed_agreement_messages_v1(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);changed integer;ag public.agreements;
begin
  ag:=private.agreement_photo_context_v5(u,p_agreement_id,null,false);
  if u is distinct from ag.requester_account_id and u is distinct from ag.worker_account_id then
    raise exception 'MEDIA_NOT_FOUND' using errcode='42501';
  end if;
  perform private.closure_assert_open(u);
  if p_message_ids is null or cardinality(p_message_ids) not between 1 and 50
    or array_ndims(p_message_ids)<>1 or array_lower(p_message_ids,1)<>1
    or array_position(p_message_ids,null) is not null
    or (select count(distinct id) from unnest(p_message_ids) id)<>cardinality(p_message_ids) then
    raise exception 'CHAT_DISPLAYED_IDS_INVALID' using errcode='22023';
  end if;
  -- Fail the entire batch before any write if even one ID is unknown or belongs
  -- to another Agreement. The client must supply actual viewability, not a page.
  if (select count(*) from public.agreement_messages m
    where m.agreement_id=p_agreement_id and m.id=any(p_message_ids))<>cardinality(p_message_ids) then
    raise exception 'CHAT_MESSAGE_NOT_AVAILABLE' using errcode='42501';
  end if;
  update public.user_activity_events e set read_at=statement_timestamp()
    from public.agreement_messages m
    where m.agreement_id=p_agreement_id and m.id=any(p_message_ids) and m.sender_account_id<>u
      and e.recipient_user_id=u and e.entity_type='AGREEMENT' and e.entity_id=p_agreement_id
      and e.event_type='MESSAGE_RECEIVED' and e.read_at is null
      and e.dedupe_key='agreement_message:'||m.id::text and e.payload->>'message_id'=m.id::text
      and exists(select 1 from public.notification_deliveries d
        where d.event_id=e.id and d.recipient_user_id=u and d.channel='IN_APP' and d.state<>'SUPPRESSED');
  get diagnostics changed=row_count;
  perform private.support_auth_v5(u);
  return jsonb_build_object('schema','AGREEMENT_MESSAGE_READ_V1','accountId',u,'agreementId',p_agreement_id,
    'displayedMessageIds',to_jsonb(p_message_ids),'markedEventCount',changed,'authoritative',true);
end
$function$
