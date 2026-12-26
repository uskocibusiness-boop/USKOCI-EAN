-- Synthetic only. Run after 00_fixture.sql in a rollback-only transaction.
-- A user-selected audience is a search. It does not schedule a new invitation.
do $manual$
declare
  host uuid:=pg_temp.person('Author');
  worker uuid:=pg_temp.person('Worker','RS',true);
  peer uuid:=pg_temp.person('Peer','RS',true);
  job uuid:=pg_temp.task(host,2);
  ref jsonb:=jsonb_build_object('id',job);
  hit jsonb:=jsonb_build_array(ref);
  all_jobs jsonb:=jsonb_build_object('ids',array[job],'mode','ALL');
  mine jsonb:=all_jobs||'{"forMe":true}';
  prior uuid; fresh uuid; other uuid; notice uuid; page jsonb; detail jsonb;
begin
  select id into strict notice from private.alert_events
    where recipient_id=worker and kind='TASK_MATCH' and data->>'taskId'=job::text;
  perform pg_temp.expect(private.read_domain(worker,'home.feed','{}')->'suggestions' @> hit
    and private.read_domain(worker,'tasks.search',mine)->'items' @> hit,'initial match');
  prior:=pg_temp.apply_for(worker,job);
  perform pg_temp.expect(private.discover(worker,mine)->>'total'='0','pending is not a new opportunity');
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',prior,'version',1));
  page:=private.read_domain(worker,'tasks.search',mine);
  detail:=private.read_domain(worker,'tasks.get',ref);
  perform pg_temp.expect(page @> '{"total":1,"onSite":1,"next":null}' and page->'items' @> hit
    and page->'pins' @> hit and jsonb_array_length(page->'pins')=1
    and page#>'{items,0,applied}'='null' and detail @> '{"applicationId":null,"applied":null,"free":2}'
    and page::text not like '%45.25483%' and page::text not like '%19.8319%'
    and not (page#>'{items,0}')?'exactPlaces' and detail->'exactPlaces'='null',
    'manual audience sees the eligible job once as unsubmitted, with its public pin only');
  perform pg_temp.expect(private.discover(worker,all_jobs)->'items' @> hit
    and not private.read_domain(worker,'home.feed','{}')->'suggestions' @> hit
    and private.dispatch_job_matches(job,100)=0,'general search preserved and no new invitation');
  perform pg_temp.expect((select count(*)=1 and bool_and(e.id=notice)
    from private.alert_events e where e.recipient_id=worker and e.kind='TASK_MATCH' and e.data->>'taskId'=job::text)
    and (select count(*)=1 from private.push_queue where event_id=notice)
    and (select count(*)=1 and bool_and(state='WITHDRAWN') from private.applications
      where worker_id=worker and job_id=job),'no duplicate event, delivery or automatic application');

  perform private.write_domain(host,'account.block',jsonb_build_object('userId',worker));
  perform pg_temp.expect(private.discover(worker,mine)->>'total'='0','publisher block wins');
  perform private.write_domain(host,'account.unblock',jsonb_build_object('userId',worker));
  perform private.write_domain(worker,'account.block',jsonb_build_object('userId',host));
  perform pg_temp.expect(private.discover(worker,mine)->>'total'='0','worker block wins');
  perform private.write_domain(worker,'account.unblock',jsonb_build_object('userId',host));
  perform private.write_domain(worker,'work.pause','{"version":1,"confirm":true}');
  perform pg_temp.expect(private.discover(worker,mine)->>'total'='0'
    and private.discover(worker,all_jobs)->'items' @> hit,'pausing only removes personal results');
  perform private.write_domain(worker,'work.resume',
    '{"version":2,"previousIds":[],"confirmCapacity":true,"confirm":true}');

  perform pg_temp.pick(host,pg_temp.apply_for(peer,job));
  perform pg_temp.expect(private.discover(worker,mine)->>'total'='1'
    and private.discover(peer,mine)->>'total'='0','a free seat is for another worker, never a selected one');
  perform private.write_domain(host,'tasks.close',jsonb_build_object('id',job,'version',2,'confirm',true));
  perform pg_temp.expect(private.discover(worker,mine)->>'total'='0','closed job stays out');
  perform private.write_domain(host,'tasks.reopen',jsonb_build_object('id',job,'version',3,'confirm',true));
  perform pg_temp.expect(private.discover(worker,mine)->>'total'='1','reopening restores a free seat');
  fresh:=pg_temp.apply_for(worker,job);
  perform pg_temp.expect(fresh<>prior and private.discover(worker,mine)->>'total'='0',
    'a new explicit application is distinct and suppresses the task again');
  perform private.write_domain(host,'applications.decline',jsonb_build_object('id',fresh,'version',1));
  perform pg_temp.expect(private.discover(worker,mine)->>'total'='0'
    and private.discover(worker,all_jobs)->'items' @> hit,'a later decline wins despite a free seat');

  other:=pg_temp.task(host);
  mine:=jsonb_build_object('ids',array[other],'forMe',true);
  prior:=pg_temp.apply_for(worker,other);
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',prior,'version',1));
  perform pg_temp.pick(host,pg_temp.apply_for(peer,other));
  perform pg_temp.expect(private.discover(worker,mine)->>'total'='0','a filled job stays out');
end $manual$;

-- The profile can be activated after publication. Repeated withdrawals are
-- history, never additional cards or reasons for a notification.
do $remote$
declare
  host uuid:=pg_temp.person('Teacher');
  worker uuid:=pg_temp.person('Tutor');
  demand uuid:=gen_random_uuid(); offer uuid:=gen_random_uuid();
  service jsonb:='{"id":"a1300000-0000-4000-8000-000000000159","label":"Časovi engleskog jezika","modes":["REMOTE"]}';
  task uuid; first_id uuid; next_id uuid; scope jsonb; hit jsonb; page jsonb;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(demand,host,'NEED','RS','READY',1,jsonb_build_object('services',jsonb_build_array(service))||
      '{"title":"Čas engleskog jezika","description":"Priprema za ispit.","people":1,
        "schedule":{"kind":"FLEXIBLE"},"priceMode":"OFFERS"}'::jsonb);
  task:=(private.write_domain(host,'tasks.publish',jsonb_build_object('draftId',demand,'version',1))->>'id')::uuid;
  scope:=jsonb_build_object('forMe',true,'mode','REMOTE','ids',array[task]);
  hit:=jsonb_build_array(jsonb_build_object('id',task));
  perform pg_temp.expect(private.discover(worker,scope)->>'total'='0','no personal jobs without an active offer');
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(offer,worker,'WORKER','RS','READY',1,jsonb_build_object(
      'services',jsonb_build_array(service||'{"capacity":"PRIVATE"}'),'bio','Radim na daljinu.'));
  perform private.write_domain(worker,'work.accept',jsonb_build_object(
    'draftId',offer,'version',1,'profileVersion',0,'confirmCapacity',true));
  perform pg_temp.expect(private.discover(worker,scope)->'items' @> hit,'manual discovery after activation');
  first_id:=pg_temp.apply_for(worker,task,1,'{"amount":90000,"minimum":90000}');
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',first_id,'version',1));
  next_id:=pg_temp.apply_for(worker,task,1,'{"amount":85000,"minimum":85000}');
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',next_id,'version',1));
  page:=private.read_domain(worker,'tasks.search',scope);
  perform pg_temp.expect(first_id<>next_id and page @> '{"total":1,"onSite":0,"pins":null}'
    and jsonb_array_length(page->'items')=1 and page->'items' @> hit
    and not private.read_domain(worker,'home.feed','{}')->'suggestions' @> hit
    and not exists(select from private.alert_events where kind='TASK_MATCH' and recipient_id=worker
      and data->>'taskId'=task::text),'two withdrawals, one remote result, no unsolicited new invitation');
end $remote$;
