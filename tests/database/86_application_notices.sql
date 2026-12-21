-- Run with 00_fixture.sql in a rollback-only transaction. No provider calls.
create function pg_temp.alert_device(person_id uuid,device text) returns void language plpgsql as $$
declare sid uuid:=gen_random_uuid();
begin
  insert into auth.users(id,email_confirmed_at) values(person_id,now());
  insert into auth.sessions(id,user_id) values(sid,person_id);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',person_id,'role','authenticated',
    'session_id',sid,'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
  perform private.write_alerts(person_id,'alerts.register',jsonb_build_object(
    'installationKey',repeat(device,64),'token','ExpoPushToken[synthetic_notice_'||device||']'));
end $$;
create function pg_temp.cancel_task(author uuid,task uuid) returns void language plpgsql as $$
begin
  perform private.write_domain(author,'tasks.cancel',jsonb_build_object('id',task,'confirm',true,
    'version',(select version from private.jobs where id=task)));
end $$;

do $$
declare
  host uuid:=pg_temp.person('Iva');
  worker uuid:=pg_temp.person('Ilija','RS',true);
  other uuid:=pg_temp.person('Bora','RS',true);
  job uuid:=pg_temp.task(host,1,'{"title":"Bojenje zidova"}');
  application uuid;
  incoming private.alert_events;
  event private.alert_events;
  result jsonb;
