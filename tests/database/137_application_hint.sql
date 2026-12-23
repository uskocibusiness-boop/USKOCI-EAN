-- Rollback-only contract. A suggestion belongs to the applicant and to
-- this exact service and mode. It is never an update to their work profile.
create function pg_temp.hint(who uuid,target uuid) returns text language sql as $$
  select private.read_domain(who,'tasks.get',jsonb_build_object('id',target))->>'capacityHint'
$$;

do $$
declare
  author uuid:=pg_temp.person('Jelena');
  worker uuid:=pg_temp.person('Ana','RS',true);
  other_worker uuid:=pg_temp.person('Petar','RS',true);
  broad_worker uuid:=pg_temp.person('Vera');
  broad_draft uuid:=gen_random_uuid();
  lesson jsonb:='{"services":[{"id":"a1300000-0000-4000-8000-000000000159","label":"Časovi engleskog jezika","modes":["ON_SITE"]}]}';
  first_job uuid:=pg_temp.task(author,1,lesson);
  second_job uuid:=pg_temp.task(author,1,lesson);
  target uuid:=pg_temp.task(author,1,lesson);
  painting uuid:=pg_temp.task(author);
  another_painting uuid:=pg_temp.task(author);
  remote_draft uuid:=gen_random_uuid();
  remote_job uuid;
  app uuid;
  second_app uuid;
  view_app jsonb;
  listing jsonb;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(remote_draft,author,'NEED','RS','READY',1,
      jsonb_set(lesson,'{services,0,modes}','["REMOTE"]') ||
      '{"title":"Čas engleskog jezika","description":"Priprema za ispit.","people":1,
        "schedule":{"kind":"FLEXIBLE"},"priceMode":"MY_PRICE","priceBasis":"TOTAL","price":{"minor":90000,"currency":"RSD"}}'::jsonb);
  remote_job:=(private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',remote_draft,'version',1))->>'id')::uuid;
  perform pg_temp.expect(pg_temp.hint(worker,first_job) is null,'unrelated profile is not a declaration');
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(broad_draft,broad_worker,'WORKER','RS','READY',1,
      '{"services":[{"id":"a1300000-0000-4000-8000-000000000004","label":"Molerski radovi",
        "modes":["ON_SITE"],"capacity":"BUSINESS"}],"areas":["Vojvodina"],"territoryIds":["gn:784272"]}');
  perform private.write_domain(broad_worker,'work.accept',jsonb_build_object(
    'draftId',broad_draft,'version',1,'profileVersion',0,'confirmCapacity',true));
  perform pg_temp.expect((select private.fits_job(broad_worker,j) from private.jobs j where j.id=painting)
    and pg_temp.hint(broad_worker,painting) is null,'a recommendation from a parent service is not an exact offer');
  app:=pg_temp.apply_for(worker,first_job,1,'{"capacity":"BUSINESS"}');
  perform pg_temp.expect(pg_temp.hint(worker,target)='BUSINESS','previous application supplies an exact suggestion');
  perform pg_temp.expect(pg_temp.hint(worker,remote_job) is null,'no reuse across modes');
  perform pg_temp.expect(pg_temp.hint(other_worker,target) is null and pg_temp.hint(author,target) is null,
    'no transfer across accounts or to the publisher');
  perform pg_temp.expect(not exists(select from private.offers where user_id=worker and service_id=(lesson#>>'{services,0,id}')::uuid),
    'a hint does not add the lesson to the work profile');
  listing:=private.read_domain(worker,'tasks.search',jsonb_build_object('ids',array[target],'mode','ALL'));
  perform pg_temp.expect(listing->'items' @> jsonb_build_array(jsonb_build_object('id',target))
    and not jsonb_path_exists(listing,'$.**.capacityHint'),'list and map keep their small public projection');
  update private.markets set business_enabled=false where id='RS';
  perform pg_temp.expect(pg_temp.hint(worker,target) is null,'a prohibited declaration is not silently converted');
  update private.markets set business_enabled=true where id='RS';

  -- An actor can amend a pending declaration. Read that value, not an
  -- inferred identity or an old cached answer from another installation.
  view_app:=private.read_domain(worker,'applications.get',jsonb_build_object('id',app));
  perform private.write_domain(worker,'applications.capacity',jsonb_build_object('id',app,
    'version',view_app->'version','taskVersion',view_app->'taskVersion','capacity','PRIVATE','confirm',true));
  perform pg_temp.expect(pg_temp.hint(worker,target)='PRIVATE','corrected declaration is the current hint');
  update private.applications set applied_at=now()-interval '1 hour' where id=app;
  second_app:=pg_temp.apply_for(worker,second_job,1,'{"capacity":"BUSINESS"}');
  perform private.write_domain(author,'applications.decline',jsonb_build_object('id',app,'version',2));
  perform pg_temp.expect(pg_temp.hint(worker,target)='BUSINESS','an owner action cannot reorder declarations');
  perform private.write_domain(worker,'applications.withdraw',jsonb_build_object('id',second_app,'version',1));
  perform pg_temp.expect(pg_temp.hint(worker,target)='PRIVATE','ignore a withdrawn declaration');

  -- An explicit exception on one application does not override the
  -- declaration already confirmed for this service on the active profile.
  perform pg_temp.apply_for(worker,painting,1,'{"capacity":"BUSINESS"}');
  perform pg_temp.expect(pg_temp.hint(worker,another_painting)='PRIVATE','exact active profile takes priority');
  perform private.write_domain(worker,'work.pause','{"version":1}');
  perform pg_temp.expect(pg_temp.hint(worker,target) is null and pg_temp.hint(worker,another_painting) is null,
    'no suggestions while paused');
end $$;
