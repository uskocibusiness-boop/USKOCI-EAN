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
COMMIT;
