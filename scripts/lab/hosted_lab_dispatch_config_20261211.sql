-- LAB-only non-secret technical dispatch configuration from read-only DEV.
-- This does not enable Cron, push transport, billing or any Edge function.
DO $guard$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM uskoci_lab.environment_marker
    WHERE project_ref = 'fvyqqudqvizjrxaflhex'
  ) OR EXISTS (
    SELECT 1 FROM private.marketplace_config
    WHERE key = 'match_v1_dispatch'
  ) THEN
    RAISE EXCEPTION 'LAB_DISPATCH_CONFIG_PREFLIGHT';
  END IF;
END $guard$;

INSERT INTO private.marketplace_config(key, value)
VALUES (
  'match_v1_dispatch',
  '{"owner":"Dopuna 10 2026-12-10: all relevant at once","validMinutes":1440,"tickBudgetSeconds":40,"workerNotifyPerTransaction":1000}'::jsonb
);

DO $post$
BEGIN
  IF (SELECT count(*) FROM private.marketplace_config) <> 1
     OR (SELECT value FROM private.marketplace_config
         WHERE key = 'match_v1_dispatch') IS DISTINCT FROM
        '{"owner":"Dopuna 10 2026-12-10: all relevant at once","validMinutes":1440,"tickBudgetSeconds":40,"workerNotifyPerTransaction":1000}'::jsonb
  THEN
    RAISE EXCEPTION 'LAB_DISPATCH_CONFIG_POSTFLIGHT';
  END IF;
END $post$;
