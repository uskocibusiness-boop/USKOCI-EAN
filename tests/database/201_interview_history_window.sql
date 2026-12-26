-- Rollback-only fixture. A continuous history window and its internal
-- budget are not a new grant, a saved fact or a client response field.
do $test$
declare
  person uuid:=pg_temp.person('Proba');
  sid uuid:=gen_random_uuid(); draft uuid:=gen_random_uuid(); anchor uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid(); work uuid:=gen_random_uuid();
  request jsonb:=jsonb_build_object('requestId',rid,'draftId',draft,'version',102,
    'catalogVersion',(select version from private.catalog_state where singleton));
  packet jsonb; receipt jsonb; latest jsonb; claim jsonb; cap integer; kept integer;
  selected jsonb; expected integer; charge bigint;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(person,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,person,now());
  update private.model_limits set enabled=true,model='gemini-fixture',
    max_turn_tokens=65536,day_tokens=null,user_day_tokens=null where singleton;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);

  -- Exactly 100 pairs of 1,000 UTF-8 bytes. Use tied times and reversed insertion order.
  insert into private.drafts(id,owner_id,kind,market,stage,version)
    values(work,person,'WORKER','RS','ASK',100);
  insert into private.turns(owner_id,draft_id,request_id,version,state,question,answer,method,provider_reply)
    select person,work,gen_random_uuid(),i-1,'DONE',rpad(i::text||'q',800,'q'),rpad(i::text||'a',200,'a'),
      'GEMINI',true from generate_series(1,100) i order by i desc;
  packet:=jsonb_build_object('role','WORKER','draftId',work,'version',100,
    'requestId',gen_random_uuid(),'text','Dopuna.','catalogVersion',request->'catalogVersion');
  receipt:=public.uskoci_interview_step(person,sid,'begin',packet);
  perform pg_temp.expect(not receipt?'sharedTurnBudget' and not receipt?'historyHasStart'
    and receipt @> '{"state":"ACQUIRED","turnLimit":65536}'
    and jsonb_array_length(receipt->'history')=65 and receipt#>>'{history,0,0,text}'=rpad('36q',800,'q')
    and receipt#>>'{history,0,1,text}'=rpad('36a',200,'a') and receipt#>>'{history,1,0,text}'=rpad('37q',800,'q')
    and receipt#>>'{history,-1,1,text}'=rpad('100a',200,'a'),'recent pairs only, no isolated opening');
  perform pg_temp.expect(not (public.uskoci_interview_step(person,sid,'begin',packet)
    ?|array['history','historyHasStart','turnLimit','sharedTurnBudget']),'no context on replay');
  perform public.uskoci_interview_step(person,sid,'fail',packet);

  -- A separate after-search reply keeps its own 4,096 ceiling on the expanded plan.
  packet:=jsonb_build_object('draftId',gen_random_uuid(),'requestId',gen_random_uuid());
  receipt:=public.uskoci_interview_step(person,sid,'begin',packet||jsonb_build_object(
    'role','NEED','version',0,'text','Prikaži mesto.','locationAllowed',true,'catalogVersion',request->'catalogVersion'));
  perform pg_temp.expect(receipt @> '{"state":"ACQUIRED","turnLimit":65536}' and not receipt?'historyHasStart',
    'no marker in an empty history');
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'reserve',
    packet||'{"model":"gemini-fixture","reserve":1000}')->>'allowed'='true','separate initial call');
  perform pg_temp.expect(public.uskoci_map_answer(person,sid,'reserve',
    packet||'{"model":"gemini-fixture","reserve":4097}')='{"state":"DENIED"}','after-search cap');
  claim:=public.uskoci_map_answer(person,sid,'reserve',packet||'{"model":"gemini-fixture","reserve":4096}');
  perform pg_temp.expect(claim->>'state'='RESERVED' and not claim?'turnLimit','after-search boundary');
  perform public.uskoci_map_answer(person,sid,'finish',
    packet||jsonb_build_object('claim',claim->'claim','usage',jsonb_build_object('totalTokenCount',70)));
  perform public.uskoci_interview_step(person,sid,'fail',packet||'{"usage":{"totalTokenCount":100}}');

  -- New task, same synthetic owner. No external lookup or extra user message for the pin.
  select jsonb_build_object('id',s.id,'label',s.label,'modes',jsonb_build_array('ON_SITE'))
    into strict selected from private.services s where s.label='Krečenje zidova' and s.kind='SERVICE'
      and 'ON_SITE'=any(s.modes);
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts,missing)
    values(draft,person,'NEED','RS','ASK',101,jsonb_build_object('intent','REQUEST','people',1,
      'services',jsonb_build_array(selected),'locations',jsonb_build_array('Novi Sad'),
      'mapNext',jsonb_build_object('turnId',anchor,'topic','time')),'["pin","time"]');
  insert into private.turns(owner_id,draft_id,request_id,version,state,question,answer,method,provider_reply)
    select person,draft,gen_random_uuid(),t.version,'DONE',t.question,t.answer,'GEMINI',true
    from private.turns t where t.draft_id=work and t.state='DONE' order by t.version desc;
  insert into private.turns(owner_id,draft_id,request_id,version,state,question,answer,
      method,provider_reply,map_lookup,location_shared)
    values(person,draft,anchor,100,'DONE','HIDDEN_SEARCH','HIDDEN_RESPONSE','GEMINI',true,true,true);
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'map.begin',request)='{"state":"SKIP"}',
    'no window before the matching point receipt');
  perform set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',person,'session_id',sid)::text,true);
  receipt:=public.uskoci_commit('drafts.points',jsonb_build_object('id',draft,'version',101,
    'points','[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true}]'::jsonb),rid);
  perform pg_temp.expect(receipt->>'version'='102' and not receipt?|array['history','historyHasStart','turnLimit','sharedTurnBudget'],
    'no internal fields in the point receipt');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  receipt:=public.uskoci_interview_step(person,sid,'map.begin',request-'catalogVersion');
  perform pg_temp.expect(receipt->>'state'='ACQUIRED' and not receipt?|array['turnLimit','history','historyHasStart','sharedTurnBudget'],
    'legacy context unchanged');
  packet:=request||jsonb_build_object('turnId',anchor,'model','gemini-fixture');
  foreach cap in array array[0,1200,42000,42001,48000,65536,90000] loop
    update private.model_limits set enabled=cap>0,max_turn_tokens=greatest(cap,1) where singleton;
    expected:=least(65536,greatest(42000,cap));
    kept:=expected/1000;
    receipt:=public.uskoci_interview_step(person,sid,'map.begin',request);
    perform pg_temp.expect(receipt->>'state'='ACQUIRED' and
      case when cap>42000 then receipt->'turnLimit'=to_jsonb(expected) else not receipt?'turnLimit' end
      and jsonb_array_length(receipt->'history')=kept+1
      and not receipt?|array['historyHasStart','sharedTurnBudget']
      and not exists (
        select from jsonb_array_elements(receipt->'history') with ordinality t(pair,n)
        where t.n<=kept and (
          t.pair#>>'{0,text}' is distinct from rpad((100-kept+t.n)::text||'q',800,'q')
          or t.pair#>>'{1,text}' is distinct from rpad((100-kept+t.n)::text||'a',200,'a'))
      )
      and receipt#>>'{history,-2,1,text}'=rpad('100a',200,'a')
      and receipt#>'{history,-1,1,privateMap}'='true'::jsonb and receipt->'canRepeatMapQuestion'='false'::jsonb
      and receipt::text !~ 'HIDDEN|sharedLocation|mapSpans|latitude|longitude|privateLabel'
      and not (receipt->'facts')?|array['historyHasStart','turnLimit','sharedTurnBudget'],'bounded map window '||cap);
    perform pg_temp.expect(not private.can_reserve_model(person,'interview','gemini-fixture',least(cap,65536)+1)
      and public.uskoci_interview_step(person,sid,'map.reserve',
        packet||jsonb_build_object('reserve',least(cap,65536)+1))='{"state":"DENIED"}',
      'map reservation respects its current plan '||cap);
  end loop;

  -- Two settled charges on this user's plan. The projection may advertise
  -- only today's remaining allowance. An optional extension never becomes
  -- a right to reserve the same balance twice.
  select sum(charged) into strict charge from private.model_usage where user_id=person;
  perform pg_temp.expect(charge=170,'settled evidence from the two first grants');
  update private.model_limits set max_turn_tokens=65536,day_tokens=90000,user_day_tokens=65536 where singleton;
  latest:=public.uskoci_interview_step(person,sid,'map.begin',request);
  perform pg_temp.expect(latest->'turnLimit'=to_jsonb(65536-charge)
    and not latest?'sharedTurnBudget' and jsonb_array_length(latest->'history')=66,'account balance at confirmed pin');
  claim:=jsonb_build_object('role','WORKER','draftId',work,'version',100,
    'requestId',gen_random_uuid(),'text','Dopuna.','catalogVersion',request->'catalogVersion');
  latest:=public.uskoci_interview_step(person,sid,'begin',claim);
  perform pg_temp.expect(latest->'turnLimit'=to_jsonb(65536-charge)
    and latest @> '{"sharedTurnBudget":true}' and jsonb_array_length(latest->'history')=65,
    'same actor balance at interview');
  perform public.uskoci_interview_step(person,sid,'fail',claim);
  update private.model_limits set max_turn_tokens=42001,day_tokens=42170,user_day_tokens=42170 where singleton;
  latest:=public.uskoci_interview_step(person,sid,'map.begin',request);
  perform pg_temp.expect(not latest?'turnLimit' and jsonb_array_length(latest->'history')=43
    and not latest?'historyHasStart','ordinary window when the daily balance is 42000');

  -- Recheck limits independently of map.begin. The history limit is not a grant.
  update private.model_limits set max_turn_tokens=42000 where singleton;
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'map.reserve',
    packet||'{"reserve":65536}')='{"state":"DENIED"}','operator lowered cap');
  update private.model_limits set max_turn_tokens=65536,day_tokens=65536,user_day_tokens=65536 where singleton;
  perform pg_temp.expect(public.uskoci_interview_step(person,sid,'map.reserve',
    packet||'{"reserve":65536}')='{"state":"DENIED"}','prior usage counts against daily caps');
  update private.model_limits set day_tokens=null,user_day_tokens=null where singleton;
  perform pg_temp.expect(private.can_reserve_model(person,'interview','gemini-fixture',65536)
    and not private.can_reserve_model(person,'question','gemini-fixture',42001),'interview plan only');
  set local role service_role;
  latest:=public.uskoci_interview_step(person,sid,'map.begin',request);
  claim:=public.uskoci_interview_step(person,sid,'map.reserve',packet||'{"reserve":65536}');
  reset role;
  perform pg_temp.expect(latest->'turnLimit'='65536'::jsonb and claim->>'state'='RESERVED'
    and (select reserved=65536 and charged=65536 and metering is null from private.model_usage
         where user_id=person and request_id=(claim->>'claim')::uuid)
    and public.uskoci_interview_step(person,sid,'map.begin',request)='{"state":"PENDING"}'
    and public.uskoci_interview_step(person,sid,'map.reserve',packet||'{"reserve":65536}')='{"state":"PENDING"}',
    'one full grant, no policy during a replay');
  receipt:=public.uskoci_interview_step(person,sid,'map.finish',packet||
    jsonb_build_object('claim',claim->'claim','reply','Kada Vam odgovara?',
      'usage',jsonb_build_object('totalTokenCount',97)));
  select charged into strict charge from private.model_usage where user_id=person and request_id=(claim->>'claim')::uuid;
  perform pg_temp.expect(receipt='{"state":"DONE"}' and charge=97
    and public.uskoci_interview_step(person,sid,'map.begin',request)='{"state":"DONE"}'
    and (select count(*)=3 from private.model_usage where user_id=person)
    and not private.draft_view(person,draft)?|array['historyHasStart','turnLimit','sharedTurnBudget'],
    'settled once and no policy on the public receipt');
end $test$;
