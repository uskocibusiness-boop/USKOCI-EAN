BEGIN;
SET LOCAL statement_timeout='120s';
SET LOCAL lock_timeout='5s';
DO $signed_m02_guard$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR EXISTS(SELECT 1 FROM auth.users)
  OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM public.needs)
  OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR EXISTS(SELECT 1 FROM cron.job WHERE active AND jobname NOT IN
   ('uskoci_cron_log_cleanup','uskoci_dispatch_drain','uskoci_marketplace_tick'))
  OR (SELECT count(*) FROM cron.job WHERE active)<>3
  OR to_regclass('private.dispatch_match_facts_v1') IS NULL
  OR to_regclass('private.dispatch_publications_v1') IS NULL
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'SIGNED_M02_WRONG_OR_NONEMPTY_LAB'; END IF;
END $signed_m02_guard$;
-- Reuse the measurement fixture's worker source only. Its bypass is limited
-- to synthetic seed inserts; all canonical requester and dispatch writes run
-- with normal triggers and RLS.
SET LOCAL session_replication_role=replica;
CREATE TEMP TABLE m02_bench_accounts ON COMMIT DROP AS
 SELECT n,md5('m02-bench-account-'||n)::uuid AS id,
 md5('m02-bench-requester-'||n)::uuid AS requester_profile_id,
 md5('m02-bench-worker-'||n)::uuid AS worker_profile_id
 FROM generate_series(1,1) n;
CREATE TEMP TABLE m02_bench_category ON COMMIT DROP AS
 SELECT c.id,c.label,(SELECT max(catalog_version) FROM private.work_taxonomy_categories) AS catalog_version
 FROM private.work_taxonomy_categories c WHERE c.id='a1300000-0000-4000-8000-000000000078' AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
 AND EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(c.id,'REMOTE') w WHERE w.depth=0 AND w.mode_supported)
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
INSERT INTO private.taxonomy_confirmed_worker_modes_v1(worker_account_id,category_id,execution_scope,source_review_id,source_request_key,confirmed_at,active,handoff)
 SELECT a.id,c.id,'REMOTE',md5('m02-bench-review-'||a.n)::uuid,md5('m02-bench-command-'||a.n)::uuid,date_trunc('day',now())-interval '150 days',true,jsonb_build_object('required',false)
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.worker_ai_saves(review_id,account_id,client_request_id,receipt,created_at)
 SELECT md5('m02-bench-review-'||n)::uuid,id,md5('m02-bench-command-'||n)::uuid,
 jsonb_build_object('saved',true,'authoritative',true,'profileStatus','ACTIVE','profileId',worker_profile_id),date_trunc('day',now())-interval '151 days'
 FROM m02_bench_accounts WHERE n>0;
