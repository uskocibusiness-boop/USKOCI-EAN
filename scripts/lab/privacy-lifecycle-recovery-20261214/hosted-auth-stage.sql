-- Owned synthetic fd01 only. Render its actual password-created session UUID.
-- The real application commands create the execution and redact ordinary rows.
-- Auth admission commits, but this fixture deliberately never sends DELETE.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $stage$
DECLARE account uuid:='00000000-0000-4000-8000-00000000fd01'; review jsonb; started jsonb; action jsonb; result jsonb; step integer; steps_completed integer:=0;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR private.closure_source_digest_v5()<>'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 OR NOT EXISTS(SELECT 1 FROM auth.users WHERE id=account AND deleted_at IS NULL)
 OR NOT EXISTS(SELECT 1 FROM auth.sessions WHERE id='__SESSION_UUID__'::uuid AND user_id=account)
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE account_id=account)
 THEN RAISE EXCEPTION 'PRIVACY_AUTH_STAGE_NOT_READY';END IF;
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',account,'role','authenticated','session_id','__SESSION_UUID__')::text,true);
 PERFORM public.rpc_prepare_account_closure(account,0,gen_random_uuid());
 review:=public.rpc_review_account_closure_execution(account);
 IF review->'ready' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'PRIVACY_AUTH_STAGE_REVIEW_NOT_READY';END IF;
 started:=public.rpc_start_account_closure_execution(account,(review->>'requestId')::uuid,(review->>'revision')::integer,gen_random_uuid(),review->>'policySha256');
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 action:=public.rpc_claim_account_closure_action_service(account,(started->>'generation')::uuid);
 IF action->>'kind' IS DISTINCT FROM 'RELATIONAL_REDACT' THEN RAISE EXCEPTION 'PRIVACY_AUTH_STAGE_RELATIONAL_EXPECTED';END IF;
 PERFORM public.rpc_dispatch_account_closure_action_service(account,(started->>'generation')::uuid,(action->>'actionId')::uuid,(action->>'attemptId')::uuid);
 FOR step IN 1..160 LOOP
  result:=public.rpc_redact_account_closure_step_service(account,(started->>'generation')::uuid,(action->>'actionId')::uuid,(action->>'attemptId')::uuid);
  steps_completed:=step;
  EXIT WHEN result->>'state'='VERIFIED';
 END LOOP;
 IF result->>'state' IS DISTINCT FROM 'VERIFIED' THEN RAISE EXCEPTION 'PRIVACY_AUTH_STAGE_RELATIONAL_INCOMPLETE';END IF;
 action:=public.rpc_claim_account_closure_action_service(account,(started->>'generation')::uuid);
 IF action->>'kind' IS DISTINCT FROM 'AUTH_IDENTITY_ERASE' OR action->>'state' IS DISTINCT FROM 'PENDING' THEN RAISE EXCEPTION 'PRIVACY_AUTH_STAGE_AUTH_EXPECTED';END IF;
 PERFORM public.rpc_dispatch_account_closure_action_service(account,(started->>'generation')::uuid,(action->>'actionId')::uuid,(action->>'attemptId')::uuid);
 result:=public.rpc_claim_account_closure_action_service(account,(started->>'generation')::uuid);
 IF result->>'state' IS DISTINCT FROM 'DISPATCHED' OR result->>'attemptId' IS DISTINCT FROM action->>'attemptId'
 THEN RAISE EXCEPTION 'PRIVACY_AUTH_STAGE_FRESH_LEASE_CHANGED';END IF;
 PERFORM set_config('uskoci.privacy_auth_context',(result||jsonb_build_object('relationalSteps',steps_completed,'liveAuthSubject',true,'deleteIntentionallyNotSent',true))::text,true);
END $stage$;
SELECT current_setting('uskoci.privacy_auth_context')::jsonb AS context;
COMMIT;
