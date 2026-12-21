-- Test-only local sessions. No external delivery. Wrapped with 00_fixture and rollback.
create function pg_temp.assignment_login(who uuid,sid uuid) returns void language sql as $$
  select set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',who,
    'session_id',sid,'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true)
$$;
grant execute on function pg_temp.assignment_login(uuid,uuid),pg_temp.expect(boolean,text) to authenticated;

do $$
declare
  first_user uuid:=pg_temp.person('Prvi');
  second_user uuid:=pg_temp.person('Drugi');
  phone uuid:=gen_random_uuid(); second_phone uuid:=gen_random_uuid();
  ka jsonb:=jsonb_build_object('installationKey',repeat('a',64));
  kb jsonb:=jsonb_build_object('installationKey',repeat('b',64));
  ta jsonb:='{"token":"ExpoPushToken[synthetic_first_route]"}';
  tb jsonb:='{"token":"ExpoPushToken[synthetic_other_route]"}';
  newer jsonb:='{"token":"ExpoPushToken[synthetic_fresh_route]"}';
  failed jsonb:='{"enabled":false,"error":"DEVICE_UNAVAILABLE"}';
  dormant jsonb:='{"enabled":false,"preview":"SUMMARY"}';
  receipt_id uuid:=gen_random_uuid();
  first_row private.push_devices; saved private.push_devices; first_event uuid; other_event uuid;
  late jsonb; ignored uuid; after_change uuid; previous uuid;
