-- O-35 (owner, 06.12.2026): a Dogovor can end BY AGREEMENT. One side proposes a mutual end (an optional note); the other side
-- accepts or declines within 48 hours. Accepted, the Dogovor is cancelled through the existing single writer
-- public.rpc_cancel_agreement(uuid,text) (unchanged: same locks, same cleanup, same AGREEMENT_CANCELLED event, same O-31 finality:
-- the worker cannot apply to that task again), and the mutual end does NOT count against reliability.
-- One-sided cancellation is unchanged and still asks for a reason.
--
-- What this adds:
--   private.agreement_mutual_cancellations_v1   one row per proposal: ids, state and times only. NO free text: the note is the
--                                                proposer's own ordinary Dogovor message (already covered by message export and
--                                                sender closure redaction), linked by message_id.
--   public.rpc_propose_mutual_cancel_v1          party, Dogovor CONFIRMED and execution CONFIRMED (not after "done"), not
--                                                blocked/closing, one open proposal per Dogovor, idempotent per (account, key).
--   public.rpc_respond_mutual_cancel_v1          the other party only; answers with the proposal's state (replay-safe).
--   public.rpc_withdraw_mutual_cancel_v1         the proposer only.
--   public.rpc_agreement_mutual_cancel_v1        read for the two parties: the latest proposal and whether one can be made.
--   private.work_trust_counts_v1 (replaced)       a Dogovor ended by an ACCEPTED mutual proposal has no side: it is neither
--                                                "cancelled by worker" (reliability) nor "side unknown"; new internal key
--                                                cancelledMutually. The public/own readers pick their keys, so their output
--                                                shape (exact-keys clients) is unchanged.
-- An open proposal is settled lazily: past 48 h it is EXPIRED; once the Dogovor is no longer CONFIRMED, its terms version moved,
-- or the worker marked the work done, it is SUPERSEDED. No Cron. Notifications reuse EXECUTION_STATE_CHANGED (category
-- "execution", push copy "Status Dogovora je promenjen") so no event-type constraint, push copy or old APK changes.
-- R10: no sealed body changes; a new private table changes closure_schema_digest_v5_139 (recorded, not pinned, as WI-39).
-- STATUS: APPLIED on DEV 2026-12-06 (migration o35_mutual_cancel_20261206, version 20261206130748, ledger 433->434). Readback: all 8
-- function bodies md5(prosrc) equal to the PGlite run of this file (work_trust 566ae1af, propose 25607a4d, respond 4c6e8c6b, withdraw
-- c699ab6f, read dac63277, effective 48134358, receipt 7a05de1d, settle d02cdc80); ACLs as granted; authenticated has no table access.
-- Rolled-back proof on a real CONFIRMED Dogovor: propose PENDING (2 deliveries) -> requester reads PENDING -> accept -> CANCELLED;
-- trust cancelledMutually 0->1, cancelledByWorker 0, qualifying unchanged; nothing left behind.
do $pre$
begin
  if private.data_export_policy_binding() is not null or private.closure_binding_v5() is not null
  or private.closure_erasure_binding_v5() is not null or private.retention_execution_binding() is not null
  or private.retention_ai_source_ready() then raise exception 'O35_PREFLIGHT_GATES_OPEN'; end if;
  if to_regclass('private.agreement_mutual_cancellations_v1') is not null
  or to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)') is not null
  or to_regprocedure('public.rpc_respond_mutual_cancel_v1(uuid,boolean)') is not null
  or to_regprocedure('public.rpc_withdraw_mutual_cancel_v1(uuid)') is not null
  or to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)') is not null
  then raise exception 'O35_PREFLIGHT_UNEXPECTED_STATE'; end if;
  if (select md5(prosrc) from pg_proc where oid=to_regprocedure('private.work_trust_counts_v1(uuid)')) is distinct from 'b5a39dfa80fe43990c264205edd0ed06'
  or (select md5(prosrc) from pg_proc where oid=to_regprocedure('public.rpc_cancel_agreement(uuid,text)')) is distinct from '29b0b95ac244274ab69d59f210c51107'
  or (select md5(prosrc) from pg_proc where oid=to_regprocedure('public.rpc_cancel_agreement(uuid,text,integer)')) is distinct from '0ab37a38b54582bc431ee822794906d3'
  or (select md5(prosrc) from pg_proc where oid=to_regprocedure('private.agreement_terms_current_v1(uuid,integer)')) is distinct from '8de4599cf0f7e69663a4b8e2c7b48868'
  or (select md5(prosrc) from pg_proc where oid=to_regprocedure('private.agreement_cancellation_facts_v1(uuid)')) is distinct from 'ec935f3da29105d0308f9952f9acd58f'
  or (select proacl::text from pg_proc where oid=to_regprocedure('private.work_trust_counts_v1(uuid)')) is distinct from '{postgres=X/postgres}'
  then raise exception 'O35_PREFLIGHT_DRIFT'; end if;
