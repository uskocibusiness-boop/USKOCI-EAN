-- LAB ONLY fvyqqudqvizjrxaflhex. Increment over applied Auth cohort; no provider call or activation.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
SET LOCAL search_path=pg_catalog;
DO $admission_guard$ BEGIN

 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ADMISSION_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL THEN
  RAISE EXCEPTION 'LAB_ADMISSION_REQUIRES_EMPTY_UNQUALIFIED_LAB'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticator'
  AND 'pgrst.db_pre_request=public.rpc_closure_api_guard'=ANY(rolconfig)) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_PRE_REQUEST_HOOK_CHANGED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='auth.users'::regclass
  AND tgfoid='public.handle_uskoci_auth_user_created()'::regprocedure AND tgenabled='O' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_AUTH_TRIGGER_DISABLED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.handle_uskoci_auth_user_created()') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '060a9a527921ca4872142417060c22c3'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,supabase_auth_admin=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=""']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: public.handle_uskoci_auth_user_created()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.closure_account_restricted(uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '9ce14bacf456210147ba14235d7ba8de'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: private.closure_account_restricted(uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.closure_assert_open(uuid,uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '1d0e22224d546c4756f216acfe103246'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: private.closure_assert_open(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.initialize_auth_account_v1(uuid,boolean)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '010645967f09f54cb3755a472a29caa4'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: private.initialize_auth_account_v1(uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.push_session_valid(uuid,uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '3d0299868f2b0057dfa58e78eb43a34b'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: private.push_session_valid(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_closure_api_guard()') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '7d9068075a3087da415640ce828da754'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: public.rpc_closure_api_guard()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_complete_google_registration_v1(uuid,boolean)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '2670f92cb98c52c56ba0b3ad683ff794'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: public.rpc_complete_google_registration_v1(uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_storage_account_open()') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '04337720544e1f60b8ba635ea01e4814'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: public.rpc_storage_account_open()'; END IF;

END $admission_guard$;
CREATE OR REPLACE FUNCTION public.rpc_storage_account_open()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE uid uuid:=auth.uid();
BEGIN
 -- Auth identity is provisional until the own adult admission creates an account.
 -- This helper also runs from Storage RLS, outside the PostgREST pre-request hook.
 IF uid IS NULL OR NOT EXISTS(SELECT 1 FROM public.app_accounts WHERE id=uid) THEN RETURN false; END IF;
 PERFORM private.closure_assert_open(uid);
 RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_closure_api_guard()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();path text:=coalesce(current_setting('request.path',true),'');sid text;begin
 -- WI-11: one session-aware admission for every PostgREST request of a signed-in person. A token whose Auth session
 -- was ended (sign-out, revoked refresh, banned or deleted user) stops at once instead of living until it expires.
 -- The closure status read stays reachable: finalising a closure deliberately ends every session first.
 if auth.role()='authenticated' and path<>'/rpc/rpc_read_account_closure_execution' then
  sid:=auth.jwt()->>'session_id';
  if u is null or sid is null or sid !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     or not private.push_session_valid(u,sid::uuid) then
   raise exception 'SESSION_NOT_ACTIVE' using errcode='28000';
  end if;
 end if;
 -- A live Google Auth session alone does not admit application reads or writes.
 -- Keep the exact final-closure read exception: erasure removes account/session
 -- rows before its existing own execution-status capability can be read.
 if auth.role()='authenticated' and path not in(
  '/rpc/rpc_complete_google_registration_v1','/rpc/rpc_read_account_closure_execution')
  and not exists(select 1 from public.app_accounts where id=u) then
  raise exception 'ACCOUNT_ADMISSION_REQUIRED' using errcode='42501';
 end if;
 if auth.role()='authenticated' and private.closure_account_restricted(u) then
  if path in('/rpc/rpc_read_account_closure_execution','/rpc/rpc_start_account_closure_execution') then return;end if;
  if path in('/rpc/rpc_support_capabilities_v5','/rpc/rpc_support_inbox_v5','/rpc/rpc_support_detail_v5',
   '/rpc/rpc_support_find_context_v5','/rpc/rpc_support_mark_read_v5','/rpc/rpc_support_read_command_v5',
   '/rpc/rpc_support_cancel_command_v5','/rpc/rpc_support_submit_v5') then
   perform private.support_auth_v5(u);return;
  end if;
  raise exception 'ACCOUNT_CLOSING' using errcode='42501';
 end if;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_google_registration_v1(p_expected_account_id uuid, p_adult_self_attested boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE uid uuid:=auth.uid(); u auth.users; created boolean;
BEGIN
 IF uid IS NULL OR p_expected_account_id IS DISTINCT FROM uid THEN
  RAISE EXCEPTION 'AUTH_CONTEXT_CHANGED' USING ERRCODE='28000'; END IF;
 IF p_adult_self_attested IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'AGE_18_DECLARATION_REQUIRED' USING ERRCODE='23514'; END IF;
 -- Keep the same account lock order as closure: shared closure fence before Auth row.
 PERFORM private.closure_assert_open(uid);
 SELECT * INTO u FROM auth.users WHERE id=uid FOR UPDATE;
 IF NOT FOUND OR u.email_confirmed_at IS NULL OR coalesce(u.is_anonymous,false)
  OR u.deleted_at IS NOT NULL OR (u.banned_until IS NOT NULL AND u.banned_until>statement_timestamp())
  OR NOT (coalesce(u.raw_app_meta_data->>'provider'='google',false)
   OR coalesce(u.raw_app_meta_data->'providers' ? 'google',false)) THEN
  RAISE EXCEPTION 'GOOGLE_IDENTITY_REQUIRED' USING ERRCODE='42501'; END IF;
 created:=private.initialize_auth_account_v1(uid,true);
 RETURN jsonb_build_object('schema','GOOGLE_ACCOUNT_ADMISSION_V1','accountId',uid,'ready',true,'created',created);
END;
$function$;
DO $admission_guard$ BEGIN

 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ADMISSION_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL THEN
  RAISE EXCEPTION 'LAB_ADMISSION_REQUIRES_EMPTY_UNQUALIFIED_LAB'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticator'
  AND 'pgrst.db_pre_request=public.rpc_closure_api_guard'=ANY(rolconfig)) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_PRE_REQUEST_HOOK_CHANGED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='auth.users'::regclass
  AND tgfoid='public.handle_uskoci_auth_user_created()'::regprocedure AND tgenabled='O' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_AUTH_TRIGGER_DISABLED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.handle_uskoci_auth_user_created()') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '060a9a527921ca4872142417060c22c3'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,supabase_auth_admin=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=""']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.handle_uskoci_auth_user_created()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.closure_account_restricted(uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '9ce14bacf456210147ba14235d7ba8de'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.closure_account_restricted(uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.closure_assert_open(uuid,uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '1d0e22224d546c4756f216acfe103246'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.closure_assert_open(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.initialize_auth_account_v1(uuid,boolean)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '010645967f09f54cb3755a472a29caa4'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.initialize_auth_account_v1(uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.push_session_valid(uuid,uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '3d0299868f2b0057dfa58e78eb43a34b'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.push_session_valid(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_closure_api_guard()') AND md5(prosrc) IS NOT DISTINCT FROM 'e8d497106d8fad3dbffbed8426bd7c11'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.rpc_closure_api_guard()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_complete_google_registration_v1(uuid,boolean)') AND md5(prosrc) IS NOT DISTINCT FROM '579dda6be7a489f8baa37958938ebfcc'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.rpc_complete_google_registration_v1(uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_storage_account_open()') AND md5(prosrc) IS NOT DISTINCT FROM '5ad9d3ccaeedc59a8b10e398090932e9'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.rpc_storage_account_open()'; END IF;

END $admission_guard$;
SAVEPOINT admission_fixture;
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

ROLLBACK TO SAVEPOINT admission_fixture;
DO $admission_guard$ BEGIN

 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ADMISSION_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL THEN
  RAISE EXCEPTION 'LAB_ADMISSION_REQUIRES_EMPTY_UNQUALIFIED_LAB'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticator'
  AND 'pgrst.db_pre_request=public.rpc_closure_api_guard'=ANY(rolconfig)) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_PRE_REQUEST_HOOK_CHANGED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='auth.users'::regclass
  AND tgfoid='public.handle_uskoci_auth_user_created()'::regprocedure AND tgenabled='O' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_AUTH_TRIGGER_DISABLED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.handle_uskoci_auth_user_created()') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '060a9a527921ca4872142417060c22c3'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,supabase_auth_admin=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=""']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.handle_uskoci_auth_user_created()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.closure_account_restricted(uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '9ce14bacf456210147ba14235d7ba8de'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.closure_account_restricted(uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.closure_assert_open(uuid,uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '1d0e22224d546c4756f216acfe103246'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.closure_assert_open(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.initialize_auth_account_v1(uuid,boolean)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '010645967f09f54cb3755a472a29caa4'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.initialize_auth_account_v1(uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.push_session_valid(uuid,uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '3d0299868f2b0057dfa58e78eb43a34b'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.push_session_valid(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_closure_api_guard()') AND md5(prosrc) IS NOT DISTINCT FROM 'e8d497106d8fad3dbffbed8426bd7c11'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.rpc_closure_api_guard()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_complete_google_registration_v1(uuid,boolean)') AND md5(prosrc) IS NOT DISTINCT FROM '579dda6be7a489f8baa37958938ebfcc'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.rpc_complete_google_registration_v1(uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_storage_account_open()') AND md5(prosrc) IS NOT DISTINCT FROM '5ad9d3ccaeedc59a8b10e398090932e9'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.rpc_storage_account_open()'; END IF;

END $admission_guard$;
CREATE OR REPLACE FUNCTION public.rpc_closure_api_guard()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();path text:=coalesce(current_setting('request.path',true),'');sid text;begin
 -- WI-11: one session-aware admission for every PostgREST request of a signed-in person. A token whose Auth session
 -- was ended (sign-out, revoked refresh, banned or deleted user) stops at once instead of living until it expires.
 -- The closure status read stays reachable: finalising a closure deliberately ends every session first.
 if auth.role()='authenticated' and path<>'/rpc/rpc_read_account_closure_execution' then
  sid:=auth.jwt()->>'session_id';
  if u is null or sid is null or sid !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     or not private.push_session_valid(u,sid::uuid) then
   raise exception 'SESSION_NOT_ACTIVE' using errcode='28000';
  end if;
 end if;
 if auth.role()='authenticated' and private.closure_account_restricted(u) then
  if path in('/rpc/rpc_read_account_closure_execution','/rpc/rpc_start_account_closure_execution') then return;end if;
  if path in('/rpc/rpc_support_capabilities_v5','/rpc/rpc_support_inbox_v5','/rpc/rpc_support_detail_v5',
   '/rpc/rpc_support_find_context_v5','/rpc/rpc_support_mark_read_v5','/rpc/rpc_support_read_command_v5',
   '/rpc/rpc_support_cancel_command_v5','/rpc/rpc_support_submit_v5') then
   perform private.support_auth_v5(u);return;
  end if;
  raise exception 'ACCOUNT_CLOSING' using errcode='42501';
 end if;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_google_registration_v1(p_expected_account_id uuid, p_adult_self_attested boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE uid uuid:=auth.uid(); u auth.users; created boolean;
BEGIN
 IF uid IS NULL OR p_expected_account_id IS DISTINCT FROM uid THEN
  RAISE EXCEPTION 'AUTH_CONTEXT_CHANGED' USING ERRCODE='28000'; END IF;
 IF p_adult_self_attested IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'AGE_18_DECLARATION_REQUIRED' USING ERRCODE='23514'; END IF;
 SELECT * INTO u FROM auth.users WHERE id=uid FOR UPDATE;
 IF NOT FOUND OR u.email_confirmed_at IS NULL OR coalesce(u.is_anonymous,false)
  OR u.deleted_at IS NOT NULL OR (u.banned_until IS NOT NULL AND u.banned_until>statement_timestamp())
  OR NOT (coalesce(u.raw_app_meta_data->>'provider'='google',false)
   OR coalesce(u.raw_app_meta_data->'providers' ? 'google',false)) THEN
  RAISE EXCEPTION 'GOOGLE_IDENTITY_REQUIRED' USING ERRCODE='42501'; END IF;
 IF private.closure_account_restricted(uid) THEN
  RAISE EXCEPTION 'ACCOUNT_CLOSING' USING ERRCODE='42501'; END IF;
 created:=private.initialize_auth_account_v1(uid,true);
 RETURN jsonb_build_object('schema','GOOGLE_ACCOUNT_ADMISSION_V1','accountId',uid,'ready',true,'created',created);
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_storage_account_open()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 begin if auth.uid() is null then return false;end if;perform private.closure_assert_open(auth.uid());return true;end;
$function$;
DO $admission_guard$ BEGIN

 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ADMISSION_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL THEN
  RAISE EXCEPTION 'LAB_ADMISSION_REQUIRES_EMPTY_UNQUALIFIED_LAB'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticator'
  AND 'pgrst.db_pre_request=public.rpc_closure_api_guard'=ANY(rolconfig)) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_PRE_REQUEST_HOOK_CHANGED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='auth.users'::regclass
  AND tgfoid='public.handle_uskoci_auth_user_created()'::regprocedure AND tgenabled='O' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_AUTH_TRIGGER_DISABLED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.handle_uskoci_auth_user_created()') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '060a9a527921ca4872142417060c22c3'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,supabase_auth_admin=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=""']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: public.handle_uskoci_auth_user_created()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.closure_account_restricted(uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '9ce14bacf456210147ba14235d7ba8de'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: private.closure_account_restricted(uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.closure_assert_open(uuid,uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '1d0e22224d546c4756f216acfe103246'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: private.closure_assert_open(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.initialize_auth_account_v1(uuid,boolean)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '010645967f09f54cb3755a472a29caa4'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: private.initialize_auth_account_v1(uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.push_session_valid(uuid,uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '3d0299868f2b0057dfa58e78eb43a34b'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: private.push_session_valid(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_closure_api_guard()') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '7d9068075a3087da415640ce828da754'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: public.rpc_closure_api_guard()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_complete_google_registration_v1(uuid,boolean)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '2670f92cb98c52c56ba0b3ad683ff794'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: public.rpc_complete_google_registration_v1(uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_storage_account_open()') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '04337720544e1f60b8ba635ea01e4814'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_PREIMAGE_CHANGED: public.rpc_storage_account_open()'; END IF;

END $admission_guard$;
CREATE OR REPLACE FUNCTION public.rpc_storage_account_open()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE uid uuid:=auth.uid();
BEGIN
 -- Auth identity is provisional until the own adult admission creates an account.
 -- This helper also runs from Storage RLS, outside the PostgREST pre-request hook.
 IF uid IS NULL OR NOT EXISTS(SELECT 1 FROM public.app_accounts WHERE id=uid) THEN RETURN false; END IF;
 PERFORM private.closure_assert_open(uid);
 RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_closure_api_guard()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();path text:=coalesce(current_setting('request.path',true),'');sid text;begin
 -- WI-11: one session-aware admission for every PostgREST request of a signed-in person. A token whose Auth session
 -- was ended (sign-out, revoked refresh, banned or deleted user) stops at once instead of living until it expires.
 -- The closure status read stays reachable: finalising a closure deliberately ends every session first.
 if auth.role()='authenticated' and path<>'/rpc/rpc_read_account_closure_execution' then
  sid:=auth.jwt()->>'session_id';
  if u is null or sid is null or sid !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     or not private.push_session_valid(u,sid::uuid) then
   raise exception 'SESSION_NOT_ACTIVE' using errcode='28000';
  end if;
 end if;
 -- A live Google Auth session alone does not admit application reads or writes.
 -- Keep the exact final-closure read exception: erasure removes account/session
 -- rows before its existing own execution-status capability can be read.
 if auth.role()='authenticated' and path not in(
  '/rpc/rpc_complete_google_registration_v1','/rpc/rpc_read_account_closure_execution')
  and not exists(select 1 from public.app_accounts where id=u) then
  raise exception 'ACCOUNT_ADMISSION_REQUIRED' using errcode='42501';
 end if;
 if auth.role()='authenticated' and private.closure_account_restricted(u) then
  if path in('/rpc/rpc_read_account_closure_execution','/rpc/rpc_start_account_closure_execution') then return;end if;
  if path in('/rpc/rpc_support_capabilities_v5','/rpc/rpc_support_inbox_v5','/rpc/rpc_support_detail_v5',
   '/rpc/rpc_support_find_context_v5','/rpc/rpc_support_mark_read_v5','/rpc/rpc_support_read_command_v5',
   '/rpc/rpc_support_cancel_command_v5','/rpc/rpc_support_submit_v5') then
   perform private.support_auth_v5(u);return;
  end if;
  raise exception 'ACCOUNT_CLOSING' using errcode='42501';
 end if;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_google_registration_v1(p_expected_account_id uuid, p_adult_self_attested boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE uid uuid:=auth.uid(); u auth.users; created boolean;
BEGIN
 IF uid IS NULL OR p_expected_account_id IS DISTINCT FROM uid THEN
  RAISE EXCEPTION 'AUTH_CONTEXT_CHANGED' USING ERRCODE='28000'; END IF;
 IF p_adult_self_attested IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'AGE_18_DECLARATION_REQUIRED' USING ERRCODE='23514'; END IF;
 -- Keep the same account lock order as closure: shared closure fence before Auth row.
 PERFORM private.closure_assert_open(uid);
 SELECT * INTO u FROM auth.users WHERE id=uid FOR UPDATE;
 IF NOT FOUND OR u.email_confirmed_at IS NULL OR coalesce(u.is_anonymous,false)
  OR u.deleted_at IS NOT NULL OR (u.banned_until IS NOT NULL AND u.banned_until>statement_timestamp())
  OR NOT (coalesce(u.raw_app_meta_data->>'provider'='google',false)
   OR coalesce(u.raw_app_meta_data->'providers' ? 'google',false)) THEN
  RAISE EXCEPTION 'GOOGLE_IDENTITY_REQUIRED' USING ERRCODE='42501'; END IF;
 created:=private.initialize_auth_account_v1(uid,true);
 RETURN jsonb_build_object('schema','GOOGLE_ACCOUNT_ADMISSION_V1','accountId',uid,'ready',true,'created',created);
END;
$function$;
DO $admission_guard$ BEGIN

 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ADMISSION_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL THEN
  RAISE EXCEPTION 'LAB_ADMISSION_REQUIRES_EMPTY_UNQUALIFIED_LAB'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticator'
  AND 'pgrst.db_pre_request=public.rpc_closure_api_guard'=ANY(rolconfig)) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_PRE_REQUEST_HOOK_CHANGED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='auth.users'::regclass
  AND tgfoid='public.handle_uskoci_auth_user_created()'::regprocedure AND tgenabled='O' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_AUTH_TRIGGER_DISABLED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.handle_uskoci_auth_user_created()') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '060a9a527921ca4872142417060c22c3'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,supabase_auth_admin=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=""']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.handle_uskoci_auth_user_created()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.closure_account_restricted(uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '9ce14bacf456210147ba14235d7ba8de'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.closure_account_restricted(uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.closure_assert_open(uuid,uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '1d0e22224d546c4756f216acfe103246'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.closure_assert_open(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.initialize_auth_account_v1(uuid,boolean)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '010645967f09f54cb3755a472a29caa4'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.initialize_auth_account_v1(uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.push_session_valid(uuid,uuid)') AND md5(pg_get_functiondef(oid)) IS NOT DISTINCT FROM '3d0299868f2b0057dfa58e78eb43a34b'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: private.push_session_valid(uuid,uuid)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_closure_api_guard()') AND md5(prosrc) IS NOT DISTINCT FROM 'e8d497106d8fad3dbffbed8426bd7c11'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.rpc_closure_api_guard()'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_complete_google_registration_v1(uuid,boolean)') AND md5(prosrc) IS NOT DISTINCT FROM '579dda6be7a489f8baa37958938ebfcc'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.rpc_complete_google_registration_v1(uuid,boolean)'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.rpc_storage_account_open()') AND md5(prosrc) IS NOT DISTINCT FROM '5ad9d3ccaeedc59a8b10e398090932e9'
  AND proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  AND pg_get_userbyid(proowner)='postgres'
  AND proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
  AND prosecdef IS TRUE) THEN RAISE EXCEPTION 'LAB_ADMISSION_POSTIMAGE_CHANGED: public.rpc_storage_account_open()'; END IF;

END $admission_guard$;
SELECT 'LAB_ADMISSION_BEHAVIOR_ROLLBACK_REPLAY_OK' AS status;
ROLLBACK;
