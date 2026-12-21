-- Synthetic registrations stand in for phones with permission. No HTTP.
create function pg_temp.phone(member_id uuid,sid uuid,key_char text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member_id,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  perform private.write_alerts(member_id,'alerts.register',jsonb_build_object('installationKey',repeat(key_char,64),
    'token','ExpoPushToken[synthetic_quiet_'||key_char||']'));
end $$;
create function pg_temp.silence(member_id uuid,hours int) returns void language plpgsql as $$
declare local_at time:=(now() at time zone 'Europe/Belgrade')::time;
begin
  update private.preferences set quiet_from=case when hours>0 then local_at-interval '1 hour' end,
    quiet_until=case when hours>0 then local_at+make_interval(hours=>hours) end where user_id=member_id;
end $$;

do $$
declare
  member_id uuid:=pg_temp.person('Nada');
  other uuid:=pg_temp.person('Marko');
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  no_device uuid; active uuid; already_read uuid; opted_out uuid; switched uuid; removed uuid;
  held_until timestamptz; job jsonb;
begin
  if exists(select from private.push_queue where state in ('READY','SENDING','CHECKING','RECEIPT')
      or quiet_since is not null) then raise exception 'Use an isolated queue'; end if;
  perform pg_temp.expect(
    private.quiet_end('2027-01-12 21:00Z','Europe/Belgrade','22:00','07:00')='2027-01-13 06:00Z'
    and private.quiet_end('2027-01-13 04:00Z','Europe/Belgrade','22:00','07:00')='2027-01-13 06:00Z'
    and private.quiet_end('2027-01-13 06:00Z','Europe/Belgrade','22:00','07:00') is null
    and private.quiet_end('2027-01-13 11:15Z','Europe/Belgrade','12:00','13:30')='2027-01-13 12:30Z'
    and private.quiet_end('2027-03-27 22:00Z','Europe/Belgrade','22:00','02:30')='2027-03-28 01:00Z'
    and private.quiet_end('2027-10-30 22:00Z','Europe/Belgrade','22:00','02:30')='2027-10-31 01:30Z',
    'inclusive start, exclusive end, midnight and both Belgrade clock changes');
  perform pg_temp.silence(member_id,8);
  no_device:=private.notify(member_id,'ACCOUNT','{}','no-device');
  insert into auth.users(id,email_confirmed_at) values(member_id,now()),(other,now());
  insert into auth.sessions(id,user_id) values(a,member_id),(b,member_id),(c,other);
  perform pg_temp.phone(member_id,a,'a');
  perform pg_temp.phone(member_id,b,'b');
  active:=private.notify(member_id,'ACCOUNT','{}','active');
  already_read:=private.notify(member_id,'ACCOUNT','{}','read');
  perform private.write_alerts(member_id,'alerts.read',jsonb_build_object('id',already_read));
  perform pg_temp.expect((private.read_alerts(member_id,'alerts.unread','{}')->>'unread')::int=2
    and (select device_id is null and quiet_since is null from private.push_queue where event_id=no_device)
    and (select d.session_id=b and q.state='SUPPRESSED' and q.reason='QUIET' and q.due_at>now()+interval '6 hours'
        and q.send_until=q.due_at+interval '1 hour' and q.attempts=0
      from private.push_queue q join private.push_devices d on d.id=q.device_id where q.event_id=active)
    and private.next_push(false) is null,'inbox now, later registration is not retroactive, one frozen device');
  select due_at into held_until from private.push_queue where event_id=active;
  perform pg_temp.silence(member_id,10);
  perform pg_temp.expect((select due_at>held_until from private.push_queue where event_id=active),
    'extension moves the pending notification');
  update private.push_queue set due_at=now()-interval '1 second' where event_id=active;
  job:=private.next_push(false);
  perform pg_temp.expect(job is null and
    (select attempts=0 and due_at>held_until from private.push_queue where event_id=active),
    'a premature check recomputes the deadline instead of sending');
  perform pg_temp.phone(member_id,a,'a');
  perform pg_temp.silence(member_id,0);
  job:=private.next_push(false);
  perform pg_temp.expect(job->>'eventId'=active::text and job->>'token'='ExpoPushToken[synthetic_quiet_b]'
    and (job->>'ttl')::int between 1 and 3600 and private.next_push(false) is null
    and (select reason='ALREADY_READ' from private.push_queue where event_id=already_read),
    'shortening releases just the unread item to its original registration');
  perform private.finish_push(job||'{"result":"RATE_LIMIT"}');
  perform pg_temp.silence(member_id,7);
  update private.push_queue set due_at=now()-interval '1 second' where event_id=active;
  job:=private.next_push(false);
  perform pg_temp.expect(job='{"skipped":true}' and (select reason='QUIET' and quiet_since is not null
    and attempts=1 and due_at>now()+interval '5 hours' from private.push_queue where event_id=active),
    'a new quiet interval intervenes between a refusal and a retry');
  perform pg_temp.silence(member_id,0);
  job:=private.next_push(false);
  perform pg_temp.expect(job->>'eventId'=active::text and job->>'token'='ExpoPushToken[synthetic_quiet_b]'
    and (select attempts=2 from private.push_queue where event_id=active),'only a confirmed refusal is retried');
  perform private.finish_push(job||'{"result":"UNCERTAIN"}');
  perform pg_temp.silence(member_id,3);
  opted_out:=private.notify(member_id,'ACCOUNT','{}','opt-out');
  update private.preferences set messages=false where user_id=member_id;
  update private.preferences set messages=true where user_id=member_id;
  switched:=private.notify(member_id,'ACCOUNT','{}','switch');
  perform pg_temp.phone(other,c,'a');
  removed:=private.notify(member_id,'ACCOUNT','{}','permission-revoked');
  perform pg_temp.phone(member_id,b,'b');
  perform private.write_alerts(member_id,'alerts.unregister',jsonb_build_object('installationKey',repeat('b',64)));
  perform pg_temp.phone(member_id,b,'b');
  perform pg_temp.silence(member_id,0);
  -- A preference change for a new registration does not touch the old one's rows.
  update private.push_queue set due_at=now() where event_id in (switched,removed);
  job:=private.next_push(false);
  perform pg_temp.expect(job is null and
    (select device_id is null and quiet_since is null from private.push_queue where event_id=opted_out)
    and (select count(*)=2 from private.push_queue where event_id in (switched,removed) and reason='DEVICE_CHANGED')
    and (select state='UNCERTAIN' from private.push_queue where event_id=active),
    'no revival after an opt-out, another owner, revoked registration or uncertain outcome');
end $$;

do $$
declare
  worker uuid:=pg_temp.person('Mila','RS',true);
  author uuid:=pg_temp.person('Vid');
  blocked uuid:=pg_temp.person('Ilija');
  sid uuid:=gen_random_uuid();
  agreed uuid:=pg_temp.pick(author,pg_temp.apply_for(worker,pg_temp.task(author)));
  kept uuid; cancelled uuid; hidden_job uuid; reminder uuid; job jsonb;
begin
  insert into auth.users(id,email_confirmed_at) values(worker,now());
  insert into auth.sessions(id,user_id) values(sid,worker);
  perform pg_temp.phone(worker,sid,'c');
  perform pg_temp.silence(worker,8);
  kept:=pg_temp.task(author);
  cancelled:=pg_temp.task(author);
  hidden_job:=pg_temp.task(blocked);
  reminder:=private.notify(worker,'REMINDER',jsonb_build_object('agreementId',agreed,
    'expiresAt',now()+interval '1 minute'),'expires');
  perform pg_temp.expect((select send_until<due_at and send_until=now()+interval '1 minute'
    from private.push_queue where event_id=reminder),'a quiet period never extends a real reminder deadline');
  update private.alert_events set expires_at=now()-interval '1 second' where id=reminder;
  perform private.write_domain(author,'tasks.cancel',jsonb_build_object('id',cancelled,'version',1,'confirm',true));
  perform private.write_domain(worker,'account.block',jsonb_build_object('userId',blocked));
  perform pg_temp.silence(worker,0);
  job:=private.next_push(false);
  perform pg_temp.expect((select e.data->>'taskId'=kept::text from private.alert_events e
      where e.id=(job->>'eventId')::uuid) and private.next_push(false) is null and
    (select count(*)=2 from private.alert_events e join private.push_queue q on q.event_id=e.id
      where e.recipient_id=worker and e.data->>'taskId' in (cancelled::text,hidden_job::text)
        and q.reason='UNAVAILABLE' and q.attempts=0)
    and (select reason='EXPIRED' from private.push_queue where event_id=reminder),
    'only the active eligible task, no expired reminder, cancelled task or blocked author');
  perform private.finish_push(job||'{"result":"UNCERTAIN"}');
  update private.preferences set tasks=false where user_id=worker;
end $$;

do $$
declare
  worker uuid:=pg_temp.person('Petar','RS',true);
  author uuid:=pg_temp.person('Vera');
  other uuid:=pg_temp.person('Rada');
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid();
  task_id uuid:=pg_temp.task(author);
  room uuid:=pg_temp.apply_for(worker,task_id);
  second_room uuid:=pg_temp.apply_for(worker,pg_temp.task(other));
  focus jsonb:=jsonb_build_object('id',room,'marker',gen_random_uuid());
  post uuid; event uuid; latest uuid; other_event uuid; seen uuid; job jsonb; stamp timestamptz;
begin
  insert into auth.users(id,email_confirmed_at) values(worker,now());
  insert into auth.sessions(id,user_id) values(a,worker),(b,worker);
  perform pg_temp.phone(worker,a,'d');
  perform pg_temp.phone(worker,b,'e');
  perform pg_temp.silence(worker,8);
  -- Synthetic history spans separate inbox groups. A live burst of this
  -- size in a few milliseconds would (correctly) trip the sender throttle.
  for i in 1..51 loop
    stamp:=now()-make_interval(mins=>52-i);
    insert into private.posts(thread_id,position,author_id,kind,text_body,created_at)
      values(room,i,author,'TEXT','Poruka',stamp) returning id into post;
    event:=private.notify(worker,'MESSAGE',jsonb_build_object('actorId',author,'threadId',room,
      'messageId',post,'taskId',task_id),'post:'||post);
    update private.alert_events set created_at=stamp where id=event;
    update private.push_queue set quiet_since=stamp where event_id=event and quiet_since is not null;
    if i=50 then latest:=event; end if;
  end loop;
  update private.threads set last_position=51 where id=room;
  update private.posts set hidden=true where id=post;
  post:=(private.write_domain(other,'messages.send',jsonb_build_object('id',second_room,'text','Dogovorimo se.'))->>'id')::uuid;
  select id into strict other_event from private.alert_events where recipient_id=worker and data->>'messageId'=post::text;
  perform pg_temp.expect((select count(distinct message_group)=51 from private.alert_events where recipient_id=worker
      and data->>'threadId'=room::text) and private.next_push(false) is null,
    'all events remain in the inbox, none ring during quiet hours');
  perform pg_temp.phone(worker,a,'d');
  perform private.write_domain(worker,'messages.focus',focus);
  perform pg_temp.silence(worker,0);
  update private.push_queue set due_at=now() where event_id=other_event;
  job:=private.next_push(false);
  perform pg_temp.expect(job->>'eventId'=other_event::text and job->>'token'='ExpoPushToken[synthetic_quiet_e]'
    and job->'summary'='{"cue":"MESSAGE"}','other thread rings once on the chosen phone without text');
  perform private.finish_push(job||'{"result":"UNCERTAIN"}');
  perform pg_temp.expect(private.next_push(false) is null and private.next_push(false) is null,
    'presence on either device silences the open conversation');
  perform pg_temp.expect((select reason='VISIBLE' from private.push_queue where event_id=latest)
    and (select count(*)=49 from private.push_queue q join private.alert_events e on e.id=q.event_id
      where e.recipient_id=worker and e.data->>'threadId'=room::text and q.reason='GROUPED')
    and (select reason='UNAVAILABLE' from private.push_queue where event_id=event),
    'fifty readable messages become one phone notification, ignoring a hidden newer post');
  perform private.write_domain(worker,'messages.leave',focus);
  update private.push_queue set due_at=now() where event_id=latest;
  job:=private.next_push(false);
  perform pg_temp.expect(job->>'eventId'=latest::text and private.next_push(false) is null,
    'leaving without reading releases only one item for this conversation');
  perform private.finish_push(job||'{"result":"UNCERTAIN"}');
  perform pg_temp.silence(worker,8);
  post:=(private.write_domain(other,'messages.send',jsonb_build_object('id',second_room,'text','Može.'))->>'id')::uuid;
  select id into strict seen from private.alert_events where recipient_id=worker and data->>'messageId'=post::text;
  perform private.write_domain(worker,'messages.seen',jsonb_build_object('id',second_room,'position',2));
  perform pg_temp.silence(worker,0);
  update private.push_queue set due_at=now() where event_id=seen;
  job:=private.next_push(false);
  perform pg_temp.expect(job is null and
    (select reason='ALREADY_READ' and attempts=0 from private.push_queue where event_id=seen),
    'reading a chat during quiet hours prevents the deferred push');
end $$;
