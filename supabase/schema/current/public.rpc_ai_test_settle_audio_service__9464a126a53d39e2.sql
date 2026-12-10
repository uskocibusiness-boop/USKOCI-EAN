CREATE OR REPLACE FUNCTION public.rpc_ai_test_settle_audio_service(p_operation_id uuid, p_audio_bytes bigint, p_transcript_chars integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_reservation private.ai_test_reservations_v5;
  v_cost bigint;
  v_rows integer;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED'; end if;
  if p_operation_id is null or p_audio_bytes is null or p_transcript_chars is null
     or p_audio_bytes <= 0 or p_transcript_chars < 0 then
    raise exception 'AI_AUDIO_SETTLE_INPUT_INVALID' using errcode = '22023';
  end if;


  -- Serialize every settlement with reservation admission before reading its
  -- current basis. A concurrent release/estimate cannot race measured usage.
  perform 1 from private.ai_test_budget_v5 where singleton for update;
  if not found then raise exception 'AI_TEST_BUDGET_NOT_READY' using errcode = '55000'; end if;

  select * into v_reservation from private.ai_test_reservations_v5 where operation_id = p_operation_id for update;
  if not found then raise exception 'AI_AUDIO_SETTLE_NO_RESERVATION' using errcode = '42501'; end if;
  if v_reservation.kind <> 'STT' then
    return jsonb_build_object('operationId', p_operation_id, 'settled', false, 'code', 'AI_AUDIO_SETTLE_NOT_STT', 'releasedMicrousd', 0);
  end if;
  -- Provider-reported usage always wins over a duration-based settlement.
  if exists (select 1 from private.ai_test_usage_v5 where operation_id = p_operation_id) then
    return jsonb_build_object('operationId', p_operation_id, 'settled', false, 'code', 'AI_AUDIO_SETTLE_USAGE_EXISTS', 'releasedMicrousd', 0);
  end if;
  if v_reservation.settled_microusd is not null then
    return jsonb_build_object('operationId', p_operation_id, 'settled', false, 'code', 'AI_AUDIO_SETTLE_ALREADY_SETTLED',
      'releasedMicrousd', 0, 'settlementBasis', v_reservation.settlement_basis, 'settledMicrousd', v_reservation.settled_microusd);
  end if;

  v_cost := private.ai_test_stt_price_microusd(p_audio_bytes, p_transcript_chars);

  update private.ai_test_reservations_v5
     set settled_microusd = v_cost, settlement_basis = 'AUDIO_DURATION_AT_PUBLISHED_RATE', settled_at = statement_timestamp(),
         measured_audio_bytes = p_audio_bytes, measured_transcript_chars = p_transcript_chars
   where operation_id = p_operation_id and settled_microusd is null;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('operationId', p_operation_id, 'settled', false, 'code', 'AI_AUDIO_SETTLE_ALREADY_SETTLED', 'releasedMicrousd', 0);
  end if;

  update private.ai_test_budget_v5
     set reserved_microusd = reserved_microusd + v_cost - v_reservation.max_cost_microusd where singleton;

  return jsonb_build_object('operationId', p_operation_id, 'settled', true, 'code', 'AI_AUDIO_SETTLED',
    'settledMicrousd', v_cost, 'releasedMicrousd', greatest(0, v_reservation.max_cost_microusd - v_cost),
    'audioSeconds', round(p_audio_bytes::numeric / 32000.0, 2), 'settlementBasis', 'AUDIO_DURATION_AT_PUBLISHED_RATE');
end
$function$
