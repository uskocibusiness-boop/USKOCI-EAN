BEGIN;
SET LOCAL statement_timeout='110s';
DO $m02_target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF EXISTS(SELECT 1 FROM net.http_request_queue) OR EXISTS(SELECT 1 FROM cron.job WHERE active
  AND jobname NOT IN ('uskoci_marketplace_tick','uskoci_dispatch_drain','uskoci_cron_log_cleanup')) THEN RAISE EXCEPTION 'M02_EXTERNAL_EFFECT_NOT_ISOLATED'; END IF;
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'M02_R10_ALREADY_BOUND'; END IF;
END $m02_target$;
DO $m02_pin$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.dispatch_candidates_v2(uuid,integer)","source_md5":"37ddf513dc8519835ccf0475b5f76f53","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.dispatch_cheap_candidate_admitted(uuid,uuid)","source_md5":"bef52250dc03c1f7ea546a58b34b20f8","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.enqueue_on_need_change()","source_md5":"e990bb08e96acdf8f05e2a779f0e29a7","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.taxonomy_scope_fit_v2(uuid,uuid,text)","source_md5":"aa5a2cd6b1e236260467a17d34a292c2","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.worker_need_fit_v1(uuid,uuid,boolean)","source_md5":"c2794453fc59fe770c714ae5af5bd440","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]}]'::jsonb) v
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM v->>'source_md5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner'
 OR p.proacl::text IS DISTINCT FROM v->>'acl' OR to_jsonb(p.proconfig) IS DISTINCT FROM v->'config') THEN
 RAISE EXCEPTION 'M02_PREIMAGE_DRIFT'; END IF; END $m02_pin$;
SELECT pg_advisory_xact_lock(hashtextextended('USKOCI_LAB_M02_20261211',0));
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
    v_geo:=private.worker_need_geo_area_v1(n,p); v_geo_read:=true;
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
    if not v_geo_read then v_geo:=private.worker_need_geo_area_v1(n,p); end if;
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
  tier:=private.worker_need_time_tier_v1(nid,pid);
  return jsonb_build_object('matches',cardinality(hard)=0 and svc and area and tier is not null,
    'service',svc,'area',area,'timeTier',tier,'distanceKm',dist,'effectiveRadiusKm',radius,'hard',to_jsonb(hard),
    'taxonomyTier',v_tax_tier,
    'matchingExecutionScopes',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN to_jsonb(v_scopes) ELSE '[]'::jsonb END,
    'matchingScope',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN v_match_scope ELSE NULL END);
