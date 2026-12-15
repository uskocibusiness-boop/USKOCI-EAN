-- Isolated LAB. Synthetic classifications and evaluator. No live provider, device, or service credentials.
-- Run the entire file in one transaction. A failed assertion aborts the transaction.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL statement_timeout='20s';
SET LOCAL lock_timeout='2s';
DO $target$ BEGIN IF NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') OR EXISTS(SELECT 1 FROM auth.users WHERE id::text ~ '^00000000-0000-4000-8000-00000000(aa|ab|d2|d1|c6)') THEN RAISE EXCEPTION 'LAB_GUARD';END IF;END $target$;

-- Native owned-data path. All accounts, model fixtures and points are synthetic
-- and remain inside the enclosing rollback transaction. Provider HTTP is absent.
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,created_at,raw_user_meta_data) VALUES
 ('00000000-0000-4000-8000-00000000d201','synthetic-m01-worker@lab.uskoci.invalid',now(),'{"full_name":"Sintetički M01 pružalac","adult_self_attested_v1":true}'),
 ('00000000-0000-4000-8000-00000000d202','synthetic-m01-requester@lab.uskoci.invalid',now(),'{"full_name":"Sintetički M01 naručilac","adult_self_attested_v1":true}');

DO $m01_catalog_fixture$ DECLARE c record; BEGIN
 SELECT cat.id,cat.label INTO c FROM private.work_taxonomy_categories cat
 JOIN private.work_taxonomy_category_modes mode ON mode.category_id=cat.id
 WHERE cat.state='ESTABLISHED' AND cat.node_kind='SERVICE' AND mode.execution_scope='REMOTE' AND cat.id='a1300000-0000-4000-8000-000000000078'
 ORDER BY cat.id LIMIT 1;
 IF c.id IS NULL THEN RAISE EXCEPTION 'FIXTURE_CATALOG_REQUIRED'; END IF;
 PERFORM set_config('uskoci.m01_category_id',c.id::text,true);
 PERFORM set_config('uskoci.m01_category_label',c.label,true);
 PERFORM set_config('uskoci.m01_requester_profile',(SELECT id::text FROM public.app_profiles
   WHERE account_id='00000000-0000-4000-8000-00000000d202' AND kind='REQUESTER'),true);
END $m01_catalog_fixture$;

INSERT INTO public.ai_conversations(id,account_id,purpose,status)
 VALUES('00000000-0000-4000-8000-00000000d210','00000000-0000-4000-8000-00000000d201','PROFILE','OPEN');
INSERT INTO private.worker_ai_sessions
 (conversation_id,account_id,open_request_id,profile_id,base_hash,candidate,revision,safety,provider_capacity_draft)
 SELECT '00000000-0000-4000-8000-00000000d210',p.account_id,'00000000-0000-4000-8000-00000000d230',p.id,
 private.worker_ai_source_hash(p.account_id),
 jsonb_set(jsonb_set(private.worker_ai_initial(p.account_id),'{skills}',jsonb_build_array(current_setting('uskoci.m01_category_label'))),
  '{workAreas}','[]'),
 1,'ALLOW',jsonb_build_array(jsonb_build_object('service',current_setting('uskoci.m01_category_label'),
   'categoryId',current_setting('uskoci.m01_category_id'),'capacity','PRIVATE','previousRevision',0))
 FROM public.app_profiles p WHERE p.account_id='00000000-0000-4000-8000-00000000d201' AND p.kind='WORKER';
-- New conversations return the owned message, never an earlier account's data.
SAVEPOINT check_context;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $check$ DECLARE
 a constant uuid:='00000000-0000-4000-8000-00000000d201';
 c constant uuid:='00000000-0000-4000-8000-00000000d210';
 r uuid:=gen_random_uuid(); v jsonb; replay jsonb; msg constant text:='Kako da opišem uslugu?';
