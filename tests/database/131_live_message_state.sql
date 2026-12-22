-- One connection can serve several devices and accounts in succession.
-- Only the query plan may be reused. Device and account state must stay live.
do $state$
declare
  host uuid := pg_temp.person('Ana');
  worker uuid := pg_temp.person('Dušan','RS',true);
  room uuid := pg_temp.apply_for(worker,pg_temp.task(host));
  first_device uuid := gen_random_uuid();
  second_device uuid := gen_random_uuid();
  prior public.changes;
begin
  insert into auth.users(id,email_confirmed_at) values(worker,now());
  insert into auth.sessions(id,user_id) values(first_device,worker),(second_device,worker);
  insert into private.open_chats(session_id,user_id,thread_id,marker,valid_until)
    select id,worker,room,gen_random_uuid(),now()+interval '1 minute'
    from auth.sessions where user_id=worker;

  for i in 1..8 loop
    perform pg_temp.expect(private.alert_thread_open(worker,room)
      and not private.alert_thread_open(host,room),'only the current recipient has this room open');
    update auth.users set banned_until=now()+interval '1 hour' where id=worker;
    perform pg_temp.expect(not private.alert_thread_open(worker,room),'banned account has no active room');
    update auth.users set banned_until=null where id=worker;
    perform private.signal(worker,'messages',room);
    perform pg_temp.expect((select topic='messages' and ref=room from public.changes where user_id=worker),
      'active recipient receives the conversation reference');
  end loop;

  update auth.sessions set not_after=now() where id=first_device;
  perform pg_temp.expect(private.alert_thread_open(worker,room),'second device still in conversation');
  delete from auth.sessions where id=second_device;
  perform pg_temp.expect(not private.alert_thread_open(worker,room),'only expired device remains');

  update private.accounts set status='CLOSING' where id=worker;
  select * into strict prior from public.changes where user_id=worker;
  perform private.signal(worker,'messages',room);
  perform pg_temp.expect((select revision=prior.revision+1 and topic='account' and ref is null
    from public.changes where user_id=worker),'account closing cannot receive a conversation reference');
  update private.accounts set status='REMOVED' where id=worker;
  select * into strict prior from public.changes where user_id=worker;
  perform private.signal(worker,'messages',room);
  perform pg_temp.expect((select c is not distinct from prior from public.changes c where user_id=worker),
    'removed account receives no revision');
end $state$;