INSERT INTO private.work_taxonomy_review_batches_v1(owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 SELECT a.id,md5('m02-bench-command-'||a.n)::uuid,'WORKER_CAPABILITY',md5('m02-bench-review-'||a.n)::uuid,
 repeat('a',64),repeat('b',64),'[]',c.catalog_version,
 jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2','items',jsonb_build_array(jsonb_build_object('categoryId',c.id,'mode','REMOTE','handoff',jsonb_build_object('required',false))))
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.work_taxonomy_worker_bindings_v1(owner_account_id,request_key,source_review_id,profile_id,catalog_version,result,bound_at)
 SELECT a.id,md5('m02-bench-command-'||a.n)::uuid,md5('m02-bench-review-'||a.n)::uuid,a.worker_profile_id,c.catalog_version,
 '{"status":"BOUND_WORKER_SERVICES_V2"}',date_trunc('day',now())-interval '150 days'
 FROM m02_bench_accounts a CROSS JOIN m02_bench_category c WHERE a.n>0;
INSERT INTO private.worker_execution_mode_choices(worker_profile_id,worker_account_id,modes,consent_source,confirmed_at)
 SELECT worker_profile_id,id,ARRAY['REMOTE'],'EXPLICIT_PROFILE_REVIEW',date_trunc('day',now())-interval '150 days'
 FROM m02_bench_accounts WHERE n>0;

SET LOCAL session_replication_role=origin;
DO $signed_m02_worker$ DECLARE n bigint; BEGIN
 n:=private.dispatch_match_fact_backfill_v1();
 IF n<1 OR (SELECT count(*) FROM private.dispatch_match_facts_v1
   WHERE source_kind=5 AND owner_account_id=md5('m02-bench-account-1')::uuid)<>1
 THEN RAISE EXCEPTION 'SIGNED_M02_WORKER_FACT_NOT_CAPTURED: %',n; END IF;
END $signed_m02_worker$;
-- Runs inside native-rollback-probe.sql after CORE + CONFIG + REFERENCE.
-- Real auth bootstrap, fact validation, location normalization, signed review,
-- acceptance, canonical draft writing, policy provenance, publication trigger,
-- dispatch scheduling and idempotency all execute unchanged.
-- The classification hint and service evaluator outcome below are controlled
-- synthetic inputs. They do not claim an external Gemini evaluation occurred.

SELECT set_config('request.jwt.claims','{}',true);
-- Other fresh qualification stages may already have activated R10 policies.
-- Publication must leave their exact bindings unchanged, not assume NULL.
SELECT set_config('uskoci.lab_publication_closure_binding_md5',
  coalesce(md5(private.closure_binding_v5()::text),'NULL'),true);
SELECT set_config('uskoci.lab_publication_erasure_binding_md5',
  coalesce(md5(private.closure_erasure_binding_v5()::text),'NULL'),true);
SELECT set_config('uskoci.lab_publication_export_binding_md5',
  coalesce(md5(private.data_export_policy_binding()::text),'NULL'),true);
INSERT INTO auth.users(id,email,created_at,raw_user_meta_data)
 VALUES('00000000-0000-4000-8000-00000000c601','synthetic-publication@lab.uskoci.invalid',now(),
   '{"full_name":"Sintetička provera objave","adult_self_attested_v1":true}'::jsonb);
INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 VALUES
 ('00000000-0000-4000-8000-00000000c611','00000000-0000-4000-8000-00000000c601','NEED_INTAKE','OPEN','NEED_FACT_V2'),
 ('00000000-0000-4000-8000-00000000c612','00000000-0000-4000-8000-00000000c601','NEED_INTAKE','OPEN','NEED_FACT_V2');

DO $publication_registry_fixture$ BEGIN
  IF (SELECT count(*) FROM public.app_profiles
    WHERE account_id='00000000-0000-4000-8000-00000000c601'
      AND kind='REQUESTER' AND profile_status='ACTIVE')<>1 THEN
    RAISE EXCEPTION 'PUBLICATION_AUTH_BOOTSTRAP_NOT_READY';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.work_taxonomy_categories c
    JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
    WHERE c.id='a1300000-0000-4000-8000-000000000078'
      AND c.label='Tehničko crtanje' AND c.state='ESTABLISHED'
      AND c.node_kind='SERVICE' AND m.execution_scope='REMOTE') THEN
    RAISE EXCEPTION 'PUBLICATION_REAL_REMOTE_CATEGORY_REQUIRED';
  END IF;
END $publication_registry_fixture$;

INSERT INTO public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source,scope,
 confidence,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
 SELECT c.account_id,c.id,f.key,f.value,'CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',
   1,c.account_id,statement_timestamp(),'NEED_FACT_V2',r.value_type,
   CASE WHEN jsonb_typeof(f.value)='string' THEN f.value#>>'{}' ELSE f.value::text END
 FROM public.ai_conversations c
 CROSS JOIN jsonb_each('{
   "need.title":"Precrtavanje postojeće skice",
   "need.description":"Potrebno je precrtati dostavljenu skicu jednostavnog predmeta u uredan digitalni crtež.",
   "need.category":"Tehničko crtanje",
   "need.price_mode":"MY_PRICE",
   "need.price_rsd":1200,
   "need.price_basis":"TOTAL",
   "need.schedule_kind":"FLEXIBLE",
   "need.people_needed":1,
   "need.task_country_code":"RS",
   "need.task_geography":{"mode":"REMOTE"},
   "need.handoff":{"required":false}
 }'::jsonb) f
 JOIN private.need_fact_registry r ON r.fact_key=f.key AND r.schema_version='NEED_FACT_V2'
 WHERE c.id IN ('00000000-0000-4000-8000-00000000c611','00000000-0000-4000-8000-00000000c612');

