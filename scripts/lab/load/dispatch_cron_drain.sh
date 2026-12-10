#!/bin/bash
# Dopuna 10 t.12-13: end-to-end drain of a burst of publications through the real cron path (pg_cron every 10 s ->
# private.dispatch_drain_v1 -> dispatch_tick chunk after chunk). Lab only, synthetic load set, run on a fresh seed with
# dispatch_all_relevant_20261210.sql and dispatch_drain_20261210.sql applied. While it drains, the ordinary Discovery list
# (pgbench, 4 clients) measures what the app feels; the same benchmark idle is the reference.
# Reports per minute: recipients reached, tasks finished, tasks still due; at the end the time from "all due" to the last
# task's DISTRIBUTION_COMPLETE (p50/p95/max over tasks), the full outcome of every queued task and duplicates.
set -e
P=${LAB_DSN:-postgresql://postgres:lab@localhost:54329/postgres}
q() { psql -qAt -F'|' -v ON_ERROR_STOP=1 "$P" -c "$1"; }
DIR=$(cd "$(dirname "$0")" && pwd)
bench() { pgbench -n -c 4 -j 4 -T "$1" -D workers=$(q "select count(*) from lab_load.workers") -f "$DIR/pgbench_discovery.sql" "$P" 2>/dev/null | grep -E "latency average|tps =" | tr '\n' ' '; }
echo "idle discovery: $(bench 20)"
q "drop table if exists lab_burst; create table lab_burst as select need_id from private.dispatch_schedule;" >/dev/null
start=$(q "select clock_timestamp()")
q "update private.dispatch_schedule set next_run_at = '$start', locked_until = null, attempts = 0, last_status = null, last_reason = null" >/dev/null
echo "start=$start queued=$(q "select count(*) from lab_burst")"
( sleep 60; echo "under load discovery: $(bench 30)" ) &
m=0
while :; do
  sleep 60; m=$((m+1))
  echo "min $m: $(q "select (select count(*) from public.opportunity_deliveries)||' reached, '||
    (select count(*) from public.dispatch_rounds where stop_reason='DISTRIBUTION_COMPLETE' and need_id in (select need_id from lab_burst))||' finished, '||
    (select count(*) from private.dispatch_schedule where next_run_at <= now())||' due'")"
  [ "$(q "select count(*) from private.dispatch_schedule where next_run_at <= now() and need_id in (select need_id from lab_burst)")" = "0" ] && break
  [ $m -ge ${MAXMIN:-120} ] && break
done
wait
echo "completion (s after start, over finished tasks): $(q "select 'p50 '||round(extract(epoch from percentile_cont(0.5) within group (order by created_at - '$start'::timestamptz)))||' p95 '||round(extract(epoch from percentile_cont(0.95) within group (order by created_at - '$start'::timestamptz)))||' max '||round(extract(epoch from max(created_at) - '$start'::timestamptz)) from public.dispatch_rounds where stop_reason='DISTRIBUTION_COMPLETE' and need_id in (select need_id from lab_burst)")"
echo "outcome: $(q "select string_agg(k||'='||c, ', ' order by k) from (select case
   when exists(select 1 from public.dispatch_rounds r where r.need_id=b.need_id and r.stop_reason='DISTRIBUTION_COMPLETE')
     then case when exists(select 1 from public.opportunity_deliveries o where o.need_id=b.need_id) then 'COMPLETE_WITH_RECIPIENTS' else 'COMPLETE_NO_RELEVANT_WORKER' end
   when s.need_id is null then 'LEFT_QUEUE_'||coalesce((select status from public.needs where id=b.need_id),'?')
   else 'STILL_QUEUED_'||coalesce(s.last_status,'-')||'_'||coalesce(s.last_reason,'-') end k, count(*) c
   from lab_burst b left join private.dispatch_schedule s on s.need_id=b.need_id group by 1) z")"
echo "deliveries=$(q "select count(*) from public.opportunity_deliveries") in_app_events=$(q "select count(*) from public.user_activity_events where event_type='OPPORTUNITY_AVAILABLE'") push_rows_by_state=$(q "select string_agg(channel||':'||state||'='||c, ' ') from (select channel, state, count(*) c from public.notification_deliveries group by 1,2) z") duplicates=$(q "select count(*) from (select worker_account_id, need_id from public.opportunity_deliveries group by 1,2 having count(*)>1) z")"
echo "cron runs: $(q "select status||'='||count(*) from cron.job_run_details d join cron.job j on j.jobid=d.jobid where j.jobname='uskoci_dispatch_drain' group by status" | tr '\n' ' ')"
q "drop table lab_burst" >/dev/null
