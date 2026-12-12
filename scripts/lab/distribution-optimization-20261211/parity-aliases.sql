CREATE OR REPLACE FUNCTION private.worker_need_geo_before_m02opt(n needs, p app_profiles, OUT area boolean, OUT dist numeric, OUT radius numeric)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
END $function$
;
CREATE OR REPLACE FUNCTION private.worker_need_time_before_m02opt(nid uuid, pid uuid)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; at_now timestamptz:=statement_timestamp();
  ws timestamptz; we timestamptz; tz text; day0 date;
  blocked tstzmultirange; remaining tstzmultirange;
begin
  select * into n from public.needs where id=nid;
  if not found then return null; end if;
  if not exists(select 1 from public.app_profiles p where p.id=pid and p.kind='WORKER' and p.profile_status='ACTIVE') then return null; end if;
  -- Task deadlines and confirmed agreement conflicts remain authoritative.
  -- No weekly preferences, manually entered windows or current-status flags.
  if not private.need_search_time_admitted_v1(nid,at_now) then return null; end if;
  if n.schedule_kind='FIXED_WINDOW' then
    if n.starts_at is null then return null; end if;
    if n.ends_at is null then
      if exists(select 1 from private.worker_calendar_events c where c.worker_profile_id=pid
        and c.state='BLOCKING' and c.starts_at<=n.starts_at and c.ends_at>n.starts_at) then return null; end if;
    elsif private.worker_calendar_conflict(pid,n.starts_at,n.ends_at,null) then return null;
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
    into blocked from private.worker_calendar_events c
    where c.worker_profile_id=pid and c.state='BLOCKING'
      and c.starts_at<we and c.ends_at>ws and c.starts_at<c.ends_at;
  remaining:=tstzmultirange(tstzrange(ws,we,'[)'))-blocked;
  if remaining='{}'::tstzmultirange then return null; end if;
  return 2;
