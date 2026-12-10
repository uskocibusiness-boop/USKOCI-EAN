-- WI-24 DEV schedule, applied after the sweeper and its proof. Hourly at minute 17, at most 100 holds per run, as postgres.
-- Idempotent: an existing job with this name is replaced, never duplicated.
select cron.schedule('uskoci_ai_budget_reconcile_dev', '17 * * * *', 'select private.ai_budget_reconcile_stale_v1(100)');