BEGIN
 BEGIN
  PERFORM public.rpc_ai_claim_need_turn_v2_service(a,c,gen_random_uuid(),msg);
  RAISE EXCEPTION 'WRONG_PURPOSE';
 EXCEPTION WHEN no_data_found THEN IF SQLERRM<>'CONVERSATION_NOT_FOUND' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.rpc_claim_worker_ai_turn_service(gen_random_uuid(),c,r,msg);
  RAISE EXCEPTION 'WRONG_OWNER';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 v:=public.rpc_claim_worker_ai_turn_service(a,c,r,msg);
 IF v->>'acquired' IS DISTINCT FROM 'true'
 OR v#>>'{context,messages,-1,body}' IS DISTINCT FROM msg
 OR v->'context' IS DISTINCT FROM public.rpc_read_worker_ai_context_service(a,c)
 THEN RAISE EXCEPTION 'INLINE_CONTEXT_DIFFERENT';END IF;
 replay:=public.rpc_claim_worker_ai_turn_service(a,c,r,msg);
 IF replay->>'acquired' IS DISTINCT FROM 'false' OR replay?'context'
 OR replay#>>'{turn,turnId}' IS DISTINCT FROM v#>>'{turn,turnId}' THEN RAISE EXCEPTION 'REPLAY_DRIFT'; END IF;
END $check$;
RESET ROLE;
ROLLBACK TO SAVEPOINT check_context;
INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
 (id,purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,source_fingerprint,catalog_version,catalog_resolution,proposals,payload_digest)
 SELECT '00000000-0000-4000-8000-00000000d231','WORKER_CAPABILITY',s.account_id,s.conversation_id,
 '00000000-0000-4000-8000-00000000d232','00000000-0000-4000-8000-00000000d233','00000000-0000-4000-8000-00000000d234',
 encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex'),
 (snap.doc#>>'{snapshot,version}')::bigint,
 jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED','catalogFingerprint',snap.doc->>'catalogFingerprint',
  'inputDigest',encode(extensions.digest(proposal.plans::text,'sha256'),'hex')),
 proposal.plans,encode(extensions.digest(proposal.plans::text,'sha256'),'hex')
 FROM private.worker_ai_sessions s CROSS JOIN LATERAL (SELECT private.taxonomy_catalog_snapshot_v2() AS doc) snap
 CROSS JOIN LATERAL (SELECT jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',snap.doc#>'{snapshot,version}',
 'catalogFingerprint',snap.doc->>'catalogFingerprint','action','REUSE_EXISTING','service',current_setting('uskoci.m01_category_label'),
 'mode','REMOTE','handoff',jsonb_build_object('required',false),'categoryId',current_setting('uskoci.m01_category_id'))) AS plans) proposal
 WHERE s.conversation_id='00000000-0000-4000-8000-00000000d210';

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d201","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $m01_owned_worker_save$ DECLARE r jsonb; saved jsonb; replay jsonb; BEGIN
 r:=public.rpc_prepare_worker_ai_review_taxonomy('00000000-0000-4000-8000-00000000d210',1,true);
 IF r->>'classificationState' IS DISTINCT FROM 'READY' OR r->'canAccept' IS DISTINCT FROM 'true'::jsonb THEN
  RAISE EXCEPTION 'M01_SIGNED_WORKER_REVIEW_NOT_READY'; END IF;
 saved:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000d235');
 replay:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000d235');
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb OR replay IS DISTINCT FROM saved THEN
  RAISE EXCEPTION 'M01_SIGNED_WORKER_SAVE_OR_REPLAY_FAILED'; END IF;
END $m01_owned_worker_save$;
RESET ROLE;


-- Native owned-data path. All accounts, model fixtures and points are synthetic
-- and remain inside the enclosing rollback transaction. Provider HTTP is absent.
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,created_at,raw_user_meta_data) VALUES
 ('00000000-0000-4000-8000-00000000d101','synthetic-m03-worker@lab.uskoci.invalid',now(),'{"full_name":"Sintetički M01 pružalac","adult_self_attested_v1":true}'),
 ('00000000-0000-4000-8000-00000000d102','synthetic-m03-requester@lab.uskoci.invalid',now(),'{"full_name":"Sintetički M01 naručilac","adult_self_attested_v1":true}');

