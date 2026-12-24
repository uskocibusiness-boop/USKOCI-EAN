-- Synthetic sessions. The contract runner supplies 00_fixture.sql and rolls back.
create function pg_temp.signal_session(who uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',who,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;
grant execute on function pg_temp.expect(boolean,text),pg_temp.signal_session(uuid,uuid) to authenticated;

do $$
declare
  author uuid:=pg_temp.person('Lena');
  worker uuid:=pg_temp.person('Ana','RS',true);
  room uuid:=pg_temp.apply_for(worker,pg_temp.task(author));
  sender uuid:=gen_random_uuid(); phone uuid:=gen_random_uuid(); tablet uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid(); sid uuid;
  payload jsonb:=jsonb_build_object('id',room,'text','Možete li doneti merdevine?');
  receipt jsonb; notification_id uuid; details jsonb;
  previous bigint; mine bigint;
begin
  insert into auth.users(id,email_confirmed_at) values(author,now()),(worker,now());
  insert into auth.sessions(id,user_id) values(sender,author),(phone,worker),(tablet,worker);
  perform pg_temp.signal_session(worker,phone);
  set local role authenticated;
  perform public.uskoci_commit('alerts.register',jsonb_build_object(
    'installationKey',repeat('a',64),'token','ExpoPushToken[synthetic_local_signals]'),gen_random_uuid());
  reset role;
  select revision into strict previous from public.changes where user_id=worker;
  select revision into strict mine from public.changes where user_id=author;
  perform pg_temp.signal_session(author,sender);
  set local role authenticated;
  receipt:=public.uskoci_commit('messages.send',payload,rid);
  perform pg_temp.expect(public.uskoci_commit('messages.send',payload,rid)=receipt,'retry returns original receipt');
  perform pg_temp.expect((select revision=mine+1 and topic='messages' and ref=room
    from public.changes where user_id=author),'sender gets one conversation revision');
  begin
    perform public.uskoci_commit('messages.send',payload||jsonb_build_object('replyTo',gen_random_uuid()),gen_random_uuid());
    raise exception 'invalid reply accepted';
  exception when raise_exception then if sqlerrm<>'REPLY_UNAVAILABLE' then raise; end if; end;

  foreach sid in array array[phone,tablet] loop
    perform pg_temp.signal_session(worker,sid);
    perform pg_temp.expect((select count(*)=1 and bool_and(user_id=worker and revision=previous+1
      and topic='messages' and ref=room) from public.changes),'both sessions see only one new personal revision');
    perform pg_temp.expect(public.uskoci_read('alerts.unread')->>'unread'='1'
      and public.uskoci_read('alerts.list')#>>'{items,0,kind}'='MESSAGE'
      and public.uskoci_read('messages.list')#>>'{0,unread}'='1'
      and public.uskoci_read('messages.thread',jsonb_build_object('id',room))#>>'{posts,0,id}'=receipt->>'id',
      'one wakeup lets either session reload the thread and both inboxes');
  end loop;
  reset role;
  select e.id,e.data into strict notification_id,details from private.alert_events e
    where e.recipient_id=worker and e.kind='MESSAGE';
  perform pg_temp.expect(details->>'messageId'=receipt->>'id' and (select state='READY' and priority=1
    from private.push_queue q where q.event_id=notification_id),'one durable notification and a ready push');
  perform pg_temp.expect(not exists(select from pg_roles r
    where r.rolname in ('anon','authenticated','service_role') and (has_schema_privilege(r.oid,'private','usage')
      or has_function_privilege(r.oid,'private.notify(uuid,text,jsonb,text,uuid)','execute'))),
    'the internal overload has no API privilege');

  delete from auth.sessions where id=tablet;
  set local role authenticated;
  perform pg_temp.expect(not exists(select from public.changes),
    'a logged-out device sees no revisions without interrupting the other device');
  begin
    perform public.uskoci_read('alerts.unread');
    raise exception 'revoked session retained RPC access';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  perform pg_temp.signal_session(worker,phone);
  perform public.uskoci_commit('messages.seen',jsonb_build_object('id',room,'position',1),gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('alerts.unread')->>'unread'='0'
    and (select revision=previous+2 and topic='messages' and ref=room from public.changes where user_id=worker),
    'surviving device clears unread and publishes the receipt');
  reset role;
  perform pg_temp.expect((select revision=mine+2 and topic='messages' and ref=room
    from public.changes where user_id=author),'read receipt reaches the other account');

  notification_id:=private.notify(worker,'MESSAGE',details,'standalone-message');
  perform pg_temp.expect((select revision=previous+3 and topic='alerts' and ref=notification_id
    from public.changes where user_id=worker),'independent message alerts still wake the inbox');
  notification_id:=private.notify(worker,'MESSAGE',details,'other-room',gen_random_uuid());
  perform pg_temp.expect((select revision=previous+4 and topic='alerts' and ref=notification_id
    from public.changes where user_id=worker),'an unrelated room cannot cover this alert');
  notification_id:=private.notify(worker,'ACCOUNT','{}','account-change');
  perform pg_temp.expect((select revision=previous+5 and topic='alerts' and ref=notification_id
    from public.changes where user_id=worker),'ordinary alerts retain their own signal');
  perform private.write_domain(worker,'account.block',jsonb_build_object('userId',author));
  perform pg_temp.expect((select count(*)=2 from public.changes where user_id in (author,worker) and topic='account')
    and private.read_domain(worker,'alerts.unread','{}')->>'unread'='1',
    'revocation refreshes both accounts and removes message alerts, keeping the account alert');
end $$;

do $$
declare
  owner_id uuid:=pg_temp.person('Petar');
  ana uuid:=pg_temp.person('Ana','RS',true);
  ivo uuid:=pg_temp.person('Ivo','RS',true);
  room uuid:=pg_temp.task(owner_id,2);
  image_id uuid:=gen_random_uuid(); receipt jsonb;
  saved bigint[];
begin
  perform pg_temp.pick(owner_id,pg_temp.apply_for(ana,room));
  perform pg_temp.pick(owner_id,pg_temp.apply_for(ivo,room));
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    values(image_id,owner_id,'MESSAGE_PHOTO','image/jpeg',2048,repeat('1',64),'READY');
  select array_agg(revision order by user_id) into saved from public.changes where user_id in (owner_id,ana,ivo);
  receipt:=private.write_domain(owner_id,'messages.send',
    jsonb_build_object('id',room,'kind','MESSAGE_PHOTO','mediaId',image_id));
  perform pg_temp.expect((select count(*)=3 and bool_and(topic='messages' and ref=room)
    and array_agg(revision-1 order by user_id)=saved from public.changes where user_id in (owner_id,ana,ivo)),
    'one revision per participant, regardless of group size');
  perform pg_temp.expect((select count(*)=2 and count(distinct e.recipient_id)=2
    and bool_and(e.recipient_id in (ana,ivo) and e.read_at is null and q.reason='NO_DEVICE')
    from private.alert_events e join private.push_queue q on q.event_id=e.id
    where e.kind='MESSAGE' and e.data->>'messageId'=receipt->>'id'),
    'each recipient retains an unread event even without a registered device');
end $$;
