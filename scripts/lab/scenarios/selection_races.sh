#!/bin/bash
# Dopuna 9 t.15: concurrent selection edges on the synthetic load set, two real backend connections each, every business
# trigger on (the synthetic tasks carry a confirmed exact place, seed.sql). Lab only. For each pair of calls it checks both
# outcomes and the resulting rows, not only the number of Dogovori:
#   RETRY   the same selection sent twice with the same client request id (a network retry) -> one selection, one Dogovor,
#           both calls answer with the same id.
#   WITHDRAW the owner selects an application while its worker withdraws it -> exactly one of the two succeeds; a withdrawn
#           application never becomes a Dogovor, a selected one is not withdrawn.
#   CLOSE   on a task for two people with one Dogovor, the owner closes the remaining search while selecting the second
#           application from another connection -> either 2/2 covered and the close refused, or the search closed and the
#           selection refused; never a closed search with a new Dogovor.
# REMOTE and mixed applications are not part of the synthetic set (no REMOTE handoff, REMOTE worker modes or REMOTE
# bindings), so they are not simulated here by bypassing the checks; that variant stays open.
# Every confirmed physical Dogovor must hold exactly one EXACT_LOCATION grant to its worker.
set -e
P=${LAB_DSN:-postgresql://postgres:lab@localhost:54329/postgres}
ROUNDS=${ROUNDS:-5}
pass=0; total=0
q() { psql -qAt -F' ' "$P" -c "$1"; }
as() { # $1 account, $2 sql; prints the first result or the error name
  psql -qAt "$P" -c "begin; select null from set_config('request.jwt.claims','{\"sub\":\"$1\",\"role\":\"authenticated\"}',true);
set local role authenticated; $2; select pg_sleep(0.3); commit;" 2>&1 | grep -E "ERROR|^[0-9a-f]{8}-|^\{" | head -1 | sed -E 's/^.*ERROR: +//'; }
pick() { # $1 required slots, $2 offset: a published task with >=2 matching submitted applications and no selection
  q "select n.id, n.requester_account_id, n.revision, (array_agg(r.id order by r.id))[1], (array_agg(v.content_hash order by r.id))[1],
        (array_agg(r.worker_account_id order by r.id))[1], (array_agg(r.id order by r.id))[2], (array_agg(v.content_hash order by r.id))[2]
     from public.needs n join auth.users x on x.id=n.requester_account_id
     join public.marketplace_responses r on r.need_id=n.id and r.status='SUBMITTED'
     join public.marketplace_response_versions v on v.response_id=r.id and v.version=r.current_version
     where x.email like '%@load.uskoci.invalid' and n.status='PUBLISHED' and n.required_slots=$1 and n.execution_location_mode='STATIONARY'
       and not exists(select 1 from public.need_selections s where s.need_id=n.id)
       and private.worker_need_match_v1(n.id, r.worker_profile_id)
     group by 1,2,3 having count(*)>=2 order by md5(n.id::text) offset $2 limit 1"; }
grants_ok() { # every confirmed physical Dogovor of the task has exactly one exact-place grant to its worker
  q "select bool_and((select count(*) from public.access_grants g where g.agreement_id=a.id and g.channel='EXACT_LOCATION'
       and g.status='GRANTED' and g.granted_to_account_id=a.worker_account_id)=1) is not false
     from public.agreements a where a.need_id='$1' and a.status='CONFIRMED'"; }
ok() { total=$((total+1)); if [ "$1" = "1" ]; then pass=$((pass+1)); echo "PASS $2"; else echo "FAIL $2"; fi; }
sel() { echo "select public.rpc_select_response('$1',$2,'$3',1,'$4','$5')"; }

for round in $(seq 1 $ROUNDS); do
  # RETRY
  read -r need owner rev r1 h1 w1 r2 h2 < <(pick 1 $((round*3)))
  key="lab-retry-$round-$RANDOM"
  as "$owner" "$(sel $need $rev $r1 $h1 $key)" > /tmp/sr_a.$$ & as "$owner" "$(sel $need $rev $r1 $h1 $key)" > /tmp/sr_b.$$ & wait
  a=$(cat /tmp/sr_a.$$); b=$(cat /tmp/sr_b.$$)
  st=$(q "select count(*)||'/'||(select count(*) from public.agreements where need_id='$need') from public.need_selections where need_id='$need'")
  g=$(grants_ok $need)
  ok "$([ "$a" = "$b" ] && [ "$st" = "1/1" ] && [ "$g" = "t" ] && echo 1)" "RETRY  A=[$a] B=[$b] selections/agreements=$st grants=$g"

  # WITHDRAW
  read -r need owner rev r1 h1 w1 r2 h2 < <(pick 1 $((round*3+1)))
  as "$owner" "$(sel $need $rev $r1 $h1 lab-ws-$round-$RANDOM)" > /tmp/sr_a.$$ &
  as "$w1" "select public.rpc_withdraw_response('$r1',$rev,1,'lab-ww-$round-$RANDOM')::text" > /tmp/sr_b.$$ & wait
  a=$(cat /tmp/sr_a.$$); b=$(cat /tmp/sr_b.$$)
  st=$(q "select status||'/'||(select count(*) from public.agreements where need_id='$need') from public.marketplace_responses where id='$r1'")
  g=$(grants_ok $need)
  good=0
  case "$st" in "SELECTED/1") [[ "$b" != \{* ]] && good=1;; "WITHDRAWN/0") [[ "$a" != [0-9a-f]* ]] && good=1;; esac
  ok "$([ $good = 1 ] && [ "$g" = "t" ] && echo 1)" "WITHDRAW select=[$a] withdraw=[${b:0:60}] response/agreements=$st grants=$g"

  # CLOSE
  read -r need owner rev r1 h1 w1 r2 h2 < <(pick 2 $((round*3+2)))
  if [ -n "$need" ]; then
    as "$owner" "$(sel $need $rev $r1 $h1 lab-c1-$round-$RANDOM)" > /dev/null
    rev=$(q "select revision from public.needs where id='$need'")
    as "$owner" "$(sel $need $rev $r2 $h2 lab-c2-$round-$RANDOM)" > /tmp/sr_a.$$ &
    as "$owner" "select public.rpc_close_remaining_search('$need',$rev,'lab-cc-$round-$RANDOM')::text" > /tmp/sr_b.$$ & wait
    a=$(cat /tmp/sr_a.$$); b=$(cat /tmp/sr_b.$$)
    st=$(q "select (select count(*) from public.agreements where need_id='$need')||'/'||(remaining_search_closed_at is not null) from public.needs where id='$need'")
    g=$(grants_ok $need)
    good=0
    case "$st" in "2/false") [[ "$b" != \{* ]] && good=1;; "1/true") [[ "$a" != [0-9a-f]* ]] && good=1;; esac
    ok "$([ $good = 1 ] && [ "$g" = "t" ] && echo 1)" "CLOSE  select=[$a] close=[${b:0:60}] agreements/closed=$st grants=$g"
  fi
done

rm -f /tmp/sr_a.$$ /tmp/sr_b.$$
echo "SELECTION_RACES $pass/$total"
