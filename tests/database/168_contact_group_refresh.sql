-- A block changes the other workers' view of the group without a post or
-- an agreement transition. All accounts and sessions are local fixtures.
do $group$
declare
  host uuid:=pg_temp.person('Autor');
  first_worker uuid:=pg_temp.person('Lena','RS',true);
  remaining uuid:=pg_temp.person('Marko','RS',true);
  waiting uuid:=pg_temp.person('Iva','RS',true);
  previous uuid:=pg_temp.person('Vuk','RS',true);
  task uuid:=pg_temp.task(host,4);
  room jsonb:=jsonb_build_object('id',task);
  first_deal uuid:=pg_temp.pick(host,pg_temp.apply_for(first_worker,task));
  second_deal uuid:=pg_temp.pick(host,pg_temp.apply_for(remaining,task));
  ended uuid:=pg_temp.pick(host,pg_temp.apply_for(previous,task));
  other_task uuid:=pg_temp.task(host,2);
  other_deal uuid;
  before_peer bigint; before_waiting bigint; before_previous bigint; alerts integer;
  staff uuid:=pg_temp.person('Provera');
  ticket uuid:=gen_random_uuid(); event_id uuid:=gen_random_uuid(); decision uuid:=gen_random_uuid();
  snapshot jsonb;
begin
  perform pg_temp.apply_for(waiting,task);
  perform private.write_domain(host,'messages.send',room||'{"text":"Termin"}');
  perform private.write_domain(previous,'agreements.cancel',jsonb_build_object(
    'id',ended,'version',1,'confirm',true,'detail','Promena plana'));
  perform pg_temp.pick(host,pg_temp.apply_for(first_worker,other_task));
  other_deal:=pg_temp.pick(host,pg_temp.apply_for(remaining,other_task));
  select revision into strict before_peer from public.changes where user_id=remaining;
  select revision into strict before_waiting from public.changes where user_id=waiting;
  select revision into strict before_previous from public.changes where user_id=previous;
  select count(*) into alerts from private.alert_events where recipient_id=remaining;
  perform pg_temp.expect(private.read_domain(remaining,'messages.thread',room)->'writable'='true'
    and private.read_domain(remaining,'agreements.get',jsonb_build_object('id',other_deal))->'hasGroup'='true',
    'both groups available before a block');

  perform private.write_domain(host,'account.block',jsonb_build_object('userId',first_worker));
  snapshot:=private.read_domain(remaining,'messages.thread',room);
  perform pg_temp.expect(snapshot->'writable'='false' and jsonb_array_length(snapshot->'members')=2
    and jsonb_array_length(snapshot->'posts')=1
    and private.read_domain(remaining,'agreements.get',jsonb_build_object('id',other_deal))->'hasGroup'='false',
    'the existing group becomes read-only and the empty one disappears');
  perform pg_temp.expect((select revision=before_peer+1 and topic='agreements' and ref is null
    from public.changes where user_id=remaining),'one anonymous refresh for both affected groups');
  begin
    perform private.write_domain(remaining,'messages.send',room||'{"text":"Kasnije"}');
    raise exception 'read-only group received a post';
  exception when raise_exception then if sqlerrm<>'CHAT_CLOSED' then raise; end if; end;
  begin
    perform private.read_domain(first_worker,'messages.thread',room);
    raise exception 'blocked participant could still read the group';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;

  perform private.write_domain(host,'account.block',jsonb_build_object('userId',first_worker));
  perform private.write_domain(first_worker,'account.block',jsonb_build_object('userId',host));
  perform private.write_domain(host,'account.unblock',jsonb_build_object('userId',first_worker));
  perform pg_temp.expect((select revision=before_peer+1 from public.changes where user_id=remaining)
    and private.read_domain(remaining,'messages.thread',room)->'writable'='false',
    'duplicate and reverse blocks keep the same effective membership');
  perform private.write_domain(first_worker,'account.unblock',jsonb_build_object('userId',host));
  perform pg_temp.expect((select revision=before_peer+2 and topic='agreements' and ref is null
    from public.changes where user_id=remaining)
    and private.read_domain(remaining,'messages.thread',room)->'writable'='true'
    and private.read_domain(remaining,'agreements.get',jsonb_build_object('id',other_deal))->'hasGroup'='true',
    'lifting the final restriction in either direction restores both groups');

  insert into private.support_cases(id,owner_id,topic,target_kind,target_id,author_id,status)
    values(ticket,staff,'PRIVACY','AGREEMENT',first_deal,first_worker,'DECIDED');
  insert into private.support_events(id,case_id,version,actor_id,role,kind)
    values(event_id,ticket,1,staff,'AGENT','DECIDE');
  insert into private.support_decisions(id,case_id,event_id,operator_id,outcome,reason,explanation)
    values(decision,ticket,event_id,staff,'ACCEPTED','PRIVACY','Provera kontakta');
  insert into private.support_measures(source_decision_id,subject_id,target_kind,target_id,basis,other_id)
    values(decision,first_worker,'AGREEMENT',first_deal,'PRIVACY',host);
  perform private.write_domain(host,'account.block',jsonb_build_object('userId',first_worker));
  perform private.write_domain(host,'account.unblock',jsonb_build_object('userId',first_worker));
  perform pg_temp.expect((select revision=before_peer+3 from public.changes where user_id=remaining)
    and private.read_domain(remaining,'messages.thread',room)->'writable'='false',
    'a separate agreement restriction still applies');
  update private.support_measures set lifted_at=clock_timestamp(),lifted_by=decision
    where source_decision_id=decision;
  perform pg_temp.expect((select revision=before_peer+4 and topic='agreements' and ref is null
    from public.changes where user_id=remaining)
    and private.read_domain(remaining,'messages.thread',room)->'writable'='true'
    and (select revision=before_waiting from public.changes where user_id=waiting)
    and (select revision=before_previous from public.changes where user_id=previous)
    and (select count(*)=alerts from private.alert_events where recipient_id=remaining)
    and (select version=1 and state='ACTIVE' from private.agreements where id=second_deal),
    'only active peers refresh, without alerts or changes to the agreement');
  perform pg_temp.expect(not exists(select from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r,'private.refresh_contact_groups()','execute')
       or has_function_privilege(r,'private.write_account(uuid,text,jsonb)','execute')
       or has_function_privilege(r,'private.seen(uuid,private.threads,integer)','execute')
       or has_function_privilege(r,'private.write_chat(uuid,text,jsonb)','execute')),
    'no client role can invoke any of the private writers directly');
end $group$;