end;
$function$
;
CREATE OR REPLACE FUNCTION private.taxonomy_scope_fit_before_m02(p_need_id uuid, p_worker_account_id uuid, p_scope text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_category uuid; v_revision integer; v_owner uuid; v_scope text; v_handoff jsonb; v_depth integer;
BEGIN
 IF p_need_id IS NULL OR p_worker_account_id IS NULL OR p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE') THEN
  RETURN 'NO_SAFE_MATCH';
 END IF;
 SELECT n.category_id,n.revision,n.requester_account_id,
  CASE n.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE'
   WHEN 'STATIONARY' THEN 'ON_SITE' WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
   WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE' ELSE NULL END,
  d.handoff
 INTO v_category,v_revision,v_owner,v_scope,v_handoff
 FROM public.needs n LEFT JOIN public.need_requirement_details d ON d.need_id=n.id WHERE n.id=p_need_id;
 IF NOT FOUND OR v_category IS NULL OR v_revision IS NULL OR v_owner IS NULL
  OR v_owner=p_worker_account_id OR v_scope IS NULL
  OR (p_scope='ON_SITE' AND v_scope<>'ON_SITE') THEN RETURN 'NO_SAFE_MATCH'; END IF;
 IF p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true THEN
  RETURN 'NO_SAFE_MATCH';
 END IF;
 -- The existing revision snapshot, binding receipt, committed typed batch
 -- and owner command must all refer to the SAME task/revision/category.
 IF private.taxonomy_need_scope_admitted_v2(p_need_id,p_scope) IS NOT TRUE THEN RETURN 'NO_SAFE_MATCH'; END IF;
 -- One directional path computation for this task. Match exact first,
 -- otherwise the closest currently valid ancestor with a frozen reviewed
 -- path, active saved mode and no explicit exclusion along that route.
 WITH path AS MATERIALIZED (
  SELECT * FROM private.taxonomy_service_path_witness_v2(v_category,p_scope)
 )
 SELECT min(w.depth) INTO v_depth
 FROM path w
 JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id=w.category_id
  AND m.worker_account_id=p_worker_account_id AND m.execution_scope=p_scope AND m.active
 JOIN private.work_taxonomy_worker_capabilities cap ON cap.worker_account_id=m.worker_account_id
  AND cap.category_id=m.category_id AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED'
  AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
 JOIN private.worker_ai_saves saved ON saved.account_id=m.worker_account_id
  AND saved.review_id=m.source_review_id AND saved.client_request_id=m.source_request_key
 JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=m.worker_account_id
  AND batch.request_key=m.source_request_key AND batch.source_review_id=m.source_review_id
  AND batch.purpose='WORKER_CAPABILITY'
 JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=m.worker_account_id
  AND b.request_key=m.source_request_key AND b.source_review_id=m.source_review_id
  AND b.catalog_version=batch.catalog_version AND b.bound_at=m.confirmed_at
 JOIN public.app_profiles profile ON profile.id=b.profile_id AND profile.account_id=m.worker_account_id
  AND profile.kind='WORKER' AND profile.profile_status='ACTIVE'
 JOIN private.worker_execution_mode_choices choice ON choice.worker_profile_id=b.profile_id
  AND choice.worker_account_id=m.worker_account_id
 WHERE w.mode_supported AND choice.consent_source='EXPLICIT_PROFILE_REVIEW'
  AND choice.confirmed_at=m.confirmed_at AND p_scope=ANY(choice.modes)
  AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
  AND saved.receipt->>'profileStatus'='ACTIVE' AND saved.receipt->>'profileId'=b.profile_id::text
  AND b.bound_at>=saved.created_at
  AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
  AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
  AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer
   WHERE newer.account_id=saved.account_id AND newer.review_id<>saved.review_id
    AND newer.receipt->>'profileId'=b.profile_id::text AND newer.created_at>=saved.created_at)
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
   WHERE item->>'categoryId'=w.category_id::text AND item->>'mode'=p_scope
    AND (p_scope='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM m.handoff))
  -- 09.12.2026 (owner): a confirmed broader SERVICE covers its current AND future
  -- descendants. The live directional path above (path witness from the task's
  -- service up to this ancestor, mode support, exclusions on the way) is the
  -- authority; the descendant list frozen at Save no longer limits matching.
  AND NOT EXISTS(SELECT 1 FROM path blocked
   JOIN private.work_taxonomy_worker_capabilities exclusion
    ON exclusion.category_id=blocked.category_id AND exclusion.worker_account_id=p_worker_account_id AND exclusion.excluded
   WHERE blocked.depth<=w.depth)
  AND (p_scope='ON_SITE' OR private.taxonomy_handoff_compatible_v1(v_handoff,m.handoff) IS TRUE);
 RETURN CASE WHEN v_depth=0 THEN 'EXACT' WHEN v_depth>0 THEN 'INHERITED_STANDARD' ELSE 'NO_SAFE_MATCH' END;
END
$function$
;
CREATE OR REPLACE FUNCTION private.worker_need_fit_before_m02(nid uuid, pid uuid, p_first_refusal boolean)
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
  select * into n from public.needs where id=nid;
  if not found then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('NEED_NOT_FOUND'));
  end if;
  select * into p from public.app_profiles where id=pid and kind='WORKER';
  if not found then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('WORKER_PROFILE_NOT_FOUND'));
  end if;
  if p.profile_status<>'ACTIVE' then hard:=array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;
  if n.requester_account_id=p.account_id then hard:=array_append(hard,'OWN_NEED'); end if;
  -- Dopuna 9 t.18: a blocked pair can neither apply nor talk (guards on responses, Dogovori, messages, deliveries), so the
  -- worker is not offered the task: no opportunity, no daily-cap use, no place in a wave, nothing in "Za mene".
  if private.safety_pair_blocked(n.requester_account_id,p.account_id) then hard:=array_append(hard,'ACCOUNT_BLOCKED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  -- WI-20 / O-01 (owner 2026-12-04): "Za mene" and push candidates come ONLY from a service the worker confirmed in
  -- JA MOGU for this exact execution scope. Unconditional: no runtime switch and no city fallback to free-text skills.
  -- Dopuna 10 t.14 / WI-62: only the V2 tree decides; the V1 branches (word stems of work kinds, free-text skills and exclusions,
  -- the lexical check of a task's old required_skills list) are retired. V2 exclusions are part of the service path (scope fit).
  -- Dopuna 9 t.21: for the boolean match (notifications, "Za mene") the place is read before the service path. An on-site
  -- task outside the worker's area can then only match through its REMOTE alternative, so the costly on-site path check is
  -- skipped. Same outcome as before: such a worker ended at the area step with matches=false, area=false.
  IF p_first_refusal AND n.execution_location_mode<>'REMOTE' THEN
    v_geo:=private.worker_need_geo_before_m02opt(n,p); v_geo_read:=true;
    IF v_geo.area IS NOT TRUE
       AND private.taxonomy_scope_fit_before_m02(n.id,p.account_id,'REMOTE') NOT IN ('EXACT','INHERITED_STANDARD') THEN
      RETURN jsonb_build_object('matches',false,'area',false);
    END IF;
  END IF;
  v_on_tier:=private.taxonomy_scope_fit_before_m02(n.id,p.account_id,'ON_SITE');
  v_remote_tier:=private.taxonomy_scope_fit_before_m02(n.id,p.account_id,'REMOTE');

  -- 1. Area filter (radijus / mesto / workAreas)
  radius:=private.effective_radius_km(p.radius_km);
  if n.execution_location_mode='REMOTE' then
    dist:=null; area:=v_remote_tier IN ('EXACT','INHERITED_STANDARD');
  elsif v_on_tier NOT IN ('EXACT','INHERITED_STANDARD') then
    area:=false;dist:=null;radius:=null;
  else
    -- The one geographic predicate (worker_need_geo_area_v1), read once per call.
    if not v_geo_read then v_geo:=private.worker_need_geo_before_m02opt(n,p); end if;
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

  if not private.accounts_same_world(n.requester_account_id,p.account_id) then hard:=array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not private.identity_admitted(p.account_id)
    then hard:=array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  if p_first_refusal and not svc then return jsonb_build_object('matches',false,'service',false); end if;

  -- 3. Exclusions: the V2 exclusions on the service path are already part of the scope tiers above.

  -- 4. Time filter
  tier:=private.worker_need_time_before_m02opt(nid,pid);
  return jsonb_build_object('matches',cardinality(hard)=0 and svc and area and tier is not null,
    'service',svc,'area',area,'timeTier',tier,'distanceKm',dist,'effectiveRadiusKm',radius,'hard',to_jsonb(hard),
    'taxonomyTier',v_tax_tier,
    'matchingExecutionScopes',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN to_jsonb(v_scopes) ELSE '[]'::jsonb END,
    'matchingScope',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN v_match_scope ELSE NULL END);
end;
$function$
;
