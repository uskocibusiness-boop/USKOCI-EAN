-- Single-session latency of the real read/write paths on the synthetic set (lab only). Writes are rolled back.
-- psql -v iters=50 -f scripts/lab/load/bench.sql
\set ON_ERROR_STOP on
\if :{?iters}
\else
\set iters 30
\endif
\pset footer off
create temp table bench(name text, ms float8);
create temp table w as select p.account_id as uid, p.id as pid from public.app_profiles p join auth.users x on x.id = p.account_id
 where x.email like '%@load.uskoci.invalid' and p.kind = 'WORKER' order by p.id limit 200;
create temp table o as select n.id from public.needs n join auth.users x on x.id = n.requester_account_id
 where x.email like '%@load.uskoci.invalid' and n.status = 'PUBLISHED' order by n.id limit 200;
grant select on w, o to authenticated;
grant insert on bench to authenticated;

create function pg_temp.f(change jsonb default '{}') returns jsonb language sql as
$$ select jsonb_build_object('text','','price','all','where','any','places',1,'when','any','dates',null,'place',null) || change $$;

select set_config('bench.iters', :'iters', false);
do $b$
declare i int; t0 timestamptz; u uuid; nid uuid; r jsonb; k int := current_setting('bench.iters')::int;
begin
 for i in 1..k loop
  select uid into u from w order by random() limit 1;
  perform set_config('request.jwt.claims', json_build_object('sub',u,'role','authenticated')::text, true);
  set local role authenticated;
  t0 := clock_timestamp();
  r := public.rpc_discovery_v1(jsonb_build_object('mode','PAGE','filter',pg_temp.f(),'anchor',null,'scope',jsonb_build_object('kind','ALL'),'limit',50,'after',null));
  insert into bench values ('discovery PAGE all, 50', extract(epoch from clock_timestamp()-t0)*1000);
  t0 := clock_timestamp();
  r := public.rpc_discovery_v1(jsonb_build_object('mode','PAGE','filter',pg_temp.f('{"forMe":true}'),'anchor',null,'scope',jsonb_build_object('kind','ALL'),'limit',50,'after',null));
  insert into bench values ('discovery PAGE za mene, 50', extract(epoch from clock_timestamp()-t0)*1000);
  t0 := clock_timestamp();
  r := public.rpc_discovery_v1(jsonb_build_object('mode','PLACES','filter',pg_temp.f(),'anchor',null,'prefix','','facetArea',null,'limit',10,'after',null,'groupBy','CITY'));
  insert into bench values ('discovery PLACES city, 10', extract(epoch from clock_timestamp()-t0)*1000);
  reset role;
 end loop;
 for i in 1..k loop
  select id into nid from o order by random() limit 1;
  begin
   t0 := clock_timestamp();
   r := private.dispatch_next_wave(nid);
   insert into bench values ('matching: dispatch_next_wave', extract(epoch from clock_timestamp()-t0)*1000);
   raise exception 'rollback' using errcode = 'P0042';
  exception when sqlstate 'P0042' then null; end;
  -- keep the measurement (the insert above was rolled back with the subtransaction)
  insert into bench values ('matching: dispatch_next_wave', extract(epoch from clock_timestamp()-t0)*1000);
 end loop;
 for i in 1..greatest(3, k/10) loop
  begin
   t0 := clock_timestamp();
   r := private.expire_lifecycle();
   raise exception 'rollback' using errcode = 'P0042';
  exception when sqlstate 'P0042' then null; end;
  insert into bench values ('expire_lifecycle tick', extract(epoch from clock_timestamp()-t0)*1000);
 end loop;
end $b$;

select name, count(*) as n,
  round(percentile_cont(0.5) within group (order by ms)::numeric, 1) as p50_ms,
  round(percentile_cont(0.95) within group (order by ms)::numeric, 1) as p95_ms,
  round(percentile_cont(0.99) within group (order by ms)::numeric, 1) as p99_ms,
  round(max(ms)::numeric, 1) as max_ms
from bench group by name order by name;
