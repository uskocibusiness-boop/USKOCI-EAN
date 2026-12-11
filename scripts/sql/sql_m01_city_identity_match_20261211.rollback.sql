-- SQL-M01 rollback. Use only before any confirmed Need locality identity is
-- written; otherwise preserve the identity and prepare a data-aware reversal.
BEGIN;
DO $preflight$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
      WHERE table_schema='public' AND table_name='need_sensitive'
        AND column_name='start_locality_source_ref')
    OR position('v_city_identity_hit' IN pg_get_functiondef(
      'private.worker_need_geo_area_v1(public.needs,public.app_profiles)'::regprocedure))=0
    OR EXISTS (SELECT 1 FROM public.need_sensitive
      WHERE start_locality_source_ref IS NOT NULL)
  THEN RAISE EXCEPTION 'SQL_M01_ROLLBACK_UNSAFE'; END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1(n public.needs, p public.app_profiles, OUT area boolean, OUT dist numeric, OUT radius numeric)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_saved_areas jsonb; pref public.worker_match_preferences;
begin
  -- The place part of worker_need_fit_v1, unchanged: the worker's saved areas when there are any, otherwise the legacy
  -- profile point and radius, or the same city in the same country.
  v_saved_areas:=private.worker_saved_areas_v1(p.account_id);
  if jsonb_array_length(v_saved_areas)>0 then
    radius:=null; dist:=null;
    area:=private.worker_area_fit_v1(v_saved_areas,n.execution_location_mode,n.task_country_code,n.approximate_city,n.approximate_lat,n.approximate_lng);
  else
    radius:=private.effective_radius_km(p.radius_km);
    select * into pref from public.worker_match_preferences where worker_profile_id=p.id;
    dist:=private.haversine_km(n.approximate_lat,n.approximate_lng,pref.approximate_lat,pref.approximate_lng);
    area:=coalesce(case when dist is not null then dist<=radius
      else n.task_country_code is not null
        and n.task_country_code=p.operating_country_code
        and btrim(coalesce(n.approximate_city,''))<>'' and lower(coalesce(n.approximate_city,''))=lower(coalesce(p.city,'')) end,false);
  end if;
end;
$function$;

ALTER TABLE public.need_sensitive DROP CONSTRAINT need_sensitive_start_locality_source_ref_valid;
ALTER TABLE public.need_sensitive DROP COLUMN start_locality_source_ref;
COMMIT;
