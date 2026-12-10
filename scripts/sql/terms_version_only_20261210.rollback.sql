-- Rollback of terms_version_only_20261210.sql
begin;
grant execute on function public.rpc_cancel_agreement(uuid,text) to authenticated;
grant execute on function public.rpc_mark_work_done(uuid) to authenticated;
grant execute on function public.rpc_confirm_completion(uuid) to authenticated;
grant execute on function public.rpc_report_problem(uuid,text) to authenticated;
commit;
