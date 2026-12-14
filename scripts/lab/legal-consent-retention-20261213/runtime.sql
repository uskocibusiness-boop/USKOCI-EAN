-- R53/O-09/O-10: a precise execution contract, not publication or attestation.
CREATE OR REPLACE FUNCTION private.retention_legal_consent_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb; m jsonb;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 SELECT retention_execution->'legalConsent' INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF m IS DISTINCT FROM '{"schemaVersion":1,"adapterVersion":"R53_LEGAL_CONSENT_CLOSED_V1","dataset":"LEGAL_CONSENT_CLOSED","dataClass":"LEGAL_CONSENT","action":"DELETE","trigger":"CONFIRMED_ACCOUNT_CLOSED","calendarYears":3,"calendarZone":"UTC"}'::jsonb
 OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes WHERE code='LEGAL_CONSENT' AND active AND required)
 OR NOT EXISTS(SELECT 1 FROM private.retention_policy_rules WHERE policy_id=(b->>'policyId')::uuid AND data_class='LEGAL_CONSENT')
 THEN RETURN NULL;END IF;
 RETURN (b-'retentionSeconds')||jsonb_build_object('dataset','LEGAL_CONSENT_CLOSED','calendarYears',3,'calendarZone','UTC');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_legal_consent_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;current_binding jsonb;candidate record;locked record;
 budget integer:=greatest(1,least(coalesce(p_batch,25),25));
 deleted integer:=0;deferred integer:=0;changed integer;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 b:=private.retention_legal_consent_binding();
 IF b IS NULL THEN RETURN jsonb_build_object('state','NOT_READY','code','POLICY_NOT_READY','deletedAcceptances',0);END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN
  RETURN jsonb_build_object('state','NOT_READY','code','SOURCE_NOT_READY','deletedAcceptances',0);
 END IF;
 -- This is a bounded amount of real work, not a permanent row/attempt limit.
 -- A held or busy older account cannot hide unrelated due accounts behind it.
 FOR candidate IN
  SELECT a.id,a.account_id FROM public.account_legal_acceptance_events a
  JOIN private.closure_executions_v5 e ON e.account_id=a.account_id
  WHERE e.state='CLOSED' AND e.closed_at IS NOT NULL
   AND ((e.closed_at AT TIME ZONE 'UTC')+interval '3 years') AT TIME ZONE 'UTC'<=clock_timestamp()
   AND NOT EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.account_id=a.account_id AND h.active AND h.conversation_id IS NULL)
  ORDER BY e.closed_at,a.account_id,a.id
 LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||candidate.account_id::text,0))
  THEN deferred:=deferred+1;CONTINUE;END IF;
  -- Re-read under the same closure/hold fences used by their actual writers.
  -- Only a final receipt created by the canonical closer starts this clock.
  SELECT a.id,a.account_id INTO locked
  FROM public.account_legal_acceptance_events a
  JOIN private.closure_executions_v5 e ON e.account_id=a.account_id
  JOIN private.account_closure_requests r ON r.account_id=e.account_id AND r.id=e.request_id
  WHERE a.id=candidate.id AND a.account_id=candidate.account_id
   AND e.state='CLOSED' AND r.state='CLOSED' AND e.closed_at IS NOT NULL
   AND r.closed_at=e.closed_at AND a.accepted_at<=e.closed_at
   AND e.receipt=r.execution_receipt
   AND e.receipt->>'state'='CLOSED' AND e.receipt->'authoritative'='true'::jsonb
   AND e.receipt->>'accountId'=e.account_id::text AND e.receipt->>'requestId'=e.request_id::text
   AND e.receipt->>'generation'=e.generation::text
   AND CASE WHEN pg_input_is_valid(e.receipt->>'closedAt','timestamp with time zone')
    THEN (e.receipt->>'closedAt')::timestamptz END=e.closed_at
   AND ((e.closed_at AT TIME ZONE 'UTC')+interval '3 years') AT TIME ZONE 'UTC'<=clock_timestamp()
   AND NOT EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.account_id=a.account_id AND h.active AND h.conversation_id IS NULL)
  FOR UPDATE OF a,e,r SKIP LOCKED;
  IF NOT FOUND THEN deferred:=deferred+1;CONTINUE;END IF;
  current_binding:=private.retention_legal_consent_binding();
  IF current_binding IS NULL OR current_binding->>'sha256' IS DISTINCT FROM b->>'sha256'
   OR NOT coalesce(private.retention_ai_source_ready(),false)
  THEN RAISE EXCEPTION 'RETENTION_LEGAL_CONSENT_AUTHORIZATION_CHANGED' USING ERRCODE='55000';END IF;
  DELETE FROM public.account_legal_acceptance_events WHERE id=locked.id AND account_id=locked.account_id;
  GET DIAGNOSTICS changed=ROW_COUNT;
  deleted:=deleted+changed;
  EXIT WHEN deleted>=budget;
 END LOOP;
 IF deleted>0 THEN
  PERFORM private.audit_marketplace(NULL,'RETENTION_LEGAL_CONSENT_DELETED','SYSTEM',NULL,NULL,
   jsonb_build_object('dataset','LEGAL_CONSENT_CLOSED','policyId',b->'policyId','deletedAcceptances',deleted,'calendarYears',3));
 END IF;
 -- The count is the DELETE outcome in this transaction. No durable success is
 -- fabricated after an interruption; rollback restores rows, retry scans again.
 RETURN jsonb_build_object('state',CASE WHEN deleted>0 THEN 'COMPLETED' WHEN deferred>0 THEN 'DEFERRED' ELSE 'NO_DUE_ROWS' END,
  'deletedAcceptances',deleted,'deferred',deferred,'calendarYears',3,'calendarZone','UTC','policyVersion',b->'policyVersion');
END $function$;
