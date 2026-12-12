-- M02 measured optimization. This file alone is not an installable migration.
-- One Need supplies one immutable time context for the statement. Scalar and
-- batch callers share the same calendar owner below; no second time rule exists.
CREATE OR REPLACE FUNCTION private.worker_need_time_context_v1(n public.needs, at_now timestamptz)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog'
AS $function$
DECLARE ws timestamptz; we timestamptz; tz text; day0 date;
BEGIN
 IF NOT public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,at_now)
  THEN RETURN NULL; END IF;
 IF n.schedule_kind='FIXED_WINDOW' THEN
  IF n.starts_at IS NULL THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('kind',CASE WHEN n.ends_at IS NULL THEN 'POINT' ELSE 'FIXED' END,
   'start',n.starts_at,'end',n.ends_at);
 END IF;
 ws:=greatest(coalesce(n.starts_at,at_now),at_now);we:=n.ends_at;
 IF n.schedule_kind IN ('TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE') THEN
  IF n.published_at IS NULL OR NOT isfinite(n.published_at) THEN RETURN NULL; END IF;
  tz:=CASE WHEN private.availability_timezone_valid(n.task_timezone) THEN n.task_timezone ELSE 'Europe/Belgrade' END;
  day0:=(n.published_at AT TIME ZONE tz)::date;
  IF n.schedule_kind='TOMORROW_FLEXIBLE' THEN ws:=greatest(ws,(day0+1)::timestamp AT TIME ZONE tz); END IF;
  we:=coalesce(we,private.relative_schedule_end_v5(n.schedule_kind,n.published_at,n.task_timezone));
  IF we IS NULL THEN RETURN NULL; END IF;
 END IF;
 IF we IS NULL THEN RETURN jsonb_build_object('kind','UNBOUNDED','tier',CASE WHEN n.starts_at IS NULL THEN 1 ELSE 2 END); END IF;
 IF NOT isfinite(ws) OR NOT isfinite(we) OR ws>=we THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('kind','FLEXIBLE','start',ws,'end',we);
END $function$;
REVOKE ALL ON FUNCTION private.worker_need_time_context_v1(public.needs,timestamptz) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_time_tier_inputs_v1(pid uuid,profile_status text,context jsonb)
RETURNS integer LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE ws timestamptz; we timestamptz; blocked tstzmultirange; remaining tstzmultirange;
BEGIN
 IF pid IS NULL OR profile_status IS DISTINCT FROM 'ACTIVE' OR context IS NULL THEN RETURN NULL; END IF;
 IF context->>'kind'='UNBOUNDED' THEN RETURN (context->>'tier')::integer; END IF;
 ws:=(context->>'start')::timestamptz;we:=(context->>'end')::timestamptz;
 IF context->>'kind'='POINT' THEN
  IF EXISTS(SELECT 1 FROM private.worker_calendar_events c WHERE c.worker_profile_id=pid
   AND c.state='BLOCKING' AND c.starts_at<=ws AND c.ends_at>ws) THEN RETURN NULL; END IF;
  RETURN 2;
 END IF;
 IF context->>'kind'='FIXED' THEN
  IF private.worker_calendar_conflict(pid,ws,we,NULL) THEN RETURN NULL; END IF;
  RETURN 2;
 END IF;
 IF context->>'kind' IS DISTINCT FROM 'FLEXIBLE' OR ws IS NULL OR we IS NULL
  OR NOT isfinite(ws) OR NOT isfinite(we) OR ws>=we THEN RETURN NULL; END IF;
 SELECT coalesce(range_agg(tstzrange(greatest(c.starts_at,ws),least(c.ends_at,we),'[)')),'{}'::tstzmultirange)
 INTO blocked FROM private.worker_calendar_events c WHERE c.worker_profile_id=pid AND c.state='BLOCKING'
  AND c.starts_at<we AND c.ends_at>ws AND c.starts_at<c.ends_at;
 remaining:=tstzmultirange(tstzrange(ws,we,'[)'))-blocked;
 IF remaining='{}'::tstzmultirange THEN RETURN NULL; END IF;
 RETURN 2;
