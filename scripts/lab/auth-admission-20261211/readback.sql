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
SELECT jsonb_build_object('status','LAB_ADMISSION_INSTALLED','authUsers',(SELECT count(*) FROM auth.users),'storageObjects',(SELECT count(*) FROM storage.objects),'closureSource',private.closure_source_digest_v5(),'erasureProgram',private.closure_erasure_program_digest_v5(),'providerCalled',false,'legalActivated',false) AS admission_readback;
COMMIT;
