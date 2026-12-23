-- Rollback only. No real identities, media or model calls.
do $test$
declare
  actor uuid:=pg_temp.person('Sanja');
  sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid();
  msg jsonb;
  receipt jsonb;
  reserve jsonb:='{"model":"gemini-fixture","reserve":1100}';
  answer jsonb:='{"source":"GEMINI","status":"ASK","missing":["places","locations"],
    "reply":"Posle polaska sa Probnog trga 14, koja je srednja stanica?","usage":{"totalTokenCount":72},
    "facts":{"services":[],"partialRoute":["Novi Sad",null,"Novi Sad"],"people":1}}';
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  insert into private.drafts(id,owner_id,kind,market,stage,version)
    values(draft,actor,'WORKER','RS','ASK',15);
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,
      provider_reply,started_at,finished_at)
    select actor,gen_random_uuid(),draft,n-1,'DONE',
      case when n=14 then repeat('ž',901)||' Važi i za vikend.' else 'Tekst '||n end,repeat('a',420)||n,'GEMINI',true,
      now()-(16-n)*interval '1 minute',now()-(16-n)*interval '1 minute' from generate_series(1,15) n;
  msg:=jsonb_build_object('draftId',draft,'version',15,'role','WORKER','requestId',rid,'text','Prva od poslednje dve.');
  receipt:=public.uskoci_interview_step(actor,sid,'begin',msg);
  perform pg_temp.expect(jsonb_array_length(receipt->'history')=15
    and receipt#>>'{history,0,1,text}'=repeat('a',420)||'1'
    and receipt#>>'{history,13,0,text}'=repeat('ž',901)||' Važi i za vikend.'
    and receipt#>>'{history,13,1,text}'=repeat('a',420)||'14'
    and receipt#>>'{history,14,1,text}'=repeat('a',420)||'15','complete long exchanges beyond the old cutoff');
  perform public.uskoci_interview_step(actor,sid,'fail',msg);

  -- Revoked lookups must not consume the byte budget of an earlier safe message.
  draft:=gen_random_uuid();
  insert into private.drafts(id,owner_id,kind,market,stage,version)
    values(draft,actor,'NEED','RS','ASK',37);
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,
      provider_reply,map_lookup,location_shared,started_at,finished_at)
    select actor,gen_random_uuid(),draft,n-1,'DONE',
      case when n=1 then 'Može i vikendom.' else repeat('ž',3100) end,
      case when n=1 then 'Kojim danom?' else repeat('š',590) end,'GEMINI',true,n>1,true,
      now()-(38-n)*interval '1 minute',now()-(38-n)*interval '1 minute' from generate_series(1,37) n;
  msg:=jsonb_build_object('draftId',draft,'version',37,'role','NEED','requestId',gen_random_uuid(),
    'locationAllowed',false,'text','Kada mogu?');
  receipt:=public.uskoci_interview_step(actor,sid,'begin',msg);
  perform pg_temp.expect(receipt#>>'{history,0,0,text}'='Može i vikendom.'
      and receipt#>>'{history,-1,0,text}'='' and position('žžž' in receipt::text)=0 and position('ššš' in receipt::text)=0,
    'withheld lookups leave room for earlier conditions without revealing the hidden text');
  perform public.uskoci_interview_step(actor,sid,'fail',msg);

  draft:=gen_random_uuid();
  msg:=jsonb_build_object('draftId',draft,'requestId',gen_random_uuid(),'version',0,'role','NEED',
    'locationAllowed',true,'text','Probni trg 14, zatim neodređeno mesto, pa nazad.');
  answer:=answer || '{"mapSpans":[[0,13]]}'::jsonb;
  perform public.uskoci_interview_step(actor,sid,'begin',msg);
  perform public.uskoci_interview_step(actor,sid,'reserve',msg||reserve);
  receipt:=public.uskoci_interview_step(actor,sid,'finish',msg||jsonb_build_object('result',answer));
  perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,version}'='1' and
    position('mapSpans' in receipt::text)=0,'private offsets never appear in the phone receipt');
  -- Simulate a follow-up left by a previous client. Its source turn controls
  -- whether its wording can be forwarded, independently of the stored topic.
  update private.drafts set facts=jsonb_set(facts,'{afterMap}',jsonb_build_object(
    'turnId',msg->>'requestId','reply','Kada odgovara preuzimanje?','topic','time')) where id=draft;
  msg:=msg||jsonb_build_object('requestId',gen_random_uuid(),'version',1,'text','Srednja stanica je Subotica.');
  receipt:=public.uskoci_interview_step(actor,sid,'begin',msg);
  perform pg_temp.expect(receipt#>>'{history,0,0,text}'='Probni trg 14, zatim neodređeno mesto, pa nazad.'
    and receipt#>>'{history,0,0,sharedLocation}'='true' and receipt#>'{history,0,1,privateMap}' is null
    and receipt->'canRepeatMapQuestion'='true'::jsonb
    and receipt#>'{history,0,0,mapSpans}'='[[0,13]]'::jsonb and receipt#>'{facts,mapSpans}' is null
    and receipt#>>'{history,0,1,text}'=answer->>'reply'
    and receipt#>'{facts,partialRoute}'=answer#>'{facts,partialRoute}','consented route stays available');
  perform public.uskoci_interview_step(actor,sid,'fail',msg);
  msg:=msg||jsonb_build_object('locationAllowed',false,'requestId',gen_random_uuid());
  receipt:=public.uskoci_interview_step(actor,sid,'begin',msg);
  perform pg_temp.expect(receipt#>>'{history,0,0,text}'='' and receipt#>>'{history,0,1,privateMap}'='true'
    and receipt#>>'{history,0,1,text}'='' and position('Probnog trga' in receipt::text)=0
    and position('mapSpans' in receipt::text)=0
    and receipt->'canRepeatMapQuestion'='false'::jsonb and receipt#>>'{facts,afterMap,topic}'='time'
    and receipt#>'{facts,partialRoute}'=answer#>'{facts,partialRoute}' and receipt#>>'{facts,people}'='1',
    'coarse order without reuse of a private address');
  perform public.uskoci_interview_step(actor,sid,'reserve',msg||reserve);
  receipt:=public.uskoci_interview_step(actor,sid,'finish',msg||jsonb_build_object('result',answer));
  perform pg_temp.expect(receipt->>'state'='FAILED' and (select map_spans is null from private.turns
    where owner_id=actor and request_id=(msg->>'requestId')::uuid),'revoked input cannot add location markers');
  msg:=msg||jsonb_build_object('locationAllowed',true,'requestId',gen_random_uuid());
  perform public.uskoci_interview_step(actor,sid,'begin',msg);
  perform public.uskoci_interview_step(actor,sid,'reserve',msg||reserve);
  receipt:=public.uskoci_interview_step(actor,sid,'finish',msg||jsonb_build_object('result',
    answer||'{"mapSpans":[[1,"not a position"]]}'::jsonb));
  perform pg_temp.expect(receipt->>'state'='FAILED' and (select map_spans is null from private.turns
    where owner_id=actor and request_id=(msg->>'requestId')::uuid),'markers can never carry private labels');
  msg:=msg||jsonb_build_object('requestId',gen_random_uuid());
  perform public.uskoci_interview_step(actor,sid,'begin',msg);
  perform public.uskoci_interview_step(actor,sid,'reserve',msg||reserve);
  answer:=jsonb_set(answer-'mapSpans','{facts,schedule}',
    '{"kind":"FIXED_WINDOW","startsAt":"2031-03-01T08:00:00Z","endsAt":"2031-03-01T08:00:00Z"}');
  receipt:=public.uskoci_interview_step(actor,sid,'finish',msg||jsonb_build_object('result',answer));
  perform pg_temp.expect(receipt->>'state'='FAILED' and (select version=1 and not facts?'schedule'
    from private.drafts where id=draft) and (select charged=72 from private.model_usage
    where user_id=actor and request_id=(msg->>'requestId')::uuid),'invalid interval settled, draft intact');
  -- The route pair stays private even when the user adds a non-location
  -- condition in between. Its public description survives in saved facts.
  msg:=msg||jsonb_build_object('requestId',gen_random_uuid(),'text','Tu se čeka oko četrdeset minuta.');
  perform public.uskoci_interview_step(actor,sid,'begin',msg);
  perform public.uskoci_interview_step(actor,sid,'reserve',msg||reserve);
  answer:=jsonb_set(answer #- '{facts,schedule}','{facts,description}',
    '"Treba prevesti kutije, sačekati oko 40 minuta i vratiti ih posle pregleda."');
  receipt:=public.uskoci_interview_step(actor,sid,'finish',msg||jsonb_build_object('result',answer));
  perform pg_temp.expect(receipt->>'state'='DONE','save condition with route pending');
  msg:=msg||jsonb_build_object('requestId',gen_random_uuid(),'version',2,
    'text','Pregled je u Subotici.','locationAllowed',false);
  receipt:=public.uskoci_interview_step(actor,sid,'begin',msg);
  perform pg_temp.expect(receipt#>>'{facts,description}'=answer#>>'{facts,description}'
    and receipt#>'{facts,partialRoute}'=answer#>'{facts,partialRoute}'
    and receipt->'history'->-1->1->>'privateMap'='true'
    and position('Probnog trga' in receipt::text)=0 and position('Probni trg' in receipt::text)=0,
    'keep waiting in facts without any private route text');
end $test$;
