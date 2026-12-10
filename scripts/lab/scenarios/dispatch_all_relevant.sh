#!/bin/bash
# Dopuna 10 t.7-11: a publication reaches EVERY relevant worker, once, and later profile changes never re-notify about it.
# Lab only, synthetic load set (seed.sql), real cron entry point private.dispatch_tick in separate transactions.
#  1. Expected recipients of N open tasks are computed BEFORE dispatching by brute force (every active worker with a confirmed
#     mode on the task's service path, no geographic prefilter): the cheap admission rule and match_detail dispatchEligible.
#  2. Only those N tasks are due; ticks run back to back until their queue rows are gone (time measured).
#  3. Delivered set must equal the expected set per task (nobody missing, nobody extra), with no worker twice.
#  4. No retroactive push: a re-queue after completion is refused by enqueue_dispatch and nobody is added.
set -e
P=${LAB_DSN:-postgresql://postgres:lab@localhost:54329/postgres}
N=${N:-40}
q() { psql -qAt -F'|' -v ON_ERROR_STOP=1 "$P" -c "$1"; }
q "drop table if exists lab_da_needs, lab_da_expected; create table lab_da_needs as
   select n.id from public.needs n join auth.users x on x.id=n.requester_account_id
    where x.email like '%@load.uskoci.invalid' and n.status='PUBLISHED'
      and not exists(select 1 from public.opportunity_deliveries o where o.need_id=n.id)
    order by md5(n.id::text) limit $N;" >/dev/null
t0=$(date +%s.%N)
q "create table lab_da_expected as
   select n.id need_id, p.account_id uid from lab_da_needs n
   cross join lateral (select private.need_service_path_categories_v1(n.id) cats) c
   join public.app_profiles p on p.kind='WORKER' and p.profile_status='ACTIVE'
    and (c.cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m where m.worker_account_id=p.account_id and m.active and m.category_id=any(c.cats)))
   where private.dispatch_cheap_candidate_admitted(n.id, p.id)
     and coalesce((private.match_detail(n.id, p.id)->>'dispatchEligible')::boolean,false);" >/dev/null
echo "expected computed in $(echo "$(date +%s.%N) - $t0" | bc) s: $(q "select count(*)||' recipients over '||count(distinct need_id)||' tasks' from lab_da_expected")"
q "update private.dispatch_schedule set next_run_at = now() + interval '1 day' where need_id not in (select id from lab_da_needs);
   update private.dispatch_schedule set next_run_at = now() - interval '1 minute', locked_until = null, attempts = 0 where need_id in (select id from lab_da_needs);" >/dev/null
t0=$(date +%s.%N); ticks=0
while [ "$(q "select count(*) from private.dispatch_schedule where need_id in (select id from lab_da_needs) and next_run_at <= now()")" != "0" ] && [ $ticks -lt 200 ]; do
  q "select private.dispatch_tick(25, now())" >/dev/null; ticks=$((ticks+1))
done
dt=$(echo "$(date +%s.%N) - $t0" | bc)
res=$(q "with d as (select need_id, worker_account_id uid from public.opportunity_deliveries where need_id in (select id from lab_da_needs))
  select (select count(*) from d)||'|'||(select count(*) from (select * from lab_da_expected except select * from d) z)||'|'||
         (select count(*) from (select * from d except select * from lab_da_expected) z)||'|'||
         (select count(*) from (select need_id, uid from d group by 1,2 having count(*)>1) z)||'|'||
         (select count(*) from public.dispatch_rounds where need_id in (select id from lab_da_needs) and stop_reason='DISTRIBUTION_COMPLETE')")
IFS='|' read -r delivered missing extra dup complete <<< "$res"
echo "ticks=$ticks time=${dt}s delivered=$delivered missing=$missing extra=$extra duplicates=$dup completed_tasks=$complete/$N"
# 4. no retroactive push
one=$(q "select need_id from public.opportunity_deliveries where need_id in (select id from lab_da_needs) group by 1 order by count(*) desc, 1 limit 1")
before=$(q "select count(*) from public.opportunity_deliveries where need_id='$one'")
q "select private.enqueue_dispatch('$one', now())" >/dev/null
requeued=$(q "select count(*) from private.dispatch_schedule where need_id='$one'")
# a re-queue after completion (a cancelled Dogovor, a reopened search, a status change) is not a new publication
for i in 1 2 3; do q "select private.dispatch_tick(25, now())" >/dev/null; done
after=$(q "select count(*) from public.opportunity_deliveries where need_id='$one'")
dupe_after=$(q "select count(*) from (select worker_account_id from public.opportunity_deliveries where need_id='$one' group by 1 having count(*)>1) z")
echo "after completion: requeue_rows=$requeued deliveries_before=$before after=$after workers_twice=$dupe_after"
q "update private.dispatch_schedule set next_run_at = now() - interval '1 minute' where need_id not in (select id from lab_da_needs);
   drop table lab_da_needs, lab_da_expected;" >/dev/null
if [ "$missing" = "0" ] && [ "$extra" = "0" ] && [ "$dup" = "0" ] && [ "$complete" = "$N" ] && [ "$requeued" = "0" ] && [ "$after" = "$before" ] && [ "$dupe_after" = "0" ] && [ "$delivered" -gt 0 ]; then
  echo "DISPATCH_ALL_RELEVANT_PASS"; else echo "DISPATCH_ALL_RELEVANT_FAIL"; exit 1; fi
