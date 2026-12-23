-- A generated event id or question id may be public. The author's account
-- and private alert metadata are not. Only synthetic registrations are used.
create function pg_temp.login_question_reader(member_id uuid) returns void language plpgsql as $$
declare sid uuid;
begin
  select id into strict sid from auth.sessions where user_id=member_id;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member_id,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;

create function pg_temp.question_projection(viewer uuid,host uuid,asker uuid,job uuid,qid uuid,answered boolean)
returns void language plpgsql as $$
declare feed jsonb; detail jsonb;
begin
  perform pg_temp.login_question_reader(viewer);
  set local role authenticated;
  feed:=public.uskoci_read('questions.list',jsonb_build_object('taskId',job));
  detail:=public.uskoci_read('tasks.get',jsonb_build_object('id',job));
  reset role;
  perform pg_temp.expect(jsonb_array_length(feed)=1 and feed=detail->'questions'
    and feed#>>'{0,id}'=qid::text and feed#>>'{0,text}'='Da li ima lifta?'
    and (feed#>>'{0,mine}')::boolean=(viewer=asker)
    and (feed#>>'{0,canAnswer}')::boolean=(viewer=host and not answered)
    and case when answered then feed#>>'{0,answer}'='Lift radi.' else feed#>>'{0,answer}' is null end,
    'both public entry points retain text and viewer-specific controls');
  perform pg_temp.expect(feed#>'{0,author}'='{"name":"Pitanje","avatarId":null}'::jsonb
    and position(asker::text in feed::text)=0 and position('Vanja' in feed::text)=0
    and position(asker::text in detail::text)=0 and position('Vanja' in detail::text)=0,
    'question projection contains no author identity');
end $$;

create function pg_temp.private_question_alert(recipient uuid,sender uuid,qid uuid)
returns void language plpgsql as $$
declare eid uuid; inbox jsonb; opened jsonb; delivery jsonb; visible jsonb;
begin
  select e.id into strict eid from private.alert_events e where e.recipient_id=recipient
    and e.kind='QUESTION' and e.data->>'questionId'=qid::text and e.data->>'actorId'=sender::text;
  update private.push_queue q set due_at=now()-interval '1 second' where q.event_id=eid;
  delivery:=private.next_push(false);
  perform pg_temp.login_question_reader(recipient);
  set local role authenticated;
  inbox:=public.uskoci_read('alerts.list','{}');
  opened:=public.uskoci_read('alerts.open',jsonb_build_object('id',eid));
  reset role;
  perform pg_temp.expect(delivery->>'eventId'=eid::text and delivery->>'preview'='PLACE'
    and inbox#>>'{items,0,id}'=eid::text
    and opened#>>'{data,questionId}'=qid::text,'both notification paths can open the right question');
  visible:=jsonb_build_array(delivery,inbox,opened);
  perform pg_temp.expect(position(sender::text in visible::text)=0 and visible::text not like '%actorId%'
    and visible::text not like '%Vanja%' and visible::text not like '%Mina%'
    and visible::text not like '%Da li ima lifta?%' and visible::text not like '%Lift radi.%',
    'no author identity or user text in push, inbox or open data');
  perform private.finish_push(delivery||'{"result":"UNCERTAIN"}');
end $$;

do $test$
declare
  host uuid:=pg_temp.person('Mina'); asker uuid:=pg_temp.person('Vanja'); reader uuid:=pg_temp.person('Luka');
  hs uuid:=gen_random_uuid(); qs uuid:=gen_random_uuid();
  job uuid:=pg_temp.task(host); qid uuid; who uuid; ticket jsonb; receipt jsonb; device_key text;
  ask jsonb:=jsonb_build_object('taskId',job,'version',1,'requestId',gen_random_uuid(),'text','Da li ima lifta?');
  reply jsonb;
  allowed jsonb:='{"result":{"decision":"ALLOW","reason":"OK","source":"LOCAL"}}';
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(host,now(),false),(asker,now(),false),(reader,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(hs,host,now()),(qs,asker,now()),(gen_random_uuid(),reader,now());
  foreach who in array array[host,asker] loop
    perform pg_temp.login_question_reader(who);
    device_key:=repeat(case when who=host then 'a' else 'b' end,64);
    perform private.write_alerts(who,'alerts.register',jsonb_build_object('installationKey',device_key,
      'token',case when who=host then 'ExpoPushToken[synthetic_question_a]' else 'ExpoPushToken[synthetic_question_b]' end));
    perform private.write_alerts(who,'alerts.preview',jsonb_build_object('installationKey',device_key,'preview','PLACE'));
  end loop;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform public.uskoci_question_step(asker,qs,'begin',ask);
  qid:=(public.uskoci_question_step(asker,qs,'finish',ask||allowed)->>'id')::uuid;
  foreach who in array array[host,reader,asker] loop
    perform pg_temp.question_projection(who,host,asker,job,qid,false);
  end loop;
  perform pg_temp.private_question_alert(host,asker,qid);

  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  reply:=jsonb_build_object('taskId',job,'version',1,'questionId',qid,'requestId',gen_random_uuid(),'text','Lift radi.');
  perform public.uskoci_question_step(host,hs,'begin',reply);
  perform public.uskoci_question_step(host,hs,'finish',reply||allowed);
  foreach who in array array[host,reader,asker] loop
    perform pg_temp.question_projection(who,host,asker,job,qid,true);
  end loop;
  perform pg_temp.private_question_alert(asker,host,qid);

  perform pg_temp.login_question_reader(reader);
  set local role authenticated;
  receipt:=public.uskoci_commit('support.create',jsonb_build_object(
    'topic','REPORT','questionId',qid,'text','Proverite ovo pitanje.'),gen_random_uuid());
  ticket:=public.uskoci_read('support.get',jsonb_build_object('caseId',receipt->>'id'));
  reset role;
  perform pg_temp.expect(ticket->>'targetKind'='QUESTION' and position(asker::text in ticket::text)=0
    and position('Vanja' in ticket::text)=0 and position(asker::text in receipt::text)=0
    and (select c.author_id=asker and c.target_id=qid from private.support_cases c where c.id=(receipt->>'id')::uuid),
    'support resolves the private author from question id alone');
  perform pg_temp.expect(not has_function_privilege('authenticated','private.support_question_author(uuid,uuid)','EXECUTE')
    and not has_table_privilege('authenticated','private.task_questions','SELECT'),'private attribution is not a client lookup');
  perform pg_temp.expect(exists(select from private.own_records(asker) where kind='QUESTION' and data->>'id'=qid::text)
    and exists(select from private.own_records(host) where kind='ANSWER' and data->>'questionId'=qid::text)
    and not exists(select from private.own_records(host) where kind='QUESTION' or position(asker::text in data::text)>0)
    and not exists(select from private.own_records(reader) where position(asker::text in data::text)>0),
    'account exports contain own submissions without private attribution to another person');
  insert into private.blocks(by_user,blocked_user) values(reader,asker);
  perform pg_temp.expect(private.read_questions(reader,'questions.list',jsonb_build_object('taskId',job))='[]',
    'an existing block still hides the question');
end
$test$;
