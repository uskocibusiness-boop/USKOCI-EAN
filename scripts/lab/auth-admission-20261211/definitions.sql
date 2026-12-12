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
