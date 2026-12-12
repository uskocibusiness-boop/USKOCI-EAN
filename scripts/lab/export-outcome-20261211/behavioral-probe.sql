-- Executed only inside the generated native rollback savepoint. Synthetic Auth
-- sessions and byte-sized snapshot payloads exercise the real claim/status/
-- request/lock/constraints/ACL. They do not certify projection completeness,
-- an approved/active retention policy, Storage HTTP or a physical device.
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,created_at,raw_app_meta_data,raw_user_meta_data)
 SELECT ('00000000-0000-4000-8000-00000000ee0'||i)::uuid,'export-outcome-'||i||'@lab.uskoci.invalid',clock_timestamp(),
 '{"provider":"email","providers":["email"]}'::jsonb,jsonb_build_object('full_name','LAB Export '||i,'adult_self_attested_v1',true)
 FROM generate_series(1,3)i;
INSERT INTO auth.sessions(id,user_id,created_at,updated_at)
 SELECT ('00000000-0000-4000-8000-00000000ee1'||i)::uuid,('00000000-0000-4000-8000-00000000ee0'||i)::uuid,
 clock_timestamp(),clock_timestamp() FROM generate_series(1,3)i;
CREATE TEMP TABLE export_outcome_observations(name text PRIMARY KEY, document jsonb NOT NULL);
GRANT SELECT,INSERT,UPDATE ON export_outcome_observations TO authenticated,service_role;
CREATE TEMP TABLE export_outcome_sizes(account_id uuid PRIMARY KEY,units integer NOT NULL,unit text NOT NULL DEFAULT 'x');
INSERT INTO export_outcome_sizes VALUES
 ('00000000-0000-4000-8000-00000000ee01',8388608,'x'),
 ('00000000-0000-4000-8000-00000000ee02',8388593,'x'),
 ('00000000-0000-4000-8000-00000000ee03',16,'x');
-- Explicit payload stand-in, restored by ROLLBACK TO before source readback.
CREATE OR REPLACE FUNCTION private.data_export_snapshot(p_account_id uuid,p_receipt_id uuid,p_binding jsonb,p_cutoff timestamptz)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $export_fixture$
 SELECT jsonb_build_object('fixture',repeat(unit,units))::text FROM pg_temp.export_outcome_sizes WHERE account_id=p_account_id
$export_fixture$;

-- POLICY_FIXTURE_INSERTION_POINT (generated from the existing final-runtime
-- policy probe before its independent negative controls; not an approval).

DO $fixture_ready$ BEGIN
 IF private.data_export_policy_binding() IS NULL THEN RAISE EXCEPTION 'EXPORT_OUTCOME_FIXTURE_POLICY_NOT_READY';END IF;
 IF octet_length(private.data_export_snapshot('00000000-0000-4000-8000-00000000ee02',gen_random_uuid(),NULL,clock_timestamp()))<>8388608
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_EXACT_BOUNDARY_FIXTURE_INVALID';END IF;
END $fixture_ready$;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000ee01","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000ee11"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO export_outcome_observations VALUES('firstRequest',public.rpc_request_data_export('native_export_outcome_first'));
DO $acl$ DECLARE denied boolean:=false;BEGIN
 BEGIN PERFORM public.rpc_claim_data_export(NULL,NULL);
 EXCEPTION WHEN insufficient_privilege THEN denied:=true;END;
 IF NOT denied THEN RAISE EXCEPTION 'EXPORT_OUTCOME_AUTHENTICATED_CLAIM_ALLOWED';END IF;
