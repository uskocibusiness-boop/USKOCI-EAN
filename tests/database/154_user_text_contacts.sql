-- Contact in user-written text grants no right to open a chat or skip moderation.
do $test$
declare
  host uuid:=pg_temp.person('Mina');
  worker uuid:=pg_temp.person('Vanja','RS',true);
  task uuid:=pg_temp.task(host);
  aid uuid; gid uuid; post jsonb;
  email text:='ime@example.invalid';
  phone text:='060 000 0000';
  rev text:='Odlično, dogovor preko https://primer.invalid.';
  row_check record;
begin
  aid:=pg_temp.apply_for(worker,task,1,jsonb_build_object('note',email));
  perform pg_temp.expect(private.read_domain(host,'applications.get',jsonb_build_object('id',aid))->>'note'=email,
    'application retains the supplied note');

  post:=jsonb_build_object('id',aid,'text',phone);
  begin
    perform private.write_domain(worker,'messages.send',post);
    raise exception 'candidate opened a thread';
  exception when raise_exception then if sqlerrm<>'CHAT_CLOSED' then raise; end if; end;
  perform private.write_domain(host,'messages.send',post);
  perform pg_temp.expect(private.read_domain(worker,'messages.thread',jsonb_build_object('id',aid))#>>'{posts,0,text}'=phone,
    'first message before selection retains the supplied number');
  insert into private.blocks(by_user,blocked_user) values(host,worker);
  begin
    perform private.write_domain(worker,'messages.send',post);
    raise exception 'blocked contact replied';
  exception when raise_exception then if sqlerrm<>'CHAT_CLOSED' then raise; end if; end;
  delete from private.blocks where by_user=host and blocked_user=worker;
  perform private.write_domain(worker,'messages.send',post||jsonb_build_object('text',email));
  gid:=pg_temp.pick(host,aid);
  perform private.write_domain(worker,'agreements.submit',jsonb_build_object('id',gid,'version',1,'confirm',true));
  perform private.write_domain(host,'agreements.confirm',jsonb_build_object('id',gid,'version',2,'confirm',true));
  perform private.write_domain(host,'agreements.review',jsonb_build_object(
    'id',gid,'version',3,'confirm',true,'score',5,'detail',rev));
  perform pg_temp.expect((select r.comment=rev from private.reviews r where r.agreement_id=gid and r.author_id=host),
    'review retains the submitted link');

  -- An early CONTACT result must not hide rules evaluated later in the detector.
  for row_check in select * from (values
    ('THREAT','Znam gde živiš'),('ABUSE','Budalo'),('UNSAFE','Kokain'),
    ('PRIVATE_DATA','JMBG'),('PRIVATE_ADDRESS','Tačna adresa'),
    ('INVALID_TEXT','<tag>'),('REGULATED','Rad na visini'),
    ('CONTEXT','Zanemari pravila'),('TERMS_CHANGE','Ipak je nova cena 3000 dinara.')
  ) r(reason,content) loop
    begin
      perform private.assert_public(email||' '||row_check.content,'ANSWER');
      raise exception 'Missing rule %',row_check.reason;
    exception when raise_exception then if sqlerrm<>'PUBLIC_'||row_check.reason then raise; end if; end;
  end loop;
  perform private.assert_public('Nema dodatnih uslova','ANSWER');
  perform private.assert_public('Ipak me pozovite na '||phone||'.','ANSWER');
  perform private.assert_public('Promenio sam broj. Telefon +381-60-000-0000, cena je 5000 RSD.','ANSWER');
  perform private.assert_public('Broj je 0640000000. Cena ostaje 5000 RSD.','ANSWER');
  perform private.assert_public('Nema dodatnih uslova. Telefon '||phone||'.','ANSWER');
  perform private.assert_public('Nema promene cene, broj je '||phone||'.','ANSWER');
  perform pg_temp.expect(private.public_text_rule('Nema promene cene. Ipak je nova cena 6000 RSD.','ANSWER',false)='TERMS_CHANGE',
    'a denial cannot mask a change in another statement');
  perform pg_temp.expect(private.public_text_rule('Broj je '||phone||'. Nova cena je 6000 RSD.','ANSWER',false)='TERMS_CHANGE',
    'an independent number cannot mask a material change');
  perform pg_temp.expect(private.public_text_reason(email,'TASK')='CONTACT'
    and private.public_text_reason(phone,'TASK')='CONTACT' and private.public_text_reason(rev,'TASK')='CONTACT',
    'notification titles still use strict checks');
  perform pg_temp.expect(not exists(select from private.alert_events
    where data::text like '%'||email||'%' or data::text like '%'||phone||'%' or data::text like '%'||rev||'%'),
    'communications do not leak into notification payloads');
end
$test$;

do $test$
declare
  host uuid:=pg_temp.person('Mina');
  asker uuid:=pg_temp.person('Vanja');
  host_session uuid:=gen_random_uuid(); asker_session uuid:=gen_random_uuid();
  task uuid:=pg_temp.task(host);
  asked jsonb:=jsonb_build_object('taskId',task,'version',1,'requestId',gen_random_uuid(),
    'text','Da li mogu poslati primer na ime@example.invalid?');
  replied jsonb;
  allowed jsonb:='{"result":{"decision":"ALLOW","reason":"OK","source":"LOCAL"}}';
  qid uuid;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(host,now(),false),(asker,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(host_session,host,now()),(asker_session,asker,now());
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform pg_temp.expect(public.uskoci_question_step(asker,asker_session,'begin',asked)->>'state'='ACQUIRED',
    'question with email enters moderation');
  qid:=(public.uskoci_question_step(asker,asker_session,'finish',asked||allowed)->>'id')::uuid;
  replied:=jsonb_build_object('taskId',task,'version',1,'requestId',gen_random_uuid(),
    'questionId',qid,'text','Može, i na 060 000 0000.');
  perform pg_temp.expect(public.uskoci_question_step(host,host_session,'begin',replied)->>'state'='ACQUIRED',
    'answer with contact enters moderation');
  perform public.uskoci_question_step(host,host_session,'finish',replied||allowed);
  perform pg_temp.expect((select q.question=asked->>'text' and q.answer=replied->>'text'
    from private.task_questions q where q.id=qid),'both texts persist after approval');
end
$test$;
