-- Appended inside one transaction after the signed last-service native proof.
-- All rows, catalog generation changes and function installs are rolled back.

-- AI05: a populated, signed Worker review survives an unrelated catalog version
-- increase; identity, mode, capacity, digest and idempotency remain authoritative.
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,created_at,raw_user_meta_data)
 VALUES('00000000-0000-4000-8000-00000000a501','synthetic-ai05@lab.uskoci.invalid',now(),
 '{"full_name":"AI05 sintetički korisnik"}'::jsonb);
INSERT INTO public.ai_conversations(id,account_id,purpose,status)
 VALUES('00000000-0000-4000-8000-00000000a511','00000000-0000-4000-8000-00000000a501','PROFILE','OPEN');
INSERT INTO private.worker_ai_sessions
 (conversation_id,account_id,open_request_id,profile_id,base_hash,candidate,revision,safety,provider_capacity_draft)
 SELECT '00000000-0000-4000-8000-00000000a511','00000000-0000-4000-8000-00000000a501','00000000-0000-4000-8000-00000000a512',
 p.id,private.worker_ai_source_hash(p.account_id),jsonb_set(private.worker_ai_initial(p.account_id),'{skills}','["Tehničko crtanje"]'::jsonb),1,'ALLOW',
 '[{"service":"Tehničko crtanje","categoryId":"a1300000-0000-4000-8000-000000000078","capacity":"PRIVATE","previousRevision":0}]'::jsonb
 FROM public.app_profiles p WHERE p.account_id='00000000-0000-4000-8000-00000000a501' AND p.kind='WORKER';
-- Controlled model-output fixture, tied to the exact owned candidate. The
-- ensuing review and Save still execute all native signature/binding checks.
INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
 (id,purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,source_fingerprint,catalog_version,catalog_resolution,proposals,payload_digest)
 SELECT gen_random_uuid(),'WORKER_CAPABILITY',s.account_id,s.conversation_id,
 '00000000-0000-4000-8000-00000000a514','00000000-0000-4000-8000-00000000a515','00000000-0000-4000-8000-00000000a516',
 encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex'),
 (snap.doc#>>'{snapshot,version}')::bigint,
 jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED','catalogFingerprint',snap.doc->>'catalogFingerprint',
  'inputDigest',encode(extensions.digest(proposal.plans::text,'sha256'),'hex')),
 proposal.plans,encode(extensions.digest(proposal.plans::text,'sha256'),'hex')
 FROM private.worker_ai_sessions s CROSS JOIN LATERAL (SELECT private.taxonomy_catalog_snapshot_v2() AS doc) snap
 CROSS JOIN LATERAL (SELECT jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',snap.doc#>'{snapshot,version}',
 'catalogFingerprint',snap.doc->>'catalogFingerprint','action','REUSE_EXISTING','service','Tehničko crtanje',
 'mode','REMOTE','categoryId','a1300000-0000-4000-8000-000000000078')) AS plans) proposal
 WHERE s.account_id='00000000-0000-4000-8000-00000000a501' AND s.conversation_id='00000000-0000-4000-8000-00000000a511';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000a501","role":"authenticated"}',true);
DO $ai05_prepare$ DECLARE r jsonb; BEGIN
 r:=public.rpc_prepare_worker_ai_review_taxonomy('00000000-0000-4000-8000-00000000a511',1,false);
 IF r->>'classificationState' IS DISTINCT FROM 'READY' OR r->'canAccept' IS DISTINCT FROM 'true'::jsonb
  OR jsonb_array_length(r->'classificationCandidates')<>1
 THEN RAISE EXCEPTION 'AI05_REVIEW_NOT_READY: %',r; END IF;
 PERFORM set_config('uskoci.lab_ai05_review',r::text,true);
END $ai05_prepare$;
RESET ROLE;
UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1 WHERE singleton;
SET LOCAL ROLE authenticated;
DO $ai05_save$ DECLARE r jsonb:=current_setting('uskoci.lab_ai05_review')::jsonb; saved jsonb; replay jsonb; BEGIN
 BEGIN
  PERFORM public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,repeat('0',64),'00000000-0000-4000-8000-00000000a513');
  RAISE EXCEPTION 'AI05_BAD_DIGEST_ACCEPTED';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 saved:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000a513');
 replay:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000a513');
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb OR replay IS DISTINCT FROM saved THEN
  RAISE EXCEPTION 'AI05_SAVE_OR_REPLAY_FAILED'; END IF;
END $ai05_save$;
RESET ROLE;

-- AI04: real native location normalization, owner Save, pending review barrier,
-- durable prepared response recovery, one assistant event, and exact replay.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000a101","role":"authenticated"}',true);
INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 VALUES('00000000-0000-4000-8000-00000000a411','00000000-0000-4000-8000-00000000a101','NEED_INTAKE','OPEN','NEED_FACT_V2');
INSERT INTO public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source,scope,
 confidence,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
 VALUES('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411','need.title','"Pomoć pri selidbi"','CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',
 1,'00000000-0000-4000-8000-00000000a101',statement_timestamp(),'NEED_FACT_V2','TEXT','Pomoć pri selidbi');
