-- Rollback-only fixture 00_fixture.sql. Synthetic discussion and local alerts, no devices or model.
do $test$
declare
  host uuid:=pg_temp.person('Mina');
  asker uuid:=pg_temp.person('Vanja');
  reader uuid:=pg_temp.person('Luka');
  other uuid:=pg_temp.person('Petar');
  job uuid:=pg_temp.task(host);
  another uuid:=pg_temp.task(host);
  qid uuid:=gen_random_uuid();
  body jsonb:=jsonb_build_object('taskId',job);
  target jsonb:=body||jsonb_build_object('questionId',qid);
  first_page jsonb; second_page jsonb; third_page jsonb; row52 jsonb;
  opened jsonb; event_id_ask uuid; event_id_reply uuid;
  ticket uuid:=gen_random_uuid(); event uuid:=gen_random_uuid(); decision uuid:=gen_random_uuid();
begin
  -- Direct fixture rows, as in 22_questions. The alert refers to item 52 out of 53.
  insert into private.task_questions(id,job_id,job_version,terms_key,author_id,question,created_at)
    select case when n=52 then qid else gen_random_uuid() end,j.id,j.version,private.question_terms(j),
      case when n=52 then asker else other end,'Pitanje broj '||n,
      now()-make_interval(mins=>n)-interval '123 microseconds'
    from private.jobs j cross join generate_series(1,53) n where j.id=job;
  insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at)
    select j.id,j.version,private.question_terms(j),other,'Pitanje na drugom zadatku',now()
    from private.jobs j where j.id=another;

  first_page:=private.read_domain(host,'questions.list',body);
  second_page:=private.read_domain(host,'questions.list',body||jsonb_build_object('before',first_page#>>'{24,at}'));
  third_page:=private.read_domain(host,'questions.list',body||jsonb_build_object('before',second_page#>>'{24,at}'));
  perform pg_temp.expect(first_page=private.read_domain(host,'tasks.get',jsonb_build_object('id',job))->'questions'
    and jsonb_array_length(first_page)=25 and jsonb_array_length(second_page)=25 and jsonb_array_length(third_page)=3
    and first_page#>>'{0,text}'='Pitanje broj 1' and second_page#>>'{0,text}'='Pitanje broj 26'
    and third_page#>>'{1,id}'=qid::text and third_page#>>'{2,text}'='Pitanje broj 53',
    'ordinary list and task detail still use the original time cursor and page size');

  event_id_ask:=private.notify(host,'QUESTION',target||jsonb_build_object('actorId',asker),'question:'||qid::text);
  opened:=private.read_domain(host,'alerts.open',jsonb_build_object('id',event_id_ask));
  perform pg_temp.expect(opened->>'kind'='QUESTION' and opened->'data'=target,
    'opening the local question alert gives only the task and question references');
  row52:=private.read_domain(host,'questions.list',opened->'data');
  perform pg_temp.expect(row52=jsonb_build_array(third_page->1)
    and row52#>'{0,author}'='{"name":"Pitanje","avatarId":null}'::jsonb
    and row52 @> '[{"mine":false,"canAnswer":true,"text":"Pitanje broj 52","answer":null,"answeredAt":null}]'
    and position(asker::text in row52::text)=0 and position('Vanja' in row52::text)=0,
    'one read by alert references returns only the exact anonymous row, even on page three');
  perform pg_temp.expect(private.read_domain(asker,'questions.list',target)
      =jsonb_build_array((row52->0)||'{"mine":true,"canAnswer":false}'::jsonb)
    and private.read_domain(reader,'questions.list',target)
      =jsonb_build_array((row52->0)||'{"canAnswer":false}'::jsonb),
    'the asker and another viewer keep their ordinary controls');
  perform pg_temp.expect(private.read_domain(host,'questions.list',body||jsonb_build_object('questionId',first_page#>>'{0,id}'))
      =jsonb_build_array(first_page->0)
    and private.read_domain(host,'questions.list',target||jsonb_build_object('before',second_page#>>'{24,at}'))=row52
    and private.read_domain(host,'questions.list',target||jsonb_build_object('before',row52#>>'{0,at}'))='[]',
    'the same lookup works on page one and observes the existing exclusive cursor');
  perform pg_temp.expect(private.read_domain(host,'questions.list',target||jsonb_build_object('taskId',another))='[]'
    and private.read_domain(host,'questions.list',body||jsonb_build_object('questionId',gen_random_uuid()))='[]',
    'a different task or unknown question never substitutes a nearby row');
  begin
    perform private.read_domain(host,'questions.list',body||'{"questionId":null}');
    raise exception 'A null question id must not return the first page';
  exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;

  update private.task_questions set answer='Odgovor na pitanje',answered_at=now(),answered_version=job_version where id=qid;
  event_id_reply:=private.notify(asker,'QUESTION',target||jsonb_build_object('actorId',host),'answer:'||qid::text);
  opened:=private.read_domain(asker,'alerts.open',jsonb_build_object('id',event_id_reply));
  row52:=private.read_domain(asker,'questions.list',opened->'data');
  perform pg_temp.expect(opened->'data'=target and jsonb_array_length(row52)=1 and row52#>>'{0,id}'=qid::text
    and row52 @> '[{"mine":true,"canAnswer":false,"answer":"Odgovor na pitanje"}]'
    and row52#>>'{0,answeredAt}' is not null
    and private.read_domain(host,'questions.list',target)=jsonb_build_array((row52->0)||'{"mine":false}'::jsonb),
    'the answer alert resolves the same thread and the owner cannot answer twice');

  insert into private.blocks(by_user,blocked_user) values(reader,asker);
  perform pg_temp.expect(private.read_domain(reader,'questions.list',target)='[]'
    and private.read_domain(asker,'questions.list',target)=row52,
    'an existing block removes only the affected view');
  update private.task_questions set hidden=true where id=qid;
  perform pg_temp.expect(private.read_domain(host,'questions.list',target)='[]'
    and private.read_domain(asker,'questions.list',target)='[]',
    'the question was hidden after the alert opened');
  update private.task_questions set hidden=false where id=qid;

  -- As in 190_agreement_cards, an existing synthetic privacy decision. Only the answer is hidden.
  insert into private.support_cases(id,owner_id,topic,target_kind,target_id,author_id,status)
    values(ticket,asker,'PRIVACY','ANSWER',qid,host,'DECIDED');
  insert into private.support_events(id,case_id,version,actor_id,role,kind)
    values(event,ticket,1,reader,'AGENT','DECIDE');
  insert into private.support_decisions(id,case_id,event_id,operator_id,outcome,reason,explanation)
    values(decision,ticket,event,reader,'ACCEPTED','PRIVACY','Sakriven probni odgovor');
  insert into private.support_measures(source_decision_id,subject_id,target_kind,target_id,basis)
    values(decision,host,'ANSWER',qid,'PRIVACY');
  perform pg_temp.expect(private.read_domain(asker,'questions.list',target)
      =jsonb_build_array((row52->0)||'{"answer":null,"answeredAt":null}'::jsonb)
    and private.read_domain(host,'questions.list',target) @> '[{"canAnswer":false,"answer":null,"answeredAt":null}]',
    'a hidden answer cannot be read or replaced while the visible question survives');

  update private.jobs set price_minor=170000,version=version+1 where id=job;
  perform pg_temp.expect(private.read_domain(host,'questions.list',target)='[]'
    and private.read_domain(asker,'questions.list',target)='[]',
    'an older question never carries into changed task terms');
  update private.jobs set state='CLOSED',version=version+1 where id=job;
  begin
    perform private.read_domain(asker,'questions.list',target);
    raise exception 'An unavailable task was read';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
end
$test$;
