-- The Gemini follow-up may finish the private copy only after the real pin.
-- It neither impersonates an author message nor grants publication.
do $$
declare
  person uuid:=pg_temp.person('Jana'); someone uuid:=pg_temp.person('Luka');
  sid uuid:=gen_random_uuid(); another uuid:=gen_random_uuid(); other_sid uuid:=gen_random_uuid();
  draft uuid; rid uuid; anchor uuid;
  base jsonb:='{"intent":"REQUEST","services":[{"id":"a1300000-0000-4000-8000-000000000005",
    "label":"Krečenje zidova","modes":["ON_SITE"]}],"scope":"Dve sobe, boju kupuje izvršilac.",
    "people":2,"locations":["Novi Sad"],"schedule":{"kind":"FLEXIBLE"},"priceMode":"OFFERS"}';
  points jsonb:='[{"placeId":"gn:3194360","latitude":45.25,"longitude":19.84,"confirmed":true,"note":"Privatna napomena"}]';
  review jsonb:='{"title":"Krečenje dve sobe","description":"Treba da se okreče dve sobe. Izvršilac kupuje boju."}';
  candidate jsonb; facts jsonb; packet jsonb; patch jsonb; saved jsonb; claim jsonb; response jsonb;
  result jsonb; before_view jsonb; after_view jsonb; scenario text; paid int;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false),(someone,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now()),(another,person,now()),(other_sid,someone,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=90000,day_tokens=1000000000 where singleton;
  perform pg_temp.expect(not has_function_privilege('authenticated','private.map_review_valid(jsonb,jsonb,jsonb,text)','execute')
    and not has_function_privilege('service_role','private.map_review_valid(jsonb,jsonb,jsonb,text)','execute'),
    'no public route to a review validator');
  foreach scenario in array array['ready','fixed','ask','scope','contact','address','fields','missing','time','price','moved','topic'] loop
    draft:=gen_random_uuid(); anchor:=gen_random_uuid(); rid:=gen_random_uuid();
    facts:=base||jsonb_build_object('mapNext',jsonb_build_object('turnId',anchor,'topic',
      case when scenario='topic' then 'payment' else 'details' end));
    candidate:=review;
    case scenario
      when 'fixed' then facts:=facts||jsonb_build_object('schedule',jsonb_build_object(
        'kind','FIXED_WINDOW','startsAt',now()+interval '1 day'),'priceMode','MY_PRICE','priceBasis','HOURLY',
        'durationMinutes',60,'price',jsonb_build_object('minor',250000,'currency','RSD'));
      when 'scope' then facts:=facts||review;
      when 'contact' then candidate:=candidate||'{"title":"Krečenje 060 123 4567"}';
      when 'address' then candidate:=candidate||'{"description":"Krečenje na adresi Tajna ulica 22."}';
      when 'fields' then candidate:=candidate||'{"people":8}';
      when 'missing' then facts:=facts-'people';
      when 'time' then facts:=facts||'{"schedule":{"kind":"FIXED_WINDOW"}}';
      when 'price' then facts:=facts||'{"priceMode":"MY_PRICE","price":{"minor":1,"currency":"RSD"},"priceBasis":"TOTAL"}';
      else null;
    end case;
    insert into private.drafts(id,owner_id,kind,market,stage,version,facts,missing)
      values(draft,person,'NEED','RS','ASK',1,facts,'["pin","details"]');
    insert into private.turns(owner_id,request_id,draft_id,version,state,method,provider_reply,question,answer,map_lookup)
      values(person,anchor,draft,0,'DONE','GEMINI',true,'Krečenje dve sobe.','Potvrdite mesto.',true);
    perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',sid)::text,true);
    patch:=jsonb_build_object('id',draft,'version',1,'points',points);
    saved:=public.uskoci_commit('drafts.points',patch,rid);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    packet:=jsonb_build_object('draftId',draft,'version',2,'requestId',rid);
    perform pg_temp.expect(public.uskoci_interview_step(person,sid,'map.begin',packet)->>'state'='ACQUIRED',scenario);
    packet:=packet||jsonb_build_object('turnId',anchor);
    claim:=public.uskoci_interview_step(person,sid,'map.reserve',packet||'{"model":"gemini-fixture","reserve":600}');
    perform pg_temp.expect(claim->>'state'='RESERVED','one reservation');
    response:=packet||jsonb_build_object('claim',claim->'claim','usage',jsonb_build_object('totalTokenCount',91),
      'reply',case when scenario='ask' then 'Koju boju želite?' else 'Pogledajte pripremljeni zadatak.' end);
    if scenario<>'ask' then response:=response||jsonb_build_object('review',candidate); end if;
    if scenario='moved' then
      perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',another)::text,true);
      perform public.uskoci_commit('drafts.points',jsonb_set(patch||'{"version":2}','{points,0,latitude}','45.27'),gen_random_uuid());
      perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    end if;
    before_view:=private.draft_view(person,draft);
    perform pg_temp.expect(public.uskoci_interview_step(someone,other_sid,'map.finish',response)='{"state":"SKIP"}'
      and public.uskoci_interview_step(person,sid,'map.finish',response||jsonb_build_object('claim',gen_random_uuid()))='{"state":"SKIP"}',
      'no substituted owner or claim');
    begin
      perform public.uskoci_interview_step(person,other_sid,'map.finish',response);
      raise exception 'wrong session accepted';
    exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
    result:=public.uskoci_interview_step(person,sid,'map.finish',response);
    after_view:=private.draft_view(person,draft);
    if scenario in ('ready','fixed','contact','address') then
      perform pg_temp.expect(result='{"state":"DONE"}' and after_view->>'stage'='READY' and after_view->'missing'='[]'
        and after_view->'version'='2' and after_view->'points'=before_view->'points'
        and after_view->'facts'=(facts-array['scope','mapNext'])||candidate||
          jsonb_build_object('afterMap',jsonb_build_object('turnId',anchor,'topic','details','reply',response->>'reply'))
        and jsonb_array_length(after_view->'turns')=1 and after_view#>>'{turns,0,text}'='Krečenje dve sobe.',
        scenario||' only copy and ready state change, no fake turn');
    elsif scenario='ask' then
      perform pg_temp.expect(result='{"state":"DONE"}' and after_view->>'stage'='ASK'
        and after_view#>>'{facts,scope}'=facts->>'scope' and not (after_view->'facts')?'description','ordinary question');
    else
      perform pg_temp.expect(result='{"state":"FAILED"}' and after_view=case when scenario='moved' then before_view
        else jsonb_set(before_view,'{turns,0,mapFollowupFailed}','true') end,
        scenario||' invalid review leaves draft and point intact');
    end if;
    perform pg_temp.expect(public.uskoci_interview_step(person,another,'map.finish',
        response||jsonb_build_object('review',review||'{"title":"Zamena pri ponavljanju"}'))=result
      and public.uskoci_interview_step(person,another,'map.reserve',packet)=result
      and (select count(*)=1 and sum(charged)=91 from private.model_usage where user_id=person and request_id=(claim->>'claim')::uuid)
      and not exists(select from private.jobs where draft_id=draft) and private.draft_view(person,draft)=after_view,
      scenario||' replay cannot upgrade an ASK, amend text, publish or spend twice');
    perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',another)::text,true);
    perform pg_temp.expect(public.uskoci_commit('drafts.points',patch,rid)=saved and private.draft_view(person,draft)=after_view,
      'same pin receipt on second device');
    if scenario in ('contact','address') then
      perform pg_temp.expect(not exists(select from private.jobs where draft_id=draft),
        'private model turns never authorize publishing');
    end if;
  end loop;
end $$;