DO $publication_fact_fixture$ BEGIN
 IF (SELECT count(*) FROM public.ai_structured_facts
   WHERE conversation_id IN ('00000000-0000-4000-8000-00000000c611','00000000-0000-4000-8000-00000000c612'))<>22 THEN
   RAISE EXCEPTION 'PUBLICATION_REVIEWED_FACT_REGISTRY_INCOMPLETE';
 END IF;
 PERFORM set_config('uskoci.lab_publication_requester_profile',
  (SELECT id::text FROM public.app_profiles
    WHERE account_id='00000000-0000-4000-8000-00000000c601' AND kind='REQUESTER'),true);
END $publication_fact_fixture$;

-- An ordinary owned draft is valid canonical data, but has not been accepted
-- through the signed review. This is the direct-RPC bypass regression case.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000c601","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $publication_unsigned_draft$ DECLARE d jsonb; BEGIN
 d:=public.rpc_save_need_draft_from_review('00000000-0000-4000-8000-00000000c611',
   current_setting('uskoci.lab_publication_requester_profile')::uuid,'lab-publication-unsigned-draft-20261211');
 IF d->>'status' IS DISTINCT FROM 'DRAFT' OR d->'authoritative' IS DISTINCT FROM 'true'::jsonb THEN
   RAISE EXCEPTION 'PUBLICATION_UNSIGNED_DRAFT_NOT_CREATED: %',d;
 END IF;
 PERFORM set_config('uskoci.lab_publication_unsigned',d::text,true);
END $publication_unsigned_draft$;
RESET ROLE;

-- The fixture is bound to the complete current owned source and exact V2
-- catalog. The native prepare RPC still constructs and signs its own envelope.
INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
 (id,purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,
  source_fingerprint,catalog_version,catalog_resolution,proposals,payload_digest)
 SELECT '00000000-0000-4000-8000-00000000c621','NEED_SERVICE',c.account_id,c.id,
 '00000000-0000-4000-8000-00000000c622','00000000-0000-4000-8000-00000000c623','00000000-0000-4000-8000-00000000c624',
 encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex'),
 (snap.doc#>>'{snapshot,version}')::bigint,
 jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED',
   'catalogFingerprint',snap.doc->>'catalogFingerprint',
   'inputDigest',encode(extensions.digest(proposal.plans::text,'sha256'),'hex')),
 proposal.plans,encode(extensions.digest(proposal.plans::text,'sha256'),'hex')
 FROM public.ai_conversations c
 CROSS JOIN LATERAL (SELECT private.taxonomy_catalog_snapshot_v2() AS doc) snap
 CROSS JOIN LATERAL (SELECT jsonb_build_array(jsonb_build_object(
   'schema','CATALOG_PROPOSAL_V2','version',snap.doc#>'{snapshot,version}',
   'catalogFingerprint',snap.doc->>'catalogFingerprint','action','REUSE_EXISTING',
   'service','Tehničko crtanje','mode','REMOTE','categoryId','a1300000-0000-4000-8000-000000000078',
   'handoff',jsonb_build_object('required',false))) AS plans) proposal
 WHERE c.id='00000000-0000-4000-8000-00000000c612';

SET LOCAL ROLE authenticated;
DO $publication_signed_accept$ DECLARE r jsonb; accepted jsonb; replay jsonb; BEGIN
 r:=public.rpc_prepare_ai_task_review_taxonomy('00000000-0000-4000-8000-00000000c612',null,null);
 IF r->'canAccept' IS DISTINCT FROM 'true'::jsonb
   OR r->>'classificationState' IS DISTINCT FROM 'READY'
   OR r->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
   OR jsonb_array_length(r->'classificationCandidates')<>1
   OR char_length(r->>'displayedContentDigest')<>64 THEN
   RAISE EXCEPTION 'PUBLICATION_NATIVE_REVIEW_NOT_READY: %',r;
 END IF;
 BEGIN
   PERFORM public.rpc_accept_ai_task_review((r->>'reviewId')::uuid,repeat('0',64),
     '00000000-0000-4000-8000-00000000c631');
   RAISE EXCEPTION 'PUBLICATION_BAD_REVIEW_DIGEST_ACCEPTED';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN
   IF SQLERRM<>'TASK_REVIEW_DIGEST_MISMATCH' THEN RAISE; END IF;
 END;
 accepted:=public.rpc_accept_ai_task_review((r->>'reviewId')::uuid,r->>'displayedContentDigest',
   '00000000-0000-4000-8000-00000000c631');
 replay:=public.rpc_accept_ai_task_review((r->>'reviewId')::uuid,r->>'displayedContentDigest',
   '00000000-0000-4000-8000-00000000c631');
 IF accepted->>'state' IS DISTINCT FROM 'ACCEPTED'
   OR accepted->'authoritative' IS DISTINCT FROM 'true'::jsonb OR replay IS DISTINCT FROM accepted THEN
   RAISE EXCEPTION 'PUBLICATION_NATIVE_ACCEPT_OR_REPLAY_FAILED: %',accepted;
 END IF;
 PERFORM set_config('uskoci.lab_publication_signed',accepted::text,true);
