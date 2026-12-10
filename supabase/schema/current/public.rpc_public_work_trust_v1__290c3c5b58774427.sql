CREATE OR REPLACE FUNCTION public.rpc_public_work_trust_v1(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_profile public.app_profiles;
  v_self boolean;
  v_mode text;
  v_open boolean;
  c jsonb;
begin
  -- PROFILE-TRUST (2026-10-07): the trust block of ONE worker profile ("Uskocer" face), keyed by the PUBLIC profile id like
  -- public.rpc_get_public_profile (the client holds a profile id on the public profile sheet and on every candidate card, never
  -- another person's account id). The gate stack of rpc_get_public_profile, in the same order and with the same safe failure
  -- (null = nothing here): an ACTIVE WORKER profile only, a closure-restricted viewer or subject, a blocked pair, another world.
  -- completedCount has exactly the exposure of the public profile's completedCount. agreedCount, reliabilityPercent and
  -- memberSince follow the owner's open privacy decision (private.profile_trust_visibility_v1(), default OWN_ONLY): only the
  -- person themself reads them until the row says PUBLIC. agreedCount is gated with them because agreedCount - completedCount
  -- would otherwise show how many Dogovori did not end in completion.
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if p_profile_id is null then raise exception 'PROFILE_ID_REQUIRED' using errcode = '22023'; end if;
  select p.* into v_profile from public.app_profiles p
   where p.id = p_profile_id and p.profile_status = 'ACTIVE' and p.kind = 'WORKER';
  if not found then return null; end if;
  if private.closure_account_restricted(v_actor) or private.closure_account_restricted(v_profile.account_id) then return null; end if;
  if private.safety_pair_blocked(v_actor, v_profile.account_id) then return null; end if;
  if not private.accounts_same_world(v_actor, v_profile.account_id) then return null; end if;
  v_self := v_profile.account_id = v_actor;
  v_mode := private.profile_trust_visibility_v1();
  v_open := v_self or v_mode = 'PUBLIC';
  c := private.work_trust_counts_v1(v_profile.id);
  return jsonb_build_object(
    'schema', 'PUBLIC_WORK_TRUST_V1',
    'profileId', v_profile.id,
    'role', 'WORKER',
    'self', v_self,
    'visibility', v_mode,
    'completedCount', (c->>'completed')::bigint,
    'agreedCount', case when v_open then (c->>'agreed')::bigint end,
    'reliabilityPercent', case when v_open then (c->>'reliabilityPercent')::integer end,
    'reliabilityState', case when not v_open then 'HIDDEN' when c->>'reliabilityPercent' is null then 'TOO_FEW' else 'AVAILABLE' end,
    'reliabilityMinimum', 5,
    'memberSince', case when v_open then to_char(date_trunc('month', v_profile.created_at at time zone 'Europe/Belgrade'), 'YYYY-MM-DD') end,
    'definition', 'WORK_TRUST_V1',
    'authoritative', true);
end;
$function$
