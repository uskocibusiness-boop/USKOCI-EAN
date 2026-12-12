BEGIN;
SET LOCAL statement_timeout='90s';
SET LOCAL lock_timeout='5s';
DO $m02_lab_guard$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR current_setting('transaction_isolation')<>'read committed'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR to_regclass('private.dispatch_match_facts_v1') IS NULL
  OR to_regclass('private.dispatch_publications_v1') IS NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NULL
  OR EXISTS(SELECT 1 FROM auth.users)
  OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM public.needs)
  OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'M02_POSITIVE_PROBE_WRONG_OR_NONEMPTY_LAB'; END IF;
END $m02_lab_guard$;
-- The existing measurement seed intentionally bypasses business triggers only
-- while adding synthetic fixtures. M02 facts are then backfilled and all tested
-- publication/dispatch/event writes run with normal triggers.
SET LOCAL session_replication_role=replica;
CREATE TEMP TABLE m02_bench_accounts ON COMMIT DROP AS
 SELECT n,md5('m02-bench-account-'||n)::uuid AS id,
 md5('m02-bench-requester-'||n)::uuid AS requester_profile_id,
 md5('m02-bench-worker-'||n)::uuid AS worker_profile_id
 FROM generate_series(0,1) n;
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
CREATE TEMP TABLE m02_positive_result(result jsonb) ON COMMIT DROP;
DO $m02_positive$ DECLARE
 backfilled bigint; first jsonb; replay jsonb; member_count integer;
 deliveries integer; events integer; in_app integer; push_created integer;
BEGIN
 backfilled:=private.dispatch_match_fact_backfill_v1();
 IF backfilled<9 OR (SELECT count(*) FROM private.dispatch_match_facts_v1
   WHERE source_kind=5 AND owner_account_id=md5('m02-bench-account-1')::uuid)<>1
 THEN RAISE EXCEPTION 'M02_POSITIVE_BACKFILL_MISSING'; END IF;
 IF coalesce((private.worker_need_fit_v1(md5('m02-bench-need')::uuid,
   md5('m02-bench-worker-1')::uuid,false)->>'matches')::boolean,false) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'M02_POSITIVE_SEED_NOT_ELIGIBLE'; END IF;
 IF private.capture_dispatch_publication_v1(md5('m02-bench-need')::uuid) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'M02_POSITIVE_PUBLICATION_NOT_CAPTURED'; END IF;
 PERFORM private.enqueue_dispatch(md5('m02-bench-need')::uuid,statement_timestamp());
 first:=private.dispatch_next_wave(md5('m02-bench-need')::uuid);
 replay:=private.dispatch_next_wave(md5('m02-bench-need')::uuid);
 SELECT count(*) INTO member_count FROM private.dispatch_publication_members_v1
  WHERE need_id=md5('m02-bench-need')::uuid AND worker_account_id=md5('m02-bench-account-1')::uuid
   AND delivery_outcome='DELIVERED' AND delivery_checked_at IS NOT NULL;
 SELECT count(*) INTO deliveries FROM public.opportunity_deliveries
  WHERE need_id=md5('m02-bench-need')::uuid AND worker_account_id=md5('m02-bench-account-1')::uuid;
 SELECT count(*) INTO events FROM public.user_activity_events
  WHERE entity_type='NEED' AND entity_id=md5('m02-bench-need')::uuid
   AND event_type='OPPORTUNITY_AVAILABLE' AND recipient_user_id=md5('m02-bench-account-1')::uuid;
 SELECT count(*) INTO in_app FROM public.notification_deliveries d
  JOIN public.user_activity_events e ON e.id=d.event_id
  WHERE e.entity_type='NEED' AND e.entity_id=md5('m02-bench-need')::uuid
   AND e.recipient_user_id=md5('m02-bench-account-1')::uuid AND d.channel='IN_APP'
   AND d.state='CREATED';
 SELECT count(*) INTO push_created FROM public.notification_deliveries d
  JOIN public.user_activity_events e ON e.id=d.event_id
  WHERE e.entity_type='NEED' AND e.entity_id=md5('m02-bench-need')::uuid
   AND d.channel='PUSH' AND d.state='CREATED';
 IF first->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (first->>'inserted')::integer<>1
  OR (first#>>'{audienceScan,added}')::integer<>1
  OR replay->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (replay->>'inserted')::integer<>0
  OR member_count<>1 OR deliveries<>1 OR events<>1 OR in_app<>1
  OR push_created<>0 OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR (SELECT count(*) FROM private.dispatch_publications_v1
    WHERE need_id=md5('m02-bench-need')::uuid AND audience_completed_at IS NOT NULL
     AND distribution_completed_at IS NOT NULL)<>1
 THEN RAISE EXCEPTION
  'M02_POSITIVE_AUDIENCE_EVENT_FAILED first=% replay=% member=% delivery=% event=% in_app=% push_created=%',
  first,replay,member_count,deliveries,events,in_app,push_created;
 END IF;
 INSERT INTO m02_positive_result VALUES(jsonb_build_object(
  'status','M02_LAB_AUDIENCE_IN_APP_ROLLBACK_PASS',
  'originalMembers',member_count,'opportunityDeliveries',deliveries,
  'activityEvents',events,'inAppCreated',in_app,'pushCreated',push_created,
  'netRequests',0,'replayInserted',0,'backfilledFacts',backfilled,
  'transaction','ROLLBACK'));
END $m02_positive$;
SELECT result FROM m02_positive_result;
ROLLBACK;