end $pre$;

create table private.agreement_mutual_cancellations_v1(
  id uuid primary key default gen_random_uuid(),
  agreement_id uuid not null references public.agreements(id) on delete cascade,
  agreement_version integer not null check (agreement_version >= 1),
  proposer_account_id uuid not null,
  responder_account_id uuid not null,
  client_request_id uuid not null,
  message_id uuid references public.agreement_messages(id) on delete set null,
  status text not null default 'PENDING' check (status in ('PENDING','ACCEPTED','DECLINED','WITHDRAWN','EXPIRED','SUPERSEDED')),
  created_at timestamptz not null default statement_timestamp(),
  expires_at timestamptz not null,
  responded_at timestamptz,
  constraint agreement_mutual_cancellations_v1_parties check (proposer_account_id <> responder_account_id),
  constraint agreement_mutual_cancellations_v1_window check (expires_at = created_at + interval '48 hours'),
  constraint agreement_mutual_cancellations_v1_settled check ((status = 'PENDING') = (responded_at is null)),
  constraint agreement_mutual_cancellations_v1_request unique (proposer_account_id, client_request_id)
);
create unique index agreement_mutual_cancellations_v1_one_open on private.agreement_mutual_cancellations_v1(agreement_id) where status = 'PENDING';
create index agreement_mutual_cancellations_v1_latest on private.agreement_mutual_cancellations_v1(agreement_id, created_at desc);
alter table private.agreement_mutual_cancellations_v1 enable row level security;
revoke all on table private.agreement_mutual_cancellations_v1 from public, anon, authenticated;

-- What an open row IS right now, without writing: EXPIRED past its window; SUPERSEDED once the Dogovor it was made for is not the
-- same live Dogovor (not CONFIRMED, another terms version, or the worker already said the work is done).
create function private.mutual_cancel_effective_status_v1(m private.agreement_mutual_cancellations_v1)
returns text language sql stable security definer set search_path = pg_catalog as $function$
  select case when m.status <> 'PENDING' then m.status
    when not exists (select 1 from public.agreements a join public.agreement_execution x on x.agreement_id = a.id
                      where a.id = m.agreement_id and a.status = 'CONFIRMED' and a.current_version = m.agreement_version
                        and x.state = 'CONFIRMED') then 'SUPERSEDED'
    when statement_timestamp() >= m.expires_at then 'EXPIRED'
    else 'PENDING' end;
$function$;
revoke all on function private.mutual_cancel_effective_status_v1(private.agreement_mutual_cancellations_v1) from public, anon, authenticated;

create function private.mutual_cancel_receipt_v1(m private.agreement_mutual_cancellations_v1, p_uid uuid)
returns jsonb language sql stable security definer set search_path = pg_catalog as $function$
  select jsonb_build_object('schema', 'MUTUAL_CANCEL_V1', 'proposalId', m.id, 'agreementId', m.agreement_id,
    'agreementVersion', m.agreement_version, 'status', private.mutual_cancel_effective_status_v1(m),
    'proposedByMe', m.proposer_account_id = p_uid, 'createdAt', m.created_at, 'expiresAt', m.expires_at,
    'respondedAt', m.responded_at,
    -- The proposer's note, as long as their own message still carries it (a closure replaces a closing sender's text).
    'note', (select nullif(substr(msg.body, char_length(x.prefix) + 1), '')
               from public.agreement_messages msg, (select 'Predlažem sporazumni prekid Dogovora. Napomena: '::text as prefix) x
              where msg.id = m.message_id and left(msg.body, char_length(x.prefix)) = x.prefix));
