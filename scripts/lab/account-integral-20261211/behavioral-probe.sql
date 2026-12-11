-- This file is included only inside native-rollback-probe.sql's transaction.
-- Synthetic model output and existing-business-row fixtures are explicit. This
-- proves the real account readers/writers/constraints, not paid Gemini, Auth
-- email delivery, canonical publication/selection or device push delivery.
-- No trigger, RLS policy, grant, session replication setting or helper is replaced.

SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,created_at,raw_app_meta_data,raw_user_meta_data) VALUES
 ('00000000-0000-4000-8000-00000000aa01','account-a@lab.uskoci.invalid',now(),
  '{"provider":"email","providers":["email"]}','{"full_name":"LAB Account A","adult_self_attested_v1":true}'),
 ('00000000-0000-4000-8000-00000000aa02','account-b@lab.uskoci.invalid',now(),
  '{"provider":"email","providers":["email"]}','{"full_name":"LAB Account B","adult_self_attested_v1":true}'),
 ('00000000-0000-4000-8000-00000000aa03','account-foreign@lab.uskoci.invalid',now(),
  '{"provider":"email","providers":["email"]}','{"full_name":"LAB Foreign","adult_self_attested_v1":true}');

-- Activate A's Worker profile through the current signed V2 prepare/save path.
-- No direct profile activation or bypass token is used.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000aa01","role":"authenticated"}',true);
INSERT INTO public.ai_conversations(id,account_id,purpose,status)
 VALUES('00000000-0000-4000-8000-00000000aa11','00000000-0000-4000-8000-00000000aa01','PROFILE','OPEN');
INSERT INTO private.worker_ai_sessions
 (conversation_id,account_id,open_request_id,profile_id,base_hash,candidate,revision,safety,provider_capacity_draft)
 SELECT '00000000-0000-4000-8000-00000000aa11',p.account_id,'00000000-0000-4000-8000-00000000aa12',p.id,
 private.worker_ai_source_hash(p.account_id),jsonb_set(private.worker_ai_initial(p.account_id),'{skills}','["Tehničko crtanje"]'),1,'ALLOW',
 '[{"service":"Tehničko crtanje","categoryId":"a1300000-0000-4000-8000-000000000078","capacity":"PRIVATE","previousRevision":0}]'
 FROM public.app_profiles p WHERE p.account_id='00000000-0000-4000-8000-00000000aa01' AND p.kind='WORKER';
INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
 (id,purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,source_fingerprint,catalog_version,catalog_resolution,proposals,payload_digest)
 SELECT gen_random_uuid(),'WORKER_CAPABILITY',s.account_id,s.conversation_id,
 '00000000-0000-4000-8000-00000000aa14','00000000-0000-4000-8000-00000000aa15','00000000-0000-4000-8000-00000000aa16',
 encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex'),
 (snap.doc#>>'{snapshot,version}')::bigint,
 jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED','catalogFingerprint',snap.doc->>'catalogFingerprint',
  'inputDigest',encode(extensions.digest(proposal.plans::text,'sha256'),'hex')),
 proposal.plans,encode(extensions.digest(proposal.plans::text,'sha256'),'hex')
 FROM private.worker_ai_sessions s CROSS JOIN LATERAL (SELECT private.taxonomy_catalog_snapshot_v2() AS doc) snap
 CROSS JOIN LATERAL (SELECT jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',snap.doc#>'{snapshot,version}',
 'catalogFingerprint',snap.doc->>'catalogFingerprint','action','REUSE_EXISTING','service','Tehničko crtanje',
 'mode','REMOTE','categoryId','a1300000-0000-4000-8000-000000000078')) AS plans) proposal
 WHERE s.conversation_id='00000000-0000-4000-8000-00000000aa11';
SET LOCAL ROLE authenticated;
DO $account_worker_activate$ DECLARE r jsonb; saved jsonb; BEGIN
 r:=public.rpc_prepare_worker_ai_review_taxonomy('00000000-0000-4000-8000-00000000aa11',1,true);
 IF r->>'classificationState' IS DISTINCT FROM 'READY' OR r->'canAccept' IS DISTINCT FROM 'true'::jsonb THEN
  RAISE EXCEPTION 'ACCOUNT_PROBE_SIGNED_WORKER_REVIEW_NOT_READY: %',r; END IF;
 saved:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000aa13');
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'ACCOUNT_PROBE_WORKER_SAVE_FAILED'; END IF;
END $account_worker_activate$;
RESET ROLE;

