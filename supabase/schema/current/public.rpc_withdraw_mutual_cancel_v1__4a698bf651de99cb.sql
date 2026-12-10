CREATE OR REPLACE FUNCTION public.rpc_withdraw_mutual_cancel_v1(p_proposal_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
$function$
