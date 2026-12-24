-- Synthetic accounts only. 00_fixture.sql and ROLLBACK are supplied by the runner.
do $$
declare
  host uuid:=pg_temp.person('Autor');
  muted uuid:=pg_temp.person('Una','RS',true);
  workers uuid[]; before bigint[]; jid uuid; worker uuid;
  page jsonb; details jsonb; event_id uuid; revision_before bigint;
begin
  update private.preferences set tasks=false where user_id=muted;
  select array_agg(pg_temp.person('Učesnik '||n,'RS',true)) into workers from generate_series(1,7) n;
  select array_agg(revision order by user_id) into before from public.changes where user_id=any(workers);
  jid:=pg_temp.task(host);
  perform pg_temp.expect((select count(*)=4 from private.publication_matches
    where job_id=jid and processed_at is not null),'four immediate matches');
  perform pg_temp.expect(private.dispatch_job_matches(jid,2)=2,'bounded continuation');
  perform pg_temp.expect(private.dispatch_job_matches(jid,100)=1,'final recipient');
  perform pg_temp.expect(private.dispatch_job_matches(jid,100)=0,'no repeated delivery');
  perform pg_temp.expect((select count(*)=7 and bool_and(topic='tasks' and ref=jid)
    and array_agg(revision-1 order by user_id)=before from public.changes where user_id=any(workers)),
    'one task revision per recipient across immediate and continued dispatch');
  perform pg_temp.expect((select count(*)=7 and count(distinct e.recipient_id)=7
    and bool_and(e.recipient_id=any(workers) and q.reason='NO_DEVICE')
    from private.alert_events e join private.push_queue q on q.event_id=e.id
    where e.kind='TASK_MATCH' and e.data->>'taskId'=jid::text),'one queue decision per consenting recipient');

  foreach worker in array array_append(workers,muted) loop
    page:=private.read_domain(worker,'tasks.search',jsonb_build_object(
      'mode','ALL','forMe',true,'map',true,'ids',array[jid]));
    perform pg_temp.expect(page->>'total'='1' and page->>'onSite'='1'
      and page#>>'{items,0,id}'=jid::text and page#>>'{pins,0,id}'=jid::text
      and private.read_domain(worker,'home.feed','{}')->'suggestions'
        @> jsonb_build_array(jsonb_build_object('id',jid)),'home, personal list and map agree, even when muted');
    page:=private.read_domain(worker,'alerts.list','{}');
    if worker=muted then
      perform pg_temp.expect(page->>'unread'='0' and page->'items'='[]','no alert for a muted worker');
    else
      perform pg_temp.expect(page->>'unread'='1' and page#>>'{items,0,kind}'='TASK_MATCH'
        and private.read_domain(worker,'alerts.open',jsonb_build_object('id',page#>>'{items,0,id}'))->'data'
          =jsonb_build_object('taskId',jid),'one authorized inbox item opens this task only');
    end if;
  end loop;

  worker:=workers[1];
  select revision into strict revision_before from public.changes where user_id=worker;
  details:=jsonb_build_object('actorId',host,'taskId',jid);
  event_id:=private.notify(worker,'TASK_MATCH',details,'independent');
  perform pg_temp.expect((select topic='alerts' and ref=event_id and revision=revision_before+1
    from public.changes where user_id=worker),'standalone notification keeps its own revision');
  event_id:=private.notify(worker,'TASK_MATCH',details,'unrelated',gen_random_uuid());
  perform pg_temp.expect((select topic='alerts' and ref=event_id and revision=revision_before+2
    from public.changes where user_id=worker),'another task cannot cover this notification');
end $$;

-- A connection returning late must not make an already expired task ring.
-- Everything below uses the local queue and a synthetic registration.
do $$
declare
  author uuid:=pg_temp.person('Autor roka'); worker uuid:=pg_temp.person('Ana','RS',true);
  sid uuid:=gen_random_uuid();
  local_now time:=(now() at time zone 'Europe/Belgrade')::time;
  instant uuid; held uuid; cancelled uuid; expired uuid; attempt jsonb; page jsonb;
  stale jsonb; action text;
begin
  if exists(select from private.push_queue where state in ('READY','SENDING','CHECKING','RECEIPT')
      or quiet_since is not null) then raise exception 'Use an isolated queue'; end if;
  insert into auth.users(id,email_confirmed_at) values(worker,now());
  insert into auth.sessions(id,user_id) values(sid,worker);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',worker,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  perform private.write_alerts(worker,'alerts.register',jsonb_build_object('installationKey',repeat('a',64),
    'token','ExpoPushToken[synthetic_cutoff_example]'));
  instant:=pg_temp.task(author,1,jsonb_build_object('schedule',
    jsonb_build_object('kind','FIXED_WINDOW','startsAt',now()+interval '120 seconds')));
  perform private.dispatch_job_matches(instant,100);
  attempt:=private.next_push(false);
  perform pg_temp.expect((attempt->>'ttl')::int between 1 and 120 and attempt->'summary'='{"cue":"TASK_MATCH"}'
    and (select q.send_until=e.expires_at and q.send_until=now()+interval '120 seconds'
      and private.read_domain(worker,'alerts.open',jsonb_build_object('id',e.id))->'data'=jsonb_build_object('taskId',instant)
      from private.alert_events e join private.push_queue q on q.event_id=e.id
      where e.id=(attempt->>'eventId')::uuid),'transport TTL is capped at start and no extra route data is exposed');
  perform private.finish_push(attempt||'{"result":"UNCERTAIN"}');

  update private.preferences set quiet_from=local_now-interval '1 hour',
    quiet_until=local_now+interval '2 hours' where user_id=worker;
  held:=pg_temp.task(author,1,jsonb_build_object('schedule',
    jsonb_build_object('kind','FLEXIBLE','endsAt',now()+interval '5 minutes')));
  cancelled:=pg_temp.task(author);
  expired:=pg_temp.task(author,1,jsonb_build_object('schedule',
    jsonb_build_object('kind','FLEXIBLE','endsAt',now()+interval '30 minutes')));
  perform private.dispatch_job_matches(held,100);
  perform private.dispatch_job_matches(cancelled,100);
  perform private.dispatch_job_matches(expired,100);
  perform pg_temp.expect((select q.reason='QUIET' and q.send_until=now()+interval '5 minutes' and q.send_until<q.due_at
    from private.alert_events e join private.push_queue q on q.event_id=e.id
    where e.recipient_id=worker and e.data->>'taskId'=held::text),'quiet hours cannot extend a flexible deadline');
  perform private.write_domain(author,'tasks.cancel',jsonb_build_object('id',cancelled,'version',1,'confirm',true));
  update private.jobs set ends_at=now() where id=expired;
  -- The user can still have the old screen open or tap a delivered alert.
  for stale in select jsonb_build_object('id',e.id) from private.alert_events e
    where e.recipient_id=worker and e.data->>'taskId' in (cancelled::text,expired::text)
  loop
    foreach action in array array['alerts.open','alerts.read','alerts.readAll'] loop
      begin
        if action='alerts.open' then perform private.read_domain(worker,action,stale);
        else perform private.write_domain(worker,action,stale); end if;
        raise exception 'Stale event accepted for %',action;
      exception when raise_exception then
        if sqlerrm<>'UNAVAILABLE' then raise; end if;
      end;
    end loop;
  end loop;
  perform pg_temp.expect(private.read_domain(worker,'alerts.unread','{}')->>'unread'='2',
    'stale read-all preserves the two valid recommendations');
  update private.preferences set quiet_from=null,quiet_until=null where user_id=worker;
  attempt:=private.next_push(false);
  perform pg_temp.expect((attempt->>'ttl')::int between 1 and 300 and private.next_push(false) is null
    and (select e.data->>'taskId'=held::text from private.alert_events e where e.id=(attempt->>'eventId')::uuid)
    and (select count(*)=2 and bool_and(not private.alert_visible(x) and y.attempts=0)
      from private.alert_events x join private.push_queue y on y.event_id=x.id
      where x.recipient_id=worker and x.data->>'taskId' in (cancelled::text,expired::text)),
    'ending quiet hours early releases the valid task only, still within its window');
  page:=private.read_domain(worker,'tasks.search',jsonb_build_object('forMe',true,'map',true,'ids',array[cancelled,expired]));
  perform pg_temp.expect(page @> '{"items":[],"total":0,"pins":[],"onSite":0}'
    and not exists(select from jsonb_array_elements(private.read_domain(worker,'home.feed','{}')->'suggestions') z
      where z->>'id' in (cancelled::text,expired::text)),'no cancelled or expired jobs on home, personal list or map');
end $$;
