BEGIN READ ONLY;
SET LOCAL statement_timeout='10s';
SELECT jsonb_build_object(
 'capturedAt',clock_timestamp(),'projectRef','fvyqqudqvizjrxaflhex',
 'budget',(SELECT to_jsonb(b)||jsonb_build_object('remainingMicrousd',ceiling_microusd-reserved_microusd) FROM private.ai_test_budget_v5 b),
 'reservations',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY created_at),'[]') FROM private.ai_test_reservations_v5 r),
 'usage',(SELECT coalesce(jsonb_agg(to_jsonb(u) ORDER BY recorded_at),'[]') FROM private.ai_test_usage_v5 u),
 'budgetMatchesLedger',(SELECT reserved_microusd=(SELECT coalesce(sum(coalesce(settled_microusd,max_cost_microusd)),0) FROM private.ai_test_reservations_v5) FROM private.ai_test_budget_v5 WHERE singleton),
 'otherAccounts',(SELECT count(*) FROM private.ai_test_reservations_v5 WHERE account_id NOT IN('00000000-0000-4000-8000-00000000fa61','00000000-0000-4000-8000-00000000fa62')),
 'syntheticNeeds',(SELECT count(*) FROM public.needs WHERE requester_account_id IN('00000000-0000-4000-8000-00000000fa61','00000000-0000-4000-8000-00000000fa62')),
 'syntheticPushDevices',(SELECT count(*) FROM public.notification_push_devices WHERE user_id IN('00000000-0000-4000-8000-00000000fa61','00000000-0000-4000-8000-00000000fa62'))
) AS evidence;
COMMIT;