$function$;
revoke all on function private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid) from public, anon, authenticated;

-- Writes the lazy settlement of the Dogovor's open row (callers hold the Need and Agreement locks).
create function private.mutual_cancel_settle_v1(p_agreement_id uuid)
returns void language plpgsql security definer set search_path = pg_catalog as $function$
declare m private.agreement_mutual_cancellations_v1; v text;
begin
  select * into m from private.agreement_mutual_cancellations_v1 where agreement_id = p_agreement_id and status = 'PENDING' for update;
  if not found then return; end if;
  v := private.mutual_cancel_effective_status_v1(m);
  if v <> 'PENDING' then
    update private.agreement_mutual_cancellations_v1 set status = v, responded_at = statement_timestamp() where id = m.id;
  end if;
end
$function$;
revoke all on function private.mutual_cancel_settle_v1(uuid) from public, anon, authenticated;

create function public.rpc_propose_mutual_cancel_v1(p_agreement_id uuid, p_expected_terms_version integer, p_note text, p_client_request_id uuid)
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
$function$;

create function public.rpc_respond_mutual_cancel_v1(p_proposal_id uuid, p_accept boolean)
returns jsonb language plpgsql security definer set search_path = pg_catalog as $function$
declare
  uid uuid := auth.uid();
  m private.agreement_mutual_cancellations_v1;
  a public.agreements%rowtype;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_proposal_id is null or p_accept is null then raise exception 'INVALID_MUTUAL_CANCEL' using errcode = '22023'; end if;
  select * into m from private.agreement_mutual_cancellations_v1 where id = p_proposal_id;
  if not found or uid not in (m.proposer_account_id, m.responder_account_id) then
    raise exception 'MUTUAL_CANCEL_NOT_FOUND' using errcode = 'P0002'; end if;
  if uid <> m.responder_account_id then raise exception 'NOT_RESPONDER' using errcode = '42501'; end if;
  perform 1 from public.needs n where n.id = (select need_id from public.agreements where id = m.agreement_id) for update;
  select * into a from public.agreements where id = m.agreement_id for update;
  perform private.mutual_cancel_settle_v1(a.id);
  select * into m from private.agreement_mutual_cancellations_v1 where id = p_proposal_id for update;
  -- Not open any more (answered, withdrawn, expired, superseded): the state is the answer; the client compares it.
  if m.status <> 'PENDING' then return private.mutual_cancel_receipt_v1(m, uid); end if;
  update private.agreement_mutual_cancellations_v1 set status = case when p_accept then 'ACCEPTED' else 'DECLINED' end,
    responded_at = statement_timestamp() where id = m.id returning * into m;
  if p_accept then
    -- The one cancellation writer: the responder is its caller, so the event goes to the proposer ("Saradnja je otkazana").
    perform public.rpc_cancel_agreement(a.id, 'Sporazumni prekid, na predlog druge strane.');
  else
    if not private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
    and not private.closure_account_restricted(a.requester_account_id) and not private.closure_account_restricted(a.worker_account_id) then
      insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, body)
      values (a.id, a.current_version, uid, 'Ne prihvatam sporazumni prekid. Dogovor ostaje na snazi.');
    end if;
    perform private.emit_event(m.proposer_account_id, case when m.proposer_account_id = a.worker_account_id then 'WORKER' else 'REQUESTER' end,
      'EXECUTION_STATE_CHANGED', 'AGREEMENT', a.id, a.current_version,
      'Sporazumni prekid nije prihvaćen', 'Dogovor ostaje na snazi.',
      'agreement-mutual-cancel-declined:' || m.id::text, 'NORMAL', '{}'::jsonb, null);
  end if;
  return private.mutual_cancel_receipt_v1(m, uid);
end
$function$;