SET LOCAL ROLE authenticated;
DO $ai04_first_pin$ DECLARE r jsonb; v jsonb; saved jsonb; BEGIN
 r:=public.rpc_get_need_location_review('00000000-0000-4000-8000-00000000a411');
 v:='{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Detelinara"}},"exactAddress":null,"accessNotes":null,"resolvedLocation":{"version":1,"binding":{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Detelinara"}},"exactAddress":null},"points":[{"slot":"start","latitudeE6":45260000,"longitudeE6":19810000,"origin":{"kind":"MANUAL_PIN"}}]}}'::jsonb;
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000a411',r->>'revision',v,true);
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'AI04_FIRST_LOCATION_NOT_SAVED'; END IF;
 PERFORM set_config('uskoci.lab_ai04_revision',saved#>>'{review,revision}',true);
END $ai04_first_pin$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $ai04_complete_first$ DECLARE c jsonb; r text:=current_setting('uskoci.lab_ai04_revision'); BEGIN
 c:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r);
 IF c->>'state' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'AI04_FIRST_CONTEXT_NOT_READY'; END IF;
 PERFORM public.rpc_ai_store_confirmed_pin_result_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,c->>'contextHash','Mesto je potvrđeno.',false,null,false,null);
 PERFORM public.rpc_ai_complete_confirmed_pin_event_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,c->>'contextHash','Mesto je potvrđeno.',false,null,false,null);
END $ai04_complete_first$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000a101","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $ai04_move_pin$ DECLARE r jsonb; v jsonb; saved jsonb; replay jsonb; pending jsonb; BEGIN
 r:=public.rpc_get_need_location_review('00000000-0000-4000-8000-00000000a411');
 v:='{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Liman"}},"exactAddress":null,"accessNotes":null,"resolvedLocation":{"version":1,"binding":{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Liman"}},"exactAddress":null},"points":[{"slot":"start","latitudeE6":45240000,"longitudeE6":19850000,"origin":{"kind":"MANUAL_PIN"}}]}}'::jsonb;
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000a411',r->>'revision',v,true);
 replay:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000a411',r->>'revision',v,true);
 pending:=public.rpc_get_ai_confirmed_pin_state('00000000-0000-4000-8000-00000000a411');
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb OR replay->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb
  OR pending->>'state' IS DISTINCT FROM 'PENDING' OR pending->>'revision' IS DISTINCT FROM saved#>>'{review,revision}'
 THEN RAISE EXCEPTION 'AI04_MOVED_LOCATION_OR_PENDING_FAILED'; END IF;
 PERFORM set_config('uskoci.lab_ai04_revision',pending->>'revision',true);
 BEGIN
  PERFORM public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',pending->>'revision');
  RAISE EXCEPTION 'AI04_OWNER_CAN_CALL_SERVICE_RPC';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $ai04_move_pin$;
RESET ROLE;
DO $ai04_barrier$ BEGIN
 BEGIN
  INSERT INTO private.ai_task_reviews(conversation_id,account_id)
   VALUES('00000000-0000-4000-8000-00000000a411','00000000-0000-4000-8000-00000000a101');
  RAISE EXCEPTION 'AI04_PREPARE_BARRIER_MISSING';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN
  IF SQLERRM<>'PIN_EVENT_PENDING' THEN RAISE; END IF;
 END;
END $ai04_barrier$;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $ai04_durable$ DECLARE c jsonb; prepared jsonb; r text:=current_setting('uskoci.lab_ai04_revision'); BEGIN
 c:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r);
 IF c->>'state' IS DISTINCT FROM 'READY' OR c#>>'{previousGeography,start,area}' IS DISTINCT FROM 'Detelinara'
  OR c#>>'{geography,start,area}' IS DISTINCT FROM 'Liman' OR c->'confirmedSlots' IS DISTINCT FROM '["start"]'::jsonb
 THEN RAISE EXCEPTION 'AI04_MOVED_CONTEXT_FAILED: %',c; END IF;
 BEGIN
  PERFORM public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000a501','00000000-0000-4000-8000-00000000a411',r);
  RAISE EXCEPTION 'AI04_FOREIGN_OWNER_ACCEPTED';
 EXCEPTION WHEN no_data_found THEN NULL; END;
 prepared:=public.rpc_ai_store_confirmed_pin_result_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,c->>'contextHash','Mesto je sada Liman.',false,null,false,null);
 prepared:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r);
 IF prepared->>'state' IS DISTINCT FROM 'PREPARED' OR prepared->>'assistantMessage' IS DISTINCT FROM 'Mesto je sada Liman.'
 THEN RAISE EXCEPTION 'AI04_PREPARED_RECOVERY_FAILED'; END IF;
 BEGIN
  PERFORM public.rpc_ai_store_confirmed_pin_result_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,c->>'contextHash','Drugi odgovor.',false,null,false,null);
  RAISE EXCEPTION 'AI04_CHANGED_PREPARED_ACCEPTED';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN
  IF SQLERRM<>'PIN_EVENT_RESULT_CONFLICT' THEN RAISE; END IF;
 END;
 PERFORM set_config('uskoci.lab_ai04_context_hash',c->>'contextHash',true);
