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
$function$;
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
$function$;
-- Private immutable fact journal for the existing SQL-M02 dispatcher.
-- Source-only component until composed with exact as-of matching, retention,
-- closure/export, native concurrency and lightweight publication qualification.
CREATE SEQUENCE private.dispatch_match_fact_order_v1 AS bigint CACHE 1;
REVOKE ALL ON SEQUENCE private.dispatch_match_fact_order_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE private.dispatch_match_facts_v1(
 revision bigint PRIMARY KEY DEFAULT nextval('private.dispatch_match_fact_order_v1'),
 source_kind smallint NOT NULL CHECK(source_kind BETWEEN 1 AND 14),
 entity_key text NOT NULL CHECK(length(entity_key) BETWEEN 2 AND 512),
 writer_xid xid8 NOT NULL DEFAULT pg_current_xact_id(),
 owner_account_id uuid NOT NULL,peer_account_id uuid,worker_profile_id uuid,need_id uuid,
 deleted boolean NOT NULL DEFAULT false,payload jsonb,
 recorded_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 CHECK((deleted AND payload IS NULL) OR (NOT deleted AND jsonb_typeof(payload)='object'))
);
CREATE INDEX dispatch_match_fact_key_v1 ON private.dispatch_match_facts_v1(source_kind,entity_key,revision DESC);
CREATE INDEX dispatch_match_fact_owner_v1 ON private.dispatch_match_facts_v1(source_kind,owner_account_id,revision DESC);
CREATE INDEX dispatch_match_fact_profile_v1 ON private.dispatch_match_facts_v1(source_kind,worker_profile_id,revision DESC) WHERE worker_profile_id IS NOT NULL;
CREATE INDEX dispatch_match_fact_need_v1 ON private.dispatch_match_facts_v1(source_kind,need_id,owner_account_id,revision DESC) WHERE need_id IS NOT NULL;
CREATE INDEX dispatch_match_fact_peer_v1 ON private.dispatch_match_facts_v1(peer_account_id) WHERE peer_account_id IS NOT NULL;
ALTER TABLE private.dispatch_match_facts_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.dispatch_match_facts_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_sources_v1() RETURNS jsonb
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog'
AS $fn$ SELECT '[{"relation":"public.app_profiles","key":["id"],"projected_fields":["id","account_id","kind","profile_status","radius_km","operating_country_code","worker_dispatch_eligible_since"],"export_owner":"account_id","fact_kind":"WORKER_PROFILE","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":1,"profile_column":"id","peer_column":null,"need_column":null},{"relation":"public.worker_match_preferences","key":["worker_profile_id"],"projected_fields":["worker_profile_id","worker_account_id","proactive_notifications","approximate_lat","approximate_lng"],"export_owner":"worker_account_id","fact_kind":"WORKER_PREFERENCES","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":2,"profile_column":"worker_profile_id","peer_column":null,"need_column":null},{"relation":"private.worker_ai_saves","key":["review_id"],"projected_fields":["review_id","account_id","client_request_id","created_at","receipt.saved","receipt.authoritative","receipt.profileStatus","receipt.profileId"],"export_owner":"account_id","fact_kind":"WORKER_SAVE_RECEIPT","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":3,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.worker_ai_reviews","key":["id"],"projected_fields":["id","account_id","envelope.profile.workAreas"],"export_owner":"account_id","fact_kind":"WORKER_SAVED_AREAS","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":4,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.taxonomy_confirmed_worker_modes_v1","key":["worker_account_id","category_id","execution_scope"],"projected_fields":["worker_account_id","category_id","execution_scope","source_review_id","source_request_key","confirmed_at","active","handoff"],"export_owner":"worker_account_id","fact_kind":"WORKER_CONFIRMED_MODE","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":5,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.work_taxonomy_worker_capabilities","key":["worker_account_id","category_id"],"projected_fields":["worker_account_id","category_id","confirmed_at","excluded","origin","updated_at"],"export_owner":"worker_account_id","fact_kind":"WORKER_CAPABILITY","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":6,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.work_taxonomy_review_batches_v1","key":["owner_account_id","request_key"],"projected_fields":["owner_account_id","request_key","source_review_id","purpose","catalog_version","result.schema","result.status","result.items[].categoryId","result.items[].mode","result.items[].handoff"],"export_owner":"owner_account_id","fact_kind":"WORKER_BATCH_RECEIPT","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":7,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.work_taxonomy_worker_bindings_v1","key":["owner_account_id","request_key"],"projected_fields":["owner_account_id","request_key","source_review_id","profile_id","catalog_version","bound_at","result.status"],"export_owner":"owner_account_id","fact_kind":"WORKER_BINDING_RECEIPT","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":8,"profile_column":"profile_id","peer_column":null,"need_column":null},{"relation":"private.worker_execution_mode_choices","key":["worker_profile_id"],"projected_fields":["worker_profile_id","worker_account_id","modes","consent_source","confirmed_at"],"export_owner":"worker_account_id","fact_kind":"WORKER_MODE_CONSENT","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":9,"profile_column":"worker_profile_id","peer_column":null,"need_column":null},{"relation":"private.worker_calendar_events","key":["id"],"projected_fields":["id","worker_account_id","worker_profile_id","agreement_id","state","starts_at","ends_at"],"export_owner":"worker_account_id","fact_kind":"WORKER_CALENDAR","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":10,"profile_column":"worker_profile_id","peer_column":null,"need_column":null},{"relation":"private.account_lineage_v5","key":["account_id"],"projected_fields":["account_id","lineage"],"export_owner":"account_id","fact_kind":"ACCOUNT_WORLD","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":11,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.account_blocks","key":["blocker_account_id","blocked_account_id"],"projected_fields":["blocker_account_id","blocked_account_id","active"],"export_owner":"blocker_account_id","fact_kind":"PAIR_BLOCK","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":12,"profile_column":null,"peer_column":"blocked_account_id","need_column":null},{"relation":"public.marketplace_responses","key":["id"],"projected_fields":["id","need_id","worker_account_id","status","created_at","submitted_against_need_revision","response_kind"],"export_owner":"worker_account_id","fact_kind":"RESPONSE_SUPPRESSION","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":13,"profile_column":null,"peer_column":null,"need_column":"need_id"},{"relation":"public.opportunity_deliveries","key":["id"],"projected_fields":["id","need_id","need_revision","worker_account_id"],"export_owner":"worker_account_id","fact_kind":"DELIVERY_SUPPRESSION","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":14,"profile_column":null,"peer_column":null,"need_column":"need_id"}]'::jsonb $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_sources_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_project_v1(p_source smallint,p_row jsonb) RETURNS jsonb
LANGUAGE plpgsql IMMUTABLE SET search_path TO 'pg_catalog'
AS $fn$ BEGIN
 IF p_row IS NULL THEN RETURN NULL; END IF;
 CASE p_source
 WHEN 1 THEN RETURN jsonb_build_object('id',p_row#>'{id}','account_id',p_row#>'{account_id}','kind',p_row#>'{kind}','profile_status',p_row#>'{profile_status}','radius_km',p_row#>'{radius_km}','operating_country_code',p_row#>'{operating_country_code}','worker_dispatch_eligible_since',p_row#>'{worker_dispatch_eligible_since}');
 WHEN 2 THEN RETURN jsonb_build_object('worker_profile_id',p_row#>'{worker_profile_id}','worker_account_id',p_row#>'{worker_account_id}','proactive_notifications',p_row#>'{proactive_notifications}','approximate_lat',p_row#>'{approximate_lat}','approximate_lng',p_row#>'{approximate_lng}');
 WHEN 3 THEN RETURN jsonb_build_object('review_id',p_row#>'{review_id}','account_id',p_row#>'{account_id}','client_request_id',p_row#>'{client_request_id}','created_at',p_row#>'{created_at}','receipt',jsonb_build_object('saved',p_row#>'{receipt,saved}','authoritative',p_row#>'{receipt,authoritative}','profileStatus',p_row#>'{receipt,profileStatus}','profileId',p_row#>'{receipt,profileId}'));
 WHEN 4 THEN RETURN jsonb_set(jsonb_build_object('id',p_row#>'{id}','account_id',p_row#>'{account_id}','envelope',jsonb_build_object('profile',jsonb_build_object('workAreas',p_row#>'{envelope,profile,workAreas}'))),'{envelope,profile,workAreas}',CASE WHEN jsonb_typeof(p_row#>'{envelope,profile,workAreas}')='array' THEN coalesce((SELECT jsonb_agg(jsonb_build_object('kind',a->'kind','sourceRef',a->'sourceRef','latitude',a->'latitude','longitude',a->'longitude','radiusKm',a->'radiusKm')) FROM jsonb_array_elements(p_row#>'{envelope,profile,workAreas}') a),'[]'::jsonb) ELSE coalesce(p_row#>'{envelope,profile,workAreas}','null'::jsonb) END,true);
 WHEN 5 THEN RETURN jsonb_build_object('worker_account_id',p_row#>'{worker_account_id}','category_id',p_row#>'{category_id}','execution_scope',p_row#>'{execution_scope}','source_review_id',p_row#>'{source_review_id}','source_request_key',p_row#>'{source_request_key}','confirmed_at',p_row#>'{confirmed_at}','active',p_row#>'{active}','handoff',p_row#>'{handoff}');
 WHEN 6 THEN RETURN jsonb_build_object('worker_account_id',p_row#>'{worker_account_id}','category_id',p_row#>'{category_id}','confirmed_at',p_row#>'{confirmed_at}','excluded',p_row#>'{excluded}','origin',p_row#>'{origin}','updated_at',p_row#>'{updated_at}');
 WHEN 7 THEN RETURN jsonb_set(jsonb_build_object('owner_account_id',p_row#>'{owner_account_id}','request_key',p_row#>'{request_key}','source_review_id',p_row#>'{source_review_id}','purpose',p_row#>'{purpose}','catalog_version',p_row#>'{catalog_version}','result',jsonb_build_object('schema',p_row#>'{result,schema}','status',p_row#>'{result,status}')),'{result,items}',coalesce((SELECT jsonb_agg(jsonb_build_object('categoryId',i->'categoryId','mode',i->'mode','handoff',i->'handoff')) FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_row#>'{result,items}')='array' THEN p_row#>'{result,items}' ELSE '[]'::jsonb END) i),'[]'::jsonb),true);
 WHEN 8 THEN RETURN jsonb_build_object('owner_account_id',p_row#>'{owner_account_id}','request_key',p_row#>'{request_key}','source_review_id',p_row#>'{source_review_id}','profile_id',p_row#>'{profile_id}','catalog_version',p_row#>'{catalog_version}','bound_at',p_row#>'{bound_at}','result',jsonb_build_object('status',p_row#>'{result,status}'));
 WHEN 9 THEN RETURN jsonb_build_object('worker_profile_id',p_row#>'{worker_profile_id}','worker_account_id',p_row#>'{worker_account_id}','modes',p_row#>'{modes}','consent_source',p_row#>'{consent_source}','confirmed_at',p_row#>'{confirmed_at}');
 WHEN 10 THEN RETURN jsonb_build_object('id',p_row#>'{id}','worker_account_id',p_row#>'{worker_account_id}','worker_profile_id',p_row#>'{worker_profile_id}','agreement_id',p_row#>'{agreement_id}','state',p_row#>'{state}','starts_at',p_row#>'{starts_at}','ends_at',p_row#>'{ends_at}');
 WHEN 11 THEN RETURN jsonb_build_object('account_id',p_row#>'{account_id}','lineage',p_row#>'{lineage}');
 WHEN 12 THEN RETURN jsonb_build_object('blocker_account_id',p_row#>'{blocker_account_id}','blocked_account_id',p_row#>'{blocked_account_id}','active',p_row#>'{active}');
 WHEN 13 THEN RETURN jsonb_build_object('id',p_row#>'{id}','need_id',p_row#>'{need_id}','worker_account_id',p_row#>'{worker_account_id}','status',p_row#>'{status}','created_at',p_row#>'{created_at}','submitted_against_need_revision',p_row#>'{submitted_against_need_revision}','response_kind',p_row#>'{response_kind}');
 WHEN 14 THEN RETURN jsonb_build_object('id',p_row#>'{id}','need_id',p_row#>'{need_id}','need_revision',p_row#>'{need_revision}','worker_account_id',p_row#>'{worker_account_id}');
 ELSE RAISE EXCEPTION 'DISPATCH_FACT_SOURCE_NOT_ADMITTED'; END CASE;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_project_v1(smallint,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_key_v1(p_source smallint,p_row jsonb) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog'
AS $fn$ SELECT jsonb_agg(p_row->k.value ORDER BY k.ordinality)::text
 FROM jsonb_array_elements(private.dispatch_match_fact_sources_v1()) s,
 LATERAL jsonb_array_elements_text(s->'key') WITH ORDINALITY k(value,ordinality)
 WHERE (s->>'source_kind')::smallint=p_source $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_key_v1(smallint,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_capture_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE spec jsonb;kind smallint;old_doc jsonb;new_doc jsonb;image jsonb;current_doc jsonb;
 old_key text;new_key text;predicate text;owned uuid;peer uuid;profile uuid;need uuid;
BEGIN
 SELECT s INTO spec FROM jsonb_array_elements(private.dispatch_match_fact_sources_v1()) s
 WHERE s->>'relation'=TG_TABLE_SCHEMA||'.'||TG_TABLE_NAME;
 IF spec IS NULL OR TG_OP NOT IN('INSERT','UPDATE','DELETE') THEN RAISE EXCEPTION 'DISPATCH_FACT_SOURCE_NOT_ADMITTED'; END IF;
 kind:=(spec->>'source_kind')::smallint;
 IF TG_OP<>'INSERT' THEN old_doc:=to_jsonb(OLD);old_key:=private.dispatch_match_fact_key_v1(kind,old_doc);END IF;
 IF TG_OP<>'DELETE' THEN new_doc:=to_jsonb(NEW);new_key:=private.dispatch_match_fact_key_v1(kind,new_doc);END IF;
 IF TG_OP='UPDATE' AND old_key=new_key
  AND private.dispatch_match_fact_project_v1(kind,old_doc)=private.dispatch_match_fact_project_v1(kind,new_doc) THEN RETURN NEW; END IF;
 SELECT string_agg(format('t.%I=v.%I',k,k),' AND ') INTO predicate FROM jsonb_array_elements_text(spec->'key') k;
 -- Read the current row by its verified primary/unique key. An AFTER trigger can
 -- have recursively changed it; writing stale outer NEW would lose that fact.
 FOR image IN SELECT d FROM (VALUES(old_doc),(new_doc)) docs(d)
  WHERE d IS NOT NULL AND (TG_OP<>'UPDATE' OR d=new_doc OR old_key IS DISTINCT FROM new_key) LOOP
  EXECUTE format('SELECT to_jsonb(t) FROM %I.%I t CROSS JOIN LATERAL jsonb_populate_record(NULL::%I.%I,$1) v WHERE %s',
   TG_TABLE_SCHEMA,TG_TABLE_NAME,TG_TABLE_SCHEMA,TG_TABLE_NAME,predicate) INTO current_doc USING image;
  owned:=((coalesce(current_doc,image))->>(spec->>'export_owner'))::uuid;
  peer:=((coalesce(current_doc,image))->>(spec->>'peer_column'))::uuid;
  profile:=((coalesce(current_doc,image))->>(spec->>'profile_column'))::uuid;
  need:=((coalesce(current_doc,image))->>(spec->>'need_column'))::uuid;
  INSERT INTO private.dispatch_match_facts_v1(source_kind,entity_key,owner_account_id,peer_account_id,worker_profile_id,need_id,deleted,payload)
  VALUES(kind,private.dispatch_match_fact_key_v1(kind,image),owned,peer,profile,need,current_doc IS NULL,
   private.dispatch_match_fact_project_v1(kind,current_doc));
 END LOOP;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_capture_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_backfill_v1() RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE s jsonb;written bigint;total bigint:=0;
BEGIN
 IF EXISTS(SELECT 1 FROM private.dispatch_match_facts_v1) THEN RAISE EXCEPTION 'DISPATCH_FACT_BACKFILL_REQUIRES_EMPTY_HISTORY'; END IF;
 -- The deployable installer must hold all source write locks and create their
 -- triggers in the same transaction. This one-time read is never a publisher.
 FOR s IN SELECT value FROM jsonb_array_elements(private.dispatch_match_fact_sources_v1()) LOOP
  EXECUTE format('INSERT INTO private.dispatch_match_facts_v1(source_kind,entity_key,owner_account_id,peer_account_id,worker_profile_id,need_id,payload)
   SELECT %s,private.dispatch_match_fact_key_v1(%s::smallint,d),
    (d->>%L)::uuid,(d->>%L)::uuid,(d->>%L)::uuid,(d->>%L)::uuid,
    private.dispatch_match_fact_project_v1(%s::smallint,d)
   FROM (SELECT to_jsonb(t) d FROM %I.%I t) rows',
   s->>'source_kind',s->>'source_kind',s->>'export_owner',s->>'peer_column',s->>'profile_column',s->>'need_column',
   s->>'source_kind',split_part(s->>'relation','.',1),split_part(s->>'relation','.',2));
  GET DIAGNOSTICS written=ROW_COUNT;total:=total+written;
 END LOOP;
 RETURN total;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_backfill_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_rows_v1(p_source smallint,p_snapshot pg_snapshot,p_publisher xid8,p_barrier bigint,
 p_accounts uuid[] DEFAULT NULL,p_need_id uuid DEFAULT NULL) RETURNS SETOF jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET plan_cache_mode TO 'force_generic_plan'
AS $fn$ BEGIN
 IF p_source NOT BETWEEN 1 AND 14 OR p_snapshot IS NULL OR p_publisher IS NULL OR p_barrier IS NULL THEN
  RAISE EXCEPTION 'DISPATCH_FACT_WITNESS_INVALID'; END IF;
 IF p_accounts IS NULL THEN
  RETURN QUERY WITH latest AS MATERIALIZED(
   SELECT DISTINCT ON(h.entity_key) h.payload,h.deleted,h.need_id FROM private.dispatch_match_facts_v1 h
   WHERE h.source_kind=p_source AND h.revision<p_barrier
    AND (h.writer_xid=p_publisher OR pg_visible_in_snapshot(h.writer_xid,p_snapshot))
   ORDER BY h.entity_key,h.revision DESC)
  SELECT payload FROM latest WHERE NOT deleted AND (p_need_id IS NULL OR need_id=p_need_id);
 ELSE
  -- Select candidate keys by indexed ownership first, but resolve their newest
  -- visible version without that filter. Otherwise an owner/Need change could
  -- resurrect a preceding row under its old owner's historical key.
  RETURN QUERY WITH candidate_keys AS MATERIALIZED(
   SELECT DISTINCT h.entity_key FROM unnest(p_accounts) a(id)
    JOIN private.dispatch_match_facts_v1 h ON h.source_kind=p_source AND h.owner_account_id=a.id
   UNION
   SELECT DISTINCT h.entity_key FROM unnest(p_accounts) a(id)
    JOIN private.dispatch_match_facts_v1 h ON h.source_kind=p_source AND h.peer_account_id=a.id
  ), latest AS MATERIALIZED(
   SELECT h.* FROM candidate_keys k CROSS JOIN LATERAL(
    SELECT f.payload,f.deleted,f.owner_account_id,f.peer_account_id,f.need_id
     FROM private.dispatch_match_facts_v1 f
     WHERE f.source_kind=p_source AND f.entity_key=k.entity_key AND f.revision<p_barrier
      AND (f.writer_xid=p_publisher OR pg_visible_in_snapshot(f.writer_xid,p_snapshot))
     ORDER BY f.revision DESC LIMIT 1) h)
  SELECT payload FROM latest WHERE NOT deleted
   AND (owner_account_id=ANY(p_accounts) OR peer_account_id=ANY(p_accounts))
   AND (p_need_id IS NULL OR need_id=p_need_id);
 END IF;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_rows_v1(smallint,pg_snapshot,xid8,bigint,uuid[],uuid) FROM PUBLIC,anon,authenticated,service_role;

-- SQL-M02 shared taxonomy predicate and indexed current input adapter.
-- The immutable publication adapter supplies the exact same projected columns.
-- Source-only until full publisher/queue/privacy/native qualification.
CREATE FUNCTION private.dispatch_match_current_rows_v1(p_source smallint,p_accounts uuid[],p_need_id uuid DEFAULT NULL)
 RETURNS SETOF jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
 SET plan_cache_mode TO 'force_generic_plan'
AS $fn$ BEGIN
 IF p_accounts IS NULL THEN RAISE EXCEPTION 'DISPATCH_CURRENT_INPUT_ACCOUNTS_REQUIRED'; END IF;
 CASE p_source
 WHEN 1 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(1::smallint,to_jsonb(r))
  FROM (SELECT t.id,t.account_id,t.kind,t.profile_status,t.radius_km,t.operating_country_code,t.worker_dispatch_eligible_since FROM public.app_profiles t WHERE (t.account_id=ANY(p_accounts))) r;
 WHEN 2 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(2::smallint,to_jsonb(r))
  FROM (SELECT t.worker_profile_id,t.worker_account_id,t.proactive_notifications,t.approximate_lat,t.approximate_lng FROM public.worker_match_preferences t WHERE (t.worker_account_id=ANY(p_accounts))) r;
 WHEN 3 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(3::smallint,to_jsonb(r))
  FROM (SELECT t.review_id,t.account_id,t.client_request_id,t.created_at,t.receipt FROM private.worker_ai_saves t WHERE (t.account_id=ANY(p_accounts))) r;
 WHEN 4 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(4::smallint,to_jsonb(r))
  FROM (SELECT t.id,t.account_id,t.envelope FROM private.worker_ai_reviews t WHERE (t.account_id=ANY(p_accounts))) r;
 WHEN 5 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(5::smallint,to_jsonb(r))
  FROM (SELECT t.worker_account_id,t.category_id,t.execution_scope,t.source_review_id,t.source_request_key,t.confirmed_at,t.active,t.handoff FROM private.taxonomy_confirmed_worker_modes_v1 t WHERE (t.worker_account_id=ANY(p_accounts))) r;
 WHEN 6 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(6::smallint,to_jsonb(r))
  FROM (SELECT t.worker_account_id,t.category_id,t.confirmed_at,t.excluded,t.origin,t.updated_at FROM private.work_taxonomy_worker_capabilities t WHERE (t.worker_account_id=ANY(p_accounts))) r;
 WHEN 7 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(7::smallint,to_jsonb(r))
  FROM (SELECT t.owner_account_id,t.request_key,t.source_review_id,t.purpose,t.catalog_version,t.result FROM private.work_taxonomy_review_batches_v1 t WHERE (t.owner_account_id=ANY(p_accounts))) r;
 WHEN 8 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(8::smallint,to_jsonb(r))
  FROM (SELECT t.owner_account_id,t.request_key,t.source_review_id,t.profile_id,t.catalog_version,t.bound_at,t.result FROM private.work_taxonomy_worker_bindings_v1 t WHERE (t.owner_account_id=ANY(p_accounts))) r;
 WHEN 9 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(9::smallint,to_jsonb(r))
  FROM (SELECT t.worker_profile_id,t.worker_account_id,t.modes,t.consent_source,t.confirmed_at FROM private.worker_execution_mode_choices t WHERE (t.worker_account_id=ANY(p_accounts))) r;
 WHEN 10 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(10::smallint,to_jsonb(r))
  FROM (SELECT t.id,t.worker_account_id,t.worker_profile_id,t.agreement_id,t.state,t.starts_at,t.ends_at FROM private.worker_calendar_events t WHERE (t.worker_account_id=ANY(p_accounts))) r;
 WHEN 11 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(11::smallint,to_jsonb(r))
  FROM (SELECT t.account_id,t.lineage FROM private.account_lineage_v5 t WHERE (t.account_id=ANY(p_accounts))) r;
 WHEN 12 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(12::smallint,to_jsonb(r))
  FROM (SELECT t.blocker_account_id,t.blocked_account_id,t.active FROM private.account_blocks t WHERE (t.blocker_account_id=ANY(p_accounts) OR t.blocked_account_id=ANY(p_accounts))) r;
 WHEN 13 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(13::smallint,to_jsonb(r))
  FROM (SELECT t.id,t.need_id,t.worker_account_id,t.status,t.created_at,t.submitted_against_need_revision,t.response_kind FROM public.marketplace_responses t WHERE (t.worker_account_id=ANY(p_accounts)) AND t.need_id=p_need_id) r;
 WHEN 14 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(14::smallint,to_jsonb(r))
  FROM (SELECT t.id,t.need_id,t.need_revision,t.worker_account_id FROM public.opportunity_deliveries t WHERE (t.worker_account_id=ANY(p_accounts)) AND t.need_id=p_need_id) r;
 ELSE RAISE EXCEPTION 'DISPATCH_FACT_SOURCE_NOT_ADMITTED'; END CASE;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_current_rows_v1(smallint,uuid[],uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.taxonomy_need_inputs_v3(p_need_id uuid,p_scope text DEFAULT NULL) RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE n public.needs;handoff jsonb;scopes jsonb:='{}'::jsonb;scope text;admitted boolean;witness jsonb;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=p_need_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT d.handoff INTO handoff FROM public.need_requirement_details d WHERE d.need_id=n.id;
 FOREACH scope IN ARRAY CASE WHEN p_scope IS NULL THEN ARRAY['ON_SITE','REMOTE'] ELSE ARRAY[p_scope] END LOOP
  IF scope NOT IN('ON_SITE','REMOTE') THEN RAISE EXCEPTION 'DISPATCH_SCOPE_INVALID'; END IF;
  admitted:=private.taxonomy_need_scope_admitted_v2(n.id,scope) IS TRUE;
  witness:='[]'::jsonb;
  IF admitted THEN
   SELECT coalesce(jsonb_agg(jsonb_build_object('category_id',w.category_id,'depth',w.depth,'mode_supported',w.mode_supported) ORDER BY w.depth,w.category_id),'[]'::jsonb)
    INTO witness FROM private.taxonomy_service_path_witness_v2(n.category_id,scope) w;
  END IF;
  scopes:=scopes||jsonb_build_object(scope,jsonb_build_object('admitted',admitted,'path',witness));
 END LOOP;
 RETURN jsonb_build_object('need',jsonb_build_object('id',n.id,'category_id',n.category_id,'revision',n.revision,
  'requester_account_id',n.requester_account_id,'execution_location_mode',n.execution_location_mode),'handoff',handoff,'scopeWitness',scopes);
END $fn$;
REVOKE ALL ON FUNCTION private.taxonomy_need_inputs_v3(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.taxonomy_scope_fit_facts_v3(p_task jsonb,p_inputs jsonb,p_scope text)
 RETURNS TABLE(worker_account_id uuid,tier text) LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog'
 SET plan_cache_mode TO 'force_generic_plan'
AS $fn$ BEGIN
 RETURN QUERY WITH input_profiles AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'1','[]'::jsonb)) AS r(id uuid,account_id uuid,kind text,profile_status text,radius_km integer,operating_country_code text,worker_dispatch_eligible_since timestamp with time zone)),
 input_saves AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'3','[]'::jsonb)) AS r(review_id uuid,account_id uuid,client_request_id uuid,receipt jsonb,created_at timestamp with time zone)),
 input_modes AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'5','[]'::jsonb)) AS r(worker_account_id uuid,category_id uuid,execution_scope text,source_review_id uuid,source_request_key uuid,confirmed_at timestamp with time zone,active boolean,handoff jsonb)),
 input_capabilities AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'6','[]'::jsonb)) AS r(worker_account_id uuid,category_id uuid,confirmed_at timestamp with time zone,excluded boolean,origin text,updated_at timestamp with time zone)),
 input_batches AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'7','[]'::jsonb)) AS r(owner_account_id uuid,request_key uuid,purpose text,source_review_id uuid,catalog_version bigint,result jsonb)),
 input_bindings AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'8','[]'::jsonb)) AS r(owner_account_id uuid,request_key uuid,source_review_id uuid,profile_id uuid,catalog_version bigint,result jsonb,bound_at timestamp with time zone)),
 input_choices AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'9','[]'::jsonb)) AS r(worker_profile_id uuid,worker_account_id uuid,modes text[],consent_source text,confirmed_at timestamp with time zone)),
 need AS MATERIALIZED(
  SELECT n.*,p_task->'handoff' handoff FROM jsonb_to_record(p_task->'need') AS n(id uuid,category_id uuid,revision integer,requester_account_id uuid,execution_location_mode text)
  WHERE n.category_id IS NOT NULL AND n.revision IS NOT NULL AND n.requester_account_id IS NOT NULL
   AND p_scope IN('ON_SITE','REMOTE') AND n.execution_location_mode IN('REMOTE','STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
   AND (p_scope<>'ON_SITE' OR n.execution_location_mode<>'REMOTE')
   AND (p_scope<>'REMOTE' OR private.taxonomy_handoff_valid_v1(p_task->'handoff') IS TRUE)
   AND p_task#>ARRAY['scopeWitness',p_scope,'admitted']='true'::jsonb
 ), path AS MATERIALIZED(
  SELECT w.* FROM need n CROSS JOIN LATERAL jsonb_to_recordset(coalesce(p_task#>ARRAY['scopeWitness',p_scope,'path'],'[]'::jsonb))
   AS w(category_id uuid,depth integer,mode_supported boolean)
 )
 SELECT m.worker_account_id,CASE WHEN min(w.depth)=0 THEN 'EXACT' ELSE 'INHERITED_STANDARD' END
 FROM need n CROSS JOIN path w
 JOIN input_modes m ON m.category_id=w.category_id
 JOIN input_capabilities cap ON cap.worker_account_id=m.worker_account_id
  AND cap.category_id=m.category_id AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED'
  AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
 JOIN input_saves saved ON saved.account_id=m.worker_account_id
  AND saved.review_id=m.source_review_id AND saved.client_request_id=m.source_request_key
 JOIN input_batches batch ON batch.owner_account_id=m.worker_account_id
  AND batch.request_key=m.source_request_key AND batch.source_review_id=m.source_review_id
  AND batch.purpose='WORKER_CAPABILITY'
 JOIN input_bindings b ON b.owner_account_id=m.worker_account_id
  AND b.request_key=m.source_request_key AND b.source_review_id=m.source_review_id
  AND b.catalog_version=batch.catalog_version AND b.bound_at=m.confirmed_at
 JOIN input_profiles profile ON profile.id=b.profile_id AND profile.account_id=m.worker_account_id
  AND profile.kind='WORKER' AND profile.profile_status='ACTIVE'
 JOIN input_choices choice ON choice.worker_profile_id=b.profile_id
  AND choice.worker_account_id=m.worker_account_id
 WHERE w.mode_supported AND m.active AND m.execution_scope=p_scope AND m.worker_account_id<>n.requester_account_id
  AND choice.consent_source='EXPLICIT_PROFILE_REVIEW' AND choice.confirmed_at=m.confirmed_at
  AND p_scope=ANY(choice.modes)
  AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
  AND saved.receipt->>'profileStatus'='ACTIVE' AND saved.receipt->>'profileId'=b.profile_id::text
  AND b.bound_at>=saved.created_at
  AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
  AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
  AND NOT EXISTS(SELECT 1 FROM input_saves newer
   WHERE newer.account_id=saved.account_id AND newer.review_id<>saved.review_id
    AND newer.receipt->>'profileId'=b.profile_id::text AND newer.created_at>=saved.created_at)
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
   THEN batch.result->'items' ELSE '[]'::jsonb END) item
   WHERE item->>'categoryId'=w.category_id::text AND item->>'mode'=p_scope
    AND (p_scope='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM m.handoff))
  AND NOT EXISTS(SELECT 1 FROM path blocked
   JOIN input_capabilities exclusion ON exclusion.category_id=blocked.category_id
    AND exclusion.worker_account_id=m.worker_account_id AND exclusion.excluded
   WHERE blocked.depth<=w.depth)
  AND (p_scope='ON_SITE' OR private.taxonomy_handoff_compatible_v1(n.handoff,m.handoff) IS TRUE)
 GROUP BY m.worker_account_id;
END $fn$;
REVOKE ALL ON FUNCTION private.taxonomy_scope_fit_facts_v3(jsonb,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.taxonomy_scope_fit_v2(p_need_id uuid,p_worker_account_id uuid,p_scope text)
 RETURNS text LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog'
AS $fn$
DECLARE task jsonb;inputs jsonb:='{}'::jsonb;kind smallint;source_rows jsonb;result text;
BEGIN
 IF p_need_id IS NULL OR p_worker_account_id IS NULL OR p_scope IS NULL OR p_scope NOT IN('ON_SITE','REMOTE') THEN RETURN 'NO_SAFE_MATCH'; END IF;
 task:=private.taxonomy_need_inputs_v3(p_need_id,p_scope);
 IF task IS NULL OR task#>ARRAY['scopeWitness',p_scope,'admitted'] IS DISTINCT FROM 'true'::jsonb
  OR task#>>'{need,requester_account_id}'=p_worker_account_id::text
  OR (p_scope='ON_SITE' AND task#>>'{need,execution_location_mode}'='REMOTE')
  OR (p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(task->'handoff') IS NOT TRUE) THEN RETURN 'NO_SAFE_MATCH'; END IF;
 FOREACH kind IN ARRAY ARRAY[1,3,5,6,7,8,9]::smallint[] LOOP
  SELECT coalesce(jsonb_agg(r),'[]'::jsonb) INTO source_rows FROM private.dispatch_match_current_rows_v1(kind,ARRAY[p_worker_account_id],p_need_id) r;
  inputs:=inputs||jsonb_build_object(kind::text,source_rows);
 END LOOP;
 SELECT f.tier INTO result FROM private.taxonomy_scope_fit_facts_v3(task,inputs,p_scope) f WHERE f.worker_account_id=p_worker_account_id;
 RETURN coalesce(result,'NO_SAFE_MATCH');
END $fn$;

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

DO $measure$
DECLARE p record;t timestamptz;sample numeric;old_total numeric:=0;new_total numeric:=0;old_max numeric:=0;new_max numeric:=0;
 old_value jsonb;new_value jsonb;calls integer:=0;observations jsonb:='[]'::jsonb;
BEGIN
 FOR p IN SELECT a.n,a.worker_profile_id,f.first_refusal FROM m02_bench_accounts a CROSS JOIN(VALUES(false),(true)) f(first_refusal)
  WHERE a.n IN(1,2,6000,12000,12001) ORDER BY a.n,f.first_refusal LOOP
  t:=clock_timestamp();old_value:=private.worker_need_fit_before_m02(md5('m02-bench-need')::uuid,p.worker_profile_id,p.first_refusal);
  sample:=extract(epoch FROM clock_timestamp()-t)*1000;old_total:=old_total+sample;old_max:=greatest(old_max,sample);
  observations:=observations||jsonb_build_array(jsonb_build_object('position',p.n,'firstRefusal',p.first_refusal,'oldMs',sample));
  t:=clock_timestamp();new_value:=private.worker_need_fit_v1(md5('m02-bench-need')::uuid,p.worker_profile_id,p.first_refusal);
  sample:=extract(epoch FROM clock_timestamp()-t)*1000;new_total:=new_total+sample;new_max:=greatest(new_max,sample);
  observations:=jsonb_set(observations,ARRAY[(jsonb_array_length(observations)-1)::text],observations->(jsonb_array_length(observations)-1)||jsonb_build_object('newMs',sample));
  IF old_value IS DISTINCT FROM new_value THEN RAISE EXCEPTION 'M02_CURRENT_ADAPTER_PARITY_FAILED %',p.n;END IF;
  calls:=calls+1;
 END LOOP;
 RAISE EXCEPTION USING MESSAGE='M02_CURRENT_ADAPTER_MEASUREMENT_ROLLBACK:'||jsonb_build_object(
  'workers',12000,'scalarCalls',calls,'exactJsonMismatches',0,'originalTotalMs',old_total,'originalMaxMs',old_max,
  'currentTotalMs',new_total,'currentMaxMs',new_max,'observations',observations,
  'scope','NATIVE_CURRENT_TAXONOMY_ADAPTER_UNCHANGED_FIT_BODY','r13Qualified',false,'installation',false)::text;
END $measure$;
ROLLBACK;
