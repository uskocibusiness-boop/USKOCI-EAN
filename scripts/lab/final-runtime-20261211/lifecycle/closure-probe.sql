-- The driver invokes the actual start/review/claim/dispatch/redaction/complete/
-- finalize functions. It never inserts a redaction certificate or marks an
-- action/step successful itself. Metadata-only external-result seams below
-- remain explicit; a native SQL result is not an HTTP/GoTrue/Storage proof.
CREATE FUNCTION pg_temp.start_closure(a uuid,s uuid) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE p jsonb;r jsonb;c uuid:=gen_random_uuid();started jsonb;BEGIN
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',s)::text,true);
 p:=public.rpc_prepare_account_closure(a,0,gen_random_uuid());
 r:=public.rpc_review_account_closure_execution(a);
 IF r->'ready' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_CLOSURE_NOT_READY: %',r;END IF;
 started:=public.rpc_start_account_closure_execution(a,(r->>'requestId')::uuid,(r->>'revision')::int,c,r->>'policySha256');
 IF started->>'state' IS DISTINCT FROM 'EXECUTING' THEN RAISE EXCEPTION 'LIFECYCLE_CLOSURE_NOT_STARTED';END IF;
 IF public.rpc_start_account_closure_execution(a,(r->>'requestId')::uuid,(r->>'revision')::int,c,r->>'policySha256')->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_START_REPLAY';END IF;
 BEGIN PERFORM public.rpc_start_account_closure_execution(a,(r->>'requestId')::uuid,(r->>'revision')::int,c,repeat('0',64));RAISE EXCEPTION 'LIFECYCLE_START_KEY_REUSED_ACCEPTED';EXCEPTION WHEN invalid_parameter_value THEN NULL;END;
 RETURN started;
