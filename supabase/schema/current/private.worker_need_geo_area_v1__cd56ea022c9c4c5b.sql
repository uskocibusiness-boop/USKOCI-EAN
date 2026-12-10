CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1(n needs, p app_profiles, OUT area boolean, OUT dist numeric, OUT radius numeric)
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
$function$
