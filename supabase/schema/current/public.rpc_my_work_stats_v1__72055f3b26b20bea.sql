CREATE OR REPLACE FUNCTION public.rpc_my_work_stats_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_profile public.app_profiles;
  v_sent bigint;
  c jsonb;
begin
  -- PROFILE-TRUST (2026-10-07): the CALLER's own work funnel "Poslate prijave -> Dogovoreno -> Zavrseno" and reliability (same
  -- definition WORK_TRUST_V1 as the public trust read). No parameter: it can only ever answer for the caller. The number of
  -- applications is never part of any public read. applicationsSent = every application of the caller's worker profile that
  -- left the draft state (submitted, viewed, selected, not selected, withdrawn, expired, stale), any kind.
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if private.closure_account_restricted(v_actor) then raise exception 'ACCOUNT_CLOSING' using errcode = '42501'; end if;
  select p.* into v_profile from public.app_profiles p where p.account_id = v_actor and p.kind = 'WORKER';
  if not found then
    return jsonb_build_object('schema', 'MY_WORK_STATS_V1', 'hasWorkerProfile', false, 'profileId', null, 'profileStatus', null,
      'applicationsSent', 0, 'agreementsMade', 0, 'agreementsCompleted', 0, 'agreementsActive', 0,
      'cancelledByMe', 0, 'cancelledByRequester', 0, 'cancelledSideUnknown', 0,
      'reliabilityPercent', null, 'reliabilityState', 'TOO_FEW', 'reliabilityMinimum', 5, 'memberSince', null,
      'definition', 'WORK_TRUST_V1', 'asOf', statement_timestamp(), 'authoritative', true);
  end if;
  select count(*) into v_sent from public.marketplace_responses r
   where r.worker_account_id = v_actor and r.worker_profile_id = v_profile.id and r.status <> 'DRAFT';
  c := private.work_trust_counts_v1(v_profile.id);
  return jsonb_build_object(
    'schema', 'MY_WORK_STATS_V1',
    'hasWorkerProfile', true,
    'profileId', v_profile.id,
    'profileStatus', v_profile.profile_status,
    'applicationsSent', v_sent,
    'agreementsMade', (c->>'agreed')::bigint,
    'agreementsCompleted', (c->>'completed')::bigint,
    'agreementsActive', (c->>'active')::bigint,
    'cancelledByMe', (c->>'cancelledByWorker')::bigint,
    'cancelledByRequester', (c->>'cancelledByRequester')::bigint,
    'cancelledSideUnknown', (c->>'cancelledSideUnknown')::bigint,
    'reliabilityPercent', (c->>'reliabilityPercent')::integer,
    'reliabilityState', case when c->>'reliabilityPercent' is null then 'TOO_FEW' else 'AVAILABLE' end,
    'reliabilityMinimum', 5,
    'memberSince', to_char(date_trunc('month', v_profile.created_at at time zone 'Europe/Belgrade'), 'YYYY-MM-DD'),
    'definition', 'WORK_TRUST_V1',
    'asOf', statement_timestamp(),
    'authoritative', true);
end;
$function$