begin
  perform private.dispatch_matches();
  select * into strict incoming from private.alert_events e where e.kind='TASK_MATCH'
    and e.recipient_id=worker and e.data->>'taskId'=job::text;
  result:=private.alert_summary(incoming,'PLACE');
  perform pg_temp.expect(result->>'title'='Bojenje zidova' and result->>'amount'='100001'
    and result->>'currency'='RSD' and result->>'place'='Novi Sad' and result->>'basis'='TOTAL'
    and private.alert_summary(incoming,'SUMMARY')='{"cue":"TASK_MATCH"}','public budget and opt-in detail');
  application:=pg_temp.apply_for(worker,job);
  select * into strict incoming from private.alert_events where kind='APPLICATION'
    and recipient_id=host and data->>'applicationId'=application::text;
  perform pg_temp.alert_device(host,'a');
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',application,'version',1));
  select * into strict event from private.alert_events e where e.cue='WITHDRAWN'
    and e.data->>'applicationId'=application::text;
  perform pg_temp.expect(event.kind='APPLICATION' and event.recipient_id=host
    and not private.alert_push_relevant(incoming) and private.alert_suppression(event) is null
    and private.alert_summary(incoming,'TASK')->>'cue'='APPLICATION'
    and private.alert_row(event)#>>'{summary,cue}'='WITHDRAWN','only owner notified on withdrawal');
  result:=private.read_domain(host,'alerts.open',jsonb_build_object('id',event.id));
  perform pg_temp.expect(result->>'kind'='APPLICATION' and result->'data'=jsonb_build_object(
    'taskId',job,'applicationId',application) and private.read_domain(host,'applications.get',
    jsonb_build_object('id',application))->>'state'='WITHDRAWN','existing client route and withdrawal state');
  begin
    perform private.read_domain(other,'alerts.open',jsonb_build_object('id',event.id));
    raise exception 'Unrelated reader opened a notice';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform pg_temp.expect((select state='READY' from private.push_queue where event_id=event.id),'withdrawal queued');
  perform pg_temp.cancel_task(host,job);
  perform pg_temp.expect(not private.alert_push_relevant(event) and not exists(
    select from private.alert_events where cue='TASK_CANCELLED' and data->>'applicationId'=application::text),
    'withdrawn candidate gets no cancellation and an unsent withdrawal becomes stale');
end $$;

do $$
declare
  host uuid:=pg_temp.person('Iva');
  selected uuid:=pg_temp.person('Pavle','RS',true);
  pending uuid:=pg_temp.person('Olga','RS',true);
  quiet uuid:=pg_temp.person('Teodor','RS',true);
  declined uuid:=pg_temp.person('Una','RS',true);
  job uuid:=pg_temp.task(host,2);
  picked uuid:=pg_temp.pick(host,pg_temp.apply_for(selected,job));
  application uuid:=pg_temp.apply_for(pending,job);
  silent_application uuid:=pg_temp.apply_for(quiet,job);
  rejected uuid:=pg_temp.apply_for(declined,job);
  event private.alert_events;
  result jsonb;
begin
  perform private.write_domain(host,'applications.decline',jsonb_build_object('id',rejected,'version',1));
  perform private.write_domain(host,'agreements.cancel',jsonb_build_object(
    'id',picked,'version',1,'confirm',true,'detail','Promena plana.'));
  perform pg_temp.alert_device(pending,'b');
  update private.preferences set agreements=false where user_id=quiet;
  perform pg_temp.cancel_task(host,job);
  perform pg_temp.expect((select count(*)=2 from private.alert_events e where e.cue='TASK_CANCELLED'
    and e.data->>'taskId'=job::text) and (select count(*)=1 from private.alert_events e
    where e.recipient_id=selected and e.cue='CANCELLED' and e.data->>'agreementId'=picked::text)
    and exists(select from private.alert_events e where e.recipient_id=declined and e.cue='DECLINED'
      and e.data->>'applicationId'=rejected::text),'exactly active applications, separate agreement notice');
  select * into strict event from private.alert_events e where e.recipient_id=pending and e.cue='TASK_CANCELLED';
  perform pg_temp.expect(event.kind='APPLICATION' and event.data->>'applicationId'=application::text
    and private.alert_suppression(event) is null and private.alert_push_relevant(event)
    and private.alert_summary(event,'SUMMARY')='{"cue":"TASK_CANCELLED"}'
    and not (private.alert_summary(event,'PLACE')?'place')
    and (select state='READY' from private.push_queue where event_id=event.id),'specific cancellation is deliverable');
  perform pg_temp.expect(exists(select from private.alert_events e join private.push_queue q on q.event_id=e.id
    where e.cue='TASK_CANCELLED' and e.recipient_id=quiet and e.data->>'applicationId'=silent_application::text
    and q.state='SUPPRESSED' and q.reason='PREFERENCE'),'disabled category keeps only inbox event');
  result:=private.read_domain(pending,'alerts.open',jsonb_build_object('id',event.id));
  perform pg_temp.expect(result->>'kind'='APPLICATION' and result->'data'=jsonb_build_object(
    'taskId',job,'applicationId',application) and private.read_domain(pending,'applications.get',
    jsonb_build_object('id',application))->>'state'='EXPIRED','legacy link remains authorised');
  perform private.write_domain(pending,'account.block',jsonb_build_object('userId',host));
  perform pg_temp.expect(not private.alert_visible(event) and private.alert_suppression(event)='UNAVAILABLE',
    'revoked access prevents an outstanding delivery');
end $$;

do $$
declare
  host uuid:=pg_temp.person('Iva');
  worker uuid:=pg_temp.person('Ilija','RS',true);
  other uuid:=pg_temp.person('Una','RS',true);
  job uuid:=pg_temp.task(host);
  application uuid:=pg_temp.apply_for(worker,job);
  filled uuid:=pg_temp.task(host);
  ignored uuid:=pg_temp.apply_for(worker,filled);
begin
  perform pg_temp.pick(host,pg_temp.apply_for(other,filled));
  update private.jobs set ends_at=now() where id=job;
  perform private.advance_work();
  perform pg_temp.expect((select count(*)=2 from private.applications
    where id in (application,ignored) and state='EXPIRED')
    and not exists(select from private.alert_events where cue in ('TASK_CANCELLED','WITHDRAWN')
      and data->>'taskId' in (job::text,filled::text)),'expiry and filled listings do not announce a cancellation');
end $$;