-- Create complete bounded existing-Agreement fixtures with real native foreign
-- keys, ordinary bootstrap profiles, response versions and the current free
-- connection policy/activation ledger. These are not publication/selection proof.
CREATE TEMP TABLE account_integral_cases(name text PRIMARY KEY, agreement_id uuid NOT NULL, need_id uuid NOT NULL);
DO $account_cases$ DECLARE label text; n uuid; response uuid; selection uuid; ag uuid;
 req uuid; worker uuid; req_profile uuid; worker_profile uuid; p private.connection_policy_versions;
 status text; terms jsonb;
BEGIN
 SELECT * INTO STRICT p FROM private.connection_policy_versions
  WHERE policy_key='REQUESTER_SELECTION_V1' ORDER BY version DESC LIMIT 1;
 FOREACH label IN ARRAY ARRAY['count_requester_1','count_requester_2','count_worker','ordinary','blocked','closing','race','mutual','redacted'] LOOP
  req:=CASE WHEN label='count_worker' THEN '00000000-0000-4000-8000-00000000aa02'::uuid ELSE '00000000-0000-4000-8000-00000000aa01'::uuid END;
  worker:=CASE WHEN label='count_worker' THEN '00000000-0000-4000-8000-00000000aa01'::uuid ELSE '00000000-0000-4000-8000-00000000aa02'::uuid END;
  SELECT id INTO STRICT req_profile FROM public.app_profiles WHERE account_id=req AND kind='REQUESTER';
  SELECT id INTO STRICT worker_profile FROM public.app_profiles WHERE account_id=worker AND kind='WORKER';
  n:=gen_random_uuid(); response:=gen_random_uuid(); selection:=gen_random_uuid(); ag:=gen_random_uuid();
  status:=CASE WHEN label LIKE 'count_%' THEN 'COMPLETED' ELSE 'CONFIRMED' END;
  INSERT INTO public.needs(id,requester_account_id,requester_profile_id,status,title,description,category,required_slots,
    schedule_kind,mode,requester_price_rsd,price_basis,execution_location_mode)
   VALUES(n,req,req_profile,'DRAFT','LAB računovodstvena proba','Sintetički završeni ili potvrđeni Dogovor.','Tehničko crtanje',1,
    'REMOTE_ANYTIME','MY_PRICE',1000,'TOTAL','REMOTE');
  INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,response_kind,status,
    submitted_against_need_revision,price_rsd,price_basis)
   VALUES(response,n,worker,worker_profile,'APPLICATION','SELECTED',1,1000,'TOTAL');
  INSERT INTO public.marketplace_response_versions(response_id,version,need_revision,price_rsd,covered_slots,content_hash,price_basis)
   VALUES(response,1,1,1000,1,repeat('a',64),'TOTAL');
  INSERT INTO public.need_selections(id,need_id,need_revision,selected_by_account_id,client_request_id,covered_slots,
    response_id,worker_account_id,worker_profile_id,selection_mode)
   VALUES(selection,n,1,req,'account-integral-fixture:'||label,1,response,worker,worker_profile,'REQUESTER_SELECTS');
  INSERT INTO public.agreements(id,need_id,selection_id,selected_response_id,requester_account_id,requester_profile_id,
    worker_account_id,worker_profile_id,current_version,status)
   VALUES(ag,n,selection,response,req,req_profile,worker,worker_profile,1,status);
  terms:=jsonb_build_object('price_rsd',1000,'priceBasis','TOTAL','currency','RSD','covered_slots',1,'required_slots',1,'executionScope','REMOTE');
  INSERT INTO public.agreement_versions(agreement_id,version,status,terms,content_hash,created_by_account_id)
   VALUES(ag,1,'CONFIRMED',terms,encode(extensions.digest(terms::text,'sha256'),'hex'),req);
  INSERT INTO public.agreement_execution(agreement_id,agreement_version,mode,state,completed_at)
   VALUES(ag,1,'REMOTE',status,CASE WHEN status='COMPLETED' THEN statement_timestamp() END);
  INSERT INTO private.connection_activations(requester_account_id,beneficiary_account_id,client_request_id,request_hash,
    policy_key,policy_version,policy_snapshot,activation_reason,need_id,need_revision,selection_id,agreement_id,
    response_id,response_version,response_content_hash,worker_account_id,worker_profile_id,units,platform_cost_rsd,state)
   VALUES(req,req,'account-integral-fixture:'||label,repeat('b',64),p.policy_key,p.version,p.policy_snapshot,'SELECTION',n,1,
    selection,ag,response,1,repeat('a',64),worker,worker_profile,1,0,'SATISFIED');
  INSERT INTO account_integral_cases VALUES(label,ag,n);
 END LOOP;
 PERFORM set_config('uskoci.account_integral_cases',(SELECT jsonb_object_agg(name,agreement_id)::text FROM account_integral_cases),true);
 PERFORM set_config('uskoci.account_integral_profiles',(SELECT jsonb_object_agg(kind,id)::text FROM public.app_profiles
   WHERE account_id='00000000-0000-4000-8000-00000000aa01'),true);
