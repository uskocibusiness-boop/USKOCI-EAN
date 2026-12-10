CREATE OR REPLACE FUNCTION public.rpc_send_agreement_photo_message_v5(p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_body text, p_asset_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);ag public.agreements;m public.agreement_messages;b text:=btrim(coalesce(p_body,''));begin
 if p_client_message_id is null or p_client_message_id!~'^[A-Za-z0-9][A-Za-z0-9_.:-]{7,199}$' or p_expected_version is null or p_expected_version<1
 or char_length(b)>2000 or p_asset_ids is null or cardinality(p_asset_ids) not between 1 and 6 or array_ndims(p_asset_ids)<>1 or array_lower(p_asset_ids,1)<>1
 or array_position(p_asset_ids,null) is not null or(select count(distinct x) from unnest(p_asset_ids)x)<>cardinality(p_asset_ids) then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 ag:=private.agreement_photo_context_v5(u,p_agreement_id,null,false);
 perform private.closure_assert_open(ag.requester_account_id,ag.worker_account_id);
 perform pg_advisory_xact_lock(private.agreement_photo_key_v5(u));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:message:'||u::text||':'||p_client_message_id,0));
 select * into ag from public.agreements where id=p_agreement_id for share;
 select * into m from public.agreement_messages where sender_account_id=u and client_message_id=p_client_message_id;
 if found then
  if m.agreement_id<>p_agreement_id or m.agreement_version<>p_expected_version or m.body<>b or m.photo_asset_ids<>p_asset_ids then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 else
  perform private.agreement_photo_context_v5(u,p_agreement_id,p_expected_version,true);
  -- Existing text writers stay unchanged. This attachment-specific writer uses
  -- the same canonical table, existing safety/closure triggers and one event.
  insert into public.agreement_messages(agreement_id,agreement_version,sender_account_id,client_message_id,body,photo_asset_ids)
  values(p_agreement_id,p_expected_version,u,p_client_message_id,b,p_asset_ids) returning * into m;
  update private.agreement_photo_uploads_v5 set attached_message_id=m.id where id=any(p_asset_ids);
  perform private.emit_event(case when u=ag.requester_account_id then ag.worker_account_id else ag.requester_account_id end,
   case when u=ag.requester_account_id then 'WORKER' else 'REQUESTER' end,'MESSAGE_RECEIVED','AGREEMENT',ag.id,p_expected_version,
   'Nova poruka','Imate novu poruku u Dogovoru.','agreement_message:'||m.id::text,'NORMAL',jsonb_build_object('message_id',m.id));
 end if;
 perform private.support_auth_v5(u);
 return jsonb_build_object('messageId',m.id,'agreementId',m.agreement_id,'agreementVersion',m.agreement_version,'clientMessageId',m.client_message_id,'body',m.body,'assetIds',to_jsonb(m.photo_asset_ids));
end $function$
