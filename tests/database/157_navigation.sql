-- Run after 00_fixture.sql, with rollback. No push registrations or external identities.
create function pg_temp.nav_as(viewer uuid) returns void language plpgsql as $$
declare sid uuid;
begin
  select id into sid from auth.sessions where user_id=viewer limit 1;
  if not found then
    sid:=gen_random_uuid();
    insert into auth.users(id,email_confirmed_at) values(viewer,now());
    insert into auth.sessions(id,user_id) values(sid,viewer);
  end if;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',viewer,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;

-- Compare the authenticated navigation read with the legacy bell. Check the
-- exact wire shape so that adding private text or any profile here would fail.
create function pg_temp.nav(viewer uuid) returns jsonb language plpgsql as $$
declare bell jsonb; summary jsonb;
begin
  perform pg_temp.nav_as(viewer);
  set local role authenticated;
  bell:=public.uskoci_read('alerts.unread');
  summary:=public.uskoci_read('alerts.unread','{"navigation":true}');
  reset role;
  perform pg_temp.expect(jsonb_typeof(bell->'unread')='number' and bell=jsonb_build_object('unread',bell->'unread')
    and summary-array['threads','decisions']=bell and jsonb_typeof(summary->'threads')='array'
    and jsonb_typeof(summary->'decisions')='array','navigation is additive and keeps the bell count');
  perform pg_temp.expect(not exists(select from jsonb_array_elements(summary->'threads') x
    where x is distinct from jsonb_build_object('threadId',(x->>'threadId')::uuid,'taskId',(x->>'taskId')::uuid,
      'count',(x->>'count')::int) or (x->>'count')::int not between 1 and 100)
    and not exists(select from jsonb_array_elements(summary->'decisions') x
      where x is distinct from jsonb_build_object('agreementId',(x->>'agreementId')::uuid,'until',x->'until')),
    'navigation exposes only references, positive counts and deadlines');
  return summary;
end $$;

create function pg_temp.nav_action(viewer uuid,deal uuid,action text) returns void language sql as $$
  select private.write_domain(viewer,'agreements.'||action,jsonb_build_object(
    'id',deal,'version',(select version from private.agreements where id=deal),'confirm',true,
    'detail',case when action in ('object','cancel') then 'Promena plana' end))
$$;

grant execute on function pg_temp.expect(boolean,text) to authenticated;

