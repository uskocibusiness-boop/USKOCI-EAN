CREATE OR REPLACE FUNCTION public.rpc_read_agreement_messages_page_v2(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer DEFAULT 50, p_before_created_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := private.support_auth_v5(p_expected_user_id); ag public.agreements;
  selected jsonb; page_rows jsonb; photo_rows jsonb; messages jsonb;
  ids uuid[]; older jsonb := null; has_older boolean;
begin
  ag := private.agreement_voice_context_v1(u, p_agreement_id, null, false);
  if p_limit is null or p_limit not between 1 and 50
     or (p_before_created_at is null) <> (p_before_id is null)
     or (p_before_created_at is not null and not isfinite(p_before_created_at)) then
    raise exception 'CHAT_CURSOR_INVALID' using errcode = '22023';
  end if;
  if p_before_id is not null and not exists(select 1 from public.agreement_messages m
      where m.agreement_id = p_agreement_id and m.id = p_before_id and m.created_at = p_before_created_at) then
    raise exception 'CHAT_CURSOR_INVALID' using errcode = '22023';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'messageId', m.id, 'agreementVersion', m.agreement_version, 'senderAccountId', m.sender_account_id,
      'clientMessageId', m.client_message_id, 'body', m.body, 'createdAt', m.created_at,
      'kind', case when m.voice_asset_id is not null then 'VOICE' when cardinality(m.photo_asset_ids) > 0 then 'PHOTO' else 'TEXT' end,
      'mine', m.sender_account_id = u,
      'voice', (select jsonb_build_object('assetId', a.id, 'durationMs', a.duration_ms, 'byteSize', a.byte_size, 'contentType', 'audio/mp4')
                from private.agreement_voice_uploads_v1 a where a.id = m.voice_asset_id and a.attached_message_id = m.id
                  and a.agreement_id = m.agreement_id and a.agreement_version = m.agreement_version and a.state = 'READY')
    ) order by m.created_at desc, m.id desc), '[]'::jsonb)
  into selected from (select x.* from public.agreement_messages x
    where x.agreement_id = p_agreement_id and (p_before_id is null or (x.created_at, x.id) < (p_before_created_at, p_before_id))
    order by x.created_at desc, x.id desc limit p_limit + 1) m;
  has_older := jsonb_array_length(selected) > p_limit;
  select coalesce(jsonb_agg(value order by ord desc), '[]'::jsonb), array_agg((value->>'messageId')::uuid order by ord desc)
    into page_rows, ids from jsonb_array_elements(selected) with ordinality r(value, ord) where ord <= p_limit;
  if cardinality(ids) > 0 then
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
    if has_older then older := jsonb_build_object('createdAt', page_rows->0->'createdAt', 'messageId', page_rows->0->'messageId'); end if;
  else messages := '[]'::jsonb; end if;
  perform private.support_auth_v5(u);
  return jsonb_build_object('schema', 'AGREEMENT_MESSAGES_PAGE_V2', 'accountId', u, 'agreementId', p_agreement_id,
    'messages', messages, 'olderCursor', older, 'asOf', statement_timestamp(), 'authoritative', true);
end
$function$
