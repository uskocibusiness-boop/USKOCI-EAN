-- WI-24 rollback: stop the DEV schedule and remove the sweeper only if it is exactly the reviewed body.
-- Rows it already closed stay CONSERVATIVE_ESTIMATE_UNMEASURED at their maximum: that never released the limit, and a late
-- provider usage receipt still replaces the estimate exactly (rpc_ai_test_record_usage_service). Do not "undo" them by hand.
do $rollback$
begin
  if to_regprocedure('private.ai_budget_reconcile_stale_v1(integer)') is null
     or md5(pg_get_functiondef(to_regprocedure('private.ai_budget_reconcile_stale_v1(integer)'))) is distinct from '2e5bddd676aad03a850dcdee81f6bef7' then
    raise exception 'WI24_ROLLBACK_DRIFT';
  end if;
  -- Dynamic so the rollback also runs where pg_cron is absent (local tests).
  if to_regclass('cron.job') is not null then
    execute $q$select cron.unschedule(jobid) from cron.job where jobname = 'uskoci_ai_budget_reconcile_dev'$q$;
  end if;
  drop function private.ai_budget_reconcile_stale_v1(integer);
end
$rollback$;
