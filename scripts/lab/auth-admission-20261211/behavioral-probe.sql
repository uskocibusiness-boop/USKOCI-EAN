-- Actual Auth trigger/session/Storage policy and admission functions on LAB.
-- The enclosing native rehearsal rolls all fixture data back before exact rollback/replay.
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
 ('00000000-0000-4000-8000-00000000ac01','admitted@lab.uskoci.invalid',now(),
  '{"provider":"email","providers":["email"]}','{"adult_self_attested_v1":true}'),
 ('00000000-0000-4000-8000-00000000ac02','pending@lab.uskoci.invalid',now(),
  '{"provider":"google","providers":["google"]}','{}'),
 ('00000000-0000-4000-8000-00000000ac03','negative@lab.uskoci.invalid',now(),
  '{"provider":"google","providers":["google"]}','{}');
INSERT INTO auth.sessions(id,user_id) VALUES
 ('00000000-0000-4000-8000-00000000ac11','00000000-0000-4000-8000-00000000ac01'),
 ('00000000-0000-4000-8000-00000000ac12','00000000-0000-4000-8000-00000000ac02'),
 ('00000000-0000-4000-8000-00000000ac13','00000000-0000-4000-8000-00000000ac03');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-00000000ac02","session_id":"00000000-0000-4000-8000-00000000ac12"}',true);
SET LOCAL ROLE authenticated;
DO $pending$ DECLARE route text; BEGIN
 IF public.rpc_storage_account_open() THEN RAISE EXCEPTION 'ADMISSION_PENDING_STORAGE_ALLOWED'; END IF;
 FOREACH route IN ARRAY ARRAY['/app_profiles','/rpc/rpc_list_my_conversations_v1',
  '/rpc/rpc_start_account_closure_execution','/rpc/rpc_complete_google_registration_v1/extra',
  '/rpc/rpc_complete_google_registration_v1?ignored=1','/rpc/unknown'] LOOP
  PERFORM set_config('request.path',route,true);
  BEGIN
   PERFORM public.rpc_closure_api_guard();
   RAISE EXCEPTION 'ADMISSION_PENDING_ROUTE_ALLOWED: %',route;
  EXCEPTION WHEN insufficient_privilege THEN
   IF SQLERRM<>'ACCOUNT_ADMISSION_REQUIRED' THEN RAISE; END IF;
  END;
 END LOOP;
 -- Storage has its own RLS invocation and does not run the PostgREST hook.
 BEGIN
  INSERT INTO storage.objects(bucket_id,name,owner_id)
   VALUES('profile-media','00000000-0000-4000-8000-00000000ac02/admission-probe.jpg',
    '00000000-0000-4000-8000-00000000ac02');
  RAISE EXCEPTION 'ADMISSION_PENDING_STORAGE_INSERT_ALLOWED';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.path','/rpc/rpc_complete_google_registration_v1',true);
 PERFORM public.rpc_closure_api_guard();
 BEGIN
  PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ac02',false);
  RAISE EXCEPTION 'ADMISSION_WITHOUT_ADULT_STATEMENT';
 EXCEPTION WHEN check_violation THEN
  IF SQLERRM<>'AGE_18_DECLARATION_REQUIRED' THEN RAISE; END IF;
 END;
 BEGIN
  PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ac01',true);
  RAISE EXCEPTION 'ADMISSION_FOREIGN_IDENTITY';
 EXCEPTION WHEN invalid_authorization_specification THEN
  IF SQLERRM<>'AUTH_CONTEXT_CHANGED' THEN RAISE; END IF;
 END;
END $pending$;
RESET ROLE;

-- The admission exception never bypasses live Auth session validation.
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-00000000ac02","session_id":"00000000-0000-4000-8000-00000000ac11"}',true);
SET LOCAL ROLE authenticated;
DO $foreign_session$ BEGIN
 BEGIN PERFORM public.rpc_closure_api_guard(); RAISE EXCEPTION 'ADMISSION_FOREIGN_SESSION';
 EXCEPTION WHEN invalid_authorization_specification THEN IF SQLERRM<>'SESSION_NOT_ACTIVE' THEN RAISE; END IF; END;
END $foreign_session$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-00000000ac02","session_id":"00000000-0000-4000-8000-00000000ac12"}',true);
SET LOCAL ROLE authenticated;
DO $complete$ DECLARE receipt jsonb; BEGIN
 PERFORM public.rpc_closure_api_guard();
 receipt:=public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ac02',true);
 IF receipt->>'schema'<>'GOOGLE_ACCOUNT_ADMISSION_V1' OR receipt->'ready' IS DISTINCT FROM 'true'::jsonb
  OR receipt->'created' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'ADMISSION_RECEIPT'; END IF;
 receipt:=public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ac02',true);
 IF receipt->'created' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'ADMISSION_REPLAY'; END IF;
 IF NOT public.rpc_storage_account_open() THEN RAISE EXCEPTION 'ADMISSION_CONFIRMED_STORAGE_CLOSED'; END IF;
 PERFORM set_config('request.path','/rpc/rpc_list_my_conversations_v1',true);
 PERFORM public.rpc_closure_api_guard();