end;
$function$
;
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
 WITH need AS MATERIALIZED (SELECT n FROM public.needs n WHERE n.id=nid),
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
   private.accounts_same_world((n.n).requester_account_id,(p.p).account_id) same_world,
   CASE WHEN (n.n).verified_identity_required THEN private.identity_admitted((p.p).account_id) ELSE true END identity_ok,
   coalesce(pref.proactive_notifications,true) proactive
  FROM need n CROSS JOIN profiles p
  LEFT JOIN on_modes om ON om.worker_account_id=(p.p).account_id
  LEFT JOIN remote_modes rm ON rm.worker_account_id=(p.p).account_id
  LEFT JOIN public.worker_match_preferences pref ON pref.worker_profile_id=(p.p).id
 ), geography AS MATERIALIZED (
  SELECT (i.p).id pid,(i.p).account_id uid,(i.p).profile_status profile_status,
   (i.p).radius_km profile_radius,(i.p).worker_dispatch_eligible_since eligible_since,
   (i.n).execution_location_mode task_mode,(i.n).published_at published_at,(i.n).revision need_revision,
   i.on_tier,i.remote_tier,i.early_hard,i.same_world,i.identity_ok,i.proactive,
   g.area geo_area,g.dist geo_dist,g.radius geo_radius
  FROM input i LEFT JOIN LATERAL private.worker_need_geo_area_v1(i.n,i.p) g
   ON (i.n).execution_location_mode<>'REMOTE' AND i.on_tier IN ('EXACT','INHERITED_STANDARD')
 ), semantics AS MATERIALIZED (
  SELECT g.*,
   early_hard||array_remove(ARRAY[CASE WHEN NOT same_world THEN 'OTHER_WORLD' END,
    CASE WHEN NOT identity_ok THEN 'IDENTITY_VERIFICATION_NOT_ADMITTED' END],NULL) hard,
   array_remove(ARRAY[
    CASE WHEN on_tier IN ('EXACT','INHERITED_STANDARD') AND geo_area IS TRUE AND task_mode<>'REMOTE' THEN 'ON_SITE' END,
    CASE WHEN remote_tier IN ('EXACT','INHERITED_STANDARD') THEN 'REMOTE' END],NULL) scopes,
   on_tier IN ('EXACT','INHERITED_STANDARD') OR remote_tier IN ('EXACT','INHERITED_STANDARD') service,
   private.worker_need_time_tier_v1(nid,g.pid) time_tier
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

-- Synthetic performance fixture adapted from existing scripts/lab/load/seed.sql.
-- Bulk insertion alone bypasses triggers and uses synthetic signed-receipt shapes.
-- The measured matcher is the unchanged real native function graph. This is a
-- load measurement, NOT proof that the Auth/review/publish writers admitted data.
-- Enclosing transaction always ROLLBACKs. No emitter, provider or worker executes.
DO $m02_empty$ BEGIN IF EXISTS(SELECT 1 FROM auth.users) THEN
 RAISE EXCEPTION 'M02_MEASUREMENT_REQUIRES_EMPTY_LAB'; END IF; END $m02_empty$;
SET LOCAL session_replication_role=replica;
CREATE TEMP TABLE m02_bench_accounts ON COMMIT DROP AS
 SELECT n,md5('m02-bench-account-'||n)::uuid AS id,
 md5('m02-bench-requester-'||n)::uuid AS requester_profile_id,
 md5('m02-bench-worker-'||n)::uuid AS worker_profile_id
 FROM generate_series(0,12001) n;
CREATE TEMP TABLE m02_bench_category ON COMMIT DROP AS
 SELECT c.id,c.label,(SELECT max(catalog_version) FROM private.work_taxonomy_categories) AS catalog_version
 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED' AND c.node_kind='SERVICE'
 AND EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(c.id,'ON_SITE') w WHERE w.depth=0 AND w.mode_supported)
 ORDER BY c.id LIMIT 1;
DO $m02_catalog$ BEGIN IF (SELECT count(*) FROM m02_bench_category)<>1 THEN
 RAISE EXCEPTION 'M02_BENCHMARK_CATALOG_REQUIRED'; END IF; END $m02_catalog$;
INSERT INTO auth.users(id,email,created_at,raw_user_meta_data)
 SELECT id,'m02-'||n||'@benchmark.uskoci.invalid',now()-interval '200 days','{"adult_self_attested_v1":true}' FROM m02_bench_accounts;
INSERT INTO public.app_accounts(id,email,full_name,city,active_mode,onboarding_complete)
 SELECT id,'m02-'||n||'@benchmark.uskoci.invalid','Sintetička proba '||n,'Novi Sad','requester',true FROM m02_bench_accounts;
INSERT INTO public.app_profiles(id,account_id,kind,display_name,city,profile_status,operating_country_code)
 SELECT requester_profile_id,id,'REQUESTER','Sintetička proba '||n,'Novi Sad','ACTIVE','RS' FROM m02_bench_accounts;
INSERT INTO public.app_profiles(id,account_id,kind,display_name,city,profile_status,radius_km,operating_country_code,
 worker_dispatch_eligible_since,worker_dispatch_clock_source,skills)
 SELECT worker_profile_id,id,'WORKER','Sintetička proba '||n,'Novi Sad','ACTIVE',15,'RS',now()-interval '180 days','FIRST_ACTIVATION',ARRAY['Sintetička usluga']
 FROM m02_bench_accounts WHERE n>0;
INSERT INTO public.worker_match_preferences(worker_profile_id,worker_account_id,timezone,approximate_lat,approximate_lng)
 SELECT worker_profile_id,id,'Europe/Belgrade',45.25,19.84 FROM m02_bench_accounts WHERE n>0;
INSERT INTO private.work_taxonomy_worker_capabilities(worker_account_id,category_id,confirmed_at,origin,updated_at)
 SELECT a.id,c.id,date_trunc('day',now())-interval '150 days','WORKER_CONFIRMED',date_trunc('day',now())-interval '150 days'
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.taxonomy_confirmed_worker_modes_v1(worker_account_id,category_id,execution_scope,source_review_id,source_request_key,confirmed_at,active)
 SELECT a.id,c.id,'ON_SITE',md5('m02-bench-review-'||a.n)::uuid,md5('m02-bench-command-'||a.n)::uuid,date_trunc('day',now())-interval '150 days',true
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.worker_ai_saves(review_id,account_id,client_request_id,receipt,created_at)
 SELECT md5('m02-bench-review-'||n)::uuid,id,md5('m02-bench-command-'||n)::uuid,
 jsonb_build_object('saved',true,'authoritative',true,'profileStatus','ACTIVE','profileId',worker_profile_id),date_trunc('day',now())-interval '151 days'
 FROM m02_bench_accounts WHERE n>0;
