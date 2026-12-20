-- Use after tests/database/00_fixture.sql inside BEGIN ... ROLLBACK.
do $$
declare
  owner_id uuid:=pg_temp.person('Alerts owner');
  helper uuid:=pg_temp.person('Alerts helper','RS',true);
  j uuid:=pg_temp.task(owner_id);
  app uuid:=pg_temp.apply_for(helper,j);
  g uuid;
  e private.alert_events;
begin
  select * into strict e from private.alert_events x where x.recipient_id=owner_id and x.kind='APPLICATION'
    and x.data->>'applicationId'=app::text;
  perform pg_temp.expect(private.alert_push_relevant(e),'Pending application should reach the author');
  update private.jobs set ends_at=now()-interval '1 second' where id=j;
  perform pg_temp.expect(not private.alert_push_relevant(e),'Expired request must not notify');
  update private.jobs set ends_at=null where id=j;
  g:=pg_temp.pick(owner_id,app);
  perform pg_temp.expect(not private.alert_push_relevant(e),'Selected application must not notify as pending');
  select * into strict e from private.alert_events x where x.recipient_id=helper and x.kind='SELECTION'
    and x.data->>'agreementId'=g::text;
  perform pg_temp.expect(private.alert_push_relevant(e),'A full job must still notify its selection');
  update private.jobs set ends_at=now()-interval '1 hour' where id=j;
  perform pg_temp.expect(private.alert_push_relevant(e),'Selection has no later acceptance deadline');
  update private.agreements set state='CANCELLED' where id=g;
  perform pg_temp.expect(not private.alert_push_relevant(e),'Cancelled agreement must stop late selection push');
end $$;
