-- Owner, 16.12.2026: before a Dogovor, the task owner may write to a person who applied; that person can then answer.
-- A worker never starts the conversation (no flood of messages to the owner). Address and phone stay private until a Dogovor.
-- Closure redaction and data export cover the new table (see lab_closure_rebind afterwards).
begin;

create table if not exists public.application_messages (
  id uuid primary key default gen_random_uuid(),
  response_id uuid not null references public.marketplace_responses(id) on delete cascade,
  sender_account_id uuid not null,
  body text not null check (char_length(body) between 1 and 2000),
  client_message_id uuid not null,
  created_at timestamptz not null default statement_timestamp(),
  read_at timestamptz,
  unique (sender_account_id, client_message_id)
);
create index if not exists application_messages_response_idx on public.application_messages(response_id, created_at);
alter table public.application_messages enable row level security;
revoke all on public.application_messages from anon, authenticated;

-- The two people of one application: the task owner and the applicant. Null when the caller is neither.
create or replace function private.application_chat_parties(p_response_id uuid)
returns table(response_id uuid, need_id uuid, requester uuid, worker uuid, response_status text, need_status text)
language sql stable security definer set search_path to 'pg_catalog' as $$
  select r.id, r.need_id, n.requester_account_id, r.worker_account_id, r.status, n.status
  from public.marketplace_responses r join public.needs n on n.id = r.need_id where r.id = p_response_id
$$;
revoke all on function private.application_chat_parties(uuid) from public, anon, authenticated;

create or replace function public.rpc_send_application_message_v1(p_response_id uuid, p_body text, p_client_message_id uuid)
returns jsonb language plpgsql security definer set search_path to 'pg_catalog' as $$
declare v_uid uuid := auth.uid(); c record; v_id uuid; v_at timestamptz; v_body text := btrim(coalesce(p_body, ''));
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_client_message_id is null then raise exception 'REQUEST_ID_REQUIRED' using errcode = '22023'; end if;
  if char_length(v_body) < 1 then raise exception 'MESSAGE_REQUIRED' using errcode = 'P0001'; end if;
  if char_length(v_body) > 2000 then raise exception 'MESSAGE_TOO_LONG' using errcode = '22001'; end if;
  select * into c from private.application_chat_parties(p_response_id);
  if not found or v_uid not in (c.requester, c.worker) then raise exception 'NOT_PARTY' using errcode = '42501'; end if;
  -- Idempotent retry of the same send.
  select id, created_at into v_id, v_at from public.application_messages
   where sender_account_id = v_uid and client_message_id = p_client_message_id;
  if found then return jsonb_build_object('messageId', v_id, 'createdAt', v_at, 'replay', true); end if;
  if c.response_status in ('WITHDRAWN', 'NOT_SELECTED', 'EXPIRED', 'STALE') or c.need_status not in ('PUBLISHED', 'SELECTION') then
    raise exception 'CHAT_CLOSED' using errcode = 'P0001';
  end if;
  if c.response_status = 'SELECTED' then raise exception 'CHAT_MOVED_TO_AGREEMENT' using errcode = 'P0001'; end if;
  if private.safety_pair_blocked(c.requester, c.worker) then raise exception 'INTERACTION_BLOCKED' using errcode = '42501'; end if;
  if v_uid = c.worker and not exists (select 1 from public.application_messages m
      where m.response_id = p_response_id and m.sender_account_id = c.requester) then
    raise exception 'REQUESTER_STARTS' using errcode = '42501';
  end if;
  insert into public.application_messages(response_id, sender_account_id, body, client_message_id)
  values (p_response_id, v_uid, v_body, p_client_message_id) returning id, created_at into v_id, v_at;
  perform private.emit_event(
    case when v_uid = c.requester then c.worker else c.requester end,
    case when v_uid = c.requester then 'WORKER' else 'REQUESTER' end,
    'MESSAGE_RECEIVED', 'RESPONSE', p_response_id, 1,
    'Nova poruka', case when v_uid = c.requester then 'Naručilac Vam je pisao o prijavi.' else 'Odgovor na Vašu poruku o prijavi.' end,
    'application_message:' || v_id::text, 'NORMAL', jsonb_build_object('message_id', v_id, 'need_id', c.need_id));
  return jsonb_build_object('messageId', v_id, 'createdAt', v_at, 'replay', false);
end $$;

create or replace function public.rpc_list_application_messages_v1(p_response_id uuid)
returns jsonb language plpgsql security definer set search_path to 'pg_catalog' as $$
declare v_uid uuid := auth.uid(); c record; v_rows jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  select * into c from private.application_chat_parties(p_response_id);
  if not found or v_uid not in (c.requester, c.worker) then raise exception 'NOT_PARTY' using errcode = '42501'; end if;
  update public.application_messages set read_at = statement_timestamp()
   where response_id = p_response_id and sender_account_id <> v_uid and read_at is null;
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'mine', m.sender_account_id = v_uid, 'body', m.body,
    'createdAt', m.created_at, 'read', m.read_at is not null) order by m.created_at, m.id), '[]'::jsonb)
    into v_rows from (select * from public.application_messages where response_id = p_response_id order by created_at desc, id desc limit 200) m;
  return jsonb_build_object('responseId', p_response_id, 'needId', c.need_id, 'role', case when v_uid = c.requester then 'REQUESTER' else 'WORKER' end,
    'open', c.response_status not in ('WITHDRAWN', 'NOT_SELECTED', 'EXPIRED', 'STALE', 'SELECTED') and c.need_status in ('PUBLISHED', 'SELECTION')
      and not private.safety_pair_blocked(c.requester, c.worker),
    'moved', c.response_status = 'SELECTED',
    'canWrite', v_uid = c.requester or exists (select 1 from public.application_messages m where m.response_id = p_response_id and m.sender_account_id = c.requester),
    'messages', v_rows);
end $$;

revoke all on function public.rpc_send_application_message_v1(uuid, text, uuid) from public, anon;
revoke all on function public.rpc_list_application_messages_v1(uuid) from public, anon;
grant execute on function public.rpc_send_application_message_v1(uuid, text, uuid) to authenticated;
grant execute on function public.rpc_list_application_messages_v1(uuid) to authenticated;
commit;