begin
  if exists(select from private.push_queue where state in ('READY','SENDING','RECEIPT','CHECKING')
    or quiet_since is not null) then raise exception 'Local empty queue required'; end if;
  perform pg_temp.expect(not has_table_privilege('authenticated','private.push_devices','select')
    and not has_function_privilege('authenticated','private.write_event(uuid,text,jsonb)','execute')
    and not has_function_privilege('anon','private.read_alerts(uuid,text,jsonb)','execute'),'no direct access');
  insert into auth.users(id,email_confirmed_at) values(first_user,now()),(second_user,now());
  insert into auth.sessions(id,user_id) values(phone,first_user),(second_phone,second_user);
  perform pg_temp.assignment_login(first_user,phone);
  set local role authenticated;
  perform pg_temp.expect(public.uskoci_commit('alerts.register',ka||ta,gen_random_uuid())=
    jsonb_build_object('id',first_user,'enabled',true),'minimal response on successful registration');
  perform public.uskoci_commit('alerts.preview',ka||'{"preview":"PLACE"}',gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('alerts.device',ka)='{"enabled":true,"preview":"PLACE"}'
    and public.uskoci_read('alerts.device',kb)=dormant
    and public.uskoci_read('alerts.device')=public.uskoci_read('alerts.device',ka),
    'specific installation only, legacy lookup remains valid');
  begin
    perform public.uskoci_read('alerts.device','{"installationKey":null}');
    raise exception 'missing key downgraded';
  exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  reset role;
  select * into strict first_row from private.push_devices where owner_id=first_user;
  previous:=private.notify(first_user,'ACCOUNT','{}','assignment:already-sent');
  late:=private.next_push(false);
  perform pg_temp.expect(late->>'eventId'=previous::text,'first lease belongs to previous generation');
  first_event:=private.notify(first_user,'ACCOUNT','{}','assignment:first');
  perform pg_temp.assignment_login(second_user,second_phone);
  set local role authenticated;
  perform public.uskoci_commit('alerts.register',kb||tb,gen_random_uuid());
  reset role;
  other_event:=private.notify(second_user,'ACCOUNT','{}','assignment:other');
  set local role authenticated;
  perform pg_temp.expect(public.uskoci_commit('alerts.register',kb||ta,receipt_id)=failed,
    'no ownership claim, no route or user metadata');
  perform pg_temp.expect(public.uskoci_read('alerts.device',kb)=dormant and
    public.uskoci_read('alerts.device',ka)=dormant,'no previous destination presented as active');
  perform public.uskoci_commit('alerts.unregister',ka,gen_random_uuid());
  reset role;
  select * into strict saved from private.push_devices where id=first_row.id;
  perform pg_temp.expect(saved.assignment_blocked and saved.owner_id=first_user and saved.session_id=phone
    and saved.generation<>first_row.generation and saved.preview='SUMMARY' and saved.token=first_row.token
    and not private.push_session_active(saved) and
    (select count(*)=2 and bool_and(assignment_blocked) from private.push_devices where owner_id in (first_user,second_user)),
    'both old routes invalidated, token remains unique, foreign unregister does not release it');
  perform pg_temp.expect(private.next_push(false)='{"skipped":true}','first old row skipped');
  perform pg_temp.expect(private.next_push(false)='{"skipped":true}','second old row skipped');
  perform pg_temp.expect((select count(*)=2 and bool_and(reason='DEVICE_CHANGED' and attempts=0)
    from private.push_queue where event_id in (first_event,other_event)),'no stale work leased');
  ignored:=private.notify(first_user,'ACCOUNT','{}','assignment:after');
  perform pg_temp.expect((select reason='NO_DEVICE' from private.push_queue where event_id=ignored),
    'new events stay only in inbox');
  set local role authenticated;
  perform pg_temp.expect(public.uskoci_commit('alerts.register',kb||ta,receipt_id)=failed
    and public.uskoci_commit('alerts.register',kb||ta,gen_random_uuid())=failed,'retry cannot grab token');
  perform pg_temp.assignment_login(first_user,phone);
  perform pg_temp.expect(public.uskoci_read('alerts.device',ka)=dormant
    and public.uskoci_commit('alerts.register',ka||ta,gen_random_uuid())=failed,
    'even the original session cannot silently reactivate a contested token');
  perform pg_temp.expect(public.uskoci_read('alerts.open',jsonb_build_object('id',previous))->>'present'='false',
    'a stale foreground push must not be displayed');
  begin
    perform public.uskoci_commit('alerts.preview',ka||'{"preview":"TASK"}',gen_random_uuid());
    raise exception 'preview activated';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform public.uskoci_commit('alerts.register',ka||newer,gen_random_uuid());
  reset role;
  perform private.finish_push(jsonb_build_object('eventId',previous,'lease',late->>'lease','result','DEVICE_GONE'));
  perform pg_temp.expect((select not d.assignment_blocked and private.push_session_active(d) and d.token=newer->>'token'
    and d.preview='SUMMARY' from private.push_devices d where d.id=first_row.id),
    'rotation works, old provider failure cannot revoke the recovered device');
  after_change:=private.notify(first_user,'ACCOUNT','{}','assignment:switch');
  perform pg_temp.assignment_login(second_user,second_phone);
  set local role authenticated;
  perform public.uskoci_commit('alerts.register',ka||newer,gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('alerts.device',ka)='{"enabled":true,"preview":"SUMMARY"}'
    and public.uskoci_read('alerts.device',kb)=dormant,'normal account switch remains possible with original key');
  perform pg_temp.assignment_login(first_user,phone);
  perform public.uskoci_commit('alerts.unregister',ka,gen_random_uuid());
  reset role;
  perform pg_temp.expect(private.next_push(false)='{"skipped":true}','normal switch invalidates pending route');
  perform pg_temp.expect((select owner_id=second_user and private.push_session_active(d)
    from private.push_devices d where d.id=first_row.id),'late previous owner cannot remove registration');
  delete from auth.sessions where id=second_phone;
  perform pg_temp.expect(not exists(select from private.push_devices where owner_id=second_user),
    'session revocation also removes blocked rows');
  perform pg_temp.expect(private.write_alerts(first_user,'alerts.register',kb||tb)->>'enabled'='true'
    and private.next_push(false) is null,'revoking the old session permits recovery, never replays old events');
end $$;