END $account_cases$;
-- Do not hide an invalid fixture behind deferred constraints and outer rollback.
SET CONSTRAINTS ALL IMMEDIATE;

SET LOCAL ROLE authenticated;
DO $account_count_and_preferences$ DECLARE profiles jsonb:=current_setting('uskoci.account_integral_profiles')::jsonb;
 req jsonb; worker jsonb; r jsonb; initial jsonb; wanted jsonb; saved jsonb; replay jsonb;
BEGIN
 req:=public.rpc_get_public_profile((profiles->>'REQUESTER')::uuid);
 worker:=public.rpc_get_public_profile((profiles->>'WORKER')::uuid);
 IF req#>'{trust,completedCount}' IS DISTINCT FROM '3'::jsonb
  OR worker#>'{trust,completedCount}' IS DISTINCT FROM '3'::jsonb
  OR req#>'{trust,ratingAverage}' IS DISTINCT FROM worker#>'{trust,ratingAverage}'
  OR req#>'{trust,reviewCount}' IS DISTINCT FROM worker#>'{trust,reviewCount}'
  OR req->'city' IS DISTINCT FROM 'null'::jsonb OR worker->'city' IS DISTINCT FROM 'null'::jsonb THEN
  RAISE EXCEPTION 'ACCOUNT_COUNT_OR_PROFILE_PRIVACY_FAILED: % / %',req,worker; END IF;
 initial:=public.rpc_get_notification_preferences('00000000-0000-4000-8000-00000000aa01','REQUESTER');
 IF initial->'exists' IS DISTINCT FROM 'false'::jsonb OR initial->'revision' IS DISTINCT FROM '0'::jsonb
  OR initial#>'{settings,push_enabled}' IS DISTINCT FROM 'false'::jsonb
  OR (initial->'settings')?'urgent_overrides_quiet_hours' THEN RAISE EXCEPTION 'ACCOUNT_PREF_DEFAULT_INVALID'; END IF;
 wanted:=(initial->'settings')||'{"push_enabled":true,"quiet_hours_enabled":true,"quiet_start":"22:00:00","quiet_end":"06:00:00"}'::jsonb;
 saved:=public.rpc_set_notification_preferences_pair_v1('00000000-0000-4000-8000-00000000aa01',wanted,0,wanted,0);
 replay:=public.rpc_set_notification_preferences_pair_v1('00000000-0000-4000-8000-00000000aa01',wanted,0,wanted,0);
 IF saved IS DISTINCT FROM replay OR saved#>'{REQUESTER,revision}' IS DISTINCT FROM '1'::jsonb
  OR saved#>'{WORKER,revision}' IS DISTINCT FROM '1'::jsonb
  OR saved#>'{REQUESTER,settings}' IS DISTINCT FROM wanted OR saved#>'{WORKER,settings}' IS DISTINCT FROM wanted THEN
  RAISE EXCEPTION 'ACCOUNT_PREF_PAIR_OR_REPLAY_FAILED'; END IF;
 BEGIN
  PERFORM public.rpc_set_notification_preferences_pair_v1('00000000-0000-4000-8000-00000000aa01',wanted||'{"push_enabled":false}',1,wanted||'{"push_enabled":false}',0);
  RAISE EXCEPTION 'ACCOUNT_PREF_PAIR_STALE_ACCEPTED';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN
  IF SQLERRM<>'NOTIFICATION_PREFERENCES_REVISION_CONFLICT' THEN RAISE; END IF;
 END;
 IF public.rpc_get_notification_preferences('00000000-0000-4000-8000-00000000aa01','REQUESTER') IS DISTINCT FROM saved->'REQUESTER' THEN
  RAISE EXCEPTION 'ACCOUNT_PREF_PARTIAL_WRITE_SURVIVED'; END IF;
 BEGIN
  PERFORM public.rpc_set_notification_preferences('00000000-0000-4000-8000-00000000aa01','REQUESTER',wanted||'{"urgent_overrides_quiet_hours":true}',1);
  RAISE EXCEPTION 'ACCOUNT_PREF_RETIRED_KEY_ACCEPTED';
 EXCEPTION WHEN invalid_parameter_value THEN
  IF SQLERRM<>'INVALID_NOTIFICATION_PREFERENCES' THEN RAISE; END IF;
 END;
 BEGIN
  PERFORM public.rpc_get_notification_preferences('00000000-0000-4000-8000-00000000aa02','REQUESTER');
  RAISE EXCEPTION 'ACCOUNT_PREF_FOREIGN_READ_ACCEPTED';
 EXCEPTION WHEN invalid_authorization_specification THEN
  IF SQLERRM<>'AUTH_CONTEXT_CHANGED' THEN RAISE; END IF;
 END;
