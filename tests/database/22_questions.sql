-- Uses the transaction-only fixture. No network, device, user or model.
create function pg_temp.question_login(actor uuid) returns uuid language plpgsql as $$
declare sid uuid:=gen_random_uuid();
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
  return sid;
end $$;

create function pg_temp.question_error(actor uuid,sid uuid,phase text,payload jsonb,expected text)
returns void language plpgsql as $$
begin
  perform public.uskoci_question_step(actor,sid,phase,payload);
  raise exception 'Expected failure %',expected;
exception when raise_exception then if sqlerrm<>expected then raise; end if;
end $$;

do $$
declare
  owner_id uuid:=pg_temp.person('Mina');
  asker uuid:=pg_temp.person('Vanja');
  outsider uuid:=pg_temp.person('Srđan');
  holder uuid:=pg_temp.question_login(owner_id);
  session_id uuid:=pg_temp.question_login(asker);
  other_session uuid:=pg_temp.question_login(outsider);
  task uuid:=pg_temp.task(owner_id,2);
  other_task uuid:=pg_temp.task(owner_id);
  get_list jsonb:=jsonb_build_object('taskId',task);
  request jsonb:=get_list||jsonb_build_object('version',1,'requestId',gen_random_uuid(),'text','Ima li lifta?');
  accepted jsonb:='{"result":{"decision":"ALLOW","reason":"OK","source":"LOCAL"}}';
  data jsonb;
  reply jsonb;
  qid uuid;
  first_page jsonb;
  last_page jsonb;
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform pg_temp.expect(not has_function_privilege('authenticated','public.uskoci_question_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_function_privilege('anon','gateway.question_step(uuid,uuid,text,jsonb)','EXECUTE')
    and has_function_privilege('service_role','public.uskoci_question_step(uuid,uuid,text,jsonb)','EXECUTE'),
    'only service role can submit a classified message');
  perform pg_temp.question_error(asker,holder,'begin',request,'SESSION_EXPIRED');
  perform pg_temp.question_error(owner_id,holder,'begin',request,'UNAVAILABLE');
  perform pg_temp.question_error(asker,session_id,'begin',request||'{"version":2}','STALE');
  perform pg_temp.question_error(asker,session_id,'begin',request||'{"text":"ime@example.invalid, koja je tačna adresa?"}','PUBLIC_PRIVATE_ADDRESS');
  perform pg_temp.question_error(asker,session_id,'begin',request||jsonb_build_object('text',repeat('a',501)),'INVALID_INPUT');
  perform pg_temp.question_error(asker,session_id,'finish',request||accepted,'UNAVAILABLE');
  data:=public.uskoci_question_step(asker,session_id,'begin',request);
  perform pg_temp.expect(data->>'state'='ACQUIRED' and data->>'kind'='QUESTION'
    and not (data ?| array['terms','question','ownerId','actor','locations']),'minimal question context');
  perform pg_temp.expect(public.uskoci_question_step(asker,session_id,'begin',request)->>'error'='QUESTION_PENDING',
    'same request cannot trigger a second check');
  perform pg_temp.expect(public.uskoci_question_step(asker,session_id,'reserve',
    request||'{"model":"disabled","reserve":8000}')->>'allowed'='false','default local-only policy');
  perform pg_temp.question_error(asker,session_id,'finish',request||accepted||'{"text":"Drugo?"}','REQUEST_REUSED');
  perform pg_temp.question_error(asker,session_id,'finish',request||'{"result":{"decision":"ALLOW","reason":"ABUSE"}}','INVALID_INPUT');
  insert into private.blocks(by_user,blocked_user) values(owner_id,asker);
  perform pg_temp.question_error(asker,session_id,'finish',request||accepted,'UNAVAILABLE');
  delete from private.blocks where by_user=owner_id and blocked_user=asker;
  data:=public.uskoci_question_step(asker,session_id,'finish',request||accepted);
  qid:=(data->>'id')::uuid;
  perform pg_temp.expect(qid is not null and public.uskoci_question_step(asker,session_id,'begin',request)=data
    and public.uskoci_question_step(asker,session_id,'finish',request||accepted)=data,'replayed receipt');
  perform pg_temp.expect((select count(*)=1 from private.alert_events e where e.kind='QUESTION'
    and e.recipient_id=owner_id and e.data->>'questionId'=qid::text),'one notification for the question');
  perform pg_temp.question_error(asker,session_id,'begin',request||jsonb_build_object('requestId',gen_random_uuid(),
    'text','ИМА ЛИ ЛИФТА!'),'DUPLICATE_QUESTION');
  perform pg_temp.question_error(asker,session_id,'begin',request||jsonb_build_object('requestId',gen_random_uuid(),
    'text','Koliko je spratova?'),'TOO_FAST');
  perform pg_temp.expect(private.read_questions(asker,'questions.list',get_list)#>>'{0,mine}'='true'
    and private.read_questions(owner_id,'questions.list',get_list)#>>'{0,canAnswer}'='true'
    and private.read_questions(outsider,'questions.list',get_list)#>>'{0,canAnswer}'='false','permissions on each view');
  perform pg_temp.expect(private.support_question_author(outsider,qid)=asker and
    private.support_answer_author(outsider,qid) is null,'report attribution before reply');
  reply:=get_list||jsonb_build_object('requestId',gen_random_uuid(),'text','Da, lift radi.','questionId',qid,'version',1);
  perform pg_temp.question_error(outsider,other_session,'begin',reply,'UNAVAILABLE');
  perform pg_temp.question_error(owner_id,holder,'begin',reply||jsonb_build_object('taskId',other_task),'UNAVAILABLE');
  perform pg_temp.question_error(owner_id,holder,'begin',reply||'{"text":"Ipak je nova cena 3000 dinara."}','PUBLIC_TERMS_CHANGE');
  perform pg_temp.question_error(owner_id,holder,'begin',reply||jsonb_build_object('text',repeat('a',1001)),'INVALID_INPUT');
  data:=public.uskoci_question_step(owner_id,holder,'begin',reply);
  perform pg_temp.expect(data->>'question'='Ima li lifta?' and data->>'kind'='ANSWER' and data#>>'{terms,price,minor}'='100001'
    and data::text not like '%Ulaz%' and data::text not like '%45.25483%' and data::text not like '%'||asker::text||'%',
    'review terms without pin, identity or access note');
  -- Occupying one slot increments version without modifying the public terms.
  update private.jobs set version=2,free_slots=array[2] where id=task;
  perform pg_temp.question_error(owner_id,holder,'finish',reply||accepted,'STALE');
  reply:=reply||jsonb_build_object('version',2,'requestId',gen_random_uuid());
  data:=public.uskoci_question_step(owner_id,holder,'begin',reply);
  perform pg_temp.expect(data->>'state'='ACQUIRED','older question survives slot change');
  update private.task_questions set hidden=true where id=qid;
  perform pg_temp.question_error(owner_id,holder,'finish',reply||accepted,'UNAVAILABLE');
  perform pg_temp.expect(private.read_questions(owner_id,'questions.list',get_list)='[]'
    and private.support_question_author(outsider,qid) is null
    and private.support_question_excerpt(outsider,qid,false) is null,'hidden content unavailable');
  update private.task_questions set hidden=false where id=qid;
  perform pg_temp.expect(public.uskoci_question_step(owner_id,holder,'finish',reply||accepted)->>'id'=qid::text,
    'accepted answer');
  perform pg_temp.expect(public.uskoci_question_step(owner_id,holder,'begin',reply)->>'id'=qid::text
    and private.support_answer_author(outsider,qid)=owner_id
    and private.support_question_excerpt(outsider,qid,true)='Da, lift radi.'
    and private.support_question_excerpt(outsider,qid,false)='Ima li lifta?','answer receipt and distinct report target');
  perform pg_temp.expect((select count(*)=1 from private.alert_events e where e.kind='QUESTION'
    and e.recipient_id=asker and e.data->>'questionId'=qid::text),'one notification for the answer');
  perform pg_temp.question_error(owner_id,holder,'begin',reply||jsonb_build_object('requestId',gen_random_uuid()),'STALE');
  data:=private.read_questions(owner_id,'questions.list',get_list);
  perform pg_temp.expect(data#>>'{0,answer}'='Da, lift radi.' and data#>>'{0,canAnswer}'='false'
    and data#>>'{0,answeredAt}' is not null,'answer can never be edited');
  insert into private.blocks(by_user,blocked_user) values(asker,outsider);
  perform pg_temp.expect(private.read_questions(outsider,'questions.list',get_list)='[]','blocked third party');
  delete from private.blocks where by_user=asker and blocked_user=outsider;
  update private.jobs set price_minor=170000,version=3 where id=task;
  perform pg_temp.expect(private.read_questions(outsider,'questions.list',get_list)='[]','new terms hide old Q&A');
  insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at)
    select j.id,j.version,private.question_terms(j),asker,'Pitanje broj '||i,now()-make_interval(mins=>i)
    from private.jobs j cross join generate_series(1,28) i where j.id=task;
  first_page:=private.read_questions(owner_id,'questions.list',get_list);
  last_page:=private.read_questions(owner_id,'questions.list',get_list||jsonb_build_object('before',first_page#>>'{24,at}'));
  perform pg_temp.expect(jsonb_array_length(first_page)=25 and jsonb_array_length(last_page)=3 and
    last_page#>>'{0,text}'='Pitanje broj 26','opaque time cursor is stable');
  perform pg_temp.question_error(asker,session_id,'begin',request||jsonb_build_object('requestId',gen_random_uuid(),
    'taskId',other_task,'text','Ko daje materijal?'),'TOO_FAST');
  update private.jobs set state='CLOSED',version=4 where id=task;
  perform pg_temp.question_error(outsider,other_session,'begin',request||'{"version":4}','UNAVAILABLE');
  perform pg_temp.expect(private.read_questions(owner_id,'questions.list',get_list)#>>'{0,canAnswer}'='false',
    'no answers after closing');
end $$;

-- The synthetic classifications below are inert SQL inputs. Exercise a
-- denial, an unmetered interruption and a metered review without an API.
do $$
declare
  who uuid:=pg_temp.person('Nikola');
  owner_id uuid:=pg_temp.person('Iva');
  sid uuid:=pg_temp.question_login(who);
  task uuid:=pg_temp.task(owner_id);
  rid uuid:=gen_random_uuid();
  req jsonb:=jsonb_build_object('requestId',rid,'taskId',task,'version',1,'text','Da li je boja obezbeđena?');
  reservation jsonb:='{"model":"test-only","reserve":800}';
  result jsonb;
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='test-only',max_turn_tokens=800,user_day_tokens=1500,
    day_tokens=999999999 where singleton;
  perform public.uskoci_question_step(who,sid,'begin',req);
  perform pg_temp.expect(public.uskoci_question_step(who,sid,'reserve',req||reservation)->>'allowed'='true',
    'spending is gated by existing global and per-user limits');
  perform pg_temp.question_error(who,sid,'reserve',req||reservation,'REQUEST_REUSED');
  result:=public.uskoci_question_step(who,sid,'finish',req||
    '{"result":{"source":"GEMINI","decision":"REVIEW","reason":"CONTEXT","usage":{"totalTokenCount":490}}}');
  perform pg_temp.expect(result->>'error'='PUBLIC_CONTEXT' and
    public.uskoci_question_step(who,sid,'begin',req)=result and
    (select charged=490 from private.model_usage where user_id=who and request_id=rid),'metered denial and receipt');
  rid:=gen_random_uuid();
  req:=req||jsonb_build_object('requestId',rid);
  perform public.uskoci_question_step(who,sid,'begin',req);
  perform pg_temp.expect(public.uskoci_question_step(who,sid,'reserve',req||reservation)->>'allowed'='true',
    'released unused tokens');
  perform public.uskoci_question_step(who,sid,'fail',req);
  perform pg_temp.expect((select charged=800 from private.model_usage where user_id=who and request_id=rid),
    'ambiguous outcome keeps the full reservation');
  req:=req||jsonb_build_object('requestId',gen_random_uuid());
  perform public.uskoci_question_step(who,sid,'begin',req);
  perform pg_temp.expect(public.uskoci_question_step(who,sid,'reserve',req||reservation)->>'allowed'='false',
    'shared daily ceiling is binding');
  perform pg_temp.expect(not exists(select from private.task_questions where job_id=task) and
    not exists(select from private.alert_events where data->>'taskId'=task::text and kind='QUESTION'),
    'no message or alert for a denied or uncertain submission');
  insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at,hidden)
    select j.id,j.version,private.question_terms(j),who,'Prvo pitanje '||i,now()-make_interval(hours=>i),i=1
    from private.jobs j cross join generate_series(1,3) i where j.id=task;
  perform pg_temp.question_error(who,sid,'begin',req||jsonb_build_object('requestId',gen_random_uuid()),'TOO_FAST');
  update private.task_questions set created_at=now()-interval '25 hours' where job_id=task and hidden;
  perform pg_temp.expect(public.uskoci_question_step(who,sid,'begin',
    req||jsonb_build_object('requestId',gen_random_uuid()))->>'state'='ACQUIRED','rolling window expires');
  update private.model_limits set enabled=false,model='',max_turn_tokens=0,user_day_tokens=0,day_tokens=0 where singleton;
end $$;
