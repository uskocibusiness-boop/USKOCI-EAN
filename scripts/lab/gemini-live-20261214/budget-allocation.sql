-- Owner approval, 2026-12-14: "Odobravam do 5 USD za LAB Gemini testove".
-- One global LAB ceiling, including the owner's following LAB phone tests.
-- No DEV operation, transfer, reset, price change, DDL or provider secret change.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
LOCK TABLE private.ai_test_budget_v5,private.ai_test_reservations_v5,private.ai_test_usage_v5 IN SHARE ROW EXCLUSIVE MODE;
DO $approved_lab_budget$
BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT system_identifier::text FROM pg_control_system())<>'7703760980994770283'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
   AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'GEMINI_LAB_TARGET_REFUSED'; END IF;
 IF EXISTS(SELECT 1 FROM private.ai_test_budget_v5) OR EXISTS(SELECT 1 FROM private.ai_test_reservations_v5)
  OR EXISTS(SELECT 1 FROM private.ai_test_usage_v5)
 THEN RAISE EXCEPTION 'GEMINI_LAB_BUDGET_NOT_EMPTY'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_ai_test_budget_reserve_service(uuid,uuid,text,bigint)'::regprocedure)<>'f0717025d3d0ce880702d6a3b33ee92e'
  OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.ai_account_eligible_v1(uuid)'::regprocedure)<>'6c58c3b4ed19b9be6a413163ccc80e31'
 THEN RAISE EXCEPTION 'GEMINI_LAB_ADMISSION_CHANGED'; END IF;
 INSERT INTO private.ai_test_budget_v5(singleton,enabled,ceiling_microusd,reserved_microusd,price_valid_until,reservation_cap_enforced)
 VALUES(true,true,5000000,0,'2027-01-01T00:00:00Z',true);
END $approved_lab_budget$;
SELECT clock_timestamp() AS captured_at,to_jsonb(b) AS budget FROM private.ai_test_budget_v5 b;
COMMIT;
