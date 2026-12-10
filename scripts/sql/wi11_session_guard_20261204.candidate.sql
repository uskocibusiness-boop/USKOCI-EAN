-- WI-11 (AUTH, P0): session-aware admission in the single PostgREST pre-request hook. APPLIED TO DEV leqcwgzvjsxugfgzdmth 2026-12-04 as wi11_session_guard_20261204 (post md5 verified on DEV).
-- Expected post md5 7d9068075a3087da415640ce828da754. Rollback: rollback_wi11_session_guard_20261204.sql (exact preimage). ACL unchanged by CREATE OR REPLACE.
DO $wi11_session_preflight$
BEGIN
  IF md5(pg_get_functiondef('public.rpc_closure_api_guard()'::regprocedure)) IS DISTINCT FROM '5058f4c9de3e084477ca618031c53252'
  THEN RAISE EXCEPTION 'WI11_SESSION_PREIMAGE_DRIFT'; END IF;
  IF md5(pg_get_functiondef('private.push_session_valid(uuid,uuid)'::regprocedure)) IS DISTINCT FROM '3d0299868f2b0057dfa58e78eb43a34b'
  THEN RAISE EXCEPTION 'WI11_SESSION_HELPER_DRIFT'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticator'
    AND 'pgrst.db_pre_request=public.rpc_closure_api_guard' = ANY(rolconfig))
  THEN RAISE EXCEPTION 'WI11_SESSION_HOOK_DRIFT'; END IF;
END $wi11_session_preflight$;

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
