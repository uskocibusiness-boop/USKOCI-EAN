#!/bin/bash
# Two real backend connections choose two different applications for the LAST place of one task at the same time
# (Dopuna 7 t.11 "konkurentni izbor kandidata za poslednje slobodno mesto"). Lab only, on the synthetic load set.
# Expected: exactly one Dogovor, the other choice is refused by name, the task never covers more than it needs.
set -e
P=${LAB_DSN:-postgresql://postgres:lab@localhost:54329/postgres}
ROUNDS=${ROUNDS:-10}
pass=0
# All business triggers stay on: the synthetic tasks carry the confirmed exact place (seed.sql), so a confirmed physical
# Dogovor opens the exact address through the normal trigger, and the scenario checks that grant too.
for round in $(seq 1 $ROUNDS); do
  read -r need owner r1 h1 r2 h2 < <(psql -qAt -F' ' "$P" -c "
    select n.id, n.requester_account_id, (array_agg(r.id order by r.id))[1], (array_agg(v.content_hash order by r.id))[1],
           (array_agg(r.id order by r.id))[2], (array_agg(v.content_hash order by r.id))[2]
    from public.needs n join auth.users x on x.id=n.requester_account_id
    join public.marketplace_responses r on r.need_id=n.id and r.status='SUBMITTED'
    join public.marketplace_response_versions v on v.response_id=r.id and v.version=r.current_version
    where x.email like '%@load.uskoci.invalid' and n.status='PUBLISHED' and n.required_slots=1
      and not exists(select 1 from public.need_selections s where s.need_id=n.id)
      and private.worker_need_match_v1(n.id, r.worker_profile_id)
    group by 1,2 having count(*)>=2 order by n.id offset $round limit 1")
  claims="{\"sub\":\"$owner\",\"role\":\"authenticated\"}"
  run() { psql -qAt "$P" -c "begin; select set_config('request.jwt.claims','$claims',true); set local role authenticated;
    select public.rpc_select_response('$need',1,'$1',1,'$2','lab-race-$round-$3'); select pg_sleep(0.3); commit;" 2>&1 | grep -E "ERROR|^[0-9a-f]{8}-" | head -1; }
  run "$r1" "$h1" a > /tmp/race_a.$$ & run "$r2" "$h2" b > /tmp/race_b.$$ & wait
  a=$(cat /tmp/race_a.$$); b=$(cat /tmp/race_b.$$)
  check=$(psql -qAt "$P" -c "select (select count(*) from public.agreements where need_id='$need')||'/'||(select coalesce(sum(covered_slots),0) from public.need_selections where need_id='$need' and status='SELECTED')||'/'||(select required_slots from public.needs where id='$need')
    ||'/'||(select count(*) from public.access_grants g join public.agreements x on x.id=g.agreement_id where x.need_id='$need' and g.channel='EXACT_LOCATION' and g.status='GRANTED' and g.granted_to_account_id=x.worker_account_id)")
  echo "round $round: A=[$a] B=[$b] agreements/covered/required/exact_grants=$check"
  # exactly one call wins with the selection id, the other is refused by name
  won=0; [[ "$a" =~ ^[0-9a-f]{8}- ]] && won=$((won+1)); [[ "$b" =~ ^[0-9a-f]{8}- ]] && won=$((won+1))
  named=0; [[ "$a$b" =~ (NEED_NOT_OPEN|RESPONSE_NOT_SELECTABLE|NEED_CAPACITY) ]] && named=1
  [ "$check" = "1/1/1/1" ] && [ $won = 1 ] && [ $named = 1 ] && pass=$((pass+1))
done
rm -f /tmp/race_a.$$ /tmp/race_b.$$
echo "LAST_SLOT_RACE $pass/$ROUNDS"
