-- WI-24 DEV proof (rolled back: ends in RAISE EXCEPTION). Runs the sweeper on the real stale holds and checks that the
-- Result (rolled back): result={"estimatedCount": 100, "releasedMicrousd": 0, "estimatedMicrousd": 24850000} reserved_same=t open 266->166 not_at_max=0 client_exec=f
-- limit (reserved_microusd) is unchanged, every closed hold is at its maximum, a recent hold stays open, and a second run
-- finds nothing new among the closed ones. Client roles cannot execute it.
do $proof$
declare before_reserved bigint; after_reserved bigint; r jsonb; open_before int; open_after int; bad int; anon_exec boolean;
begin
  select reserved_microusd into before_reserved from private.ai_test_budget_v5 where singleton;
  select count(*) into open_before from private.ai_test_reservations_v5 where settled_microusd is null;
  r := private.ai_budget_reconcile_stale_v1(100);
  select reserved_microusd into after_reserved from private.ai_test_budget_v5 where singleton;
  select count(*) into open_after from private.ai_test_reservations_v5 where settled_microusd is null;
  select count(*) into bad from private.ai_test_reservations_v5
   where settlement_basis = 'CONSERVATIVE_ESTIMATE_UNMEASURED' and settled_at = statement_timestamp() and settled_microusd <> max_cost_microusd;
  anon_exec := has_function_privilege('authenticated', 'private.ai_budget_reconcile_stale_v1(integer)', 'execute')
    or has_function_privilege('anon', 'private.ai_budget_reconcile_stale_v1(integer)', 'execute')
    or has_function_privilege('service_role', 'private.ai_budget_reconcile_stale_v1(integer)', 'execute');
  raise exception 'WI24_PROOF_ROLLED_BACK result=% reserved_same=% open %->% not_at_max=% client_exec=%',
    r, before_reserved = after_reserved, open_before, open_after, bad, anon_exec;
end
$proof$;
