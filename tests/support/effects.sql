-- Run after tests/database/00_fixture.sql in a fresh local transaction.
create function pg_temp.agent(label text) returns uuid language plpgsql as $$
declare operator uuid:=pg_temp.person(label);
begin
  insert into auth.users(id,email_confirmed_at) values(operator,now());
  insert into auth.sessions(id,user_id) values(gen_random_uuid(),operator);
  insert into private.support_agents(user_id,scope,can_appeal,expires_at)
    select operator,t,true,now()+interval '2 hours' from unnest(array['REPORT','SAFETY','PRIVACY']) t;
  return operator;
end $$;
create function pg_temp.report(sender uuid,ref jsonb,topic text default 'REPORT') returns uuid language plpgsql as $$
begin
  return (private.write_support(sender,'support.create',ref||jsonb_build_object(
    'topic',topic,'text','Never forward this private statement.'))->>'id')::uuid;
end $$;
create function pg_temp.assign_case(operator uuid,ticket uuid) returns integer language plpgsql as $$
declare version_nr integer; ref jsonb:=jsonb_build_object('caseId',ticket);
begin
  select c.version into version_nr from private.support_cases c where c.id=ticket;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',operator,'role','authenticated',
    'session_id',(select s.id from auth.sessions s where s.user_id=operator))::text,true);
  if exists(select from private.support_cases c where c.id=ticket and c.assignee_id is null) then
    perform private.write_support(operator,'support.claim',ref||jsonb_build_object('version',version_nr));
  end if;
  return (private.write_support(operator,'support.view',ref)->>'version')::int;
end $$;
create function pg_temp.resolve_case(operator uuid,ticket uuid,reason text default 'RULE_BREACH')
returns uuid language plpgsql as $$
declare
  version_nr integer:=pg_temp.assign_case(operator,ticket);
  result jsonb; n uuid;
begin
  result:=private.write_support(operator,'support.decide',jsonb_build_object(
    'caseId',ticket,'version',version_nr,'text','Independent private justification.',
    'outcome',case when reason in ('RESOLVED','PRIVACY','RULE_BREACH') then 'ACCEPTED' else 'REJECTED' end,
    'reason',reason,'confirmed',true)||case when reason='RULE_BREACH' then '{"basis":"ABUSE"}'::jsonb else '{}' end);
  select m.notice_case_id into n from private.support_measures m join private.support_decisions d
    on d.id=m.source_decision_id where d.case_id=ticket;
  return n;
end $$;
create function pg_temp.appeal_measure(sender uuid,notice uuid) returns void language plpgsql as $$
begin
  perform private.write_support(sender,'support.appeal',jsonb_build_object(
    'caseId',notice,'version',(select c.version from private.support_cases c where c.id=notice),
    'text','Independent appeal.'));
end $$;
create function pg_temp.no_access(actor uuid,op text,body jsonb) returns void language plpgsql as $$
begin
  perform private.read_domain(actor,op,body);
  raise exception 'Unexpected access through %',op;
exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if;
end $$;

-- The reported author can contest an order, but sees no source case details.
do $$
declare
  person uuid:=pg_temp.person('Milan');
  issuer uuid:=pg_temp.agent('Podrska A');
  reviewer uuid:=pg_temp.agent('Podrska B');
  sender uuid:=pg_temp.agent('Prijavilac');
  other uuid:=pg_temp.person('Drugi korisnik');
  avatar uuid:=gen_random_uuid(); first_case uuid; second_case uuid; one uuid; two uuid;
  ref jsonb:=jsonb_build_object('personId',person); material jsonb; detail jsonb;
