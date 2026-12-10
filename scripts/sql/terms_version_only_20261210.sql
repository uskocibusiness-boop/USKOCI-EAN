-- Dopuna 9 t.14/t.22: the four terminal Dogovor commands are reachable from a client only through their terms-version form
-- (rpc_cancel_agreement(uuid,text,integer), rpc_mark_work_done(uuid,integer), rpc_confirm_completion(uuid,integer),
-- rpc_report_problem(uuid,text,integer)), which refuses a command against terms the person has not seen. The older forms stay as the
-- implementation those SECURITY DEFINER wrappers (and the mutual cancel) call, but a client can no longer call them directly and
-- skip that check. The app sends the version since 04.12.2026 (WI-21, 0fe74886); the current APK a3203da5 is later.
begin;
do $g$ begin
  if exists(select 1 from pg_proc w where w.oid in ('public.rpc_cancel_agreement(uuid,text,integer)'::regprocedure,
      'public.rpc_mark_work_done(uuid,integer)'::regprocedure,'public.rpc_confirm_completion(uuid,integer)'::regprocedure,
      'public.rpc_report_problem(uuid,text,integer)'::regprocedure) and not w.prosecdef) then
    raise exception 'TV_WRAPPER_NOT_DEFINER'; end if;
end $g$;
revoke execute on function public.rpc_cancel_agreement(uuid,text) from public, anon, authenticated;
revoke execute on function public.rpc_mark_work_done(uuid) from public, anon, authenticated;
revoke execute on function public.rpc_confirm_completion(uuid) from public, anon, authenticated;
revoke execute on function public.rpc_report_problem(uuid,text) from public, anon, authenticated;
commit;
