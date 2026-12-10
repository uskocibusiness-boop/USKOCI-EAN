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
$function$
