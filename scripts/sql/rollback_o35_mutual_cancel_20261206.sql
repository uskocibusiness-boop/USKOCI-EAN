-- Rollback of o35_mutual_cancel_20261206.sql: only when the live work_trust_counts_v1 is the package post body.
-- Drops the four RPCs, the private helpers and the proposal table (its rows are only proposal states; notes live in ordinary
-- Dogovor messages, which stay), and restores the byte-exact preimage of private.work_trust_counts_v1.
do $pre$
begin
  if (select md5(prosrc) from pg_proc where oid=to_regprocedure('private.work_trust_counts_v1(uuid)')) is distinct from '566ae1afabc988227e554bc94ebb7e40'
  then raise exception 'O35_ROLLBACK_UNEXPECTED_LIVE_BODY'; end if;
end $pre$;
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
  --   reliabilityPercent = floor(100 * completed / qualifying), an integer, NULL while qualifying < 5.
  select jsonb_build_object(
    'agreed', count(a.id),
    'completed', count(a.id) filter (where a.status = 'COMPLETED'),
    'active', count(a.id) filter (where a.status = 'CONFIRMED'),
    'cancelledByWorker', count(a.id) filter (where s.side = 'WORKER'),
    'cancelledByRequester', count(a.id) filter (where s.side = 'REQUESTER'),
    'cancelledSideUnknown', count(a.id) filter (where a.status = 'CANCELLED' and s.side is null),
    'qualifying', count(a.id) filter (where a.status = 'COMPLETED' or s.side = 'WORKER'),
    'reliabilityPercent', case when count(a.id) filter (where a.status = 'COMPLETED' or s.side = 'WORKER') >= 5
      then floor(100.0 * count(a.id) filter (where a.status = 'COMPLETED')
                 / count(a.id) filter (where a.status = 'COMPLETED' or s.side = 'WORKER'))::integer end)
  from public.app_profiles p
  join public.agreements a on a.worker_account_id = p.account_id and a.worker_profile_id = p.id
  cross join lateral (select case when a.status = 'CANCELLED'
      then private.agreement_cancellation_facts_v1(a.id)->>'cancelledBy' end as side) s
  where p.id = p_profile_id and p.kind = 'WORKER';
$function$;
drop function public.rpc_agreement_mutual_cancel_v1(uuid);
drop function public.rpc_withdraw_mutual_cancel_v1(uuid);
drop function public.rpc_respond_mutual_cancel_v1(uuid,boolean);
drop function public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid);
drop function private.mutual_cancel_settle_v1(uuid);
drop function private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid);
drop function private.mutual_cancel_effective_status_v1(private.agreement_mutual_cancellations_v1);
drop table private.agreement_mutual_cancellations_v1;
do $post$
begin
  if (select md5(prosrc) from pg_proc where oid=to_regprocedure('private.work_trust_counts_v1(uuid)')) is distinct from 'b5a39dfa80fe43990c264205edd0ed06'
  or to_regclass('private.agreement_mutual_cancellations_v1') is not null then raise exception 'O35_ROLLBACK_POSTFLIGHT'; end if;
end $post$;
