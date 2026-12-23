-- Run under 00_fixture in a rollback-only synthetic database. No external
-- delivery. Exercise the actual publication, matching, selection and calendar.
do $$
declare
  author uuid:=pg_temp.person('Autor');
  worker uuid:=pg_temp.person('Izvršilac','RS',true);
  observer uuid:=pg_temp.person('Posmatrač');
  local_day date:=(now() at time zone 'Europe/Belgrade')::date+1;
  departure timestamptz:=(local_day+time '09:00') at time zone 'Europe/Belgrade';
  start_only jsonb:=jsonb_build_object('kind','FIXED_WINDOW','startsAt',departure);
  window_info jsonb:=start_only||jsonb_build_object('endsAt',departure+interval '1 hour');
  job uuid;
  collision uuid;
  booking uuid;
  query jsonb;
  item jsonb;
  row_data private.jobs;
begin
  perform set_config('TimeZone','America/Los_Angeles',true);
  job:=pg_temp.task(author,1,jsonb_build_object('schedule',start_only));
  select * into strict row_data from private.jobs where id=job;
  perform pg_temp.expect(row_data.time_kind='FIXED_WINDOW' and row_data.starts_at=departure
    and row_data.ends_at is null and row_data.duration_minutes is null and row_data.closes_at=departure
    and row_data.basis='TOTAL' and private.is_open(row_data),'fixed start retained and defines cutoff');
  perform pg_temp.expect(exists(select from private.drafts d where d.id=row_data.draft_id
    and d.stage='PUBLISHED' and d.result_id=job and d.facts->'schedule'=start_only),
    'published draft was not expanded into a time range');
  item:=private.read_domain(worker,'tasks.get',jsonb_build_object('id',job));
  perform pg_temp.expect(item->>'timeKind'='FIXED_WINDOW' and (item->>'startsAt')::timestamptz=departure
    and item->'endsAt'='null' and (item->>'closesAt')::timestamptz=departure,'public task carries the exact start');
  query:=jsonb_build_object('ids',array[job],'forMe',true);
  perform pg_temp.expect(private.discover(worker,query||'{"day":"TOMORROW"}')->>'total'='1'
    and private.discover(worker,query||'{"day":"TODAY"}')->>'total'='0'
    and private.discover(worker,query||jsonb_build_object('fromDate',local_day,'toDate',local_day))->>'total'='1'
    and private.discover(worker,query||jsonb_build_object('fromDate',local_day+1,'toDate',local_day+3))->>'total'='0',
    'the departure belongs only to its market day, not all later filters');
  perform pg_temp.expect(exists(select from private.publication_matches where job_id=job and user_id=worker and processed_at is not null)
    and (select count(*)=1 and bool_and(q.reason='NO_DEVICE')
      from private.alert_events e join private.push_queue q on q.event_id=e.id
      where e.kind='TASK_MATCH' and e.recipient_id=worker and e.data->>'taskId'=job::text),
    'matching worker receives exactly one in-app event without a registered device');
  booking:=pg_temp.pick(author,pg_temp.apply_for(worker,job));
  perform pg_temp.expect((select starts_at=departure and ends_at is null from private.agreements where id=booking),
    'selection stores a point, never an inferred end');
  query:=jsonb_build_object('agreementId',booking);
  item:=private.read_domain(worker,'schedule.get',query);
  perform pg_temp.expect((item->>'startsAt')::timestamptz=departure and item->'endsAt'='null'
    and item->'flexibleDate'='null' and (private.read_domain(author,'schedule.get',query)->>'startsAt')::timestamptz=departure,
    'both participants see the same start');
  begin
    perform private.read_domain(observer,'schedule.get',query);
    raise exception 'other participant read an appointment';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform pg_temp.expect(private.read_domain(worker,'schedule.list',jsonb_build_object('date',local_day))#>>'{0,id}'=booking::text
    and private.read_domain(worker,'schedule.list',jsonb_build_object('date',local_day+1))='[]'
    and private.read_domain(worker,'schedule.list','{"scope":"FLEXIBLE"}')='[]'
    and (private.read_domain(worker,'schedule.days',jsonb_build_object('date',local_day))#>>array['days',local_day::text,'fixed'])='1',
    'a point reserves a calendar mark on its own day only');

  perform pg_temp.expect(private.conflict(worker,departure,null)
    and private.conflict(worker,departure,departure+interval '1 hour')
    and private.conflict(worker,departure-interval '1 hour',departure+interval '1 minute')
    and not private.conflict(worker,departure-interval '1 hour',departure)
    and not private.conflict(worker,departure+interval '1 minute',null)
    and not private.conflict(worker,null,null),'point-point and point-interval boundaries are half-open');
  collision:=pg_temp.task(author,1,jsonb_build_object('schedule',start_only));
  perform pg_temp.expect(not exists(select from private.alert_events
    where recipient_id=worker and kind='TASK_MATCH' and data->>'taskId'=collision::text),
    'no conflicting new task alert');
  begin
    perform pg_temp.apply_for(worker,collision);
    raise exception 'simultaneous departure was accepted';
  exception when raise_exception then if sqlerrm<>'SCHEDULE_CONFLICT' then raise; end if; end;
  perform private.write_domain(worker,'agreements.submit',jsonb_build_object('id',booking,'version',1,'confirm',true));
  perform pg_temp.expect((select due_at=departure+interval '48 hours' from private.agreements where id=booking),
    'the existing acknowledgement rule is still measured from a future start');
  perform private.write_domain(author,'agreements.confirm',jsonb_build_object('id',booking,'version',2,'confirm',true));
  perform pg_temp.expect(not private.conflict(worker,departure,null),'completed agreement releases the point');

  job:=pg_temp.task(author,1,jsonb_build_object('schedule',window_info,'durationMinutes',60,'priceBasis','HOURLY'));
  perform pg_temp.pick(author,pg_temp.apply_for(worker,job));
  perform pg_temp.expect(private.conflict(worker,departure,null)
    and private.conflict(worker,departure+interval '59 minutes',null)
    and not private.conflict(worker,departure+interval '1 hour',null)
    and not private.conflict(worker,departure-interval '1 minute',null),
    'an existing interval covers a point inside it, not its exclusive end');
  job:=pg_temp.task(author,1,jsonb_build_object('schedule',start_only||jsonb_build_object(
    'startsAt',departure+interval '1 hour'),'priceBasis','HOURLY','durationMinutes',30));
  perform pg_temp.pick(author,pg_temp.apply_for(worker,job));
  perform pg_temp.expect((select ends_at is null and duration_minutes=30 and basis='HOURLY' from private.jobs where id=job)
    and not private.conflict(worker,departure+interval '61 minutes',null),'duration remains separate from an explicit end');

  job:=pg_temp.task(author,1,jsonb_build_object('schedule',jsonb_build_object('kind','FLEXIBLE','startsAt',departure)));
  perform pg_temp.expect((select closes_at='infinity'::timestamptz and private.in_date_range(j,local_day+1,local_day+1)
    from private.jobs j where j.id=job),'a flexible lower bound still admits later days');
  job:=pg_temp.task(author,1,jsonb_build_object('schedule',jsonb_build_object('kind','FLEXIBLE','endsAt',departure)));
  perform pg_temp.expect((select closes_at=departure and starts_at is null from private.jobs where id=job),
    'a deadline never creates a fixed appointment');
end $$;

do $$
declare
  author uuid:=pg_temp.person('Ispitivač');
  departure timestamptz:=now()+interval '1 day';
  fixed jsonb:=jsonb_build_object('kind','FIXED_WINDOW','startsAt',departure);
  data jsonb;
begin
  foreach data in array array[
    jsonb_build_object('schedule',fixed-'startsAt'),
    jsonb_build_object('schedule',fixed||jsonb_build_object('endsAt',departure)),
    jsonb_build_object('schedule',fixed||jsonb_build_object('endsAt',departure-interval '1 minute')),
    jsonb_build_object('schedule',fixed||jsonb_build_object('endsAt',departure+interval '1 hour'),'durationMinutes',61),
    jsonb_build_object('schedule',fixed,'priceBasis','HOURLY'),
    jsonb_build_object('schedule',fixed,'durationMinutes',0),
    jsonb_build_object('schedule',fixed||'{"startsAt":"infinity"}')
  ] loop
    begin
      perform pg_temp.task(author,1,data);
      raise exception 'invalid appointment was accepted';
    exception when raise_exception then if sqlerrm<>'NOT_READY' then raise; end if; end;
  end loop;
  begin
    perform pg_temp.task(author,1,jsonb_build_object('schedule',fixed||jsonb_build_object('startsAt',now())));
    raise exception 'expired appointment was accepted';
  exception when raise_exception then if sqlerrm<>'TIME_EXPIRED' then raise; end if; end;
  perform pg_temp.expect(not exists(select from private.jobs where owner_id=author),'no failed attempt published');
end $$;
