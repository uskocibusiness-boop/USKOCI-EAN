-- SOURCE ONLY: O35 exact proposal replay; existing function, no schema/ACL change.
-- Apply only in composed, qualified server package. Do not rewrite deployed O35.
do $guard$
begin
  if (select prosrc from pg_proc where oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)')) is distinct from $expected$
declare
  uid uuid := auth.uid();
  v_note text := nullif(btrim(p_note), '');
  a public.agreements%rowtype;
  m private.agreement_mutual_cancellations_v1;
  v_other uuid; v_message uuid;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_agreement_id is null or p_client_request_id is null then raise exception 'INVALID_MUTUAL_CANCEL' using errcode = '22023'; end if;
  if char_length(v_note) > 500 then raise exception 'NOTE_TOO_LONG' using errcode = '22023'; end if;
  -- A repeated key answers with what it made; the same key for another Dogovor is refused.
  select * into m from private.agreement_mutual_cancellations_v1 where proposer_account_id = uid and client_request_id = p_client_request_id;
  if found then
    if m.agreement_id <> p_agreement_id then raise exception 'MUTUAL_CANCEL_KEY_REUSED' using errcode = 'P0001'; end if;
    return private.mutual_cancel_receipt_v1(m, uid);
  end if;
  -- Need, then Agreement (the writers' order); also the terms the person saw.
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  select * into a from public.agreements where id = p_agreement_id for update;
  if not found or uid not in (a.requester_account_id, a.worker_account_id) then raise exception 'NOT_PARTY' using errcode = '42501'; end if;
  if a.status <> 'CONFIRMED' then raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.agreement_execution x where x.agreement_id = a.id and x.state = 'CONFIRMED') then
    raise exception 'MUTUAL_CANCEL_NOT_ALLOWED' using errcode = 'P0001'; end if;
  -- With a blocked pair or a closing account there is nobody to ask: one-sided cancellation is the way.
  if private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
  or private.closure_account_restricted(a.requester_account_id) or private.closure_account_restricted(a.worker_account_id) then
    raise exception 'MUTUAL_CANCEL_UNAVAILABLE' using errcode = 'P0001'; end if;
  perform private.mutual_cancel_settle_v1(a.id);
  if exists (select 1 from private.agreement_mutual_cancellations_v1 where agreement_id = a.id and status = 'PENDING') then
    raise exception 'MUTUAL_CANCEL_PENDING' using errcode = 'P0001'; end if;
  v_other := case when uid = a.requester_account_id then a.worker_account_id else a.requester_account_id end;
  insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, body)
  values (a.id, a.current_version, uid, 'Predlažem sporazumni prekid Dogovora.' || coalesce(' Napomena: ' || v_note, ''))
  returning id into v_message;
  insert into private.agreement_mutual_cancellations_v1(agreement_id, agreement_version, proposer_account_id, responder_account_id,
    client_request_id, message_id, expires_at)
  values (a.id, a.current_version, uid, v_other, p_client_request_id, v_message, statement_timestamp() + interval '48 hours')
  returning * into m;
  perform private.emit_event(v_other, case when v_other = a.worker_account_id then 'WORKER' else 'REQUESTER' end,
    'EXECUTION_STATE_CHANGED', 'AGREEMENT', a.id, a.current_version,
    'Predlog za sporazumni prekid', 'Odgovorite u Dogovoru u roku od 48 sati.',
    'agreement-mutual-cancel:' || m.id::text, 'NORMAL', '{}'::jsonb, m.expires_at);
  return private.mutual_cancel_receipt_v1(m, uid);
end
$expected$ then
    raise exception 'O35_REPLAY_PREIMAGE_MISMATCH';
  end if;
