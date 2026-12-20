-- Local grouped inbox contract. scripts/local/contracts.py wraps each case in BEGIN / ROLLBACK.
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

do $$
declare
  host uuid:=pg_temp.person('Lena');
  worker uuid:=pg_temp.person('Dora','RS',true);
  other uuid:=pg_temp.person('Sanja');
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid();
  job_a uuid:=pg_temp.task(host,1,'{"title":"Bojenje zidova"}');
  job_b uuid:=pg_temp.task(other);
  first_thread uuid:=pg_temp.apply_for(worker,job_a);
  second_thread uuid:=pg_temp.apply_for(worker,job_b);
  first_id uuid; last_id uuid; top_id uuid; next_id uuid;
  list jsonb; page_two jsonb; data jsonb;
begin
  insert into auth.users(id,email_confirmed_at) values(worker,now()),(other,now());
  insert into auth.sessions(id,user_id) values(a,worker),(b,other);
  first_id:=pg_temp.event_for(host,first_thread,worker);
  last_id:=pg_temp.event_for(host,first_thread,worker);
  top_id:=pg_temp.event_for(other,second_thread,worker);
  perform pg_temp.session_for(worker,a);
  set local role authenticated;
  list:=public.uskoci_read('alerts.list','{"limit":1}');
  perform pg_temp.expect(list->>'unread'='2' and list->>'hasMore'='true'
    and list->>'through'=top_id::text and list#>>'{items,0,id}'=top_id::text,'one row per thread');
  reset role;
  next_id:=pg_temp.event_for(host,first_thread,worker);
  set local role authenticated;
  page_two:=public.uskoci_read('alerts.list',jsonb_build_object('through',top_id,'before',top_id,'limit',1));
  data:=page_two#>'{items,0}';
  perform pg_temp.expect(data->>'id'=last_id::text and data->>'count'='2' and data->>'unreadCount'='2'
    and page_two->>'hasMore'='false','a new message cannot displace an older unvisited group');
  perform pg_temp.expect(data#>>'{summary,cue}'='MESSAGE' and data#>>'{summary,title}'='Bojenje zidova'
    and data#>>'{summary,amount}'='100001' and data#>>'{summary,currency}'='RSD'
    and data#>>'{summary,place}'='Novi Sad' and data::text not like '%Private text%'
    and data::text not like '%Ulaz%' and data::text not like '%45.25%'
    and data::text not like '%'||host::text||'%','public context only');
  perform public.uskoci_commit('alerts.read',jsonb_build_object('id',last_id),gen_random_uuid());
  list:=public.uskoci_read('alerts.list');
  perform pg_temp.expect(list->>'unread'='2' and list#>>'{items,0,id}'=next_id::text
    and list#>>'{items,0,count}'='3' and list#>>'{items,0,unreadCount}'='1','later arrival remains unread');
  reset role;
  perform pg_temp.expect((select count(*)=2 from private.alert_events where id in (first_id,last_id) and read_at is not null)
    and not exists(select from private.read_positions where user_id=worker and thread_id=first_thread),
    'reading an alert group does not invent a chat read receipt');
  set local role authenticated;
  perform public.uskoci_commit('alerts.readAll',jsonb_build_object('id',top_id),gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('alerts.unread')->>'unread'='1','read-all respects the observed boundary');
  perform pg_temp.session_for(other,b);
  begin
    perform public.uskoci_read('alerts.list',jsonb_build_object('through',top_id));
    raise exception 'Foreign upper bound accepted';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform pg_temp.session_for(worker,a);
  perform public.uskoci_commit('messages.seen',jsonb_build_object('id',first_thread,'position',3),gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('alerts.unread')->>'unread'='0','real chat position clears unread');
  reset role;
  first_id:=pg_temp.event_for(host,first_thread,worker);
  perform pg_temp.expect((select message_group from private.alert_events where id=first_id) is distinct from
    (select message_group from private.alert_events where id=next_id),'reading closes a burst');
  update private.alert_events e set created_at=e.created_at-interval '46 seconds'
    where e.recipient_id=worker and e.data->>'threadId'=first_thread::text;
  last_id:=pg_temp.event_for(host,first_thread,worker);
  perform pg_temp.expect((select message_group from private.alert_events where id=first_id) is distinct from
    (select message_group from private.alert_events where id=last_id),'time gap starts a new burst');
  update private.jobs set title='Sređivanje ulaza u ulici Beogradskoj' where id=job_a;
  list:=private.read_alerts(worker,'alerts.list','{}');
  perform pg_temp.expect(list::text not like '%Beogradskoj%','street references do not become a preview');
  perform private.write_domain(worker,'account.block',jsonb_build_object('userId',host));
  list:=private.read_alerts(worker,'alerts.list','{}');
  perform pg_temp.expect(list->>'unread'='0' and jsonb_array_length(list->'items')=1
    and list#>>'{items,0,id}'=top_id::text,'block hides an entire conversation, not another one');
end $$;

do $$
declare
  host uuid:=pg_temp.person('Lena');
  worker uuid:=pg_temp.person('Dora','RS',true);
  listing uuid:=pg_temp.task(host,1,'{"priceMode":"OFFERS","title":"Bojenje kuhinje"}');
  applicant uuid:=pg_temp.apply_for(worker,listing,1,'{"amount":150000,"note":"Private bid note"}');
  contract uuid; detail jsonb; ticket uuid;
begin
  detail:=private.read_alerts(host,'alerts.list','{}')#>'{items,0}';
  perform pg_temp.expect(detail#>>'{summary,cue}'='OFFER' and detail#>>'{summary,byAgreement}'='true'
    and detail#>>'{summary,title}'='Bojenje kuhinje' and detail#>>'{summary,amount}' is null
    and detail::text not like '%150000%' and detail::text not like '%Private bid%',
    'offer amounts and notes never appear in a preview');
  contract:=pg_temp.pick(host,applicant);
  detail:=private.read_alerts(worker,'alerts.list','{}')#>'{items,0}';
  perform pg_temp.expect(detail#>>'{summary,cue}'='SELECTION' and detail::text not like '%Bojenje kuhinje%'
    and detail#>>'{summary,place}' is null,'closed listing does not release title or location');
  perform private.write_domain(worker,'agreements.submit',jsonb_build_object('id',contract,'version',1,'confirm',true));
  detail:=private.read_alerts(host,'alerts.list','{}')#>'{items,0}';
  perform pg_temp.expect(detail#>>'{summary,cue}'='SUBMITTED','event-specific cue');
  perform private.write_domain(host,'agreements.object',jsonb_build_object('id',contract,
    'version',(select g.version from private.agreements g where g.id=contract),
    'confirm',true,'detail','Private objection'));
  detail:=private.read_alerts(worker,'alerts.list','{}')#>'{items,0}';
  perform pg_temp.expect(detail#>>'{summary,cue}'='PROBLEM' and detail::text not like '%Private objection%',
    'status without private statement');
  ticket:=private.notify(worker,'ACCOUNT','{}','example-account');
  perform pg_temp.expect(ticket is not null and private.read_alerts(worker,'alerts.list','{}')#>'{items,0,summary}'
    ='{"cue":"ACCOUNT"}','no enrichment of account events');
end $$;
