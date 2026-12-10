CREATE OR REPLACE FUNCTION public.rpc_ai_test_budget_report_service()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_budget private.ai_test_budget_v5;
  v_calls integer; v_with_usage integer; v_prompt bigint; v_output bigint;
  v_measured_calls integer; v_measured_microusd bigint;
  v_estimated_calls integer; v_estimated_microusd bigint;
  v_audio_calls integer; v_audio_microusd bigint; v_audio_bytes bigint;
  v_failed_calls integer; v_unsettled integer;
begin
  select * into v_budget from private.ai_test_budget_v5 where singleton;
  select count(*) into v_calls from private.ai_test_reservations_v5;
  select count(*), coalesce(sum(prompt_tokens),0), coalesce(sum(output_tokens),0)
    into v_with_usage, v_prompt, v_output from private.ai_test_usage_v5;
  select count(*) filter (where settlement_basis='MEASURED'),
         coalesce(sum(settled_microusd) filter (where settlement_basis='MEASURED'),0),
         count(*) filter (where settlement_basis='CONSERVATIVE_ESTIMATE_UNMEASURED'),
         coalesce(sum(settled_microusd) filter (where settlement_basis='CONSERVATIVE_ESTIMATE_UNMEASURED'),0),
         count(*) filter (where settlement_basis='AUDIO_DURATION_AT_PUBLISHED_RATE'),
         coalesce(sum(settled_microusd) filter (where settlement_basis='AUDIO_DURATION_AT_PUBLISHED_RATE'),0),
         coalesce(sum(measured_audio_bytes) filter (where settlement_basis='AUDIO_DURATION_AT_PUBLISHED_RATE'),0),
         count(*) filter (where settlement_basis='FAILED_NO_USAGE'),
         count(*) filter (where settled_microusd is null)
    into v_measured_calls, v_measured_microusd, v_estimated_calls, v_estimated_microusd,
         v_audio_calls, v_audio_microusd, v_audio_bytes, v_failed_calls, v_unsettled
    from private.ai_test_reservations_v5;

  return jsonb_build_object(
    'providerCalls', v_calls,
    'callsWithReportedUsage', v_with_usage,
    'callsWithoutReportedUsage', v_calls - v_with_usage,
    'inputTokens', case when v_with_usage = 0 then null else v_prompt end,
    'outputTokens', case when v_with_usage = 0 then null else v_output end,
    'measuredCalls', v_measured_calls,
    'measuredSpendUsd', case when v_measured_calls = 0 then null else round(v_measured_microusd / 1000000.0, 6) end,
    'audioDurationCalls', v_audio_calls,
    'audioDurationSeconds', case when v_audio_calls = 0 then null else round(v_audio_bytes / 32000.0, 2) end,
    'audioDurationSpendUsd', case when v_audio_calls = 0 then null else round(v_audio_microusd / 1000000.0, 6) end,
    'audioDurationBasis', case when v_audio_calls = 0 then null else
      'AUDIO_DURATION_AT_PUBLISHED_RATE: measured PCM bytes sent to the provider, priced at the published gemini-3.5-transcribe-live rates with output tokens bounded conservatively. Not provider-reported usage.' end,
    'unmeasuredCalls', v_estimated_calls,
    'unmeasuredProvisionUsd', case when v_estimated_calls = 0 then null else round(v_estimated_microusd / 1000000.0, 6) end,
    'unmeasuredBasis', case when v_estimated_calls = 0 then null else
      'CONSERVATIVE_ESTIMATE_UNMEASURED: these calls predate provider usage capture. The figure exists only to settle their reservation and must never be read as measured provider spend.' end,
    'failedNoUsageCalls', v_failed_calls,
    'unsettledReservations', v_unsettled,
    'realSpendUsd', null,
    'realSpendBasis', 'UNKNOWN in total: ' || v_measured_calls || ' MEASURED from provider usage metadata, '
      || v_audio_calls || ' priced from measured audio duration at published rates, '
      || v_estimated_calls || ' UNMEASURED estimates, ' || v_unsettled || ' still unsettled. The provider billing console remains authoritative.',
    'reservationCapEnforced', v_budget.reservation_cap_enforced,
    'internalTestBudgetCapUsd', case when v_budget.reservation_cap_enforced then round(v_budget.ceiling_microusd / 1000000.0, 2) else null end,
    'internalTestBudgetReservedUsd', round(v_budget.reserved_microusd / 1000000.0, 2),
    'remainingAllowedCalls', case when v_budget.reservation_cap_enforced then greatest(0, (v_budget.ceiling_microusd - v_budget.reserved_microusd) / 250000) else null end,
    'capIsACallCounter', v_budget.reservation_cap_enforced,
    'priceValidUntil', v_budget.price_valid_until,
    'authoritative', true);
end
$function$
