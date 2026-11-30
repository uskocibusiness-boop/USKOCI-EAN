-- Rollback-only synthetic evidence test. Does not admit a closure policy,
-- invoke Auth/Storage, or represent actual account erasure.
DO $test$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); r uuid:=gen_random_uuid();
 g uuid:=gen_random_uuid(); k uuid:=gen_random_uuid(); token uuid:=gen_random_uuid();
 factor uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); v jsonb; d text;
 sig regprocedure:='public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)'::regprocedure;
 original_md5 text;
 anchor text:='or exists(select 1 from auth.sessions where user_id=p_account_id)) then raise exception ''CLOSURE_AUTH_NOT_CLOSED''';
 replacement text:='or exists(select 1 from auth.sessions where user_id=p_account_id) or exists(select 1 from auth.mfa_factors where user_id=p_account_id) or exists(select 1 from auth.refresh_tokens where user_id=p_account_id::text and revoked is distinct from true)) then raise exception ''CLOSURE_AUTH_NOT_CLOSED''';
BEGIN
 IF private.closure_erasure_binding_v5() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'GATE_OPEN'; END IF;
 d:=pg_get_functiondef(sig); original_md5:=md5(d);
 IF original_md5<>'84c0f8d0a0bbed0a18bbf1edc3f0a611' OR strpos(d,anchor)=0 THEN RAISE EXCEPTION 'SOURCE_DRIFT'; END IF;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud)
 VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated'),
 (b,b::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 INSERT INTO private.account_closure_requests(account_id,id,state,revision) VALUES(a,r,'EXECUTING',1);
 INSERT INTO private.closure_executions_v5(account_id,request_id,generation,policy_sha256,binding)
 VALUES(a,r,g,repeat('1',64),'{"adapterVersion":"OWNER_AF_D22_EVENT_ERASURE_V1","provenance":"OWNER_AF_D22","trigger":"CLOSURE_REQUESTED"}');
 INSERT INTO private.closure_actions_v5(id,generation,account_id,kind,attempt_id,state,dispatched_at)
 VALUES(k,g,a,'AUTH_IDENTITY_ERASE',token,'DISPATCHED',clock_timestamp());
 PERFORM set_config('request.jwt.claim.role','service_role',true);
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 BEGIN
  PERFORM public.rpc_complete_account_closure_action_service(a,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
  RAISE EXCEPTION 'LIVE_AUTH_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE; END IF; END;
 UPDATE auth.users SET deleted_at=clock_timestamp(),encrypted_password=NULL,raw_user_meta_data='{}',raw_app_meta_data='{}' WHERE id=a;
 INSERT INTO auth.mfa_factors(id,user_id,factor_type,status,created_at,updated_at)
 VALUES(factor,a,'totp','verified',clock_timestamp(),clock_timestamp());
 -- Current implementation accepts this incomplete synthetic postimage.
 BEGIN
  v:=public.rpc_complete_account_closure_action_service(a,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
  IF v->>'state'<>'VERIFIED' THEN RAISE EXCEPTION 'BASELINE_GAP_NOT_REPRODUCED'; END IF;
  RAISE EXCEPTION 'restore baseline receipt' USING ERRCODE='P9998';
 EXCEPTION WHEN SQLSTATE 'P9998' THEN NULL; END;
 -- Qualify proposed narrow change inside the same rollback-only subtransaction.
 EXECUTE replace(d,anchor,replacement);
 BEGIN
  PERFORM public.rpc_complete_account_closure_action_service(a,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
  RAISE EXCEPTION 'MFA_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE; END IF; END;
 DELETE FROM auth.mfa_factors WHERE id=factor AND user_id=a;
 INSERT INTO auth.refresh_tokens(user_id,token,revoked) VALUES(a::text,gen_random_uuid()::text,false);
 BEGIN
  PERFORM public.rpc_complete_account_closure_action_service(a,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
  RAISE EXCEPTION 'REFRESH_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE; END IF; END;
 UPDATE auth.refresh_tokens SET revoked=true WHERE user_id=a::text;
 INSERT INTO auth.sessions(id,user_id) VALUES(sid,a);
 BEGIN
  PERFORM public.rpc_complete_account_closure_action_service(a,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
  RAISE EXCEPTION 'SESSION_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE; END IF; END;
 DELETE FROM auth.sessions WHERE id=sid AND user_id=a;
 BEGIN
  PERFORM public.rpc_complete_account_closure_action_service(b,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
  RAISE EXCEPTION 'CROSS_OWNER_ACCEPTED';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL; END;
 BEGIN
  PERFORM public.rpc_complete_account_closure_action_service(a,g,k,gen_random_uuid(),'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
  RAISE EXCEPTION 'STALE_ATTEMPT_ACCEPTED';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL; END;
 v:=public.rpc_complete_account_closure_action_service(a,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
 IF v->>'state'<>'VERIFIED' OR public.rpc_complete_account_closure_action_service(a,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED') IS DISTINCT FROM v THEN RAISE EXCEPTION 'CLEAN_REPLAY_FAILED'; END IF;
 RAISE EXCEPTION 'rollback fixture and temporary candidate' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF md5(pg_get_functiondef(sig))<>original_md5 OR EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE generation=g)
 OR private.closure_erasure_binding_v5() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'ROLLBACK_FAILED'; END IF;
END $test$;
SELECT 'PASS: reproduced incomplete Auth confirmation, qualified MFA/refresh guard, session/owner/attempt/replay and rollback' AS result;
