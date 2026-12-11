-- SQL-M01, SOURCE ONLY. Do not apply until the confirmed Need location writer
-- supplies a server-attested locality OSM identity for the start slot.
-- Existing test Need rows remain on the historical city-name path meanwhile.
BEGIN;

DO $preflight$
BEGIN
  IF md5(pg_get_functiondef('private.worker_need_geo_area_v1(public.needs,public.app_profiles)'::regprocedure))
       IS DISTINCT FROM '6b398ddc9ff8f206b03c27c28d08133c'
    OR md5(pg_get_functiondef('private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)'::regprocedure))
       IS DISTINCT FROM '315de4756f9c5f43e107142d84761296'
    OR EXISTS (SELECT 1 FROM information_schema.columns
       WHERE table_schema='public' AND table_name='need_sensitive'
         AND column_name='start_locality_source_ref')
  THEN RAISE EXCEPTION 'SQL_M01_PREIMAGE_CHANGED'; END IF;
END $preflight$;

-- This is private Need evidence, not a second public location or a name-based
-- inference. The confirmed-pin writer must set/clear it atomically with the
-- authoritative start slot and bind it to the current Need revision.
ALTER TABLE public.need_sensitive ADD COLUMN start_locality_source_ref text;
ALTER TABLE public.need_sensitive ADD CONSTRAINT need_sensitive_start_locality_source_ref_valid
  CHECK (start_locality_source_ref IS NULL OR
    start_locality_source_ref ~ '^osm:(node|way|relation):[1-9][0-9]{0,19}$');

CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1(
  n public.needs, p public.app_profiles,
  OUT area boolean, OUT dist numeric, OUT radius numeric)
RETURNS record LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_saved_areas jsonb;
  v_identity_areas jsonb;
  v_city_identity_hit boolean;
  v_other_area_hit boolean;
  v_start_locality_ref text;
  pref public.worker_match_preferences;
BEGIN
  SELECT s.start_locality_source_ref INTO v_start_locality_ref
    FROM public.need_sensitive s WHERE s.need_id=n.id;
  v_saved_areas:=private.worker_saved_areas_v1(p.account_id);
  IF jsonb_array_length(v_saved_areas)>0 THEN
    radius:=NULL; dist:=NULL;
    IF v_start_locality_ref IS NOT NULL THEN
      -- COUNTRY/REGION/RADIUS keep their established semantics. CITY compares
      -- the provider object, never a spelling or an invented distance cutoff.
      SELECT EXISTS (
        SELECT 1 FROM jsonb_array_elements(v_saved_areas) AS a(value)
        WHERE a.value->>'kind'='CITY'
          AND a.value->>'sourceRef'=v_start_locality_ref
      ) INTO v_city_identity_hit;
      SELECT coalesce(jsonb_agg(a.value),'[]'::jsonb) INTO v_identity_areas
        FROM jsonb_array_elements(v_saved_areas) AS a(value)
       WHERE a.value->>'kind'<>'CITY';
      v_other_area_hit:=private.worker_area_fit_v1(v_identity_areas,
        n.execution_location_mode,n.task_country_code,n.approximate_city,
        n.approximate_lat,n.approximate_lng);
      area:=CASE WHEN n.execution_location_mode='REMOTE' THEN NULL
        WHEN n.task_country_code IS DISTINCT FROM 'RS'
          OR n.execution_location_mode NOT IN
            ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN FALSE
        ELSE v_city_identity_hit OR coalesce(v_other_area_hit,FALSE) END;
    ELSE
      area:=private.worker_area_fit_v1(v_saved_areas,n.execution_location_mode,
        n.task_country_code,n.approximate_city,n.approximate_lat,n.approximate_lng);
    END IF;
  ELSE
    radius:=private.effective_radius_km(p.radius_km);
    SELECT * INTO pref FROM public.worker_match_preferences
      WHERE worker_profile_id=p.id;
    dist:=private.haversine_km(n.approximate_lat,n.approximate_lng,
      pref.approximate_lat,pref.approximate_lng);
    area:=coalesce(CASE WHEN dist IS NOT NULL THEN dist<=radius
      ELSE v_start_locality_ref IS NULL
        AND n.task_country_code IS NOT NULL
        AND n.task_country_code=p.operating_country_code
        AND btrim(coalesce(n.approximate_city,''))<>''
        AND lower(coalesce(n.approximate_city,''))=lower(coalesce(p.city,'')) END,FALSE);
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION private.worker_need_geo_area_v1(public.needs,public.app_profiles)
  FROM PUBLIC, anon, authenticated;
COMMIT;
