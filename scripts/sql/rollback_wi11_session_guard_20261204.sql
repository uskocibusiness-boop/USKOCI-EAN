-- Rollback WI-11 session guard: only if the candidate body is still byte-identical; restores the exact DEV preimage.
DO $wi11_session_rollback_preflight$
BEGIN
  IF md5(pg_get_functiondef('public.rpc_closure_api_guard()'::regprocedure)) IS DISTINCT FROM '7d9068075a3087da415640ce828da754'
  THEN RAISE EXCEPTION 'WI11_SESSION_ROLLBACK_DRIFT'; END IF;
END $wi11_session_rollback_preflight$;
CREATE OR REPLACE FUNCTION public.rpc_closure_api_guard()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();path text:=coalesce(current_setting('request.path',true),'');begin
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
