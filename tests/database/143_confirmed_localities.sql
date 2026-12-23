-- Public interview.begin remains the only request. A real pin mutation may
-- move several same-labelled visits to different towns in the same draft.
create function pg_temp.finish_task(person uuid,sid uuid,packet jsonb,data jsonb)
returns jsonb language plpgsql as $$
declare done jsonb:='{"source":"GEMINI","reply":"Pogledajte nacrt.","status":"ASK",
  "usage":{"totalTokenCount":85},"missing":["payment"]}';
begin
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'reserve',
    packet||'{"model":"gemini-fixture","reserve":500}')->>'allowed'='true','reserve');
  return public.uskoci_interview_step(person,sid,'finish',
    packet||jsonb_build_object('result',done||jsonb_build_object('facts',data)));
end $$;

do $$
declare
  person uuid:=pg_temp.person('Jana'); other uuid:=pg_temp.person('Luka');
  sid uuid:=gen_random_uuid(); other_sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid();
  packet jsonb:=jsonb_build_object('draftId',draft,'requestId',gen_random_uuid(),
    'role','NEED','version',0,'text','Pomoć oko prenošenja kutija.',
    'catalogVersion',(select version from private.catalog_state where singleton));
  offered jsonb:='{"intent":"REQUEST","services":[{"id":"a1300000-0000-4000-8000-000000000005",
      "modes":["ON_SITE"]}],"locations":["Novi Sad","Novi Sad"]}';
  new_pins jsonb:='[{"placeId":"gn:789518","latitude":45.83,"longitude":20.47,"confirmed":true,"note":"Privatna ulazna vrata"},
    {"placeId":"gn:792680","latitude":44.80,"longitude":20.46,"confirmed":true,"note":"Privatni detalj"}]';
  before_view jsonb; saved jsonb; result jsonb; changed jsonb;
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','gateway.interview_with_localities(uuid,uuid,jsonb)','execute')
    and not has_function_privilege('anon','gateway.interview_with_localities(uuid,uuid,jsonb)','execute')
    and has_function_privilege('service_role','public.uskoci_interview_step(uuid,uuid,text,jsonb)','execute'),'edge only');
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false),(other,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now()),(other_sid,other,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=90000,day_tokens=1000000000 where singleton;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  result:=public.uskoci_interview_step(person,sid,'begin',packet);
  perform pg_temp.expect(result->>'state'='ACQUIRED' and not result?'confirmedLocalities','no pin yet');
  result:=pg_temp.finish_task(person,sid,packet,offered);
  perform pg_temp.expect(result->>'state'='DONE','synthetic task');
  perform set_config('request.jwt.claims',jsonb_build_object(
    'role','authenticated','sub',person,'session_id',sid)::text,true);
  saved:=public.uskoci_commit('drafts.points',jsonb_build_object('id',draft,'version',1,'points',new_pins),rid);
  perform pg_temp.expect(saved=jsonb_build_object('id',draft,'version',2) and
    public.uskoci_commit('drafts.points',jsonb_build_object('id',draft,'version',1,'points',new_pins),rid)=saved,'stable receipt');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  before_view:=private.draft_view(person,draft);
  packet:=packet||jsonb_build_object('version',2,'requestId',gen_random_uuid(),'text','Prvo mesto ostaje.');
  begin
    perform public.uskoci_interview_step(person,other_sid,'begin',packet);
    raise exception 'mismatched session accepted';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  begin
    perform public.uskoci_interview_step(other,other_sid,'begin',packet);
    raise exception 'not owner';
  exception when raise_exception then if sqlerrm not in ('UNAVAILABLE','STALE') then raise; end if; end;
  result:=public.uskoci_interview_step(person,sid,'begin',packet);
  perform pg_temp.expect(result->>'state'='ACQUIRED' and result->'confirmedLocalities'='["Kikinda","Beograd"]'::jsonb
    and result#>'{facts,locations}'=offered->'locations' and result->'confirmedPlaces'='2'::jsonb
    and result::text !~ 'Privatni detalj|Privatna ulazna vrata|45\.83|gn:789518|latitude|privateLabel',
    'the original route stays intact, only ordered public names leave the verified points');
  perform pg_temp.expect(not public.uskoci_interview_step(person,sid,'begin',packet)?'confirmedLocalities',
    'replaying a turn never grants another copy of the context');
  result:=pg_temp.finish_task(person,sid,packet,offered);
  perform pg_temp.expect(result#>'{draft,points}'=before_view->'points' and result#>'{draft,facts,locations}'=offered->'locations'
    and not (result->'draft')?'confirmedLocalities','no new phone fields, no lost pin after an ordinary answer');
  packet:=packet||jsonb_build_object('version',3,'requestId',gen_random_uuid(),'text','Menjam samo drugi dolazak.');
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'begin',packet)->'confirmedLocalities'='["Kikinda","Beograd"]'::jsonb,'subsequent turn');
  changed:=offered||jsonb_build_object('locations','["Novi Sad","Beograd"]'::jsonb,
    'locationChange',jsonb_build_object('turnId',packet->>'requestId','stops',jsonb_build_array(2)));
  result:=pg_temp.finish_task(person,sid,packet,changed);
  perform pg_temp.expect(result#>'{draft,points}'='[]'::jsonb and result#>'{draft,pointHints,0}'=before_view#>'{points,0}'
    and result#>'{draft,pointHints,1}'='null'::jsonb,'only corrected point needs a new confirmation');
  packet:=packet||jsonb_build_object('version',4,'requestId',gen_random_uuid(),'text','Dopunite samo drugu tačku.');
  result:=public.uskoci_interview_step(person,sid,'begin',packet);
  perform pg_temp.expect(result->'confirmedLocalities'='["Kikinda",null]'::jsonb and result->'confirmedPlaces'='0'::jsonb,
    'a surviving hint still has its verified public locality, no context from the dropped stop');
end $$;
