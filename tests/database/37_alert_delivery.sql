-- Local delivery contract. scripts/local/contracts.py wraps each case in BEGIN / ROLLBACK.
create function pg_temp.event_for(author uuid,conversation uuid,recipient uuid,content text default 'Private text')
returns uuid language plpgsql as $$
declare msg uuid;
begin
  msg:=(private.write_domain(author,'messages.send',jsonb_build_object('id',conversation,'text',content))->>'id')::uuid;
  return (select e.id from private.alert_events e where e.recipient_id=recipient and e.data->>'messageId'=msg::text);
end $$;
create function pg_temp.session_for(member_id uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member_id,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;
grant execute on function pg_temp.expect(boolean,text),pg_temp.session_for(uuid,uuid) to authenticated;

create function pg_temp.due(event_ref uuid) returns jsonb language plpgsql as $$
begin
  update private.push_queue q set due_at=now()-interval '1 second' where q.event_id=event_ref;
  return private.next_push(false);
end $$;

do $$
declare
  host uuid:=pg_temp.person('Lea');
  worker uuid:=pg_temp.person('Vesna','RS',true);
  other uuid:=pg_temp.person('Jana');
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  marker_a uuid:=gen_random_uuid(); marker_b uuid:=gen_random_uuid();
  first_thread uuid:=pg_temp.apply_for(worker,pg_temp.task(host,1,'{"title":"Osvežavanje zidova"}'));
  second_thread uuid:=pg_temp.apply_for(worker,pg_temp.task(other));
  device_a jsonb:=jsonb_build_object('installationKey',repeat('e',64),'token','ExpoPushToken[synthetic_one_local]');
  device_b jsonb:=jsonb_build_object('installationKey',repeat('f',64),'token','ExpoPushToken[synthetic_two_local]');
  focus_a jsonb:=jsonb_build_object('id',first_thread,'marker',marker_a);
  focus_b jsonb:=jsonb_build_object('id',second_thread,'marker',marker_b);
  incoming uuid; second uuid; outgoing uuid; suppressed uuid; latest uuid;
  item jsonb; sent jsonb;
begin
  if exists(select from private.push_queue q where q.state in ('SENDING','CHECKING','READY','RECEIPT')) then
    raise exception 'Use a local test stack without queued deliveries';
  end if;
  insert into auth.users(id,email_confirmed_at) values(worker,now()),(host,now());
  insert into auth.sessions(id,user_id) values(a,worker),(b,worker),(c,host);
  perform pg_temp.session_for(worker,a);
  set local role authenticated;
  perform public.uskoci_commit('alerts.register',device_a,gen_random_uuid());
  perform public.uskoci_commit('alerts.preview',(device_a-'token')||'{"preview":"TASK"}',gen_random_uuid());
  perform pg_temp.session_for(worker,b);
  perform public.uskoci_commit('alerts.register',device_b,gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('alerts.device')->>'preview'='SUMMARY','new installation privacy');
  begin
    perform public.uskoci_commit('alerts.preview',(device_a-'token')||'{"preview":"PLACE"}',gen_random_uuid());
    raise exception 'Cross-device preview change';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  begin
    perform public.uskoci_commit('alerts.preview',(device_b-'token')||'{"preview":"ADDRESS"}',gen_random_uuid());
    raise exception 'Exact address allowed';
  exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  perform pg_temp.session_for(worker,a);
  perform public.uskoci_commit('messages.focus',focus_a,gen_random_uuid());
  reset role;

  incoming:=pg_temp.event_for(host,first_thread,worker);
  second:=pg_temp.event_for(host,first_thread,worker);
  outgoing:=pg_temp.event_for(other,second_thread,worker);
  perform pg_temp.expect((select reason='GROUPED' from private.push_queue where event_id=incoming)
    and (select reason='VISIBLE' from private.push_queue where event_id=second)
    and pg_temp.due(second) is null,'other session sees first conversation');
  item:=pg_temp.due(outgoing);
  perform pg_temp.expect(item->>'eventId'=outgoing::text and item->>'token'=device_b->>'token'
    and item->'summary'='{"cue":"MESSAGE"}' and item->>'preview'='SUMMARY'
    and item::text not like '%Novi Sad%' and item::text not like '%Private text%','other conversation is delivered once');
  perform pg_temp.expect(private.read_alerts(worker,'alerts.open',jsonb_build_object('id',outgoing))->>'present'='false',
    'not the selected receiving session');
  perform pg_temp.session_for(worker,b);
  perform pg_temp.expect(private.read_alerts(worker,'alerts.open',jsonb_build_object('id',outgoing))->>'present'='true',
    'selected foreground session can present the other conversation');
  perform private.finish_push(item||'{"result":"TICKET","ticket":"synthetic-case-37-ticket"}');
  latest:=pg_temp.event_for(other,second_thread,worker);
  perform pg_temp.expect((select state='SUPPRESSED' and reason='GROUPED' from private.push_queue where event_id=latest)
    and pg_temp.due(latest) is null,'no sound for each following message');
  perform private.write_domain(worker,'messages.seen',jsonb_build_object('id',second_thread,'position',2));
  perform pg_temp.expect(private.read_alerts(worker,'alerts.open',jsonb_build_object('id',outgoing))->>'present'='false',
    'already read push must stay silent');

  perform private.write_alerts(worker,'alerts.preview',(device_b-'token')||'{"preview":"TASK"}');
  perform pg_temp.session_for(worker,a);
  perform private.write_domain(worker,'messages.focus',focus_b);
  item:=private.write_domain(worker,'messages.focus',focus_a||'{"renew":true}');
  perform pg_temp.expect(item->>'renewed'='false','late heartbeat cannot replace new conversation');
  item:=private.write_domain(worker,'messages.focus',focus_b||'{"renew":true}');
  perform pg_temp.expect(item->>'renewed'='true','active marker renews');
  perform private.write_domain(worker,'messages.leave',focus_a);
  perform pg_temp.expect(private.alert_thread_open(worker,second_thread)
    and not private.alert_thread_open(worker,first_thread),'late blur cannot clear newer focus');
  sent:=pg_temp.due(second);
  perform pg_temp.expect(sent->>'eventId'=second::text and sent->>'token'=device_b->>'token'
    and sent#>>'{summary,title}'='Osvežavanje zidova' and sent#>>'{summary,amount}'='100001'
    and sent#>>'{summary,place}' is null and sent::text not like '%Private text%'
    and sent::text not like '%'||first_thread::text||'%' and sent::text not like '%Ulaz%',
    'one deferred alert after leaving without reading, public task only');
  perform private.finish_push(sent||'{"result":"UNCERTAIN"}');
  perform private.write_domain(worker,'messages.seen',jsonb_build_object('id',first_thread,'position',2));

  perform private.write_domain(worker,'messages.focus',focus_a);
  incoming:=pg_temp.event_for(host,first_thread,worker);
  perform private.write_domain(worker,'messages.seen',jsonb_build_object('id',first_thread,'position',3));
  perform private.write_domain(worker,'messages.leave',focus_a);
  item:=pg_temp.due(incoming);
  perform pg_temp.expect(item is null
    and (select reason='ALREADY_READ' from private.push_queue where event_id=incoming),
    'leaving after reading never resends');

  perform private.write_domain(worker,'messages.focus',focus_a);
  update private.preferences set quiet_from=(now() at time zone 'Europe/Belgrade')::time-interval '1 hour',
    quiet_until=(now() at time zone 'Europe/Belgrade')::time+interval '1 hour' where user_id=worker;
  suppressed:=pg_temp.event_for(host,first_thread,worker);
  update private.preferences set quiet_from=null,quiet_until=null,messages=false where user_id=worker;
  incoming:=pg_temp.event_for(host,first_thread,worker);
  update private.preferences set messages=true where user_id=worker;
  perform private.write_domain(worker,'messages.leave',focus_a);
  perform pg_temp.expect((select reason='QUIET' from private.push_queue where event_id=suppressed)
    and (select reason='PREFERENCE' from private.push_queue where event_id=incoming)
    and pg_temp.due(suppressed) is null and pg_temp.due(incoming) is null,'quiet and disabled stay silent');

  perform pg_temp.session_for(worker,b);
  perform private.write_alerts(worker,'alerts.preview',(device_b-'token')||'{"preview":"PLACE"}');
  perform private.write_domain(worker,'messages.focus',focus_a);
  latest:=pg_temp.event_for(host,first_thread,worker);
  update private.open_chats set valid_until=now()-interval '1 second' where session_id=b;
  sent:=pg_temp.due(latest);
  perform pg_temp.expect(sent->>'eventId'=latest::text and sent#>>'{summary,place}'='Novi Sad'
    and sent::text not like '%45.25%' and sent::text not like '%Ulaz%' and sent::text not like '%Private text%',
    'expired visibility lease releases only the place name, never a pin');
  perform private.finish_push(sent||'{"result":"UNCERTAIN"}');
  perform private.write_domain(worker,'messages.seen',jsonb_build_object('id',first_thread,'position',6));
  latest:=pg_temp.event_for(host,first_thread,worker);
  perform pg_temp.session_for(host,c);
  perform private.write_alerts(host,'alerts.register',device_b);
  item:=pg_temp.due(latest);
  perform pg_temp.expect(private.read_alerts(host,'alerts.device','{}')->>'preview'='SUMMARY'
    and item->>'skipped'='true'
    and (select reason='DEVICE_CHANGED' from private.push_queue where event_id=latest),
    'account switch resets preview and cancels old delivery');
end $$;