INSERT INTO private.work_taxonomy_review_batches_v1(owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 SELECT a.id,md5('m02-bench-command-'||a.n)::uuid,'WORKER_CAPABILITY',md5('m02-bench-review-'||a.n)::uuid,
 repeat('a',64),repeat('b',64),'[]',c.catalog_version,
 jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2','items',jsonb_build_array(jsonb_build_object('categoryId',c.id,'mode','ON_SITE')))
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.work_taxonomy_worker_bindings_v1(owner_account_id,request_key,source_review_id,profile_id,catalog_version,result,bound_at)
 SELECT a.id,md5('m02-bench-command-'||a.n)::uuid,md5('m02-bench-review-'||a.n)::uuid,a.worker_profile_id,c.catalog_version,
 '{"status":"BOUND_WORKER_SERVICES_V2"}',date_trunc('day',now())-interval '150 days'
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.worker_execution_mode_choices(worker_profile_id,worker_account_id,modes,consent_source,confirmed_at)
 SELECT worker_profile_id,id,ARRAY['ON_SITE'],'EXPLICIT_PROFILE_REVIEW',date_trunc('day',now())-interval '150 days'
 FROM m02_bench_accounts WHERE n>0;
INSERT INTO public.needs(id,requester_account_id,requester_profile_id,status,title,description,category,category_id,
 approximate_city,approximate_area,approximate_lat,approximate_lng,schedule_kind,required_slots,mode,requester_price_rsd,price_basis,
 revision,published_at,created_at,execution_location_mode,task_country_code,task_timezone)
 SELECT md5('m02-bench-need')::uuid,a.id,a.requester_profile_id,'PUBLISHED','Sintetička proba SQL-M02','Izolovana proba performansi.','Usluga',c.id,
 'Novi Sad','',45.25,19.84,'FLEXIBLE',1,'MY_PRICE',1000,'TOTAL',1,now()-interval '1 minute',now()-interval '1 day','STATIONARY','RS','Europe/Belgrade'
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n=0;
INSERT INTO public.need_geography(need_id,public_topology) VALUES
 (md5('m02-bench-need')::uuid,'{"mode":"STATIONARY","start":{"city":"Novi Sad"},"acceptsRemote":false}');
INSERT INTO private.work_taxonomy_need_snapshots(need_id,need_revision,category_id,catalog_version,reviewed_by_requester,source,classification_state)
 SELECT md5('m02-bench-need')::uuid,1,c.id,c.catalog_version,true,'AI_PROPOSED','CONFIRMED' FROM m02_bench_category c;
INSERT INTO private.work_taxonomy_need_skills(need_id,need_revision,category_id)
 SELECT md5('m02-bench-need')::uuid,1,id FROM m02_bench_category;
INSERT INTO private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,source_hash,policy_binding,envelope,created_at,expires_at)
 SELECT md5('m02-bench-need-review')::uuid,id,md5('m02-bench-conversation')::uuid,requester_profile_id,repeat('c',64),'{}','{}',now()-interval '5 days',now()+interval '1 day'
 FROM m02_bench_accounts WHERE n=0;
INSERT INTO private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state)
 SELECT md5('m02-bench-need-review')::uuid,id,md5('m02-bench-need-command')::uuid,md5('m02-bench-need')::uuid,1,'ACCEPTED'
 FROM m02_bench_accounts WHERE n=0;
