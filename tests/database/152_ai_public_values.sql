-- Synthetic only, inside the 00_fixture rollback. Old client RPC shapes.
do $$
declare
  person uuid:=pg_temp.person('Jana');
  peer uuid:=pg_temp.person('Bojan');
  sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  anchor uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid();
  details text:='Krečenje dve sobe. Tačna adresa je privatna. Potrebna je boja sa šifrom.';
  bio text:='Radim na adresi klijenta. Broj telefona nije potreban.';
  offer jsonb:='{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}';
  geo jsonb:='{"market":"RS","latitude":45.24168,"longitude":19.70634,"placeId":"gn:3194360",
    "territoryId":"rs:n:802883","city":"Futog","area":"Stari Futog","privateLabel":"Ogledna 17"}';
  request jsonb:=jsonb_build_object('draftId',draft,'version',2,'requestId',rid,
    'catalogVersion',(select version from private.catalog_state where singleton));
  review jsonb:=jsonb_build_object('title','Krečenje dve sobe','description',details);
  f jsonb:=jsonb_build_object('intent','REQUEST','services',jsonb_build_array(offer),
    'locations',array['Futog'],'scope',details,'mapNext',jsonb_build_object('turnId',anchor,'topic','details'),
    'schedule','{"kind":"FLEXIBLE"}'::jsonb,'priceMode','OFFERS','people',1);
  result jsonb; pin jsonb; saved jsonb; claim jsonb; job uuid;
begin
  perform pg_temp.expect(private.public_text_reason(details,'TASK')='PRIVATE_ADDRESS'
    and private.public_text_reason(bio,'BIO')='CONTACT','unchanged rules outside the interview');
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=90000,day_tokens=1000000000 where singleton;
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,missing)
    values(draft,person,'NEED','RS','ASK',1,f,'["pin"]');
  insert into private.turns(owner_id,request_id,draft_id,version,state,method,provider_reply,question,answer,
    map_lookup,location_shared) values
    (person,anchor,draft,0,'DONE','GEMINI',true,'Ogledna 17, Futog.','Proverite mesto.',true,true);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  pin:=public.uskoci_geo_step(person,sid,'RESOLVE',geo);
  perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',sid)::text,true);
  saved:=public.uskoci_commit('drafts.points',jsonb_build_object('id',draft,'version',1,
    'points',jsonb_build_array(pin||geo||'{"confirmed":true}')),rid);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  result:=public.uskoci_interview_step(person,sid,'map.begin',request);
  perform pg_temp.expect(result->>'state'='ACQUIRED' and result#>>'{known,scope}'=details
    and result#>>'{facts,scope}'=details and result::text !~ 'Ogledna','scope survives without private point');
  saved:=private.draft_view(person,draft);
  perform pg_temp.expect(saved#>>'{points,0,privateLabel}'='Ogledna 17'
    and private.map_review_valid(f,saved->'points',review||'{"title":"Кречење, ОГЛЕДНА 17."}','RSD')
    and private.map_review_valid(f,saved->'points',review,'RSD'),'a private review is not published');
  request:=request||jsonb_build_object('turnId',anchor);
  claim:=public.uskoci_interview_step(person,sid,'map.reserve',request||'{"model":"gemini-fixture","reserve":600}');
  result:=public.uskoci_interview_step(person,sid,'map.finish',request||jsonb_build_object('claim',claim->'claim',
    'usage',jsonb_build_object('totalTokenCount',91),'reply','Pogledajte zadatak.','review',review));
  perform pg_temp.expect(exists(select from private.drafts where id=draft and stage='READY' and facts@>review)
    and not exists(select from private.jobs where draft_id=draft)
    and (select question='Ogledna 17, Futog.' from private.turns where request_id=anchor),
    'private transcript retained and preview does not publish');
  perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',sid)::text,true);
  request:=jsonb_build_object('draftId',draft,'version',2);
  -- Neither the original transcript nor a preview is a request to publish.
  -- A stale version must not publish even when all fields look complete.
  begin
    perform public.uskoci_commit('tasks.publish',request||'{"version":1}',gen_random_uuid());
    raise exception 'published stale draft';
  exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
  perform pg_temp.expect(not exists(select from private.jobs where draft_id=draft),'stale publish has no side effects');
  job:=(public.uskoci_commit('tasks.publish',request,gen_random_uuid())->>'id')::uuid;
  result:=private.read_domain(peer,'tasks.get',jsonb_build_object('id',job));
  perform pg_temp.expect(result->>'description'=details and result::text !~ 'Ogledna','public job and hidden pin');

  draft:=gen_random_uuid();
  f:=jsonb_build_object('services',jsonb_build_array(offer||'{"capacity":"PRIVATE"}'),
    'radiusKm',10,'bio',bio);
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,points)
    values(draft,person,'WORKER','RS','READY',1,f,
      '[{"placeId":"gn:3194360","latitude":45.25,"longitude":19.83,"confirmed":true}]');
  request:=jsonb_build_object('draftId',draft,'version',1,'profileVersion',0);
  perform public.uskoci_commit('work.accept',request,gen_random_uuid());
  perform pg_temp.expect((select w.bio=f->>'bio' from private.work_profiles w where w.user_id=person),
    'profile bio not edited');
end $$;
