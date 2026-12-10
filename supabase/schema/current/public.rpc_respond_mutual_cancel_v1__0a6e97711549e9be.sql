CREATE OR REPLACE FUNCTION public.rpc_respond_mutual_cancel_v1(p_proposal_id uuid, p_accept boolean)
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
$function$
