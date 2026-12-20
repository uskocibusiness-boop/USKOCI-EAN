-- Synthetic participants only. The local contract runner rolls everything back.
create function pg_temp.bad_schedule(who uuid,op text,payload jsonb,expected text) returns void
language plpgsql as $$
begin
  if op='schedule.get' then perform private.read_domain(who,op,payload);
  else perform private.write_domain(who,op,payload); end if;
  raise exception 'unexpected acceptance of %',op;
exception when raise_exception then
  if sqlerrm<>expected then raise; end if;
end $$;

do $$
declare
  host uuid:=pg_temp.person('Ljiljana');
  person uuid:=pg_temp.person('Milan','RS',true);
  outsider uuid:=pg_temp.person('Nataša');
  local_day date:=(now() at time zone 'Europe/Belgrade')::date+14;
  fixed_start timestamptz:=(local_day+time '22:00') at time zone 'Europe/Belgrade';
  fixed_end timestamptz:=(local_day+1)::timestamp at time zone 'Europe/Belgrade';
  job uuid:=pg_temp.task(host,1,jsonb_build_object('schedule',jsonb_build_object(
    'kind','FIXED_WINDOW','startsAt',fixed_start,'endsAt',fixed_end)));
  fixed uuid:=pg_temp.pick(host,pg_temp.apply_for(person,job));
  flexible uuid:=pg_temp.pick(host,pg_temp.apply_for(person,pg_temp.task(host)));
  arg jsonb:=jsonb_build_object('agreementId',fixed);
  first jsonb:=arg||jsonb_build_object('agreementVersion',1,'version',0,'date',local_day+1,'note','Moja olovka');
  current_entry jsonb;
  outbox jsonb;
  row_view jsonb;
  event_count bigint;
  peer_revision bigint;
