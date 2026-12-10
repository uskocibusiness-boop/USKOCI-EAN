CREATE OR REPLACE FUNCTION public.discovery_for_me_state_v1()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- DISCOVERY-ZAMENE (owner 2026-10-07): may "Za mene" run for the caller, and where is the caller's circle? One jsonb document:
  -- state ACTIVE, NOT_ACTIVE, MISSING or AUTH_REQUIRED, and (when the worker has an approximate point) lat, lng and radiusKm.
  select case when auth.uid() is null then jsonb_build_object('state','AUTH_REQUIRED')
    else coalesce((select jsonb_build_object('state',case when p.profile_status='ACTIVE' then 'ACTIVE' else 'NOT_ACTIVE' end,
        'lat',pref.approximate_lat,'lng',pref.approximate_lng,'radiusKm',private.effective_radius_km(p.radius_km))
      from public.app_profiles p left join public.worker_match_preferences pref on pref.worker_profile_id=p.id
      where p.account_id=auth.uid() and p.kind='WORKER'),jsonb_build_object('state','MISSING')) end;
$function$