END $account_count_and_preferences$;
RESET ROLE;

-- Real quiet-hours authority still suppresses even an old inert stored flag.
UPDATE public.notification_preferences SET urgent_overrides_quiet_hours=true
 WHERE user_id='00000000-0000-4000-8000-00000000aa01' AND role_context='REQUESTER';
DO $account_quiet_hours$ BEGIN
 IF private.push_preference_suppression_v1('00000000-0000-4000-8000-00000000aa01','REQUESTER','MESSAGE_RECEIVED',
  '2026-12-11 23:00:00+01'::timestamptz) IS DISTINCT FROM 'QUIET_HOURS' THEN
  RAISE EXCEPTION 'ACCOUNT_QUIET_HOURS_OVERRIDE_REGRESSION'; END IF;
END $account_quiet_hours$;

SET LOCAL ROLE authenticated;
DO $account_ordinary_cancel$ DECLARE a uuid:=(current_setting('uskoci.account_integral_cases')::jsonb->>'ordinary')::uuid;
 r jsonb; BEGIN
 r:=public.rpc_agreement_mutual_cancel_v1(a);
 IF r->'reasonRequired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'ACCOUNT_NORMAL_REASON_POLICY_INVALID'; END IF;
 BEGIN PERFORM public.rpc_cancel_agreement(a,'',1); RAISE EXCEPTION 'ACCOUNT_EMPTY_REASON_ACCEPTED';
 EXCEPTION WHEN SQLSTATE 'P0001' THEN IF SQLERRM<>'REASON_REQUIRED' THEN RAISE; END IF; END;
 BEGIN PERFORM public.rpc_cancel_agreement(a,'Validan razlog.',2); RAISE EXCEPTION 'ACCOUNT_STALE_TERMS_ACCEPTED';
 EXCEPTION WHEN SQLSTATE 'P0001' THEN IF SQLERRM<>'STALE_REVIEW_REQUIRED' THEN RAISE; END IF; END;
 PERFORM public.rpc_cancel_agreement(a,'Validan razlog.',1);
 PERFORM public.rpc_cancel_agreement(a,'Validan razlog.',1);
