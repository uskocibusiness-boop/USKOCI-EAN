CREATE OR REPLACE FUNCTION public.rpc_ai_test_release_unused_reservation_service(p_operation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_reservation private.ai_test_reservations_v5;
  v_rows integer;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED'; end if;
  if p_operation_id is null then raise exception 'AI_RELEASE_INPUT_INVALID' using errcode = '22023'; end if;


  -- Serialize every settlement with reservation admission before reading its
  -- current basis. A concurrent release/estimate cannot race measured usage.
  perform 1 from private.ai_test_budget_v5 where singleton for update;
  if not found then raise exception 'AI_TEST_BUDGET_NOT_READY' using errcode = '55000'; end if;

  select * into v_reservation from private.ai_test_reservations_v5 where operation_id = p_operation_id for update;
  if not found then raise exception 'AI_RELEASE_NO_RESERVATION' using errcode = '42501'; end if;

  -- A failed operation that nevertheless produced usage is a real call. It settles through
  -- the measured path and must never be recorded as FAILED_NO_USAGE.
  if exists (select 1 from private.ai_test_usage_v5 where operation_id = p_operation_id) then
    return jsonb_build_object('operationId', p_operation_id, 'released', false,
      'code', 'AI_RELEASE_REFUSED_USAGE_EXISTS', 'releasedMicrousd', 0,
      'settlementBasis', v_reservation.settlement_basis, 'settledMicrousd', v_reservation.settled_microusd);
  end if;

  if v_reservation.settled_microusd is not null then
    return jsonb_build_object('operationId', p_operation_id, 'released', false,
      'code', 'AI_RELEASE_ALREADY_SETTLED', 'releasedMicrousd', 0,
      'settlementBasis', v_reservation.settlement_basis, 'settledMicrousd', v_reservation.settled_microusd);
  end if;

  update private.ai_test_reservations_v5
     set settled_microusd = 0, settlement_basis = 'FAILED_NO_USAGE', settled_at = statement_timestamp()
   where operation_id = p_operation_id and settled_microusd is null;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('operationId', p_operation_id, 'released', false,
      'code', 'AI_RELEASE_ALREADY_SETTLED', 'releasedMicrousd', 0);
  end if;

  update private.ai_test_budget_v5
     set reserved_microusd = reserved_microusd - v_reservation.max_cost_microusd where singleton;

  return jsonb_build_object('operationId', p_operation_id, 'released', true,
    'code', 'AI_RELEASE_DONE', 'releasedMicrousd', v_reservation.max_cost_microusd,
    'settlementBasis', 'FAILED_NO_USAGE', 'settledMicrousd', 0);
end
$function$
