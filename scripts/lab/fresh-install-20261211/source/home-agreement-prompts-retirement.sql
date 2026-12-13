-- The active Home reads the bounded agreements summary, never this paged prompt RPC.
-- Keep historical migration definitions intact; retire only the active LAB function.
begin;

do $guard$
begin
  if to_regprocedure('public.rpc_home_agreement_prompts_page_v1(integer,jsonb)') is null
    or (select md5(prosrc) from pg_proc
        where oid='public.rpc_home_agreement_prompts_page_v1(integer,jsonb)'::regprocedure)
      is distinct from 'aa07862def7c2fc4a6b9ee7faef6d0f6' then
    raise exception 'HOME_PROMPTS_PAGE_PREIMAGE_DRIFT';
  end if;
  if exists (select 1 from pg_depend d
      where d.refobjid='public.rpc_home_agreement_prompts_page_v1(integer,jsonb)'::regprocedure
        and d.deptype in ('n','a'))
    or exists (select 1 from pg_proc p
      where p.oid<>'public.rpc_home_agreement_prompts_page_v1(integer,jsonb)'::regprocedure
        and p.prosrc ilike '%rpc_home_agreement_prompts_page_v1%') then
    raise exception 'HOME_PROMPTS_PAGE_HAS_EXECUTABLE_DEPENDENT';
  end if;
  if private.closure_binding_v5() is not null
    or private.closure_erasure_binding_v5() is not null
    or exists (select 1 from private.account_closure_requests
      where state in ('READY','EXECUTING','FAILED')) then
    raise exception 'HOME_PROMPTS_PAGE_R10_REVIEW_REQUIRED';
  end if;
end
$guard$;

drop function public.rpc_home_agreement_prompts_page_v1(integer,jsonb);

do $post$
begin
  if to_regprocedure('public.rpc_home_agreement_prompts_page_v1(integer,jsonb)') is not null then
    raise exception 'HOME_PROMPTS_PAGE_POSTCHECK_FAILED';
  end if;
end
$post$;

commit;

SELECT jsonb_build_object('status','HOME_AGREEMENT_PROMPTS_RETIREMENT_PASS','rpcAbsent',to_regprocedure('public.rpc_home_agreement_prompts_page_v1(integer,jsonb)') is null,'summaryPresent',to_regprocedure('public.rpc_home_agreements_summary_v1()') is not null);