END $account_ordinary_cancel$;
RESET ROLE;
DO $account_ordinary_readback$ DECLARE a uuid:=(current_setting('uskoci.account_integral_cases')::jsonb->>'ordinary')::uuid;
 r jsonb; BEGIN
 r:=private.agreement_cancellation_facts_v1(a);
 IF r->>'reason' IS DISTINCT FROM 'Validan razlog.' OR r->>'reasonState' IS DISTINCT FROM 'KEPT'
  OR (SELECT count(*) FROM public.agreement_messages WHERE agreement_id=a)<>1
  OR (SELECT count(*) FROM public.user_activity_events WHERE dedupe_key='agreement-cancelled:'||a::text)<>1 THEN
  RAISE EXCEPTION 'ACCOUNT_NORMAL_CANCEL_READBACK_OR_DEDUPE_FAILED: %',r; END IF;
END $account_ordinary_readback$;

INSERT INTO private.account_blocks(blocker_account_id,blocked_account_id,active,revision,last_blocked_at)
 VALUES('00000000-0000-4000-8000-00000000aa01','00000000-0000-4000-8000-00000000aa02',true,1,statement_timestamp());
SET LOCAL ROLE authenticated;
DO $account_blocked_cancel$ DECLARE a uuid:=(current_setting('uskoci.account_integral_cases')::jsonb->>'blocked')::uuid; r jsonb;
BEGIN
 r:=public.rpc_agreement_mutual_cancel_v1(a);
 IF r->'reasonRequired' IS DISTINCT FROM 'false'::jsonb OR r->'canPropose' IS DISTINCT FROM 'false'::jsonb THEN
  RAISE EXCEPTION 'ACCOUNT_BLOCKED_REASON_POLICY_INVALID'; END IF;
 PERFORM public.rpc_cancel_agreement(a,'',1);
END $account_blocked_cancel$;
RESET ROLE;
UPDATE private.account_blocks SET active=false,revision=revision+1
 WHERE blocker_account_id='00000000-0000-4000-8000-00000000aa01';

INSERT INTO private.account_closure_requests(account_id,state,revision)
 VALUES('00000000-0000-4000-8000-00000000aa02','READY',1);
SET LOCAL ROLE authenticated;
DO $account_closing_cancel$ DECLARE a uuid:=(current_setting('uskoci.account_integral_cases')::jsonb->>'closing')::uuid; r jsonb;
BEGIN
 r:=public.rpc_agreement_mutual_cancel_v1(a);
 IF r->'reasonRequired' IS DISTINCT FROM 'false'::jsonb OR r->'canPropose' IS DISTINCT FROM 'false'::jsonb THEN
  RAISE EXCEPTION 'ACCOUNT_CLOSING_REASON_POLICY_INVALID'; END IF;
 PERFORM public.rpc_cancel_agreement(a,null,1);
END $account_closing_cancel$;
RESET ROLE;
DELETE FROM private.account_closure_requests WHERE account_id='00000000-0000-4000-8000-00000000aa02';

DO $account_suppressed_reasons$ DECLARE a uuid; BEGIN
 FOR a IN SELECT agreement_id FROM account_integral_cases WHERE name IN ('blocked','closing') LOOP
  IF (SELECT status FROM public.agreements WHERE id=a) IS DISTINCT FROM 'CANCELLED'
   OR (SELECT state FROM public.agreement_execution WHERE agreement_id=a) IS DISTINCT FROM 'CANCELLED'
   OR EXISTS(SELECT 1 FROM public.agreement_messages WHERE agreement_id=a)
   OR private.agreement_cancellation_facts_v1(a)->>'reasonState' IS DISTINCT FROM 'NOT_KEPT' THEN
   RAISE EXCEPTION 'ACCOUNT_SUPPRESSED_REASON_LEAK_OR_CANCELLATION_FAILED'; END IF;
 END LOOP;
END $account_suppressed_reasons$;

-- A previous no-reason projection is not authority after an unblock.
UPDATE private.account_blocks SET active=true,revision=revision+1,last_blocked_at=statement_timestamp()
 WHERE blocker_account_id='00000000-0000-4000-8000-00000000aa01';
SET LOCAL ROLE authenticated;
DO $account_read_race$ BEGIN
 IF public.rpc_agreement_mutual_cancel_v1((current_setting('uskoci.account_integral_cases')::jsonb->>'race')::uuid)->'reasonRequired'
  IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'ACCOUNT_RACE_SETUP_FAILED'; END IF;
