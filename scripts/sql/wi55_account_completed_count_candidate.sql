-- SOURCE-ONLY candidate. Not applied to DEV or PROD.
-- WI-55: public completedCount is one account-wide count across both roles, as the account rating already is.
-- Only the existing public RPC changes. Batch public profiles call this same RPC.
-- WORK_TRUST_V1 counts stay worker-specific because agreed/reliability describe worker performance.
-- Preimage is the applied WI-55 DEV definition; verify the live catalog before any future application.
DO $wi55_account_preflight$
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('public.rpc_get_public_profile(uuid)'))) IS DISTINCT FROM 'f5a223892782370b4ec7a12fb9e23b62'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}'
  THEN RAISE EXCEPTION 'WI55_ACCOUNT_COMPLETED_PREIMAGE_DRIFT'; END IF;
END
$wi55_account_preflight$;
CREATE OR REPLACE FUNCTION public.rpc_get_public_profile(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_profile public.app_profiles;
  v_completed bigint := 0;
  v_reputation jsonb;
begin
  if v_actor is null then
    raise exception 'AUTH_REQUIRED' using errcode = '42501';
  end if;

  if p_profile_id is null then
    raise exception 'PROFILE_ID_REQUIRED' using errcode = '22023';
  end if;

  select p.*
  into v_profile
  from public.app_profiles p
  where p.id = p_profile_id
    and p.profile_status = 'ACTIVE'
    and p.kind in ('REQUESTER', 'WORKER');

  if not found then
    return null;
  end if;

  if private.closure_account_restricted(v_actor) or private.closure_account_restricted(v_profile.account_id) then return null; end if;
  if private.safety_pair_blocked(v_actor,v_profile.account_id) then return null; end if;
  if not private.accounts_same_world(v_actor, v_profile.account_id) then return null; end if;
  select count(*)
  into v_completed
  from (
    select a.id
    from public.agreements a
    join public.app_profiles p on p.id = a.requester_profile_id
    where p.account_id = v_profile.account_id and a.status = 'COMPLETED'
    union
    select a.id
    from public.agreements a
    join public.app_profiles p on p.id = a.worker_profile_id
    where p.account_id = v_profile.account_id and a.status = 'COMPLETED'
  ) completed;

  v_reputation:=private.account_reputation(v_profile.account_id);
  return jsonb_build_object(
    'profileId', v_profile.id,
    'role', v_profile.kind,
    'displayName', nullif(btrim(v_profile.display_name), ''),
    'avatarPath', v_profile.avatar_path,
    'city', null::text,
    'publicSummary', jsonb_build_object(
      'headline', case when v_profile.kind = 'WORKER' then nullif(btrim(v_profile.headline), '') else null end,
      'bio', case when v_profile.kind = 'WORKER' then nullif(btrim(v_profile.bio), '') else null end
    ),
    'trust', jsonb_build_object(
      'ratingAverage', v_reputation->'averageRating',
      'reviewCount', v_reputation->'reviewCount',
      'completedCount', v_completed,
      'identityVerified', false,
      'ratingAvailable', (v_reputation->>'reviewCount')::bigint>0,
      'reviewsAvailable', true,
      'identityVerificationAvailable', false
    )
  );
end;
$function$;
DO $wi55_account_postflight$
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('public.rpc_get_public_profile(uuid)'))) IS DISTINCT FROM '405db4979ab9144acb1c57428c6f2916'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}'
  THEN RAISE EXCEPTION 'WI55_ACCOUNT_COMPLETED_POSTIMAGE_DRIFT'; END IF;
END
$wi55_account_postflight$;
