-- 00_fixture.sql + this contract in a rollback-only transaction. Every
-- service decision is synthetic. Exercise real acceptance and publication.
create function pg_temp.seed_id(n integer) returns uuid language sql immutable as $$
  select ('a1300000-0000-4000-8000-000000000'||lpad(n::text,3,'0'))::uuid
$$;
create function pg_temp.on_site(n integer) returns jsonb language sql stable as $$
  select jsonb_build_object('id',s.id,'label',s.label,'modes',array['ON_SITE'])
    from private.services s where s.id=pg_temp.seed_id(n)
$$;
create function pg_temp.broad_worker(label text,choices integer[],omit integer[] default '{}',
  area text default 'gn:784272') returns uuid language plpgsql as $$
declare
  worker uuid:=pg_temp.person(label); draft uuid:=gen_random_uuid();
  skills jsonb; facts jsonb;
begin
  select jsonb_agg(pg_temp.on_site(n)||'{"capacity":"PRIVATE"}'::jsonb order by n)
    into skills from unnest(choices) n;
  facts:=jsonb_build_object('services',skills,'territoryIds',array[area],
    'areas',array[(select name from private.territories where id=area and market='RS')],
    'excludedServiceIds',array(select pg_temp.seed_id(n) from unnest(omit) n));
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,worker,'WORKER','RS','READY',1,facts);
  perform private.write_domain(worker,'work.accept',jsonb_build_object(
    'draftId',draft,'version',1,'profileVersion',0,'confirmCapacity',true));
  return worker;
end $$;

create function pg_temp.broad_task(host uuid,plan jsonb) returns uuid language sql volatile as $$
  select pg_temp.task(host,1,jsonb_build_object('title',plan->>'label',
    'description','Potrebno je završiti radove u praznom stanu.','services',jsonb_build_array(plan)))
$$;

-- Restrict every comparison to this test's own accounts. The silent worker
-- remains eligible for search but must not be enqueued or notified.
create function pg_temp.check_recipients(jid uuid,cohort uuid[],expected uuid[],silent uuid)
returns void language plpgsql as $$
declare eligible uuid[]; notified uuid[]; action text;
begin
  select array(select x from unnest(expected) x order by x) into eligible;
  notified:=array_remove(eligible,silent);
  select s.label into action from private.jobs j join private.services s on s.id=j.service_id where j.id=jid;
  perform pg_temp.expect(array(select w from unnest(cohort) w cross join private.jobs j
    where j.id=jid and private.fits_job(w,j) order by w)=eligible,'current profile match for '||action);
  -- The fixture publishes at most six jobs. Home can therefore show all
  -- matches, including new descendants and profiles with alerts disabled.
  perform pg_temp.expect(array(select w from unnest(cohort) w
    where private.read_domain(w,'home.feed','{}')->'suggestions'
      @> jsonb_build_array(jsonb_build_object('id',jid)) order by w)=eligible,
    'home matches the same profiles for '||action);
  perform pg_temp.expect(array(select w from unnest(cohort) w
    where private.discover(w,jsonb_build_object('ids',array[jid],'mode','ALL','forMe',true))->>'total'='1'
    order by w)=eligible,'personal search matches the same profiles for '||action);
  perform pg_temp.expect(array(select m.user_id from private.publication_matches m
    where m.job_id=jid and m.user_id=any(cohort) order by m.user_id)=notified,
    'one queue entry per consenting recipient for '||action);
  perform private.dispatch_job_matches(jid,100);
  perform private.dispatch_job_matches(jid,100);
  perform pg_temp.expect(array(select e.recipient_id from private.alert_events e
    where e.kind='TASK_MATCH' and e.data->>'taskId'=jid::text and e.recipient_id=any(cohort)
    order by e.recipient_id)=notified and not exists(select from private.publication_matches m
    where m.job_id=jid and m.user_id=any(cohort) and m.processed_at is null),
    'delivery matches the real audience exactly once for '||action);
end $$;

do $$
declare
  root_id uuid:=pg_temp.seed_id(1);
  home_id uuid:=pg_temp.seed_id(2);
  finish_id uuid:=pg_temp.seed_id(3);
  painting_id uuid:=pg_temp.seed_id(4);
  wall_id uuid:=pg_temp.seed_id(5);
  host uuid:=pg_temp.person('Autor');
  all_home uuid; broad uuid; painter uuid; walls uuid; tiles uuid; omit_paint uuid;
  overlap uuid; elsewhere uuid; silent uuid; omit_finish uuid; cohort uuid[];
  base bigint; job_broad uuid; job_walls uuid; job_tiles uuid; job_other uuid;
  first_task uuid; repeat_task uuid; child uuid; new_plan jsonb; conditions jsonb; saved jsonb;
