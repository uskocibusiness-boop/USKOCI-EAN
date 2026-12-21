-- The existing runner supplies synthetic users and rolls back all writes.
create function pg_temp.decide(actor uuid,deal uuid,action text) returns void language sql as $$
  select private.write_domain(actor,'agreements.'||action,jsonb_build_object(
    'id',deal,'confirm',true,'version',(select version from private.agreements where id=deal),
    'detail',case when action in ('cancel','object') then 'Promena termina' end))
$$;
create function pg_temp.deal(actor uuid,id uuid) returns jsonb language sql as $$
  select private.read_domain(actor,'agreements.get',jsonb_build_object('id',id))
$$;
create function pg_temp.check_signal(actor uuid,deal uuid,previous bigint) returns void language sql as $$
  select pg_temp.expect((select revision=previous+1 and topic='agreements' and ref=deal
    from public.changes where user_id=actor),'one refresh, referencing only this worker''s own agreement')
$$;

do $$
declare
  host uuid:=pg_temp.person('Autor');
  first_worker uuid:=pg_temp.person('Ana','RS',true);
  second_worker uuid:=pg_temp.person('Iva','RS',true);
  third_worker uuid:=pg_temp.person('Ivan','RS',true);
  fourth_worker uuid:=pg_temp.person('Tim','RS',true);
  candidate uuid:=pg_temp.person('Mina','RS',true);
  job uuid:=pg_temp.task(host,6);
  room jsonb:=jsonb_build_object('id',job);
  a uuid:=pg_temp.pick(host,pg_temp.apply_for(first_worker,job,2));
  next_app uuid:=pg_temp.apply_for(second_worker,job);
  pending uuid:=pg_temp.apply_for(candidate,job);
  b uuid; c uuid; d uuid;
  previous bigint; outsider bigint; other bigint; events integer; data jsonb;
begin
  perform pg_temp.expect(pg_temp.deal(first_worker,a)->'hasGroup'='false','a team is still only one participant');
  select revision into previous from public.changes where user_id=first_worker;
  select revision into outsider from public.changes where user_id=candidate;
  select count(*) into events from private.alert_events where recipient_id=first_worker;
  b:=pg_temp.pick(host,next_app);
  perform pg_temp.expect(pg_temp.deal(first_worker,a)->'hasGroup'='true','the second worker opens group access');
  perform pg_temp.check_signal(first_worker,a,previous);
  perform pg_temp.expect((select revision=outsider from public.changes where user_id=candidate)
    and (select count(*)=events from private.alert_events where recipient_id=first_worker),
    'a pending worker learns nothing and the first gets no extra notification');
  data:=private.read_domain(first_worker,'messages.thread',room);
  perform pg_temp.expect(data->'writable'='true' and jsonb_array_length(data->'members')=3,
    'the owner and both selected workers can chat');

  -- An empty group no longer exists for the remaining participant.
  perform pg_temp.decide(second_worker,b,'cancel');
  perform pg_temp.check_signal(first_worker,a,previous+1);
  perform pg_temp.expect(pg_temp.deal(first_worker,a)->'hasGroup'='false','empty group closes after departure');
  begin perform private.read_domain(first_worker,'messages.thread',room); raise exception 'empty group still readable';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;

  -- A new group can form without reviving a former participant.
  select revision into outsider from public.changes where user_id=second_worker;
  c:=pg_temp.pick(host,pg_temp.apply_for(third_worker,job));
  perform pg_temp.check_signal(first_worker,a,previous+2);
  select revision into other from public.changes where user_id=third_worker;
  d:=pg_temp.pick(host,pg_temp.apply_for(fourth_worker,job));
  perform pg_temp.check_signal(first_worker,a,previous+3);
  perform pg_temp.check_signal(third_worker,c,other);
  perform pg_temp.expect((select revision=outsider from public.changes where user_id=second_worker),
    'a previously cancelled worker does not receive membership refreshes');
  perform private.write_domain(host,'messages.send',room||'{"text":"Vidimo se u ponedeljak."}');
  select revision into previous from public.changes where user_id=first_worker;
  select revision into other from public.changes where user_id=fourth_worker;
  perform pg_temp.decide(third_worker,c,'cancel');
  perform pg_temp.check_signal(first_worker,a,previous);
  perform pg_temp.check_signal(fourth_worker,d,other);
  data:=private.read_domain(first_worker,'messages.thread',room);
  perform pg_temp.expect(data->'writable'='true' and jsonb_array_length(data->'members')=3
    and jsonb_array_length(data->'posts')=1,'two workers remain, so the group stays writable');
  begin perform private.read_domain(third_worker,'messages.thread',room); raise exception 'cancelled group access';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;

  perform pg_temp.decide(fourth_worker,d,'submit');
  perform pg_temp.expect((select revision=previous+1 from public.changes where user_id=first_worker),
    'submission alone does not change group membership');
  perform pg_temp.decide(host,d,'confirm');
  perform pg_temp.check_signal(first_worker,a,previous+1);
  data:=private.read_domain(first_worker,'messages.thread',room);
  perform pg_temp.expect(pg_temp.deal(first_worker,a)->'hasGroup'='true' and data->'writable'='false'
    and jsonb_array_length(data->'posts')=1,'one worker remains with read-only history');
  perform pg_temp.decide(first_worker,a,'submit');
  perform pg_temp.decide(host,a,'confirm');
  data:=private.read_domain(fourth_worker,'messages.thread',room);
  perform pg_temp.expect(data->'writable'='false' and jsonb_array_length(data->'posts')=1,
    'completion keeps the permitted group history even after the final worker leaves');
  begin perform private.write_domain(first_worker,'messages.send',room||'{"text":"Još jedna poruka"}');
    raise exception 'read-only group accepted a post';
  exception when raise_exception then if sqlerrm<>'CHAT_CLOSED' then raise; end if; end;
