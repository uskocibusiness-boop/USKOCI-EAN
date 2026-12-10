-- Dopuna 9 t.21: worker_need_fit_v1 before and after match_v2_only_20261210 (lab only, synthetic load set).
-- The same task x worker pairs are scored in both modes (boolean match and full detail) with the package off and on; every
-- JSON must be identical. Pairs: 60 open tasks x the workers the dispatch prefilter would ask (service path, 300 km) plus
-- 40 random active workers per task (other services, far away, saved areas). The package is applied with its own
-- transaction and rolled back at the end, so run this file outside a transaction.
\set ON_ERROR_STOP 1
create temp table gp as
with n as (select n.id, n.approx_geog g, private.need_service_path_categories_v1(n.id) cats from public.needs n
           join auth.users x on x.id = n.requester_account_id
           where x.email like '%@load.uskoci.invalid' and n.status = 'PUBLISHED' order by md5(n.id::text) limit 60)
select n.id nid, pref.worker_profile_id pid from n join public.worker_match_preferences pref
  on extensions.ST_DWithin(pref.approximate_geog, n.g, 300000.0)
 where exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m where m.worker_account_id = pref.worker_account_id and m.active and m.category_id = any(n.cats))
union
select n.id, w.id from n cross join lateral (select p.id from public.app_profiles p where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
  order by md5(p.id::text || n.id::text) limit 40) w;
create temp table ge(phase text, nid uuid, pid uuid, quick jsonb, full_detail jsonb, md jsonb);
insert into ge select 'before', nid, pid, private.worker_need_fit_v1(nid, pid, true), private.worker_need_fit_v1(nid, pid, false), private.match_detail_without_calendar(nid, pid) from gp;
\i scripts/sql/match_v2_only_20261210.sql
\timing on
insert into ge select 'after', nid, pid, private.worker_need_fit_v1(nid, pid, true), private.worker_need_fit_v1(nid, pid, false), private.match_detail_without_calendar(nid, pid) from gp;
\timing off
\i scripts/sql/match_v2_only_20261210.rollback.sql
do $r$ declare total int; diff int; matched int; begin
  select count(*) into total from gp;
  select count(*) into diff from ge b join ge a on a.nid = b.nid and a.pid = b.pid and a.phase = 'after'
   where b.phase = 'before' and (a.quick is distinct from b.quick or a.full_detail is distinct from b.full_detail or a.md is distinct from b.md);
  select count(*) into matched from ge where phase = 'before' and (quick->>'matches')::boolean;
  if diff <> 0 or total < 1000 or matched < 10 then raise exception 'V2_ONLY_EQUIVALENCE_FAIL pairs=% matched=% different=%', total, matched, diff; end if;
  raise notice 'V2_ONLY_EQUIVALENCE_PASS pairs=% matched=% different=0', total, matched;
end $r$;
