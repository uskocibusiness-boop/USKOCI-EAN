CREATE OR REPLACE FUNCTION public.rpc_send_agreement_voice_message_v1(p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid := private.support_auth_v5(p_expected_user_id); ag public.agreements; m public.agreement_messages;
begin
  if p_client_message_id is null or p_client_message_id !~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{7,199}$' or p_expected_version is null or p_expected_version < 1 or p_asset_id is null then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
  end if;
  ag := private.agreement_voice_context_v1(u, p_agreement_id, null, false);
  perform private.closure_assert_open(ag.requester_account_id, ag.worker_account_id);
  perform pg_advisory_xact_lock(private.agreement_voice_key_v1(u));
  perform pg_advisory_xact_lock(hashtextextended('uskoci:message:' || u::text || ':' || p_client_message_id, 0));
  select * into ag from public.agreements where id = p_agreement_id for share;
  select * into m from public.agreement_messages where sender_account_id = u and client_message_id = p_client_message_id;
  if found then
    if m.agreement_id <> p_agreement_id or m.agreement_version <> p_expected_version or m.voice_asset_id is distinct from p_asset_id
       or btrim(m.body) <> '' or cardinality(m.photo_asset_ids) <> 0 then
      raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409';
    end if;
  else
    perform private.agreement_voice_context_v1(u, p_agreement_id, p_expected_version, true);
    insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, client_message_id, body, voice_asset_id)
      values (p_agreement_id, p_expected_version, u, p_client_message_id, '', p_asset_id) returning * into m;
    update private.agreement_voice_uploads_v1 set attached_message_id = m.id where id = p_asset_id;
    perform private.emit_event(case when u = ag.requester_account_id then ag.worker_account_id else ag.requester_account_id end,
      case when u = ag.requester_account_id then 'WORKER' else 'REQUESTER' end, 'MESSAGE_RECEIVED', 'AGREEMENT', ag.id, p_expected_version,
      'Nova poruka', 'Imate novu poruku u Dogovoru.', 'agreement_message:' || m.id::text, 'NORMAL', jsonb_build_object('message_id', m.id));
  end if;
  perform private.support_auth_v5(u);
  return jsonb_build_object('messageId', m.id, 'agreementId', m.agreement_id, 'agreementVersion', m.agreement_version,
    'clientMessageId', m.client_message_id, 'voiceAssetId', m.voice_asset_id);
end $function$