end $guard$;
create or replace function public.rpc_propose_mutual_cancel_v1(p_agreement_id uuid, p_expected_terms_version integer, p_note text, p_client_request_id uuid)
returns jsonb language plpgsql security definer set search_path = pg_catalog as $function$
declare
  uid uuid := auth.uid();
  v_note text := nullif(btrim(p_note), '');
  a public.agreements%rowtype;
  m private.agreement_mutual_cancellations_v1;
  v_other uuid; v_message uuid;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_agreement_id is null or p_client_request_id is null then raise exception 'INVALID_MUTUAL_CANCEL' using errcode = '22023'; end if;
  if char_length(v_note) > 500 then raise exception 'NOTE_TOO_LONG' using errcode = '22023'; end if;
  -- Serialize the same account/key before any Need/Agreement lock. Exact
  -- replay cannot change agreement, terms or note; do not retain another copy
  -- of personal text. Missing/redacted original message requires a state read.
  perform pg_advisory_xact_lock(hashtextextended('mutual-cancel:' || uid::text || ':' || p_client_request_id::text, 0));
  select * into m from private.agreement_mutual_cancellations_v1 where proposer_account_id = uid and client_request_id = p_client_request_id;
  if found then
    if m.agreement_id <> p_agreement_id or m.agreement_version is distinct from p_expected_terms_version
      or not exists (select 1 from public.agreement_messages msg
        where msg.id = m.message_id and msg.agreement_id = m.agreement_id
          and msg.agreement_version = m.agreement_version and msg.sender_account_id = uid
          and msg.body = 'Predlažem sporazumni prekid Dogovora.' || coalesce(' Napomena: ' || v_note, ''))
    then raise exception 'MUTUAL_CANCEL_KEY_REUSED' using errcode = 'P0001'; end if;
    return private.mutual_cancel_receipt_v1(m, uid);
  end if;
  -- Need, then Agreement (the writers' order); also the terms the person saw.
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  select * into a from public.agreements where id = p_agreement_id for update;
  if not found or uid not in (a.requester_account_id, a.worker_account_id) then raise exception 'NOT_PARTY' using errcode = '42501'; end if;
  if a.status <> 'CONFIRMED' then raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.agreement_execution x where x.agreement_id = a.id and x.state = 'CONFIRMED') then
    raise exception 'MUTUAL_CANCEL_NOT_ALLOWED' using errcode = 'P0001'; end if;
  -- With a blocked pair or a closing account there is nobody to ask: one-sided cancellation is the way.
  if private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
  or private.closure_account_restricted(a.requester_account_id) or private.closure_account_restricted(a.worker_account_id) then
    raise exception 'MUTUAL_CANCEL_UNAVAILABLE' using errcode = 'P0001'; end if;
  perform private.mutual_cancel_settle_v1(a.id);
  if exists (select 1 from private.agreement_mutual_cancellations_v1 where agreement_id = a.id and status = 'PENDING') then
    raise exception 'MUTUAL_CANCEL_PENDING' using errcode = 'P0001'; end if;
  v_other := case when uid = a.requester_account_id then a.worker_account_id else a.requester_account_id end;
  insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, body)
  values (a.id, a.current_version, uid, 'Predlažem sporazumni prekid Dogovora.' || coalesce(' Napomena: ' || v_note, ''))
  returning id into v_message;
  insert into private.agreement_mutual_cancellations_v1(agreement_id, agreement_version, proposer_account_id, responder_account_id,
    client_request_id, message_id, expires_at)
  values (a.id, a.current_version, uid, v_other, p_client_request_id, v_message, statement_timestamp() + interval '48 hours')
  returning * into m;
  perform private.emit_event(v_other, case when v_other = a.worker_account_id then 'WORKER' else 'REQUESTER' end,
    'EXECUTION_STATE_CHANGED', 'AGREEMENT', a.id, a.current_version,
    'Predlog za sporazumni prekid', 'Odgovorite u Dogovoru u roku od 48 sati.',
    'agreement-mutual-cancel:' || m.id::text, 'NORMAL', '{}'::jsonb, m.expires_at);
  return private.mutual_cancel_receipt_v1(m, uid);
end
$function$;
do $guard$
begin
  if (select prosrc from pg_proc where oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)')) is distinct from $expected$