END $f$;
CREATE FUNCTION pg_temp.finish_closure(a uuid,g uuid,expected_terminal text) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE c jsonb;d jsonb;finished jsonb;k text;guarded boolean:=false;progress integer:=0;initial_storage integer;BEGIN
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 SELECT count(*) INTO initial_storage FROM private.closure_actions_v5 WHERE generation=g AND kind='STORAGE_DELETE';
 LOOP
  progress:=progress+1;
  IF progress>500 THEN RAISE EXCEPTION 'LIFECYCLE_NO_FINITE_PROGRESS: %',a;END IF;
  c:=public.rpc_claim_account_closure_action_service(a,g);k:=c->>'kind';
  IF k='EXCEPTIONS_PENDING' THEN
   IF expected_terminal<>'EXCEPTIONS_PENDING' THEN RAISE EXCEPTION 'LIFECYCLE_UNEXPECTED_EXCEPTION: %',c;END IF;
   IF EXISTS(SELECT 1 FROM private.closure_actions_v5 WHERE generation=g AND kind='AUTH_IDENTITY_ERASE' AND state<>'PENDING') THEN RAISE EXCEPTION 'LIFECYCLE_HELD_ACCOUNT_AUTH_ADMITTED';END IF;
   RETURN c||jsonb_build_object('iterations',progress,'initialStorageActions',initial_storage);
  ELSIF k='FINALIZE' THEN
   IF expected_terminal<>'CLOSED' THEN RAISE EXCEPTION 'LIFECYCLE_HELD_ACCOUNT_FINALIZABLE';END IF;
   finished:=public.rpc_finalize_account_closure_service(a,g);
   IF finished->>'state' IS DISTINCT FROM 'CLOSED' OR finished->>'relationalOutcome' IS DISTINCT FROM 'ORDINARY_PERSONAL_CONTENT_ERASED'
   OR public.rpc_finalize_account_closure_service(a,g) IS DISTINCT FROM finished
   OR public.rpc_claim_account_closure_action_service(a,g)->>'kind' IS DISTINCT FROM 'CLOSED'
   THEN RAISE EXCEPTION 'LIFECYCLE_FINALIZE_OR_REPLAY';END IF;
   RETURN finished||jsonb_build_object('iterations',progress,'initialStorageActions',initial_storage);
  ELSIF k NOT IN('STORAGE_DELETE','RELATIONAL_REDACT','AUTH_IDENTITY_ERASE') OR k IS NULL THEN RAISE EXCEPTION 'LIFECYCLE_UNKNOWN_ACTION: %',c;
  END IF;
  IF NOT guarded THEN
   BEGIN PERFORM public.rpc_dispatch_account_closure_action_service(a,g,(c->>'actionId')::uuid,gen_random_uuid());RAISE EXCEPTION 'LIFECYCLE_STALE_CLOSURE_ATTEMPT_ACCEPTED';EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL;END;
   BEGIN PERFORM public.rpc_finalize_account_closure_service(a,g);RAISE EXCEPTION 'LIFECYCLE_EARLY_FINALIZE_ACCEPTED';EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE;END IF;END;
   guarded:=true;
  END IF;
  IF c->>'state'='PENDING' THEN
   d:=public.rpc_dispatch_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid);
   IF d->'admitted' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_ACTION_NOT_ADMITTED';END IF;
   IF public.rpc_dispatch_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid)->'admitted' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_DUPLICATE_ACTION_ADMITTED';END IF;
  END IF;
  IF k='STORAGE_DELETE' THEN
   IF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=c->>'bucket' AND name=c->>'objectPath') THEN
    BEGIN PERFORM public.rpc_complete_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid,'STORAGE_OBJECT_ABSENT');RAISE EXCEPTION 'LIFECYCLE_PRESENT_STORAGE_ATTESTATION_ACCEPTED';EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_STORAGE_NOT_CLEAN' THEN RAISE;END IF;END;
   END IF;
   -- Managed Supabase forbids even a direct metadata DELETE. Preserve this
   -- platform boundary: neither bypass it nor manufacture an absent object.
   -- This intentionally ends the media branch before relational/Auth work.
   IF expected_terminal<>'STORAGE_API_REQUIRED' THEN RAISE EXCEPTION 'LIFECYCLE_UNEXPECTED_STORAGE_DEPENDENCY';END IF;
   BEGIN
    DELETE FROM storage.objects WHERE bucket_id=c->>'bucket' AND name=c->>'objectPath';
    RAISE EXCEPTION 'LIFECYCLE_MANAGED_STORAGE_GUARD_NOT_ENFORCED';
   EXCEPTION WHEN insufficient_privilege THEN
    IF position('Direct deletion from storage tables is not allowed' IN SQLERRM)=0 THEN RAISE;END IF;
   END;
   IF NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=c->>'bucket' AND name=c->>'objectPath')
   OR EXISTS(SELECT 1 FROM private.closure_actions_v5 WHERE generation=g AND kind IN('RELATIONAL_REDACT','AUTH_IDENTITY_ERASE') AND state<>'PENDING')
   THEN RAISE EXCEPTION 'LIFECYCLE_STORAGE_BOUNDARY_BYPASSED';END IF;
   RETURN jsonb_build_object('kind','STORAGE_API_REQUIRED','accountId',a,'generation',g,'admittedKind',k,
    'bucket',c->>'bucket','iterations',progress,'initialStorageActions',initial_storage,
    'managedDirectDeleteRefused',true,'storageAbsenceVerified',false,'relationalStarted',false,'authStarted',false);
  ELSIF k='RELATIONAL_REDACT' THEN
   d:=public.rpc_redact_account_closure_step_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid);
   IF EXISTS(SELECT 1 FROM private.closure_redaction_certificate_v5) THEN RAISE EXCEPTION 'LIFECYCLE_REDACTION_CERTIFICATE_LEAK';END IF;
  ELSE
   -- Negative before the external seam: a running Auth identity is rejected.
   BEGIN PERFORM public.rpc_complete_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');RAISE EXCEPTION 'LIFECYCLE_LIVE_AUTH_ATTESTATION_ACCEPTED';EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE;END IF;END;
   -- Synthetic GoTrue readback representation only. All IDs belong to this
   -- transaction's synthetic users; no real HTTP deletion is implied.
   UPDATE auth.users SET deleted_at=clock_timestamp(),email=null,phone=null,encrypted_password='',
    raw_user_meta_data='{}',raw_app_meta_data='{}',confirmation_token='',recovery_token='',
    email_change_token_current='',email_change_token_new='',phone_change_token=''
    WHERE id=a;
   -- The independently checked session condition must still prevent success.
   IF EXISTS(SELECT 1 FROM auth.sessions WHERE user_id=a) THEN
    BEGIN PERFORM public.rpc_complete_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');RAISE EXCEPTION 'LIFECYCLE_LIVE_SESSION_ATTESTATION_ACCEPTED';EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE;END IF;END;
   END IF;
   DELETE FROM auth.sessions WHERE user_id=a;
   DELETE FROM auth.mfa_factors WHERE user_id=a;
   DELETE FROM auth.refresh_tokens WHERE user_id=a::text;
   DELETE FROM auth.one_time_tokens WHERE user_id=a;
   DELETE FROM auth.webauthn_credentials WHERE user_id=a;
   DELETE FROM auth.identities WHERE user_id=a;
   d:=public.rpc_complete_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
   IF d->>'state' IS DISTINCT FROM 'VERIFIED' THEN RAISE EXCEPTION 'LIFECYCLE_AUTH_NOT_VERIFIED';END IF;
  END IF;
 END LOOP;
