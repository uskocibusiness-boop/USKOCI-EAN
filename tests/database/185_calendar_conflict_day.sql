-- Run after 00_fixture in an isolated transaction. Display the first
-- conflicting market day, not necessarily the day the new task starts.
do $$
declare
  author uuid:=pg_temp.person('Naručilac');
  worker uuid:=pg_temp.person('Izvršilac','RS',true);
  other_worker uuid:=pg_temp.person('Saradnik','RS',true);
  first_day date:=(now() at time zone 'Europe/Belgrade')::date+10;
  midnight timestamptz:=(first_day+1)::timestamp at time zone 'Europe/Belgrade';
  slot timestamptz:=midnight+interval '30 minutes';
  finish timestamptz:=slot+interval '1 hour';
  task uuid;
  busy uuid;
  point uuid;
  booking uuid;
  entry jsonb;
  job private.jobs;
  window_start timestamptz;
  window_end timestamptz;
  cases integer:=0;
begin
  perform set_config('TimeZone','America/Los_Angeles',true);
  busy:=pg_temp.task(author,1,jsonb_build_object('schedule',jsonb_build_object(
    'kind','FIXED_WINDOW','startsAt',slot,'endsAt',finish)));
  booking:=pg_temp.pick(author,pg_temp.apply_for(worker,busy));
  task:=pg_temp.task(author,1,jsonb_build_object('schedule',jsonb_build_object(
    'kind','FIXED_WINDOW','startsAt',midnight-interval '1 hour','endsAt',midnight+interval '2 hours')));
  entry:=private.read_domain(worker,'tasks.get',jsonb_build_object('id',task));
  perform pg_temp.expect(entry->>'calendarConflict'='true','legacy conflict flag preserved');
  perform pg_temp.expect((entry->>'calendarConflictDate')::date is not distinct from first_day+1,
    'next-day agreement must open on the actual conflict day');
  perform pg_temp.expect(private.read_domain(worker,'schedule.list',
    jsonb_build_object('date',entry->>'calendarConflictDate'))#>>'{0,id}'=booking::text,
    'a calendar entry actually appears on the returned day');
  entry:=private.read_domain(other_worker,'tasks.get',jsonb_build_object('id',task));
  perform pg_temp.expect(entry->>'calendarConflict'='false' and not entry?'calendarConflictDate',
    'no private calendar date for another worker');
  point:=pg_temp.task(author,1,jsonb_build_object('schedule',jsonb_build_object(
    'kind','FIXED_WINDOW','startsAt',midnight-interval '30 minutes')));
  perform pg_temp.pick(author,pg_temp.apply_for(worker,point));
  entry:=private.read_domain(worker,'tasks.get',jsonb_build_object('id',task));
  perform pg_temp.expect((entry->>'calendarConflictDate')::date is not distinct from first_day,
    'earliest overlap wins even if the point was agreed later');

  -- Exercise both definitions over half-open and point boundaries. The
  -- hot publication path must keep the same inexpensive boolean test.
  select * into strict job from private.jobs where id=task;
  foreach window_start in array array[midnight-interval '1 hour',midnight-interval '30 minutes',
    midnight,slot,slot+interval '30 minutes',finish] loop
    foreach window_end in array array[null,midnight-interval '30 minutes',midnight,slot,finish,finish+interval '1 second'] loop
      if window_end is not null and window_end<=window_start then continue; end if;
      job.starts_at:=window_start;
      job.ends_at:=window_end;
      entry:=private.job_detail_core(worker,job);
      perform pg_temp.expect((entry->>'calendarConflict')::boolean is not distinct from
        private.conflict(worker,window_start,window_end),'same half-open and exact-start policy');
      perform pg_temp.expect((entry?'calendarConflictDate')=(entry->>'calendarConflict')::boolean,
        'date only accompanies a conflict');
      cases:=cases+1;
    end loop;
  end loop;
  perform pg_temp.expect(cases>=20,'tested conflict boundaries');
  job.starts_at:=slot;
  job.ends_at:=finish;
  job.time_kind:='FLEXIBLE';
  entry:=private.job_detail_core(worker,job);
  perform pg_temp.expect(entry->>'calendarConflict'='false' and not entry?'calendarConflictDate',
    'flexible request remains flexible');
end $$;
