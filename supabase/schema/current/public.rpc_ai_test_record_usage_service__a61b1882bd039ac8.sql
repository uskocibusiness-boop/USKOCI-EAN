CREATE OR REPLACE FUNCTION public.rpc_ai_test_record_usage_service(p_operation_id uuid, p_model text, p_prompt_tokens integer, p_output_tokens integer, p_total_tokens integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_reservation private.ai_test_reservations_v5;
  v_existing private.ai_test_usage_v5;
  v_cost bigint;
  v_previous bigint;
  v_released bigint;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED'; end if;
  if p_operation_id is null or p_model is null
     or p_prompt_tokens is null or p_output_tokens is null or p_total_tokens is null
     or p_prompt_tokens < 0 or p_output_tokens < 0 or p_total_tokens < 0 then
    raise exception 'AI_USAGE_INPUT_INVALID' using errcode = '22023';
  end if;

  -- Serialize every settlement with reservation admission before reading its
  -- current basis. A concurrent release/estimate cannot race measured usage.
  perform 1 from private.ai_test_budget_v5 where singleton for update;
  if not found then raise exception 'AI_TEST_BUDGET_NOT_READY' using errcode = '55000'; end if;

  select * into v_reservation from private.ai_test_reservations_v5
    where operation_id = p_operation_id for update;
  if not found then raise exception 'AI_USAGE_NO_RESERVATION' using errcode = '42501'; end if;

  select * into v_existing from private.ai_test_usage_v5 where operation_id = p_operation_id;
  if found then
    if v_existing.prompt_tokens = p_prompt_tokens and v_existing.output_tokens = p_output_tokens
       and v_existing.total_tokens = p_total_tokens and v_existing.model = btrim(p_model) then
      return jsonb_build_object('operationId', p_operation_id, 'recorded', false,
        'promptTokens', v_existing.prompt_tokens, 'outputTokens', v_existing.output_tokens,
        'totalTokens', v_existing.total_tokens, 'authoritative', true,
        'settledMicrousd', v_reservation.settled_microusd, 'releasedMicrousd', 0);
    end if;
    raise exception 'AI_USAGE_ALREADY_RECORDED' using errcode = '55000';
  end if;

  insert into private.ai_test_usage_v5(operation_id, account_id, model, prompt_tokens, output_tokens, total_tokens)
    values (p_operation_id, v_reservation.account_id, btrim(p_model), p_prompt_tokens, p_output_tokens, p_total_tokens);

  -- This is an internal price calculation from reported usage, not an invoice.
  -- Never truncate a known cost to the earlier estimated maximum. A late usage
  -- receipt replaces an earlier estimate or no-dispatch release exactly once.
  v_cost := private.ai_test_price_microusd(p_prompt_tokens, p_output_tokens);
  v_previous := coalesce(v_reservation.settled_microusd, v_reservation.max_cost_microusd);
  v_released := greatest(0, v_previous - v_cost);
  update private.ai_test_reservations_v5
     set settled_microusd = v_cost, settlement_basis = 'MEASURED', settled_at = statement_timestamp()
   where operation_id = p_operation_id;
  update private.ai_test_budget_v5
     set reserved_microusd = reserved_microusd + v_cost - v_previous where singleton;

  return jsonb_build_object('operationId', p_operation_id, 'recorded', true,
    'promptTokens', p_prompt_tokens, 'outputTokens', p_output_tokens,
    'totalTokens', p_total_tokens, 'authoritative', true,
    'settledMicrousd', v_cost, 'releasedMicrousd', v_released);
end
$function$