END $account_read_race$;
RESET ROLE;
UPDATE private.account_blocks SET active=false,revision=revision+1
 WHERE blocker_account_id='00000000-0000-4000-8000-00000000aa01';
SET LOCAL ROLE authenticated;
DO $account_race_recheck$ BEGIN
 BEGIN
  PERFORM public.rpc_cancel_agreement((current_setting('uskoci.account_integral_cases')::jsonb->>'race')::uuid,'',1);
  RAISE EXCEPTION 'ACCOUNT_STALE_REASON_POLICY_ACCEPTED';
 EXCEPTION WHEN SQLSTATE 'P0001' THEN IF SQLERRM<>'REASON_REQUIRED' THEN RAISE; END IF; END;
END $account_race_recheck$;

DO $account_mutual_exact_replay$ DECLARE cases jsonb:=current_setting('uskoci.account_integral_cases')::jsonb;
 a uuid:=(cases->>'mutual')::uuid; b uuid:=(cases->>'redacted')::uuid;
 k uuid:='00000000-0000-4000-8000-00000000aa31'; r jsonb; replay jsonb; BEGIN
 r:=public.rpc_propose_mutual_cancel_v1(a,1,'  Dogovorena napomena.  ',k);
 replay:=public.rpc_propose_mutual_cancel_v1(a,1,'Dogovorena napomena.',k);
 IF replay IS DISTINCT FROM r OR r->>'status' IS DISTINCT FROM 'PENDING' THEN
  RAISE EXCEPTION 'ACCOUNT_MUTUAL_EXACT_REPLAY_FAILED'; END IF;
 BEGIN PERFORM public.rpc_propose_mutual_cancel_v1(a,1,'Druga napomena.',k); RAISE EXCEPTION 'ACCOUNT_MUTUAL_NOTE_REUSED';
 EXCEPTION WHEN SQLSTATE 'P0001' THEN IF SQLERRM<>'MUTUAL_CANCEL_KEY_REUSED' THEN RAISE; END IF; END;
 BEGIN PERFORM public.rpc_propose_mutual_cancel_v1(a,2,'Dogovorena napomena.',k); RAISE EXCEPTION 'ACCOUNT_MUTUAL_VERSION_REUSED';
 EXCEPTION WHEN SQLSTATE 'P0001' THEN IF SQLERRM<>'MUTUAL_CANCEL_KEY_REUSED' THEN RAISE; END IF; END;
 BEGIN PERFORM public.rpc_propose_mutual_cancel_v1(b,1,'Dogovorena napomena.',k); RAISE EXCEPTION 'ACCOUNT_MUTUAL_AGREEMENT_REUSED';
 EXCEPTION WHEN SQLSTATE 'P0001' THEN IF SQLERRM<>'MUTUAL_CANCEL_KEY_REUSED' THEN RAISE; END IF; END;
 PERFORM set_config('uskoci.account_integral_proposal',r->>'proposalId',true);
 PERFORM public.rpc_propose_mutual_cancel_v1(b,1,'Privatna napomena.','00000000-0000-4000-8000-00000000aa32');
END $account_mutual_exact_replay$;
RESET ROLE;
DO $account_proposal_dedupe$ BEGIN
 IF (SELECT count(*) FROM private.agreement_mutual_cancellations_v1)<>2
  OR (SELECT count(*) FROM public.agreement_messages WHERE agreement_id=(current_setting('uskoci.account_integral_cases')::jsonb->>'mutual')::uuid)<>1 THEN
  RAISE EXCEPTION 'ACCOUNT_MUTUAL_REPLAY_CREATED_EXTRA_ROWS'; END IF;
END $account_proposal_dedupe$;
UPDATE public.agreement_messages SET body='Sadržaj uklonjen pri zatvaranju naloga.'
 WHERE agreement_id=(current_setting('uskoci.account_integral_cases')::jsonb->>'redacted')::uuid;
