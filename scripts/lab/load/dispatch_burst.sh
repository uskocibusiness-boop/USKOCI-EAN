#!/bin/bash
# Dopuna 10 t.12-13: draining a burst of publications with the all-relevant dispatch (lab only, synthetic load set).
# Every queued task is due at once; the real cron entry point private.dispatch_tick(BATCH) runs back to back (as a sub-minute
# cron with one tick at a time would) until nothing is due. Per tick: duration, tasks processed/finished, recipients reached.
# At the end: the complete outcome of every queued task (no unexplained rest), duplicates, and the time until all were reached.
set -e
P=${LAB_DSN:-postgresql://postgres:lab@localhost:54329/postgres}
BATCH=${BATCH:-25}
MAXT=${MAXT:-2000}
q() { psql -qAt -F'|' -v ON_ERROR_STOP=1 "$P" -c "$1"; }
q "drop table if exists lab_burst; create table lab_burst as select need_id from private.dispatch_schedule;
   update private.dispatch_schedule set next_run_at = now() - interval '1 minute', locked_until = null, attempts = 0, last_status = null, last_reason = null;" >/dev/null
d0=$(q "select count(*) from public.opportunity_deliveries")
echo "queued=$(q "select count(*) from lab_burst") deliveries_before=$d0 batch=$BATCH"
echo "tick|ms|processed|sent_chunk|finished|failed|due_after|reached_total"
t0=$(date +%s.%N); t=0
while [ $t -lt $MAXT ]; do
  line=$(q "with s as (select clock_timestamp() t0), r as (select private.dispatch_tick($BATCH, now()) j from s)
     select round(extract(epoch from clock_timestamp()-(select t0 from s))*1000), j->>'processed', j->>'sent', j->>'stopped', j->>'failed' from r")
  due=$(q "select count(*) from private.dispatch_schedule where next_run_at <= now()")
  dn=$(q "select count(*) - $d0 from public.opportunity_deliveries")
  echo "$t|$line|$due|$dn"; t=$((t+1))
  [ "$due" = "0" ] && break
done
echo "total_seconds=$(echo "$(date +%s.%N) - $t0" | bc)"
echo "outcome: $(q "select string_agg(k||'='||c, ', ' order by k) from (select case
   when exists(select 1 from public.dispatch_rounds r join public.needs n on n.id=r.need_id and n.revision=r.need_revision where r.need_id=b.need_id and r.stop_reason='DISTRIBUTION_COMPLETE')
     then case when exists(select 1 from public.opportunity_deliveries o where o.need_id=b.need_id) then 'COMPLETE_WITH_RECIPIENTS' else 'COMPLETE_NO_RELEVANT_WORKER' end
   when s.need_id is null then 'LEFT_QUEUE_'||coalesce((select status from public.needs where id=b.need_id),'?')
   else 'STILL_QUEUED_'||coalesce(s.last_status,'-')||'_'||coalesce(s.last_reason,'-') end k, count(*) c
   from lab_burst b left join private.dispatch_schedule s on s.need_id=b.need_id group by 1) z")"
echo "duplicates=$(q "select count(*) from (select worker_account_id, need_id from public.opportunity_deliveries group by 1,2 having count(*)>1) z")"
q "drop table lab_burst" >/dev/null