END $f$;

-- A real support command captures the exact visible group voice as evidence.
-- This branch must retain that object and ordinary progress must stop before
-- Auth. Rolling back the branch does NOT claim that closing a case releases a
-- legal hold: the unheld branch below is a separate test scenario.
SAVEPOINT scoped_group_voice;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb01","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb11"}',true);
SET LOCAL ROLE authenticated;
DO $capture$ DECLARE m jsonb:=(SELECT doc FROM group_media_probe WHERE name='voice_message');p jsonb;r jsonb;BEGIN
 p:=jsonb_build_object('channel','SERVICE','topic','TECHNICAL','title','LAB scoped group voice',
 'body','LAB sintetička provera očuvanja konkretnog grupnog glasa.','desiredOutcome',null,
 'context',jsonb_build_object('kind','GROUP_MESSAGE','id',m->>'messageId','revision',null),'evidence','[]'::jsonb);
 r:=public.rpc_support_submit_v5(auth.uid(),gen_random_uuid(),'CREATE',null,null,p::text);
 INSERT INTO lifecycle_observations VALUES('supportCapture',r);
END $capture$;
RESET ROLE;
INSERT INTO lifecycle_observations VALUES('heldVoiceStart',pg_temp.start_closure('00000000-0000-4000-8000-00000000bb03','00000000-0000-4000-8000-00000000bb13'));
DO $held$ DECLARE a uuid:='00000000-0000-4000-8000-00000000bb03';g uuid:=(SELECT(document->>'generation')::uuid FROM lifecycle_observations WHERE name='heldVoiceStart');r jsonb;p text;BEGIN
 SELECT storage_path INTO STRICT p FROM private.group_media_uploads_v5 WHERE account_id=a AND kind='VOICE';
 IF NOT private.closure_erasure_media_protected_v5(a,p) THEN RAISE EXCEPTION 'LIFECYCLE_SUPPORT_DID_NOT_PROTECT_VOICE';END IF;
 IF EXISTS(SELECT 1 FROM private.closure_actions_v5 WHERE generation=g AND object_path=p) THEN RAISE EXCEPTION 'LIFECYCLE_PROTECTED_VOICE_QUEUED';END IF;
 r:=pg_temp.finish_closure(a,g,'EXCEPTIONS_PENDING');
 IF NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='agreement-voice' AND name=p)
 OR NOT EXISTS(SELECT 1 FROM private.group_media_uploads_v5 WHERE account_id=a AND kind='VOICE')
 OR NOT EXISTS(SELECT 1 FROM auth.users WHERE id=a AND deleted_at IS NULL)
 THEN RAISE EXCEPTION 'LIFECYCLE_HELD_VOICE_OR_IDENTITY_ERASED';END IF;
 RAISE NOTICE 'LIFECYCLE_SCOPED_GROUP_VOICE_PASS %',r;
END $held$;
ROLLBACK TO SAVEPOINT scoped_group_voice;

