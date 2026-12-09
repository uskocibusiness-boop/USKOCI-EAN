-- Lab only: a numbered list of synthetic workers for pgbench scripts (schema lab_load, never on DEV/PROD).
create schema if not exists lab_load;
drop table if exists lab_load.workers;
create table lab_load.workers as select row_number() over (order by p.id)::int as k, p.account_id as uid
 from public.app_profiles p join auth.users x on x.id = p.account_id where x.email like '%@load.uskoci.invalid' and p.kind = 'WORKER';
create unique index on lab_load.workers(k);
grant usage on schema lab_load to authenticated; grant select on lab_load.workers to authenticated;
select count(*) as workers from lab_load.workers;
