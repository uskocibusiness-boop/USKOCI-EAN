-- Local 00_fixture.sql + BEGIN / ROLLBACK only. Plans are synthetic Gemini
-- decisions. All profile and publication writes go through the real domain.
create function pg_temp.dance_profile(person uuid, plans jsonb, area text default 'gn:784272',
  excluded uuid[] default '{}', accept_now boolean default true)
returns uuid language plpgsql as $$
declare
  draft uuid:=gen_random_uuid();
  facts jsonb;
begin
  select jsonb_build_object('services',jsonb_agg(p||'{"capacity":"PRIVATE"}'::jsonb),
    'excludedServiceIds',excluded)
    into facts from jsonb_array_elements(plans) p;
  if area is not null then
    facts:=facts||jsonb_build_object('territoryIds',array[area],
      'areas',array[(select name from private.territories where id=area and market='RS')]);
  end if;
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,person,'WORKER','RS','READY',1,facts);
  if accept_now then
    perform private.write_domain(person,'work.accept',jsonb_build_object(
      'draftId',draft,'version',1,'profileVersion',0,'confirmCapacity',true));
  end if;
  return draft;
end $$;

create function pg_temp.dance_task(author uuid, plan jsonb) returns uuid language sql volatile as $$
  select pg_temp.task(author,1,jsonb_build_object('title',plan->>'label',
    'description','Potreban je čas za dvoje početnika.','services',jsonb_build_array(plan)))
$$;

do $$
declare
  general uuid:=pg_temp.person('Maja');
  specialist uuid:=pg_temp.person('Luka');
  combined uuid:=pg_temp.person('Tara');
  excluding uuid:=pg_temp.person('Vera');
  outside uuid:=pg_temp.person('Mina');
  online_only uuid:=pg_temp.person('Pavle');
  dance_parent uuid:='a1300000-0000-4000-8000-000000000185';
  parent_plan jsonb:=jsonb_build_object('id',dance_parent,'label','Časovi plesa','modes',array['ON_SITE']);
  latin jsonb:=jsonb_build_object('id',null,'label','Časovi latino plesa','modes',array['ON_SITE'],
    'proposedAt',(select version from private.catalog_state where singleton),
    'parentId',dance_parent,'path','[{"kind":"SERVICE","label":"Časovi latino plesa"}]'::jsonb);
  sibling jsonb:=jsonb_build_object('id',null,'label','Časovi standardnih plesova','modes',array['ON_SITE'],
    'parentId',dance_parent,'path','[{"kind":"SERVICE","label":"Časovi standardnih plesova"}]'::jsonb);
  pending_draft uuid;
  first_task uuid; again uuid; other uuid; general_task uuid;
  child uuid; other_child uuid;
  version_before bigint;
  filters jsonb;