INSERT INTO lifecycle_observations VALUES('photoClosureStart',pg_temp.start_closure('00000000-0000-4000-8000-00000000bb02','00000000-0000-4000-8000-00000000bb12'));
INSERT INTO lifecycle_observations SELECT 'photoClosureResult',pg_temp.finish_closure('00000000-0000-4000-8000-00000000bb02',(document->>'generation')::uuid,'STORAGE_API_REQUIRED') FROM lifecycle_observations WHERE name='photoClosureStart';
INSERT INTO lifecycle_observations VALUES('voiceClosureStart',pg_temp.start_closure('00000000-0000-4000-8000-00000000bb03','00000000-0000-4000-8000-00000000bb13'));
INSERT INTO lifecycle_observations SELECT 'voiceClosureResult',pg_temp.finish_closure('00000000-0000-4000-8000-00000000bb03',(document->>'generation')::uuid,'STORAGE_API_REQUIRED') FROM lifecycle_observations WHERE name='voiceClosureStart';
DO $media_boundary_readback$ BEGIN
 IF (SELECT count(*) FROM storage.objects)<>3
 OR NOT EXISTS(SELECT 1 FROM private.group_media_uploads_v5 WHERE account_id='00000000-0000-4000-8000-00000000bb02' AND kind='PHOTO')
 OR NOT EXISTS(SELECT 1 FROM private.group_media_uploads_v5 WHERE account_id='00000000-0000-4000-8000-00000000bb03' AND kind='VOICE')
 OR EXISTS(SELECT 1 FROM private.closure_redaction_certificate_v5)
 OR (SELECT count(*) FROM auth.users WHERE deleted_at IS NULL)<>5
 THEN RAISE EXCEPTION 'LIFECYCLE_MEDIA_BOUNDARY_WAS_NOT_PRESERVED';END IF;
END $media_boundary_readback$;

-- SQL_ONLY_PIN_FIXTURE is inserted here by the offline generator. It creates
-- a distinct owned conversation for bb04, which has no Storage object/upload.
-- It does not alter, rename or hide any media row from the preceding branches.
-- SQL_ONLY_PIN_FIXTURE
INSERT INTO public.ai_messages(id,account_id,conversation_id,role,body,proposed_fact_ids)
 VALUES('00000000-0000-4000-8000-00000000fc32','00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000fc31','USER','LAB privatna poruka za stvarnu relacionu redakciju.','{}');
INSERT INTO lifecycle_observations VALUES('sqlOnlyClosureStart',pg_temp.start_closure('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000bb14'));
INSERT INTO lifecycle_observations SELECT 'sqlOnlyClosureResult',pg_temp.finish_closure('00000000-0000-4000-8000-00000000bb04',(document->>'generation')::uuid,'CLOSED') FROM lifecycle_observations WHERE name='sqlOnlyClosureStart';
DO $sql_only_readback$ DECLARE a uuid:='00000000-0000-4000-8000-00000000bb04';BEGIN
 -- The admitted contract retains the pseudonymous conversation header. Its
 -- personal content, structured facts and both pin sidecars must be gone.
 IF EXISTS(SELECT 1 FROM public.ai_messages WHERE account_id=a)
 OR EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE account_id=a)
 OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_pending WHERE account_id=a)
 OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_results WHERE account_id=a)
 OR EXISTS(SELECT 1 FROM private.closure_redaction_certificate_v5)
 OR EXISTS(SELECT 1 FROM private.closure_actions_v5 WHERE account_id=a AND kind='STORAGE_DELETE')
 THEN RAISE EXCEPTION 'LIFECYCLE_SQL_ONLY_PIN_RESIDUE_OR_UNEXPECTED_MEDIA';END IF;
 IF (SELECT count(*) FROM auth.users WHERE deleted_at IS NULL)<>4 OR (SELECT count(*) FROM storage.objects)<>3
 THEN RAISE EXCEPTION 'LIFECYCLE_FOREIGN_IDENTITY_OR_STORAGE_CHANGED';END IF;
END $sql_only_readback$;
SELECT jsonb_build_object('qualification','NATIVE_CLOSURE_SCOPED_AND_RELATIONAL_SQL_PASS_STORAGE_HTTP_PENDING',
 'source',(SELECT source_sha FROM lifecycle_seal_fixture),'erasure',(SELECT erasure_sha FROM lifecycle_seal_fixture),
 'catalogCount',jsonb_array_length(private.data_export_dataset_catalog()),
 'photoClosure',(SELECT document FROM lifecycle_observations WHERE name='photoClosureResult'),
 'voiceClosure',(SELECT document FROM lifecycle_observations WHERE name='voiceClosureResult'),
 'sqlOnlyClosure',(SELECT document FROM lifecycle_observations WHERE name='sqlOnlyClosureResult'),
 'retention',(SELECT document FROM lifecycle_observations WHERE name='retentionResult'),
 'exportOwnedCounts',(SELECT document FROM lifecycle_observations WHERE name='exportOwnedCounts'),
 'fullR10Qualified',false,'storageHttpQualified',false,'authHttpQualified',false,
 'boundary','ROLLBACK_ONLY_TECHNICAL_INPUT_NOT_DURABLE_CERTIFICATE_HTTP_STORAGE_GOTRUE_OR_DEVICE_PROOF') AS qualification;