declare
  uid uuid := auth.uid();
  v_note text := nullif(btrim(p_note), '');
  a public.agreements%rowtype;
  m private.agreement_mutual_cancellations_v1;
  v_other uuid; v_message uuid;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_agreement_id is null or p_client_request_id is null then raise exception 'INVALID_MUTUAL_CANCEL' using errcode = '22023'; end if;
  if char_length(v_note) > 500 then raise exception 'NOTE_TOO_LONG' using errcode = '22023'; end if;
  -- Serialize the same account/key before any Need/Agreement lock. Exact
  -- replay cannot change agreement, terms or note; do not retain another copy
  -- of personal text. Missing/redacted original message requires a state read.
  perform pg_advisory_xact_lock(hashtextextended('mutual-cancel:' || uid::text || ':' || p_client_request_id::text, 0));
  select * into m from private.agreement_mutual_cancellations_v1 where proposer_account_id = uid and client_request_id = p_client_request_id;
  if found then
    if m.agreement_id <> p_agreement_id or m.agreement_version is distinct from p_expected_terms_version
      or not exists (select 1 from public.agreement_messages msg
        where msg.id = m.message_id and msg.agreement_id = m.agreement_id
          and msg.agreement_version = m.agreement_version and msg.sender_account_id = uid
          and msg.body = 'Predlažem sporazumni prekid Dogovora.' || coalesce(' Napomena: ' || v_note, ''))
    then raise exception 'MUTUAL_CANCEL_KEY_REUSED' using errcode = 'P0001'; end if;
    return private.mutual_cancel_receipt_v1(m, uid);
  end if;
  -- Need, then Agreement (the writers' order); also the terms the person saw.
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  select * into a from public.agreements where id = p_agreement_id for update;
  if not found or uid not in (a.requester_account_id, a.worker_account_id) then raise exception 'NOT_PARTY' using errcode = '42501'; end if;
  if a.status <> 'CONFIRMED' then raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.agreement_execution x where x.agreement_id = a.id and x.state = 'CONFIRMED') then
    raise exception 'MUTUAL_CANCEL_NOT_ALLOWED' using errcode = 'P0001'; end if;
  -- With a blocked pair or a closing account there is nobody to ask: one-sided cancellation is the way.
  if private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
  or private.closure_account_restricted(a.requester_account_id) or private.closure_account_restricted(a.worker_account_id) then
    raise exception 'MUTUAL_CANCEL_UNAVAILABLE' using errcode = 'P0001'; end if;
  perform private.mutual_cancel_settle_v1(a.id);
  if exists (select 1 from private.agreement_mutual_cancellations_v1 where agreement_id = a.id and status = 'PENDING') then
    raise exception 'MUTUAL_CANCEL_PENDING' using errcode = 'P0001'; end if;
  v_other := case when uid = a.requester_account_id then a.worker_account_id else a.requester_account_id end;
  insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, body)
  values (a.id, a.current_version, uid, 'Predlažem sporazumni prekid Dogovora.' || coalesce(' Napomena: ' || v_note, ''))
  returning id into v_message;
  insert into private.agreement_mutual_cancellations_v1(agreement_id, agreement_version, proposer_account_id, responder_account_id,
    client_request_id, message_id, expires_at)
  values (a.id, a.current_version, uid, v_other, p_client_request_id, v_message, statement_timestamp() + interval '48 hours')
  returning * into m;
  perform private.emit_event(v_other, case when v_other = a.worker_account_id then 'WORKER' else 'REQUESTER' end,
    'EXECUTION_STATE_CHANGED', 'AGREEMENT', a.id, a.current_version,
    'Predlog za sporazumni prekid', 'Odgovorite u Dogovoru u roku od 48 sati.',
    'agreement-mutual-cancel:' || m.id::text, 'NORMAL', '{}'::jsonb, m.expires_at);
  return private.mutual_cancel_receipt_v1(m, uid);
end
$expected$ then
    raise exception 'O35_REPLAY_POSTIMAGE_MISMATCH';
  end if;
end $guard$;
