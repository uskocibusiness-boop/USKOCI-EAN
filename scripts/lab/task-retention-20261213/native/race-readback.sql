BEGIN;
SET LOCAL search_path=pg_catalog;
DO $readback$ DECLARE j private.retention_jobs;BEGIN
 SELECT * INTO STRICT j FROM private.retention_jobs WHERE need_id='00000000-0000-4000-8000-00000000d150';
 IF j.status<>'BLOCKED' OR j.last_code<>'HELD' OR j.attempt_number<>1 OR j.result->>'code'<>'HELD'
 OR j.execution_backend_pid IS NOT NULL OR j.execution_transaction_id IS NOT NULL
 OR (SELECT count(*) FROM private.marketplace_audit_log WHERE entity_id=j.id AND event_type='RETENTION_DELETE_DEFERRED')<>1
 OR NOT EXISTS(SELECT 1 FROM public.opportunity_deliveries WHERE need_id=j.need_id AND worker_account_id='00000000-0000-4000-8000-00000000d102')
 OR NOT EXISTS(SELECT 1 FROM public.need_sensitive WHERE need_id=j.need_id)
 OR NOT EXISTS(SELECT 1 FROM private.need_publication_decisions WHERE need_id=j.need_id)
 OR NOT EXISTS(SELECT 1 FROM public.needs WHERE id=j.need_id)
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'O10_NATIVE_DVA_EXECUTE_POKUSAJA_NEUSAGLASENA';END IF;
 UPDATE private.retention_policy_sets SET retention_execution=NULL WHERE id='00000000-0000-4000-8000-00000000d181';
 IF private.retention_execution_binding() IS NOT NULL THEN RAISE EXCEPTION 'O10_NATIVE_SINTETICKA_POLITIKA_NIJE_ODVOJENA';END IF;
END $readback$;
SELECT jsonb_build_object('status','O10_NATIVE_DVE_SESIJE_PASS','actualRpcAttempts',2,'deferredAuditRows',1,
 'recipientRowsPreserved',true,'readiness',private.retention_ai_source_ready(),'temporaryPolicyDisconnected',true,
 'syntheticRowsRetainedUntilOwnedStackCleanup',true,'hostedApplied',false);
COMMIT;
