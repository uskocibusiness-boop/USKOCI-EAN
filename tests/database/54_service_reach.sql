-- Existing profiles must match a new child immediately, including on
-- its first publication. Never duplicate a recipient with two offers.
do $$
declare
  owner_id uuid:=pg_temp.person('Nina');
  broad uuid:=pg_temp.person('Miloš','RS',true);
  narrow uuid:=pg_temp.person('Vuk','RS',true);
  both_ids uuid:=pg_temp.person('Ana','RS',true);
  omit uuid:=pg_temp.person('Petar','RS',true);
  parent uuid:='a1300000-0000-4000-8000-000000000004';
  paint uuid:='a1300000-0000-4000-8000-000000000005';
  skim uuid:='a1300000-0000-4000-8000-000000000006';
  task uuid;
  standard uuid;
  child uuid;
  offer jsonb:=jsonb_build_object('id',null,'modes',array['ON_SITE'],'label','Mašinsko gletovanje plafona',
    'parentId',skim,'path',jsonb_build_array(jsonb_build_object('kind','SERVICE','label','Mašinsko gletovanje plafona')));
begin
  perform pg_temp.expect(not has_table_privilege('authenticated','private.service_reach','select')
    and not has_function_privilege('authenticated','private.index_services(uuid[])','execute'),'private closure');
  perform pg_temp.expect(not exists(
    with recursive before(requested,offered,parent_id) as (
      select id,id,parent_id from private.services where kind='SERVICE'
      union all
      select t.requested,a.id,a.parent_id from before t join private.services a on a.id=t.parent_id where a.kind='SERVICE'
    )
    select from before b full join private.service_reach r using(requested,offered)
    where r.offered is null or b.offered is null
  ),'all original paths and only those paths');
  update private.offers set service_id=parent where user_id in (broad,omit,both_ids);
  update private.offers set service_id=skim where user_id=narrow;
  insert into private.offers(user_id,service_id,mode,capacity) values(both_ids,skim,'ON_SITE','PRIVATE');
  update private.work_profiles set excluded=array[skim] where user_id=omit;
  standard:=pg_temp.task(owner_id);
  task:=pg_temp.task(owner_id,1,jsonb_build_object('services',jsonb_build_array(offer||jsonb_build_object(
    'proposedAt',(select version from private.catalog_state where singleton)))));
  select service_id into child from private.jobs where id=task;
  perform pg_temp.expect(child<>skim and private.resolve_service(offer)=child and
     private.service_matches(child,parent,'ON_SITE') and private.service_matches(child,skim,'ON_SITE')
     and not private.service_matches(child,paint,'ON_SITE') and not private.service_matches(child,parent,'REMOTE')
     and not private.service_matches(child,parent,'ON_SITE',array[skim]),'new descendants and excluded branches');
  perform pg_temp.expect((select count(*)=3 from private.publication_matches where job_id=task
     and user_id in (broad,narrow,omit,both_ids)) and not exists(
        select from private.publication_matches where job_id=task and user_id=omit),'first publication exactly once');
  perform pg_temp.expect((select count(*)=3 from private.publication_matches where job_id=standard
     and user_id in (broad,narrow,omit,both_ids)) and not exists(
        select from private.publication_matches where job_id=standard and user_id=narrow),'specialist not notified for sibling');
  perform pg_temp.expect((private.discover(narrow,jsonb_build_object('ids',array[task,standard],'forMe',true))->>'total')::int=1
     and (private.discover(broad,jsonb_build_object('ids',array[task,standard],'forMe',true))->>'total')::int=2,
     'same coverage on the map');
  update private.services set modes=modes where id=child;
  perform pg_temp.expect((select count(*)=5 and bool_and(offered in
    (child,skim,parent,'a1300000-0000-4000-8000-000000000003','a1300000-0000-4000-8000-000000000002'))
    from private.service_reach where requested=child),'no duplicate after modes update');
end $$;
