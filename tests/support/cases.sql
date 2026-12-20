-- Run after tests/database/00_fixture.sql in a local rollback-only transaction.
create function pg_temp.rejected(actor uuid, op text, body jsonb, code text default 'UNAVAILABLE')
returns void language plpgsql as $$
begin
  if op in ('support.get','support.inbox','support.queue') then
    perform private.read_support(actor,op,body);
  elsif op='target' then perform private.support_target(actor,body);
  else perform private.write_support(actor,op,body); end if;
  raise exception 'Unexpected success for %',op;
exception when raise_exception then if sqlerrm<>code then raise; end if;
end $$;
create function pg_temp.observe(actor uuid,sid uuid,ticket uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object(
    'sub',actor,'role','authenticated','session_id',sid)::text,true);
  perform private.write_support(actor,'support.view',jsonb_build_object('caseId',ticket));
end $$;

do $$
declare
  author uuid:=pg_temp.person('Olga');
  sender uuid:=pg_temp.person('Nikola');
  operator_a uuid:=pg_temp.person('Podrska A');
  operator_b uuid:=pg_temp.person('Podrska B');
  outsider uuid:=pg_temp.person('Druga osoba');
  sid_a uuid:=gen_random_uuid();
  sid_b uuid:=gen_random_uuid();
  ticket uuid; picture uuid:=gen_random_uuid(); wrong uuid:=gen_random_uuid();
  data jsonb; ref jsonb; msg jsonb; agent uuid; name text;
