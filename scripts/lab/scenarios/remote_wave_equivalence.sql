-- Dopuna 9 t.9: remote/no-place wave candidates before and after remote_wave_prefilter_20261210 (lab only).
-- The package commits itself, so this file does NOT run inside one transaction: it saves the points it clears, applies the
-- package, compares, restores the points and applies the rollback. 12 synthetic open tasks lose their point (remote route);
-- exact ordered lists with and without the daily cap.
\set ON_ERROR_STOP on
create temp table rt as select n.id, n.approximate_lat as lat, n.approximate_lng as lng from public.needs n join auth.users x on x.id=n.requester_account_id
 where x.email like '%@load.uskoci.invalid' and n.status='PUBLISHED' order by n.id limit 12;
begin; set local session_replication_role = replica;
update public.needs set approximate_lat=null, approximate_lng=null where id in (select id from rt);
commit;
create temp table eq(phase text, k text, v text);
select clock_timestamp() as t0 \gset
insert into eq select 'before', rt.id::text||':'||cap, (select string_agg(c.pid::text, ',' order by o) from private.remote_wave_candidates_v1b(rt.id, 5000, cap) with ordinality c(pid,uid,detail,o))
 from rt, (values (null::int),(3)) caps(cap);
select round(extract(epoch from clock_timestamp()-:'t0'::timestamptz)::numeric,1) as before_seconds \gset
\i scripts/sql/remote_wave_prefilter_20261210.sql
select clock_timestamp() as t1 \gset
insert into eq select 'after', rt.id::text||':'||cap, (select string_agg(c.pid::text, ',' order by o) from private.remote_wave_candidates_v1b(rt.id, 5000, cap) with ordinality c(pid,uid,detail,o))
 from rt, (values (null::int),(3)) caps(cap);
select :before_seconds as before_s, round(extract(epoch from clock_timestamp()-:'t1'::timestamptz)::numeric,2) as after_s, count(*) filter (where phase='before') as lists, count(*) filter (where phase='before' and v is not null) as nonempty,
 (select count(*) from eq b join eq a on a.k=b.k and a.phase='after' where b.phase='before' and a.v is distinct from b.v) as differing from eq;
begin; set local session_replication_role = replica;
update public.needs n set approximate_lat=rt.lat, approximate_lng=rt.lng from rt where n.id=rt.id;
commit;
\i scripts/sql/remote_wave_prefilter_20261210.rollback.sql
