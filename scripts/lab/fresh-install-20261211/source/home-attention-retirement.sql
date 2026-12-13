-- The live Home screen reads bounded own-task and agreement projections. This
-- old aggregate is no longer called by the active client or another routine.
begin;

do $guard$
begin
  if to_regprocedure('public.rpc_home_attention()') is null then
    raise exception 'HOME_ATTENTION_PREIMAGE_MISSING';
  end if;
  if (select md5(prosrc) from pg_proc where oid='public.rpc_home_attention()'::regprocedure)
    is distinct from 'f3bc12de53c96fb50f011350c6cb9c9d' then
    raise exception 'HOME_ATTENTION_PREIMAGE_DRIFT';
  end if;
  if exists (
    select 1 from pg_depend d
    where d.refobjid='public.rpc_home_attention()'::regprocedure
      and d.deptype in ('n','a')
  ) or exists (
    select 1 from pg_proc p
    where p.oid <> 'public.rpc_home_attention()'::regprocedure
      and p.prosrc ilike '%rpc_home_attention%'
  ) then
    raise exception 'HOME_ATTENTION_HAS_EXECUTABLE_DEPENDENT';
  end if;
  if private.closure_binding_v5() is not null
    or private.closure_erasure_binding_v5() is not null
    or exists (select 1 from private.account_closure_requests where state in ('READY','EXECUTING','FAILED')) then
    raise exception 'HOME_ATTENTION_R10_REVIEW_REQUIRED';
  end if;
end
$guard$;

drop function public.rpc_home_attention();
commit;

SELECT jsonb_build_object('status','HOME_ATTENTION_RETIREMENT_PASS','remainingFunctions',(SELECT count(*) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_home_attention()')));
