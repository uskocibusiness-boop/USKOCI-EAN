-- LAB-only functional reference rows, read-only compared with DEV 11.12.2026.
-- No account, business, secret or paid integration data. R10 policy/certificate
-- rows are deliberately excluded until the final schema is settled.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $pre$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 7
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
    OR EXISTS(SELECT 1 FROM private.work_taxonomy_risk_rules)
    OR EXISTS(SELECT 1 FROM private.location_market_configs)
    OR EXISTS(SELECT 1 FROM private.connection_policy_versions)
    OR EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
  THEN RAISE EXCEPTION 'LAB_REFERENCE_PRECHECK_FAILED'; END IF;
END $pre$;

INSERT INTO private.location_market_configs
  (country_code,product_status,default_currency_code,default_language_tag,default_timezone)
VALUES ('RS','BUILDING','RSD','sr-Latn-RS','Europe/Belgrade');

INSERT INTO private.connection_policy_versions
  (policy_key,version,beneficiary_role,activation_reason,charge_mode,unit_basis,
   platform_cost_rsd,policy_snapshot)
VALUES ('REQUESTER_SELECTION_V1',1,'REQUESTER','SELECTION','PROMOTIONAL_FREE',
  'HEADCOUNT',0,
  '{"schema":"CONNECTION_POLICY_V1","version":1,"policyKey":"REQUESTER_SELECTION_V1","unitBasis":"HEADCOUNT","chargeMode":"PROMOTIONAL_FREE","beneficiaryRole":"REQUESTER","platformCostRsd":0,"activationReason":"SELECTION"}'::jsonb);

INSERT INTO private.work_taxonomy_risk_rules
  (pattern,decision,policy_version,enabled)
VALUES
  ('(oruzj|municij|eksploziv|bomb|droga|narkotik|kokain|heroin|falsifik|hakovanj|prostituc|pornograf)',
   'BLOCKED',1,true),
  ('(elektric|elektroinstal|solarn|gasn|plinsk|dron|baterij|medicin|hirurg|lekov|pesticid|hemij|azbest|visinsk|licenc|vatren|opasn)',
   'REVIEW_REQUIRED',1,true);

DO $post$ BEGIN
  IF (SELECT count(*) FROM private.location_market_configs
      WHERE country_code='RS' AND product_status='BUILDING' AND default_currency_code='RSD') <> 1
    OR (SELECT count(*) FROM private.connection_policy_versions
      WHERE policy_key='REQUESTER_SELECTION_V1' AND version=1
        AND charge_mode='PROMOTIONAL_FREE' AND platform_cost_rsd=0) <> 1
    OR (SELECT count(*) FROM private.work_taxonomy_risk_rules
      WHERE enabled AND decision IN ('BLOCKED','REVIEW_REQUIRED')) <> 2
  THEN RAISE EXCEPTION 'LAB_REFERENCE_POSTCHECK_FAILED'; END IF;
END $post$;
COMMIT;
