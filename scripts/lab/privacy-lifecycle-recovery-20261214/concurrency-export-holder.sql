-- Same owned fd02 receipt supplied to the real HTTP prepare worker.
-- This existing table lock delays Storage metadata INSERT only. A different
-- backend must actually wait on it after the worker claims this receipt.
-- Canonical revoke then commits before that delayed producer may proceed.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='15s';
LOCK TABLE storage.objects IN SHARE MODE;
DO $probe$
DECLARE receipt uuid:='__RECEIPT_UUID__'; account uuid:='00000000-0000-4000-8000-00000000fd02';
 waiter integer; artifact uuid; n integer; t timestamptz:=clock_timestamp();
BEGIN
 IF NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR private.closure_source_digest_v5()<>'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 OR NOT EXISTS(SELECT 1 FROM public.data_export_requests WHERE id=receipt AND account_id=account AND status='REQUESTED')
 THEN RAISE EXCEPTION 'PRIVACY_EXPORT_RACE_NOT_READY';END IF;
 FOR n IN 1..40 LOOP
  SELECT x.id INTO artifact FROM private.data_export_artifacts x WHERE x.receipt_id=receipt AND x.account_id=account AND x.worker_claim_id IS NOT NULL;
  SELECT min(pid) INTO waiter FROM pg_locks WHERE relation='storage.objects'::regclass AND NOT granted AND mode='RowExclusiveLock' AND pid<>pg_backend_pid();
  EXIT WHEN artifact IS NOT NULL AND waiter IS NOT NULL;
  PERFORM pg_sleep(0.2);
 END LOOP;
 IF artifact IS NULL OR waiter IS NULL THEN RAISE EXCEPTION 'PRIVACY_EXPORT_RACE_NO_CONCURRENT_STORAGE_WRITER';END IF;
 PERFORM private.revoke_data_export_receipt(receipt,account);
 -- Only this synthetic producer clock is historical; normal cleanup still
 -- performs the real Storage DELETE and positive absence after this commits.
 UPDATE private.data_export_artifacts SET lease_until=clock_timestamp()-interval '1 second',cleanup_not_before=clock_timestamp()-interval '1 second' WHERE id=artifact AND receipt_id=receipt AND account_id=account;
 IF NOT EXISTS(SELECT 1 FROM pg_locks WHERE pid=waiter AND relation='storage.objects'::regclass AND NOT granted AND mode='RowExclusiveLock')
 THEN RAISE EXCEPTION 'PRIVACY_EXPORT_RACE_WRITER_ENDED_EARLY';END IF;
 PERFORM set_config('uskoci.privacy_export_race_proof',jsonb_build_object('kind','ACTUAL_STORAGE_WRITER_BLOCKED_BEFORE_CANONICAL_REVOKE',
 'holderPid',pg_backend_pid(),'storageWriterPid',waiter,'receiptId',receipt,'artifactGeneration',artifact,'elapsedMs',extract(epoch FROM clock_timestamp()-t)*1000,
 'clockFixture','only owned producer lease/cleanup clock aged','canonicalRevokeCommittedBeforeStorageWrite',true)::text,true);
END $probe$;
SELECT current_setting('uskoci.privacy_export_race_proof')::jsonb AS evidence;
COMMIT;
