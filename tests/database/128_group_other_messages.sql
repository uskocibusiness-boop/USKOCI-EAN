-- The event is already present when its delivery row is inserted.
-- A conflict on that same row must not suppress the only notification.
do $group$
declare
  worker uuid:=pg_temp.person('Iva','RS',true);
  author uuid:=pg_temp.person('Marko');
  room uuid:=pg_temp.apply_for(worker,pg_temp.task(author));
  sid uuid:=gen_random_uuid();
  sent uuid;
  first_job private.push_queue;
  next_job private.push_queue;
begin
  insert into auth.users(id,email_confirmed_at) values(worker,now());
  insert into auth.sessions(id,user_id) values(sid,worker);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',worker,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  perform private.write_alerts(worker,'alerts.register',jsonb_build_object('installationKey',repeat('f',64),
    'token','ExpoPushToken[synthetic_group_retry]'));

  sent:=(private.write_domain(author,'messages.send',jsonb_build_object('id',room,'text','Prva poruka'))->>'id')::uuid;
  select q.* into strict first_job from private.push_queue q join private.alert_events e on e.id=q.event_id
    where e.recipient_id=worker and e.data->>'messageId'=sent::text;
  perform pg_temp.expect(first_job.state='READY','New message has one pending delivery');
  insert into private.push_queue select (first_job).* on conflict (event_id) do nothing;
  perform pg_temp.expect((select q is not distinct from first_job from private.push_queue q where q.event_id=first_job.event_id),
    'Retry leaves the existing message delivery untouched');

  sent:=(private.write_domain(author,'messages.send',jsonb_build_object('id',room,'text','Druga poruka'))->>'id')::uuid;
  select q.* into strict next_job from private.push_queue q join private.alert_events e on e.id=q.event_id
    where e.recipient_id=worker and e.data->>'messageId'=sent::text;
  perform pg_temp.expect(next_job.event_id<>first_job.event_id and next_job.state='READY'
    and next_job.due_at=first_job.due_at and (select q.state='SUPPRESSED' and q.reason='GROUPED'
      from private.push_queue q where q.event_id=first_job.event_id),
    'A distinct unread message still inherits the first delivery time');
  perform pg_temp.expect((select count(*)=2 from private.alert_events e
    where e.recipient_id=worker and e.kind='MESSAGE' and e.data->>'threadId'=room::text and e.read_at is null),
    'Grouping does not remove either unread inbox event');
end $group$;
