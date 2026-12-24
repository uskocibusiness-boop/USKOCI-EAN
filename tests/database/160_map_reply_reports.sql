-- A 54 client sends exactly one draft/turn reference. A map by itself is
-- not reportable AI text. Its actual question becomes reportable once only.
create function pg_temp.login_map_report(actor uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',actor,
    'session_id',sid,'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;
create function pg_temp.no_map_report(payload jsonb) returns void language plpgsql as $$
begin
  perform public.uskoci_commit('support.create',payload,gen_random_uuid());
  raise exception 'Unexpected report acceptance';
exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if;
end $$;
grant execute on function pg_temp.login_map_report(uuid,uuid),pg_temp.no_map_report(jsonb),
  pg_temp.expect(boolean,text) to authenticated;

do $$
declare
  actor uuid; sid uuid; staff uuid; review_sid uuid; stranger uuid; other_sid uuid; scenario text;
  anchor uuid; draft uuid; point uuid; receipt uuid; ticket uuid; follow uuid;
  ids jsonb; packet jsonb; facts jsonb; candidate jsonb; result jsonb; view_ jsonb;
  offer jsonb:='{"intent":"REQUEST","services":[{"id":"a1300000-0000-4000-8000-000000000005",
    "label":"Krečenje zidova","modes":["ON_SITE"]}],"title":"Krečenje","people":1,"locations":["Novi Sad"]}';
  reserve jsonb:='{"model":"gemini-fixture","reserve":800}';
  bill jsonb:='{"usage":{"totalTokenCount":74}}';
  payload jsonb; ref jsonb; details jsonb; note text:='Prijavljujem odgovor.';
  main text:='Pogledajte prikazano mesto.';
  question text:='Koji budžet predlažete? test@example.test +381 60 123 4567';
