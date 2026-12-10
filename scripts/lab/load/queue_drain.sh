#!/bin/bash
# Dopuna 9 t.21: the real dispatch queue drained over many consecutive cron cycles (lab only, synthetic load set).
# Every cycle is one call of the real cron entry point private.marketplace_tick(BATCH, at) in its own transaction, as the
# DEV cron runs it every minute. The clock passed to the tick advances by one minute per cycle (simulated minutes), so the
# next waves (30 min), the back-off of tasks without candidates and the per-worker daily cap behave as in real time,
# while the cycles run back to back. Parts of the database that read the wall clock (statement_timestamp) still see the
# real time; this is a property of the measurement, recorded with the result.
# Run it on a fresh seed (seed.sql): earlier deliveries count against the per-task ceiling and the per-worker daily cap.
# Start: every queued task due now (a burst). Output per cycle: duration, processed/sent/stopped/deferred/failed, tasks
# still due, opportunity deliveries created. At the end: duplicates (same worker and task twice), tasks waiting longest.
set -e
P=${LAB_DSN:-postgresql://postgres:lab@localhost:54329/postgres}
CYCLES=${CYCLES:-240}
BATCH=${BATCH:-25}
q() { psql -qAt -F'|' "$P" -c "$1"; }
start=$(q "select date_trunc('minute', now())")
q "update private.dispatch_schedule set next_run_at = '$start'::timestamptz - interval '1 minute', locked_until = null, attempts = 0" > /dev/null
# PROFILE_BURST=0 (default): no worker profile counts as changed, the burst is only the queued tasks. PROFILE_BURST=1 keeps the
# profile requeue watermark as the seed left it (every synthetic profile looks changed: a mass profile change on top of the burst).
if [ "${PROFILE_BURST:-0}" = "0" ]; then
  q "update private.marketplace_config set value = jsonb_set(jsonb_set(value,'{after}',to_jsonb('$start'::timestamptz)),'{afterAccount}',to_jsonb('00000000-0000-0000-0000-000000000000'::uuid)) where key = 'match_v1_profile_requeue'" > /dev/null
fi
d0=$(q "select count(*) from public.opportunity_deliveries")
echo "start=$start queued=$(q "select count(*) from private.dispatch_schedule") deliveries_before=$d0 batch=$BATCH"
echo "cycle|ms|processed|sent|stopped|deferred|failed|due_after|queued_after|deliveries_new"
for c in $(seq 0 $((CYCLES-1))); do
  at="'$start'::timestamptz + interval '$c minutes'"
  line=$(q "with t as (select clock_timestamp() t0), r as (select private.marketplace_tick($BATCH, $at) j from t)
    select round(extract(epoch from clock_timestamp() - (select t0 from t)) * 1000), j#>>'{dispatch,processed}', j#>>'{dispatch,sent}',
      j#>>'{dispatch,stopped}', j#>>'{dispatch,deferred}', j#>>'{dispatch,failed}' from r")
  rest=$(q "select count(*) filter (where next_run_at <= $at), count(*) from private.dispatch_schedule")
  dn=$(q "select count(*) - $d0 from public.opportunity_deliveries")
  echo "$c|$line|$rest|$dn"
done
echo "duplicates=$(q "select count(*) from (select worker_account_id, need_id, need_revision from public.opportunity_deliveries group by worker_account_id, need_id, need_revision having count(*) > 1) z")"
echo "last_status: $(q "select string_agg(coalesce(last_status,'-')||':'||coalesce(last_reason,'-')||'='||n, ', ') from (select last_status, last_reason, count(*) n from private.dispatch_schedule group by 1,2 order by 3 desc limit 8) z")"
