-- Isolated local check. The fake presence/target logic exists only inside
-- this rolled-back transaction and never authorizes a real public request.
begin;
create or replace function private.alert_push_relevant(e private.alert_events) returns boolean
language sql stable set search_path = '' as $$ select true $$;
create or replace function private.alert_target_allowed(recipient uuid,kind text,data jsonb) returns boolean
language sql stable set search_path = '' as $$
  select current_setting('test.alert_target',true)='open'
$$;
create or replace function private.alert_thread_open(recipient uuid,thread_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select current_setting('test.alert_visible',true)='open'
$$;
do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid();
  s uuid := gen_random_uuid(); other uuid := gen_random_uuid();
  msg jsonb := jsonb_build_object('threadId',gen_random_uuid(),'messageId',gen_random_uuid(),'actorId',b);
  k1 jsonb := jsonb_build_object('installationKey',repeat('a',64),'token','ExpoPushToken[synthetic_aaaaaaaa]');
  k2 jsonb := jsonb_build_object('installationKey',repeat('b',64),'token','ExpoPushToken[synthetic_bbbbbbbb]');
  ev uuid; old_id uuid; picked uuid; result jsonb; attempt jsonb; denied boolean;
begin
  if has_function_privilege('authenticated','public.uskoci_push_service(text,jsonb)','execute')
    or has_function_privilege('anon','public.uskoci_push_service(text,jsonb)','execute')
    or has_function_privilege('authenticated','gateway.push_service(text,jsonb)','execute')
    or not has_function_privilege('service_role','gateway.push_service(text,jsonb)','execute')
    or has_table_privilege('authenticated','private.push_devices','select')
    then raise exception 'Unexpected transport grants'; end if;
  if exists (select from private.push_queue where state in ('READY','RECEIPT','SENDING','CHECKING')) then
    raise exception 'Use a local test database without pending push jobs';
  end if;
  perform set_config('test.alert_target','open',true);
  perform set_config('test.alert_visible','closed',true);
  update private.markets set state='TRIAL',terms_version='alerts',privacy_version='alerts' where id='RS';
  insert into auth.users(id,email_confirmed_at) values (a,now()),(b,now());
  insert into auth.sessions(id,user_id) values (s,a),(other,b);
  insert into private.accounts(id,display_name,market,language) values
    (a,'Alerts Uno','RS','sr-Latn'),(b,'Alerts Due','RS','hr');
  insert into private.acceptances(user_id,market,language,terms_version,privacy_version,confirmed_adult)
    values(a,'RS','sr-Latn','alerts','alerts',true),(b,'RS','hr','alerts','alerts',true);
  insert into private.preferences(user_id,tasks) values(a,false),(b,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',a,'session_id',s,'role','authenticated')::text,true);
  if private.uid()<>a then raise exception 'Auth fixture unavailable'; end if;
  old_id:=private.notify(a,'MESSAGE',msg,'before-enrollment');
  if old_id is null or (select reason from private.push_queue where event_id=old_id)<>'NO_DEVICE'
    then raise exception 'Inbox should work without a device'; end if;
  perform private.write_alerts(a,'alerts.register',k1);
  perform private.write_alerts(a,'alerts.register',k2);
  if private.notify(a,'MESSAGE',msg,'before-enrollment')<>old_id or private.next_push(false) is not null
    then raise exception 'Retroactive or duplicate push'; end if;
  denied:=false;
  begin perform private.notify(a,'MESSAGE',msg||'{"body":"unsafe"}'::jsonb,'leak');
  exception when sqlstate 'P0001' then denied:=sqlerrm='INVALID_ALERT'; end;
  if not denied then raise exception 'Free text accepted'; end if;
  denied:=false;
  begin perform private.read_alerts(b,'alerts.open',jsonb_build_object('id',old_id));
  exception when sqlstate 'P0001' then denied:=sqlerrm='UNAVAILABLE'; end;
  if not denied then raise exception 'Cross-account route'; end if;
  if (private.read_alerts(b,'alerts.list','{}')->>'unread')::int<>0 then raise exception 'Cross-account inbox'; end if;

  ev:=private.notify(a,'TASK_MATCH',jsonb_build_object('taskId',gen_random_uuid()),'no-task-permission');
  if (select reason from private.push_queue where event_id=ev) is distinct from 'PREFERENCE' then raise exception 'Preference ignored'; end if;
  update private.preferences set quiet_from=(now() at time zone 'Europe/Belgrade')::time-interval '1 hour',
    quiet_until=(now() at time zone 'Europe/Belgrade')::time+interval '1 hour' where user_id=a;
  ev:=private.notify(a,'ACCOUNT','{}','quiet');
  if (select reason from private.push_queue where event_id=ev) is distinct from 'QUIET' then raise exception 'Quiet hours ignored'; end if;
  perform private.write_alerts(a,'alerts.read',jsonb_build_object('id',ev));
  update private.preferences set quiet_from=null,quiet_until=null where user_id=a;
  result:=private.next_push(false);
  if result is not null or
     (select reason from private.push_queue where event_id=ev) is distinct from 'ALREADY_READ'
    then raise exception 'Read event returned after quiet hours'; end if;
  perform set_config('test.alert_visible','open',true);
  ev:=private.notify(a,'MESSAGE',msg,'visible');
  if (select reason from private.push_queue where event_id=ev)<>'VISIBLE' then raise exception 'Visible thread rang'; end if;
  perform set_config('test.alert_visible','closed',true);
  ev:=private.notify(a,'MESSAGE',msg,'opened-during-grace');
  update private.push_queue set due_at=now()-interval '1 second' where event_id=ev;
  perform set_config('test.alert_visible','open',true);
  result:=private.next_push(false);
  if result->>'skipped' is distinct from 'true' or
     (select reason from private.push_queue where event_id=ev)<>'VISIBLE' then raise exception 'Late presence ignored'; end if;
  perform set_config('test.alert_visible','closed',true);

  ev:=private.notify(a,'MESSAGE',msg,'blocked-late');
  insert into private.blocks(by_user,blocked_user) values(b,a);
  if private.notify(a,'MESSAGE',msg,'blocked-new') is not null then raise exception 'Blocked event inserted'; end if;
  update private.push_queue set due_at=now()-interval '1 second' where event_id=ev;
  if private.next_push(false)->>'skipped' is distinct from 'true' then raise exception 'Late block ignored'; end if;
  delete from private.blocks where by_user=b and blocked_user=a;
  ev:=private.notify(a,'REMINDER',jsonb_build_object('expiresAt',to_jsonb(now()+interval '1 minute')),'expiring');
  update private.alert_events set expires_at=now()-interval '1 second' where id=ev;
  if private.next_push(false)->>'skipped' is distinct from 'true' then raise exception 'Expired reminder'; end if;
  ev:=private.notify(a,'AGREEMENT',jsonb_build_object('agreementId',gen_random_uuid()),'cancelled');
  perform set_config('test.alert_target','closed',true);
  if private.next_push(false)->>'skipped' is distinct from 'true' then raise exception 'Cancelled event'; end if;
  perform set_config('test.alert_target','open',true);

  ev:=private.notify(a,'ACCOUNT','{}','normal');
  picked:=private.notify(a,'SELECTION',jsonb_build_object('agreementId',gen_random_uuid()),'urgent');
  attempt:=private.next_push(false);
  if attempt->>'eventId' is distinct from picked::text or attempt->>'token' is distinct from k2->>'token'
    or attempt?'data' or attempt?'recipientId' then raise exception 'Priority, single device or payload'; end if;
  perform private.write_alerts(a,'alerts.readAll',jsonb_build_object('id',ev));
  if private.next_push(false)->>'skipped' is distinct from 'true' then raise exception 'Read item rang'; end if;
  if private.next_push(false) is not null then raise exception 'Two leases for one event'; end if;
  if (private.read_alerts(a,'alerts.list','{"limit":2}')->>'unread')::int<>1
    then raise exception 'Snapshot marked a later event'; end if;
  result:=attempt||jsonb_build_object('result','TICKET','ticket','synthetic-ticket-01');
  if private.finish_push(result)->>'recorded' is distinct from 'true' then raise exception 'No ticket'; end if;
  if private.finish_push(result)->>'recorded' is distinct from 'false' then raise exception 'Duplicate ticket accepted'; end if;
  if private.next_push(true) is not null then raise exception 'Receipt checked without delay'; end if;
  update private.push_queue set due_at=now()-interval '1 second' where event_id=picked;
  attempt:=private.next_push(true);
  if attempt?'token' or attempt->>'ticket' is distinct from 'synthetic-ticket-01' then raise exception 'Receipt identity'; end if;
  perform private.finish_push(attempt||'{"result":"PENDING"}'::jsonb);
  if private.next_push(false) is not null then raise exception 'Missing receipt resent'; end if;
  update private.push_queue set due_at=now()-interval '1 second' where event_id=picked;
  perform private.finish_push(private.next_push(true)||'{"result":"PROVIDER_ACCEPTED"}'::jsonb);
  if (select state from private.push_queue where event_id=picked)<>'PROVIDER_ACCEPTED'
    then raise exception 'Receipt not recorded'; end if;

  ev:=private.notify(a,'ACCOUNT','{}','retry');
  perform private.finish_push(private.next_push(false)||'{"result":"RATE_LIMIT"}'::jsonb);
  if private.next_push(false) is not null then raise exception 'Retry without backoff'; end if;
  update private.push_queue set due_at=now()-interval '1 second' where event_id=ev;
  perform private.finish_push(private.next_push(false)||'{"result":"UNCERTAIN"}'::jsonb);
  if (select count(*) from private.push_attempts where event_id=ev)<>2 or private.next_push(false) is not null
     then raise exception 'Ambiguous transport was resent'; end if;
  ev:=private.notify(a,'ACCOUNT','{}','timeout');
  perform private.next_push(false);
  update private.push_queue set lease_until=now()-interval '1 second' where event_id=ev;
  result:=private.next_push(false);
  if result is not null or (select state from private.push_queue where event_id=ev)<>'UNCERTAIN'
     then raise exception 'Worker loss caused a duplicate'; end if;

  ev:=private.notify(a,'ACCOUNT','{}','old-generation');
  attempt:=private.next_push(false);
  perform private.write_alerts(a,'alerts.register',k2||'{"token":"ExpoPushToken[synthetic_replacement]"}'::jsonb);
  perform private.finish_push(attempt||'{"result":"DEVICE_GONE"}'::jsonb);
  if not exists(select from private.push_devices where owner_id=a and token='ExpoPushToken[synthetic_replacement]')
    then raise exception 'Stale receipt revoked a new token'; end if;
  ev:=private.notify(a,'ACCOUNT','{}','account-switch');
  perform set_config('request.jwt.claims',jsonb_build_object('sub',b,'session_id',other,'role','authenticated')::text,true);
  perform private.write_alerts(b,'alerts.register',k2||'{"token":"ExpoPushToken[synthetic_replacement]"}'::jsonb);
  if private.next_push(false)->>'skipped' is distinct from 'true' then raise exception 'Account switch ignored'; end if;
  ev:=private.notify(b,'ACCOUNT','{}','signout');
  delete from auth.sessions where id=other;
  if private.next_push(false)->>'skipped' is distinct from 'true' or exists(
    select from private.push_devices where session_id=other) then raise exception 'Revoked session received push'; end if;
end $$;
rollback;
