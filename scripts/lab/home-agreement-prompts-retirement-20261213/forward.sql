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
  if private.closure_schema_digest_v5_139()
       is distinct from '95ade2206d7b778f6261f05b6e6ced4a9b464a0d99c10c27c440ea2ba0596027'
    or private.closure_source_digest_v5()
       is distinct from 'a7ba755e6670a3b6c442a5bf9377c809e0e7d6491b9c0869bd0ffec01276f501'
    or private.closure_erasure_program_digest_v5()
       is distinct from '20ba283476434dec2af40c4ce64bc00adc31f961dd91c6df582dc19af86ee2ad' then
    raise exception 'HOME_PROMPTS_PAGE_R10_PREIMAGE_DRIFT';
  end if;
end
$guard$;

drop function public.rpc_home_agreement_prompts_page_v1(integer,jsonb);

do $post$
begin
  if to_regprocedure('public.rpc_home_agreement_prompts_page_v1(integer,jsonb)') is not null
    or private.closure_schema_digest_v5_139()
       is distinct from '95ade2206d7b778f6261f05b6e6ced4a9b464a0d99c10c27c440ea2ba0596027'
    or private.closure_source_digest_v5()
       is distinct from 'a7ba755e6670a3b6c442a5bf9377c809e0e7d6491b9c0869bd0ffec01276f501'
    or private.closure_erasure_program_digest_v5()
       is distinct from '20ba283476434dec2af40c4ce64bc00adc31f961dd91c6df582dc19af86ee2ad' then
    raise exception 'HOME_PROMPTS_PAGE_POSTCHECK_FAILED';
  end if;
end
$post$;

commit;
