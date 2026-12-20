-- Reconcile search, including pins, with the individual access predicates.
-- Run only against the rollback fixture. No persistent staff grants.
create function pg_temp.assert_discovery(viewer uuid,job uuid,reason text) returns void
language plpgsql as $$
declare
  j private.jobs;
  market_id text;
  expected boolean;
  reply jsonb;
  card jsonb;
begin
  select * into strict j from private.jobs where id=job;
  select market into strict market_id from private.accounts where id=viewer;
  expected:=private.is_open(j) and j.published_at<=now() and (viewer=j.owner_id or (
    private.allowed(j.owner_id) and not private.contact_restricted(viewer,j.owner_id)
    and (private.route_allowed(market_id,j,'PRIVATE') or private.route_allowed(market_id,j,'BUSINESS'))));
  reply:=private.read_domain(viewer,'tasks.search',jsonb_build_object('ids',array[job],'mode','ALL'));
  card:=private.job_card(viewer,j);
  perform pg_temp.expect((reply->>'total')::int=expected::int and
    (reply->>'onSite')::int=(expected and j.mode='ON_SITE')::int and
    jsonb_array_length(reply->'items')=expected::int and
    jsonb_array_length(reply->'pins')=(expected and j.mode='ON_SITE')::int,reason);
  if expected then
    perform pg_temp.expect((reply#>'{items,0}')-'meters'=card and
      (j.mode='REMOTE' or reply#>>'{pins,0,id}'=job::text)
      and reply::text not like '%Ulaz u dvorištu%',reason||' / public card');
  else
    perform pg_temp.expect(reply->'items'='[]' and reply->'pins'='[]' and reply->'next'='null'
      and position(job::text in reply::text)=0,reason||' / no trace in pins or cursor');
  end if;
  perform pg_temp.expect((card->>'restricted')::boolean=private.task_restricted(job)
    and ((card->>'state'='EXPIRED')=(j.state='OPEN' and not private.is_open(j)))
    and (not private.task_restricted(job) or (card->>'title'='…' and card->'places'='[]')),
    reason||' / restricted card');
end $$;

create function pg_temp.mask_reading(kind text,target uuid,subject uuid,peer uuid default null)
returns uuid language plpgsql as $$
declare
  staff uuid:=pg_temp.person('Kontrola');
  case_id uuid:=gen_random_uuid();
  event_id uuid:=gen_random_uuid();
  decision uuid:=gen_random_uuid();
begin
  insert into private.support_cases(id,owner_id,topic,target_kind,target_id,author_id,status)
    values(case_id,staff,'PRIVACY',kind,target,subject,'DECIDED');
  insert into private.support_events(id,case_id,version,actor_id,role,kind)
    values(event_id,case_id,1,staff,'AGENT','DECIDE');
  insert into private.support_decisions(id,case_id,event_id,operator_id,outcome,reason,explanation)
    values(decision,case_id,event_id,staff,'ACCEPTED','PRIVACY','Provera skrivanja zapisa');
  insert into private.support_measures(source_decision_id,subject_id,target_kind,target_id,basis,other_id)
    values(decision,subject,kind,target,'PRIVACY',peer);
  return decision;
end $$;

do $$
declare
  host uuid:=pg_temp.person('Irena');
  viewer uuid:=pg_temp.person('Vlada','RS',true);
  other uuid:=pg_temp.person('Aleksa');
  job uuid:=pg_temp.task(host);
  second_job uuid:=pg_temp.task(viewer);
  measure uuid;
  duplicate uuid;
  card jsonb;
  application uuid;
  agreement uuid;
  status_value text;
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','private.discover(uuid,jsonb)','execute')
    and not has_function_privilege('anon','private.job_card(uuid,private.jobs)','execute'),
    'no new access to internals');
  perform pg_temp.assert_discovery(viewer,job,'unrestricted job');
  perform pg_temp.assert_discovery(host,job,'own job');
  application:=pg_temp.apply_for(viewer,job);
  perform pg_temp.expect(private.discover(host,jsonb_build_object('ids',array[job]))#>>'{items,0,pending}'='1'
    and private.discover(viewer,jsonb_build_object('ids',array[job]))#>>'{items,0,applied}'='PENDING',
    'one pending application, different role-specific fields');
  insert into private.blocks(by_user,blocked_user) values(host,viewer);
  perform pg_temp.assert_discovery(viewer,job,'publisher block');
  perform pg_temp.assert_discovery(host,second_job,'viewer block');
  perform pg_temp.expect(private.discover(host,jsonb_build_object('ids',array[job]))#>>'{items,0,pending}'='0',
    'blocked pending application is not counted');
  delete from private.blocks where by_user=host and blocked_user=viewer;

  agreement:=pg_temp.pick(host,pg_temp.apply_for(viewer,pg_temp.task(host)));
  measure:=pg_temp.mask_reading('AGREEMENT',agreement,host,viewer);
  perform pg_temp.assert_discovery(viewer,job,'agreement measure forward');
  perform pg_temp.assert_discovery(host,second_job,'agreement measure reverse');
  perform pg_temp.assert_discovery(other,job,'agreement measure is pair specific');
  update private.support_measures set lifted_at=now(),lifted_by=measure where source_decision_id=measure;
  perform pg_temp.assert_discovery(viewer,job,'lifted contact measure');

  measure:=pg_temp.mask_reading('TASK',job,host);
  duplicate:=pg_temp.mask_reading('TASK',job,host);
  perform pg_temp.assert_discovery(viewer,job,'moderated task');
  perform pg_temp.assert_discovery(host,job,'own moderated task');
  update private.support_measures set lifted_at=now(),lifted_by=measure where source_decision_id=measure;
  perform pg_temp.assert_discovery(viewer,job,'second measure still stands');
  update private.support_measures set lifted_at=now(),lifted_by=duplicate where source_decision_id=duplicate;
  perform pg_temp.assert_discovery(viewer,job,'all measures lifted');

  measure:=pg_temp.mask_reading('PERSON',host,host);
  perform pg_temp.assert_discovery(viewer,job,'profile measure does not hide a task');
  perform pg_temp.expect(private.discover(viewer,jsonb_build_object('ids',array[job]))#>'{items,0,owner,name}'='null',
    'profile measure still hides the name');
  update private.support_measures set lifted_at=now(),lifted_by=measure where source_decision_id=measure;
  insert into private.acceptances(user_id,market,language,terms_version,privacy_version,confirmed_adult)
    values(host,'RS','sr-Latn','earlier','earlier',true);
  perform pg_temp.assert_discovery(viewer,job,'history does not multiply jobs');
  update private.acceptances set terms_version='old' where user_id=host and terms_version='trial.1';
  perform pg_temp.assert_discovery(viewer,job,'obsolete terms');
  update private.acceptances set terms_version='trial.1',privacy_version='old' where user_id=host and terms_version='old';
  perform pg_temp.assert_discovery(viewer,job,'obsolete privacy');
  update private.acceptances set privacy_version='trial.1' where user_id=host and privacy_version='old';
  foreach status_value in array array['SUSPENDED','CLOSING','REMOVED','ACTIVE'] loop
    update private.accounts set status=status_value where id=host;
    perform pg_temp.assert_discovery(viewer,job,'publisher status '||status_value);
    if status_value in ('CLOSING','REMOVED') then
      select private.job_card(viewer,j) into card from private.jobs j where j.id=job;
      perform pg_temp.expect(card#>'{owner,id}'='null' and card#>'{owner,name}'='null',
        'a closing publisher leaves no identity on the card');
    end if;
  end loop;
end $$;
