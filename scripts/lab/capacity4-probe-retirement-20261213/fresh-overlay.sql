-- Fresh-install source-only overlay. Run on a disposable installation before
-- the final R10 binding is calculated; the captured installer is not yet
-- composed with the latest LAB post-SQL-018 schema.
begin;
set local lock_timeout='2s';
set local statement_timeout='10s';
do $guard$
begin
 if current_user<>'postgres' or current_database()<>'postgres'
  or to_regclass('private.capacity4_transaction_probe') is null
  or to_regprocedure('private.capacity4_transaction_probe_v1()') is null
  or (select md5(prosrc) from pg_proc where oid='private.capacity4_transaction_probe_v1()'::regprocedure)
      is distinct from '62051bf43e88a090ab14e98ab453f245'
  or exists(select 1 from private.capacity4_transaction_probe)
  or exists(select 1 from cron.job where command ilike '%capacity4_transaction_probe%')
  or exists(select 1 from pg_proc p where p.oid<>'private.capacity4_transaction_probe_v1()'::regprocedure
       and p.prosrc ilike '%capacity4_transaction_probe%')
  or private.closure_binding_v5() is not null
  or private.closure_erasure_binding_v5() is not null then
  raise exception 'SQL003_FRESH_PREIMAGE_DRIFT';
 end if;
end $guard$;
drop procedure private.capacity4_transaction_probe_v1();
drop table private.capacity4_transaction_probe;
commit;
select jsonb_build_object('status','SQL003_FRESH_RETIREMENT_PASS',
 'tableAbsent',to_regclass('private.capacity4_transaction_probe') is null,
 'routineAbsent',to_regprocedure('private.capacity4_transaction_probe_v1()') is null);
