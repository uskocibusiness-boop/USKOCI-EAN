-- Existing geographic/calendar/full-fit bodies with current/as-of reads.
-- Original early refusal order and indexed current source reads are preserved.
CREATE FUNCTION private.worker_calendar_source_v1(p_worker_profile_id uuid,p_input jsonb)
 RETURNS SETOF private.worker_calendar_events LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ BEGIN
 IF p_input IS NULL THEN
  RETURN QUERY SELECT * FROM private.worker_calendar_events c WHERE c.worker_profile_id=p_worker_profile_id;
 ELSE
  RETURN QUERY SELECT * FROM jsonb_populate_recordset(NULL::private.worker_calendar_events,p_input) c WHERE c.worker_profile_id=p_worker_profile_id;
 END IF;
END $fn$;
REVOKE ALL ON FUNCTION private.worker_calendar_source_v1(uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_calendar_conflict_context_v1(p_worker_profile_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_exclude_agreement_id uuid, p_input jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select case
    when p_worker_profile_id is null or p_starts_at is null or p_ends_at is null then false
    when p_starts_at >= p_ends_at then false
    else exists (
      select 1
      from private.worker_calendar_source_v1(p_worker_profile_id,p_input) e
      where e.worker_profile_id = p_worker_profile_id
        and e.state = 'BLOCKING'
        and (p_exclude_agreement_id is null or e.agreement_id <> p_exclude_agreement_id)
        and e.starts_at < p_ends_at
        and e.ends_at > p_starts_at
    )
  end;
$function$;
REVOKE ALL ON FUNCTION private.worker_calendar_conflict_context_v1(uuid,timestamptz,timestamptz,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_geo_context_v1(n public.needs, p public.app_profiles, p_context jsonb,
 OUT area boolean, OUT dist numeric, OUT radius numeric)
 RETURNS record LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE saved_areas jsonb; city_areas jsonb; other_areas jsonb; private_point jsonb;
 exact_lat numeric; exact_lng numeric; city_fits boolean:=false; other_fits boolean:=false;
 pref public.worker_match_preferences;
BEGIN
 IF n.execution_location_mode='REMOTE' THEN area:=NULL; dist:=NULL; radius:=NULL; RETURN; END IF;
 saved_areas:=CASE WHEN p_context IS NULL THEN private.worker_saved_areas_v1(p.account_id) ELSE coalesce(p_context->'savedAreas','[]'::jsonb) END;
 IF jsonb_array_length(saved_areas)>0 THEN
  radius:=NULL; dist:=NULL;
  SELECT coalesce(jsonb_agg(a.value) FILTER (WHERE a.value->>'kind'='CITY'),'[]'::jsonb),
   coalesce(jsonb_agg(a.value) FILTER (WHERE a.value->>'kind'<>'CITY'),'[]'::jsonb)
  INTO city_areas,other_areas FROM jsonb_array_elements(saved_areas) a(value);
  IF jsonb_array_length(city_areas)>0 THEN
   -- Current private, user-confirmed geometry is already atomically bound by
   -- materialize_resolved_location/check_need_resolved_location_binding.
   -- Rounding the point before a boundary check can put it across that boundary.
   IF p_context IS NULL THEN
   SELECT point.value INTO private_point FROM public.need_sensitive s
   CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.resolved_location#>'{value,points}','[]'::jsonb)) point(value)
   WHERE s.need_id=n.id AND point.value->>'slot'=CASE
    WHEN n.execution_location_mode='AREA_BASED' AND (s.resolved_location#>'{value,binding,geography}') ? 'serviceArea'
     THEN 'serviceArea' ELSE 'start' END;
   ELSE private_point:=p_context#>'{task,privatePoint}'; END IF;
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
  IF p_context IS NULL THEN SELECT * INTO pref FROM public.worker_match_preferences WHERE worker_profile_id=p.id;
  ELSE pref:=jsonb_populate_record(NULL::public.worker_match_preferences,p_context->'preferences'); END IF;
  dist:=private.haversine_km(n.approximate_lat,n.approximate_lng,pref.approximate_lat,pref.approximate_lng);
  area:=coalesce(dist<=radius,false);
 END IF;
END $function$;
REVOKE ALL ON FUNCTION private.worker_need_geo_context_v1(public.needs,public.app_profiles,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_time_context_v1(nid uuid, pid uuid, p_context jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; at_now timestamptz:=CASE WHEN p_context IS NULL THEN statement_timestamp() ELSE (p_context->>'at')::timestamptz END;
  ws timestamptz; we timestamptz; tz text; day0 date;
  blocked tstzmultirange; remaining tstzmultirange;
begin
  IF p_context IS NULL THEN select * into n from public.needs where id=nid;
  ELSE n:=jsonb_populate_record(NULL::public.needs,p_context#>'{task,need}'); END IF;
  if n.id IS NULL then return null; end if;
  IF p_context IS NULL THEN
   if not exists(select 1 from public.app_profiles p where p.id=pid and p.kind='WORKER' and p.profile_status='ACTIVE') then return null; end if;
  ELSIF p_context#>>'{profile,id}' IS DISTINCT FROM pid::text OR p_context#>>'{profile,kind}' IS DISTINCT FROM 'WORKER'
    OR p_context#>>'{profile,profile_status}' IS DISTINCT FROM 'ACTIVE' THEN RETURN NULL; END IF;
  -- Task deadlines and confirmed agreement conflicts remain authoritative.
  -- No weekly preferences, manually entered windows or current-status flags.
  if not public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,at_now) then return null; end if;
  if n.schedule_kind='FIXED_WINDOW' then
    if n.starts_at is null then return null; end if;
    if n.ends_at is null then
      if exists(select 1 from private.worker_calendar_source_v1(pid,p_context->'calendar') c where c.worker_profile_id=pid
        and c.state='BLOCKING' and c.starts_at<=n.starts_at and c.ends_at>n.starts_at) then return null; end if;
    elsif private.worker_calendar_conflict_context_v1(pid,n.starts_at,n.ends_at,null,p_context->'calendar') then return null;
    end if;
    return 2;
  end if;
  ws:=greatest(coalesce(n.starts_at,at_now),at_now);
  we:=n.ends_at;
  if n.schedule_kind in ('TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE') then
    if n.published_at is null or not isfinite(n.published_at) then return null; end if;
    tz:=case when private.availability_timezone_valid(n.task_timezone) then n.task_timezone else 'Europe/Belgrade' end;
    day0:=(n.published_at at time zone tz)::date;
    if n.schedule_kind='TOMORROW_FLEXIBLE' then
      ws:=greatest(ws,(day0+1)::timestamp at time zone tz);
    end if;
    we:=coalesce(we,private.relative_schedule_end_v5(n.schedule_kind,n.published_at,n.task_timezone));
    if we is null then return null; end if;
  end if;
  if we is null then
    -- No known interval to exclude; exact proposed agreement is checked later.
    return case when n.starts_at is null then 1 else 2 end;
  end if;
  if not isfinite(ws) or not isfinite(we) or ws>=we then return null; end if;
  select coalesce(range_agg(tstzrange(greatest(c.starts_at,ws),least(c.ends_at,we),'[)')),'{}'::tstzmultirange)
    into blocked from private.worker_calendar_source_v1(pid,p_context->'calendar') c
    where c.worker_profile_id=pid and c.state='BLOCKING'
      and c.starts_at<we and c.ends_at>ws and c.starts_at<c.ends_at;
  remaining:=tstzmultirange(tstzrange(ws,we,'[)'))-blocked;
  if remaining='{}'::tstzmultirange then return null; end if;
  return 2;
end;
$function$;
REVOKE ALL ON FUNCTION private.worker_need_time_context_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_fit_context_v1(nid uuid, pid uuid, p_first_refusal boolean, p_context jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; v_geo record; v_geo_read boolean := false;
  hard text[]:='{}'; svc boolean := false; area boolean; dist numeric; radius numeric; tier integer;
  v_tax_tier text; v_on_tier text; v_remote_tier text; v_scopes text[]:='{}'; v_match_scope text;
begin
  IF p_context IS NOT NULL AND (
   p_context->>'contract' IS DISTINCT FROM 'MATCHING_INPUTS_V1'
   OR p_context#>>'{task,need,id}' IS DISTINCT FROM nid::text
   OR p_context#>>'{profile,id}' IS DISTINCT FROM pid::text
   OR jsonb_typeof(p_context->'blocked') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(p_context->'sameWorld') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(p_context->'identityAdmitted') IS DISTINCT FROM 'boolean'
   OR coalesce(p_context->>'onTier','') NOT IN('EXACT','INHERITED_STANDARD','NO_SAFE_MATCH')
   OR coalesce(p_context->>'remoteTier','') NOT IN('EXACT','INHERITED_STANDARD','NO_SAFE_MATCH')
   OR jsonb_typeof(p_context->'calendar') IS DISTINCT FROM 'array'
   OR jsonb_typeof(p_context->'savedAreas') IS DISTINCT FROM 'array'
   OR p_context->>'at' IS NULL OR NOT isfinite((p_context->>'at')::timestamptz)
  ) THEN RAISE EXCEPTION 'DISPATCH_MATCH_INPUTS_INVALID'; END IF;
  IF p_context IS NULL THEN select * into n from public.needs where id=nid;
  ELSE n:=jsonb_populate_record(NULL::public.needs,p_context#>'{task,need}'); END IF;
  if n.id IS NULL then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('NEED_NOT_FOUND'));
  end if;
  IF p_context IS NULL THEN select * into p from public.app_profiles where id=pid and kind='WORKER';
  ELSE p:=jsonb_populate_record(NULL::public.app_profiles,p_context->'profile'); END IF;
  if p.id IS NULL OR p.kind IS DISTINCT FROM 'WORKER' then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('WORKER_PROFILE_NOT_FOUND'));
  end if;
  if p.profile_status<>'ACTIVE' then hard:=array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;
  if n.requester_account_id=p.account_id then hard:=array_append(hard,'OWN_NEED'); end if;
  -- Dopuna 9 t.18: a blocked pair can neither apply nor talk (guards on responses, Dogovori, messages, deliveries), so the
  -- worker is not offered the task: no opportunity, no daily-cap use, no place in a wave, nothing in "Za mene".
  if (CASE WHEN p_context IS NULL THEN private.safety_pair_blocked(n.requester_account_id,p.account_id) ELSE (p_context->>'blocked')::boolean END) then hard:=array_append(hard,'ACCOUNT_BLOCKED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  -- WI-20 / O-01 (owner 2026-12-04): "Za mene" and push candidates come ONLY from a service the worker confirmed in
  -- JA MOGU for this exact execution scope. Unconditional: no runtime switch and no city fallback to free-text skills.
  -- Dopuna 10 t.14 / WI-62: only the V2 tree decides; the V1 branches (word stems of work kinds, free-text skills and exclusions,
  -- the lexical check of a task's old required_skills list) are retired. V2 exclusions are part of the service path (scope fit).
  -- Dopuna 9 t.21: for the boolean match (notifications, "Za mene") the place is read before the service path. An on-site
  -- task outside the worker's area can then only match through its REMOTE alternative, so the costly on-site path check is
  -- skipped. Same outcome as before: such a worker ended at the area step with matches=false, area=false.
  IF p_first_refusal AND n.execution_location_mode<>'REMOTE' THEN
    v_geo:=private.worker_need_geo_context_v1(n,p,p_context); v_geo_read:=true;
    IF v_geo.area IS NOT TRUE
       AND (CASE WHEN p_context IS NULL THEN private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE') ELSE coalesce(p_context->>'remoteTier','NO_SAFE_MATCH') END) NOT IN ('EXACT','INHERITED_STANDARD') THEN
      RETURN jsonb_build_object('matches',false,'area',false);
    END IF;
  END IF;
  v_on_tier:=(CASE WHEN p_context IS NULL THEN private.taxonomy_scope_fit_v2(n.id,p.account_id,'ON_SITE') ELSE coalesce(p_context->>'onTier','NO_SAFE_MATCH') END);
  v_remote_tier:=(CASE WHEN p_context IS NULL THEN private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE') ELSE coalesce(p_context->>'remoteTier','NO_SAFE_MATCH') END);

  -- 1. Area filter (radijus / mesto / workAreas)
  radius:=private.effective_radius_km(p.radius_km);
  if n.execution_location_mode='REMOTE' then
    dist:=null; area:=v_remote_tier IN ('EXACT','INHERITED_STANDARD');
  elsif v_on_tier NOT IN ('EXACT','INHERITED_STANDARD') then
    area:=false;dist:=null;radius:=null;
  else
    -- The one geographic predicate (worker_need_geo_area_v1), read once per call.
    if not v_geo_read then v_geo:=private.worker_need_geo_context_v1(n,p,p_context); end if;
    area:=v_geo.area; dist:=v_geo.dist; radius:=v_geo.radius;
  end if;
  BEGIN
    IF v_on_tier IN ('EXACT','INHERITED_STANDARD') AND area IS TRUE AND n.execution_location_mode<>'REMOTE' THEN v_scopes:=array_append(v_scopes,'ON_SITE'); END IF;
    IF v_remote_tier IN ('EXACT','INHERITED_STANDARD') THEN v_scopes:=array_append(v_scopes,'REMOTE'); END IF;
    -- Local preference affects display/score only; application still selects mode.
    v_match_scope:=v_scopes[1];
    IF v_match_scope='REMOTE' THEN dist:=NULL;radius:=NULL; END IF;
    area:=cardinality(v_scopes)>0;
    svc:=v_on_tier IN ('EXACT','INHERITED_STANDARD') OR v_remote_tier IN ('EXACT','INHERITED_STANDARD');
    v_tax_tier:=CASE v_match_scope WHEN 'ON_SITE' THEN v_on_tier WHEN 'REMOTE' THEN v_remote_tier ELSE 'NO_SAFE_MATCH' END;
  END;
  if p_first_refusal and area IS NOT TRUE then return jsonb_build_object('matches',false,'area',false); end if;

  if not (CASE WHEN p_context IS NULL THEN private.accounts_same_world(n.requester_account_id,p.account_id) ELSE (p_context->>'sameWorld')::boolean END) then hard:=array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not (CASE WHEN p_context IS NULL THEN private.identity_admitted(p.account_id) ELSE (p_context->>'identityAdmitted')::boolean END)
    then hard:=array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  if p_first_refusal and not svc then return jsonb_build_object('matches',false,'service',false); end if;

  -- 3. Exclusions: the V2 exclusions on the service path are already part of the scope tiers above.

  -- 4. Time filter
  tier:=private.worker_need_time_context_v1(nid,pid,p_context);
  return jsonb_build_object('matches',cardinality(hard)=0 and svc and area and tier is not null,
    'service',svc,'area',area,'timeTier',tier,'distanceKm',dist,'effectiveRadiusKm',radius,'hard',to_jsonb(hard),
    'taxonomyTier',v_tax_tier,
    'matchingExecutionScopes',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN to_jsonb(v_scopes) ELSE '[]'::jsonb END,
    'matchingScope',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN v_match_scope ELSE NULL END);
end;
$function$;
REVOKE ALL ON FUNCTION private.worker_need_fit_context_v1(uuid,uuid,boolean,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.account_visibility_world_from_lineage_v1(p_lineage text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case when coalesce(p_lineage, 'UNCLASSIFIED')
                in ('DEV_ACCEPTANCE_QA','SYNTHETIC_ACCEPTANCE_FIXTURE','OPERATOR',
                    -- PKG-029e, owner decision 2026-09-21 ("dok testiramo"): the owner's own accounts share the
                    -- test world while testing. Take these two out again before real users arrive.
                    'OWNER_PERSONAL','OWNER_BUSINESS') then 'TEST' else 'REAL' end;
$function$;
REVOKE ALL ON FUNCTION private.account_visibility_world_from_lineage_v1(text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_fit_v1(nid uuid,pid uuid,p_first_refusal boolean)
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.worker_need_fit_context_v1($1,$2,$3,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1(n public.needs,p public.app_profiles,OUT area boolean,OUT dist numeric,OUT radius numeric)
 RETURNS record LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT * FROM private.worker_need_geo_context_v1(n,p,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.worker_need_time_tier_v1(nid uuid,pid uuid)
 RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.worker_need_time_context_v1($1,$2,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.worker_calendar_conflict(p_worker_profile_id uuid,p_starts_at timestamptz,p_ends_at timestamptz,p_exclude_agreement_id uuid DEFAULT NULL)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.worker_calendar_conflict_context_v1($1,$2,$3,$4,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.account_visibility_world(p_account_id uuid)
 RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.account_visibility_world_from_lineage_v1(private.account_lineage($1)) $fn$;