DO $m01_catalog_fixture$ DECLARE c record; BEGIN
 SELECT cat.id,cat.label INTO c FROM private.work_taxonomy_categories cat
 JOIN private.work_taxonomy_category_modes mode ON mode.category_id=cat.id
 WHERE cat.state='ESTABLISHED' AND cat.node_kind='SERVICE' AND mode.execution_scope='REMOTE' AND cat.id='a1300000-0000-4000-8000-000000000078'
 ORDER BY cat.id LIMIT 1;
 IF c.id IS NULL THEN RAISE EXCEPTION 'FIXTURE_CATALOG_REQUIRED'; END IF;
 PERFORM set_config('uskoci.m01_category_id',c.id::text,true);
 PERFORM set_config('uskoci.m01_category_label',c.label,true);
 PERFORM set_config('uskoci.m01_requester_profile',(SELECT id::text FROM public.app_profiles
   WHERE account_id='00000000-0000-4000-8000-00000000d102' AND kind='REQUESTER'),true);
END $m01_catalog_fixture$;

INSERT INTO public.ai_conversations(id,account_id,purpose,status)
 VALUES('00000000-0000-4000-8000-00000000d110','00000000-0000-4000-8000-00000000d101','PROFILE','OPEN');
INSERT INTO private.worker_ai_sessions
 (conversation_id,account_id,open_request_id,profile_id,base_hash,candidate,revision,safety,provider_capacity_draft)
 SELECT '00000000-0000-4000-8000-00000000d110',p.account_id,'00000000-0000-4000-8000-00000000d130',p.id,
 private.worker_ai_source_hash(p.account_id),
 jsonb_set(jsonb_set(private.worker_ai_initial(p.account_id),'{skills}',jsonb_build_array(current_setting('uskoci.m01_category_label'))),
  '{workAreas}','[]'),
 1,'ALLOW',jsonb_build_array(jsonb_build_object('service',current_setting('uskoci.m01_category_label'),
   'categoryId',current_setting('uskoci.m01_category_id'),'capacity','PRIVATE','previousRevision',0))
 FROM public.app_profiles p WHERE p.account_id='00000000-0000-4000-8000-00000000d101' AND p.kind='WORKER';
INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
 (id,purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,source_fingerprint,catalog_version,catalog_resolution,proposals,payload_digest)
 SELECT '00000000-0000-4000-8000-00000000d131','WORKER_CAPABILITY',s.account_id,s.conversation_id,
 '00000000-0000-4000-8000-00000000d132','00000000-0000-4000-8000-00000000d133','00000000-0000-4000-8000-00000000d134',
 encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex'),
 (snap.doc#>>'{snapshot,version}')::bigint,
 jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED','catalogFingerprint',snap.doc->>'catalogFingerprint',
  'inputDigest',encode(extensions.digest(proposal.plans::text,'sha256'),'hex')),
 proposal.plans,encode(extensions.digest(proposal.plans::text,'sha256'),'hex')
 FROM private.worker_ai_sessions s CROSS JOIN LATERAL (SELECT private.taxonomy_catalog_snapshot_v2() AS doc) snap
 CROSS JOIN LATERAL (SELECT jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',snap.doc#>'{snapshot,version}',
 'catalogFingerprint',snap.doc->>'catalogFingerprint','action','REUSE_EXISTING','service',current_setting('uskoci.m01_category_label'),
 'mode','REMOTE','handoff',jsonb_build_object('required',false),'categoryId',current_setting('uskoci.m01_category_id'))) AS plans) proposal
 WHERE s.conversation_id='00000000-0000-4000-8000-00000000d110';

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d101","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $m01_owned_worker_save$ DECLARE r jsonb; saved jsonb; replay jsonb; BEGIN
 r:=public.rpc_prepare_worker_ai_review_taxonomy('00000000-0000-4000-8000-00000000d110',1,true);
 IF r->>'classificationState' IS DISTINCT FROM 'READY' OR r->'canAccept' IS DISTINCT FROM 'true'::jsonb THEN
  RAISE EXCEPTION 'M01_SIGNED_WORKER_REVIEW_NOT_READY: %',r; END IF;
 saved:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000d135');
 replay:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000d135');
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb OR replay IS DISTINCT FROM saved THEN
  RAISE EXCEPTION 'M01_SIGNED_WORKER_SAVE_OR_REPLAY_FAILED'; END IF;