begin
  foreach name in array array['support_cases','support_agents','support_events','support_decisions','support_views']
  loop
    perform pg_temp.expect(not exists (
      select from unnest(array['anon','authenticated','service_role']) r
      where has_table_privilege(r,'private.'||name,'SELECT,INSERT,UPDATE,DELETE')),
      'no direct table grants');
    perform pg_temp.expect((select relrowsecurity from pg_class where oid=('private.'||name)::regclass),
      'private tables have RLS');
  end loop;
  insert into auth.users(id,email_confirmed_at) values(operator_a,now()),(operator_b,now());
  insert into auth.sessions(id,user_id) values(sid_a,operator_a),(sid_b,operator_b);
  insert into private.support_agents(user_id,scope,can_appeal,expires_at)
    values(operator_a,'REPORT',true,now()+interval '1 hour'),(operator_b,'REPORT',false,now()+interval '1 hour'),
      (author,'REPORT',true,now()+interval '1 hour'),(sender,'REPORT',true,now()+interval '1 hour'),
      (outsider,'TECHNICAL',true,now()+interval '1 hour');
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state) values
    (picture,sender,'SUPPORT_PHOTO','image/jpeg',1234,repeat('2',64),'READY'),
    (wrong,outsider,'SUPPORT_PHOTO','image/jpeg',1234,repeat('3',64),'READY');
  msg:=jsonb_build_object('topic','REPORT','personId',author,'text','Test private explanation.');
  perform pg_temp.rejected(author,'support.create',msg);
  perform pg_temp.rejected(sender,'support.create',msg||jsonb_build_object('mediaId',wrong));
  data:=private.write_support(sender,'support.create',msg);
  ticket:=(data->>'id')::uuid;
  ref:=jsonb_build_object('caseId',ticket);
  perform pg_temp.expect(data=jsonb_build_object('id',ticket,'version',1),'minimal receipt');
  perform pg_temp.rejected(sender,'support.create',msg,'REPORT_EXISTS');
  perform pg_temp.expect(private.read_support(sender,'support.inbox','{}')#>>'{items,0,id}'=ticket::text,
    'case appears in personal queue');
  foreach agent in array array[sender,author,outsider] loop
    perform pg_temp.expect(not exists(select from jsonb_array_elements(
      private.read_support(agent,'support.queue','{}')->'items') e where e->>'id'=ticket::text),'conflict hidden');
    perform pg_temp.rejected(agent,'support.claim',ref||'{"version":1}');
    if agent<>sender then
      perform pg_temp.rejected(agent,'support.get',ref);
      perform pg_temp.rejected(agent,'support.reply',ref||'{"version":1,"text":"reply"}');
    end if;
  end loop;
  data:=private.read_support(operator_a,'support.queue','{}');
  perform pg_temp.expect(data#>>'{items,0,id}'=ticket::text and data#>>'{items,0,canClaim}'='true' and
    data::text not like '%'||sender::text||'%' and data::text not like '%'||author::text||'%'
    and data::text not like '%private explanation%' and data::text not like '%Olga%',
    'unclaimed queue excludes content and identities');
  perform pg_temp.rejected(operator_a,'support.get',ref);
  perform pg_temp.rejected(operator_a,'support.view',ref);
  perform private.write_support(operator_a,'support.claim',ref||'{"version":1}');
  perform pg_temp.rejected(operator_b,'support.claim',ref||'{"version":2}');
  perform pg_temp.rejected(operator_a,'support.get',ref);
  perform pg_temp.rejected(operator_a,'support.view',ref,'SESSION_EXPIRED');
  perform pg_temp.observe(operator_a,sid_a,ticket);
  data:=private.read_support(operator_a,'support.get',ref);
  perform pg_temp.expect(data->>'excerpt'='Olga' and data::text not like '%'||sender::text||'%'
    and data::text not like '%'||author::text||'%' and data::text not like '%'||operator_a::text||'%',
    'assigned operator gets minimized evidence and no identifiers');
  perform private.write_support(operator_a,'support.request',ref||'{"version":2,"text":"Dodajte dokaz."}');
  perform pg_temp.rejected(operator_a,'support.get',ref);
  perform pg_temp.rejected(sender,'support.reply',ref||'{"version":2,"text":"Dalje"}','STALE');
  perform private.write_support(sender,'support.reply',ref||jsonb_build_object('version',3,'mediaId',picture));
  perform pg_temp.expect(private.support_media_visible(sender,picture)
    and not private.support_media_visible(operator_a,picture) and not private.support_media_visible(author,picture),
    'new version needs fresh access');
  perform pg_temp.rejected(sender,'support.reply',ref||jsonb_build_object('version',4,'mediaId',picture));
  perform pg_temp.observe(operator_a,sid_a,ticket);
  perform pg_temp.expect(private.support_media_visible(operator_a,picture),'assigned viewer can read photo');
  perform set_config('request.jwt.claims',jsonb_build_object('sub',operator_a,'session_id',sid_b)::text,true);
  perform pg_temp.expect(not private.support_media_visible(operator_a,picture),'different session cannot reuse view');
  perform pg_temp.rejected(operator_a,'support.view',ref,'SESSION_EXPIRED');
  perform pg_temp.observe(operator_a,sid_a,ticket);
  update private.support_views set viewed_at=now()-interval '3 minutes' where case_id=ticket;
  perform pg_temp.expect(not private.support_media_visible(operator_a,picture),'audit expires');
  perform pg_temp.observe(operator_a,sid_a,ticket);
  update private.support_agents set revoked_at=now() where user_id=operator_a;
  perform pg_temp.expect(not private.support_media_visible(operator_a,picture),'revocation removes access');
  perform pg_temp.rejected(operator_a,'support.get',ref);
  update private.support_agents set revoked_at=null where user_id=operator_a;
  perform pg_temp.expect(not private.support_media_visible(operator_a,picture),'new grant requires a new view');
  perform pg_temp.observe(operator_a,sid_a,ticket);
  perform pg_temp.rejected(operator_a,'support.decide',ref||
    '{"version":4,"text":"Neispravno obrazlozenje.","outcome":"ACCEPTED","reason":"NO_BREACH"}','INVALID_INPUT');
  perform private.write_support(operator_a,'support.decide',ref||
    '{"version":4,"text":"Potrebno je jos dokaza.","outcome":"REJECTED","reason":"INSUFFICIENT"}');
  data:=private.read_support(sender,'support.get',ref);
  perform pg_temp.expect(data->>'canAppeal'='true' and data->>'excerpt' is null and
    data::text not like '%'||operator_a::text||'%' and data#>>'{events,4,reason}'='INSUFFICIENT',
    'sender can read decision and appeal, not internal IDs');
  perform private.write_support(sender,'support.appeal',ref||'{"version":5,"text":"Dodatno objasnjenje."}');
  perform pg_temp.rejected(operator_a,'support.claim',ref||'{"version":6}');
  perform pg_temp.rejected(operator_b,'support.claim',ref||'{"version":6}');
  update private.support_agents set can_appeal=true where user_id=operator_b;
  perform private.write_support(operator_b,'support.claim',ref||'{"version":6}');
  perform pg_temp.observe(operator_b,sid_b,ticket);
  perform private.write_support(operator_b,'support.decide',ref||
    '{"version":7,"text":"Proverom je utvrdjeno krsenje pravila.","outcome":"ACCEPTED","reason":"RULE_BREACH",
      "basis":"ABUSE","confirmed":true}');
  perform pg_temp.expect(exists(select from private.support_decisions d join private.support_decisions f on d.prior_id=f.id
    where d.case_id=ticket and f.case_id=ticket and d.operator_id<>f.operator_id),'independent decision chain');
  perform pg_temp.rejected(sender,'support.appeal',ref||'{"version":8,"text":"Ponovljena zalba."}');
  perform private.write_support(sender,'support.close',ref||'{"version":8}');
  perform pg_temp.rejected(operator_b,'support.view',ref);
  perform pg_temp.rejected(sender,'support.reply',ref||'{"version":9,"text":"Dopuna"}');
  perform pg_temp.expect(not private.support_media_visible(operator_b,picture),'closed photo restricted');
  perform pg_temp.expect((select count(*) from private.alert_events e where e.kind='SUPPORT'
    and e.data=jsonb_build_object('caseId',ticket) and e.recipient_id=sender)=3
    and not exists(select from private.alert_events e where e.data->>'caseId'=ticket::text and e.recipient_id<>sender),
    'only reporter gets a neutral notification');
