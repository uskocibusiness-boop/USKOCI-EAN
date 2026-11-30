-- Rollback-only synthetic evidence test. Does not admit a closure policy,
-- invoke Auth/Storage, or represent actual account erasure.
DO $test$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); r uuid:=gen_random_uuid();
 g uuid:=gen_random_uuid(); k uuid:=gen_random_uuid(); token uuid:=gen_random_uuid();
 factor uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); ident uuid:=gen_random_uuid(); one uuid:=gen_random_uuid(); web uuid:=gen_random_uuid(); v jsonb; d text;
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
 EXECUTE replace(d,$old$not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null and coalesce(encrypted_password,'')='' and coalesce(raw_user_meta_data,'{}')='{}' and coalesce(raw_app_meta_data,'{}')='{}') or exists(select 1 from auth.sessions where user_id=p_account_id)$old$,$new$not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null and coalesce(encrypted_password,'')='' and coalesce(raw_user_meta_data,'{}')='{}' and coalesce(raw_app_meta_data,'{}')='{}' and coalesce(confirmation_token,'')='' and coalesce(recovery_token,'')='' and coalesce(email_change_token_current,'')='' and coalesce(email_change_token_new,'')='' and coalesce(phone_change_token,'')='')
 or exists(select 1 from auth.sessions where user_id=p_account_id)
 or exists(select 1 from auth.mfa_factors where user_id=p_account_id)
 or exists(select 1 from auth.refresh_tokens where user_id=p_account_id::text and revoked is distinct from true)
 or exists(select 1 from auth.one_time_tokens where user_id=p_account_id)
 or exists(select 1 from auth.webauthn_credentials where user_id=p_account_id)
 or exists(select 1 from auth.identities where user_id=p_account_id and identity_data is distinct from '{}'::jsonb)$new$);
 EXECUTE replace(pg_get_functiondef('public.rpc_finalize_account_closure_service(uuid,uuid)'::regprocedure),$anchor$if e.state='CLOSED' then return e.receipt;end if;$anchor$,$final$if e.state='CLOSED' then return e.receipt;end if;
 if (not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null and coalesce(encrypted_password,'')='' and coalesce(raw_user_meta_data,'{}')='{}' and coalesce(raw_app_meta_data,'{}')='{}' and coalesce(confirmation_token,'')='' and coalesce(recovery_token,'')='' and coalesce(email_change_token_current,'')='' and coalesce(email_change_token_new,'')='' and coalesce(phone_change_token,'')='')
 or exists(select 1 from auth.sessions where user_id=p_account_id)
 or exists(select 1 from auth.mfa_factors where user_id=p_account_id)
 or exists(select 1 from auth.refresh_tokens where user_id=p_account_id::text and revoked is distinct from true)
 or exists(select 1 from auth.one_time_tokens where user_id=p_account_id)
 or exists(select 1 from auth.webauthn_credentials where user_id=p_account_id)
 or exists(select 1 from auth.identities where user_id=p_account_id and identity_data is distinct from '{}'::jsonb)) then raise exception 'CLOSURE_AUTH_NOT_CLOSED' using errcode='55000';end if;$final$);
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
 INSERT INTO auth.identities(id,user_id,provider_id,provider,identity_data) VALUES(ident,a,ident::text,'google','{"sub":"fixture-only"}');
 BEGIN
  PERFORM public.rpc_complete_account_closure_action_service(a,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
  RAISE EXCEPTION 'IDENTITY_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE; END IF; END;
 UPDATE auth.identities SET identity_data='{}' WHERE id=ident AND user_id=a;
 INSERT INTO auth.one_time_tokens(id,user_id,token_type,token_hash,relates_to) VALUES(one,a,'recovery_token','fixture-hash','fixture');
 BEGIN
  PERFORM public.rpc_complete_account_closure_action_service(a,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
  RAISE EXCEPTION 'ONE_TIME_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE; END IF; END;
 DELETE FROM auth.one_time_tokens WHERE id=one AND user_id=a;
 INSERT INTO auth.webauthn_credentials(id,user_id,credential_id,public_key) VALUES(web,a,uuid_send(web),uuid_send(web));
 BEGIN
  PERFORM public.rpc_complete_account_closure_action_service(a,g,k,token,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
  RAISE EXCEPTION 'WEBAUTHN_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE; END IF; END;
 DELETE FROM auth.webauthn_credentials WHERE id=web AND user_id=a;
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
 -- A newly appearing factor after a verified receipt must stop finalization.
 INSERT INTO auth.mfa_factors(id,user_id,factor_type,status,created_at,updated_at)
 VALUES(factor,a,'totp','verified',clock_timestamp(),clock_timestamp());
 BEGIN
  PERFORM public.rpc_finalize_account_closure_service(a,g);
  RAISE EXCEPTION 'FINALIZE_WITH_MFA';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE; END IF; END;
 DELETE FROM auth.mfa_factors WHERE id=factor AND user_id=a;
 BEGIN
  PERFORM public.rpc_finalize_account_closure_service(a,g);
  RAISE EXCEPTION 'FINALIZE_GATE_BYPASS';
 EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM='CLOSURE_AUTH_NOT_CLOSED' THEN RAISE; END IF; END;
 RAISE EXCEPTION 'rollback fixture and temporary candidate' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF md5(pg_get_functiondef('public.rpc_finalize_account_closure_service(uuid,uuid)'::regprocedure))<>'77182881349acebea00f1d0f66f19b5a' OR md5(pg_get_functiondef(sig))<>original_md5 OR EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE generation=g)
 OR private.closure_erasure_binding_v5() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'ROLLBACK_FAILED'; END IF;
END $test$;
SELECT 'PASS: combined Auth evidence, provider metadata, one-time token, WebAuthn, finalization recheck, policy gate and rollback' AS result;
