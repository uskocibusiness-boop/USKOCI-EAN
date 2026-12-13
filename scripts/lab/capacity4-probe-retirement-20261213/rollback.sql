-- Recreates only the exact empty LAB probe preimage. No Cron job is restored.
begin;
set local lock_timeout='2s';
set local statement_timeout='10s';
do $guard$
begin
 if current_user<>'postgres' or current_database()<>'postgres'
  or to_regclass('private.capacity4_transaction_probe') is not null
  or to_regprocedure('private.capacity4_transaction_probe_v1()') is not null
  or private.closure_binding_v5() is not null
  or private.closure_erasure_binding_v5() is not null
  or private.closure_source_digest_v5() is distinct from
       'a7ba755e6670a3b6c442a5bf9377c809e0e7d6491b9c0869bd0ffec01276f501'
  or private.closure_erasure_program_digest_v5() is distinct from
       '20ba283476434dec2af40c4ce64bc00adc31f961dd91c6df582dc19af86ee2ad'
  or private.closure_schema_digest_v5_139() is distinct from
       '95ade2206d7b778f6261f05b6e6ced4a9b464a0d99c10c27c440ea2ba0596027'
  or exists(select 1 from cron.job where command ilike '%capacity4_transaction_probe%') then
  raise exception 'SQL003_ROLLBACK_CONTEXT_DRIFT';
 end if;
end $guard$;

create table private.capacity4_transaction_probe(
 phase text primary key check(phase in ('before','after')),
 transaction_id bigint not null,
 observed_at timestamptz not null default clock_timestamp()
);
alter table private.capacity4_transaction_probe enable row level security;
revoke all on table private.capacity4_transaction_probe from public,anon,authenticated,service_role;
create procedure private.capacity4_transaction_probe_v1()
language plpgsql security invoker
as $procedure$
declare first_transaction bigint;
begin
 if exists(select 1 from private.capacity4_transaction_probe where phase='after')then return;end if;
 first_transaction:=pg_catalog.txid_current();
 insert into private.capacity4_transaction_probe(phase,transaction_id)values('before',first_transaction)
 on conflict(phase)do update set transaction_id=excluded.transaction_id,observed_at=pg_catalog.clock_timestamp();
 commit;
 if pg_catalog.txid_current()=first_transaction then raise exception 'CAPACITY4_PROBE_TRANSACTION_NOT_CHANGED';end if;
 insert into private.capacity4_transaction_probe(phase,transaction_id)values('after',pg_catalog.txid_current());
 commit;
end $procedure$;
revoke all on procedure private.capacity4_transaction_probe_v1() from public,anon,authenticated,service_role;

do $post$
begin
 if (select md5(prosrc) from pg_proc where oid='private.capacity4_transaction_probe_v1()'::regprocedure)
     is distinct from '62051bf43e88a090ab14e98ab453f245'
  or exists(select 1 from private.capacity4_transaction_probe)
  or private.closure_source_digest_v5() is distinct from
       '3387dab2eddd2cf53675997d3487e25302336fc87aa3d385b0fd4f85a8e78206'
  or private.closure_erasure_program_digest_v5() is distinct from
       '8fad599ecfd65e5cef506440d1ec2d16376e63e3273ddd710b2baaed9be670eb'
  or private.closure_schema_digest_v5_139() is distinct from
       '842c5a508e3ed157a4779d745ce73e9422ce96404edefc75ea6fead3b4f2b46a' then
  raise exception 'SQL003_ROLLBACK_POSTCHECK_FAILED';
 end if;
end $post$;
commit;
