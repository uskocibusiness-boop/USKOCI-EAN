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
