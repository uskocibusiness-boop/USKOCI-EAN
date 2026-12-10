CREATE OR REPLACE FUNCTION public.rpc_agreement_mutual_cancel_v1(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
$function$
