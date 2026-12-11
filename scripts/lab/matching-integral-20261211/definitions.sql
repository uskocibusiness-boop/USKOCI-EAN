-- SQL-M01: one geographic predicate; no city spelling can grant membership.
CREATE OR REPLACE FUNCTION private.worker_area_fit_v1(areas jsonb, mode text, country text, city text, lat numeric, lng numeric)
 RETURNS boolean LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog'
AS $function$
DECLARE a jsonb; district text; district_known boolean:=false;
BEGIN
 IF jsonb_array_length(areas)=0 OR mode='REMOTE' THEN RETURN NULL; END IF;
 IF mode NOT IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') OR country IS DISTINCT FROM 'RS' THEN RETURN false; END IF;
 FOR a IN SELECT value FROM jsonb_array_elements(areas) LOOP
  IF a->>'kind'='COUNTRY' THEN RETURN true; END IF;
  IF a->>'kind'='CITY' AND lat IS NOT NULL AND lng IS NOT NULL AND EXISTS (
   SELECT 1 FROM private.locality_boundaries_v1 b
   WHERE b.source_ref=a->>'sourceRef' AND b.country_code=country
    AND extensions.ST_Covers(b.boundary,extensions.ST_SetSRID(extensions.ST_MakePoint(lng::double precision,lat::double precision),4326))) THEN RETURN true; END IF;
  IF a->>'kind'='RADIUS' AND lat IS NOT NULL AND lng IS NOT NULL
   AND private.haversine_km(lat,lng,(a->>'latitude')::numeric,(a->>'longitude')::numeric)<=(a->>'radiusKm')::numeric THEN RETURN true; END IF;
  IF a->>'kind'='REGION' AND lat IS NOT NULL AND lng IS NOT NULL THEN
   IF NOT district_known THEN district:=private.rs_district_at_v1(lat,lng); district_known:=true; END IF;
   IF district IS NOT NULL AND district=ANY(private.worker_region_districts_v1(substr(a->>'sourceRef',8))) THEN RETURN true; END IF;
  END IF;
 END LOOP;
 RETURN false;
END $function$;

CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1(n public.needs, p public.app_profiles,
 OUT area boolean, OUT dist numeric, OUT radius numeric)
 RETURNS record LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE saved_areas jsonb; city_areas jsonb; other_areas jsonb; private_point jsonb;
 exact_lat numeric; exact_lng numeric; city_fits boolean:=false; other_fits boolean:=false;
 pref public.worker_match_preferences;
BEGIN
 IF n.execution_location_mode='REMOTE' THEN area:=NULL; dist:=NULL; radius:=NULL; RETURN; END IF;
 saved_areas:=private.worker_saved_areas_v1(p.account_id);
 IF jsonb_array_length(saved_areas)>0 THEN
  radius:=NULL; dist:=NULL;
  SELECT coalesce(jsonb_agg(a.value) FILTER (WHERE a.value->>'kind'='CITY'),'[]'::jsonb),
   coalesce(jsonb_agg(a.value) FILTER (WHERE a.value->>'kind'<>'CITY'),'[]'::jsonb)
  INTO city_areas,other_areas FROM jsonb_array_elements(saved_areas) a(value);
  IF jsonb_array_length(city_areas)>0 THEN
   -- Current private, user-confirmed geometry is already atomically bound by
   -- materialize_resolved_location/check_need_resolved_location_binding.
   -- Rounding the point before a boundary check can put it across that boundary.
   SELECT point.value INTO private_point FROM public.need_sensitive s
   CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.resolved_location#>'{value,points}','[]'::jsonb)) point(value)
   WHERE s.need_id=n.id AND point.value->>'slot'=CASE
    WHEN n.execution_location_mode='AREA_BASED' AND (s.resolved_location#>'{value,binding,geography}') ? 'serviceArea'
     THEN 'serviceArea' ELSE 'start' END;
   exact_lat:=(private_point->>'latitudeE6')::numeric/1000000;
   exact_lng:=(private_point->>'longitudeE6')::numeric/1000000;
   city_fits:=coalesce(private.worker_area_fit_v1(city_areas,n.execution_location_mode,n.task_country_code,
     NULL,exact_lat,exact_lng),false);
  END IF;
  -- Existing RADIUS/REGION/COUNTRY semantics and geographic precision stay as
  -- before; only CITY uses the actual private point. No coordinate is returned.
  IF jsonb_array_length(other_areas)>0 THEN
   other_fits:=coalesce(private.worker_area_fit_v1(other_areas,n.execution_location_mode,n.task_country_code,
     n.approximate_city,n.approximate_lat,n.approximate_lng),false);
  END IF;
  area:=city_fits OR other_fits;
 ELSE
  -- A genuine saved point/radius still works. A profile's administrative city
  -- spelling alone has never proved a work territory or a Need locality.
  radius:=private.effective_radius_km(p.radius_km);
  SELECT * INTO pref FROM public.worker_match_preferences WHERE worker_profile_id=p.id;
  dist:=private.haversine_km(n.approximate_lat,n.approximate_lng,pref.approximate_lat,pref.approximate_lng);
  area:=coalesce(dist<=radius,false);
 END IF;
END $function$;
