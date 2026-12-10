CREATE OR REPLACE FUNCTION public.rpc_read_agreement_message_window_v2(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer DEFAULT 24, p_after_count integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := private.support_auth_v5(p_expected_user_id); ag public.agreements;
  target_at timestamptz; page_rows jsonb; photo_rows jsonb; messages jsonb; ids uuid[];
  has_before boolean; has_after boolean; before_cursor jsonb := null; after_cursor jsonb := null;
begin
  ag := private.agreement_voice_context_v1(u, p_agreement_id, null, false);
  if p_before_count is null or p_after_count is null or p_before_count not between 0 and 49 or p_after_count not between 0 and 49
     or p_before_count + p_after_count > 49 then
    raise exception 'CHAT_WINDOW_INVALID' using errcode = '22023';
  end if;
  select m.created_at into target_at from public.agreement_messages m where m.id = p_target_message_id and m.agreement_id = p_agreement_id;
  if not found then raise exception 'CHAT_MESSAGE_NOT_AVAILABLE' using errcode = '42501'; end if;
  with before_rows as materialized (
    select m.* from public.agreement_messages m where m.agreement_id = p_agreement_id and (m.created_at, m.id) < (target_at, p_target_message_id)
    order by m.created_at desc, m.id desc limit p_before_count + 1
  ), after_rows as materialized (
    select m.* from public.agreement_messages m where m.agreement_id = p_agreement_id and (m.created_at, m.id) > (target_at, p_target_message_id)
    order by m.created_at, m.id limit p_after_count + 1
  ), window_rows as (
    (select * from before_rows order by created_at desc, id desc limit p_before_count)
    union all
    (select m.* from public.agreement_messages m where m.id = p_target_message_id and m.agreement_id = p_agreement_id and m.created_at = target_at)
    union all
    (select * from after_rows order by created_at, id limit p_after_count)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'messageId', m.id, 'agreementVersion', m.agreement_version, 'senderAccountId', m.sender_account_id,
      'clientMessageId', m.client_message_id, 'body', m.body, 'createdAt', m.created_at,
      'kind', case when m.voice_asset_id is not null then 'VOICE' when cardinality(m.photo_asset_ids) > 0 then 'PHOTO' else 'TEXT' end,
      'mine', m.sender_account_id = u,
      'voice', (select jsonb_build_object('assetId', a.id, 'durationMs', a.duration_ms, 'byteSize', a.byte_size, 'contentType', 'audio/mp4')
                from private.agreement_voice_uploads_v1 a where a.id = m.voice_asset_id and a.attached_message_id = m.id
                  and a.agreement_id = m.agreement_id and a.agreement_version = m.agreement_version and a.state = 'READY')
    ) order by m.created_at, m.id), '[]'::jsonb),
    array_agg(m.id order by m.created_at, m.id),
    (select count(*) > p_before_count from before_rows), (select count(*) > p_after_count from after_rows)
    into page_rows, ids, has_before, has_after from window_rows m;
  if cardinality(ids) is null or cardinality(ids) > 50 or not p_target_message_id = any(ids) then
    raise exception 'CHAT_MESSAGE_NOT_AVAILABLE' using errcode = '42501';
  end if;
  photo_rows := public.rpc_read_agreement_photo_messages_v5(u, p_agreement_id, ids)->'messages';
  select jsonb_agg(r.value || jsonb_build_object('photos', p.value->'photos') order by r.ord)
    into messages from jsonb_array_elements(page_rows) with ordinality r(value, ord)
    join jsonb_array_elements(photo_rows) p(value) on p.value->>'messageId' = r.value->>'messageId'
      and p.value->>'agreementVersion' = r.value->>'agreementVersion'
      and p.value->'clientMessageId' = r.value->'clientMessageId' and p.value->>'body' = r.value->>'body';
  if messages is null or jsonb_array_length(messages) <> cardinality(ids)
     or exists(select 1 from jsonb_array_elements(messages) x where x->>'kind' = 'VOICE' and jsonb_typeof(x->'voice') <> 'object') then
    raise exception 'CHAT_MESSAGE_PROJECTION_CHANGED' using errcode = '55000';
  end if;
  if has_before then before_cursor := jsonb_build_object('createdAt', page_rows->0->'createdAt', 'messageId', page_rows->0->'messageId'); end if;
  if has_after then after_cursor := jsonb_build_object('createdAt', page_rows->-1->'createdAt', 'messageId', page_rows->-1->'messageId'); end if;
  perform private.support_auth_v5(u);
  return jsonb_build_object('schema', 'AGREEMENT_MESSAGE_WINDOW_V2', 'accountId', u, 'agreementId', p_agreement_id,
    'targetMessageId', p_target_message_id, 'messages', messages, 'beforeCursor', before_cursor, 'afterCursor', after_cursor,
    'asOf', statement_timestamp(), 'authoritative', true);
end
$function$
