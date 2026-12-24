-- Run after 00_fixture.sql, rollback only. Two real auth sessions, synthetic
-- provider receipts. The point RPC below is the same one the phone sends.
create function pg_temp.route_receipt(person uuid,sid uuid,draft uuid,v int,rid uuid,points jsonb)
returns jsonb language plpgsql as $$
declare result jsonb;
begin
  perform set_config('request.jwt.claims',jsonb_build_object(
    'role','authenticated','sub',person,'session_id',sid)::text,true);
  result:=public.uskoci_commit('drafts.points',jsonb_build_object('id',draft,'version',v,'points',points),rid);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  return result;
end $$;

create function pg_temp.followup_draft(person uuid,sid uuid,draft uuid,anchor uuid,patch jsonb default '{}')
returns void language plpgsql as $$
declare
  packet jsonb:=jsonb_build_object('draftId',draft,'requestId',anchor,'role','NEED','version',0,
    'text','Privatna poruka, samo za originalni razgovor.','locationAllowed',true,
    'catalogVersion',(select version from private.catalog_state where singleton));
  data jsonb:='{"intent":"REQUEST","services":[{"id":"a1300000-0000-4000-8000-000000000005",
    "label":"Krečenje zidova","modes":["ON_SITE"],"path":[{"label":"Tajna grana"}]}],
    "locations":["Novi Sad","Novi Sad"],"title":"Krečenje","description":"Dve sobe.",
    "people":1,"schedule":{"kind":"FLEXIBLE","internal":"Tajna napomena"}}';
  result jsonb:='{"source":"GEMINI","reply":"Pogledajte položaje na mapi.","status":"ASK",
    "usage":{"totalTokenCount":85},"missing":["pin","payment"]}';
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'begin',packet)->>'state'='ACQUIRED','initial message');
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'reserve',
    packet||'{"model":"gemini-fixture","reserve":500}')->>'allowed'='true','initial reservation');
  data:=data||jsonb_build_object('mapNext',jsonb_build_object('turnId',anchor,'topic','payment'),
    'mapRequest',jsonb_build_object('turnId',anchor,'queries',jsonb_build_array('Tajna ulica 1','Tajna ulica 2')))||patch;
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'finish',
    packet||jsonb_build_object('result',result||jsonb_build_object('facts',data)))->>'state'='DONE','map turn');
end $$;