END $acl$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $claim$ DECLARE id uuid:=(SELECT (document->>'receiptId')::uuid FROM export_outcome_observations WHERE name='firstRequest');c jsonb;BEGIN
 IF public.rpc_claim_data_export(id,'00000000-0000-4000-8000-00000000ee02')->>'kind' IS DISTINCT FROM 'NONE'
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_FOREIGN_RECEIPT_CLAIMED';END IF;
 c:=public.rpc_claim_data_export(id,'00000000-0000-4000-8000-00000000ee01');
 IF c IS DISTINCT FROM '{"kind":"NOT_READY","code":"EXPORT_SNAPSHOT_TOO_LARGE"}'::jsonb
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_OVERSIZED_RESPONSE';END IF;
 IF public.rpc_claim_data_export(id,'00000000-0000-4000-8000-00000000ee01')->>'kind' IS DISTINCT FROM 'NONE'
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_TERMINAL_RECLAIMED';END IF;
END $claim$;
RESET ROLE;
DO $terminal$ DECLARE r public.data_export_requests;BEGIN
 SELECT * INTO r FROM public.data_export_requests WHERE id=(SELECT (document->>'receiptId')::uuid FROM export_outcome_observations WHERE name='firstRequest');
 IF r.status<>'FAILED' OR r.failure_code IS DISTINCT FROM 'EXPORT_SNAPSHOT_TOO_LARGE' OR r.completed_at IS NULL
 OR r.export_attempt_count<>0 OR r.active_export_attempt_id IS NOT NULL OR r.export_next_attempt_at IS NOT NULL
 OR EXISTS(SELECT 1 FROM private.data_export_artifacts WHERE receipt_id=r.id)
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_TERMINAL_NOT_PERSISTED';END IF;
 INSERT INTO export_outcome_observations VALUES('terminal',jsonb_build_object('status',r.status,'failureCode',r.failure_code,'attempts',r.export_attempt_count));
END $terminal$;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000ee01","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000ee11"}',true);
SET LOCAL ROLE authenticated;
DO $replay$ DECLARE r jsonb;s jsonb;BEGIN
 s:=public.rpc_get_data_export_status();
 IF s#>>'{request,status}' IS DISTINCT FROM 'FAILED' OR s#>>'{request,failureCode}' IS DISTINCT FROM 'EXPORT_SNAPSHOT_TOO_LARGE'
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_STATUS_NOT_AUTHORITATIVE';END IF;
 r:=public.rpc_request_data_export('native_export_outcome_first');
 IF r->>'status' IS DISTINCT FROM 'FAILED' OR r->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_SAME_KEY_REOPENED';END IF;
 INSERT INTO export_outcome_observations VALUES('explicitNext',public.rpc_request_data_export('native_export_outcome_explicit_next'));
END $replay$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000ee02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000ee12"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO export_outcome_observations VALUES('exactBoundaryRequest',public.rpc_request_data_export('native_export_outcome_exact_boundary'));
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $boundary$ DECLARE r jsonb;BEGIN
 r:=public.rpc_claim_data_export((SELECT (document->>'receiptId')::uuid FROM export_outcome_observations WHERE name='exactBoundaryRequest'),'00000000-0000-4000-8000-00000000ee02');
 IF r->>'kind' IS DISTINCT FROM 'CLAIMED' OR (r->>'byteLength')::integer<>8388608
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_EXISTING_BOUNDARY_REJECTED';END IF;
 INSERT INTO export_outcome_observations VALUES('exactBoundaryClaim',r-'snapshotText');
END $boundary$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000ee03","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000ee13"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO export_outcome_observations VALUES('smallRequest',public.rpc_request_data_export('native_export_outcome_small'));
RESET ROLE;
-- A single multi-command PostgreSQL request can share statement_timestamp()
-- across these inserts. Establish the intended oldest request explicitly;
-- random UUID tie-breaking must not decide this global progression scenario.
UPDATE public.data_export_requests SET requested_at=statement_timestamp()-interval '1 hour'
 WHERE id=(SELECT (document->>'receiptId')::uuid FROM export_outcome_observations WHERE name='explicitNext');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $global$ DECLARE c jsonb;BEGIN
 c:=public.rpc_claim_data_export(NULL,NULL);
 IF c->>'kind' IS DISTINCT FROM 'CLAIMED' OR c->>'accountId' IS DISTINCT FROM '00000000-0000-4000-8000-00000000ee03'
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_GLOBAL_STARVED_NEXT_OWNER';END IF;
 INSERT INTO export_outcome_observations VALUES('globalNext',c-'snapshotText');