create function public.rpc_withdraw_mutual_cancel_v1(p_proposal_id uuid)
returns jsonb language plpgsql security definer set search_path = pg_catalog as $function$
declare
  uid uuid := auth.uid();
  m private.agreement_mutual_cancellations_v1;
  a public.agreements%rowtype;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_proposal_id is null then raise exception 'INVALID_MUTUAL_CANCEL' using errcode = '22023'; end if;
  select * into m from private.agreement_mutual_cancellations_v1 where id = p_proposal_id;
  if not found or uid not in (m.proposer_account_id, m.responder_account_id) then
    raise exception 'MUTUAL_CANCEL_NOT_FOUND' using errcode = 'P0002'; end if;
  if uid <> m.proposer_account_id then raise exception 'NOT_PROPOSER' using errcode = '42501'; end if;
  perform 1 from public.needs n where n.id = (select need_id from public.agreements where id = m.agreement_id) for update;
  select * into a from public.agreements where id = m.agreement_id for update;
  perform private.mutual_cancel_settle_v1(a.id);
  select * into m from private.agreement_mutual_cancellations_v1 where id = p_proposal_id for update;
  if m.status <> 'PENDING' then return private.mutual_cancel_receipt_v1(m, uid); end if;
  update private.agreement_mutual_cancellations_v1 set status = 'WITHDRAWN', responded_at = statement_timestamp()
   where id = m.id returning * into m;
  -- The other side is not asked any more: an undelivered notice about it is not sent.
  update public.notification_deliveries set state = 'EXPIRED'
   where dedupe_key in ('agreement-mutual-cancel:' || m.id::text || ':in_app', 'agreement-mutual-cancel:' || m.id::text || ':push')
     and state in ('CREATED','QUEUED','FAILED_RETRYABLE');
  if not private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
  and not private.closure_account_restricted(a.requester_account_id) and not private.closure_account_restricted(a.worker_account_id) then
    insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, body)
    values (a.id, a.current_version, uid, 'Povlačim predlog za sporazumni prekid.');
  end if;
  return private.mutual_cancel_receipt_v1(m, uid);
end
$function$;

create function public.rpc_agreement_mutual_cancel_v1(p_agreement_id uuid)
returns jsonb language plpgsql stable security definer set search_path = pg_catalog as $function$
declare
  uid uuid := auth.uid();
  a public.agreements%rowtype;
  m private.agreement_mutual_cancellations_v1;
  v_latest jsonb;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if private.closure_account_restricted(uid) then raise exception 'ACCOUNT_CLOSING' using errcode = '42501'; end if;
  select * into a from public.agreements where id = p_agreement_id;
  -- Not the caller's Dogovor (or none): nothing to say, and nothing revealed.
  if not found or uid not in (a.requester_account_id, a.worker_account_id) then return null; end if;
  select * into m from private.agreement_mutual_cancellations_v1 where agreement_id = a.id order by created_at desc, id desc limit 1;
  if found then v_latest := private.mutual_cancel_receipt_v1(m, uid); end if;
  return jsonb_build_object('schema', 'AGREEMENT_MUTUAL_CANCEL_V1', 'agreementId', a.id, 'latest', v_latest,
    'canPropose', a.status = 'CONFIRMED'
      and exists (select 1 from public.agreement_execution x where x.agreement_id = a.id and x.state = 'CONFIRMED')
      and not private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
      and not private.closure_account_restricted(a.requester_account_id) and not private.closure_account_restricted(a.worker_account_id)
      and coalesce(v_latest->>'status', '') <> 'PENDING',
    'asOf', statement_timestamp(), 'authoritative', true);
end
$function$;

revoke all on function public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid) from public, anon;
revoke all on function public.rpc_respond_mutual_cancel_v1(uuid,boolean) from public, anon;
revoke all on function public.rpc_withdraw_mutual_cancel_v1(uuid) from public, anon;
revoke all on function public.rpc_agreement_mutual_cancel_v1(uuid) from public, anon;
grant execute on function public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid) to authenticated, service_role;
grant execute on function public.rpc_respond_mutual_cancel_v1(uuid,boolean) to authenticated, service_role;
grant execute on function public.rpc_withdraw_mutual_cancel_v1(uuid) to authenticated, service_role;
grant execute on function public.rpc_agreement_mutual_cancel_v1(uuid) to authenticated, service_role;

