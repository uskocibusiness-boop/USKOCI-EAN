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
    "reply":"Koja je srednja stanica?","usage":{"totalTokenCount":72},
    "facts":{"services":[],"partialRoute":["Novi Sad",null,"Novi Sad"],"people":1}}';
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1200,
    user_day_tokens=9000,day_tokens=1000000000 where singleton;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  insert into private.drafts(id,owner_id,kind,market,stage,version)
    values(draft,actor,'WORKER','RS','ASK',3);
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,
      provider_reply,started_at,finished_at)
    select actor,gen_random_uuid(),draft,n-1,'DONE','Tekst',repeat('a',420)||n,'GEMINI',true,
      now()-(4-n)*interval '1 minute',now()-(4-n)*interval '1 minute' from generate_series(1,3) n;
  msg:=jsonb_build_object('draftId',draft,'version',3,'role','WORKER','requestId',rid,'text','Prva od poslednje dve.');
  receipt:=public.uskoci_interview_step(actor,sid,'begin',msg);
  perform pg_temp.expect(length(receipt#>>'{history,0,1,text}')=420
    and receipt#>>'{history,1,1,text}'=repeat('a',420)||'2'
    and receipt#>>'{history,2,1,text}'=repeat('a',420)||'3','last two profile suggestions complete and bounded');
  perform public.uskoci_interview_step(actor,sid,'fail',msg);

  draft:=gen_random_uuid();
  msg:=jsonb_build_object('draftId',draft,'requestId',gen_random_uuid(),'version',0,'role','NEED',
    'locationAllowed',true,'text','Probni trg 14, zatim neodređeno mesto, pa nazad.');
  perform public.uskoci_interview_step(actor,sid,'begin',msg);
  perform public.uskoci_interview_step(actor,sid,'reserve',msg||reserve);
  receipt:=public.uskoci_interview_step(actor,sid,'finish',msg||jsonb_build_object('result',answer));
  perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,version}'='1','partial route durable');
  msg:=msg||jsonb_build_object('requestId',gen_random_uuid(),'version',1,'text','Srednja stanica je Subotica.');
  receipt:=public.uskoci_interview_step(actor,sid,'begin',msg);
  perform pg_temp.expect(receipt#>>'{history,0,0,text}'='' and receipt#>>'{history,0,1,privateMap}'='true'
    and receipt#>'{facts,partialRoute}'=answer#>'{facts,partialRoute}' and receipt#>>'{facts,people}'='1',
    'coarse order without reuse of a private address');
  perform public.uskoci_interview_step(actor,sid,'reserve',msg||reserve);
  answer:=jsonb_set(answer,'{facts,schedule}',
    '{"kind":"FIXED_WINDOW","startsAt":"2031-03-01T08:00:00Z","endsAt":"2031-03-01T08:00:00Z"}');
  receipt:=public.uskoci_interview_step(actor,sid,'finish',msg||jsonb_build_object('result',answer));
  perform pg_temp.expect(receipt->>'state'='FAILED' and (select version=1 and not facts?'schedule'
    from private.drafts where id=draft) and (select charged=72 from private.model_usage
    where user_id=actor and request_id=(msg->>'requestId')::uuid),'invalid interval settled, draft intact');
end $test$;
