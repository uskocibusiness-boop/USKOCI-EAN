-- SQL-003: retire an empty, unscheduled synthetic transaction CALL probe.
-- Exact LAB preimage after SQL-018. This package does not reseal R10.
begin;
set local lock_timeout='2s';
set local statement_timeout='10s';

do $guard$
declare columns_seen jsonb;
begin
 if current_user<>'postgres' or current_database()<>'postgres' then
  raise exception 'SQL003_OWNER_REQUIRED';
 end if;
 if to_regclass('private.capacity4_transaction_probe') is null
  or to_regprocedure('private.capacity4_transaction_probe_v1()') is null then
  raise exception 'SQL003_PREIMAGE_MISSING';
 end if;
 lock table private.capacity4_transaction_probe in access exclusive mode;
 if exists(select 1 from private.capacity4_transaction_probe) then
  raise exception 'SQL003_PROBE_NOT_EMPTY';
 end if;
 if exists(select 1 from cron.job where jobname='uskoci_dispatch_call_probe_20261108'
   or command ilike '%capacity4_transaction_probe%') then
  raise exception 'SQL003_CRON_REFERENCE';
 end if;
 if exists(select 1 from pg_proc p where p.oid<>'private.capacity4_transaction_probe_v1()'::regprocedure
   and p.prosrc ilike '%capacity4_transaction_probe%') then
  raise exception 'SQL003_ROUTINE_REFERENCE';
 end if;
 if exists(select 1 from pg_stat_activity where pid<>pg_backend_pid()
   and state in ('active','idle in transaction') and query ilike '%capacity4_transaction_probe%') then
  raise exception 'SQL003_ACTIVE_CALL';
 end if;
 if (select md5(prosrc) from pg_proc where oid='private.capacity4_transaction_probe_v1()'::regprocedure)
     is distinct from '62051bf43e88a090ab14e98ab453f245'
  or (select prokind from pg_proc where oid='private.capacity4_transaction_probe_v1()'::regprocedure)<>'p'
  or (select proacl::text from pg_proc where oid='private.capacity4_transaction_probe_v1()'::regprocedure)
     is distinct from '{postgres=X/postgres}'
  or (select pg_get_userbyid(proowner) from pg_proc where oid='private.capacity4_transaction_probe_v1()'::regprocedure)
     is distinct from 'postgres' then
  raise exception 'SQL003_ROUTINE_DRIFT';
 end if;
 select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),
   'notNull',a.attnotnull,'default',pg_get_expr(d.adbin,d.adrelid)) order by a.attnum)
 into columns_seen from pg_attribute a left join pg_attrdef d
  on d.adrelid=a.attrelid and d.adnum=a.attnum
 where a.attrelid='private.capacity4_transaction_probe'::regclass and a.attnum>0 and not a.attisdropped;
 if columns_seen is distinct from
   '[{"name":"phase","type":"text","notNull":true,"default":null},
     {"name":"transaction_id","type":"bigint","notNull":true,"default":null},
     {"name":"observed_at","type":"timestamp with time zone","notNull":true,"default":"clock_timestamp()"}]'::jsonb
  or (select pg_get_userbyid(relowner) from pg_class where oid='private.capacity4_transaction_probe'::regclass)
     is distinct from 'postgres'
  or (select relacl::text from pg_class where oid='private.capacity4_transaction_probe'::regclass)
     is distinct from '{postgres=arwdDxtm/postgres}'
  or (select relrowsecurity and not relforcerowsecurity from pg_class
       where oid='private.capacity4_transaction_probe'::regclass) is distinct from true
  or (select obj_description(oid,'pg_class') from pg_class
       where oid='private.capacity4_transaction_probe'::regclass) is not null
  or (select count(*) from pg_constraint where conrelid='private.capacity4_transaction_probe'::regclass
       and contype<>'n')<>2
  or not exists(select 1 from pg_constraint where conrelid='private.capacity4_transaction_probe'::regclass
       and contype='p' and pg_get_constraintdef(oid)='PRIMARY KEY (phase)')
  or not exists(select 1 from pg_constraint where conrelid='private.capacity4_transaction_probe'::regclass
       and contype='c' and pg_get_constraintdef(oid)=
       $check$CHECK ((phase = ANY (ARRAY['before'::text, 'after'::text])))$check$)
  or exists(select 1 from pg_trigger where tgrelid='private.capacity4_transaction_probe'::regclass
       and not tgisinternal)
  or exists(select 1 from pg_constraint where confrelid='private.capacity4_transaction_probe'::regclass)
  or private.closure_binding_v5() is not null
  or private.closure_erasure_binding_v5() is not null
  or exists(select 1 from private.account_closure_requests where state in ('READY','EXECUTING','FAILED'))
  or private.closure_source_digest_v5() is distinct from
       '3387dab2eddd2cf53675997d3487e25302336fc87aa3d385b0fd4f85a8e78206'
  or private.closure_erasure_program_digest_v5() is distinct from
       '8fad599ecfd65e5cef506440d1ec2d16376e63e3273ddd710b2baaed9be670eb'
  or private.closure_schema_digest_v5_139() is distinct from
       '842c5a508e3ed157a4779d745ce73e9422ce96404edefc75ea6fead3b4f2b46a' then
  raise exception 'SQL003_STRUCTURE_OR_R10_DRIFT';
 end if;
end $guard$;

-- RESTRICT is deliberate: a newly added dependent object aborts everything.
drop procedure private.capacity4_transaction_probe_v1();
drop table private.capacity4_transaction_probe;

do $post$
begin
 if to_regprocedure('private.capacity4_transaction_probe_v1()') is not null
  or to_regclass('private.capacity4_transaction_probe') is not null
  or private.closure_erasure_program_digest_v5() is distinct from
       '20ba283476434dec2af40c4ce64bc00adc31f961dd91c6df582dc19af86ee2ad'
  or private.closure_source_digest_v5() is distinct from
       'a7ba755e6670a3b6c442a5bf9377c809e0e7d6491b9c0869bd0ffec01276f501'
  or private.closure_schema_digest_v5_139() is distinct from
       '95ade2206d7b778f6261f05b6e6ced4a9b464a0d99c10c27c440ea2ba0596027' then
  raise exception 'SQL003_POSTCHECK_FAILED';
 end if;
end $post$;
commit;
