-- Home consumes counts, one accepted appointment and ratings. Prompt rows have no UI consumer.
begin;

do $guard$
begin
  if to_regprocedure('public.rpc_home_agreements_summary_v1()') is null
    or (select md5(prosrc) from pg_proc
        where oid='public.rpc_home_agreements_summary_v1()'::regprocedure)
      is distinct from '1debcf182b1a333a974fb2fd352672fb' then
    raise exception 'HOME_SUMMARY_PREIMAGE_DRIFT';
  end if;
  if private.closure_binding_v5() is not null
    or private.closure_erasure_binding_v5() is not null
    or exists (select 1 from private.account_closure_requests
      where state in ('READY','EXECUTING','FAILED')) then
    raise exception 'HOME_SUMMARY_R10_REVIEW_REQUIRED';
  end if;
  if private.closure_schema_digest_v5_139()
       is distinct from '95ade2206d7b778f6261f05b6e6ced4a9b464a0d99c10c27c440ea2ba0596027'
    or private.closure_source_digest_v5()
       is distinct from 'a7ba755e6670a3b6c442a5bf9377c809e0e7d6491b9c0869bd0ffec01276f501'
    or private.closure_erasure_program_digest_v5()
       is distinct from '20ba283476434dec2af40c4ce64bc00adc31f961dd91c6df582dc19af86ee2ad' then
    raise exception 'HOME_SUMMARY_R10_PREIMAGE_DRIFT';
  end if;
end
$guard$;

create or replace function public.rpc_home_agreements_summary_v1()
returns jsonb language plpgsql stable security definer set search_path to 'pg_catalog'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_now timestamptz:=statement_timestamp();
  v_week_from timestamptz;
  v_week_to timestamptz;
  v_result jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if not public.rpc_storage_account_open() or private.closure_account_restricted(v_uid) then
    raise exception 'ACCOUNT_NOT_OPEN' using errcode='42501';
  end if;
  v_week_from:=date_trunc('week',v_now at time zone 'Europe/Belgrade') at time zone 'Europe/Belgrade';
  v_week_to:=(date_trunc('week',v_now at time zone 'Europe/Belgrade')+interval '1 week') at time zone 'Europe/Belgrade';
  with facts as materialized (select * from private.home_agreement_facts_v1()),
  active as materialized (select * from facts where state in ('CONFIRMED','AWAITING_REQUESTER')),
  upcoming as materialized (select * from active where state='CONFIRMED' and start_at is not null
    and case when end_at is not null then end_at>v_now else start_at>=v_now end),
  featured as (select * from upcoming order by start_at,created_at desc,id desc limit 1)
  select jsonb_build_object('schemaVersion',2,'accountId',v_uid,'asOf',v_now,
    'counts',jsonb_build_object(
      'hasAny',exists(select 1 from public.agreements a where v_uid in(a.requester_account_id,a.worker_account_id)),
      'active',(select count(*) from active),
      'upcoming',(select count(*) from upcoming),
      'withoutExactTerm',(select count(*) from active where terms_known and end_at is null),
      'awaitingFinish',(select count(*) from active where state='CONFIRMED' and end_at<=v_now),
      'remainingThisWeek',(select count(*) from upcoming u where u.end_at is not null
        and u.start_at<v_week_to and u.end_at>v_week_from and u.id<>(select id from featured))),
    'next',(select jsonb_build_object('id',id,'needId',need_id,'version',current_version,
      'title',title,'role',mine_role,'counterpartProfileId',counterpart_profile_id,'counterpartName',counterpart_name,
      'startAt',start_at,'endAt',end_at) from featured),
    'ratings',jsonb_build_object('due',(select count(*) from facts where rating_due),
      'agreementId',(select case when count(*)=1 then (array_agg(id))[1] end from facts where rating_due))) into v_result;
  return v_result;
end;
$function$;

do $post$
begin
  if (select md5(prosrc) from pg_proc where oid='public.rpc_home_agreements_summary_v1()'::regprocedure)
       is distinct from 'c83f3cb57626ecc937e3ff01e658c1f7'
    or (select proacl::text from pg_proc where oid='public.rpc_home_agreements_summary_v1()'::regprocedure)
       is distinct from '{postgres=X/postgres,authenticated=X/postgres}'
    or (select pg_get_userbyid(proowner) from pg_proc where oid='public.rpc_home_agreements_summary_v1()'::regprocedure)
       is distinct from 'postgres'
    or private.closure_schema_digest_v5_139()
       is distinct from '95ade2206d7b778f6261f05b6e6ced4a9b464a0d99c10c27c440ea2ba0596027'
    or private.closure_source_digest_v5()
       is distinct from 'a7ba755e6670a3b6c442a5bf9377c809e0e7d6491b9c0869bd0ffec01276f501'
    or private.closure_erasure_program_digest_v5()
       is distinct from '20ba283476434dec2af40c4ce64bc00adc31f961dd91c6df582dc19af86ee2ad' then
    raise exception 'HOME_SUMMARY_AUTHORITY_DRIFT';
  end if;
end
$post$;

commit;
