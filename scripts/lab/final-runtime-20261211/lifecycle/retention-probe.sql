-- A one-second SYNTHETIC policy exercises actual observed abandonment; this
-- is not the approved production duration. No origin trigger is disabled and
-- no abandonment timestamp is backdated. Outer rollback removes the policy.
DO $retention_policy$ DECLARE p jsonb;BEGIN
 p:=jsonb_build_object('schemaVersion',1,'adapterVersion','P3_AI_ABANDONED_UNBOUND_V1',
 'dataClass','AI_VOLATILE','dataset','AI_ABANDONED_UNBOUND','action','DELETE','trigger','OBSERVED_ABANDONMENT',
 'retentionSeconds',1,'privacyDocumentId','00000000-0000-4000-8000-00000000fc01',
 'privacyContentSha256',(SELECT content_sha256 FROM private.legal_document_versions WHERE id='00000000-0000-4000-8000-00000000fc01'));
 UPDATE private.retention_policy_sets SET retention_execution=p||jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex')) WHERE id='00000000-0000-4000-8000-00000000fc02';
 IF private.retention_execution_binding() IS NULL THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_FIXTURE_POLICY_REJECTED';END IF;
END $retention_policy$;
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 VALUES('00000000-0000-4000-8000-00000000fc21','00000000-0000-4000-8000-00000000bb05','NEED_INTAKE','OPEN','NEED_FACT_V2');
INSERT INTO public.ai_messages(id,account_id,conversation_id,role,body,proposed_fact_ids)
 VALUES('00000000-0000-4000-8000-00000000fc22','00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000fc21','USER','LAB napušten razgovor bez vezanih činjenica.','{}');
UPDATE public.ai_conversations SET status='ABANDONED' WHERE id='00000000-0000-4000-8000-00000000fc21';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.rpc_set_retention_hold('00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000fc21','lifecycle_ai_hold',true,0);
SELECT pg_sleep(1.1);
DO $held_claim$ BEGIN
 IF public.rpc_claim_retention_job('00000000-0000-4000-8000-00000000bb05')->>'kind' IS DISTINCT FROM 'NONE' THEN RAISE EXCEPTION 'LIFECYCLE_HELD_RETENTION_CLAIMED';END IF;
END $held_claim$;
SELECT public.rpc_set_retention_hold('00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000fc21','lifecycle_ai_hold',false,1);
INSERT INTO lifecycle_observations VALUES('retentionClaim',public.rpc_claim_retention_job('00000000-0000-4000-8000-00000000bb05'));
DO $claim$ DECLARE j jsonb:=(SELECT document FROM lifecycle_observations WHERE name='retentionClaim');BEGIN
 IF j->>'kind' IS DISTINCT FROM 'CLAIMED' THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_NOT_CLAIMED: %',j;END IF;
 BEGIN PERFORM public.rpc_execute_retention_job((j->>'jobId')::uuid,gen_random_uuid());RAISE EXCEPTION 'LIFECYCLE_STALE_RETENTION_ATTEMPT_ACCEPTED';EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL;END;
END $claim$;
RESET ROLE;
SAVEPOINT retention_hold_race;
SET LOCAL ROLE service_role;
SELECT public.rpc_set_retention_hold('00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000fc21','lifecycle_ai_hold',true,2);
DO $held_execute$ DECLARE j jsonb:=(SELECT document FROM lifecycle_observations WHERE name='retentionClaim');r jsonb;BEGIN
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 IF r->>'status' IS DISTINCT FROM 'BLOCKED' OR r->>'code' IS DISTINCT FROM 'HELD' THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_HOLD_RACE_IGNORED';END IF;
END $held_execute$;
RESET ROLE;
ROLLBACK TO SAVEPOINT retention_hold_race;
SAVEPOINT retention_policy_race;
UPDATE private.retention_policy_sets SET retention_execution=jsonb_set(retention_execution,'{retentionSeconds}','2'::jsonb) WHERE id='00000000-0000-4000-8000-00000000fc02';
UPDATE private.retention_policy_sets SET retention_execution=jsonb_set(retention_execution,'{contentSha256}',to_jsonb(encode(extensions.digest(convert_to((retention_execution-'contentSha256')::text,'UTF8'),'sha256'),'hex'))) WHERE id='00000000-0000-4000-8000-00000000fc02';
SET LOCAL ROLE service_role;
DO $policy_changed$ DECLARE j jsonb:=(SELECT document FROM lifecycle_observations WHERE name='retentionClaim');r jsonb;BEGIN
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 IF r->>'code' IS DISTINCT FROM 'POLICY_CHANGED' THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_POLICY_RACE_IGNORED';END IF;
END $policy_changed$;
RESET ROLE;
ROLLBACK TO SAVEPOINT retention_policy_race;
SET LOCAL ROLE service_role;
DO $retained_delete$ DECLARE j jsonb:=(SELECT document FROM lifecycle_observations WHERE name='retentionClaim');r jsonb;BEGIN
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 IF r->>'status' IS DISTINCT FROM 'SUCCEEDED' OR r->'deletedMessages' IS DISTINCT FROM '1'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_DID_NOT_DELETE: %',r;END IF;
 IF public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid)->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_RESULT_REPLAY';END IF;
 INSERT INTO lifecycle_observations VALUES('retentionResult',r);
END $retained_delete$;
RESET ROLE;
DO $retention_readback$ BEGIN
 IF EXISTS(SELECT 1 FROM public.ai_conversations WHERE id='00000000-0000-4000-8000-00000000fc21')
 OR EXISTS(SELECT 1 FROM public.ai_messages WHERE id='00000000-0000-4000-8000-00000000fc22')
 THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_CASCADE_INCOMPLETE';END IF;
END $retention_readback$;