END $publication_signed_accept$;
RESET ROLE;

DO $publication_native_bindings$ DECLARE s jsonb:=current_setting('uskoci.lab_publication_signed')::jsonb;
 u jsonb:=current_setting('uskoci.lab_publication_unsigned')::jsonb; BEGIN
 IF private.taxonomy_need_scope_admitted_v2((s->>'needId')::uuid,'REMOTE') IS DISTINCT FROM true
   OR private.taxonomy_need_scope_admitted_v2((u->>'needId')::uuid,'REMOTE') IS DISTINCT FROM false
   OR EXISTS (SELECT 1 FROM public.need_sensitive WHERE need_id IN ((s->>'needId')::uuid,(u->>'needId')::uuid)) THEN
   RAISE EXCEPTION 'PUBLICATION_SIGNED_BINDING_OR_REMOTE_PRIVACY_FAILED';
 END IF;
 PERFORM set_config('uskoci.lab_publication_signed_context',
   private.need_publication_context((s->>'needId')::uuid,(s->>'needRevision')::integer,null)::text,true);
 PERFORM set_config('uskoci.lab_publication_unsigned_context',
   private.need_publication_context((u->>'needId')::uuid,(u->>'revision')::integer,null)::text,true);
END $publication_native_bindings$;

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $publication_evaluator_fixture$ DECLARE c jsonb; d jsonb; fixture_name text; BEGIN
 FOREACH fixture_name IN ARRAY ARRAY['signed','unsigned'] LOOP
   c:=current_setting('uskoci.lab_publication_'||fixture_name||'_context')::jsonb;
   IF c->>'kind' IS DISTINCT FROM 'READY' THEN
     RAISE EXCEPTION 'PUBLICATION_CONTEXT_NOT_READY_FOR_FIXTURE: %',c;
   END IF;
   d:=public.rpc_record_need_publication_decision_service(
     (c#>>'{binding,needId}')::uuid,(c#>>'{binding,needRevision}')::integer,
     c#>>'{binding,policyId}',c#>>'{binding,jurisdiction}','ALLOW',ARRAY['RS-MIN-001'],
     'PUBLICATION_EVALUATOR_V1',ARRAY['CLEAR_CONCRETE_TASK'],null,null,
     '{"syntheticLabProbe":"runtime-publication-20261211","externalProviderCalled":false}'::jsonb,
     jsonb_build_object('evaluationContext',c->'binding'));
   IF d->>'outcome' IS DISTINCT FROM 'ALLOW' OR d->'authoritative' IS DISTINCT FROM 'true'::jsonb THEN
     RAISE EXCEPTION 'PUBLICATION_DECISION_NOT_RECORDED';
   END IF;
   PERFORM set_config('uskoci.lab_publication_'||fixture_name||'_decision',d::text,true);
 END LOOP;
END $publication_evaluator_fixture$;
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000c601","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $publication_reject_unsigned$ DECLARE d jsonb:=current_setting('uskoci.lab_publication_unsigned_decision')::jsonb; BEGIN
 BEGIN
   PERFORM public.rpc_publish_need_canonical((d->>'needId')::uuid,(d->>'needRevision')::integer,
     (d->>'decisionSequence')::bigint,null,'lab-publication-unsigned-20261211');
   RAISE EXCEPTION 'PUBLICATION_UNSIGNED_DRAFT_PUBLISHED';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN
   IF SQLERRM<>'TASK_REVIEW_BINDING_REQUIRED' THEN RAISE; END IF;
 END;
END $publication_reject_unsigned$;

DO $publication_publish_and_replay$ DECLARE d jsonb:=current_setting('uskoci.lab_publication_signed_decision')::jsonb;
 published jsonb; replay jsonb; BEGIN
 published:=public.rpc_publish_need_canonical((d->>'needId')::uuid,(d->>'needRevision')::integer,
   (d->>'decisionSequence')::bigint,null,'lab-publication-signed-20261211');
 replay:=public.rpc_publish_need_canonical((d->>'needId')::uuid,(d->>'needRevision')::integer,
   (d->>'decisionSequence')::bigint,null,'lab-publication-signed-20261211');
 IF published->>'status' IS DISTINCT FROM 'PUBLISHED'
   OR published->'idempotentReplay' IS DISTINCT FROM 'false'::jsonb
   OR replay IS DISTINCT FROM (published||'{"idempotentReplay":true}'::jsonb) THEN
   RAISE EXCEPTION 'PUBLICATION_SIGNED_PUBLISH_OR_REPLAY_FAILED';
 END IF;
 BEGIN
   PERFORM public.rpc_publish_need_canonical((d->>'needId')::uuid,(d->>'needRevision')::integer,
     (d->>'decisionSequence')::bigint+1,null,'lab-publication-signed-20261211');
   RAISE EXCEPTION 'PUBLICATION_CHANGED_COMMAND_REPLAY_ACCEPTED';
 EXCEPTION WHEN invalid_parameter_value THEN
   IF SQLERRM<>'IDEMPOTENCY_KEY_REUSED' THEN RAISE; END IF;
 END;
END $publication_publish_and_replay$;
RESET ROLE;

DO $publication_final_assertions$ DECLARE s jsonb:=current_setting('uskoci.lab_publication_signed')::jsonb;
 u jsonb:=current_setting('uskoci.lab_publication_unsigned')::jsonb; BEGIN
 IF (SELECT status FROM public.needs WHERE id=(s->>'needId')::uuid) IS DISTINCT FROM 'PUBLISHED'
   OR (SELECT status FROM public.needs WHERE id=(u->>'needId')::uuid) IS DISTINCT FROM 'DRAFT'
   OR (SELECT count(*) FROM private.need_publish_commands
     WHERE requester_account_id='00000000-0000-4000-8000-00000000c601')<>1
   OR (SELECT count(*) FROM private.dispatch_schedule WHERE need_id=(s->>'needId')::uuid)<>1
   OR EXISTS (SELECT 1 FROM private.dispatch_schedule WHERE need_id=(u->>'needId')::uuid)
   OR EXISTS (SELECT 1 FROM net.http_request_queue) OR EXISTS (SELECT 1 FROM cron.job WHERE active AND jobname NOT IN ('uskoci_cron_log_cleanup','uskoci_dispatch_drain','uskoci_marketplace_tick'))
   OR EXISTS (SELECT 1 FROM storage.objects)
   OR coalesce(md5(private.closure_binding_v5()::text),'NULL') IS DISTINCT FROM
     current_setting('uskoci.lab_publication_closure_binding_md5')
   OR coalesce(md5(private.closure_erasure_binding_v5()::text),'NULL') IS DISTINCT FROM
     current_setting('uskoci.lab_publication_erasure_binding_md5')
   OR coalesce(md5(private.data_export_policy_binding()::text),'NULL') IS DISTINCT FROM
     current_setting('uskoci.lab_publication_export_binding_md5') THEN
   RAISE EXCEPTION 'PUBLICATION_FINAL_STATE_OR_ISOLATION_FAILED: %', jsonb_build_object(
     'signedStatus',(SELECT status FROM public.needs WHERE id=(s->>'needId')::uuid),
     'unsignedStatus',(SELECT status FROM public.needs WHERE id=(u->>'needId')::uuid),
     'commands',(SELECT count(*) FROM private.need_publish_commands
       WHERE requester_account_id='00000000-0000-4000-8000-00000000c601'),
     'signedSchedule',(SELECT count(*) FROM private.dispatch_schedule WHERE need_id=(s->>'needId')::uuid),
     'unsignedSchedule',(SELECT count(*) FROM private.dispatch_schedule WHERE need_id=(u->>'needId')::uuid),
     'netQueue',(SELECT count(*) FROM net.http_request_queue),
     'activeCron',(SELECT count(*) FROM cron.job WHERE active),
     'storageObjects',(SELECT count(*) FROM storage.objects),
     'closureBindingMd5',coalesce(md5(private.closure_binding_v5()::text),'NULL'),
     'erasureBindingMd5',coalesce(md5(private.closure_erasure_binding_v5()::text),'NULL'),
     'exportBindingMd5',coalesce(md5(private.data_export_policy_binding()::text),'NULL'));
 END IF;
END $publication_final_assertions$;
SELECT jsonb_build_object('signed_publish',true,'unsigned_rejected',true,'accept_replay',true,
  'publish_replay',true,'changed_request_rejected',true,'dispatch_scheduled',true,
  'external_provider_called',false,'r10_qualification','NOT_ACTIVATED') AS publication_behavioral_result;

CREATE TEMP TABLE signed_m02_result(result jsonb) ON COMMIT DROP;
DO $signed_m02_dispatch$ DECLARE
 d jsonb:=current_setting('uskoci.lab_publication_signed')::jsonb;
 nid uuid; wid uuid:=md5('m02-bench-account-1')::uuid;
 pid uuid:=md5('m02-bench-worker-1')::uuid;
 fit jsonb; first jsonb; replay jsonb;
 members integer; deliveries integer; events integer; in_app integer;
 push_created integer;
BEGIN
 nid:=(d->>'needId')::uuid;
 fit:=private.worker_need_fit_v1(nid,pid,false);
 IF coalesce((fit->>'matches')::boolean,false) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'SIGNED_M02_WORKER_NOT_ELIGIBLE fit=% task=% input_rows=%',
  fit,private.taxonomy_need_inputs_v3(nid,'REMOTE'),
  (SELECT jsonb_object_agg(k::text,x.rows) FROM unnest(ARRAY[1,3,5,6,7,8,9]::smallint[]) k
   CROSS JOIN LATERAL (SELECT coalesce(jsonb_agg(r),'[]'::jsonb) AS rows
    FROM private.dispatch_match_current_rows_v1(k,ARRAY[wid],nid) r) x); END IF;
 IF (SELECT count(*) FROM private.dispatch_publications_v1 WHERE need_id=nid)<>1
 THEN RAISE EXCEPTION 'SIGNED_M02_CANONICAL_PUBLICATION_NOT_CAPTURED'; END IF;
 PERFORM private.enqueue_dispatch(nid,statement_timestamp());
 first:=private.dispatch_next_wave(nid);
 replay:=private.dispatch_next_wave(nid);
 SELECT count(*) INTO members FROM private.dispatch_publication_members_v1
  WHERE need_id=nid AND worker_account_id=wid AND delivery_outcome='DELIVERED';
 SELECT count(*) INTO deliveries FROM public.opportunity_deliveries
  WHERE need_id=nid AND worker_account_id=wid;
 SELECT count(*) INTO events FROM public.user_activity_events
  WHERE entity_type='NEED' AND entity_id=nid AND recipient_user_id=wid
   AND event_type='OPPORTUNITY_AVAILABLE';
 SELECT count(*) INTO in_app FROM public.notification_deliveries x
  JOIN public.user_activity_events e ON e.id=x.event_id
  WHERE e.entity_type='NEED' AND e.entity_id=nid AND e.recipient_user_id=wid
   AND x.channel='IN_APP' AND x.state='CREATED';
 SELECT count(*) INTO push_created FROM public.notification_deliveries x
  JOIN public.user_activity_events e ON e.id=x.event_id
  WHERE e.entity_type='NEED' AND e.entity_id=nid AND x.channel='PUSH' AND x.state='CREATED';
 IF first->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (first->>'inserted')::integer<>1
  OR (first#>>'{audienceScan,added}')::integer<>1
  OR replay->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (replay->>'inserted')::integer<>0
  OR members<>1 OR deliveries<>1 OR events<>1 OR in_app<>1 OR push_created<>0
  OR EXISTS(SELECT 1 FROM net.http_request_queue)
 THEN RAISE EXCEPTION 'SIGNED_M02_DISPATCH_FAILED: first=% replay=% members=% deliveries=% events=% in_app=% push_created=%',
  first,replay,members,deliveries,events,in_app,push_created; END IF;
 INSERT INTO signed_m02_result VALUES(jsonb_build_object(
  'status','SIGNED_M02_LAB_ROLLBACK_PASS',
  'canonicalSignedPublished',true,'eligibleWorker',true,
  'audienceMembers',members,'opportunityDeliveries',deliveries,
  'activityEvents',events,'inAppCreated',in_app,'pushCreated',push_created,
  'netRequests',0,'replayInserted',0,'transaction','ROLLBACK'));
END $signed_m02_dispatch$;
SELECT result FROM signed_m02_result;
ROLLBACK;