SET LOCAL ROLE authenticated;
DO $account_redacted_replay$ DECLARE a uuid:=(current_setting('uskoci.account_integral_cases')::jsonb->>'redacted')::uuid;
BEGIN
 BEGIN PERFORM public.rpc_propose_mutual_cancel_v1(a,1,'Privatna napomena.','00000000-0000-4000-8000-00000000aa32');
  RAISE EXCEPTION 'ACCOUNT_REDACTED_REPLAY_RECONSTRUCTED';
 EXCEPTION WHEN SQLSTATE 'P0001' THEN IF SQLERRM<>'MUTUAL_CANCEL_KEY_REUSED' THEN RAISE; END IF; END;
 IF public.rpc_agreement_mutual_cancel_v1(a)#>'{latest,note}' IS DISTINCT FROM 'null'::jsonb THEN
  RAISE EXCEPTION 'ACCOUNT_REDACTED_NOTE_LEAK'; END IF;
END $account_redacted_replay$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000aa02","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $account_mutual_accepted$ DECLARE r jsonb; BEGIN
 r:=public.rpc_respond_mutual_cancel_v1(current_setting('uskoci.account_integral_proposal')::uuid,true);
 IF r->>'status' IS DISTINCT FROM 'ACCEPTED' THEN RAISE EXCEPTION 'ACCOUNT_MUTUAL_ACCEPT_FAILED'; END IF;
END $account_mutual_accepted$;
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000aa03","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $account_foreign_refusals$ DECLARE a uuid:=(current_setting('uskoci.account_integral_cases')::jsonb->>'race')::uuid;
BEGIN
 IF public.rpc_agreement_mutual_cancel_v1(a) IS NOT NULL THEN RAISE EXCEPTION 'ACCOUNT_FOREIGN_READER_LEAK'; END IF;
 BEGIN PERFORM public.rpc_cancel_agreement(a,'Razlog.',1); RAISE EXCEPTION 'ACCOUNT_FOREIGN_CANCEL_ACCEPTED';
 EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'NOT_PARTY' THEN RAISE; END IF; END;
 BEGIN PERFORM public.rpc_cancel_agreement(a,'Razlog.'); RAISE EXCEPTION 'ACCOUNT_LEGACY_WRITER_GRANTED';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $account_foreign_refusals$;
RESET ROLE;
SET LOCAL ROLE anon;
DO $account_anon_refusal$ BEGIN
 BEGIN PERFORM public.rpc_get_public_profile((current_setting('uskoci.account_integral_profiles')::jsonb->>'REQUESTER')::uuid);
  RAISE EXCEPTION 'ACCOUNT_ANON_PROFILE_GRANTED'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM public.rpc_get_notification_preferences('00000000-0000-4000-8000-00000000aa01','REQUESTER');
  RAISE EXCEPTION 'ACCOUNT_ANON_PREFERENCES_GRANTED'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $account_anon_refusal$;
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
DO $account_final$ BEGIN
 IF EXISTS(SELECT 1 FROM net.http_request_queue) OR EXISTS(SELECT 1 FROM storage.objects)
  OR (SELECT status FROM public.agreements WHERE id=(current_setting('uskoci.account_integral_cases')::jsonb->>'race')::uuid) IS DISTINCT FROM 'CONFIRMED'
  OR (SELECT status FROM public.agreements WHERE id=(current_setting('uskoci.account_integral_cases')::jsonb->>'mutual')::uuid) IS DISTINCT FROM 'CANCELLED' THEN
  RAISE EXCEPTION 'ACCOUNT_PROBE_FINAL_STATE_FAILED'; END IF;
END $account_final$;
SELECT jsonb_build_object('accountWideCompletedCountBothRoles',true,'profilePrivacyPreserved',true,
 'preferencePairAtomic',true,'preferenceReplay',true,'retiredUrgencyRejected',true,'quietHoursPreserved',true,
 'ordinaryReasonRequired',true,'blockedReasonOmitted',true,'closingReasonOmitted',true,'staleReasonRechecked',true,
 'versionAndPartyGuardsPreserved',true,'mutualExactReplay',true,'mutualChangedCommandRejected',true,
 'redactedNoteNotReconstructed',true,'mutualAccepted',true,'externalProviderCalled',false) AS account_integral_behavioral_result;
