-- After tests/database/00_fixture.sql in one rollback-only local transaction.
-- The rail contains six cards. A group must not consume six places or lose
-- active agreements that used to fall outside the first six raw rows.
do $$
declare
  host uuid:=pg_temp.person('Nosilac','RS',true);
  task uuid:=pg_temp.task(host,8,'{"price":{"minor":2400000,"currency":"RSD"}}');
  names text[]:=array['Anica','Boris','Čeda','Dara','Ena','Filip','Goran','Hana'];
  workers uuid[]:='{}'; deals uuid[]:='{}';
  opts jsonb:='{"byTask":true}'; page jsonb:='{"active":true,"limit":6}';
  data jsonb; legacy jsonb; feed jsonb; cards jsonb; summary jsonb; other jsonb;
  employer uuid:=pg_temp.person('Drugi autor');
  job uuid; mine uuid; colleague uuid; one uuid;
  ties uuid[]:='{}'; expected uuid[]; seen uuid[];
begin
  perform pg_temp.expect(private.read_domain(host,'home.feed',opts)->'agreements'='[]',
    'the grouped empty rail is still an array');
  for n in 1..8 loop
    workers[n]:=pg_temp.person(names[n],'RS',true);
    if n=8 then
      deals[n]:=pg_temp.pick(host,pg_temp.apply_for(workers[n],task,1,'{"capacity":"BUSINESS"}'),
        '{"capacity":"BUSINESS"}');
    else
      deals[n]:=pg_temp.pick(host,pg_temp.apply_for(workers[n],task));
    end if;
  end loop;
  for n in 2..5 loop
    data:=jsonb_build_object('id',deals[n],'version',1,'confirm',true,'detail','Provera prikaza');
    if n=2 then perform private.write_domain(workers[n],'agreements.submit',data);
    elsif n=3 then perform private.write_domain(host,'agreements.object',data);
    elsif n=4 then perform private.write_domain(workers[n],'agreements.propose',data);
    else perform private.write_domain(host,'agreements.propose',data); end if;
  end loop;
  -- The oldest incoming proposal must count even though its individual
  -- agreement does not fit in the old rail.
  for n in 1..8 loop
    update private.agreements set agreed_at=now()-(9-n)*interval '1 hour',
      updated_at=case when n=4 then now()-interval '1 hour' else now()+n*interval '1 minute' end
      where id=deals[n];
  end loop;
  legacy:=private.read_domain(host,'home.feed','{}');
  perform pg_temp.expect(jsonb_array_length(legacy->'agreements')=6 and
    legacy->'agreements'=private.read_domain(host,'agreements.list',page)
    and legacy=private.read_domain(host,'home.feed','{"byTask":false}')
    and legacy=private.read_domain(host,'home.feed','{"byTask":"true"}')
    and legacy=private.read_domain(host,'home.feed','{"byTask":null}'),
    'old clients, false and non-booleans keep the six individual rows');
  feed:=private.read_domain(host,'home.feed',opts);
  cards:=feed->'agreements'; summary:=cards#>'{0,ownerSummary}';
  perform pg_temp.expect((feed-'agreements')=(legacy-'agreements')
    and cards=private.read_domain(host,'agreements.list',page||opts)
    and jsonb_array_length(cards)=1 and cards#>>'{0,id}'=task::text
    and (cards#>>'{0,updatedAt}')::timestamptz=now()+interval '8 minutes'
    and cards#>'{0,task}' @> '{"amount":2400000,"basis":"TOTAL"}'
    and summary @> '{"count":8,"covers":8,"problem":true,"waiting":true,"reviewUntil":null}'
    and (summary->>'actionUntil')::timestamptz=(select cancel_until from private.agreements where id=deals[4])
    and jsonb_array_length(summary->'people')=3
    and not (cards->0 ?| array['person','amount','capacity','applicationId','state','exactPlaces']),
    'all eight members, public price, owner alerts and latest stamp survive before the cap');
  other:=private.read_domain(host,'agreements.list',jsonb_build_object('taskId',task));
  perform pg_temp.expect(jsonb_array_length(other)=8 and other @> jsonb_build_array(
    jsonb_build_object('id',deals[2],'state','AWAITING'),
    jsonb_build_object('id',deals[4],'state','CANCEL_PENDING','cancelByMe',false)),
    'the task tab still opens each pending decision separately');
  for n in 1..8 loop
    other:=private.read_domain(workers[n],'home.feed',opts)->'agreements';
    perform pg_temp.expect(jsonb_array_length(other)=1
      and other=private.read_domain(workers[n],'agreements.list',page)
      and other#>>'{0,id}'=deals[n]::text and other#>>'{0,owner}'='false'
      and other#>>'{0,amount}'='300000' and (other->0 ? 'applicationId')
      and not (other->0 ? 'ownerSummary')
      and not exists(select from unnest(deals) d(id) where d.id<>deals[n] and strpos(other::text,d.id::text)>0)
      and not exists(select from unnest(workers) w(id) where w.id<>workers[n] and strpos(other::text,w.id::text)>0),
      'worker has the same personal agreement, destination, price and counterparty as before');
  end loop;

  -- One actor works on a second task. A co-worker's newer event does not
  -- rank this actor's row or supply its amount, status or destination.
  job:=pg_temp.task(employer,2);
  mine:=pg_temp.pick(employer,pg_temp.apply_for(host,job));
  colleague:=pg_temp.pick(employer,pg_temp.apply_for(workers[1],job));
  update private.agreements set updated_at=case when id=mine then now()+interval '30 seconds'
    else now()+interval '2 hours' end where id in (mine,colleague);
  for n in 1..5 loop
    job:=pg_temp.task(host);
    one:=pg_temp.pick(host,pg_temp.apply_for(workers[8],job));
    update private.agreements set updated_at=now() where id=one;
    ties:=array_append(ties,job);
  end loop;
  cards:=private.read_domain(host,'home.feed',opts)->'agreements';
  expected:=array[task] || array(select job_id from private.agreements where id=mine)
    || array(select id from unnest(ties) t(id) order by id desc limit 4);
  select array_agg((e->>'taskId')::uuid order by pos) into seen
    from jsonb_array_elements(cards) with ordinality r(e,pos);
  perform pg_temp.expect(seen=expected and jsonb_array_length(cards)=6
    and cards#>'{0,ownerSummary}'=summary and cards#>>'{1,id}'=mine::text
    and cards->1=private.read_domain(host,'agreements.list','{"role":"WORKER"}')->0
    and strpos(cards::text,colleague::text)=0,
    'a group, my worker row and four same-title tasks in 172 order, with no co-worker row');
  for n in 2..5 loop
    other:=private.read_domain(host,'agreements.list',jsonb_build_object('taskId',seen[n+1]));
    perform pg_temp.expect(cards->n=other->0 and not (cards->n ? 'ownerSummary'),
      'a single owner agreement keeps its original agreement id and individual actions');
  end loop;
  data:='{"byTask":true,"limit":1,"active":false,"role":"WORKER","state":"DONE","query":"zzz","fromDate":"x","before":"2020-01-01"}';
  perform pg_temp.expect(cards=private.read_domain(host,'home.feed',data||jsonb_build_object('taskId',task))->'agreements',
    'home forwards no filters, cursor or page override from the caller');
  update private.agreements set cancel_until=now()-interval '1 second' where id=deals[4];
  perform pg_temp.expect(private.read_domain(host,'home.feed',opts)#>'{agreements,0,ownerSummary}' @>
    '{"waiting":true,"problem":true,"actionUntil":null}',
    'an expired incoming and a live outgoing proposal do not hide another member awaiting confirmation');
end $$;

-- Count active agreements, not seats. The history tab remains separate.
do $$
declare
  host uuid:=pg_temp.person('Objavljivač');
  team uuid:=pg_temp.person('Tim','RS',true);
  second_worker uuid:=pg_temp.person('Izvršilac','RS',true);
  task uuid:=pg_temp.task(host,3);
  one uuid:=pg_temp.pick(host,pg_temp.apply_for(team,task,2));
  two uuid; data jsonb; cards jsonb; opts jsonb:='{"byTask":true}';
begin
  cards:=private.read_domain(host,'home.feed',opts)->'agreements';
  perform pg_temp.expect(cards=private.read_domain(host,'agreements.list','{}')
    and cards#>>'{0,id}'=one::text and cards#>>'{0,covers}'='2',
    'one agreement for two people opens directly');
  two:=pg_temp.pick(host,pg_temp.apply_for(second_worker,task));
  perform pg_temp.expect(private.read_domain(host,'home.feed',opts)#>'{agreements,0,ownerSummary}'
    @> '{"count":2,"covers":3}','two active agreements form one group');
  data:=jsonb_build_object('id',one,'version',1,'confirm',true,'detail','Provera prikaza');
  perform private.write_domain(team,'agreements.submit',data);
  perform private.write_domain(second_worker,'agreements.cancel',data||jsonb_build_object('id',two));
  update private.agreements set updated_at=now()+interval '1 hour' where id=two;
  cards:=private.read_domain(host,'home.feed',opts)->'agreements';
  perform pg_temp.expect(jsonb_array_length(cards)=1 and cards=private.read_domain(host,'agreements.list','{}')
    and cards#>>'{0,id}'=one::text and cards#>>'{0,state}'='AWAITING'
    and private.read_domain(host,'agreements.list',opts)#>>'{0,ownerSummary,count}'='1',
    'the remaining confirmation is directly reachable, even with a more recent cancelled member');
  perform private.write_domain(host,'agreements.confirm',data||'{"version":2}');
  perform pg_temp.expect(private.read_domain(host,'home.feed',opts)->'agreements'='[]'
    and jsonb_array_length(private.read_domain(host,'agreements.list','{"active":false}'))=2,
    'done and cancelled agreements remain in history only');
end $$;