end $$;

-- A personal refresh cannot be used as a membership notice for a blocked
-- account. The two direct participants still receive their ordinary signals.
do $$
declare
  host uuid:=pg_temp.person('Autor');
  former uuid:=pg_temp.person('Luka','RS',true);
  second_worker uuid:=pg_temp.person('Ana','RS',true);
  job uuid:=pg_temp.task(host,3);
  a uuid:=pg_temp.pick(host,pg_temp.apply_for(former,job));
  offer uuid:=pg_temp.apply_for(second_worker,job);
  previous bigint;
begin
  perform private.write_domain(host,'account.block',jsonb_build_object('userId',former));
  select revision into previous from public.changes where user_id=former;
  perform pg_temp.pick(host,offer);
  perform pg_temp.expect((select revision=previous from public.changes where user_id=former)
    and pg_temp.deal(former,a) @> '{"restricted":true,"hasGroup":false}',
    'a blocked participant receives neither a refresh nor access to the group');
  perform pg_temp.expect(not exists(select from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r,'private.refresh_group_members(private.agreements)','EXECUTE')),
    'client roles cannot generate membership refreshes');
end $$;

-- No changes to time policy. Expiry is enforced by the write even before
-- maintenance catches up with a previously fetched view.
do $$
declare
  host uuid:=pg_temp.person('Autor');
  worker uuid:=pg_temp.person('Iva','RS',true);
  later uuid:=pg_temp.person('Anja','RS',true);
  task uuid; deal uuid; app uuid; snapshot jsonb; quoted jsonb;
  prior text; op text; fixed boolean;
