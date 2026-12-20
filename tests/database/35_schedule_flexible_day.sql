-- A date can guide a private note, without fixing an appointment for either party.
do $$
declare
  host uuid:=pg_temp.person('Danica');
  worker uuid:=pg_temp.person('Branko','RS',true);
  old_zone text:=current_setting('TimeZone');
  y int:=extract(year from now() at time zone 'Europe/Belgrade')::int+1;
  march date:=make_date(y,3,31);
  october date:=make_date(y,10,31);
  chosen date;
  from_at timestamptz;
  until_at timestamptz;
  window_info jsonb;
  agreed uuid;
  arg jsonb;
  details jsonb;
begin
  perform set_config('TimeZone','America/Los_Angeles',true);
  foreach chosen in array array[march-extract(dow from march)::int,october-extract(dow from october)::int] loop
    from_at:=chosen::timestamp at time zone 'Europe/Belgrade';
    until_at:=(chosen+1)::timestamp at time zone 'Europe/Belgrade';
    perform pg_temp.expect(from_at::date=chosen-1 and until_at-from_at in (interval '23 hours',interval '25 hours'),
      'the session is still on the day before a non-24-hour civil day');
    window_info:=jsonb_build_object('schedule',jsonb_build_object(
      'kind','FLEXIBLE','startsAt',from_at,'endsAt',until_at));
    agreed:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host,1,window_info)));
    arg:=jsonb_build_object('agreementId',agreed);
    details:=private.read_domain(worker,'schedule.get',arg);
    perform pg_temp.expect(details->>'flexibleDate'=chosen::text and details->'startsAt'='null'
      and details->'endsAt'='null' and details->'entry'='null'
      and private.read_domain(host,'schedule.get',arg)->>'flexibleDate'=chosen::text,
      'the exclusive midnight end yields one local day for both participants without a time');
    perform pg_temp.expect(exists(select from jsonb_array_elements(
      private.read_domain(worker,'schedule.list','{"scope":"FLEXIBLE"}')) item
      where item->>'id'=agreed::text and item->>'flexibleDate'=chosen::text),
      'the date is also on the flexible list');
    perform pg_temp.expect(private.read_domain(worker,'schedule.list',jsonb_build_object('date',chosen))='[]',
      'a flexible date alone never adds a calendar appointment');
    perform private.write_domain(worker,'schedule.save',arg||jsonb_build_object(
      'agreementVersion',1,'version',0,'date',chosen+2,'note','Moj datum'));
    details:=private.read_domain(worker,'schedule.get',arg);
    perform pg_temp.expect(details->>'flexibleDate'=chosen::text and details#>>'{entry,date}'=(chosen+2)::text
      and private.read_domain(host,'schedule.get',arg)->'entry'='null'
      and (select version=1 and starts_at is null and ends_at is null from private.agreements where id=agreed),
      'an unrelated personal date stays private and leaves both the hint and the agreement intact');
  end loop;
  agreed:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host,1,jsonb_build_object(
    'schedule',jsonb_build_object('kind','FIXED_WINDOW','startsAt',from_at,'endsAt',until_at)))));
  details:=private.read_domain(worker,'schedule.get',jsonb_build_object('agreementId',agreed));
  perform pg_temp.expect(details->'flexibleDate'='null' and (details->>'startsAt')::timestamptz=from_at
    and (details->>'endsAt')::timestamptz=until_at,'the agreed window is unchanged');

  foreach window_info in array array['{}'::jsonb,jsonb_build_object('startsAt',from_at),
    jsonb_build_object('endsAt',until_at),jsonb_build_object('startsAt',from_at,'endsAt',until_at+interval '1 minute')]
  loop
    agreed:=pg_temp.pick(host,pg_temp.apply_for(worker,pg_temp.task(host,1,
      jsonb_build_object('schedule',window_info||'{"kind":"FLEXIBLE"}'::jsonb))));
    details:=private.read_domain(worker,'schedule.get',jsonb_build_object('agreementId',agreed));
    perform pg_temp.expect(details->'flexibleDate'='null' and details->'startsAt'='null' and details->'endsAt'='null',
      'no single day can be inferred for empty, open-ended and multi-day windows');
  end loop;
  insert into private.blocks(by_user,blocked_user) values(host,worker);
  details:=private.read_domain(worker,'schedule.get',arg);
  perform pg_temp.expect(details->'flexibleDate'='null' and details->>'restricted'='true'
    and details#>>'{entry,note}'='Moj datum','a blocked view drops the hint but retains the private note');
  perform set_config('TimeZone',old_zone,true);
end $$;
