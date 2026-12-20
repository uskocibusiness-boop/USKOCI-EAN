-- The publisher opts into ascending keysets. The old client and personal
-- outcome views must not lose an application when contact is blocked.
do $$
declare
  publisher uuid:=pg_temp.person('Ana');
  hidden uuid:=pg_temp.person('Mina','RS',true);
  one uuid:=pg_temp.person('Luka','RS',true);
  two uuid:=pg_temp.person('Marko','RS',true);
  later uuid:=pg_temp.person('Una','RS',true);
  job uuid:=pg_temp.task(publisher);
  masked uuid:=pg_temp.apply_for(hidden,job);
  a uuid:=pg_temp.apply_for(one,job);
  b uuid:=pg_temp.apply_for(two,job);
  c uuid;
  oldest uuid:=least(a,b);
  second_id uuid:=greatest(a,b);
  legacy jsonb:=jsonb_build_object('taskId',job,'limit',2);
  queue jsonb:=legacy||'{"firstSubmitted":true,"limit":1}';
  page jsonb;
  cursor_body jsonb;
begin
  update private.applications set applied_at=now()-interval '2 minutes' where id=masked;
  update private.applications set applied_at=now()-interval '1 minute' where id in (a,b);
  insert into private.blocks(by_user,blocked_user) values(hidden,publisher);
  page:=private.read_domain(publisher,'applications.list',queue);
  perform pg_temp.expect(jsonb_array_length(page)=1 and page#>>'{0,id}'=oldest::text,
    'skip a restricted contact before limit, split equal timestamps by id');
  cursor_body:=jsonb_build_object('before',page#>'{0,appliedAt}','beforeId',page#>'{0,id}');
  c:=pg_temp.apply_for(later,job);
  page:=private.read_domain(publisher,'applications.list',queue||cursor_body||'{"limit":2}');
  perform pg_temp.expect(jsonb_array_length(page)=2 and page#>>'{0,id}'=second_id::text and page#>>'{1,id}'=c::text,
    'strict ascending continuation includes a new application');
  cursor_body:=jsonb_build_object('before',page#>'{1,appliedAt}','beforeId',page#>'{1,id}');
  perform pg_temp.expect(private.read_domain(publisher,'applications.list',queue||cursor_body)='[]','end of queue');
  page:=private.read_domain(publisher,'applications.list',legacy);
  perform pg_temp.expect(page#>>'{0,id}'=c::text and page#>>'{1,id}'=second_id::text
    and page=private.read_domain(publisher,'applications.list',legacy||'{"firstSubmitted":false}'),
    'old clients keep newest first');
  cursor_body:=jsonb_build_object('before',page#>'{1,appliedAt}','beforeId',page#>'{1,id}');
  page:=private.read_domain(publisher,'applications.list',legacy||cursor_body);
  perform pg_temp.expect(page#>>'{0,id}'=oldest::text and page#>>'{1,id}'=masked::text and
    page->1 @> '{"blocked":true,"worker":null,"note":null}','descending legacy cursor and masking');
  page:=private.read_domain(hidden,'applications.mine','{}');
  perform pg_temp.expect(page#>>'{0,id}'=masked::text and page->0 @> '{"state":"PENDING","blocked":true,"task":null}',
    'personal outcome stays visible');
  perform private.write_domain(later,'applications.withdraw',jsonb_build_object('id',c,'version',1));
  perform pg_temp.expect(jsonb_array_length(private.read_domain(publisher,'applications.list',
    queue||'{"pending":true,"limit":25}'))=2 and jsonb_array_length(private.read_domain(publisher,
    'applications.list',queue||'{"limit":25}'))=3,'pending filter is still optional');
  begin
    perform private.read_domain(one,'applications.list',queue);
    raise exception 'exposed another applicant';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
end $$;

-- Only the application author receives a hint, even if the public job is
-- available to everyone. No edits or draft creation are part of the read.
do $$
declare
  publisher uuid:=pg_temp.person('Jovan');
  worker uuid:=pg_temp.person('Vera','RS',true);
  other_person uuid:=pg_temp.person('Vuk');
  paint uuid:='a1300000-0000-4000-8000-000000000005';
  broad uuid:='a1300000-0000-4000-8000-000000000004';
  sibling uuid:='a1300000-0000-4000-8000-000000000006';
  design uuid:='a1300000-0000-4000-8000-000000000077';
  job uuid:=pg_temp.task(publisher);
  app uuid:=pg_temp.apply_for(worker,job);
  details jsonb:=jsonb_build_object('id',app);
  page jsonb;
  second_job uuid;
  second_app uuid;
  ticket uuid:=gen_random_uuid();
  event uuid:=gen_random_uuid();
  decision uuid:=gen_random_uuid();
begin
  perform pg_temp.expect(not (private.read_domain(worker,'applications.get',details) ? 'suggestedService'),
    'exact service already offered');
  update private.offers set service_id=broad where user_id=worker;
  perform pg_temp.expect(not (private.read_domain(worker,'applications.get',details) ? 'suggestedService'),
    'a parent service covers its descendants');
  update private.offers set service_id=sibling where user_id=worker;
  page:=private.read_domain(worker,'applications.get',details);
  perform pg_temp.expect(page @> '{"suggestedService":"Krečenje zidova","mine":true,"state":"PENDING"}'
    and (select count(*)=1 and bool_and(service_id=sibling) from private.offers where user_id=worker),
    'sibling service is different and no offer is written');
  perform pg_temp.expect(not (private.read_domain(publisher,'applications.get',details) ? 'suggestedService')
    and not (private.read_domain(worker,'applications.mine','{}')->0 ? 'suggestedService')
    and not (private.read_domain(publisher,'applications.list',
      jsonb_build_object('taskId',job,'firstSubmitted',true))->0 ? 'suggestedService'),'detail only, never the publisher');
  begin
    perform private.read_domain(other_person,'applications.get',details);
    raise exception 'exposed private application';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  update private.work_profiles set excluded=array[paint] where user_id=worker;
  perform pg_temp.expect(not (private.read_domain(worker,'applications.get',details) ? 'suggestedService'),
    'do not reintroduce an excluded service');
  update private.work_profiles set excluded=array[broad] where user_id=worker;
  perform pg_temp.expect(not (private.read_domain(worker,'applications.get',details) ? 'suggestedService'),
    'do not reintroduce an excluded subtree');
  update private.work_profiles set excluded='{}',active=false where user_id=worker;
  perform pg_temp.expect(not (private.read_domain(worker,'applications.get',details) ? 'suggestedService'),'paused profile');
  update private.work_profiles set active=true where user_id=worker;
  insert into private.blocks(by_user,blocked_user) values(publisher,worker);
  page:=private.read_domain(worker,'applications.get',details);
  perform pg_temp.expect(page @> '{"blocked":true,"task":null}' and not (page ? 'suggestedService')
    and private.read_domain(publisher,'applications.list',jsonb_build_object('taskId',job,'firstSubmitted',true))='[]',
    'publisher block masks the task and removes this candidate from the queue');
  delete from private.blocks where by_user=publisher and blocked_user=worker;
  second_job:=pg_temp.task(publisher,1,'{"title":"Dizajn enterijera","services":[
    {"id":"a1300000-0000-4000-8000-000000000077","label":"Dizajn enterijera","modes":["ON_SITE"]}]}');
  second_app:=pg_temp.apply_for(worker,second_job);
  update private.offers set service_id=design,mode='REMOTE' where user_id=worker;
  perform pg_temp.expect(private.read_domain(worker,'applications.get',jsonb_build_object('id',second_app))
    ->>'suggestedService'='Dizajn enterijera','same service but a different work mode');
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',second_app,'version',1));
  page:=private.read_domain(worker,'applications.get',jsonb_build_object('id',second_app));
  perform pg_temp.expect(page->>'state'='WITHDRAWN' and not (page ? 'suggestedService'),'nonpending application');
  insert into private.support_cases(id,owner_id,topic,target_kind,target_id,author_id,status)
    values(ticket,other_person,'PRIVACY','TASK',job,publisher,'DECIDED');
  insert into private.support_events(id,case_id,version,actor_id,role,kind)
    values(event,ticket,1,other_person,'AGENT','DECIDE');
  insert into private.support_decisions(id,case_id,event_id,operator_id,outcome,reason,explanation)
    values(decision,ticket,event,other_person,'ACCEPTED','PRIVACY','Provera skrivanja zadatka');
  insert into private.support_measures(source_decision_id,subject_id,target_kind,target_id,basis)
    values(decision,publisher,'TASK',job,'PRIVACY');
  page:=private.read_domain(worker,'applications.get',details);
  perform pg_temp.expect(page @> '{"state":"EXPIRED","task":{"restricted":true}}' and not (page ? 'suggestedService'),
    'a masked task does not leak the service of a stored pending application');
end $$;