do $messages$
declare
  host uuid:=pg_temp.person('Una');
  a uuid:=pg_temp.person('Iva','RS',true);
  b uuid:=pg_temp.person('Leo','RS',true);
  late uuid:=pg_temp.person('Lana','RS',true);
  task uuid:=pg_temp.task(host,3);
  pair_a uuid:=pg_temp.apply_for(a,task);
  pair_b uuid:=pg_temp.apply_for(b,task);
  pair_late uuid:=pg_temp.apply_for(late,task);
  departed uuid;
  initial jsonb; summary jsonb; top_id uuid; revision_before bigint;
  personal jsonb:=jsonb_build_object('threadId',pair_a,'taskId',task,'count',2);
  group_two jsonb:=jsonb_build_object('threadId',task,'taskId',task,'count',2);
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','private.navigation_activity(uuid)','execute')
    and not has_function_privilege('anon','private.navigation_activity(uuid)','execute'),
    'only the authorized read can select the viewer');
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',pair_a,'text','Prvo pitanje'));
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',pair_a,'text','Još jedno pitanje'));
  perform private.write_domain(a,'messages.send',jsonb_build_object('id',pair_a,'text','Odgovor'));
  perform pg_temp.expect(pg_temp.nav(a)->'threads'=jsonb_build_array(personal)
    and pg_temp.nav(b)->'threads'='[]','own reply does not imply seen and a different applicant cannot see it');
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',pair_b,'text','Termin'));
  perform private.write_domain(b,'messages.send',jsonb_build_object('id',pair_b,'text','Može'));
  perform pg_temp.pick(host,pair_a);
  perform pg_temp.pick(host,pair_b);
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',task,'text','Zajednička poruka'));
  perform private.write_domain(a,'messages.send',jsonb_build_object('id',task,'text','Prvi odgovor'));
  perform private.write_domain(b,'messages.send',jsonb_build_object('id',task,'text','Drugi odgovor'));
  summary:=pg_temp.nav(host);
  perform pg_temp.expect(jsonb_array_length(summary->'threads')=3 and summary->'threads' @> jsonb_build_array(
    personal||'{"count":1}',jsonb_build_object('threadId',pair_b,'taskId',task,'count',1),group_two),
    'two direct threads survive selection and one group is counted once');
  initial:=pg_temp.nav(a);
  perform pg_temp.expect(jsonb_array_length(initial->'threads')=2
    and initial->'threads' @> jsonb_build_array(personal,group_two),'only own and shared messages are counted');

  perform pg_temp.nav_as(a);
  set local role authenticated;
  top_id:=(public.uskoci_read('alerts.list')#>>'{items,0,id}')::uuid;
  perform public.uskoci_commit('alerts.readAll',jsonb_build_object('id',top_id),gen_random_uuid());
  reset role;
  summary:=pg_temp.nav(a);
  perform pg_temp.expect(summary->'unread'='0' and summary->'threads'=initial->'threads',
    'reading every notification leaves both unread conversations intact');
  select revision into strict revision_before from public.changes where user_id=a;
  set local role authenticated;
  perform public.uskoci_commit('messages.seen',jsonb_build_object('id',pair_a,'position',1),gen_random_uuid());
  reset role;
  perform pg_temp.expect((select revision=revision_before+1 and topic='messages' and ref=pair_a
    from public.changes where user_id=a) and pg_temp.nav(a)->'threads' @> jsonb_build_array(personal||'{"count":1}'),
    'partial read wakes the right account and leaves its later post');
  perform private.write_domain(a,'messages.seen',jsonb_build_object('id',pair_a,'position',3));
  perform pg_temp.expect(pg_temp.nav(a)->'threads'=jsonb_build_array(group_two),
    'seeing the private thread cannot clear the group');

  perform pg_temp.expect(pg_temp.nav(late)->'threads'='[]','pending worker cannot infer group activity');
  departed:=pg_temp.pick(host,pair_late);
  perform pg_temp.expect(pg_temp.nav(late)->'threads'='[]','new participant cannot infer earlier posts');
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',task,'text','Dopuna'));
  perform pg_temp.expect(pg_temp.nav(late)->'threads'=jsonb_build_array(group_two||'{"count":1}'),
    'new participant sees only the new message');
  perform pg_temp.nav_action(late,departed,'cancel');
  perform pg_temp.expect(pg_temp.nav(late)->'threads'='[]','leaving the group revokes the unread hint');

  perform private.write_domain(b,'account.block',jsonb_build_object('userId',a));
  perform pg_temp.expect(pg_temp.nav(b)->'threads' @> jsonb_build_array(group_two),
    'only the two owner posts survive the peer block in this group');
  update private.posts set hidden=true where thread_id=task and position=1;
  perform pg_temp.expect(pg_temp.nav(b)->'threads' @> jsonb_build_array(group_two||'{"count":1}'),
    'a hidden post is not counted');
  perform private.write_domain(host,'account.block',jsonb_build_object('userId',b));
  perform pg_temp.expect(pg_temp.nav(b)->'threads'='[]','owner block removes direct and group visibility');
end $messages$;

do $decisions$
declare
  host uuid:=pg_temp.person('Luka');
  a uuid:=pg_temp.person('Mila','RS',true);
  b uuid:=pg_temp.person('Bora','RS',true);
  task uuid:=pg_temp.task(host,2);
  first_deal uuid:=pg_temp.pick(host,pg_temp.apply_for(a,task));
  second_deal uuid:=pg_temp.pick(host,pg_temp.apply_for(b,task));
  first_due jsonb; cancel_due jsonb;
begin
  perform pg_temp.expect(pg_temp.nav(host)->'decisions'='[]','active agreements are not decisions');
  perform pg_temp.nav_action(a,first_deal,'submit');
  perform pg_temp.nav_action(host,second_deal,'propose');
  select jsonb_build_object('agreementId',id,'until',null) into first_due from private.agreements where id=first_deal;
  select jsonb_build_object('agreementId',id,'until',cancel_until) into cancel_due from private.agreements where id=second_deal;
  perform pg_temp.expect(pg_temp.nav(host)->'decisions'=jsonb_build_array(first_due)
    and pg_temp.nav(a)->'decisions'='[]' and pg_temp.nav(b)->'decisions'=jsonb_build_array(cancel_due),
    'completion is for the owner and proposed cancellation only for the opposite worker');

  update private.agreements set cancel_at=now()-interval '49 hours',cancel_until=now()-interval '1 hour' where id=second_deal;
  perform pg_temp.expect(pg_temp.nav(b)->'decisions'='[]','expired proposal disappears before the maintenance pass');
  perform private.transition_agreement(null,'tick',jsonb_build_object('id',second_deal));
  perform pg_temp.nav_action(b,second_deal,'propose');
  select jsonb_build_object('agreementId',id,'until',cancel_until) into cancel_due from private.agreements where id=second_deal;
  perform pg_temp.expect(pg_temp.nav(host)->'decisions' @> jsonb_build_array(first_due,cancel_due)
    and pg_temp.nav(b)->'decisions'='[]','a worker proposal reverses the recipient');
  perform pg_temp.nav_action(host,second_deal,'decline');
  perform pg_temp.nav_action(host,first_deal,'object');
  perform pg_temp.expect(pg_temp.nav(host)->'decisions'='[]','both resolved prompts disappear');
  perform pg_temp.nav_action(a,first_deal,'submit');
  perform pg_temp.expect(pg_temp.nav(host)->'decisions'=jsonb_build_array(
      jsonb_build_object('agreementId',first_deal,'until',null)),
    'a resubmission after an objection is a real decision without a clock');
  perform pg_temp.nav_action(host,first_deal,'confirm');
  perform pg_temp.nav_action(b,second_deal,'submit');
  update private.agreements set submitted_at=now()-interval '49 hours',due_at=now()-interval '1 hour' where id=second_deal;
  perform pg_temp.expect(pg_temp.nav(host)->'decisions'=jsonb_build_array(
      jsonb_build_object('agreementId',second_deal,'until',null)),
    'the owner still has a choice while a maintenance pass is overdue');
  -- Demonstrate both outcomes from the same real pending state.
  begin
    perform pg_temp.nav_action(host,second_deal,'object');
    perform pg_temp.expect(pg_temp.nav(host)->'decisions'='[]','a real objection retires the badge');
    raise sqlstate 'P1981';
  exception when sqlstate 'P1981' then null;
  end;
  perform private.transition_agreement(null,'tick',jsonb_build_object('id',second_deal));
  perform pg_temp.expect(pg_temp.nav(host)->'decisions'='[]','automatic completion retires the badge');
end $decisions$;

-- A filtered first page must never stand in for a global count. Insert
-- buffered history directly to exercise the display cap without flooding send.
do $pages$
declare
  host uuid:=pg_temp.person('Jana');
  task uuid:=pg_temp.task(host);
  worker uuid; room uuid; summary jsonb;
begin
  for i in 1..26 loop
    worker:=pg_temp.person('Nevena','RS',true);
    room:=pg_temp.apply_for(worker,task);
    perform private.write_domain(host,'messages.send',jsonb_build_object('id',room,'text','Pitanje'));
    perform private.write_domain(worker,'messages.send',jsonb_build_object('id',room,'text','Odgovor'));
  end loop;
  insert into private.posts(thread_id,position,author_id,kind,text_body)
    select room,n,worker,'TEXT','Detalj' from generate_series(3,108) n;
  update private.threads set last_position=108,last_at=clock_timestamp() where id=room;
  summary:=pg_temp.nav(host);
  perform pg_temp.expect(jsonb_array_length(summary->'threads')=26
    and summary->'threads' @> jsonb_build_array(jsonb_build_object('threadId',room,'taskId',task,'count',100))
    and (select count(distinct x->>'threadId')=25 from jsonb_array_elements(summary->'threads') x where x->>'count'='1'),
    'include rooms beyond the first page and cap each conversation independently');
  set local role authenticated;
  perform pg_temp.expect(public.uskoci_read('alerts.unread','{"navigation":false}')=public.uskoci_read('alerts.unread')
    and public.uskoci_read('alerts.unread','{"navigation":"true"}')=public.uskoci_read('alerts.unread')
    and not public.uskoci_read('alerts.list','{"navigation":true}') ?| array['threads','decisions'],
    'only an explicit navigation boolean on alerts.unread opts in');
  reset role;
end $pages$;
