-- The shared fixture temporarily enables all markets. This contract exercises
-- the RS trial and its off switch without depending on another open market.
do $$
declare
  author uuid:=pg_temp.person('Jelena');
  worker uuid:=pg_temp.person('Milan');
  peer_id uuid:=pg_temp.person('Bogdan','RS',true);
  draft uuid:=gen_random_uuid();
  profile jsonb:='{"services":[
    {"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"],"capacity":"BUSINESS"},
    {"id":"a1300000-0000-4000-8000-000000000159","label":"Časovi engleskog jezika","modes":["REMOTE"],"capacity":"PRIVATE"}
    ],"areas":["Vojvodina"],"territoryIds":["gn:784272"]}';
  accept_body jsonb:=jsonb_build_object('draftId',draft,'version',1,'profileVersion',0);
  job uuid;
  other_job uuid;
  aid uuid;
  agreement uuid;
  reply jsonb;
  edit_id uuid;
begin
  update private.markets set state='CLOSED',business_enabled=false where id<>'RS';
  perform pg_temp.expect(public.uskoci_markets() @> '[{"id":"RS","businessEnabled":true}]','RS policy is visible');
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,worker,'WORKER','RS','READY',1,profile);
  perform pg_temp.expect(private.read_domain(worker,'drafts.get',jsonb_build_object('id',draft))
    #>>'{facts,services,0,capacity}'='BUSINESS','can review before declaring');
  begin
    perform private.write_domain(worker,'work.accept',accept_body);
    raise exception 'business activation without a declaration';
  exception when raise_exception then if sqlerrm<>'CAPACITY_REQUIRED' then raise; end if; end;
  perform pg_temp.expect(not exists(select from private.work_profiles where user_id=worker)
    and exists(select from private.drafts where id=draft and stage='READY'),'no partial activation');
  reply:=private.write_domain(worker,'work.accept',accept_body||'{"confirmCapacity":true}');
  perform pg_temp.expect(reply->>'version'='1','mixed activation');
  reply:=private.read_domain(worker,'work.profile','{}');
  perform pg_temp.expect((reply->'services') @> (profile->'services'),
    'the owner sees service-specific declarations');
  reply:=private.read_domain(author,'work.profile',jsonb_build_object('userId',worker));
  perform pg_temp.expect(reply='{"active":true,"bio":null,"services":[],"areas":[]}'::jsonb,
    'the public profile reveals neither declarations nor private preferences');

  job:=pg_temp.task(author);
  reply:=private.read_domain(worker,'tasks.get',jsonb_build_object('id',job));
  perform pg_temp.expect(reply->>'capacityHint'='BUSINESS' and reply->'capacities' @> '["PRIVATE","BUSINESS"]',
    'exact painting offer is a suggestion, both declarations are legal options');
  perform pg_temp.expect(private.read_domain(peer_id,'tasks.get',jsonb_build_object('id',job))->>'capacityHint'='PRIVATE'
    and private.read_domain(author,'tasks.get',jsonb_build_object('id',job))->>'capacityHint' is null,
    'a hint is scoped to its viewer, old profile still private');
  other_job:=pg_temp.task(author,1,'{"services":[{"id":"a1300000-0000-4000-8000-000000000159",
    "label":"Časovi engleskog jezika","modes":["ON_SITE"]}]}');
  perform pg_temp.expect(private.read_domain(worker,'tasks.get',jsonb_build_object('id',other_job))->>'capacityHint' is null,
    'remote declaration does not default to the same in-person service');
  perform pg_temp.expect(exists(select from private.publication_matches where job_id=job and user_id=worker)
    and not exists(select from private.publication_matches where job_id=other_job and user_id=worker),
    'business profile matched by service, mode and territory');
  perform private.dispatch_matches(500);
  perform pg_temp.expect(exists(select from private.alert_events e where e.recipient_id=worker
    and e.kind='TASK_MATCH' and e.data->>'taskId'=job::text and not e.data?'capacity'),
    'business dispatch uses task ID, no declaration in push payload');

  perform private.write_domain(worker,'work.pause','{"version":1}');
  update private.markets set business_enabled=false where id='RS';
  begin
    perform private.write_domain(worker,'work.resume','{"version":2,"confirmCapacity":true}');
    raise exception 'business resume while unavailable';
  exception when raise_exception then if sqlerrm<>'BUSINESS_UNAVAILABLE' then raise; end if; end;
  update private.markets set business_enabled=true where id='RS';
  begin
    perform private.write_domain(worker,'work.resume','{"version":2,"confirmCapacity":"true"}');
    raise exception 'string acknowledgement';
  exception when raise_exception then if sqlerrm<>'CAPACITY_REQUIRED' then raise; end if; end;
  perform private.write_domain(worker,'work.resume','{"version":2,"confirmCapacity":true}');
  aid:=pg_temp.apply_for(worker,job,1,'{"capacity":"BUSINESS"}');
  perform pg_temp.expect(private.read_domain(author,'applications.get',jsonb_build_object('id',aid))->>'capacity'='BUSINESS',
    'task owner sees the declaration before selection');
  perform pg_temp.expect(private.read_domain(worker,'applications.get',jsonb_build_object('id',aid))->>'capacity'='BUSINESS',
    'applicant sees the same declaration');

  -- Changing a service affects future offers. It must never rewrite this bid.
  edit_id:=(private.write_domain(worker,'work.edit','{"version":3}')->>'id')::uuid;
  update private.drafts set facts=jsonb_set(facts,'{services}',
    (select jsonb_agg(s||'{"capacity":"PRIVATE"}'::jsonb) from jsonb_array_elements(facts->'services') s))
    where id=edit_id;
  perform private.write_domain(worker,'work.accept',jsonb_build_object('draftId',edit_id,'version',1,'profileVersion',3));
  perform pg_temp.expect(private.read_domain(worker,'tasks.get',jsonb_build_object('id',job))->>'capacityHint'='PRIVATE'
    and private.read_domain(author,'applications.get',jsonb_build_object('id',aid))->>'capacity'='BUSINESS',
    'profile edit preserves the earlier declaration');
  begin
    perform pg_temp.pick(author,aid);
    raise exception 'selection without business acknowledgement';
  exception when raise_exception then if sqlerrm<>'CAPACITY_REQUIRED' then raise; end if; end;
  begin
    perform pg_temp.pick(author,aid,'{"capacity":"PRIVATE"}');
    raise exception 'selection under different declared status';
  exception when raise_exception then if sqlerrm<>'CAPACITY_REQUIRED' then raise; end if; end;
  perform pg_temp.expect(not exists(select from private.agreements where application_id=aid)
    and exists(select from private.applications where id=aid and state='PENDING'),'selection rolls back');
  agreement:=pg_temp.pick(author,aid,'{"capacity":"BUSINESS"}');
  perform pg_temp.expect(private.read_domain(author,'agreements.get',jsonb_build_object('id',agreement))->>'capacity'='BUSINESS'
    and private.read_domain(worker,'agreements.get',jsonb_build_object('id',agreement))->>'capacity'='BUSINESS',
    'agreement uses the application snapshot for both participants');
end $$;
