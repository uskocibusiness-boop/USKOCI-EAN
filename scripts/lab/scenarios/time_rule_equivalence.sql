-- Dopuna 9 t.13: the old per-task time rule (as it stood before time_rule_readers_20261210) and the row rule
-- public.need_time_open_v1 must agree on every combination of kind, start, end, publication, zone and instant.
\set ON_ERROR_STOP on
begin;
create function pg_temp.old_rule(k text, s timestamptz, e timestamptz, pub timestamptz, tz text, p_at timestamptz) returns boolean language plpgsql stable as $f$
declare execution_end timestamptz;
begin
  if p_at is null or not isfinite(p_at) then return false; end if;
  if s is not null and not isfinite(s) then return false; end if;
  if e is not null then
    if not isfinite(e) or e <= p_at then return false; end if;
    if s is not null and s >= e then return false; end if;
  end if;
  if k='FIXED_WINDOW' then
    execution_end := coalesce(e,s);
    return execution_end is not null and isfinite(execution_end) and p_at < execution_end;
  elsif k in ('TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE') then
    execution_end := coalesce(e,private.relative_schedule_end_v5(k,pub,tz));
    return execution_end is not null and isfinite(execution_end) and p_at < execution_end;
  elsif k in ('FLEXIBLE','REMOTE_ANYTIME') then
    return true;
  end if;
  return false;
end $f$;
create temp table grid as
select k, s, e, pub, tz, at
from unnest(array['FIXED_WINDOW','TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE','FLEXIBLE','REMOTE_ANYTIME','UNKNOWN',null]) k,
 unnest(array[null,'-infinity','2026-12-10 08:00+01','2026-12-12 08:00+01','2027-01-15 00:00+01']::timestamptz[]) s,
 unnest(array[null,'infinity','2026-12-10 09:00+01','2026-12-12 10:00+01','2027-01-15 00:00+01','2026-12-01 00:00+01']::timestamptz[]) e,
 unnest(array[null,'2026-12-09 23:30+01','2026-12-10 00:10+01','2026-12-14 12:00+01']::timestamptz[]) pub,
 unnest(array['Europe/Belgrade','America/New_York','Nope/Zone',null]) tz,
 unnest(array[null,'infinity','2026-12-10 07:59+01','2026-12-10 08:00+01','2026-12-10 23:59+01','2026-12-11 00:00+01','2026-12-12 09:59+01','2026-12-13 00:00+01','2026-12-21 00:00+01','2027-02-01 00:00+01']::timestamptz[]) at;
do $d$ declare total int; bad int; begin
 select count(*), count(*) filter (where pg_temp.old_rule(k,s,e,pub,tz,at) is distinct from public.need_time_open_v1(k,s,e,pub,tz,at)) into total, bad from grid;
 if bad > 0 then raise exception 'TIME_RULE_EQUIVALENCE_FAIL %/%', bad, total; end if;
 raise notice 'TIME_RULE_EQUIVALENCE_PASS %/% combinations', total, total;
end $d$;
rollback;
