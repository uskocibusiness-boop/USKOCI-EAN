-- WI-24 candidate: close only stale unknown-cost holds as conservative estimates.
-- This never refunds an operation merely because no usage receipt was recorded.
-- The existing measured-usage RPC can later replace this estimate exactly.
CREATE OR REPLACE FUNCTION private.ai_budget_reconcile_stale_v1(p_limit integer DEFAULT 50)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  candidate record;
  reservation private.ai_test_reservations_v5%rowtype;
  processed integer := 0;
  estimated_microusd bigint := 0;
BEGIN
  IF p_limit IS NULL OR p_limit < 1 OR p_limit > 100 THEN
    RAISE EXCEPTION 'AI_BUDGET_SWEEP_LIMIT_INVALID' USING ERRCODE = '22023';
  END IF;

  FOR candidate IN
    SELECT stale.operation_id
      FROM private.ai_test_reservations_v5 AS stale
     WHERE stale.settled_microusd IS NULL
       AND stale.created_at < statement_timestamp() - interval '24 hours'
       AND NOT EXISTS (SELECT 1 FROM private.ai_test_usage_v5 AS usage
                        WHERE usage.operation_id = stale.operation_id)
     ORDER BY stale.created_at, stale.operation_id
     LIMIT p_limit
  LOOP
    -- Same lock order as the existing reserve/record/release RPCs.
    PERFORM 1 FROM private.ai_test_budget_v5 WHERE singleton FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'AI_TEST_BUDGET_NOT_READY' USING ERRCODE = '55000';
    END IF;
    SELECT * INTO reservation
      FROM private.ai_test_reservations_v5
     WHERE operation_id = candidate.operation_id
     FOR UPDATE;
    IF NOT FOUND OR reservation.settled_microusd IS NOT NULL THEN
      CONTINUE;
    END IF;
    -- A usage row belongs to the measured path; never overwrite it.
    IF EXISTS (SELECT 1 FROM private.ai_test_usage_v5
                WHERE operation_id = candidate.operation_id) THEN
      CONTINUE;
    END IF;
    UPDATE private.ai_test_reservations_v5
       SET settled_microusd = reservation.max_cost_microusd,
           settlement_basis = 'CONSERVATIVE_ESTIMATE_UNMEASURED',
           settled_at = statement_timestamp()
     WHERE operation_id = candidate.operation_id
       AND settled_microusd IS NULL;
    IF FOUND THEN
      processed := processed + 1;
      estimated_microusd := estimated_microusd + reservation.max_cost_microusd;
    END IF;
  END LOOP;

  RETURN jsonb_build_object('estimatedCount', processed,
                            'estimatedMicrousd', estimated_microusd,
                            'releasedMicrousd', 0);
END
$function$;

REVOKE ALL ON FUNCTION private.ai_budget_reconcile_stale_v1(integer)
  FROM PUBLIC, anon, authenticated, service_role;
