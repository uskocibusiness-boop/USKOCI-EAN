-- WI-21 rollback: removes only the versioned overloads and their helper; the four original writers are left byte-identical.
do $rollback$
declare r record;
begin
  for r in select * from (values
    ('private.agreement_terms_current_v1(uuid,integer)','HELPER'),
    ('public.rpc_cancel_agreement(uuid,text,integer)','CANCEL'),
    ('public.rpc_mark_work_done(uuid,integer)','MARK'),
    ('public.rpc_confirm_completion(uuid,integer)','CONFIRM'),
    ('public.rpc_report_problem(uuid,text,integer)','REPORT')) v(sig,k) loop
    if to_regprocedure(r.sig) is null then raise exception 'WI21_ROLLBACK_DRIFT' using detail = r.sig || ' missing'; end if;
  end loop;
  if md5(pg_get_functiondef('private.agreement_terms_current_v1(uuid,integer)'::regprocedure)) <> 'f1866dbcf525f40af95e72da2c8a76b3'
     or md5(pg_get_functiondef('public.rpc_cancel_agreement(uuid,text,integer)'::regprocedure)) <> 'ee965db09dc021b1766cd44a876997aa'
     or md5(pg_get_functiondef('public.rpc_mark_work_done(uuid,integer)'::regprocedure)) <> '1de331ca0e7293026084d44909e3f833'
     or md5(pg_get_functiondef('public.rpc_confirm_completion(uuid,integer)'::regprocedure)) <> 'e6cc4a62c7519d1fd8ab88a014fd22c9'
     or md5(pg_get_functiondef('public.rpc_report_problem(uuid,text,integer)'::regprocedure)) <> '6a31e5838dff810bfb91dc6fda6cbeed' then
    raise exception 'WI21_ROLLBACK_DRIFT' using detail = 'versioned overload changed since apply';
  end if;
end
$rollback$;
drop function public.rpc_cancel_agreement(uuid,text,integer);
drop function public.rpc_mark_work_done(uuid,integer);
drop function public.rpc_confirm_completion(uuid,integer);
drop function public.rpc_report_problem(uuid,text,integer);
drop function private.agreement_terms_current_v1(uuid,integer);
