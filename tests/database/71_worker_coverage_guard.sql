-- scripts/local/contracts.py supplies 00_fixture, BEGIN and ROLLBACK.
create function pg_temp.refuse_worker_points(actor uuid,draft_id uuid,pins jsonb)
returns void language plpgsql as $$
begin
  perform private.write_domain(actor,'drafts.points',
    jsonb_build_object('id',draft_id,'version',1,'points',pins));
  raise exception 'An incomplete worker radius was stored';
exception when raise_exception then
  if sqlerrm<>'LOCATION_REQUIRED' then raise; end if;
end $$;

do $$
declare
  worker uuid:=pg_temp.person('Mila');
  viewer uuid:=pg_temp.person('Ognjen');
  draft uuid:=gen_random_uuid();
  stale uuid:=gen_random_uuid();
  edited uuid;
  subject uuid;
  exception_id uuid;
  first_pin jsonb:='{"placeId":"gn:3194360","latitude":45.25,"longitude":19.83,"confirmed":true}';
  second_pin jsonb:='{"placeId":"gn:792680","latitude":44.81,"longitude":20.46,"confirmed":true}';
  both_pins jsonb:=jsonb_build_array(first_pin,second_pin);
  facts jsonb;
  public_profile jsonb;
begin
  select id into strict subject from private.services where label='Časovi engleskog jezika';
  select id into strict exception_id from private.services where label='Poslovni engleski';
  facts:=jsonb_build_object('intent','OFFER','services',jsonb_build_array(jsonb_build_object(
    'id',subject,'label','Časovi engleskog jezika','modes','["ON_SITE","REMOTE"]'::jsonb,'capacity','PRIVATE')),
    'radiusKm',15,'areas','["Novi Sad","Beograd"]'::jsonb,'excludedServiceIds',jsonb_build_array(exception_id));

  -- A pre-upgrade inconsistent draft must fail atomically on acceptance.
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
    values(stale,worker,'WORKER','RS','READY',1,facts,jsonb_build_array(first_pin));
  begin
    perform private.write_domain(worker,'work.accept',
      jsonb_build_object('draftId',stale,'version',1,'profileVersion',0));
    raise exception 'An incomplete worker radius was published';
  exception when raise_exception then
    if sqlerrm<>'LOCATION_REQUIRED' then raise; end if;
  end;
  perform pg_temp.expect(not exists(select from private.work_profiles where user_id=worker)
    and (select stage='READY' from private.drafts where id=stale),'rejected acceptance rolled back');

  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,worker,'WORKER','RS','READY',1,facts);
  perform pg_temp.refuse_worker_points(worker,draft,jsonb_build_array(first_pin));
  perform pg_temp.refuse_worker_points(worker,draft,both_pins||jsonb_build_array(second_pin));
  update private.drafts d set facts=jsonb_set(d.facts,'{radiusKm}','501') where d.id=draft;
  perform pg_temp.refuse_worker_points(worker,draft,both_pins);
  update private.drafts d set facts=jsonb_set(d.facts,'{radiusKm}','15') where d.id=draft;
  perform pg_temp.expect((select d.points='[]' and d.version=1 from private.drafts d where d.id=draft),
    'rejected pins leave the draft version untouched');
  perform private.write_domain(worker,'drafts.points',jsonb_build_object('id',draft,'version',1,'points',both_pins));
  perform private.write_domain(worker,'work.accept',jsonb_build_object('draftId',draft,'version',2,'profileVersion',0));
  perform pg_temp.expect((select count(*) from private.work_areas where user_id=worker)=2
    and (select count(*) from private.offers where user_id=worker)=2,'both centres and both modes accepted');

  edited:=(private.write_domain(worker,'work.edit','{"version":1}')->>'id')::uuid;
  perform pg_temp.expect((select d.facts#>>'{excludedServices,0,label}'='Poslovni engleski'
    and d.facts#>>'{excludedServices,0,id}'=exception_id::text and d.facts#>>'{excludedServiceIds,0}'=exception_id::text
    and jsonb_array_length(d.points)=2 from private.drafts d where d.id=edited),
    'only the owner draft rehydrates names and retains the confirmed centres');
  public_profile:=private.read_domain(viewer,'work.profile',jsonb_build_object('userId',worker));
  perform pg_temp.expect(public_profile is not null and not public_profile?'excludedServiceIds'
    and not public_profile?'excludedServices' and not public_profile::text like '%latitude%',
    'another account receives neither exceptions nor exact centres');
end $$;
