-- Equivalence witness for perf_match_prefilter_20261209: the exact candidate lists of 40 open tasks and the first
-- "Za mene" page (+ counts) of 20 workers, as one digest. Run before and after the package: the digests must be equal.
\set ON_ERROR_STOP on
\pset footer off
create temp table eq(k text, v text);
insert into eq select 'cand:'||n.id, (select string_agg(c.worker_profile_id::text, ',' order by ord) from private.candidate_profile_ids_v1b(n.id, 100000, 100000) with ordinality c(worker_profile_id, ord))
 from (select n.id from public.needs n join auth.users x on x.id=n.requester_account_id where x.email like '%@load.uskoci.invalid' and n.status='PUBLISHED' order by n.id limit 40) n;
insert into eq select 'base:'||n.id, (select string_agg(c.worker_profile_id::text, ',' order by ord) from private.candidate_profile_ids(n.id, 100000) with ordinality c(worker_profile_id, ord))
 from (select n.id from public.needs n join auth.users x on x.id=n.requester_account_id where x.email like '%@load.uskoci.invalid' and n.status='PUBLISHED' order by n.id limit 10) n;
grant insert on eq to authenticated;
do $d$ declare w record; r jsonb; begin
 for w in select p.account_id from public.app_profiles p join auth.users x on x.id=p.account_id where x.email like '%@load.uskoci.invalid' and p.kind='WORKER' order by p.id limit 20 loop
  perform set_config('request.jwt.claims', json_build_object('sub',w.account_id,'role','authenticated')::text, true);
  set local role authenticated;
  r := public.rpc_discovery_v1(jsonb_build_object('mode','PAGE','filter',jsonb_build_object('text','','price','all','where','any','places',1,'when','any','dates',null,'place',null,'forMe',true),'anchor',null,'scope',jsonb_build_object('kind','ALL'),'limit',50,'after',null));
  insert into eq values ('forme:'||w.account_id, (select string_agg(i->>'id', ',' order by o) from jsonb_array_elements(r->'items') with ordinality x(i,o))||'|'||((r->'counts')-'observedAt')::text);
  reset role;
 end loop; end $d$;
select count(*) as rows, count(*) filter (where v is not null and v <> '' and v not like '|%') as nonempty, md5(string_agg(k||'='||coalesce(v,'∅'), E'\n' order by k)) as digest from eq;
