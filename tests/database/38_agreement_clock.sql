-- An explicit early approval is valid. Silent approval must respect even a
-- flexible earliest date, in the task's time zone, independently of the phone.
do $$
declare
  author uuid:=pg_temp.person('Dragana');
  worker uuid:=pg_temp.person('Nikola','RS',true);
  earliest timestamptz:=((now() at time zone 'Europe/Belgrade')::date+9)::timestamp at time zone 'Europe/Belgrade';
  slot jsonb;
  g uuid;
  request jsonb;
  due_at_db timestamptz;
  after_submit timestamptz;
begin
  perform set_config('TimeZone','America/New_York',true);
  foreach slot in array array[
    jsonb_build_object('kind','FLEXIBLE','startsAt',earliest,'endsAt',earliest+interval '24 hours'),
    jsonb_build_object('kind','FLEXIBLE','startsAt',earliest),
    jsonb_build_object('kind','FIXED_WINDOW','startsAt',earliest,'endsAt',earliest+interval '4 hours'),
    jsonb_build_object('kind','FLEXIBLE','endsAt',earliest),
    jsonb_build_object('kind','FLEXIBLE','startsAt',earliest-interval '10 days'),
    jsonb_build_object('kind','FLEXIBLE')
  ] loop
    g:=pg_temp.pick(author,pg_temp.apply_for(worker,pg_temp.task(author,1,jsonb_build_object('schedule',slot))));
    request:=jsonb_build_object('id',g,'confirm',true);
    perform private.write_domain(worker,'agreements.submit',request||'{"version":1}');
    select submitted_at,due_at into after_submit,due_at_db from private.agreements where id=g;
    perform pg_temp.expect(due_at_db=greatest(after_submit,(slot->>'startsAt')::timestamptz)+interval '48 hours',
      'review starts on submission or at the earliest day of work, whichever comes later');
    perform pg_temp.expect(private.transition_agreement(null,'tick',request)->>'changed'='false',
      'clock cannot force an early finish');
    perform private.write_domain(author,'agreements.confirm',request||'{"version":2}');
    perform pg_temp.expect((select state='DONE' and due_at is null and not auto_done from private.agreements where id=g),
      'explicit early approval succeeds and clears the clock');
  end loop;

  g:=pg_temp.pick(author,pg_temp.apply_for(worker,pg_temp.task(author,1,
    jsonb_build_object('schedule',jsonb_build_object('kind','FLEXIBLE','startsAt',earliest)))));
  request:=jsonb_build_object('id',g,'confirm',true);
  perform private.write_domain(worker,'agreements.submit',request||'{"version":1}');
  perform private.write_domain(author,'agreements.object',request||'{"version":2,"detail":"Prozor nije završen."}');
  perform private.write_domain(worker,'agreements.submit',request||'{"version":3}');
  perform pg_temp.expect((select state='AWAITING' and due_at is null and problem_at is not null
    from private.agreements where id=g),'a past objection disables the clock for the entire agreement');
end $$;
