-- SOURCE-ONLY: dependency/rollback specimen, not a deployable migration.
BEGIN;
DO $ai12_source_only$ BEGIN RAISE EXCEPTION 'AI12_SOURCE_ONLY_R10_REVIEW_REQUIRED'; END; $ai12_source_only$;
DO $ai12_rollback_preflight$ BEGIN
 IF to_regprocedure('private.expire_urgent(timestamp with time zone)') IS NOT NULL THEN RAISE EXCEPTION 'AI12_ROLLBACK_OBJECT_EXISTS_expire_urgent'; END IF;
 IF to_regprocedure('private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)') IS NOT NULL THEN RAISE EXCEPTION 'AI12_ROLLBACK_OBJECT_EXISTS_schedule_fit'; END IF;
 IF to_regprocedure('private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)') IS NOT NULL THEN RAISE EXCEPTION 'AI12_ROLLBACK_OBJECT_EXISTS_worker_available_periods'; END IF;
END; $ai12_rollback_preflight$;
CREATE OR REPLACE FUNCTION private.worker_available_periods(pid uuid, s timestamp with time zone, e timestamp with time zone, tz text)
 RETURNS tstzmultirange
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare result tstzmultirange; blocked tstzmultirange; first_day date; last_day date;
begin
  if s is null or e is null or not isfinite(s) or not isfinite(e) or s>=e
    or not private.availability_timezone_valid(tz) then return '{}'::tstzmultirange; end if;
  first_day:=(s at time zone tz)::date; last_day:=(e at time zone tz)::date;
  -- Bound work for malformed/exceptionally broad search inputs, never allocate
  -- or deny an Agreement. Manual response/selection retains its own authority.
  if last_day-first_day>366 then return '{}'::tstzmultirange; end if;
  with days as (select first_day+i as d from generate_series(0,last_day-first_day) i),
  periods as (
    select w.starts_at as a,w.ends_at as b from public.profile_availability_windows w
      where w.profile_id=pid and w.availability_state='AVAILABLE' and w.starts_at<e and w.ends_at>s
    union all
    select (d+r.start_time) at time zone tz,(d+r.end_time) at time zone tz
      from days cross join public.profile_availability_rules r
      where r.profile_id=pid and r.active and extract(dow from d)::integer=any(r.weekdays)
        and r.starts_on<=d and (r.ends_on is null or r.ends_on>=d)
  ) select coalesce(range_agg(tstzrange(greatest(a,s),least(b,e),'[)')),'{}'::tstzmultirange)
      into result from periods where a<b and a<e and b>s;
  select coalesce(range_agg(tstzrange(greatest(a,s),least(b,e),'[)')),'{}'::tstzmultirange)
    into blocked from (
      select w.starts_at as a,w.ends_at as b from public.profile_availability_windows w
        where w.profile_id=pid and w.availability_state='UNAVAILABLE' and w.starts_at<e and w.ends_at>s
      union all
      select c.starts_at,c.ends_at from private.worker_calendar_events c
        where c.worker_profile_id=pid and c.state='BLOCKING' and c.starts_at<e and c.ends_at>s
    ) b;
  return result-blocked;
end;
$function$;
ALTER FUNCTION private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text) TO postgres;

CREATE OR REPLACE FUNCTION private.schedule_fit(pid uuid, s timestamp with time zone, e timestamp with time zone, tz text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$

begin
  if s is null or e is null then return true; end if;
  if not isfinite(s) or not isfinite(e) or s>=e or not private.availability_timezone_valid(tz) then return false; end if;
  if private.worker_calendar_conflict(pid,s,e,null) or exists(
    select 1 from public.profile_availability_windows w where w.profile_id=pid and w.availability_state='UNAVAILABLE'
      and w.starts_at<e and w.ends_at>s) then return false; end if;  return private.worker_available_periods(pid,s,e,tz) @> tstzrange(s,e,'[)');
end;
$function$;
ALTER FUNCTION private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text) TO postgres;

CREATE OR REPLACE FUNCTION private.expire_urgent(at_time timestamp with time zone DEFAULT statement_timestamp())
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r record; expired_count integer := 0;
begin
  for r in
    select id, revision from public.needs
     where urgent = true and urgent_expires_at is not null and urgent_expires_at <= at_time
     for update skip locked
  loop
    update public.needs set urgent = false where id = r.id;
    update public.dispatch_rounds set status='STOPPED', stop_reason='URGENT_EXPIRED'
     where need_id = r.id and need_revision = r.revision
       and urgency = 'URGENT' and status in ('PLANNED','SENT');
    expired_count := expired_count + 1;
  end loop;
  return expired_count;
end;
$function$;
ALTER FUNCTION private.expire_urgent(timestamp with time zone) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.expire_urgent(timestamp with time zone) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.expire_urgent(timestamp with time zone) TO postgres;
DO $ai12_rollback_check$ BEGIN
 IF md5(pg_get_functiondef('private.expire_urgent(timestamp with time zone)'::regprocedure)) IS DISTINCT FROM '9f720db8ba5ada342cdf657db28f64cf' OR (SELECT proacl::text FROM pg_proc WHERE oid='private.expire_urgent(timestamp with time zone)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres}' THEN RAISE EXCEPTION 'AI12_ROLLBACK_DRIFT_expire_urgent'; END IF;
 IF md5(pg_get_functiondef('private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)'::regprocedure)) IS DISTINCT FROM 'd9b0aae8d18217052fba973b09b55402' OR (SELECT proacl::text FROM pg_proc WHERE oid='private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres}' THEN RAISE EXCEPTION 'AI12_ROLLBACK_DRIFT_schedule_fit'; END IF;
 IF md5(pg_get_functiondef('private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)'::regprocedure)) IS DISTINCT FROM '5d30dd29fb24788be980b7a54879334f' OR (SELECT proacl::text FROM pg_proc WHERE oid='private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres}' THEN RAISE EXCEPTION 'AI12_ROLLBACK_DRIFT_worker_available_periods'; END IF;
END; $ai12_rollback_check$;
COMMIT;