END $m01_owned_worker_save$;
RESET ROLE;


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
   OR EXISTS (SELECT 1 FROM net.http_request_queue) OR EXISTS (SELECT 1 FROM cron.job WHERE active AND jobname NOT IN ('uskoci_cron_log_cleanup','uskoci_dispatch_drain','uskoci_marketplace_tick','uskoci_edge_workers'))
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
 nid uuid; wid uuid:='00000000-0000-4000-8000-00000000d201'::uuid;
 pid uuid:=(select id from public.app_profiles where account_id=wid and kind='WORKER');
 fit jsonb; first jsonb; replay jsonb;
 members integer; deliveries integer; events integer; in_app integer;
 push_created integer;
BEGIN
 nid:=(d->>'needId')::uuid;
 fit:=private.worker_need_fit_v1(nid,pid,false);
 IF coalesce((fit->>'matches')::boolean,false) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'SIGNED_M02_WORKER_NOT_ELIGIBLE'; END IF;
 IF (SELECT count(*) FROM private.dispatch_publications_v1 WHERE need_id=nid)<>1
 THEN RAISE EXCEPTION 'SIGNED_M02_CANONICAL_PUBLICATION_NOT_CAPTURED'; END IF;
 PERFORM private.enqueue_dispatch(nid,statement_timestamp());
 first:=private.dispatch_next_wave(nid);
 replay:=private.dispatch_next_wave(nid);
 SELECT count(*) INTO members FROM private.dispatch_publication_members_v1
  WHERE need_id=nid AND worker_account_id IN (wid,'00000000-0000-4000-8000-00000000d101') AND delivery_outcome='DELIVERED';
 SELECT count(*) INTO deliveries FROM public.opportunity_deliveries
  WHERE need_id=nid AND worker_account_id IN (wid,'00000000-0000-4000-8000-00000000d101');
 SELECT count(*) INTO events FROM public.user_activity_events
  WHERE entity_type='NEED' AND entity_id=nid AND recipient_user_id IN (wid,'00000000-0000-4000-8000-00000000d101')
   AND event_type='OPPORTUNITY_AVAILABLE';
 SELECT count(*) INTO in_app FROM public.notification_deliveries x
  JOIN public.user_activity_events e ON e.id=x.event_id
  WHERE e.entity_type='NEED' AND e.entity_id=nid AND e.recipient_user_id IN (wid,'00000000-0000-4000-8000-00000000d101')
   AND x.channel='IN_APP' AND x.state='CREATED';
 SELECT count(*) INTO push_created FROM public.notification_deliveries x
  JOIN public.user_activity_events e ON e.id=x.event_id
  WHERE e.entity_type='NEED' AND e.entity_id=nid AND x.channel='PUSH' AND x.state='CREATED';
 IF first->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (first->>'inserted')::integer<>2
  OR (first#>>'{audienceScan,added}')::integer<>2
  OR replay->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (replay->>'inserted')::integer<>0
  OR members<>2 OR deliveries<>2 OR events<>2 OR in_app<>2 OR push_created<>0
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

RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d201","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $for_me$
DECLARE q jsonb:='{"mode":"PAGE","filter":{"text":"","price":"all","where":"any","places":1,"when":"any","dates":null,"place":null,"forMe":true},"anchor":null,"scope":{"kind":"ALL"},"limit":50,"after":null}'; t text:=current_setting('uskoci.lab_publication_signed')::jsonb->>'needId'; doc jsonb; row_doc jsonb;
BEGIN
 doc:=public.rpc_discovery_v1(q);
 select i into strict row_doc from jsonb_array_elements(doc->'items') i where i->>'id'=t;
 if row_doc->>'priceBasis' is distinct from 'TOTAL' or row_doc->>'pin' is not null or not(row_doc->'executionScopes' ? 'REMOTE') then raise exception 'FOR_ME_PRIVACY_OR_PRICE';end if;
 if exists(select 1 from jsonb_array_elements(public.rpc_discovery_v1(jsonb_set(q,'{filter,where}','"onsite"'))->'items') i where i->>'id'=t) then raise exception 'REMOTE_IN_ONSITE';end if;
 if not exists(select 1 from jsonb_array_elements(public.rpc_discovery_v1(jsonb_set(q,'{filter,where}','"remote"'))->'items') i where i->>'id'=t) then raise exception 'REMOTE_NOT_IN_REMOTE';end if;
END $for_me$;
RESET ROLE;
select true as for_me, true as remote_only, true as no_address;


select set_config('uskoci.probe_nid', current_setting('uskoci.lab_publication_signed')::jsonb->>'needId',true);
select set_config('uskoci.probe_pid',id::text,true) from public.app_profiles where account_id='00000000-0000-4000-8000-00000000d201' and kind='WORKER';
select set_config('uskoci.probe_rev',revision::text,true) from public.needs where id=current_setting('uskoci.probe_nid')::uuid;

RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d201","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $apply$
DECLARE n uuid:=current_setting('uskoci.probe_nid')::uuid; p uuid:=current_setting('uskoci.probe_pid')::uuid; r int:=current_setting('uskoci.probe_rev')::int; c jsonb; a jsonb; b jsonb;
BEGIN
 c:=public.rpc_get_application_provider_capacity_v1(n,r,p);
 if c->>'capacity' is distinct from 'PRIVATE' then raise exception 'CAPACITY_INCONSISTENT';end if;
 a:=public.rpc_submit_response_with_scope_v2(n,r,p,1,1200,null,null,'Mogu da pripremim digitalni crtež.','lab-connected-apply-20261215','PRIVATE',(c->>'revision')::int,'REMOTE');
 b:=public.rpc_submit_response_with_scope_v2(n,r,p,1,1200,null,null,'Mogu da pripremim digitalni crtež.','lab-connected-apply-20261215','PRIVATE',(c->>'revision')::int,'REMOTE');
 if (a-'idempotentReplay') is distinct from (b-'idempotentReplay') then raise exception 'REPLAY_MISMATCH';end if;
END $apply$;
RESET ROLE;
select set_config('uskoci.probe_rid',r.id::text,true), set_config('uskoci.probe_version',v.version::text,true),set_config('uskoci.probe_hash',v.content_hash,true) from public.marketplace_responses r join public.marketplace_response_versions v on r.id=v.response_id and r.current_version=v.version where r.need_id=current_setting('uskoci.probe_nid')::uuid;

SAVEPOINT before_withdraw;

RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d201","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
select public.rpc_withdraw_response(current_setting('uskoci.probe_rid')::uuid,current_setting('uskoci.probe_rev')::int,current_setting('uskoci.probe_version')::int,'lab-withdraw-command-20261215',null);
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000c601","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $locked$ BEGIN
 BEGIN
  PERFORM public.rpc_ai_open_need_edit_conversation_v2(current_setting('uskoci.probe_nid')::uuid);
  RAISE EXCEPTION 'UNEXPECTED_EDIT';
 EXCEPTION WHEN SQLSTATE 'P0001' THEN
  IF SQLERRM <> 'NEED_EDIT_LOCKED_AFTER_FIRST_APPLICATION' THEN RAISE;END IF;
 END;
END $locked$;
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
select status as application,'NEED_EDIT_LOCKED_AFTER_FIRST_APPLICATION' as edit from public.marketplace_responses where id=current_setting('uskoci.probe_rid')::uuid;

ROLLBACK TO SAVEPOINT before_withdraw;

RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000c601","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $choose$ DECLARE n uuid:=current_setting('uskoci.probe_nid')::uuid; r int:=current_setting('uskoci.probe_rev')::int; s uuid;
BEGIN
 s:=public.rpc_select_response(n,r,current_setting('uskoci.probe_rid')::uuid,current_setting('uskoci.probe_version')::int,current_setting('uskoci.probe_hash'),'lab-connected-select-20261215');
END $choose$;
RESET ROLE;
select set_config('uskoci.probe_agreement',id::text,true) from public.agreements where need_id=current_setting('uskoci.probe_nid')::uuid;
select status from public.agreements where id=current_setting('uskoci.probe_agreement')::uuid;


RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000c601","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $change$ DECLARE a uuid:=current_setting('uskoci.probe_agreement')::uuid; p uuid; BEGIN
 IF (public.rpc_get_agreement_workspace(a)#>>'{actionState,canProposeChange}')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'PROPOSAL_HIDDEN';END IF;
 p:=public.rpc_propose_agreement_change_v2(a,1,'{"scope_note":"Dodatna skica u istom formatu."}'::jsonb,'Usklađen obim','lab-new-scope-20261215');
 IF p IS NULL OR (public.rpc_get_agreement_workspace(a)#>>'{actionState,canProposeChange}')::boolean IS NOT FALSE THEN RAISE EXCEPTION 'PENDING_NOT_LOCKED';END IF;
 PERFORM set_config('uskoci.proposal_id',p::text,true);
END $change$;
SELECT public.rpc_send_agreement_message_v2(auth.uid(),current_setting('uskoci.probe_agreement')::uuid,'lab-connected-msg-a-20261215','Skica je spremna za obradu.');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d201","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.rpc_send_agreement_message_v2(auth.uid(),current_setting('uskoci.probe_agreement')::uuid,'lab-connected-msg-b-20261215','Crtež je pripremljen.');
SELECT public.rpc_send_agreement_message_v2(auth.uid(),current_setting('uskoci.probe_agreement')::uuid,'lab-connected-msg-b-20261215','Crtež je pripremljen.');
DO $accept$ DECLARE a uuid:=current_setting('uskoci.probe_agreement')::uuid; p uuid:=current_setting('uskoci.proposal_id')::uuid; ans jsonb; BEGIN
 IF (public.rpc_get_agreement_workspace(a)#>>'{actionState,canRespondChange}')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'PROPOSAL_RESPONSE_HIDDEN';END IF;
 ans:=public.rpc_respond_agreement_change(p,true);
 IF ans->>'accepted' IS DISTINCT FROM 'true' OR ans->>'agreementVersion' IS DISTINCT FROM '2'
 OR public.rpc_get_agreement_workspace(a)#>>'{terms,scope_note}' IS DISTINCT FROM 'Dodatna skica u istom formatu.'
 OR (public.rpc_respond_agreement_change(p,true)->>'agreementVersion') IS DISTINCT FROM '2'
 THEN RAISE EXCEPTION 'PROPOSAL_NOT_APPLIED';END IF;
END $accept$;
SELECT public.rpc_mark_work_done(current_setting('uskoci.probe_agreement')::uuid,2);
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000c601","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.rpc_confirm_completion(current_setting('uskoci.probe_agreement')::uuid,2);
SELECT public.rpc_submit_agreement_review_v2(current_setting('uskoci.probe_agreement')::uuid,'00000000-0000-4000-8000-00000000d201','5','[]',gen_random_uuid());
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000d201","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.rpc_submit_agreement_review_v2(current_setting('uskoci.probe_agreement')::uuid,'00000000-0000-4000-8000-00000000c601','4','[]',gen_random_uuid());
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;

DO $proof$
DECLARE ag uuid:=current_setting('uskoci.probe_agreement')::uuid;
BEGIN
 IF (SELECT status FROM public.agreements WHERE id=ag) IS DISTINCT FROM 'COMPLETED'
 OR (SELECT mode FROM public.agreement_execution WHERE agreement_id=ag) IS DISTINCT FROM 'REMOTE'
 OR (SELECT count(*) FROM public.agreement_messages WHERE agreement_id=ag)<>2
 OR (SELECT count(*) FROM private.agreement_reviews WHERE agreement_id=ag)<>2
 OR (SELECT count(*) FROM public.marketplace_responses WHERE need_id=current_setting('uskoci.probe_nid')::uuid)<>1
 OR (SELECT count(distinct worker_account_id) FROM public.opportunity_deliveries WHERE need_id=current_setting('uskoci.probe_nid')::uuid)<>2
 OR EXISTS(SELECT 1 FROM net.http_request_queue WHERE split_part(url,'?',1) IS DISTINCT FROM 'https://fvyqqudqvizjrxaflhex.supabase.co/functions/v1/uskoci-push-transport')
 THEN RAISE EXCEPTION 'CONNECTED_FLOW_FAILED'; END IF;
END $proof$;
select result as dispatch,'COMPLETED' as agreement,2 as messages,2 as reviews,2 as version_after_change,true as withdrawn_edit_locked from signed_m02_result;
ROLLBACK;