begin
  perform pg_temp.expect(not has_table_privilege('authenticated','private.support_measures','SELECT,INSERT,UPDATE,DELETE')
    and not has_function_privilege('authenticated','private.support_effect(uuid)','execute'),'no direct enforcement grants');
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    values(avatar,person,'AVATAR','image/jpeg',128,repeat('a',64),'READY');
  -- Synthetic positive receipt for the public pointer, in this rollback only.
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
    select m.owner_id,gen_random_uuid(),m.id,m.kind,m.sha256,private.photo_policy(),'ALLOW','OK',clock_timestamp()
    from private.media m where m.id=avatar and m.owner_id=person and m.state='READY';
  perform private.write_media(person,'media.avatar',jsonb_build_object('mediaId',avatar,'version',1));
  first_case:=pg_temp.report(sender,ref);
  second_case:=pg_temp.report(other,ref);
  perform pg_temp.assign_case(issuer,first_case);
  material:=jsonb_build_object('caseId',first_case,'version',2,'reason','RULE_BREACH',
    'outcome','ACCEPTED','text','Explanation of the decision.');
  begin
    perform private.write_support(issuer,'support.decide',material);
    raise exception 'confirmed without explicit consent';
  exception when raise_exception then if sqlerrm<>'CONFIRM_REQUIRED' then raise; end if; end;
  begin
    perform private.write_support(issuer,'support.decide',material||'{"confirmed":true}');
    raise exception 'no neutral public reason';
  exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  one:=pg_temp.resolve_case(issuer,first_case);
  two:=pg_temp.resolve_case(issuer,second_case);
  perform pg_temp.expect(one is not null and two is not null and one<>two,'independent notices');
  perform pg_temp.expect(private.profile_restricted(person) and private.person(person)->>'name' is null
    and private.person(person)->>'avatarId' is null,'public profile minimized');
  perform pg_temp.no_access(other,'work.person',jsonb_build_object('userId',person));
  perform pg_temp.no_access(other,'media.get',jsonb_build_object('mediaId',avatar));
  perform pg_temp.no_access(other,'support.get',jsonb_build_object('caseId',one));
  detail:=private.read_support(person,'support.get',jsonb_build_object('caseId',one));
  perform pg_temp.expect(detail#>>'{notice,basis}'='ABUSE' and detail->>'canAppeal'='true'
    and detail::text not like '%'||sender::text||'%' and detail::text not like '%'||first_case::text||'%'
    and detail::text not like '%private statement%' and detail::text not like '%private justification%'
    and detail::text not like '%'||issuer::text||'%','notice is independent of source');
  perform pg_temp.appeal_measure(person,one);
  perform pg_temp.expect((select not private.support_claimable(issuer,c)
    and not private.support_claimable(sender,c) and private.support_claimable(reviewer,c)
    from private.support_cases c where c.id=one),'issuer and original reporter excluded');
  perform pg_temp.resolve_case(reviewer,one,'RESOLVED');
  perform pg_temp.expect(private.profile_restricted(person),'one lift must not undo an independent order');
  perform pg_temp.appeal_measure(other,second_case);
  perform pg_temp.resolve_case(reviewer,second_case,'NO_BREACH');
  perform pg_temp.expect(not private.profile_restricted(person)
    and private.person(person)->>'name'='Milan' and private.media_visible(other,avatar),'last active order lifted');
  detail:=private.read_support(person,'support.get',jsonb_build_object('caseId',two));
  perform pg_temp.expect(detail#>>'{notice,active}'='false' and detail->>'canAppeal'='false','void notice has no appeal');

  -- A stale screenshot or a changed profile is never grounds for a new order.
  first_case:=pg_temp.report(sender,ref);
  update private.accounts set display_name='Milos',version=version+1 where id=person;
  begin perform pg_temp.resolve_case(issuer,first_case);
    raise exception 'stale material enforced';
  exception when raise_exception then if sqlerrm<>'TARGET_CHANGED' then raise; end if; end;
  perform pg_temp.expect(not private.profile_restricted(person),'stale action rolled back');
  first_case:=pg_temp.report(sender,ref,'PRIVACY');
  perform pg_temp.resolve_case(issuer,first_case,'PRIVACY');
  perform pg_temp.expect(not private.profile_restricted(person),'privacy request cannot hide another person');
  first_case:=pg_temp.report(person,ref,'PRIVACY');
  perform pg_temp.resolve_case(issuer,first_case,'PRIVACY');
  perform pg_temp.expect(private.profile_restricted(person) and private.allowed(person)
    and (select m.notice_case_id is null from private.support_measures m
      where m.subject_id=person and m.lifted_at is null),'own privacy hides public profile without blocking login');
end $$;

-- Content checks cover map, search, question/answer attribution, a private
-- photo in a conversation, task attachments and independent review authors.
do $$
declare
  owner uuid:=pg_temp.person('Nevena');
  worker uuid:=pg_temp.person('Luka','RS',true);
  other uuid:=pg_temp.person('Vida','RS',true);
  issuer uuid:=pg_temp.agent('Podrska C');
  reviewer uuid:=pg_temp.agent('Podrska D');
  job uuid:=pg_temp.task(owner,3,'{"title":"Farbanje hodnika"}');
  app uuid; agreement uuid; ticket uuid; notice uuid; qid uuid; answer_notice uuid;
  photo uuid:=gen_random_uuid(); other_photo uuid:=gen_random_uuid(); attachment uuid:=gen_random_uuid();
  post uuid; data jsonb; ref jsonb; page jsonb; p jsonb;
begin
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state) values
    (photo,owner,'MESSAGE_PHOTO','image/jpeg',600,repeat('a',64),'READY'),
    (other_photo,owner,'MESSAGE_PHOTO','image/jpeg',600,repeat('b',64),'READY'),
    (attachment,owner,'TASK_PHOTO','image/jpeg',600,repeat('c',64),'READY');
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
    select m.owner_id,gen_random_uuid(),m.id,m.kind,m.sha256,private.photo_policy(),'ALLOW','OK',clock_timestamp()
    from private.media m where m.id=attachment and m.owner_id=owner and m.state='READY';
  perform private.attach_media(owner,attachment,'TASK_PHOTO');
  update private.jobs set media_ids=array[attachment] where id=job;
  insert into private.task_questions(job_id,author_id,job_version,terms_key,question,created_at,answer,answered_at,answered_version)
    select j.id,worker,j.version,private.question_terms(j),'Ko ima boju?',now(),'Imam ja.',now(),j.version
      from private.jobs j where j.id=job returning id into qid;
  ticket:=pg_temp.report(other,jsonb_build_object('answerId',qid));
  answer_notice:=pg_temp.resolve_case(issuer,ticket);
  ref:=jsonb_build_object('taskId',job);
  page:=private.read_questions(other,'questions.list',ref);
  perform pg_temp.expect(page#>>'{0,text}'='Ko ima boju?' and page#>>'{0,answer}' is null
    and page#>>'{0,answeredAt}' is null and private.support_answer_author(other,qid) is null
    and private.support_question_excerpt(other,qid,true) is null,'only the answer is restricted');
  perform pg_temp.appeal_measure(owner,answer_notice);
  perform pg_temp.resolve_case(reviewer,answer_notice,'RESOLVED');
  perform pg_temp.expect(private.read_questions(other,'questions.list',ref)#>>'{0,answer}'='Imam ja.','answer restored');
  ticket:=pg_temp.report(other,jsonb_build_object('questionId',qid));
  notice:=pg_temp.resolve_case(issuer,ticket);
  perform pg_temp.appeal_measure(worker,notice);
  perform pg_temp.resolve_case(reviewer,notice,'INSUFFICIENT');
  data:=private.read_support(worker,'support.get',jsonb_build_object('caseId',notice));
  perform pg_temp.expect(data#>>'{notice,active}'='true' and data->>'canAppeal'='false',
    'unsuccessful challenge leaves the order active and cannot be repeated');
  perform pg_temp.expect(private.read_questions(other,'questions.list',ref)='[]','hidden question with dependent reply');

  app:=pg_temp.apply_for(worker,job);
  perform private.write_domain(owner,'messages.send',jsonb_build_object('id',app,'kind','MESSAGE_PHOTO','mediaId',other_photo));
  p:=private.write_domain(owner,'messages.send',jsonb_build_object('id',app,'kind','MESSAGE_PHOTO','mediaId',photo));
  post:=(p->>'id')::uuid;
  ticket:=pg_temp.report(worker,jsonb_build_object('messageId',post));
  perform pg_temp.no_access(issuer,'media.get',jsonb_build_object('mediaId',photo));
  perform pg_temp.assign_case(issuer,ticket);
  data:=private.read_support(issuer,'support.get',jsonb_build_object('caseId',ticket));
  perform pg_temp.expect(data#>>'{evidence,0,id}'=photo::text and data::text not like '%'||other_photo::text||'%'
    and private.media_visible(issuer,photo),'only selected evidence');
  perform pg_temp.no_access(issuer,'media.get',jsonb_build_object('mediaId',other_photo));
  perform pg_temp.no_access(issuer,'messages.thread',jsonb_build_object('id',app));
  insert into private.blocks(by_user,blocked_user) values(owner,issuer);
  perform pg_temp.no_access(issuer,'support.get',jsonb_build_object('caseId',ticket));
  perform pg_temp.no_access(issuer,'media.get',jsonb_build_object('mediaId',photo));
  delete from private.blocks where by_user=owner and blocked_user=issuer;
  update private.support_agents set granted_at=now()-interval '2 hours',expires_at=now()-interval '1 hour'
    where user_id=issuer and scope='REPORT';
  perform pg_temp.no_access(issuer,'support.get',jsonb_build_object('caseId',ticket));
  perform pg_temp.no_access(issuer,'media.get',jsonb_build_object('mediaId',photo));
  perform pg_temp.expect((select private.support_claimable(reviewer,c) from private.support_cases c where c.id=ticket),
    'another active operator can continue an expired assignment');
  update private.support_agents set granted_at=now(),expires_at=now()+interval '1 hour'
    where user_id=issuer and scope='REPORT';
  perform pg_temp.no_access(issuer,'media.get',jsonb_build_object('mediaId',photo));
  notice:=pg_temp.resolve_case(issuer,ticket);
  perform pg_temp.no_access(issuer,'media.get',jsonb_build_object('mediaId',photo));
  perform pg_temp.no_access(worker,'media.get',jsonb_build_object('mediaId',photo));
  page:=private.read_messages(worker,'messages.thread',jsonb_build_object('id',app));
  perform pg_temp.expect(page#>>'{last,mediaId}'=other_photo::text and page::text not like '%'||photo::text||'%'
    and page->>'unread'='1','hidden attachment does not survive in preview or unread count');
  perform pg_temp.expect(not private.alert_target_allowed(worker,'MESSAGE',jsonb_build_object(
    'threadId',app,'messageId',post,'actorId',owner)),'no notification route to hidden post');
  perform pg_temp.appeal_measure(owner,notice);
  update private.posts set hidden=true where id=post;
  perform pg_temp.resolve_case(reviewer,notice,'RESOLVED');
  perform pg_temp.no_access(worker,'media.get',jsonb_build_object('mediaId',photo));
  perform pg_temp.expect(not private.restricted('MESSAGE',post) and
    (select hidden from private.posts where id=post),'lifting an order respects domain restrictions');

  agreement:=pg_temp.pick(owner,app);
  ticket:=pg_temp.report(other,ref);
  notice:=pg_temp.resolve_case(issuer,ticket);
  page:=private.read_tasks(other,'tasks.search',jsonb_build_object('ids',array[job]));
  perform pg_temp.expect(page->>'total'='0' and page->'pins'='[]','hidden listing leaves search and map');
  perform pg_temp.no_access(other,'tasks.get',jsonb_build_object('id',job));
  perform pg_temp.no_access(worker,'media.get',jsonb_build_object('mediaId',attachment));
  data:=private.read_domain(worker,'agreements.get',jsonb_build_object('id',agreement));
  perform pg_temp.expect(data#>>'{task,restricted}'='true' and data->>'exactPlaces' is null
    and data->'mediaIds'='[]' and data::text not like '%Farbanje hodnika%','terms remain, private listing material hidden');
  perform pg_temp.expect(private.read_messages(worker,'messages.list','{"query":"hodnika"}')='[]',
    'chat search does not reveal hidden title');
  perform pg_temp.expect(private.read_messages(worker,'messages.thread',jsonb_build_object('id',app))::text
    not like '%Farbanje hodnika%','chat header is neutral');
  perform pg_temp.appeal_measure(owner,notice);
  perform pg_temp.resolve_case(reviewer,notice,'RESOLVED');
  perform pg_temp.expect(private.media_visible(worker,attachment)
    and private.read_tasks(other,'tasks.search',jsonb_build_object('ids',array[job]))->>'total'='1','live rules restore listing');

  perform private.write_domain(worker,'agreements.submit',jsonb_build_object('id',agreement,'version',1,'confirm',true));
  perform private.write_domain(owner,'agreements.confirm',jsonb_build_object('id',agreement,'version',2,'confirm',true));
  perform private.write_domain(owner,'agreements.review',jsonb_build_object('id',agreement,'version',3,
    'confirm',true,'score',4,'detail','Vredan rad.'));
  perform private.write_domain(worker,'agreements.review',jsonb_build_object('id',agreement,'version',3,
    'confirm',true,'score',5,'detail','Dobar dogovor.'));
  ticket:=pg_temp.report(worker,jsonb_build_object('reviewId',agreement,'authorId',owner));
  perform pg_temp.resolve_case(issuer,ticket);
  perform pg_temp.expect(private.person(worker)->>'reviews'='0' and private.person(owner)->>'reviews'='1',
    'only the reported review is removed from rating');
  data:=private.read_domain(other,'agreements.reviews',jsonb_build_object('id',worker));
  perform pg_temp.expect(data->'items'='[]','review list does not expose hidden content');
end $$;

-- A contact restriction stops sharing and new offers between exactly this
-- pair. The lifecycle of each existing agreement remains independent.
do $$
declare
  owner uuid:=pg_temp.person('Mira');
  worker uuid:=pg_temp.person('Goran','RS',true);
  remaining uuid:=pg_temp.person('Uros','RS',true);
  issuer uuid:=pg_temp.agent('Podrska E');
  reviewer uuid:=pg_temp.agent('Podrska F');
  job uuid:=pg_temp.task(owner,2);
  other uuid:=pg_temp.task(owner,1);
  free_job uuid:=pg_temp.task(owner,1);
  app uuid:=pg_temp.apply_for(worker,job);
  agreement uuid:=pg_temp.pick(owner,app);
  partner uuid:=pg_temp.pick(owner,pg_temp.apply_for(remaining,job));
  second uuid:=pg_temp.pick(owner,pg_temp.apply_for(worker,other));
  ref jsonb:=jsonb_build_object('id',agreement,'confirm',true);
  ticket uuid; notice uuid; page jsonb;
begin
  perform private.write_messages(owner,'messages.send',jsonb_build_object('id',job,'text','Dobro dosli.'));
  perform private.write_messages(owner,'messages.send',jsonb_build_object('id',app,'text','Vidimo se.'));
  ticket:=pg_temp.report(worker,jsonb_build_object('agreementId',agreement),'SAFETY');
  notice:=pg_temp.resolve_case(issuer,ticket);
  perform pg_temp.expect(private.contact_restricted(owner,worker) and private.contact_restricted(worker,owner)
    and not private.is_blocked(owner,worker) and not private.contact_restricted(owner,remaining),
    'restriction is symmetric, additive and pair-specific');
  perform pg_temp.no_access(worker,'messages.thread',jsonb_build_object('id',job));
  perform pg_temp.no_access(worker,'messages.thread',jsonb_build_object('id',app));
  perform pg_temp.no_access(owner,'messages.thread',jsonb_build_object('id',app));
  perform pg_temp.no_access(worker,'tasks.get',jsonb_build_object('id',free_job));
  perform pg_temp.no_access(worker,'work.person',jsonb_build_object('userId',owner));
  perform pg_temp.expect(private.read_tasks(worker,'tasks.search',jsonb_build_object('ids',array[free_job]))->>'total'='0',
    'contact restriction covers discovery');
  begin
    perform private.write_messages(owner,'messages.send',jsonb_build_object('id',app,'text','Novi kontakt.'));
    raise exception 'continued contact despite order';
  exception when raise_exception then if sqlerrm<>'CHAT_CLOSED' then raise; end if; end;
  page:=private.read_domain(worker,'agreements.get',ref);
  perform pg_temp.expect(page->>'restricted'='true' and page->>'person' is null and page->>'exactPlaces' is null
    and page->>'description' is null and page#>>'{task,owner,name}' is null and page->>'canMessage'='false',
    'no profile or location via agreement');
  page:=private.read_domain(remaining,'agreements.get',jsonb_build_object('id',partner));
  perform pg_temp.expect(page->>'restricted'='false' and page->>'exactPlaces' is not null,'independent agreement is unaffected');
  perform private.write_domain(worker,'agreements.submit',ref||'{"version":1}');
  perform private.write_domain(owner,'agreements.object',ref||'{"version":2,"detail":"Private objection."}');
  page:=private.read_domain(worker,'agreements.get',ref);
  perform pg_temp.expect(page->>'state'='PROBLEM' and page::text not like '%Private objection.%','objection protected');
  perform private.write_domain(worker,'agreements.submit',ref||'{"version":3}');
  perform private.write_domain(owner,'agreements.confirm',ref||'{"version":4}');
  perform private.write_domain(worker,'agreements.cancel',jsonb_build_object('id',second,'version',1,
    'confirm',true,'detail','Private cancellation.'));
  perform pg_temp.expect((select state='DONE' from private.agreements where id=agreement)
    and (select state='CANCELLED' from private.agreements where id=second),'completion and cancellation remain possible');
  insert into private.blocks(by_user,blocked_user) values(worker,owner);
  perform pg_temp.appeal_measure(owner,notice);
  perform pg_temp.resolve_case(reviewer,notice,'RESOLVED');
  perform pg_temp.expect(private.contact_restricted(owner,worker),'independent user block survives appeal');
  delete from private.blocks where by_user=worker and blocked_user=owner;
  page:=private.read_domain(worker,'agreements.get',ref);
  perform pg_temp.expect(not private.contact_restricted(owner,worker)
    and page::text not like '%Private objection.%','removing a block never declassifies restricted details');
end $$;