END $global$;
RESET ROLE;
DO $global_terminal$ BEGIN
 IF (SELECT status FROM public.data_export_requests WHERE id=(SELECT (document->>'receiptId')::uuid FROM export_outcome_observations WHERE name='explicitNext')) IS DISTINCT FROM 'FAILED'
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_GLOBAL_LEFT_OVERSIZED_OPEN';END IF;
END $global_terminal$;
-- An earlier upload outcome was unknown. Preserve its exact identity and
-- schedule existing cleanup; never delete a guessed Storage path.
UPDATE private.data_export_artifacts SET lease_until=clock_timestamp()-interval '1 second',
 download_grant_id=gen_random_uuid(),download_grant_expires_at=clock_timestamp()+interval '1 minute'
 WHERE id=(SELECT (document->>'attemptId')::uuid FROM export_outcome_observations WHERE name='exactBoundaryClaim');
UPDATE export_outcome_sizes SET units=4194304,unit='č' WHERE account_id='00000000-0000-4000-8000-00000000ee02';
SET LOCAL ROLE service_role;
DO $unknown$ DECLARE c jsonb:=(SELECT document FROM export_outcome_observations WHERE name='exactBoundaryClaim');BEGIN
 IF public.rpc_claim_data_export((c->>'receiptId')::uuid,(c->>'accountId')::uuid)->>'code' IS DISTINCT FROM 'EXPORT_SNAPSHOT_TOO_LARGE'
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_UNKNOWN_NOT_TERMINAL';END IF;
END $unknown$;
RESET ROLE;
DO $cleanup$ DECLARE c jsonb:=(SELECT document FROM export_outcome_observations WHERE name='exactBoundaryClaim');a private.data_export_artifacts;r public.data_export_requests;BEGIN
 SELECT * INTO a FROM private.data_export_artifacts WHERE id=(c->>'attemptId')::uuid;
 SELECT * INTO r FROM public.data_export_requests WHERE id=(c->>'receiptId')::uuid;
 IF a.id IS NULL OR a.object_path IS DISTINCT FROM c->>'objectPath' OR a.deleted_at IS NOT NULL OR a.cleanup_not_before>clock_timestamp()
 OR a.download_grant_id IS NOT NULL OR a.download_grant_expires_at IS NOT NULL OR r.active_export_attempt_id IS DISTINCT FROM a.id
 OR r.export_attempt_count<>1 OR r.status<>'FAILED' OR r.failure_code IS DISTINCT FROM 'EXPORT_SNAPSHOT_TOO_LARGE'
 OR (SELECT count(*) FROM private.data_export_artifacts WHERE receipt_id=r.id)<>1
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_UNKNOWN_CLEANUP_NOT_FENCED';END IF;
END $cleanup$;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000ee01","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000ee11"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO export_outcome_observations VALUES('policyRequest',public.rpc_request_data_export('native_export_outcome_policy'));
RESET ROLE;
UPDATE private.retention_policy_sets SET export_delivery=NULL WHERE id='00000000-0000-4000-8000-00000000fc02';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $policy_closed$ BEGIN
 IF public.rpc_claim_data_export((SELECT (document->>'receiptId')::uuid FROM export_outcome_observations WHERE name='policyRequest'),'00000000-0000-4000-8000-00000000ee01')->>'code' IS DISTINCT FROM 'EXPORT_POLICY_NOT_READY'
 THEN RAISE EXCEPTION 'EXPORT_OUTCOME_POLICY_REFUSAL_CHANGED';END IF;
END $policy_closed$;
RESET ROLE;
DO $final$ BEGIN
 IF (SELECT status FROM public.data_export_requests WHERE id=(SELECT (document->>'receiptId')::uuid FROM export_outcome_observations WHERE name='policyRequest')) IS DISTINCT FROM 'REQUESTED'
 OR EXISTS(SELECT 1 FROM storage.objects) THEN RAISE EXCEPTION 'EXPORT_OUTCOME_UNRELATED_STATE_CHANGED';END IF;
END $final$;