begin
  perform pg_temp.expect((select relrowsecurity from pg_class where oid='private.schedule_entries'::regclass)
    and not has_table_privilege('authenticated','private.schedule_entries','select')
    and not has_table_privilege('anon','private.schedule_entries','insert')
    and not has_function_privilege('authenticated','private.dispatch_reminders(integer)','execute')
    and not has_function_privilege('service_role','private.write_schedule(uuid,text,jsonb)','execute'),
    'no direct access to notes or dispatch');
  perform pg_temp.expect(private.read_domain(host,'schedule.get',arg)->>'owner'='true'
    and private.read_domain(person,'schedule.get',arg)->>'owner'='false','both agreement roles');
  perform pg_temp.bad_schedule(outsider,'schedule.get',arg,'UNAVAILABLE');
  perform pg_temp.bad_schedule(outsider,'schedule.save',first,'UNAVAILABLE');
  perform pg_temp.bad_schedule(person,'schedule.save',first||jsonb_build_object('userId',host),'INVALID_INPUT');
  perform pg_temp.bad_schedule(person,'schedule.save',first||'{"agreementVersion":2}','STALE');
  perform pg_temp.expect(private.read_domain(person,'schedule.list',jsonb_build_object('date',local_day))
    #>>'{0,id}'=fixed::text,'agreed window starts on job day');
  perform pg_temp.expect(private.read_domain(host,'schedule.list',jsonb_build_object('date',local_day+1))='[]',
    'midnight end excludes following day');
  perform pg_temp.expect(private.read_domain(person,'schedule.list','{"scope":"FLEXIBLE"}')
    #>>'{0,id}'=flexible::text,'unfixed active list');
  row_view:=private.read_domain(host,'schedule.list','{"scope":"ACTIVE","limit":1}')->0;
  perform pg_temp.expect(private.read_domain(host,'schedule.list',jsonb_build_object('scope','ACTIVE',
    'after',row_view->'cursor','afterId',row_view->'id','limit',1))#>>'{0,id}'<>row_view->>'id',
    'same-time pagination advances by agreement id');
  select count(*) into event_count from private.agreement_events where agreement_id=fixed;
  select revision into peer_revision from public.changes where user_id=host;
  current_entry:=private.write_domain(person,'schedule.save',first);
  perform pg_temp.expect(current_entry->>'version'='1' and not (current_entry ? 'note'),'private receipt');
  perform pg_temp.expect((select revision=peer_revision from public.changes where user_id=host)
    and (select count(*)=event_count from private.agreement_events where agreement_id=fixed)
    and (select version=1 and starts_at=fixed_start and ends_at=fixed_end from private.agreements where id=fixed),
    'private entry leaves peer revision, history, fixed term and agreement version intact');
  perform pg_temp.expect(private.read_domain(host,'schedule.get',arg)->'entry'='null'
    and private.read_domain(host,'schedule.list',jsonb_build_object('date',local_day+1))='[]',
    'only the writer sees their date and note');
  perform pg_temp.expect(private.read_domain(person,'schedule.list',jsonb_build_object('date',local_day+1))
    #>>'{0,entry,note}'='Moja olovka','personal day is visible separately');
  row_view:=private.read_domain(person,'schedule.days',jsonb_build_object('date',local_day));
  perform pg_temp.expect(row_view->>'flexible'='1' and row_view->'days'->local_day::text->>'fixed'='1'
    and row_view->'days'->(local_day+1)::text->>'personal'='1' and row_view::text not like '%olovka%',
    'calendar marks without note text');
  perform pg_temp.bad_schedule(person,'schedule.save',first,'STALE');
  perform pg_temp.bad_schedule(host,'schedule.remove',arg||current_entry||'{"confirm":true}','STALE');
  outbox:=private.write_domain(host,'schedule.save',first||'{"note":"Moja četka"}');
  perform pg_temp.expect(private.read_domain(host,'schedule.get',arg)#>>'{entry,note}'='Moja četka'
    and private.read_domain(person,'schedule.get',arg)#>>'{entry,note}'='Moja olovka','independent notes');
  perform pg_temp.bad_schedule(person,'schedule.remove',arg||current_entry,'INVALID_INPUT');
  perform private.write_domain(person,'schedule.remove',arg||current_entry||'{"confirm":true}');
  perform pg_temp.expect(private.read_domain(person,'schedule.get',arg)->'entry'='null'
    and private.read_domain(host,'schedule.get',arg)#>>'{entry,id}'=outbox->>'id','remove own only');
  perform private.write_domain(person,'schedule.save',first);
  perform pg_temp.bad_schedule(person,'schedule.remove',arg||current_entry||'{"confirm":true}','STALE');
  perform pg_temp.expect(private.read_domain(person,'schedule.list',jsonb_build_object('date',local_day))
    #>>'{0,id}'=fixed::text,'personal changes never replace the confirmed slot');
end $$;

do $$
declare
  host uuid:=pg_temp.person('Sanja');
  worker uuid:=pg_temp.person('Ognjen','RS',true);
  agreed uuid:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host)));
  arg jsonb:=jsonb_build_object('agreementId',agreed,'agreementVersion',1,'version',0);
  stamp jsonb;
  ref jsonb;
  event jsonb;
  spring jsonb:='{"date":"2027-03-28","time":"02:30","startsAt":"2027-03-28T01:30:00.000Z"}';
  fall jsonb:='{"date":"2027-10-31","time":"02:30","startsAt":"2027-10-31T00:30:00.000Z",
    "endDate":"2027-10-31","endTime":"02:30","endsAt":"2027-10-31T01:30:00.000Z"}';
  origin timestamptz:=date_trunc('minute',now())+interval '15 minutes';
  local_clock time:=(now() at time zone 'Europe/Belgrade')::time;
  alert_id uuid;
begin
  perform pg_temp.bad_schedule(worker,'schedule.save',arg||spring,'INVALID_LOCAL_TIME');
  perform pg_temp.bad_schedule(worker,'schedule.save',arg||fall||'{"endsAt":"2027-10-31T00:30:00Z"}','INVALID_INPUT');
  perform pg_temp.bad_schedule(worker,'schedule.save',arg||fall||'{"reminderMinutes":15,
    "date":"2020-01-01","time":"11:30","startsAt":"2020-01-01T10:30:00Z"}','REMINDER_PAST');
  perform pg_temp.bad_schedule(worker,'schedule.save',arg||fall||jsonb_build_object('note',repeat('a',1001)),
    'INVALID_INPUT');
  ref:=private.write_domain(worker,'schedule.save',arg||fall);
  perform pg_temp.expect((select ends_at-starts_at=interval '1 hour' from private.schedule_entries
    where id=(ref->>'id')::uuid),'two distinct occurrences of one wall time');
  perform pg_temp.expect(private.read_domain(worker,'schedule.list','{"scope":"FLEXIBLE"}')#>>'{0,id}'=agreed::text,
    'a private mark never makes a flexible agreement fixed');
  stamp:=jsonb_build_object('date',to_char(origin at time zone 'Europe/Belgrade','YYYY-MM-DD'),
    'time',to_char(origin at time zone 'Europe/Belgrade','HH24:MI'),
    'startsAt',to_char(origin at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:00.000"Z"'),
    'note','Privatna beleška','reminderMinutes',0);
  ref:=private.write_domain(worker,'schedule.save',arg||stamp||ref);
  perform private.write_domain(host,'schedule.save',arg||stamp);
  update private.preferences set reminders=false where user_id=host;
  update private.preferences set reminders=true,quiet_from=local_clock-interval '20 minutes',
    quiet_until=local_clock+interval '20 minutes' where user_id=worker;
  update private.schedule_entries set remind_at=origin-interval '15 minutes' where agreement_id=agreed;
  perform private.dispatch_reminders();
  perform private.dispatch_reminders();
  select id,data into alert_id,event from private.alert_events where kind='REMINDER' and recipient_id=worker;
  perform pg_temp.expect((select count(*)=1 from private.alert_events where kind='REMINDER' and recipient_id=worker)
    and event->>'agreementId'=agreed::text and event-array['agreementId','expiresAt']='{}'
    and (select state='SUPPRESSED' and reason='QUIET' from private.push_queue where event_id=alert_id),
    'one private reminder with no note, respecting quiet hours');
  perform pg_temp.expect(not exists(select from private.alert_events where kind='REMINDER' and recipient_id=host)
    and (select processed_at is not null and notified_at is null from private.schedule_entries
      where user_id=host and agreement_id=agreed),'disabled reminders remain suppressed');
  update private.preferences set reminders=true where user_id=host;
  ref:=private.write_domain(worker,'schedule.save',arg||stamp||ref||'{"reminderMinutes":15,"note":"Druga beleška"}');
  perform private.dispatch_reminders();
  perform pg_temp.expect((select count(*)=1 from private.alert_events where kind='REMINDER'
    and recipient_id in (worker,host)),'note-only update or preference change cannot replay a reminder');
  perform private.write_domain(worker,'schedule.remove',jsonb_build_object('agreementId',agreed,'confirm',true)||ref);
  perform pg_temp.expect((select not private.alert_visible(e) from private.alert_events e where id=alert_id),
    'removing the entry retires the alert before delivery');
  ref:=private.write_domain(worker,'schedule.save',arg||stamp);
  perform private.write_domain(worker,'agreements.submit',jsonb_build_object('id',agreed,'version',1,'confirm',true));
  perform private.write_domain(host,'agreements.confirm',jsonb_build_object('id',agreed,'version',2,'confirm',true));
  update private.schedule_entries set remind_at=origin-interval '15 minutes' where agreement_id=agreed and user_id=worker;
  perform private.dispatch_reminders();
  perform pg_temp.expect((select notified_at is null and processed_at is not null from private.schedule_entries
    where user_id=worker and agreement_id=agreed),'closed agreement does not trigger a reminder');
  perform pg_temp.bad_schedule(worker,'schedule.save',arg||stamp||ref,'UNAVAILABLE');
  perform private.write_domain(worker,'schedule.remove',jsonb_build_object('agreementId',agreed,'confirm',true)||ref);
end $$;