END $function$;
REVOKE ALL ON FUNCTION private.worker_need_time_tier_inputs_v1(uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_time_tier_v1(nid uuid,pid uuid)
RETURNS integer LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE n public.needs;p public.app_profiles;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=nid;IF NOT FOUND THEN RETURN NULL;END IF;
 SELECT * INTO p FROM public.app_profiles WHERE id=pid AND kind='WORKER' AND profile_status='ACTIVE';
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN private.worker_need_time_tier_inputs_v1(p.id,p.profile_status,
  private.worker_need_time_context_v1(n,statement_timestamp()));
END $function$;

-- Geography remains the installed M01 predicate. Only row acquisition moves
-- into the shared statement. CITY still consumes the confirmed private point;
-- other areas and the genuine saved radius keep their previous precision.
CREATE OR REPLACE FUNCTION private.worker_need_geo_area_inputs_v1(
 n public.needs,p public.app_profiles,saved_areas jsonb,pref_lat numeric,pref_lng numeric,
 exact_lat numeric,exact_lng numeric,OUT area boolean,OUT dist numeric,OUT radius numeric)
RETURNS record LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE city_areas jsonb;other_areas jsonb;city_fits boolean:=false;other_fits boolean:=false;
BEGIN
 IF n.execution_location_mode='REMOTE' THEN area:=NULL;dist:=NULL;radius:=NULL;RETURN;END IF;
 IF jsonb_array_length(saved_areas)>0 THEN
  radius:=NULL;dist:=NULL;
  SELECT coalesce(jsonb_agg(a.value) FILTER(WHERE a.value->>'kind'='CITY'),'[]'::jsonb),
   coalesce(jsonb_agg(a.value) FILTER(WHERE a.value->>'kind'<>'CITY'),'[]'::jsonb)
  INTO city_areas,other_areas FROM jsonb_array_elements(saved_areas) a(value);
  IF jsonb_array_length(city_areas)>0 THEN
   city_fits:=coalesce(private.worker_area_fit_v1(city_areas,n.execution_location_mode,n.task_country_code,NULL,exact_lat,exact_lng),false);
  END IF;
  IF jsonb_array_length(other_areas)>0 THEN
   other_fits:=coalesce(private.worker_area_fit_v1(other_areas,n.execution_location_mode,n.task_country_code,
    n.approximate_city,n.approximate_lat,n.approximate_lng),false);
  END IF;
  area:=city_fits OR other_fits;
 ELSE
  radius:=private.effective_radius_km(p.radius_km);
  dist:=private.haversine_km(n.approximate_lat,n.approximate_lng,pref_lat,pref_lng);
  area:=coalesce(dist<=radius,false);
 END IF;
END $function$;
REVOKE ALL ON FUNCTION private.worker_need_geo_area_inputs_v1(public.needs,public.app_profiles,jsonb,numeric,numeric,numeric,numeric)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1(n public.needs,p public.app_profiles,
 OUT area boolean,OUT dist numeric,OUT radius numeric)
RETURNS record LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE saved_areas jsonb;pref public.worker_match_preferences;private_point jsonb;exact_lat numeric;exact_lng numeric;
BEGIN
 IF n.execution_location_mode='REMOTE' THEN area:=NULL;dist:=NULL;radius:=NULL;RETURN;END IF;
 saved_areas:=private.worker_saved_areas_v1(p.account_id);
 IF jsonb_array_length(saved_areas)>0 THEN
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(saved_areas) a(value) WHERE a.value->>'kind'='CITY') THEN
   SELECT point.value INTO private_point FROM public.need_sensitive s
   CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.resolved_location#>'{value,points}','[]'::jsonb)) point(value)
   WHERE s.need_id=n.id AND point.value->>'slot'=CASE
    WHEN n.execution_location_mode='AREA_BASED' AND(s.resolved_location#>'{value,binding,geography}')?'serviceArea'
     THEN 'serviceArea' ELSE 'start' END;
   exact_lat:=(private_point->>'latitudeE6')::numeric/1000000;exact_lng:=(private_point->>'longitudeE6')::numeric/1000000;
  END IF;
 ELSE
  SELECT * INTO pref FROM public.worker_match_preferences WHERE worker_profile_id=p.id;
 END IF;
 SELECT g.area,g.dist,g.radius INTO area,dist,radius FROM private.worker_need_geo_area_inputs_v1(n,p,saved_areas,
  pref.approximate_lat,pref.approximate_lng,exact_lat,exact_lng) g;
END $function$;