begin
  foreach prior in array array['ACTIVE','PROBLEM'] loop
    deal:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host)));
    if prior='PROBLEM' then perform pg_temp.decide(worker,deal,'object'); end if;
    perform pg_temp.decide(worker,deal,'propose');
    snapshot:=pg_temp.deal(host,deal);
    perform pg_temp.expect(snapshot->>'state'='CANCEL_PENDING' and (snapshot->>'cancelUntil')::timestamptz>now()
      and (select cancel_until=cancel_at+interval '48 hours' from private.agreements where id=deal),
      'the proposal is a 48-hour decision');
    update private.agreements set cancel_at=now()-interval '48 hours',cancel_until=now() where id=deal;
    snapshot:=pg_temp.deal(host,deal);
    perform pg_temp.expect(snapshot->>'state'='CANCEL_PENDING' and (snapshot->>'cancelUntil')::timestamptz<=now(),
      'the deadline is available to the client even before the maintenance tick');
    foreach op in array array['accept','decline','retract'] loop
      begin
        perform pg_temp.decide(case when op='retract' then worker else host end,deal,op);
        raise exception 'a stale cancellation decision was accepted';
      exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
    end loop;
    perform private.advance_work();
    perform private.advance_work();
    perform pg_temp.expect((select state=prior and cancel_until is null and version=(snapshot->>'version')::int+1
      from private.agreements where id=deal) and (select count(*)=1 from private.agreement_events
      where agreement_id=deal and kind='CANCEL_EXPIRED'),'expiry restores the right prior state exactly once');
  end loop;

  foreach fixed in array array[true,false] loop
    task:=pg_temp.task(host,1,jsonb_build_object('schedule',case when fixed then jsonb_build_object(
      'kind','FIXED_WINDOW','startsAt',now()+interval '1 day','endsAt',now()+interval '25 hours')
      else jsonb_build_object('kind','FLEXIBLE','endsAt',now()+interval '1 day') end));
    app:=pg_temp.apply_for(worker,task);
    snapshot:=private.read_domain(later,'tasks.get',jsonb_build_object('id',task));
    quoted:=jsonb_build_object('taskId',task,'taskVersion',snapshot->'version','covers',1,
      'amount',snapshot#>'{slotPrices,0}','minimum',snapshot#>'{minimumPrices,0}',
      'currency',snapshot->'currency','basis','TOTAL','capacity','PRIVATE');
    perform pg_temp.expect(snapshot->>'state'='OPEN' and (snapshot->>'closesAt')::timestamptz=now()+interval '1 day',
      'fixed applications close at start, flexible applications at the end');
    -- A transaction started in time can obtain the job lock too late.
    -- Keep now() before the cutoff and the actual write clock after it.
    if fixed then update private.jobs set starts_at=clock_timestamp() where id=task;
    else update private.jobs set ends_at=clock_timestamp() where id=task; end if;
    perform pg_temp.expect((select private.is_open(j) and closes_at<=clock_timestamp()
      from private.jobs j where id=task),'transaction snapshot still permits the old view');
    begin perform private.write_domain(later,'applications.apply',quoted); raise exception 'missed cutoff after lock';
    exception when raise_exception then if sqlerrm<>'CLOSED' then raise; end if; end;
    begin perform pg_temp.pick(host,app); raise exception 'selection missed cutoff after lock';
    exception when raise_exception then if sqlerrm<>'CLOSED' then raise; end if; end;
    if fixed then update private.jobs set starts_at=now() where id=task;
    else update private.jobs set ends_at=now() where id=task; end if;
    perform pg_temp.expect((select state='OPEN' and not private.is_open(j) and closes_at=now()
      from private.jobs j where id=task),'persisted state alone cannot authorize a late application');
    begin perform private.write_domain(later,'applications.apply',quoted); raise exception 'late application';
    exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
    perform pg_temp.expect(not exists(select from private.applications where job_id=task and worker_id=later)
      and private.read_domain(host,'applications.get',jsonb_build_object('id',app))
        @> '{"selectionStatus":"EXPIRED","selectionAmount":null}','no late insert, and pending approvals are closed');
    begin perform pg_temp.pick(host,app,'{"amount":100001}'); raise exception 'late selection';
    exception when raise_exception then if sqlerrm<>'CLOSED' then raise; end if; end;
  end loop;
end $$;