END $ai04_durable$;
RESET ROLE;
DO $ai04_privacy$ DECLARE binding jsonb; snapshot jsonb; patch jsonb; BEGIN
 SELECT jsonb_build_object('delivery',jsonb_build_object('datasets',jsonb_agg(value||jsonb_build_object('mode','INCLUDE'))))
  INTO binding FROM jsonb_array_elements(private.data_export_dataset_catalog());
 snapshot:=private.data_export_snapshot('00000000-0000-4000-8000-00000000a101',gen_random_uuid(),binding,clock_timestamp())::jsonb;
 IF snapshot#>'{datasetCounts,aiPinPending}' IS DISTINCT FROM '1'::jsonb
  OR snapshot#>'{datasetCounts,aiPinResults}' IS DISTINCT FROM '1'::jsonb
 THEN RAISE EXCEPTION 'AI04_OWNER_EXPORT_MISSING: %',snapshot->'datasetCounts'; END IF;
 SELECT private.closure_redaction_patch_v5('private.ai_confirmed_pin_results',to_jsonb(t),t.account_id,gen_random_uuid())
  INTO patch FROM private.ai_confirmed_pin_results t WHERE t.conversation_id='00000000-0000-4000-8000-00000000a411';
 IF patch->>'operation' IS DISTINCT FROM 'DELETE' THEN RAISE EXCEPTION 'AI04_OWNED_ERASURE_MISSING'; END IF;
 SELECT private.closure_redaction_patch_v5('private.ai_confirmed_pin_results',to_jsonb(t),'00000000-0000-4000-8000-00000000a501',gen_random_uuid())
  INTO patch FROM private.ai_confirmed_pin_results t WHERE t.conversation_id='00000000-0000-4000-8000-00000000a411';
 IF patch IS NOT NULL THEN RAISE EXCEPTION 'AI04_FOREIGN_ERASURE_ADMITTED'; END IF;
END $ai04_privacy$;
SET LOCAL ROLE service_role;
DO $ai04_finish$ DECLARE done jsonb; replay jsonb; r text:=current_setting('uskoci.lab_ai04_revision'); h text:=current_setting('uskoci.lab_ai04_context_hash'); BEGIN
 done:=public.rpc_ai_complete_confirmed_pin_event_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,h,'Mesto je sada Liman.',false,null,false,null);
 replay:=public.rpc_ai_complete_confirmed_pin_event_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,h,'Mesto je sada Liman.',false,null,false,null);
 IF done->>'state' IS DISTINCT FROM 'DONE' OR replay->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb
  OR done->>'assistantMessageId' IS DISTINCT FROM replay->>'assistantMessageId'
 THEN RAISE EXCEPTION 'AI04_COMPLETE_OR_REPLAY_FAILED'; END IF;
END $ai04_finish$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000a101","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $ai04_remote$ DECLARE r jsonb; saved jsonb; v jsonb; BEGIN
 r:=public.rpc_get_need_location_review('00000000-0000-4000-8000-00000000a411');
 v:=jsonb_set(r->'value','{resolvedLocation,points,0,latitudeE6}','45241000'::jsonb);
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000a411',r->>'revision',v,true);
 IF public.rpc_get_ai_confirmed_pin_state('00000000-0000-4000-8000-00000000a411')->>'state' IS DISTINCT FROM 'PENDING'
 THEN RAISE EXCEPTION 'AI04_REMOTE_SETUP_NOT_PENDING'; END IF;
 v:='{"taskCountryCode":"RS","geography":{"mode":"REMOTE"},"exactAddress":null,"accessNotes":null,"resolvedLocation":null}'::jsonb;
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000a411',saved#>>'{review,revision}',v,true);
 IF public.rpc_get_ai_confirmed_pin_state('00000000-0000-4000-8000-00000000a411')->>'state' IS DISTINCT FROM 'SETTLED'
 THEN RAISE EXCEPTION 'AI04_REMOTE_STALE_PENDING'; END IF;
END $ai04_remote$;
RESET ROLE;
DO $ai04_final$ BEGIN
 IF EXISTS(SELECT 1 FROM private.ai_confirmed_pin_pending) OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_results)
  OR (SELECT count(*) FROM public.ai_messages WHERE conversation_id='00000000-0000-4000-8000-00000000a411' AND role='ASSISTANT')<>2
  OR EXISTS(SELECT 1 FROM public.ai_messages WHERE conversation_id='00000000-0000-4000-8000-00000000a411' AND role='USER')
  OR NOT EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE conversation_id='00000000-0000-4000-8000-00000000a411'
    AND fact_key='need.title' AND fact_value='"Pomoć pri selidbi"'::jsonb AND status='CONFIRMED' AND superseded_at IS NULL)
  OR EXISTS(SELECT 1 FROM net.http_request_queue)
 THEN RAISE EXCEPTION 'AI04_FINAL_STATE_FAILED'; END IF;
END $ai04_final$;
