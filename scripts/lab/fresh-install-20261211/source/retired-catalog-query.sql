-- V2 Edge v27 uses the full/conditional typed snapshot. The old paged query
-- has no current caller and rejects every request while the V2 ROOT exists.
begin;

do $guard$
begin
  if to_regprocedure('public.rpc_taxonomy_query_catalog_service(jsonb)') is null
    or (select md5(prosrc) from pg_proc
        where oid='public.rpc_taxonomy_query_catalog_service(jsonb)'::regprocedure)
      is distinct from 'ad2e8b67d458a00078eb95957384b83a' then
    raise exception 'RETIRED_CATALOG_QUERY_PREIMAGE_DRIFT';
  end if;
  if not exists (select 1 from private.work_taxonomy_categories
      where state='ESTABLISHED' and node_kind='ROOT') then
    raise exception 'RETIRED_CATALOG_QUERY_V2_NOT_ACTIVE';
  end if;
  if exists (select 1 from pg_depend d
      where d.refobjid='public.rpc_taxonomy_query_catalog_service(jsonb)'::regprocedure
        and d.deptype in ('n','a'))
    or exists (select 1 from pg_proc p
      where p.oid<>'public.rpc_taxonomy_query_catalog_service(jsonb)'::regprocedure
        and p.prosrc ilike '%rpc_taxonomy_query_catalog_service%') then
    raise exception 'RETIRED_CATALOG_QUERY_HAS_DEPENDENT';
  end if;
  if private.closure_binding_v5() is not null
    or private.closure_erasure_binding_v5() is not null
    or exists (select 1 from private.account_closure_requests
      where state in ('READY','EXECUTING','FAILED')) then
    raise exception 'RETIRED_CATALOG_QUERY_R10_REVIEW_REQUIRED';
  end if;
  if private.closure_source_digest_v5()
       is distinct from 'acaaf8deae4a710657c8cb9cc4a28564cfdd94406bd23fceb8c48112ad52b807'
    or private.closure_erasure_program_digest_v5()
       is distinct from '3e0412982530f9228a8f8dd8f78e27de826b135b3bfb049f35ea63c6f81100e4'
    or private.closure_schema_digest_v5_139()
       is distinct from '431d9c3d17ef6d4f6007a01e5a860a03ff0cdcabd78a46362938cf76862616c3' then
    raise exception 'RETIRED_CATALOG_QUERY_R10_PREIMAGE_DRIFT';
  end if;
end
$guard$;

drop function public.rpc_taxonomy_query_catalog_service(jsonb);

do $post$
begin
  if to_regprocedure('public.rpc_taxonomy_query_catalog_service(jsonb)') is not null
    or private.closure_source_digest_v5()
       is distinct from 'acaaf8deae4a710657c8cb9cc4a28564cfdd94406bd23fceb8c48112ad52b807'
    or private.closure_erasure_program_digest_v5()
       is distinct from '3e0412982530f9228a8f8dd8f78e27de826b135b3bfb049f35ea63c6f81100e4'
    or private.closure_schema_digest_v5_139()
       is distinct from '431d9c3d17ef6d4f6007a01e5a860a03ff0cdcabd78a46362938cf76862616c3' then
    raise exception 'RETIRED_CATALOG_QUERY_POSTCHECK_FAILED';
  end if;
end
$post$;

commit;

SELECT jsonb_build_object('status','RETIRED_CATALOG_QUERY_PASS','remainingFunctions',(SELECT count(*) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_taxonomy_query_catalog_service(jsonb)')));