begin
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=8192,
    user_day_tokens=null,day_tokens=null where singleton;
  foreach scenario in array array['current','history','legacy'] loop
    actor:=pg_temp.person('Vera'); sid:=gen_random_uuid(); staff:=pg_temp.person('Tea');
    review_sid:=gen_random_uuid(); stranger:=pg_temp.person('Uros'); other_sid:=gen_random_uuid();
    insert into auth.users(id,email_confirmed_at,is_anonymous,email)
      select u,now(),false,u::text||'@uskoci.test' from unnest(array[actor,stranger,staff]) u;
    insert into auth.sessions(id,user_id,created_at) values(sid,actor,now()),(other_sid,stranger,now()),(review_sid,staff,now());
    insert into private.support_agents(user_id,scope,expires_at) values(staff,'SAFETY',now()+interval '1 hour');
    anchor:=gen_random_uuid(); draft:=gen_random_uuid(); point:=gen_random_uuid(); receipt:=gen_random_uuid();
    ids:=jsonb_build_object('draftId',draft,'requestId',anchor);
    packet:=ids||jsonb_build_object('version',0,'role','NEED','catalogVersion',
      (select version from private.catalog_state where singleton),'text','Privatna poruka o krečenju','locationAllowed',true);
    if scenario<>'legacy' then packet:=packet||'{"mapAck":true}'; end if;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    perform pg_temp.expect(public.uskoci_interview_step(actor,sid,'begin',packet)->>'state'='ACQUIRED'
      and public.uskoci_interview_step(actor,sid,'reserve',ids||reserve)->>'allowed'='true','start');
    insert into private.geo_proofs(id,owner_id,place_id,pin_hash,city,private_label,expires_at)
      values(point,actor,'gn:3194360',private.geo_fingerprint(actor,point,45.25,19.84),
        'Novi Sad','Ogledna 17',now()+interval '30 minutes');
    candidate:=jsonb_build_object('placeId','gn:3194360','latitude',45.25,'longitude',19.84,
      'resolutionId',point,'city','Novi Sad','area',null,'privateLabel','Ogledna 17');
    facts:=offer||jsonb_build_object('mapRequest',jsonb_build_object('turnId',anchor,
      'queries','["Ogledna 17, Novi Sad"]'::jsonb,'suggestions',jsonb_build_array(candidate)),
      'mapNext',jsonb_build_object('turnId',anchor,'topic','payment'));
    result:=bill||'{"source":"GEMINI","status":"ASK","missing":["pin"]}'||
      jsonb_build_object('facts',facts)||case when scenario='legacy' then jsonb_build_object('reply',main)
        else '{"reply":"","mapAck":true}'::jsonb end;
    perform pg_temp.expect(public.uskoci_interview_step(actor,sid,'finish',ids||
      jsonb_build_object('result',result))->>'state'='DONE','map proposal');
    payload:=jsonb_build_object('topic','SAFETY','text',note,'turnId',anchor,'draftId',draft);
    set local role authenticated;
    perform pg_temp.login_map_report(actor,sid);
    if scenario<>'legacy' then perform pg_temp.no_map_report(payload); end if;
    result:=public.uskoci_commit('drafts.points',jsonb_build_object('id',draft,'version',1,
      'points',jsonb_build_array((candidate-'privateLabel')||'{"confirmed":true}')),receipt);
    perform pg_temp.expect(result->>'version'='2','confirmed pin');
    if scenario<>'legacy' then perform pg_temp.no_map_report(payload); end if;
    reset role;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    packet:=jsonb_build_object('draftId',draft,'requestId',receipt,'version',2);
    perform pg_temp.expect(public.uskoci_interview_step(actor,sid,'map.begin',packet)->>'state'='ACQUIRED','map begin');
    packet:=packet||jsonb_build_object('turnId',anchor);
    result:=public.uskoci_interview_step(actor,sid,'map.reserve',packet||reserve);
    perform pg_temp.expect(result->>'state'='RESERVED' and public.uskoci_interview_step(actor,sid,'map.finish',
      packet||jsonb_build_object('claim',result->'claim','reply',question)||bill)->>'state'='DONE','real follow-up');
    view_:=private.draft_view(actor,draft);
    perform pg_temp.expect(view_#>>'{facts,afterMap,reply}'=question and
        case when scenario='legacy' then view_#>>'{turns,0,reply}'=main
        else view_#>>'{turns,0,reply}'='' and view_#>>'{turns,0,mapAck}'='true' end,'shown after confirmation');
    if scenario='history' then
      follow:=gen_random_uuid(); ids:=ids||jsonb_build_object('requestId',follow);
      packet:=ids||jsonb_build_object('role','NEED','version',2,'text','Želim ponude.','locationAllowed',true,
        'catalogVersion',(select version from private.catalog_state where singleton));
      perform pg_temp.expect(public.uskoci_interview_step(actor,sid,'begin',packet)->>'state'='ACQUIRED'
        and public.uskoci_interview_step(actor,sid,'reserve',ids||reserve)->>'allowed'='true','next message');
      result:=bill||'{"source":"GEMINI","status":"ASK","missing":["schedule"],"reply":"Druga poruka."}'||
        jsonb_build_object('facts',offer||'{"priceMode":"OFFERS"}');
      perform pg_temp.expect(public.uskoci_interview_step(actor,sid,'finish',ids||
        jsonb_build_object('result',result))->>'state'='DONE','second reply');
      view_:=private.draft_view(actor,draft);
      -- now() is identical for both synthetic turns in the same transaction.
      -- Keep both identities and the real exchange order after reopening.
      perform pg_temp.expect(view_#>'{turns,0}' @> jsonb_build_object('requestId',anchor,'afterMapReply',question)
        and view_#>'{turns,1}' @> jsonb_build_object('requestId',follow,'reply','Druga poruka.'),
        'old question remains in history');
    end if;
    set local role authenticated;
    perform pg_temp.login_map_report(stranger,other_sid);
    perform pg_temp.no_map_report(payload);
    perform pg_temp.login_map_report(actor,sid);
    perform pg_temp.no_map_report(payload||jsonb_build_object('draftId',gen_random_uuid()));
    perform pg_temp.no_map_report(payload||jsonb_build_object('turnId',gen_random_uuid()));
    ticket:=gen_random_uuid();
    result:=public.uskoci_commit('support.create',payload,ticket);
    perform pg_temp.expect(public.uskoci_commit('support.create',payload,ticket)=result,'same support receipt');
    ref:=jsonb_build_object('caseId',result->>'id');
    details:=public.uskoci_read('support.get',ref);
    perform pg_temp.expect(details->>'targetKind'='ASSISTANT' and details->>'excerpt' is null
      and position(anchor::text in details::text)=0 and position(draft::text in details::text)=0,
      'no turn reference or additional answer copy in owner report');
    perform pg_temp.login_map_report(staff,review_sid);
    perform public.uskoci_commit('support.claim',ref||'{"version":1}',gen_random_uuid());
    begin
      perform public.uskoci_read('support.get',ref);
      raise exception 'no unaudited support access';
    exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
    perform public.uskoci_commit('support.view',ref,gen_random_uuid());
    details:=public.uskoci_read('support.get',ref);
    perform pg_temp.expect((case when scenario='legacy' then details->>'excerpt'=main
      else details->>'excerpt' like 'Koji budžet predlažete?%' end)
      and details->>'canRestrict'='false' and details::text not like '%example.test%'
      and details::text not like '%123 4567%' and details::text not like '%Druga poruka%'
      and details::text not like '%Privatna poruka%' and details::text not like '%Ogledna%'
      and position(actor::text in details::text)=0,'only the unchanged reported answer, contact masked');
    reset role;
    perform pg_temp.expect((select count(*)=1 from private.support_turn_links where owner_id=actor)
      and private.draft_view(actor,draft)=view_,'one private reference, no mutation of the conversation');
    if scenario<>'legacy' then
      update private.turns set after_map_reply='Izmenjen odgovor.' where owner_id=actor and request_id=anchor;
      set local role authenticated;
      details:=public.uskoci_read('support.get',ref);
      perform pg_temp.expect(details->>'excerpt' is null and details->>'targetChanged'='true','changed follow-up withheld');
      reset role;
    end if;
  end loop;
end $$;
