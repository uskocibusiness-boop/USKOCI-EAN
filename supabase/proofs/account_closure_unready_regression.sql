-- DEV/disposable only; test rejection, not actual erasure.
DO $test$
DECLARE a uuid:=gen_random_uuid();sid uuid:=gen_random_uuid();r jsonb;req private.account_closure_requests;before_count bigint;
BEGIN
 SELECT count(*) INTO before_count FROM private.closure_executions_v5;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud)
 VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 INSERT INTO auth.sessions(id,user_id) VALUES(sid,a);
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',sid)::text,true);
 r:=public.rpc_prepare_account_closure(a,0,gen_random_uuid());
 SELECT * INTO STRICT req FROM private.account_closure_requests WHERE account_id=a;
 r:=public.rpc_review_account_closure_execution(a);
 IF r->'ready' IS DISTINCT FROM 'false'::jsonb OR r->>'code' IS DISTINCT FROM 'CLOSURE_POLICY_NOT_READY' THEN RAISE EXCEPTION 'EXPECTED_FAIL_CLOSED: %',r->>'code';END IF;
 BEGIN
  PERFORM public.rpc_start_account_closure_execution(a,req.id,req.revision,gen_random_uuid(),repeat('0',64));
  RAISE EXCEPTION 'UNSAFE_START_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '55000' THEN
  IF SQLERRM IS DISTINCT FROM 'CLOSURE_POLICY_NOT_READY' THEN RAISE;END IF;
 END;
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE account_id=a) THEN RAISE EXCEPTION 'UNSAFE_EXECUTION_CREATED';END IF;
 RAISE EXCEPTION 'rollback synthetic fixture' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id=a) OR (SELECT count(*) FROM private.closure_executions_v5) IS DISTINCT FROM before_count THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: actual closure prepare/review/start fail closed, no execution created, rollback' result;