END $complete$;
RESET ROLE;
DO $confirmed_state$ BEGIN
 IF (SELECT count(*) FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000ac02')<>2
  OR EXISTS(SELECT 1 FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000ac02' AND cardinality(skills)>0)
  OR (SELECT count(*) FROM private.marketplace_audit_log WHERE actor_user_id='00000000-0000-4000-8000-00000000ac02'
   AND event_type='AGE_18_SELF_ATTESTED_V1')<>1 THEN RAISE EXCEPTION 'ADMISSION_CONFIRMED_STATE'; END IF;
END $confirmed_state$;

-- The Google RPC itself rejects each unavailable identity, even if called directly.
SELECT set_config('request.jwt.claims','{}',true);
DO $identity_negatives$ DECLARE mode text; BEGIN
 FOREACH mode IN ARRAY ARRAY['BANNED','DELETED','ANONYMOUS','UNCONFIRMED'] LOOP
  UPDATE auth.users SET banned_until=CASE WHEN mode='BANNED' THEN now()+interval '1 day' END,
   deleted_at=CASE WHEN mode='DELETED' THEN now() END,is_anonymous=(mode='ANONYMOUS'),
   email_confirmed_at=CASE WHEN mode='UNCONFIRMED' THEN NULL ELSE now() END
   WHERE id='00000000-0000-4000-8000-00000000ac03';
  PERFORM set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-00000000ac03","session_id":"00000000-0000-4000-8000-00000000ac13"}',true);
  BEGIN
   PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ac03',true);
   RAISE EXCEPTION 'ADMISSION_UNAVAILABLE_IDENTITY: %',mode;
  EXCEPTION WHEN insufficient_privilege THEN
   IF SQLERRM<>'GOOGLE_IDENTITY_REQUIRED' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claims','{}',true);
 END LOOP;
 IF EXISTS(SELECT 1 FROM public.app_accounts WHERE id='00000000-0000-4000-8000-00000000ac03') THEN
  RAISE EXCEPTION 'ADMISSION_NEGATIVE_CREATED_ACCOUNT'; END IF;
END $identity_negatives$;

INSERT INTO private.account_closure_requests(account_id,state,revision)
 VALUES('00000000-0000-4000-8000-00000000ac02','READY',1);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-00000000ac02","session_id":"00000000-0000-4000-8000-00000000ac12"}',true);
SET LOCAL ROLE authenticated;
DO $closure$ BEGIN
 BEGIN PERFORM public.rpc_storage_account_open(); RAISE EXCEPTION 'ADMISSION_CLOSING_STORAGE_ALLOWED';
 EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE; END IF; END;
 BEGIN PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ac02',true);
  RAISE EXCEPTION 'ADMISSION_CLOSING_GOOGLE_ALLOWED';
 EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE; END IF; END;
 PERFORM set_config('request.path','/rpc/rpc_list_my_conversations_v1',true);
 BEGIN PERFORM public.rpc_closure_api_guard(); RAISE EXCEPTION 'ADMISSION_CLOSING_API_ALLOWED';
 EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'ACCOUNT_CLOSING' THEN RAISE; END IF; END;
 PERFORM set_config('request.path','/rpc/rpc_support_inbox_v5',true);
 PERFORM public.rpc_closure_api_guard();
 PERFORM set_config('request.path','/rpc/rpc_start_account_closure_execution',true);
 PERFORM public.rpc_closure_api_guard();
END $closure$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{}',true);
DELETE FROM auth.sessions WHERE user_id='00000000-0000-4000-8000-00000000ac02';
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-00000000ac02","session_id":"00000000-0000-4000-8000-00000000ac12"}',true);
SET LOCAL ROLE authenticated;
SELECT set_config('request.path','/rpc/rpc_read_account_closure_execution',true);
SELECT public.rpc_closure_api_guard();
RESET ROLE;
-- Final closure status exception also survives the absence of an app account;
-- authorization of its execution capability remains inside that existing RPC.
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-00000000ac03"}',true);
SET LOCAL ROLE authenticated;
SELECT public.rpc_closure_api_guard();
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"anon"}',true);
SET LOCAL ROLE anon;
SELECT public.rpc_closure_api_guard();
DO $anon$ BEGIN
 BEGIN PERFORM public.rpc_complete_google_registration_v1('00000000-0000-4000-8000-00000000ac03',true);
  RAISE EXCEPTION 'ADMISSION_ANON_RPC_GRANTED';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $anon$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.rpc_closure_api_guard();
SELECT set_config('request.jwt.claims','{}',true);
SET CONSTRAINTS ALL IMMEDIATE;
DO $no_external_effect$ BEGIN
 IF EXISTS(SELECT 1 FROM net.http_request_queue) OR EXISTS(SELECT 1 FROM storage.objects) THEN
  RAISE EXCEPTION 'ADMISSION_EXTERNAL_EFFECT'; END IF;
END $no_external_effect$;