CREATE OR REPLACE FUNCTION private.work_trust_counts_v1(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- PROFILE-TRUST (2026-10-07), definition WORK_TRUST_V1, the worker side of ONE worker profile:
  --   agreed     every Dogovor of the profile as worker (any status);
  --   completed  status COMPLETED: the same set as completedCount of public.rpc_get_public_profile (worker_profile_id = the
  --              profile; the worker_account_id condition is the index path and selects the same rows, a profile belongs to one account);
  --   qualifying completed + cancelled by the WORKER (the side recorded for the cancellation, private.agreement_cancellation_facts_v1).
  --              A Dogovor exists only once it is binding (it is created CONFIRMED when the requester selects the application), so every
  --              cancellation by the worker counts. Cancelled by the requester, a cancellation whose side is not recorded (null),
  --              open (CONFIRMED, incl. the worker said done) and legacy SUPERSEDED Dogovori do not count, neither way;
  --   O-35 (06.12.2026) a Dogovor ended by an ACCEPTED mutual proposal has no side: it counts in cancelledMutually only, never
  --              against reliability and never as "side unknown";
  --   reliabilityPercent = floor(100 * completed / qualifying), an integer, NULL while qualifying < 5.
  select jsonb_build_object(
    'agreed', count(a.id),
    'completed', count(a.id) filter (where a.status = 'COMPLETED'),
    'active', count(a.id) filter (where a.status = 'CONFIRMED'),
    'cancelledByWorker', count(a.id) filter (where s.side = 'WORKER'),
    'cancelledByRequester', count(a.id) filter (where s.side = 'REQUESTER'),
    'cancelledSideUnknown', count(a.id) filter (where a.status = 'CANCELLED' and not s.mutual and s.side is null),
    'cancelledMutually', count(a.id) filter (where s.mutual),
    'qualifying', count(a.id) filter (where a.status = 'COMPLETED' or s.side = 'WORKER'),
    'reliabilityPercent', case when count(a.id) filter (where a.status = 'COMPLETED' or s.side = 'WORKER') >= 5
      then floor(100.0 * count(a.id) filter (where a.status = 'COMPLETED')
                 / count(a.id) filter (where a.status = 'COMPLETED' or s.side = 'WORKER'))::integer end)
  from public.app_profiles p
  join public.agreements a on a.worker_account_id = p.account_id and a.worker_profile_id = p.id
  cross join lateral (select a.status = 'CANCELLED' and exists (select 1 from private.agreement_mutual_cancellations_v1 mc
      where mc.agreement_id = a.id and mc.status = 'ACCEPTED') as mutual) mm
  cross join lateral (select mm.mutual, case when a.status = 'CANCELLED' and not mm.mutual
      then private.agreement_cancellation_facts_v1(a.id)->>'cancelledBy' end as side) s
  where p.id = p_profile_id and p.kind = 'WORKER';
$function$;

do $post$
declare v_acl text;
begin
  for v_acl in select coalesce(proacl::text, '') from pg_proc where oid in (
    to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)'), to_regprocedure('public.rpc_respond_mutual_cancel_v1(uuid,boolean)'),
    to_regprocedure('public.rpc_withdraw_mutual_cancel_v1(uuid)'), to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) loop
    if v_acl is distinct from '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' then
      raise exception 'O35_POSTFLIGHT_ACL: %', v_acl; end if;
  end loop;
  if (select count(*) from pg_proc where oid in (to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)'),
    to_regprocedure('public.rpc_respond_mutual_cancel_v1(uuid,boolean)'), to_regprocedure('public.rpc_withdraw_mutual_cancel_v1(uuid)'),
    to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)'))) <> 4
  or (select md5(prosrc) from pg_proc where oid=to_regprocedure('public.rpc_cancel_agreement(uuid,text)')) is distinct from '29b0b95ac244274ab69d59f210c51107'
  or (select md5(prosrc) from pg_proc where oid=to_regprocedure('private.work_trust_counts_v1(uuid)')) is distinct from '566ae1afabc988227e554bc94ebb7e40'
  or (select proacl::text from pg_proc where oid=to_regprocedure('private.work_trust_counts_v1(uuid)')) is distinct from '{postgres=X/postgres}'
  or has_table_privilege('authenticated', 'private.agreement_mutual_cancellations_v1', 'select')
  or private.retention_ai_source_ready() then raise exception 'O35_POSTFLIGHT_MISMATCH'; end if;
end $post$;
