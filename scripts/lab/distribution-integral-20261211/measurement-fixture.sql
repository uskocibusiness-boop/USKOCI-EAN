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
 FROM generate_series(0,1001) n;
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
 WHERE worker_account_id=md5('m02-bench-account-1001')::uuid;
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
 SELECT count(*) INTO expected FROM m02_bench_accounts WHERE n>0 AND n<1001;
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
  WHERE worker_account_id=md5('m02-bench-account-1001')::uuid;
 IF private.dispatch_current_candidate_admitted_v2(md5('m02-bench-need')::uuid,md5('m02-bench-worker-1001')::uuid) IS NOT TRUE
  OR private.dispatch_cheap_candidate_admitted(md5('m02-bench-need')::uuid,md5('m02-bench-worker-1001')::uuid) IS DISTINCT FROM false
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