end $$;

do $$
declare
  owner uuid:=pg_temp.person('Mila');
  candidate uuid:=pg_temp.person('Vuk','RS',true);
  outside_user uuid:=pg_temp.person('Vida','RS',true);
  job uuid:=pg_temp.task(owner);
  application uuid; agreement uuid; post uuid; qid uuid;
  target private.support_cases; msg jsonb; n integer;
begin
  perform pg_temp.rejected(candidate,'target','{"topic":"REPORT"}','INVALID_INPUT');
  perform pg_temp.rejected(candidate,'target',jsonb_build_object('topic','REPORT','taskId',job,'personId',owner),'INVALID_INPUT');
  perform pg_temp.rejected(candidate,'target',jsonb_build_object('topic','REPORT','taskId',job,'authorId',owner),'INVALID_INPUT');
  target:=private.support_target(candidate,jsonb_build_object('topic','REPORT','taskId',job));
  perform pg_temp.expect(target.author_id=owner and target.target_kind='TASK' and target.target_version=1,'task snapshot');
  target:=private.support_target(owner,jsonb_build_object('topic','PRIVACY','taskId',job));
  perform pg_temp.expect(target.author_id=owner,'own content request');
  insert into private.task_questions(job_id,author_id,job_version,terms_key,question,created_at)
    select j.id,candidate,j.version,private.question_terms(j),'Koliko soba?',now() from private.jobs j where j.id=job
    returning id into qid;
  msg:=jsonb_build_object('topic','REPORT','answerId',qid);
  perform pg_temp.rejected(candidate,'target',msg);
  update private.task_questions set answer='Dve sobe.',answered_at=now(),answered_version=job_version where id=qid;
  target:=private.support_target(candidate,msg);
  perform pg_temp.expect(target.author_id=owner and target.target_excerpt='Dve sobe.','answer author');
  target:=private.support_target(owner,jsonb_build_object('topic','REPORT','questionId',qid));
  perform pg_temp.expect(target.author_id=candidate and target.target_excerpt='Koliko soba?','question author');
  update private.task_questions set hidden=true where id=qid;
  perform pg_temp.rejected(candidate,'target',msg);
  application:=pg_temp.apply_for(candidate,job);
  perform private.write_domain(owner,'messages.send',jsonb_build_object('id',application,'text','Vazi li termin?'));
  select p.id into post from private.posts p where p.thread_id=application and p.author_id=owner;
  msg:=jsonb_build_object('topic','REPORT','messageId',post);
  target:=private.support_target(candidate,msg);
  perform pg_temp.expect(target.author_id=owner and target.target_excerpt='Vazi li termin?','message author');
  perform pg_temp.rejected(outside_user,'target',msg);
  agreement:=pg_temp.pick(owner,application);
  msg:=jsonb_build_object('topic','SAFETY','agreementId',agreement);
  target:=private.support_target(candidate,msg);
  perform pg_temp.expect(target.author_id=owner,'agreement counterpart');
  perform pg_temp.rejected(outside_user,'target',msg);
  update private.agreements set state='DONE',done_at=now() where id=agreement;
  insert into private.reviews(agreement_id,author_id,recipient_id,score,comment)
    values(agreement,owner,candidate,5,'Odlicno.');
  msg:=jsonb_build_object('topic','REPORT','reviewId',agreement,'authorId',owner);
  perform pg_temp.rejected(candidate,'target',msg-'authorId','INVALID_INPUT');
  perform pg_temp.rejected(candidate,'target',msg);
  target:=private.support_target(owner,msg||'{"topic":"PRIVACY"}');
  perform pg_temp.expect(target.author_id=owner,'own unpublished review');
  insert into private.reviews(agreement_id,author_id,recipient_id,score,comment)
    values(agreement,candidate,owner,3,'Zadovoljan.');
  target:=private.support_target(candidate,msg);
  perform pg_temp.expect(target.author_id=owner and target.target_excerpt='5/5 Odlicno.','public review by actual author');
  perform pg_temp.rejected(candidate,'target',msg||jsonb_build_object('authorId',outside_user));
  update private.reviews set hidden=true where agreement_id=agreement and author_id=owner;
  perform pg_temp.rejected(candidate,'target',msg);
  msg:='{"topic":"TECHNICAL","text":"Pomoc za prijavu."}';
  perform pg_temp.rejected(owner,'support.create',msg||'{"text":"  "}','INVALID_INPUT');
  perform pg_temp.rejected(owner,'support.create',msg||jsonb_build_object('text',repeat('a',3001)),'INVALID_INPUT');
  for n in 1..6 loop perform private.write_support(owner,'support.create',msg); end loop;
  perform pg_temp.rejected(owner,'support.create',msg,'TOO_FAST');
end $$;
