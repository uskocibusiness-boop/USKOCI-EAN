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

-- Shared canonical batch owner. Scalar callers are rebound below; there is no
-- second matching classifier. One task/path admission is evaluated per scope.
CREATE OR REPLACE FUNCTION private.taxonomy_scope_fit_batch_v2(
 p_need_id uuid,p_worker_account_ids uuid[],p_scope text)
RETURNS TABLE(worker_account_id uuid,tier text)
LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog'
SET plan_cache_mode TO 'force_generic_plan'
AS $function$
BEGIN
 RETURN QUERY
 WITH need AS MATERIALIZED (
  SELECT n.id,n.category_id,n.requester_account_id,d.handoff
  FROM public.needs n LEFT JOIN public.need_requirement_details d ON d.need_id=n.id
  WHERE n.id=p_need_id AND n.category_id IS NOT NULL AND n.revision IS NOT NULL
   AND n.requester_account_id IS NOT NULL AND p_scope IN ('ON_SITE','REMOTE')
   AND n.execution_location_mode IN ('REMOTE','STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
   AND (p_scope<>'ON_SITE' OR n.execution_location_mode<>'REMOTE')
   AND (p_scope<>'REMOTE' OR private.taxonomy_handoff_valid_v1(d.handoff) IS TRUE)
   AND private.taxonomy_need_scope_admitted_v2(n.id,p_scope) IS TRUE
 ), path AS MATERIALIZED (
  SELECT w.* FROM need n CROSS JOIN LATERAL private.taxonomy_service_path_witness_v2(n.category_id,p_scope) w
 ), selected_modes AS MATERIALIZED (
  -- Separate data-access branches let PostgreSQL use worker/category indexes
  -- for a scalar request. An optional-array OR generated a global join plan on
  -- LAB and failed the scalar qualification before capture was measured.
  SELECT m.* FROM private.taxonomy_confirmed_worker_modes_v1 m
  WHERE p_worker_account_ids IS NULL AND m.active AND m.execution_scope=p_scope
   AND m.category_id=ANY(ARRAY(SELECT category_id FROM path WHERE mode_supported))
  UNION ALL
  SELECT m.* FROM (SELECT DISTINCT account_id FROM unnest(p_worker_account_ids) a(account_id)) a
  JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.worker_account_id=a.account_id
  WHERE p_worker_account_ids IS NOT NULL AND m.active AND m.execution_scope=p_scope
   AND m.category_id=ANY(ARRAY(SELECT category_id FROM path WHERE mode_supported))
 )
 SELECT m.worker_account_id,CASE WHEN min(w.depth)=0 THEN 'EXACT' ELSE 'INHERITED_STANDARD' END
 FROM need n CROSS JOIN path w
 JOIN selected_modes m ON m.category_id=w.category_id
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
 WHERE w.mode_supported AND m.worker_account_id<>n.requester_account_id
  AND choice.consent_source='EXPLICIT_PROFILE_REVIEW' AND choice.confirmed_at=m.confirmed_at
  AND p_scope=ANY(choice.modes)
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
  AND NOT EXISTS(SELECT 1 FROM path blocked
   JOIN private.work_taxonomy_worker_capabilities exclusion ON exclusion.category_id=blocked.category_id
    AND exclusion.worker_account_id=m.worker_account_id AND exclusion.excluded
   WHERE blocked.depth<=w.depth)
  AND (p_scope='ON_SITE' OR private.taxonomy_handoff_compatible_v1(n.handoff,m.handoff) IS TRUE)
 GROUP BY m.worker_account_id;
END;
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_scope_fit_batch_v2(uuid,uuid[],text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.taxonomy_scope_fit_v2(p_need_id uuid,p_worker_account_id uuid,p_scope text)
RETURNS text LANGUAGE sql STABLE SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT tier FROM private.taxonomy_scope_fit_batch_v2(p_need_id,ARRAY[p_worker_account_id],p_scope)
  WHERE worker_account_id=p_worker_account_id),'NO_SAFE_MATCH');
$function$;