begin
  perform pg_temp.expect(exists(select from private.services where id=dance_parent and label='Časovi plesa')
    and not exists(select from private.service_names
      where name_key in (private.service_key(latin->>'label'),private.service_key(sibling->>'label'))),
    'the isolated catalogue has dance lessons but neither future specialization');
  select version into version_before from private.catalog_state where singleton;
  perform pg_temp.dance_profile(general,jsonb_build_array(parent_plan));
  perform pg_temp.dance_profile(outside,jsonb_build_array(parent_plan),'gn:792680');
  perform pg_temp.dance_profile(online_only,jsonb_build_array(parent_plan||'{"modes":["REMOTE"]}'),null);
  pending_draft:=pg_temp.dance_profile(specialist,jsonb_build_array(latin),accept_now=>false);
  perform pg_temp.expect((select version=version_before from private.catalog_state where singleton),
    'an unaccepted proposal cannot grow the catalogue');

  first_task:=pg_temp.dance_task(pg_temp.person('Jana'),latin);
  select service_id into strict child from private.jobs where id=first_task;
  perform pg_temp.expect(exists(select from private.services s where s.id=child and s.parent_id=dance_parent
      and s.kind='SERVICE' and s.source='DISCOVERED' and s.label=latin->>'label')
    and exists(select from jsonb_array_elements(private.interview_catalog()->'nodes') n
      where n->>'id'=child::text and n->>'parentId'=dance_parent::text)
    and private.covers_place(general,first_task,'RS') and not private.covers_place(outside,first_task,'RS')
    and exists(select from private.job_points p where p.job_id=first_task and p.position=1 and p.place_id='gn:3194360')
    and (select count(*)=1 and bool_and(user_id=general) from private.publication_matches
      where job_id=first_task and user_id in (general,specialist,outside,online_only)),
    'first Novi Sad task reaches an existing province-wide dance teacher, without broadening city or mode');

  -- A proposal already held by another person is accepted after the task
  -- won the ID. A second task uses only that ID, as a later interview would.
  perform private.write_domain(specialist,'work.accept',jsonb_build_object(
    'draftId',pending_draft,'version',1,'profileVersion',0,'confirmCapacity',true));
  perform pg_temp.expect((select count(*)=1 and bool_and(service_id=child) from private.offers where user_id=specialist)
    and (select private.fits_job(specialist,j) from private.jobs j where j.id=first_task)
    and (select count(*)=1 from private.service_names where name_key=private.service_key(latin->>'label'))
    and (select version=version_before+1 from private.catalog_state where singleton),
    'the same task and profile proposal share a single stable child and catalogue revision');
  latin:=(latin-array['path','parentId','proposedAt'])||jsonb_build_object('id',child);
  perform pg_temp.dance_profile(combined,jsonb_build_array(parent_plan,latin));
  perform pg_temp.dance_profile(excluding,jsonb_build_array(parent_plan),excluded=>array[child]);
  again:=pg_temp.dance_task(pg_temp.person('Zoran'),latin);
  general_task:=pg_temp.dance_task(pg_temp.person('Dara'),parent_plan);
  other:=pg_temp.dance_task(pg_temp.person('Marko'),sibling||jsonb_build_object(
    'proposedAt',(select version from private.catalog_state where singleton)));
  select service_id into strict other_child from private.jobs where id=other;
  perform pg_temp.expect((select service_id=child from private.jobs where id=again)
    and child<>other_child and private.service_matches(child,dance_parent,'ON_SITE')
    and not private.service_matches(dance_parent,child,'ON_SITE')
    and not private.service_matches(other_child,child,'ON_SITE')
    and (select count(*)=4 and bool_and(offered in
      (child,dance_parent,'a1300000-0000-4000-8000-000000000181','a1300000-0000-4000-8000-000000000145'))
      from private.service_reach where requested=child)
    and (select count(*)=1 and bool_and(service_id=dance_parent) from private.offers where user_id=general)
    and (select version=version_before+2 from private.catalog_state where singleton),
    'no duplicate node or copied offers, the specialist does not inherit the parent or sibling');

  perform pg_temp.expect(not exists(
    with actual as (
      select job_id,user_id,count(*) as copies from private.publication_matches
        where job_id in (again,other,general_task) and user_id in (general,specialist,combined,excluding,outside,online_only)
        group by job_id,user_id
    ), expected(job_id,user_id) as (values
      (again,general),(again,specialist),(again,combined),
      (other,general),(other,excluding),(other,combined),
      (general_task,general),(general_task,excluding),(general_task,combined))
    select from actual a full join expected e using(job_id,user_id)
      where a.copies is distinct from 1 or e.user_id is null
  ),'one recipient per job even with overlapping offers, respecting exclusions, mode and territory');
  filters:=jsonb_build_object('forMe',true,'ids',array[first_task,again,general_task,other]);
  perform pg_temp.expect((private.discover(general,filters)->>'total')::int=4
    and (private.discover(combined,filters)->>'total')::int=4
    and (private.discover(specialist,filters)->>'total')::int=2
    and (private.discover(excluding,filters)->>'total')::int=2
    and (private.discover(outside,filters)->>'total')::int=0
    and (private.discover(online_only,filters)->>'total')::int=0,
    'the filtered map agrees with eligibility including the task published before the specialist joined');

  -- The same, unchanged offers also cover a later grandchild. A real local
  -- installation is needed to distinguish queued push from inbox only.
  declare
    sid uuid:=gen_random_uuid();
    salsa uuid;
  begin
    insert into auth.users(id,email_confirmed_at) values(specialist,now());
    insert into auth.sessions(id,user_id) values(sid,specialist);
    perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',specialist,
      'session_id',sid,'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
    set local role authenticated;
    perform public.uskoci_commit('alerts.register',jsonb_build_object('installationKey',repeat('a',64),
      'token','ExpoPushToken[synthetic_dance_route]'),gen_random_uuid());
    reset role;
    salsa:=pg_temp.dance_task(pg_temp.person('Ina'),jsonb_build_object('id',null,'parentId',child,
      'label','Časovi salse','path','[{"kind":"SERVICE","label":"Časovi salse"}]'::jsonb,
      'modes',array['ON_SITE'],'proposedAt',(select version from private.catalog_state where singleton)));
    filters:=jsonb_build_object('forMe',true,'ids',array[salsa]);
    perform pg_temp.expect((private.discover(general,filters)->>'total')::int=1
      and (private.discover(specialist,filters)->>'total')::int=1
      and (private.discover(excluding,filters)->>'total')::int=0
      and (select count(distinct recipient_id)=3 and count(*)=3
        and bool_and(recipient_id in (general,specialist,combined)) from private.alert_events
        where kind='TASK_MATCH' and data->>'taskId'=salsa::text)
      and (select count(*)=1 and bool_and(q.state='READY' and d.owner_id=specialist)
        from private.alert_events e join private.push_queue q on q.event_id=e.id
        join private.push_devices d on d.id=q.device_id
        where e.kind='TASK_MATCH' and e.data->>'taskId'=salsa::text and e.recipient_id=specialist),
      'a newly published grandchild reaches eligible ancestors and queues one push for the linked device');
  end;
end $$;
