-- DEV only. One proven unused, expired prepared NEED reservation per execution.
-- Never release an orphan, STT, or a provider-dispatched operation.
DO $reconcile$
DECLARE candidate record; n private.ai_need_turn_commands; result jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.role','service_role',true);
  SELECT r.id,r.operation_id,r.account_id,t.conversation_id INTO candidate
  FROM private.ai_test_reservations_v5 r
  JOIN private.ai_need_turn_commands t ON t.account_id=r.account_id
    AND t.client_request_id=r.operation_id AND t.prepared_reservation_id=r.id
  WHERE r.kind='LLM' AND r.settled_at IS NULL AND t.state='FAILED'
    AND t.provider_dispatched IS FALSE AND t.prepared_at IS NOT NULL
    AND t.lease_expires_at<clock_timestamp()-interval '1 day'
    AND NOT EXISTS(SELECT 1 FROM private.ai_test_usage_v5 u WHERE u.operation_id=r.operation_id)
    AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns w WHERE w.client_request_id=r.operation_id)
  ORDER BY r.created_at LIMIT 1;
  IF NOT FOUND THEN RAISE NOTICE 'No proven unused reservation'; RETURN; END IF;
  PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id));
  PERFORM pg_advisory_xact_lock(hashtextextended('r06-prepared-operation:'||candidate.operation_id::text,0));
  PERFORM pg_advisory_xact_lock(hashtextextended('w03-account:'||candidate.account_id::text,0));
  PERFORM 1 FROM public.ai_conversations WHERE id=candidate.conversation_id AND account_id=candidate.account_id FOR UPDATE;
  IF NOT FOUND THEN RETURN; END IF;
  SELECT * INTO n FROM private.ai_need_turn_commands WHERE account_id=candidate.account_id AND client_request_id=candidate.operation_id FOR UPDATE;
  IF NOT FOUND OR n.state IS DISTINCT FROM 'FAILED' OR n.provider_dispatched IS DISTINCT FROM false
    OR n.prepared_reservation_id IS DISTINCT FROM candidate.id OR n.prepared_at IS NULL
    OR n.lease_expires_at IS NULL OR n.lease_expires_at>=clock_timestamp()-interval '1 day'
    OR EXISTS(SELECT 1 FROM private.worker_ai_turns w WHERE w.client_request_id=candidate.operation_id)
  THEN RETURN; END IF;
  result:=public.rpc_ai_test_release_unused_reservation_service(candidate.operation_id);
  IF result->>'code' NOT IN ('AI_RELEASE_DONE','AI_RELEASE_ALREADY_SETTLED','AI_RELEASE_REFUSED_USAGE_EXISTS')
  THEN RAISE EXCEPTION 'Unexpected release result'; END IF;
END;
$reconcile$;
SELECT reserved_microusd,ceiling_microusd FROM private.ai_test_budget_v5 WHERE singleton;