begin
  perform pg_temp.expect((select count(*)=1 and bool_and(id=root_id and kind='ROOT')
      from private.services where kind<>'SERVICE')
    and not exists(select from private.service_reach where offered=root_id or requested=root_id),
    'only the root is a container and it cannot cover any service');
  perform pg_temp.expect(private.resolve_service(pg_temp.on_site(3))=finish_id
    and exists(select from jsonb_array_elements(private.interview_catalog()->'nodes') n
      where n->>'id'=finish_id::text and n->>'kind'='SERVICE'
        and n->>'label'='Završni građevinski radovi' and n->'modes'?'ON_SITE')
    and (select bool_and(private.service_matches(pg_temp.seed_id(n),finish_id,'ON_SITE'))
      from generate_series(3,20) n)
    and not private.service_matches(finish_id,painting_id,'ON_SITE')
    and not private.service_matches(pg_temp.seed_id(22),finish_id,'ON_SITE')
    and not private.service_matches(wall_id,finish_id,'REMOTE'),
    'the existing ID covers itself and all 17 original finishing descendants, never the reverse or another mode');
  select version into base from private.catalog_state where singleton;
  all_home:=pg_temp.broad_worker('Mira',array[2]);
  broad:=pg_temp.broad_worker('Luka',array[3]);
  painter:=pg_temp.broad_worker('Nataša',array[4]);
  walls:=pg_temp.broad_worker('David',array[5]);
  tiles:=pg_temp.broad_worker('Tara',array[13]);
  omit_paint:=pg_temp.broad_worker('Nikola',array[3],array[4]);
  overlap:=pg_temp.broad_worker('Milica',array[3,4,5]);
  elsewhere:=pg_temp.broad_worker('Ivan',array[3],area=>'gn:792680');
  silent:=pg_temp.broad_worker('Vera',array[3]);
  omit_finish:=pg_temp.broad_worker('Milan',array[2],array[3]);
  update private.preferences set tasks=false where user_id=silent;
  cohort:=array[all_home,broad,painter,walls,tiles,omit_paint,overlap,elsewhere,silent,omit_finish];
  saved:=private.read_domain(broad,'work.profile',jsonb_build_object('userId',broad));
  perform pg_temp.expect(jsonb_array_length(saved->'services')=1
    and saved#>>'{services,0,id}'=finish_id::text and (select count(*)=1 and bool_and(service_id=finish_id)
      from private.offers where user_id=broad),'one broad offer, no copies of all descendants');

  job_broad:=pg_temp.broad_task(host,pg_temp.on_site(3));
  job_walls:=pg_temp.broad_task(host,pg_temp.on_site(5));
  job_tiles:=pg_temp.broad_task(host,pg_temp.on_site(14));
  job_other:=pg_temp.broad_task(host,pg_temp.on_site(22));
  perform pg_temp.expect((select service_id=finish_id from private.jobs where id=job_broad)
    and (select version=base from private.catalog_state where singleton),
    'using a higher-level ID does not create a substitute service or expand the catalogue');
  perform pg_temp.check_recipients(job_broad,cohort,array[all_home,broad,omit_paint,overlap,silent],silent);
  perform pg_temp.check_recipients(job_walls,cohort,array[all_home,broad,painter,walls,overlap,silent],silent);
  perform pg_temp.check_recipients(job_tiles,cohort,array[all_home,broad,tiles,omit_paint,overlap,silent],silent);
  perform pg_temp.check_recipients(job_other,cohort,array[all_home,omit_finish],silent);

  -- The first publication adds one descendant four levels below the top
  -- service. No worker resaves the original profile.
  new_plan:=jsonb_build_object('id',null,'parentId',wall_id,'proposedAt',base,'modes',array['ON_SITE'],
    'label','Krečenje zidova prirodnim pigmentima',
    'path','[{"kind":"SERVICE","label":"Krečenje zidova prirodnim pigmentima"}]'::jsonb);
  first_task:=pg_temp.broad_task(host,new_plan);
  select service_id into strict child from private.jobs where id=first_task;
  perform pg_temp.expect((select parent_id=wall_id and kind='SERVICE' and source='DISCOVERED'
      from private.services where id=child)
    and array(select r.offered from private.service_reach r where r.requested=child order by r.offered)
      =array(select x from unnest(array[home_id,finish_id,painting_id,wall_id,child]) x order by x)
    and not private.service_matches(child,finish_id,'ON_SITE',array[painting_id])
    and not private.service_matches(child,home_id,'ON_SITE',array[finish_id])
    and (select child=any(s.onsite) and not (child=any(s.remote)) from private.offered_services(broad) s)
    and (select not (child=any(s.onsite)) from private.offered_services(omit_paint) s),
    'future reach includes exactly the child and its ancestors, unless an exclusion removes the subtree');
  perform pg_temp.check_recipients(first_task,cohort,array[all_home,broad,painter,walls,overlap,silent],silent);
  repeat_task:=pg_temp.broad_task(host,(new_plan-array['parentId','path','proposedAt'])||jsonb_build_object('id',child));
  perform pg_temp.check_recipients(repeat_task,cohort,array[all_home,broad,painter,walls,overlap,silent],silent);
  perform pg_temp.expect((select service_id=child from private.jobs where id=repeat_task)
    and (select version=base+1 from private.catalog_state where singleton)
    and (select count(*)=1 and bool_and(service_id=finish_id) from private.offers where user_id=broad),
    'direct ID reuse does not duplicate services or touch the original subscription');

  conditions:=jsonb_build_object('forMe',true,'ids',array[job_broad,job_walls,job_tiles,job_other,first_task,repeat_task]);
  perform pg_temp.expect((private.discover(all_home,conditions)->>'total')::int=6
    and (private.discover(broad,conditions)->>'total')::int=5
    and (private.discover(silent,conditions)->>'total')::int=5
    and (private.discover(overlap,conditions)->>'total')::int=5
    and (private.discover(painter,conditions)->>'total')::int=3
    and (private.discover(walls,conditions)->>'total')::int=3
    and (private.discover(tiles,conditions)->>'total')::int=1
    and (private.discover(omit_paint,conditions)->>'total')::int=2
    and (private.discover(omit_finish,conditions)->>'total')::int=1
    and (private.discover(elsewhere,conditions)->>'total')::int=0,
    'map discovery agrees with coverage, region and exclusions, including muted profiles');
end $$;

-- Inverse of the valid wide offer with a specific exception above.
do $$
begin
  begin
    perform pg_temp.broad_worker('excluded-ancestor',array[4],array[3]);
    raise exception 'A worker cannot offer a service inside their own excluded branch';
  exception when raise_exception then
    if sqlerrm<>'INVALID_EXCLUSION' then raise; end if;
  end;
end $$;
