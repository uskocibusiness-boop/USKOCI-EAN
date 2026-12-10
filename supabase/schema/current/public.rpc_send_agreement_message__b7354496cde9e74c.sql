CREATE OR REPLACE FUNCTION public.rpc_send_agreement_message(p_agreement_id uuid, p_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_agreement public.agreements%rowtype;
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;
  if char_length(btrim(coalesce(p_body, ''))) < 1 then
    raise exception 'MESSAGE_REQUIRED' using errcode = 'P0001';
  end if;
  if char_length(btrim(p_body)) > 2000 then
    raise exception 'MESSAGE_TOO_LONG' using errcode = '22001';
  end if;

  select * into v_agreement from public.agreements where id = p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002'; end if;
  if v_uid not in (v_agreement.requester_account_id, v_agreement.worker_account_id) then
    raise exception 'NOT_PARTY' using errcode = '42501';
  end if;
  if v_agreement.status not in ('CONFIRMED','SUPERSEDED') then
    raise exception 'CHAT_NOT_AVAILABLE' using errcode = 'P0001', detail = v_agreement.status;
  end if;

  insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, body)
  values (p_agreement_id, v_agreement.current_version, v_uid, btrim(p_body))
  returning id into v_id;
  -- Durable domain event only; private.emit_event owns preference/delivery logic.
  -- Do not copy message text, contact details, location or task title into payload.
  perform private.emit_event(
    case when v_uid = v_agreement.requester_account_id
      then v_agreement.worker_account_id else v_agreement.requester_account_id end,
    case when v_uid = v_agreement.requester_account_id then 'WORKER' else 'REQUESTER' end,
    'MESSAGE_RECEIVED', 'AGREEMENT', p_agreement_id, v_agreement.current_version,
    'Nova poruka', 'Imate novu poruku u Dogovoru.',
    'agreement_message:' || v_id::text,
    'NORMAL', jsonb_build_object('message_id', v_id)
  );
  return v_id;
end;
$function$
