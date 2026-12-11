-- Actual request/claim/complete/grant/revoke RPCs. Storage rows below represent
-- metadata only; no claim is made about HTTP byte transfer or signed URLs.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO lifecycle_observations VALUES('exportRequest',public.rpc_request_data_export('lifecycle_export_20261211'));
DO $replay$ BEGIN
 IF public.rpc_request_data_export('lifecycle_export_20261211')->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_REQUEST_REPLAY';END IF;
END $replay$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO lifecycle_observations SELECT 'exportClaim',public.rpc_claim_data_export((document->>'receiptId')::uuid,'00000000-0000-4000-8000-00000000bb02') FROM lifecycle_observations WHERE name='exportRequest';
RESET ROLE;
DO $snapshot$ DECLARE c jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportClaim');d jsonb;peer jsonb;BEGIN
 IF c->>'kind' IS DISTINCT FROM 'CLAIMED' THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_NOT_CLAIMED: %',c;END IF;
 d:=(c->>'snapshotText')::jsonb;
 peer:=private.data_export_snapshot('00000000-0000-4000-8000-00000000bb03',gen_random_uuid(),private.data_export_policy_binding(),clock_timestamp())::jsonb;
 IF d#>'{datasetCounts,ownGroupMedia}' IS DISTINCT FROM '1'::jsonb OR d#>>'{datasets,ownGroupMedia,0,kind}' IS DISTINCT FROM 'PHOTO'
 OR peer#>>'{datasets,ownGroupMedia,0,kind}' IS DISTINCT FROM 'VOICE'
 OR d#>'{datasetCounts,aiPinPending}' IS DISTINCT FROM '1'::jsonb OR d#>'{datasetCounts,aiPinResults}' IS DISTINCT FROM '1'::jsonb
 OR peer#>'{datasetCounts,aiPinPending}' IS DISTINCT FROM '0'::jsonb OR peer#>'{datasetCounts,aiPinResults}' IS DISTINCT FROM '0'::jsonb
 OR (d#>'{datasets,ownGroupMedia}')::text~'(storage_path|group-photo-v5|group-voice-v5|sanitized_sha256)'
 OR (d#>'{datasets,aiPinResults}')::text LIKE '%contextHash%'
 OR peer::text LIKE '%LAB ulaz samo za vlasnika%'
 THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_OWNERSHIP_OR_PRIVATE_FIELD';END IF;
 INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) VALUES('data-export-artifacts',c->>'objectPath',c->>'accountId',jsonb_build_object('size',(c->>'byteLength')::bigint,'mimetype','application/json'));
 INSERT INTO lifecycle_observations VALUES('exportOwnedCounts',d->'datasetCounts');
END $snapshot$;
SET LOCAL ROLE service_role;
DO $complete$ DECLARE c jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportClaim');r jsonb;BEGIN
 BEGIN
  PERFORM public.rpc_complete_data_export((c->>'receiptId')::uuid,(c->>'attemptId')::uuid,(c->>'byteLength')::bigint,repeat('0',64));
  RAISE EXCEPTION 'LIFECYCLE_EXPORT_WRONG_HASH_ACCEPTED';
 EXCEPTION WHEN invalid_parameter_value THEN NULL;END;
 r:=public.rpc_complete_data_export((c->>'receiptId')::uuid,(c->>'attemptId')::uuid,(c->>'byteLength')::bigint,c->>'sha256');
 IF r->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_NOT_READY';END IF;
 IF public.rpc_complete_data_export((c->>'receiptId')::uuid,(c->>'attemptId')::uuid,(c->>'byteLength')::bigint,c->>'sha256')->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_COMPLETE_REPLAY';END IF;
END $complete$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb03","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb13"}',true);
SET LOCAL ROLE authenticated;
DO $foreign$ DECLARE c jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportClaim');denied boolean:=false;BEGIN
 BEGIN PERFORM public.rpc_authorize_data_export_download((c->>'receiptId')::uuid,(c->>'attemptId')::uuid);
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'DATA_EXPORT_REQUEST_NOT_FOUND' OR SQLSTATE<>'P0002' THEN RAISE;END IF;denied:=true;END;
 IF NOT denied THEN RAISE EXCEPTION 'LIFECYCLE_FOREIGN_EXPORT_AUTHORIZED';END IF;
END $foreign$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO lifecycle_observations SELECT 'exportGrant',public.rpc_authorize_data_export_download((document->>'receiptId')::uuid,(document->>'attemptId')::uuid) FROM lifecycle_observations WHERE name='exportClaim';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $resolve$ DECLARE g jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportGrant');c jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportClaim');r jsonb;BEGIN
 r:=public.rpc_resolve_data_export_download((g->>'receiptId')::uuid,(g->>'downloadGrantId')::uuid,'00000000-0000-4000-8000-00000000bb02');
 IF r->>'objectPath' IS DISTINCT FROM c->>'objectPath' OR r->>'sha256' IS DISTINCT FROM c->>'sha256' THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_EXACT_DESCRIPTOR';END IF;
END $resolve$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
SET LOCAL ROLE authenticated;
DO $revoke$ DECLARE g jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportGrant');r jsonb;BEGIN
 IF public.rpc_confirm_data_export_download((g->>'receiptId')::uuid,(g->>'downloadGrantId')::uuid) IS DISTINCT FROM true THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_LIVE_GRANT_REJECTED';END IF;
 r:=public.rpc_revoke_data_export_download((g->>'receiptId')::uuid);
 IF public.rpc_confirm_data_export_download((g->>'receiptId')::uuid,(g->>'downloadGrantId')::uuid) IS DISTINCT FROM false THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_REVOKED_GRANT_ACCEPTED';END IF;
 INSERT INTO lifecycle_observations VALUES('exportRevoke',r);
END $revoke$;
RESET ROLE;
-- The revoked export object remains for the actual closure Storage cleanup,
-- which must delete both this artifact and the same owner's group photo.