INSERT INTO private.work_taxonomy_review_batches_v1(owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 SELECT a.id,md5('m02-bench-need-command')::uuid,'NEED_SERVICE',md5('m02-bench-need-review')::uuid,
 repeat('d',64),repeat('e',64),'[]',c.catalog_version,
 jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2','items',jsonb_build_array(jsonb_build_object('categoryId',c.id,'mode','ON_SITE')))
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n=0;
INSERT INTO private.work_taxonomy_need_bindings_v1(owner_account_id,request_key,source_review_id,need_id,need_revision,category_id,catalog_version,result)
 SELECT a.id,md5('m02-bench-need-command')::uuid,md5('m02-bench-need-review')::uuid,md5('m02-bench-need')::uuid,1,c.id,c.catalog_version,
 '{"status":"BOUND_NEED_REVISION_V2","executionScopes":["ON_SITE"]}'
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n=0;
SET LOCAL session_replication_role=origin;
-- One enrolled profile lacks its confirmed active mode at publication. It
-- becomes relevant only after capture, reproducing the reported SQL-M02 race.
UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false
 WHERE worker_account_id=md5('m02-bench-account-12001')::uuid;
ANALYZE public.app_profiles,public.worker_match_preferences,private.work_taxonomy_worker_capabilities,
 private.taxonomy_confirmed_worker_modes_v1,private.worker_ai_saves,private.work_taxonomy_review_batches_v1,
 private.work_taxonomy_worker_bindings_v1,private.worker_execution_mode_choices;
CREATE TEMP TABLE m02_bench_result(result jsonb) ON COMMIT DROP;
DO $m02_measure$
DECLARE t timestamptz; elapsed numeric; members integer; expected integer; mismatches integer;
 bulk_ms numeric; parity_ms numeric; scalar_ms numeric:=0; scalar_max_ms numeric:=0; sample_ms numeric;
 scalar_count integer:=0; fit_count integer; pair record; value jsonb; original_value jsonb;
 original_scalar_ms numeric:=0; original_scalar_max_ms numeric:=0;
BEGIN
 SELECT count(*) INTO expected FROM m02_bench_accounts WHERE n>0 AND n<12001;
 t:=clock_timestamp();
 CREATE TEMP TABLE m02_fit_parity ON COMMIT DROP AS
  SELECT * FROM private.worker_need_fit_batch_v1(md5('m02-bench-need')::uuid,NULL);
 GET DIAGNOSTICS fit_count=ROW_COUNT;
 bulk_ms:=extract(epoch FROM clock_timestamp()-t)*1000;
 IF fit_count<>expected+1 THEN RAISE EXCEPTION 'M02_BATCH_FIT_ROWS_MISSING %/%',fit_count,expected+1; END IF;
 t:=clock_timestamp();
 SELECT count(*) INTO mismatches FROM m02_bench_accounts a JOIN m02_fit_parity b ON b.pid=a.worker_profile_id
 CROSS JOIN (VALUES(false),(true)) flag(first_refusal)
 WHERE a.n>0 AND private.worker_need_fit_before_m02(md5('m02-bench-need')::uuid,a.worker_profile_id,flag.first_refusal)
  IS DISTINCT FROM private.worker_need_fit_document_v1(b.fit,'STATIONARY',flag.first_refusal);
 parity_ms:=extract(epoch FROM clock_timestamp()-t)*1000;
 IF mismatches<>0 THEN RAISE EXCEPTION 'M02_BATCH_CANONICAL_PARITY_FAILED %',mismatches; END IF;
 -- Full legacy/new JSON parity above remains 2*(expected+1) pairs. Separately
 -- exercise and time the actual scalar wrapper on five spread profile IDs,
 -- including the ineligible last profile; no N repeated full batch scans.
 FOR pair IN SELECT a.worker_profile_id,b.fit,flag.first_refusal FROM m02_bench_accounts a
  JOIN m02_fit_parity b ON b.pid=a.worker_profile_id CROSS JOIN (VALUES(false),(true)) flag(first_refusal)
  WHERE a.n IN(1,2,expected/2,expected,expected+1) ORDER BY a.n,flag.first_refusal LOOP
  t:=clock_timestamp();
  value:=private.worker_need_fit_v1(md5('m02-bench-need')::uuid,pair.worker_profile_id,pair.first_refusal);
  sample_ms:=extract(epoch FROM clock_timestamp()-t)*1000;
  scalar_ms:=scalar_ms+sample_ms;scalar_max_ms:=greatest(scalar_max_ms,sample_ms);scalar_count:=scalar_count+1;
  IF value IS DISTINCT FROM private.worker_need_fit_document_v1(pair.fit,'STATIONARY',pair.first_refusal) THEN
   RAISE EXCEPTION 'M02_SCALAR_BATCH_PARITY_FAILED %',pair.worker_profile_id; END IF;
  t:=clock_timestamp();
  original_value:=private.worker_need_fit_before_m02(md5('m02-bench-need')::uuid,pair.worker_profile_id,pair.first_refusal);
  sample_ms:=extract(epoch FROM clock_timestamp()-t)*1000;
  original_scalar_ms:=original_scalar_ms+sample_ms;
  original_scalar_max_ms:=greatest(original_scalar_max_ms,sample_ms);
  IF value IS DISTINCT FROM original_value THEN RAISE EXCEPTION 'M02_SCALAR_LEGACY_PARITY_FAILED %',pair.worker_profile_id; END IF;
 END LOOP;
 IF private.dispatch_current_candidate_admitted_v2(md5('m02-bench-need')::uuid,md5('m02-bench-worker-1')::uuid) IS NOT TRUE
  OR coalesce((private.match_detail(md5('m02-bench-need')::uuid,md5('m02-bench-worker-1')::uuid)->>'dispatchEligible')::boolean,false) IS NOT TRUE THEN
  RAISE EXCEPTION 'M02_BENCHMARK_INPUT_NOT_ADMITTED'; END IF;
 t:=clock_timestamp();members:=private.capture_dispatch_publication_v1(md5('m02-bench-need')::uuid);
 elapsed:=extract(epoch FROM clock_timestamp()-t)*1000;
 IF members<>expected THEN RAISE EXCEPTION 'M02_BENCHMARK_MEMBER_COUNT_MISMATCH %/%',members,expected; END IF;
 UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=true
  WHERE worker_account_id=md5('m02-bench-account-12001')::uuid;
 IF private.dispatch_current_candidate_admitted_v2(md5('m02-bench-need')::uuid,md5('m02-bench-worker-12001')::uuid) IS NOT TRUE
  OR private.dispatch_cheap_candidate_admitted(md5('m02-bench-need')::uuid,md5('m02-bench-worker-12001')::uuid) IS DISTINCT FROM false
  OR private.capture_dispatch_publication_v1(md5('m02-bench-need')::uuid)<>expected THEN
  RAISE EXCEPTION 'M02_POST_PUBLICATION_NEW_MEMBER_ADMITTED'; END IF;
 UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false
  WHERE worker_account_id=md5('m02-bench-account-1')::uuid;
 IF private.dispatch_cheap_candidate_admitted(md5('m02-bench-need')::uuid,md5('m02-bench-worker-1')::uuid) IS DISTINCT FROM false THEN
  RAISE EXCEPTION 'M02_CURRENT_INELIGIBILITY_NOT_RECHECKED'; END IF;
 INSERT INTO m02_bench_result VALUES(jsonb_build_object('workers',expected,'members',members,'captureMs',elapsed,
  'lateServiceExcluded',true,'currentEligibilityRechecked',true,
  'batchFitMs',bulk_ms,'legacyParityMs',parity_ms,'scalarProbeCount',scalar_count,
  'scalarTotalMs',scalar_ms,'scalarMaxMs',scalar_max_ms,
  'originalScalarTotalMs',original_scalar_ms,'originalScalarMaxMs',original_scalar_max_ms,
  'canonicalFitParityPairs',2*(expected+1),'canonicalFitParityMismatches',mismatches,
  'scope','NATIVE_REAL_MATCHER_SYNTHETIC_RECEIPTS','device',false,'r13Qualified',false));
END $m02_measure$;
SELECT result AS m02_measurement FROM m02_bench_result;

PREPARE m02_taxonomy_explain(uuid,uuid[],text) AS WITH need AS MATERIALIZED (
  SELECT n.id,n.category_id,n.requester_account_id,d.handoff
  FROM public.needs n LEFT JOIN public.need_requirement_details d ON d.need_id=n.id
  WHERE n.id=$1 AND n.category_id IS NOT NULL AND n.revision IS NOT NULL
   AND n.requester_account_id IS NOT NULL AND $3 IN ('ON_SITE','REMOTE')
   AND n.execution_location_mode IN ('REMOTE','STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
   AND ($3<>'ON_SITE' OR n.execution_location_mode<>'REMOTE')
   AND ($3<>'REMOTE' OR private.taxonomy_handoff_valid_v1(d.handoff) IS TRUE)
   AND private.taxonomy_need_scope_admitted_v2(n.id,$3) IS TRUE
 ), path AS MATERIALIZED (
  SELECT w.* FROM need n CROSS JOIN LATERAL private.taxonomy_service_path_witness_v2(n.category_id,$3) w
 ), selected_modes AS MATERIALIZED (
  -- Separate data-access branches let PostgreSQL use worker/category indexes
  -- for a scalar request. An optional-array OR generated a global join plan on
  -- LAB and failed the scalar qualification before capture was measured.
  SELECT m.* FROM private.taxonomy_confirmed_worker_modes_v1 m
  WHERE $2 IS NULL AND m.active AND m.execution_scope=$3
   AND m.category_id=ANY(ARRAY(SELECT category_id FROM path WHERE mode_supported))
  UNION ALL
  SELECT m.* FROM (SELECT DISTINCT account_id FROM unnest($2) a(account_id)) a
  JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.worker_account_id=a.account_id
  WHERE $2 IS NOT NULL AND m.active AND m.execution_scope=$3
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
  AND $3=ANY(choice.modes)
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
   WHERE item->>'categoryId'=w.category_id::text AND item->>'mode'=$3
    AND ($3='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM m.handoff))
  AND NOT EXISTS(SELECT 1 FROM path blocked
   JOIN private.work_taxonomy_worker_capabilities exclusion ON exclusion.category_id=blocked.category_id
    AND exclusion.worker_account_id=m.worker_account_id AND exclusion.excluded
   WHERE blocked.depth<=w.depth)
  AND ($3='ON_SITE' OR private.taxonomy_handoff_compatible_v1(n.handoff,m.handoff) IS TRUE)
 GROUP BY m.worker_account_id;
-- The generator PREPAREs the exact canonical batch SQL body as a generic plan.
-- Diagnostic only: SET LOCAL rolls back; PREPARE is explicitly deallocated
-- on both the success and exception paths because it is session scoped.
SET LOCAL plan_cache_mode='force_generic_plan';
DO $m02_explain$
DECLARE scalar_plan jsonb; all_plan jsonb; summaries jsonb;
BEGIN
 EXECUTE 'EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON) EXECUTE m02_taxonomy_explain(md5(''m02-bench-need'')::uuid,ARRAY[md5(''m02-bench-account-1'')::uuid],''ON_SITE'')' INTO scalar_plan;
 EXECUTE 'EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON) EXECUTE m02_taxonomy_explain(md5(''m02-bench-need'')::uuid,NULL,''ON_SITE'')' INTO all_plan;
 WITH RECURSIVE nodes(kind,doc) AS (
  SELECT 'scalar',scalar_plan->0->'Plan' UNION ALL SELECT 'all',all_plan->0->'Plan'
  UNION ALL SELECT n.kind,p.value FROM nodes n CROSS JOIN LATERAL jsonb_array_elements(coalesce(n.doc->'Plans','[]'::jsonb)) p
 ), compact AS (
  SELECT kind,jsonb_build_object('node',doc->>'Node Type','relation',doc->>'Relation Name','index',doc->>'Index Name',
   'estimatedRows',doc->'Plan Rows','actualRows',doc->'Actual Rows','loops',doc->'Actual Loops',
   'actualTotalMs',doc->'Actual Total Time','filterRemoved',doc->'Rows Removed by Filter',
   'joinRemoved',doc->'Rows Removed by Join Filter','tempReadBlocks',doc->'Temp Read Blocks','tempWrittenBlocks',doc->'Temp Written Blocks') node
  FROM nodes WHERE coalesce((doc->>'Actual Total Time')::numeric,0)>=1
   OR coalesce((doc->>'Plan Rows')::numeric,0)>=10000
 ) SELECT jsonb_build_object('scalarExecutionMs',scalar_plan->0->'Execution Time',
  'scalarPlanningMs',scalar_plan->0->'Planning Time','allExecutionMs',all_plan->0->'Execution Time',
  'allPlanningMs',all_plan->0->'Planning Time','costlyNodes',coalesce(jsonb_agg(jsonb_build_object('scope',kind,'plan',node)),'[]'::jsonb)) INTO summaries FROM compact;
 UPDATE m02_bench_result SET result=result||jsonb_build_object('taxonomyGenericPlan',summaries);
 DEALLOCATE m02_taxonomy_explain;
EXCEPTION WHEN OTHERS THEN
 DEALLOCATE m02_taxonomy_explain;
 RAISE;
END $m02_explain$;

DO $m02_report$ DECLARE metric jsonb; BEGIN
  SELECT result INTO STRICT metric FROM m02_bench_result;
  RAISE EXCEPTION USING ERRCODE='P0001',
   MESSAGE='M02_MEASUREMENT_ROLLBACK:'||metric::text,
   DETAIL='Expected diagnostic rollback after all probe assertions; no schema, fixture or runtime configuration change persists.';
 END $m02_report$;
