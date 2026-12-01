-- DEV/disposable only; rollback-only cross-domain privacy gates.
DO $test$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); v jsonb;
 jobs bigint; exports bigint; requests bigint; cursors bigint;
BEGIN
 SELECT count(*) INTO jobs FROM private.retention_jobs;
 SELECT count(*) INTO exports FROM public.data_export_requests;
 SELECT count(*) INTO requests FROM private.account_closure_requests;
 SELECT count(*) INTO cursors FROM private.retention_scan_cursors;
 IF private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready() IS DISTINCT FROM false OR private.data_export_policy_binding() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'UNEXPECTED_ADMISSION';END IF;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud)
 VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated'),(b,b::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 INSERT INTO auth.sessions(id,user_id) VALUES(sid,a);
 IF NOT private.push_session_valid(a,sid) OR private.push_session_valid(b,sid) THEN RAISE EXCEPTION 'SESSION_OWNERSHIP';END IF;
 PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',a,'session_id',sid)::text,true);
 BEGIN
  PERFORM public.rpc_claim_retention_job(a);
  RAISE EXCEPTION 'USER_RETENTION_ALLOWED';
 EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 BEGIN
  PERFORM public.rpc_request_data_export('fixture-cross-domain-privacy-1');
  RAISE EXCEPTION 'EXPORT_ALLOWED';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'DATA_EXPORT_POLICY_NOT_READY' THEN RAISE;END IF;END;
 -- Synthetic closure state only: no admission, external deletion, or policy change.
 INSERT INTO private.account_closure_requests(account_id,state,revision) VALUES(a,'EXECUTING',1);
 IF NOT private.closure_account_restricted(a) OR private.closure_account_restricted(b) THEN RAISE EXCEPTION 'RESTRICTION_SCOPE';END IF;
 PERFORM set_config('request.path','/rpc/rpc_request_data_export',true);
 BEGIN
  PERFORM public.rpc_closure_api_guard();
  RAISE EXCEPTION 'CLOSING_EXPORT_ALLOWED';
 EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE;END IF;END;
 PERFORM set_config('request.path','/rpc/rpc_read_account_closure_execution',true);
 PERFORM public.rpc_closure_api_guard();
 BEGIN
  PERFORM private.closure_assert_open(b,a);
  RAISE EXCEPTION 'CLOSING_PEER_ALLOWED';
 EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE;END IF;END;
 PERFORM private.closure_assert_open(b,null);
 DELETE FROM auth.sessions WHERE id=sid AND user_id=a;
 IF private.push_session_valid(a,sid) THEN RAISE EXCEPTION 'STALE_PUSH_SESSION';END IF;
 PERFORM set_config('request.path','/rpc/rpc_request_data_export',true);
 BEGIN
  PERFORM public.rpc_closure_api_guard();
  RAISE EXCEPTION 'STALE_CLOSING_CLAIMS_ALLOWED';
 EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE;END IF;END;
 PERFORM set_config('request.jwt.claim.role','service_role',true);
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 v:=public.rpc_claim_retention_job(a);
 IF v->>'kind' IS DISTINCT FROM 'NOT_READY' OR v->>'code' IS DISTINCT FROM 'POLICY_NOT_READY' THEN RAISE EXCEPTION 'RETENTION_GATE_INVALID';END IF;
 IF (SELECT count(*) FROM private.retention_jobs)<>jobs OR (SELECT count(*) FROM private.retention_scan_cursors)<>cursors OR (SELECT count(*) FROM public.data_export_requests)<>exports THEN RAISE EXCEPTION 'UNSAFE_WRITE';END IF;
 RAISE EXCEPTION 'rollback fixture' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b)) OR (SELECT count(*) FROM private.account_closure_requests)<>requests OR (SELECT count(*) FROM private.retention_jobs)<>jobs OR (SELECT count(*) FROM public.data_export_requests)<>exports THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: session ownership, stale push session, closure fence, peer scope, export and retention rejection, rollback' AS result;
