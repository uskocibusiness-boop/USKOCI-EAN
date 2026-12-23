-- Same draft and same map RPC as the phone, no new message for the pin.
do $$
declare
  person uuid:=pg_temp.person('Jana'); other uuid:=pg_temp.person('Toma');
  sid uuid:=gen_random_uuid(); other_sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid(); another uuid:=gen_random_uuid();
  anchor uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid();
  version_now bigint:=(select version from private.catalog_state where singleton);
  request jsonb:=jsonb_build_object('draftId',draft,'version',12,'requestId',rid,'catalogVersion',version_now);
  details text:='Samo 2 sobe, bela boja, ja nabavljam materijal.';
  offer jsonb:='{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}';
  geo jsonb:='{"market":"RS","latitude":45.24168,"longitude":19.70634,"placeId":"gn:3194360",
      "territoryId":"rs:n:802883","city":"Futog","area":"Stari Futog","privateLabel":"Skrivena ulica 8"}';
  saved jsonb; result jsonb; old_result jsonb; pin jsonb; original jsonb; turn jsonb; claim jsonb;
  secret jsonb;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false),(other,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now()),(other_sid,other,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=90000,day_tokens=1000000000 where singleton;
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,missing) values
    (draft,person,'NEED','RS','ASK',11,
      jsonb_build_object('intent','REQUEST','services',jsonb_build_array(offer||'{"extra":"HIDDEN_DATA"}'),
        'locations',jsonb_build_array('Staro mesto','Staro mesto'),'scope',details,
        'mapNext',jsonb_build_object('turnId',anchor,'topic','time'),
        'schedule',jsonb_build_object('kind','FLEXIBLE','private','HIDDEN_DATA'),
        'other','HIDDEN_DATA','priceMode','OFFERS','people',1),'["pin","time"]'),
    (another,person,'NEED','RS','ASK',1,'{"services":[]}','[]');
  insert into private.turns(owner_id,request_id,draft_id,version,state,method,provider_reply,question,answer,
    after_map_reply,map_lookup,location_shared) values
    (person,gen_random_uuid(),another,0,'DONE','GEMINI',true,'HIDDEN_DRAFT','HIDDEN_DRAFT',null,false,false),
    (person,gen_random_uuid(),draft,7,'DONE','GEMINI',true,'Treba da se okreče dve sobe.',
      'Da li imate materijal?','Da li ste izabrali boju?',false,false),
    (person,gen_random_uuid(),draft,8,'FAILED',null,false,'HIDDEN_FAILURE',null,null,false,false),
    (person,gen_random_uuid(),draft,9,'DONE','GEMINI',true,'Ja kupujem belu boju.','Gde su sobe?',null,false,false),
    (person,anchor,draft,10,'DONE','GEMINI',true,'HIDDEN_LOOKUP','HIDDEN_ANSWER',null,true,true);
  insert into private.turns(owner_id,request_id,draft_id,version,state,method,provider_reply,question,answer)
    select person,gen_random_uuid(),draft,i,'DONE','GEMINI',true,repeat('ž',8000),'U redu.'
    from generate_series(0,6) i;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  pin:=public.uskoci_geo_step(person,sid,'RESOLVE',geo);
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'map.begin',request)='{"state":"SKIP"}','no pin receipt');
  perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',sid)::text,true);
  saved:=public.uskoci_commit('drafts.points',jsonb_build_object('id',draft,'version',11,'points',
    jsonb_build_array(pin||geo||'{"area":"HIDDEN_SUBSTITUTION","confirmed":true,"note":"HIDDEN_NOTE"}',
      '{"placeId":"gn:789518","latitude":45.83,"longitude":20.47,"confirmed":true,"area":"HIDDEN_EXTRA"}'::jsonb)),rid);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  original:=private.draft_view(person,draft);
  old_result:=public.uskoci_interview_step(person,sid,'map.begin',request-'catalogVersion');
  result:=public.uskoci_interview_step(person,sid,'map.begin',request);
  perform pg_temp.expect(old_result->>'state'='ACQUIRED' and not old_result?|array['history','facts','confirmedLocalities','catalog']
    and result->>'state'='ACQUIRED' and result#>>'{facts,scope}'=details and result#>'{facts,services,0}'=offer
    and result#>'{facts,schedule}'='{"kind":"FLEXIBLE"}' and result#>>'{facts,priceMode}'='OFFERS'
    and result#>>'{facts,people}'='1' and result->>'role'='NEED' and result->>'text'=''
    and result->'confirmedLocalities'='["Futog","Kikinda"]' and result->'confirmedAreas'='["Stari Futog",null]'
    and result->'confirmedPlaces'='2' and result->'catalog'='null'
    and result::text !~ 'HIDDEN|Staro mesto|Skrivena|45\.24|45\.83|gn:|latitude|privateLabel|mapNext|resolutionId|mapSpans|sharedLocation'
    and jsonb_array_length(result->'history')=5 and result#>>'{history,-3,1,text}'=E'Da li imate materijal?\nDa li ste izabrali boju?'
    and result#>>'{history,-2,0,text}'='Ja kupujem belu boju.' and result#>>'{history,-1,1,privateMap}'='true',
    'only work details, confirmed public localities, and a complete private history suffix');
  perform pg_temp.expect(not has_function_privilege('authenticated','gateway.confirmed_map_context(uuid,uuid,jsonb)','execute')
    and not has_function_privilege('anon','gateway.confirmed_map_context(uuid,uuid,jsonb)','execute')
    and public.uskoci_interview_step(other,other_sid,'map.begin',request)='{"state":"SKIP"}'
    and public.uskoci_interview_step(person,sid,'map.begin',request||'{"version":13}')='{"state":"SKIP"}'
    and private.draft_view(person,draft)=original,'same owner and same revision, read-only and service only');
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'map.begin',request||'{"catalogVersion":null}')#>'{catalog,version}'
    =to_jsonb(version_now) and public.uskoci_interview_step(person,sid,'map.begin',request||'{"catalogVersion":-1}')#>'{catalog,version}'
    =to_jsonb(version_now),'send fresh tree only when cache is missing or stale');
  foreach secret in array array['"Kontakt 060 123 4567"'::jsonb,'"Skrivena ulica 8"','"PIN je 4231"',
    '"Шифра 1221"','"primer@example.com"','"45.25199, 19.83066"','{"foo":"bar"}',to_jsonb(repeat('x',4001))] loop
    update private.drafts set facts=jsonb_set(facts,'{scope}',secret) where id=draft;
    turn:=public.uskoci_interview_step(person,sid,'map.begin',request);
    if jsonb_typeof(secret)='string' and char_length(secret#>>'{}') between 2 and 4000 then
      perform pg_temp.expect(turn->>'state'='ACQUIRED' and turn#>'{facts,scope}'=secret and turn#>'{known,scope}'=secret,
        'owner text reaches the same private conversation unchanged');
    else
      perform pg_temp.expect(turn->>'state'='ACQUIRED' and turn#>'{facts,scope}' is null and turn#>'{known,scope}' is null,
        'non-text or oversized note is not a valid field');
    end if;
  end loop;
  update private.drafts set facts=jsonb_set(facts,'{scope}',to_jsonb(details)) where id=draft;
  request:=request||jsonb_build_object('turnId',anchor);
  claim:=public.uskoci_interview_step(person,sid,'map.reserve',request||'{"model":"gemini-fixture","reserve":650}');
  perform pg_temp.expect(claim->>'state'='RESERVED' and
    public.uskoci_interview_step(person,sid,'map.begin',request)='{"state":"PENDING"}','no re-grant in flight');
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'map.finish',request||
    jsonb_build_object('claim',claim->'claim','reply','Kada Vam odgovara?','usage',jsonb_build_object('totalTokenCount',90)))
    ='{"state":"DONE"}' and public.uskoci_interview_step(person,sid,'map.begin',request)='{"state":"DONE"}',
    'completed follow-up never reissues history or catalog');
  turn:=public.uskoci_interview_step(person,sid,'begin',request||
    jsonb_build_object('requestId',gen_random_uuid(),'text','Sutra.','role','NEED'));
  perform pg_temp.expect(turn->'history'=result->'history' and turn#>>'{facts,scope}'=details and turn->'confirmedPlaces'='2'
    and turn->'confirmedLocalities'=result->'confirmedLocalities' and turn#>>'{facts,locations,0}'='Staro mesto',
    'same conversation as the ordinary turn without a new location grant');
end $$;
