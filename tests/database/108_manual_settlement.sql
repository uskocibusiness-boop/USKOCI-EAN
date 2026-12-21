-- scripts/local/contracts.py supplies 00_fixture, BEGIN and ROLLBACK.
create function pg_temp.area_profile(who uuid, selected jsonb, patch jsonb default '{}')
returns integer language plpgsql as $$
declare
  draft uuid:=gen_random_uuid();
  prior integer:=coalesce((select version from private.work_profiles where user_id=who),0);
  labels jsonb;
  plan jsonb:='{"services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova",
    "modes":["ON_SITE"],"capacity":"PRIVATE"}]}';
  reply jsonb;
begin
  select jsonb_agg(t.name order by e.n) into labels
    from jsonb_array_elements_text(selected) with ordinality e(id,n)
    left join private.territories t on t.id=e.id;
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,who,'WORKER','RS','READY',1,
      plan||jsonb_build_object('territoryIds',selected,'areas',coalesce(labels,'[]'))||patch);
  reply:=private.write_domain(who,'work.accept',jsonb_build_object('draftId',draft,'version',1,'profileVersion',prior));
  return (reply->>'version')::integer;
end $$;

do $$
declare
  author uuid:=pg_temp.person('Mira');
  worker uuid:=pg_temp.person('Ivana');
  nearby uuid:=pg_temp.person('Željko');
  region uuid:=pg_temp.person('Zora');
  draft uuid:=gen_random_uuid();
  point jsonb:='{"confirmed":true,"latitude":45.24168,"longitude":19.70634,
    "placeId":"gn:3194360","manualTerritoryId":"rs:n:802883",
    "note":"Privatni prolaz 23","area":"Pogrešno naselje","privateLabel":"Podmetnuta adresa",
    "city":"Tuđi grad","territoryId":"gn:792680"}';
  body jsonb:=jsonb_build_object('id',draft,'version',1);
  bad jsonb;
  saved jsonb;
  doc jsonb;
  job uuid;
begin
  perform pg_temp.area_profile(worker,'["rs:n:802883"]');
  perform pg_temp.area_profile(nearby,'["rs:n:802778"]');
  perform pg_temp.area_profile(region,'["rs:o:89010"]');
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft,author,'NEED','RS','READY',1,'{"title":"Krečenje","description":"Dve prazne sobe.",
    "services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}],
    "people":1,"schedule":{"kind":"FLEXIBLE"},"priceMode":"OFFERS","locations":["Novi Sad"]}');
  for bad in select value from jsonb_array_elements('[
    {"manualTerritoryId":"rs:n:703915"},{"manualTerritoryId":"rs:o:89010"},
    {"manualTerritoryId":"rs:n:000000"},{"manualTerritoryId":"Privatna ulica 3"},
    {"manualTerritoryId":{}},{"resolutionId":"22222222-2222-4222-8222-222222222222"},
    {"latitude":43.321,"longitude":21.896}]') loop
    begin
      perform private.write_domain(author,'drafts.points',body||jsonb_build_object('points',jsonb_build_array(point||bad)));
      raise exception 'invalid settlement or ambiguous proof accepted %',bad;
    exception when raise_exception then if sqlerrm<>'INVALID_LOCATION' then raise; end if; end;
  end loop;
  perform private.write_domain(author,'drafts.points',body||jsonb_build_object('points',jsonb_build_array(point)));
  saved:=private.draft_view(author,draft)#>'{points,0}';
  perform pg_temp.expect(saved->>'manualTerritoryId'='rs:n:802883' and saved->>'territoryId'='rs:n:802883'
    and saved->>'city'='Novi Sad' and saved->>'area'='Futog' and not saved?'privateLabel'
    and not saved?'resolutionId' and saved->'latitude'=point->'latitude','only official municipality, settlement and original point');
  perform private.write_domain(author,'drafts.points',jsonb_build_object('id',draft,'version',2,'points',jsonb_build_array(saved)));
  job:=(private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',draft,'version',3))->>'id')::uuid;
  doc:=private.job_locations(job);
  perform pg_temp.expect(doc#>>'{0,city}'='Novi Sad' and doc#>>'{0,area}'='Futog'
    and not (doc->0 ?| array['privateLabel','note','territoryId','manualTerritoryId','resolutionId'])
    and private.job_locations(job,true)#>>'{0,note}'='Privatni prolaz 23','private details cannot enter the public display');
  perform pg_temp.expect(private.covers_place(worker,job,'RS') and private.covers_place(region,job,'RS')
    and not private.covers_place(nearby,job,'RS'),'confirmed settlement and its municipality, never a neighbour');
  perform pg_temp.expect(private.fits_job(worker,(select j from private.jobs j where j.id=job)) and
    not private.fits_job(nearby,(select j from private.jobs j where j.id=job)),'actual recipients');
  perform pg_temp.expect(private.discover(worker,'{"forMe":true}')::text like '%'||job::text||'%'
    and private.discover(nearby,'{"forMe":true}')::text not like '%'||job::text||'%',
    'discovery respects settlement membership');
end $$;