CREATE OR REPLACE FUNCTION private.worker_need_fit_batch_v1(nid uuid,p_profile_ids uuid[])
RETURNS TABLE(pid uuid,uid uuid,fit jsonb,dispatch_current boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
SET plan_cache_mode TO 'force_generic_plan'
AS $function$
BEGIN
 RETURN QUERY
 WITH need_row AS MATERIALIZED (SELECT n FROM public.needs n WHERE n.id=nid),
 need AS MATERIALIZED (
  SELECT nr.n,private.worker_need_time_context_v1(nr.n,statement_timestamp()) AS time_context,
   private.account_visibility_world((nr.n).requester_account_id) AS requester_world,
   point.exact_lat,point.exact_lng
  FROM need_row nr LEFT JOIN LATERAL (
   SELECT (point.value->>'latitudeE6')::numeric/1000000 AS exact_lat,
    (point.value->>'longitudeE6')::numeric/1000000 AS exact_lng
   FROM public.need_sensitive s
   CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.resolved_location#>'{value,points}','[]'::jsonb)) point(value)
   WHERE s.need_id=(nr.n).id AND (nr.n).execution_location_mode<>'REMOTE'
    AND point.value->>'slot'=CASE WHEN (nr.n).execution_location_mode='AREA_BASED'
     AND(s.resolved_location#>'{value,binding,geography}')?'serviceArea' THEN 'serviceArea' ELSE 'start' END
   LIMIT 1
  ) point ON true
 ),
 profiles AS MATERIALIZED (
  SELECT p FROM public.app_profiles p WHERE p_profile_ids IS NULL AND p.kind='WORKER' AND p.profile_status='ACTIVE'
  UNION ALL
  SELECT p FROM public.app_profiles p WHERE p_profile_ids IS NOT NULL AND p.kind='WORKER' AND p.id=ANY(p_profile_ids)
 ), account_ids AS MATERIALIZED (
  SELECT CASE WHEN p_profile_ids IS NULL THEN NULL::uuid[] ELSE coalesce(array_agg((p).account_id),'{}'::uuid[]) END ids FROM profiles
 ), on_modes AS MATERIALIZED (
  SELECT m.* FROM account_ids ids CROSS JOIN LATERAL private.taxonomy_scope_fit_batch_v2(nid,ids.ids,'ON_SITE') m
 ), remote_modes AS MATERIALIZED (
  SELECT m.* FROM account_ids ids CROSS JOIN LATERAL private.taxonomy_scope_fit_batch_v2(nid,ids.ids,'REMOTE') m
 ), input AS (
  SELECT p.p,n.n,coalesce(om.tier,'NO_SAFE_MATCH') on_tier,coalesce(rm.tier,'NO_SAFE_MATCH') remote_tier,
   array_remove(ARRAY[
    CASE WHEN (p.p).profile_status<>'ACTIVE' THEN 'ACCOUNT_OR_PROFILE_RESTRICTED' END,
    CASE WHEN (n.n).requester_account_id=(p.p).account_id THEN 'OWN_NEED' END,
    CASE WHEN private.safety_pair_blocked((n.n).requester_account_id,(p.p).account_id) THEN 'ACCOUNT_BLOCKED' END],NULL) early_hard,
   n.requester_world=private.account_visibility_world((p.p).account_id) same_world,
   CASE WHEN (n.n).verified_identity_required THEN private.identity_admitted((p.p).account_id) ELSE true END identity_ok,
   coalesce(pref.proactive_notifications,true) proactive,n.time_context,n.exact_lat,n.exact_lng,
   pref.approximate_lat AS pref_lat,pref.approximate_lng AS pref_lng,coalesce(saved.areas,'[]'::jsonb) saved_areas
  FROM need n CROSS JOIN profiles p
  LEFT JOIN on_modes om ON om.worker_account_id=(p.p).account_id
  LEFT JOIN remote_modes rm ON rm.worker_account_id=(p.p).account_id
  LEFT JOIN public.worker_match_preferences pref ON pref.worker_profile_id=(p.p).id
  LEFT JOIN LATERAL (
   SELECT review.envelope#>'{profile,workAreas}' AS areas FROM private.worker_ai_saves saved
   JOIN private.worker_ai_reviews review ON review.id=saved.review_id AND review.account_id=saved.account_id
   WHERE saved.account_id=(p.p).account_id ORDER BY saved.created_at DESC,saved.review_id DESC LIMIT 1
  ) saved ON true
 ), geography AS MATERIALIZED (
  SELECT (i.p).id pid,(i.p).account_id uid,(i.p).profile_status profile_status,
   (i.p).radius_km profile_radius,(i.p).worker_dispatch_eligible_since eligible_since,
   (i.n).execution_location_mode task_mode,(i.n).published_at published_at,(i.n).revision need_revision,
   i.on_tier,i.remote_tier,i.early_hard,i.same_world,i.identity_ok,i.proactive,i.time_context,
   g.area geo_area,g.dist geo_dist,g.radius geo_radius
  FROM input i LEFT JOIN LATERAL private.worker_need_geo_area_inputs_v1(i.n,i.p,i.saved_areas,i.pref_lat,i.pref_lng,i.exact_lat,i.exact_lng) g
   ON (i.n).execution_location_mode<>'REMOTE' AND i.on_tier IN ('EXACT','INHERITED_STANDARD')
 ), semantics AS MATERIALIZED (
  SELECT g.*,
   early_hard||array_remove(ARRAY[CASE WHEN NOT same_world THEN 'OTHER_WORLD' END,
    CASE WHEN NOT identity_ok THEN 'IDENTITY_VERIFICATION_NOT_ADMITTED' END],NULL) hard,
   array_remove(ARRAY[
    CASE WHEN on_tier IN ('EXACT','INHERITED_STANDARD') AND geo_area IS TRUE AND task_mode<>'REMOTE' THEN 'ON_SITE' END,
    CASE WHEN remote_tier IN ('EXACT','INHERITED_STANDARD') THEN 'REMOTE' END],NULL) scopes,
   on_tier IN ('EXACT','INHERITED_STANDARD') OR remote_tier IN ('EXACT','INHERITED_STANDARD') service,
   private.worker_need_time_tier_inputs_v1(g.pid,g.profile_status,g.time_context) time_tier
  FROM geography g
 ), full_fit AS MATERIALIZED (
  SELECT s.*,
   jsonb_build_object('matches',cardinality(hard)=0 AND service AND cardinality(scopes)>0 AND time_tier IS NOT NULL,
    'service',service,'area',cardinality(scopes)>0,'timeTier',time_tier,
    'distanceKm',CASE WHEN scopes[1]='REMOTE' OR task_mode='REMOTE' OR on_tier NOT IN ('EXACT','INHERITED_STANDARD') THEN NULL ELSE geo_dist END,
    'effectiveRadiusKm',CASE WHEN scopes[1]='REMOTE' THEN NULL
      WHEN task_mode='REMOTE' THEN private.effective_radius_km(profile_radius)
      WHEN on_tier NOT IN ('EXACT','INHERITED_STANDARD') THEN NULL ELSE geo_radius END,
    'hard',to_jsonb(hard),'taxonomyTier',CASE scopes[1] WHEN 'ON_SITE' THEN on_tier WHEN 'REMOTE' THEN remote_tier ELSE 'NO_SAFE_MATCH' END,
    'matchingExecutionScopes',CASE WHEN cardinality(hard)=0 AND service AND cardinality(scopes)>0 AND time_tier IS NOT NULL THEN to_jsonb(scopes) ELSE '[]'::jsonb END,
    'matchingScope',CASE WHEN cardinality(hard)=0 AND service AND cardinality(scopes)>0 AND time_tier IS NOT NULL THEN scopes[1] ELSE NULL END,
    '_earlyHard',to_jsonb(early_hard),'_geoArea',geo_area,'_remoteTier',remote_tier) document
  FROM semantics s
 )
 SELECT f.pid,f.uid,f.document,
  coalesce((f.document->>'matches')::boolean,false)
  AND f.profile_status='ACTIVE' AND f.proactive
  AND f.eligible_since IS NOT NULL AND f.published_at>f.eligible_since
  AND (SELECT r.status FROM public.marketplace_responses r
   WHERE r.need_id=nid AND r.worker_account_id=f.uid AND r.status<>'DRAFT'
   ORDER BY r.created_at DESC,r.id DESC LIMIT 1) IS DISTINCT FROM 'WITHDRAWN'
  AND NOT EXISTS(SELECT 1 FROM public.marketplace_responses r
   WHERE r.need_id=nid AND r.worker_account_id=f.uid AND r.submitted_against_need_revision=f.need_revision
    AND r.response_kind='OFFER' AND r.status IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
  AND NOT EXISTS(SELECT 1 FROM public.opportunity_deliveries od
   WHERE od.worker_account_id=f.uid AND od.need_id=nid AND od.need_revision=f.need_revision)
 FROM full_fit f;
END;
$function$;
REVOKE ALL ON FUNCTION private.worker_need_fit_batch_v1(uuid,uuid[]) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_fit_document_v1(value jsonb,p_task_mode text,p_first_refusal boolean)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF p_first_refusal THEN
  IF jsonb_array_length(value->'_earlyHard')>0 THEN RETURN jsonb_build_object('matches',false,'hard',value->'_earlyHard'); END IF;
  IF p_task_mode<>'REMOTE' AND (value->>'_geoArea')::boolean IS NOT TRUE
   AND value->>'_remoteTier' NOT IN ('EXACT','INHERITED_STANDARD') THEN RETURN jsonb_build_object('matches',false,'area',false); END IF;
  IF value->'area' IS DISTINCT FROM 'true'::jsonb THEN RETURN jsonb_build_object('matches',false,'area',false); END IF;
  IF jsonb_array_length(value->'hard')>0 THEN RETURN jsonb_build_object('matches',false,'hard',value->'hard'); END IF;
  IF value->'service' IS DISTINCT FROM 'true'::jsonb THEN RETURN jsonb_build_object('matches',false,'service',false); END IF;
 END IF;
 RETURN value-ARRAY['_earlyHard','_geoArea','_remoteTier'];
END $function$;
REVOKE ALL ON FUNCTION private.worker_need_fit_document_v1(jsonb,text,boolean) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_fit_v1(nid uuid,pid uuid,p_first_refusal boolean)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE n public.needs; value jsonb;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=nid;
 IF NOT FOUND THEN RETURN jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
  'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('NEED_NOT_FOUND')); END IF;
 SELECT fit INTO value FROM private.worker_need_fit_batch_v1(nid,ARRAY[pid]) b WHERE b.pid=worker_need_fit_v1.pid;
 IF NOT FOUND THEN RETURN jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
  'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('WORKER_PROFILE_NOT_FOUND')); END IF;
 RETURN private.worker_need_fit_document_v1(value,n.execution_location_mode,p_first_refusal);
END $function$;

CREATE OR REPLACE FUNCTION private.dispatch_current_candidate_admitted_v2(nid uuid,pid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT dispatch_current FROM private.worker_need_fit_batch_v1($1,ARRAY[$2]) b WHERE b.pid=$2),false);
$function$;
REVOKE ALL ON FUNCTION private.dispatch_current_candidate_admitted_v2(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;

-- SQL-M02. Original publication membership and current delivery eligibility
-- are different facts. This is part of the existing dispatch owner, not a
-- second matcher: membership uses the very same current eligibility routines.
CREATE TABLE private.dispatch_publications_v1 (
 need_id uuid PRIMARY KEY REFERENCES public.needs(id) ON DELETE CASCADE,
 captured_revision integer NOT NULL CHECK (captured_revision>0),
 published_at timestamptz NOT NULL,
 captured_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 member_count integer NOT NULL DEFAULT 0 CHECK(member_count>=0)
);
CREATE TABLE private.dispatch_publication_members_v1 (
 need_id uuid NOT NULL REFERENCES private.dispatch_publications_v1(need_id) ON DELETE CASCADE,
 worker_account_id uuid NOT NULL REFERENCES public.app_accounts(id) ON DELETE CASCADE,
 worker_profile_id uuid NOT NULL REFERENCES public.app_profiles(id) ON DELETE CASCADE,
 PRIMARY KEY(need_id,worker_account_id),
 UNIQUE(need_id,worker_profile_id)
);
CREATE INDEX dispatch_publication_members_account_v1 ON private.dispatch_publication_members_v1(worker_account_id,need_id);
ALTER TABLE private.dispatch_publications_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.dispatch_publication_members_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.dispatch_publications_v1,private.dispatch_publication_members_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.capture_dispatch_publication_v1(nid uuid)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE n public.needs; members integer;
BEGIN
 -- Needs are locked before dispatch rows throughout the existing owner. A
 -- publication and its audience commit together; a failed scan rolls both back.
 SELECT * INTO n FROM public.needs WHERE id=nid FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_NOT_FOUND' USING ERRCODE='P0002'; END IF;
 SELECT member_count INTO members FROM private.dispatch_publications_v1 WHERE need_id=nid;
 IF FOUND THEN RETURN members; END IF;
 IF n.status NOT IN ('PUBLISHED','SELECTION','ACTIVE') OR n.published_at IS NULL THEN
  RAISE EXCEPTION 'DISPATCH_PUBLICATION_NOT_READY' USING ERRCODE='55000'; END IF;
 IF private.taxonomy_need_scope_admitted_v2(n.id,'ON_SITE') IS NOT TRUE
  AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') IS NOT TRUE THEN
  RAISE EXCEPTION 'DISPATCH_PUBLICATION_NOT_CLASSIFIED' USING ERRCODE='55000'; END IF;
 INSERT INTO private.dispatch_publications_v1(need_id,captured_revision,published_at)
 VALUES(n.id,n.revision,n.published_at);
 -- ONE statement snapshot spans every shared STABLE matcher dependency: saved
 -- services/modes/area, world, identity, opt-in, blocks and actual calendar.
 -- No per-batch mutable reread defines the original membership. No LIMIT,
 -- local/REMOTE preference, distance ordering, wave or business quota exists.
 INSERT INTO private.dispatch_publication_members_v1(need_id,worker_account_id,worker_profile_id)
 SELECT n.id,b.uid,b.pid FROM private.worker_need_fit_batch_v1(n.id,NULL) b WHERE b.dispatch_current;
 GET DIAGNOSTICS members=ROW_COUNT;
 UPDATE private.dispatch_publications_v1 SET member_count=members WHERE need_id=n.id;
 RETURN members;
END $function$;
REVOKE ALL ON FUNCTION private.capture_dispatch_publication_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.dispatch_cheap_candidate_admitted(nid uuid,pid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.dispatch_publication_members_v1 m
  JOIN public.app_profiles p ON p.id=m.worker_profile_id AND p.account_id=m.worker_account_id
  WHERE m.need_id=nid AND m.worker_profile_id=pid)
  AND private.dispatch_current_candidate_admitted_v2(nid,pid);
$function$;

CREATE OR REPLACE FUNCTION private.dispatch_candidates_v2(nid uuid,p_limit integer)
RETURNS TABLE(pid uuid,uid uuid,detail jsonb)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE c record; d jsonb; got integer:=0; lo uuid; n public.needs;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=nid;
 IF NOT FOUND OR p_limit IS NULL OR p_limit<1 THEN RETURN; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.dispatch_publications_v1 WHERE need_id=nid) THEN
  RAISE EXCEPTION 'DISPATCH_PUBLICATION_MEMBERSHIP_MISSING' USING ERRCODE='55000'; END IF;
 SELECT od.worker_profile_id INTO lo FROM public.opportunity_deliveries od
 WHERE od.need_id=n.id AND od.need_revision=n.revision ORDER BY od.worker_profile_id DESC LIMIT 1;
 FOR c IN
  SELECT m.worker_profile_id AS pid,m.worker_account_id AS uid
  FROM private.dispatch_publication_members_v1 m
  JOIN public.app_profiles p ON p.id=m.worker_profile_id AND p.account_id=m.worker_account_id
  WHERE m.need_id=n.id AND (lo IS NULL OR m.worker_profile_id>lo)
   AND NOT EXISTS(SELECT 1 FROM public.opportunity_deliveries od
     WHERE od.worker_account_id=m.worker_account_id AND od.need_id=n.id)
  ORDER BY m.worker_profile_id
 LOOP
  IF private.dispatch_cheap_candidate_admitted(n.id,c.pid) THEN
   d:=private.match_detail(n.id,c.pid);
   IF coalesce((d->>'dispatchEligible')::boolean,false) THEN
    pid:=c.pid;uid:=c.uid;detail:=d;RETURN NEXT;
    got:=got+1;EXIT WHEN got>=p_limit;
   END IF;
  END IF;
 END LOOP;
END $function$;

CREATE OR REPLACE FUNCTION private.enqueue_on_need_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.status in ('PUBLISHED','SELECTION') then
    if tg_op = 'INSERT'
       or old.status is distinct from new.status
       or old.revision is distinct from new.revision then
      perform private.capture_dispatch_publication_v1(new.id);
      perform private.enqueue_dispatch(new.id, statement_timestamp());
      -- Durable dispatch_schedule is serviced outside the publication transaction.
    end if;
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status and new.status <> 'ACTIVE' then
    -- Dopuna 10 t.8: places filled (ACTIVE) do not cut a running distribution short; leaving the open lifecycle does.
    delete from private.dispatch_schedule where need_id = new.id;
  end if;
  return new;
end;
$function$
;