do $$
declare
  person uuid:=pg_temp.person('Jana');
  other uuid:=pg_temp.person('Luka');
  sid uuid:=gen_random_uuid(); second_sid uuid:=gen_random_uuid(); other_sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid(); anchor uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid();
  points jsonb:='[{"placeId":"gn:3194360","latitude":45.25,"longitude":19.84,"confirmed":true,"note":"Tajna beleška"},
    {"placeId":"gn:3194360","latitude":45.26,"longitude":19.85,"confirmed":true}]';
  packet jsonb:=jsonb_build_object('draftId',draft,'requestId',rid,'version',2);
  tag jsonb:=jsonb_build_object('turnId',anchor);
  reserve jsonb:='{"model":"gemini-fixture","reserve":750}';
  response jsonb:='{"usage":{"totalTokenCount":98,"promptTokenCount":80,"candidatesTokenCount":18},"reply":"Koliko nudite za krečenje ili biste da dobijete ponude?"}';
  saved jsonb; result jsonb; claim jsonb; before_view jsonb; after_view jsonb;
  changed uuid; scenario text;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false),(other,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now()),(second_sid,person,now()),(other_sid,other,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=90000,day_tokens=1000000000 where singleton;
  perform pg_temp.expect(not has_function_privilege('authenticated','gateway.map_followup_step(uuid,uuid,text,jsonb)','execute')
    and not has_function_privilege('anon','public.uskoci_interview_step(uuid,uuid,text,jsonb)','execute')
    and has_function_privilege('service_role','public.uskoci_interview_step(uuid,uuid,text,jsonb)','execute')
    and not has_column_privilege('authenticated','private.turns','map_followup','select'),'edge only');
  perform pg_temp.followup_draft(person,sid,draft,anchor);
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'map.begin',packet)->>'state'='SKIP','no receipt yet');
  begin
    perform pg_temp.route_receipt(person,sid,draft,1,rid,jsonb_build_array(points->0));
    raise exception 'partial route accepted';
  exception when raise_exception then if sqlerrm<>'LOCATION_REQUIRED' then raise; end if; end;
  saved:=pg_temp.route_receipt(person,sid,draft,1,rid,points);
  perform pg_temp.expect(saved=jsonb_build_object('id',draft,'version',2) and
    pg_temp.route_receipt(person,second_sid,draft,1,rid,points)=saved,'both devices see the same point receipt');
  perform pg_temp.expect(public.uskoci_interview_step(other,other_sid,'map.begin',packet)->>'state'='SKIP'
    and public.uskoci_interview_step(person,sid,'map.begin',packet||jsonb_build_object('requestId',gen_random_uuid()))->>'state'='SKIP'
    and public.uskoci_interview_step(person,sid,'map.begin',packet||'{"version":3}')->>'state'='SKIP',
    'owner, operation receipt and version are bound');
  begin
    perform public.uskoci_interview_step(person,other_sid,'map.begin',packet);
    raise exception 'wrong session accepted';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  result:=public.uskoci_interview_step(person,sid,'map.begin',packet);
  perform pg_temp.expect(result->>'state'='ACQUIRED' and result->>'turnId'=anchor::text and result->>'topic'='payment'
    and result->>'language'='sr-Latn' and result->'known'='{"service":"Krečenje zidova","title":"Krečenje",
      "description":"Dve sobe.","people":1,"schedule":{"kind":"FLEXIBLE"}}'::jsonb
    and result::text !~ 'Privatna|Tajna|45\.25|Novi Sad|latitude|location|note|path|history',
    'only public facts from the confirmed draft, no owner text, note, internal field or private pin');
  before_view:=private.draft_view(person,draft);
  perform pg_temp.expect(before_view#>'{turns,0,mapFollowupFailed}' is null and
    private.draft_view(other,draft) is null,'no failure before a grant, owner only');
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'map.reserve',packet||tag||reserve||
      '{"reserve":1201}')->>'state'='DENIED' and
    public.uskoci_interview_step(person,sid,'map.reserve',packet||reserve||
      jsonb_build_object('turnId',gen_random_uuid()))->>'state'='SKIP','no extra budget or substitute turn');
  result:=public.uskoci_interview_step(person,sid,'map.reserve',packet||tag||reserve);
  claim:=jsonb_build_object('claim',result->'claim');
  perform pg_temp.expect(result->>'state'='RESERVED' and result->>'claim' is not null and
    public.uskoci_interview_step(person,second_sid,'map.reserve',packet||tag||reserve)='{"state":"PENDING"}'
    and public.uskoci_interview_step(person,second_sid,'map.begin',packet)='{"state":"PENDING"}'
    and public.uskoci_interview_step(person,sid,'map.finish',packet||tag||response||
      jsonb_build_object('claim',gen_random_uuid()))='{"state":"SKIP"}'
    and private.draft_view(person,draft)=before_view,'another session cannot generate or replace the pending question');
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'map.finish',packet||tag||claim||response)='{"state":"DONE"}'
    and public.uskoci_interview_step(person,second_sid,'map.begin',packet)='{"state":"DONE"}'
    and public.uskoci_interview_step(person,second_sid,'map.reserve',packet||tag||reserve)='{"state":"DONE"}'
    and public.uskoci_interview_step(person,sid,'map.finish',packet||tag||claim||response||
      '{"reply":"Drugo pitanje?"}')='{"state":"DONE"}','lost acknowledgements buy no second question');
  after_view:=private.draft_view(person,draft);
  perform pg_temp.expect((after_view#-'{facts,afterMap}')=(before_view#-'{facts,mapNext}')
    and after_view#>'{facts,afterMap}'=tag||jsonb_build_object('topic','payment','reply',response->'reply')
    and (select count(*)=1 and bool_and(after_map_reply=response->>'reply' and answer='Pogledajte položaje na mapi.')
         from private.turns where draft_id=draft)
    and (select count(*)=2 and sum(charged)=183 from private.model_usage where user_id=person)
    and (select count(*)=1 from private.receipts where user_id=person),
    'one real user turn, no duplicated reply, unchanged version, points and service, settled usage');
  result:=public.uskoci_interview_step(person,sid,'begin',jsonb_build_object('draftId',draft,'requestId',gen_random_uuid(),
    'version',2,'role','NEED','text','Želim ponude.','locationAllowed',true,
    'catalogVersion',(select version from private.catalog_state where singleton)));
  perform pg_temp.expect(jsonb_array_length(result->'history')=1 and
    position(response->>'reply' in result#>>'{history,0,1,text}')>0,'next answer can refer to the real question');

  foreach scenario in array array['moved','failed','unknown','malformed','disabled','timeout','private_context','ready','no_marker'] loop
    draft:=gen_random_uuid(); anchor:=gen_random_uuid(); rid:=gen_random_uuid();
    packet:=jsonb_build_object('draftId',draft,'requestId',rid,'version',2);
    tag:=jsonb_build_object('turnId',anchor);
    perform pg_temp.followup_draft(person,sid,draft,anchor,case when scenario='private_context'
      then '{"description":"Pozovite 060 123 4567"}'::jsonb else '{}'::jsonb end);
    if scenario='ready' then update private.drafts set stage='READY',missing='[]' where id=draft; end if;
    if scenario='no_marker' then update private.drafts set facts=facts-'mapNext' where id=draft; end if;
    perform pg_temp.route_receipt(person,sid,draft,1,rid,points);
    result:=public.uskoci_interview_step(person,sid,'map.begin',packet);
    if scenario in ('ready','no_marker') then
      perform pg_temp.expect(result='{"state":"SKIP"}' and
        public.uskoci_interview_step(person,sid,'map.reserve',packet||tag||reserve)='{"state":"SKIP"}',scenario);
      continue;
    end if;
    if scenario='private_context' then
      perform pg_temp.expect(result->>'state'='ACQUIRED' and result#>>'{known,description}'='Pozovite 060 123 4567'
        and not exists(select from private.jobs where draft_id=draft), 'owner draft context does not publish a task');
      continue;
    end if;
    result:=public.uskoci_interview_step(person,sid,'map.reserve',packet||tag||reserve);
    perform pg_temp.expect(result->>'state'='RESERVED',scenario||' got one valid grant');
    claim:=jsonb_build_object('claim',result->'claim');
    if scenario='moved' then
      changed:=gen_random_uuid();
      perform pg_temp.route_receipt(person,second_sid,draft,2,changed,jsonb_set(points,'{1,latitude}','45.29'));
      perform pg_temp.expect(public.uskoci_interview_step(person,second_sid,'map.begin',
        packet||jsonb_build_object('requestId',changed,'version',3))='{"state":"SKIP"}','moved pin has no new model turn');
    elsif scenario='disabled' then update private.model_limits set enabled=false where singleton;
    elsif scenario='timeout' then
      update private.model_usage set started_at=clock_timestamp()-interval '100 seconds'
        where user_id=person and request_id=(claim->>'claim')::uuid;
    end if;
    before_view:=private.draft_view(person,draft);
    result:=public.uskoci_interview_step(person,sid,case when scenario in ('failed','unknown') then 'map.fail'
      else 'map.finish' end,packet||tag||claim||case scenario when 'unknown' then '{}'::jsonb
      when 'malformed' then response||'{"usage":{"totalTokenCount":999}}' else response end);
    after_view:=private.draft_view(person,draft);
    perform pg_temp.expect(result='{"state":"FAILED"}' and
      public.uskoci_interview_step(person,second_sid,'map.reserve',packet||tag||reserve)='{"state":"FAILED"}'
      and before_view#>'{turns,0,mapFollowupFailed}' is null
      and after_view=case when scenario='moved' then before_view
        else jsonb_set(before_view,'{turns,0,mapFollowupFailed}','true') end
      and after_view::text not like '%'||(claim->>'claim')||'%' and private.draft_view(other,draft) is null
      and (select charged=case when scenario in ('unknown','malformed') then 750 else 98 end
        from private.model_usage where user_id=person and request_id=(claim->>'claim')::uuid),
      scenario||' cannot overwrite the map, fabricate a message or charge twice');
    if scenario='failed' then
      result:=public.uskoci_interview_step(person,second_sid,'begin',jsonb_build_object(
        'draftId',draft,'requestId',gen_random_uuid(),'version',2,'role','NEED','text','Želim ponude.',
        'locationAllowed',true,'catalogVersion',(select version from private.catalog_state where singleton)));
      after_view:=private.draft_view(person,draft);
      perform pg_temp.expect(result->>'state'='ACQUIRED' and after_view#>>'{facts,mapNext,turnId}'=anchor::text
        and jsonb_array_length(after_view->'turns')=2 and not (after_view::text like '%mapFollowupFailed%'),
        'a new user turn supersedes the failure before its draft revision changes');
    end if;
    update private.model_limits set enabled=true where singleton;
  end loop;
end $$;
