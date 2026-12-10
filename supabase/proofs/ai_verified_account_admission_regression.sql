-- DEV/disposable database only: all fixture writes are rolled back.
DO $test$
DECLARE
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  op uuid := gen_random_uuid();
  r jsonb;
  before_budget bigint;
  before_count bigint;
BEGIN
  SELECT reserved_microusd INTO STRICT before_budget FROM private.ai_test_budget_v5 WHERE singleton FOR UPDATE;
  SELECT count(*) INTO before_count FROM private.ai_test_reservations_v5;
  BEGIN
    PERFORM set_config('request.jwt.claim.role','service_role',true);
    INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud)
    VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated'),
          (b,b::text||'@example.invalid',NULL,'{}','{}','authenticated','authenticated');
    IF NOT private.ai_account_eligible_v1(a) OR private.ai_account_eligible_v1(b)
      OR private.ai_account_eligible_v1(gen_random_uuid()) OR private.ai_account_eligible_v1(NULL)
      OR EXISTS(SELECT 1 FROM private.ai_test_accounts_v5 WHERE account_id=a)
    THEN RAISE EXCEPTION 'NEW_ACCOUNT_ELIGIBILITY_FAILED'; END IF;
    r:=public.rpc_ai_test_budget_reserve_service(a,op,'LLM',250000);
    IF r->>'code' IS DISTINCT FROM 'AI_TEST_RESERVED' OR r->'admitted' IS DISTINCT FROM 'true'::jsonb
    THEN RAISE EXCEPTION 'LLM_ADMISSION_FAILED: %',r; END IF;
    r:=public.rpc_ai_test_budget_reserve_service(a,op,'LLM',250000);
    IF r->>'code' IS DISTINCT FROM 'AI_TEST_OPERATION_REPLAY' OR r->'admitted' IS DISTINCT FROM 'false'::jsonb
    THEN RAISE EXCEPTION 'REPLAY_FAILED: %',r; END IF;
    r:=public.rpc_ai_test_budget_reserve_service(a,gen_random_uuid(),'STT',200000);
    IF r->>'code' IS DISTINCT FROM 'AI_TEST_RESERVED' THEN RAISE EXCEPTION 'STT_ADMISSION_FAILED: %',r; END IF;
    r:=public.rpc_ai_test_budget_reserve_service(b,gen_random_uuid(),'LLM',250000);
    IF r->>'code' IS DISTINCT FROM 'AI_TEST_ACCOUNT_NOT_ADMITTED' THEN RAISE EXCEPTION 'UNVERIFIED_ADMITTED: %',r; END IF;
    UPDATE auth.users SET banned_until=clock_timestamp()+interval '1 hour' WHERE id=a;
    r:=public.rpc_ai_test_budget_reserve_service(a,gen_random_uuid(),'LLM',250000);
    IF private.ai_account_eligible_v1(a) OR r->>'code' IS DISTINCT FROM 'AI_TEST_ACCOUNT_NOT_ADMITTED' THEN RAISE EXCEPTION 'BANNED_ADMITTED'; END IF;
    UPDATE auth.users SET banned_until=NULL,is_anonymous=true WHERE id=a;
    IF private.ai_account_eligible_v1(a) THEN RAISE EXCEPTION 'ANONYMOUS_ADMITTED'; END IF;
    UPDATE auth.users SET is_anonymous=false,deleted_at=clock_timestamp() WHERE id=a;
    IF private.ai_account_eligible_v1(a) THEN RAISE EXCEPTION 'DELETED_ADMITTED'; END IF;
    UPDATE auth.users SET deleted_at=NULL WHERE id=a;
    INSERT INTO private.ai_test_accounts_v5(account_id,admitted_at,retired_at) VALUES(a,clock_timestamp()-interval '1 minute',clock_timestamp());
    IF NOT private.ai_account_eligible_v1(a) THEN RAISE EXCEPTION 'LEGACY_RETIRED_TEST_DENIED'; END IF;
    INSERT INTO private.account_closure_requests(account_id,state,revision) VALUES(a,'READY',1);
    IF private.ai_account_eligible_v1(a) THEN RAISE EXCEPTION 'CLOSING_ACCOUNT_ADMITTED'; END IF;
    UPDATE auth.users SET email_confirmed_at=clock_timestamp() WHERE id=b;
    IF NOT private.ai_account_eligible_v1(b) THEN RAISE EXCEPTION 'CONFIRMATION_NOT_RECOGNIZED'; END IF;
    PERFORM set_config('request.jwt.claim.role','authenticated',true);
    BEGIN
      PERFORM public.rpc_ai_test_budget_reserve_service(b,gen_random_uuid(),'LLM',250000);
      RAISE EXCEPTION 'UNAUTHORIZED_RPC_ACCEPTED';
    EXCEPTION WHEN raise_exception THEN
      IF SQLERRM IS DISTINCT FROM 'SERVICE_ROLE_REQUIRED' THEN RAISE; END IF;
    END;
    PERFORM set_config('request.jwt.claim.role','service_role',true);
    UPDATE private.ai_test_budget_v5 SET reserved_microusd=ceiling_microusd WHERE singleton;
    r:=public.rpc_ai_test_budget_reserve_service(b,gen_random_uuid(),'LLM',250000);
    IF r->>'code' IS DISTINCT FROM 'AI_TEST_BUDGET_EXHAUSTED' THEN RAISE EXCEPTION 'CAP_NOT_ENFORCED: %',r; END IF;
    RAISE EXCEPTION 'rollback synthetic fixtures' USING ERRCODE='P9999';
  EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
  END;
  IF EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b))
    OR (SELECT reserved_microusd FROM private.ai_test_budget_v5 WHERE singleton) IS DISTINCT FROM before_budget
    OR (SELECT count(*) FROM private.ai_test_reservations_v5) IS DISTINCT FROM before_count
  THEN RAISE EXCEPTION 'FIXTURE_ROLLBACK_FAILED'; END IF;
END;
$test$;
SELECT 'PASS: verified new LLM/STT, replay, unverified, banned, anonymous, deleted, retired legacy, closure, role, cap, rollback' AS result;
