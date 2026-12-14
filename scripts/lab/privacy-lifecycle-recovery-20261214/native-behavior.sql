-- Native SQL behavior only: synthetic managed rows, actual application triggers
-- and RPCs. No Auth/Storage HTTP or physical bytes are simulated as proof.
-- The outer rehearsal owns the transaction and rolls this savepoint back.
SAVEPOINT privacy_behavior;
CREATE TEMP TABLE privacy_native_behavior_proof(label text PRIMARY KEY) ON COMMIT DROP;
DO $behavior$
<<privacy_native_behavior>>
DECLARE
 export_owner uuid:=gen_random_uuid(); closure_owner uuid:=gen_random_uuid(); session_id uuid:=gen_random_uuid();
 req jsonb; part jsonb; cleanup jsonb; again jsonb; review jsonb; started jsonb; action jsonb; identity jsonb; next_identity jsonb;
 generation uuid; receipt uuid; artifact uuid; prior_attempt uuid; result jsonb; step integer; deleted_audits integer; rejected boolean;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='data-export-artifacts' AND public=false)
 THEN RAISE EXCEPTION 'PRIVACY_NATIVE_EXISTING_PRIVATE_EXPORT_BUCKET_REQUIRED';END IF;
 -- Same bounded managed-Auth metadata seam as the existing native R10 fixture.
 -- These INSERTs exercise the real account/profile initialization triggers.
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data)
 VALUES(export_owner,export_owner::text||'@privacy-recovery.invalid',clock_timestamp(),
  '{"adult_self_attested_v1":true,"full_name":"Privacy rollback fixture"}','{}'),
 (closure_owner,closure_owner::text||'@privacy-recovery.invalid',clock_timestamp(),
  '{"adult_self_attested_v1":true,"full_name":"Privacy rollback fixture"}','{}');
 INSERT INTO auth.sessions(id,user_id) VALUES(session_id,closure_owner);
 IF (SELECT count(*) FROM public.app_accounts WHERE id IN(export_owner,closure_owner))<>2
 THEN RAISE EXCEPTION 'PRIVACY_NATIVE_AUTH_INITIALIZATION_FAILED';END IF;

 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',export_owner,'role','authenticated')::text,true);
 req:=public.rpc_request_data_export('privacy_native_'||replace(gen_random_uuid()::text,'-',''));
 receipt:=(req->>'receiptId')::uuid;
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 part:=public.rpc_claim_data_export(receipt,export_owner);
 IF part->>'kind' IS DISTINCT FROM 'CLAIMED' OR part->>'accountId' IS DISTINCT FROM export_owner::text
 THEN RAISE EXCEPTION 'PRIVACY_NATIVE_REAL_EXPORT_CLAIM_FAILED';END IF;
 artifact:=(part->>'artifactGeneration')::uuid;
 -- This metadata-only INSERT has no physical bytes. Its subtransaction is
 -- discarded rather than bypassing Storage's protected DELETE operation.
 BEGIN
  INSERT INTO storage.objects(bucket_id,name,owner_id) VALUES('data-export-artifacts',part->>'objectPath',export_owner::text);
  IF NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='data-export-artifacts' AND name=part->>'objectPath')
  THEN RAISE EXCEPTION 'PRIVACY_NATIVE_PRODUCER_NOT_PRESENT';END IF;
  RAISE EXCEPTION 'PRIVACY_NATIVE_EXPECTED_INSERT_ROLLBACK' USING ERRCODE='PZ001';
 EXCEPTION WHEN SQLSTATE 'PZ001' THEN NULL;END;
 INSERT INTO privacy_native_behavior_proof VALUES('live canonical export producer admitted under actual Storage trigger');

 PERFORM private.revoke_data_export_receipt(receipt,export_owner);
 -- Explicit historical fixture clocks, not a policy or retention change.
 UPDATE private.data_export_artifacts SET lease_until=clock_timestamp()-interval '1 minute',
  cleanup_not_before=clock_timestamp()-interval '1 minute' WHERE id=artifact AND account_id=export_owner;
 cleanup:=public.rpc_claim_data_export_cleanup(receipt,export_owner);
 IF cleanup->>'kind' IS DISTINCT FROM 'CLAIMED' THEN RAISE EXCEPTION 'PRIVACY_NATIVE_CLEANUP_NOT_CLAIMED';END IF;
 rejected:=false;
 BEGIN
  INSERT INTO storage.objects(bucket_id,name,owner_id) VALUES('data-export-artifacts',part->>'objectPath',export_owner::text);
 EXCEPTION WHEN SQLSTATE 'PT409' THEN rejected:=SQLERRM='EXPORT_ATTEMPT_STALE';END;
 IF NOT rejected THEN RAISE EXCEPTION 'PRIVACY_NATIVE_LATE_PRODUCER_NOT_REJECTED';END IF;
 PERFORM public.rpc_complete_data_export_cleanup(receipt,artifact,(cleanup->>'cleanupAttemptId')::uuid,false);
 IF NOT EXISTS(SELECT 1 FROM private.data_export_artifacts WHERE id=artifact AND cleanup_deleted IS FALSE AND cleanup_next_at>clock_timestamp())
 THEN RAISE EXCEPTION 'PRIVACY_NATIVE_UNKNOWN_CLEANUP_NOT_RETRYABLE';END IF;
 IF public.rpc_claim_data_export_cleanup(receipt,export_owner)->>'kind' IS DISTINCT FROM 'NONE'
 THEN RAISE EXCEPTION 'PRIVACY_NATIVE_CLEANUP_RETRY_TOO_EARLY';END IF;
 INSERT INTO privacy_native_behavior_proof VALUES('late producer rejected; unknown cleanup retains bounded retry clock');

 prior_attempt:=(cleanup->>'cleanupAttemptId')::uuid;
 UPDATE private.data_export_artifacts SET cleanup_next_at=clock_timestamp()-interval '1 second' WHERE id=artifact;
 cleanup:=public.rpc_claim_data_export_cleanup(receipt,export_owner);
 PERFORM public.rpc_complete_data_export_cleanup(receipt,artifact,(cleanup->>'cleanupAttemptId')::uuid,true);
 SELECT count(*) INTO deleted_audits FROM private.marketplace_audit_log WHERE entity_id=receipt AND event_type='DATA_EXPORT_ARTIFACT_DELETED';
 PERFORM public.rpc_complete_data_export_cleanup(receipt,artifact,(cleanup->>'cleanupAttemptId')::uuid,true);
 IF NOT EXISTS(SELECT 1 FROM private.data_export_artifacts WHERE id=artifact AND cleanup_deleted IS TRUE AND cleanup_next_at IS NULL AND deleted_at IS NOT NULL)
 OR public.rpc_claim_data_export_cleanup(receipt,export_owner)->>'kind' IS DISTINCT FROM 'NONE'
 OR (SELECT count(*) FROM private.marketplace_audit_log WHERE entity_id=receipt AND event_type='DATA_EXPORT_ARTIFACT_DELETED')<>deleted_audits
 THEN RAISE EXCEPTION 'PRIVACY_NATIVE_CLEANUP_NOT_TERMINAL_IDEMPOTENT';END IF;
 rejected:=false;
 BEGIN PERFORM public.rpc_complete_data_export_cleanup(receipt,artifact,prior_attempt,true);
 EXCEPTION WHEN SQLSTATE 'PT409' THEN rejected:=SQLERRM='EXPORT_ATTEMPT_STALE';END;
 IF NOT rejected THEN RAISE EXCEPTION 'PRIVACY_NATIVE_OLD_CLEANUP_TOKEN_ACCEPTED';END IF;
 INSERT INTO privacy_native_behavior_proof VALUES('cleanup terminal replay, no repeated audit and stale-token rejection');

 -- A legacy successful cleanup had next_at set. It must get exactly one final
 -- fenced pass when moving to the terminal representation; no row migration.
 UPDATE private.data_export_artifacts SET cleanup_next_at=clock_timestamp()-interval '1 second' WHERE id=artifact;
 cleanup:=public.rpc_claim_data_export_cleanup(receipt,export_owner);
 IF cleanup->>'kind' IS DISTINCT FROM 'CLAIMED' THEN RAISE EXCEPTION 'PRIVACY_NATIVE_LEGACY_FINAL_PASS_MISSING';END IF;
 PERFORM public.rpc_complete_data_export_cleanup(receipt,artifact,(cleanup->>'cleanupAttemptId')::uuid,true);
 IF public.rpc_claim_data_export_cleanup(receipt,export_owner)->>'kind' IS DISTINCT FROM 'NONE'
 THEN RAISE EXCEPTION 'PRIVACY_NATIVE_LEGACY_POLL_NOT_TERMINAL';END IF;
 INSERT INTO privacy_native_behavior_proof VALUES('legacy successful polling receives one final terminal pass');

 -- Start and redact an ordinary empty account via the real current closure
 -- commands. No execution/action row or verification result is forged.
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',closure_owner,'role','authenticated','session_id',session_id)::text,true);
 PERFORM public.rpc_prepare_account_closure(closure_owner,0,gen_random_uuid());
 review:=public.rpc_review_account_closure_execution(closure_owner);
 IF review->'ready' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'PRIVACY_NATIVE_CLOSURE_NOT_READY: %',review->>'code';END IF;
 started:=public.rpc_start_account_closure_execution(closure_owner,(review->>'requestId')::uuid,(review->>'revision')::integer,gen_random_uuid(),review->>'policySha256');
 generation:=(started->>'generation')::uuid;
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 action:=public.rpc_claim_account_closure_action_service(closure_owner,generation);
 IF action->>'kind' IS DISTINCT FROM 'RELATIONAL_REDACT' THEN RAISE EXCEPTION 'PRIVACY_NATIVE_EXPECTED_EMPTY_RELATIONAL_ACTION';END IF;
 PERFORM public.rpc_dispatch_account_closure_action_service(closure_owner,generation,(action->>'actionId')::uuid,(action->>'attemptId')::uuid);
 FOR step IN 1..160 LOOP
  result:=public.rpc_redact_account_closure_step_service(closure_owner,generation,(action->>'actionId')::uuid,(action->>'attemptId')::uuid);
  EXIT WHEN result->>'state'='VERIFIED';
 END LOOP;
 IF result->>'state' IS DISTINCT FROM 'VERIFIED' THEN RAISE EXCEPTION 'PRIVACY_NATIVE_RELATIONAL_DID_NOT_FINISH';END IF;
 identity:=public.rpc_claim_account_closure_action_service(closure_owner,generation);
 IF identity->>'kind' IS DISTINCT FROM 'AUTH_IDENTITY_ERASE' THEN RAISE EXCEPTION 'PRIVACY_NATIVE_AUTH_ACTION_NOT_READY';END IF;
 PERFORM public.rpc_dispatch_account_closure_action_service(closure_owner,generation,(identity->>'actionId')::uuid,(identity->>'attemptId')::uuid);
 again:=public.rpc_claim_account_closure_action_service(closure_owner,generation);
 IF again->>'state' IS DISTINCT FROM 'DISPATCHED' OR again->>'attemptId' IS DISTINCT FROM identity->>'attemptId'
 THEN RAISE EXCEPTION 'PRIVACY_NATIVE_AUTH_RETRY_BEFORE_LEASE';END IF;
 UPDATE private.closure_actions_v5 x SET dispatched_at=clock_timestamp()-interval '16 minutes'
  WHERE x.id=(identity->>'actionId')::uuid AND x.account_id=closure_owner AND x.generation=privacy_native_behavior.generation;
 next_identity:=public.rpc_claim_account_closure_action_service(closure_owner,generation);
 IF next_identity->>'state' IS DISTINCT FROM 'PENDING' OR next_identity->>'attemptId' IS NULL OR next_identity->>'attemptId'=identity->>'attemptId'
 OR next_identity->>'actionId' IS DISTINCT FROM identity->>'actionId' OR next_identity->>'generation' IS DISTINCT FROM identity->>'generation'
 THEN RAISE EXCEPTION 'PRIVACY_NATIVE_AUTH_NOT_READMITTED';END IF;
 rejected:=false;
 BEGIN PERFORM public.rpc_dispatch_account_closure_action_service(closure_owner,generation,(identity->>'actionId')::uuid,(identity->>'attemptId')::uuid);
 EXCEPTION WHEN SQLSTATE 'PT409' THEN rejected:=SQLERRM='CLOSURE_ATTEMPT_STALE';END;
 IF NOT rejected THEN RAISE EXCEPTION 'PRIVACY_NATIVE_OLD_AUTH_TOKEN_ACCEPTED';END IF;
 INSERT INTO privacy_native_behavior_proof VALUES('actual Auth action honors lease, rotates only same subject/generation and rejects stale dispatch');

 PERFORM public.rpc_dispatch_account_closure_action_service(closure_owner,generation,(next_identity->>'actionId')::uuid,(next_identity->>'attemptId')::uuid);
 -- Explicit managed-Auth tombstone seam. This does not claim GoTrue DELETE.
 UPDATE auth.users SET deleted_at=clock_timestamp(),email=NULL,phone=NULL,encrypted_password='',
  raw_user_meta_data='{}',raw_app_meta_data='{}',confirmation_token='',recovery_token='',
  email_change_token_current='',email_change_token_new='',phone_change_token='' WHERE id=closure_owner;
 DELETE FROM auth.sessions WHERE user_id=closure_owner;
 UPDATE private.closure_actions_v5 SET dispatched_at=clock_timestamp()-interval '16 minutes' WHERE id=(next_identity->>'actionId')::uuid;
 again:=public.rpc_claim_account_closure_action_service(closure_owner,generation);
 IF again->>'state' IS DISTINCT FROM 'DISPATCHED' OR again->>'attemptId' IS DISTINCT FROM next_identity->>'attemptId'
 THEN RAISE EXCEPTION 'PRIVACY_NATIVE_ERASED_SUBJECT_REDISPATCHED';END IF;
 PERFORM public.rpc_complete_account_closure_action_service(closure_owner,generation,(next_identity->>'actionId')::uuid,
  (next_identity->>'attemptId')::uuid,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
 result:=public.rpc_finalize_account_closure_service(closure_owner,generation);
 IF result->>'state' IS DISTINCT FROM 'CLOSED' THEN RAISE EXCEPTION 'PRIVACY_NATIVE_AUTH_CLOSURE_NOT_CLOSED';END IF;
 INSERT INTO privacy_native_behavior_proof VALUES('erased Auth subject is reconciled without retry; actual closure completes CLOSED');
END $behavior$;
SELECT jsonb_build_object('kind','PRIVACY_NATIVE_SQL_BEHAVIOR_PASS','checks',jsonb_agg(label ORDER BY label),
 'scope','native SQL with declared managed Auth/Storage metadata seams; no HTTP or parallel connection claim') AS behavior
 FROM privacy_native_behavior_proof;
ROLLBACK TO SAVEPOINT privacy_behavior;
RELEASE SAVEPOINT privacy_behavior;
