-- Use the ordinary 00_fixture transaction. No live traffic, credentials,
-- storage or scheduler. All model usage and delivery tickets are synthetic.
create function pg_temp.rs_login(who uuid,sid uuid) returns void language sql as $$
  select set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',who,
    'session_id',sid,'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true)
$$;

-- Retiring one receipt never permits a second post, question or voice reservation.
savepoint technical_replays;
do $case$
declare
  a uuid:=pg_temp.person('Autor');
  b uuid:=pg_temp.person('Izvršilac','RS',true);
  other uuid:=pg_temp.person('Drugi');
  job uuid:=pg_temp.task(a); app uuid:=pg_temp.apply_for(b,job);
  rejected_job uuid:=pg_temp.task(a); sid uuid:=gen_random_uuid();
  req uuid:=gen_random_uuid(); qreq uuid:=gen_random_uuid(); audio uuid:=gen_random_uuid();
  voice jsonb:=jsonb_build_object('requestId',audio,'model','synthetic-audio','seconds',10);
  qry jsonb:=jsonb_build_object('requestId',qreq,'taskId',rejected_job,'version',1,'text','Da li je potreban alat?');
  msg jsonb:=jsonb_build_object('id',app,'text','Proverimo uslove.');
  first_receipt jsonb; before_count int; post_count int;
  twice boolean:=false; acquire boolean:=false; reserve boolean:=false;
  aged timestamptz:=now()-interval '8000 hours';
begin
  perform pg_temp.pick(a,app);
  insert into auth.users(id,email_confirmed_at) values(b,now());
  insert into auth.sessions(id,user_id) values(sid,b);
  perform pg_temp.rs_login(b,sid);
  set local role authenticated;
  first_receipt:=public.uskoci_commit('messages.send',msg,req);
  reset role;
  perform pg_temp.expect(public.uskoci_commit('messages.send',msg,req)=first_receipt
    and (select count(*)=1 from private.posts where thread_id=app),'near replay');
  select count(*) into before_count from private.alert_events where recipient_id=a;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='synthetic-audio',max_turn_tokens=3500,
    user_day_tokens=6200,day_tokens=999999999 where singleton;
  set local role service_role;
  if public.uskoci_dictation_step(b,sid,'reserve',voice)->>'allowed' is distinct from 'true'
    then raise exception 'debit'; end if;
  perform public.uskoci_dictation_step(b,sid,'finish',voice||
    '{"usage":{"promptTokenCount":480,"candidatesTokenCount":28,"thoughtsTokenCount":0,"totalTokenCount":508}}');
  if public.uskoci_question_step(b,sid,'begin',qry)->>'state' is distinct from 'ACQUIRED'
    then raise exception 'acquired'; end if;
  perform public.uskoci_question_step(b,sid,'fail',qry);
  reset role;
  update private.question_attempts set started_at=aged where owner_id=b and request_id=qreq;
  update private.receipts set created_at=aged where user_id=b and request_id=req;
  update private.model_usage set started_at=aged where user_id=b and request_id=audio;
  update private.dictation_attempts set finished_at=aged where user_id=b and request_id=audio;

  perform private.prune_rs_technical();
  perform pg_temp.expect((select count(*)=3 from private.rs_spent join private.rs_spent_owner using(bucket)
      where owner_id=b),'3 stops');
  perform pg_temp.expect((select measured_calls=1 and measured_tokens=508 from private.rs_trace_totals),'rollup');
  perform pg_temp.expect(not exists(select from private.receipts where user_id=b and request_id=req)
    and not exists(select from private.model_usage where user_id=b and request_id=audio)
    and not exists(select from private.dictation_attempts where user_id=b and request_id=audio)
    and not exists(select from private.question_attempts where owner_id=b and request_id=qreq),'originals removed');
  set local role service_role;
  begin
    reserve:=public.uskoci_dictation_step(b,sid,'reserve',voice)->>'allowed'='true';
  exception when raise_exception then if sqlerrm<>'REQUEST_REUSED' then raise; end if; end;
  begin
    acquire:=public.uskoci_question_step(b,sid,'begin',qry)->>'state'='ACQUIRED';
  exception when raise_exception then if sqlerrm<>'REQUEST_REUSED' then raise; end if; end;
  reset role;
  perform pg_temp.rs_login(b,sid);
  set local role authenticated;
  begin
    perform public.uskoci_commit('messages.send',msg,req);
    twice:=true;
  exception when raise_exception then if sqlerrm<>'REQUEST_REUSED' then raise; end if; end;
  reset role;
  select count(*) into post_count from private.posts where thread_id=app;
  perform pg_temp.expect(not twice and not reserve and not acquire
    and post_count=1 and
    (select count(*)=before_count from private.alert_events where recipient_id=a),
    'real replay or exact rollback');
  perform pg_temp.expect((select last_position=1 from private.threads where id=app)
    and not exists(select from private.model_usage where user_id=b and request_id=audio)
    and not exists(select from private.question_attempts where owner_id=b and request_id=qreq),'no side effect');
  -- Drugi nalog, druga vrsta i novi stvarni zahtev ostaju nezavisni.
  insert into private.receipts(user_id,request_id,operation,fingerprint,result)
    values(other,req,'messages.send','\x','{}'),(b,qreq,'messages.send','\x','{}');
  perform pg_temp.expect(public.uskoci_commit('messages.send',msg,gen_random_uuid())->>'position'='2','new intent');
  perform pg_temp.expect((private.prune_rs_technical()->>'models')::int=0 and
    (select measured_tokens=508 from private.rs_trace_totals),'rollup stable');
end $case$;
rollback to savepoint technical_replays;
release savepoint technical_replays;

-- All links disappear at closure. The detached tail is retired in bounded chunks.
savepoint technical_closure;
do $case$
declare
  member uuid:=pg_temp.person('Zatvaranje'); another uuid:=pg_temp.person('Nezavisni');
  sid uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid();
  active_id uuid:=gen_random_uuid(); old_id uuid; answer jsonb; pass jsonb;
  leftover int; first_removed int; second_removed int; owner_group uuid;
begin
  insert into auth.users(id,email_confirmed_at) values(member,now());
  insert into auth.sessions(id,user_id) values(sid,member);
  insert into private.receipts(user_id,request_id,operation,fingerprint,result,created_at)
    select member,gen_random_uuid(),'alerts.read','\x','{}',now()-interval '31 days' from generate_series(1,140);
  insert into private.receipts(user_id,request_id,operation,fingerprint,result,created_at)
    values(another,active_id,'alerts.read','\x','{}',now()-interval '31 days');
  insert into private.receipts(user_id,request_id,operation,fingerprint,result)
    values(member,gen_random_uuid(),'messages.send','\x','{}');
  select request_id into old_id from private.receipts where user_id=member and operation='alerts.read' limit 1;
  for i in 1..3 loop
    pass:=private.prune_rs_technical(64);
    perform pg_temp.expect((pass->>'receiptsSeen')::int<=64 and not (pass->>'paused')::boolean,'page');
  end loop;
  select o.bucket into strict owner_group from private.rs_spent_owner o where o.owner_id=member;
  perform pg_temp.expect((select count(*)=140 from private.rs_spent where bucket=owner_group),'all marked');
  insert into private.model_usage(user_id,request_id,model,reserved,charged,metering)
    values(member,gen_random_uuid(),'synthetic',40,40,'{"totalTokenCount":40}'),
          (member,gen_random_uuid(),'synthetic',150,150,null),
          (gen_random_uuid(),gen_random_uuid(),'other',100,100,null);
  perform pg_temp.rs_login(member,sid);
  set local role authenticated;
  begin
    perform public.uskoci_commit('account.close','{"confirm":true}',old_id);
    raise exception 'replayed receipt closed account';
  exception when raise_exception then if sqlerrm<>'REQUEST_REUSED' then raise; end if; end;
  reset role;
  perform pg_temp.expect((select status='ACTIVE' from private.accounts where id=member)
    and not exists(select from private.account_closures where user_id=member),'rejected close rolled back');
  set local role authenticated;
  answer:=public.uskoci_commit('account.close','{"confirm":true}',rid);
  if answer->>'status' is distinct from 'CLOSING' or
      public.uskoci_commit('account.close','{"confirm":true}',rid) is distinct from answer
    then raise exception 'same closure receipt'; end if;
  set constraints all immediate;
  reset role;
  select count(*) into leftover from private.rs_spent where bucket=owner_group;
  perform pg_temp.expect(leftover=76 and (select count(*)=1 from private.rs_spent_owner where bucket=owner_group and salt is null and owner_id is null)
    and not exists(select from private.rs_spent_owner where owner_id=member)
    and (select count(*)=1 from private.rs_spent_owner where owner_id=another)
    and (select count(*)=1 from private.receipts where user_id=member and operation='account.close')
    and not exists(select from private.receipts where user_id=member and operation<>'account.close'),
    'unlink every mark at the exact closing transition');
  perform pg_temp.expect(private.rs_drop_spent(
    (select bucket from private.rs_spent_owner where owner_id=another),64)=0,'linked owner cannot be purged');
  first_removed:=(private.prune_rs_technical(64)->>'cleared')::int;
  second_removed:=(private.prune_rs_technical(64)->>'cleared')::int;
  perform pg_temp.expect(first_removed=64 and second_removed=12
    and not exists(select from private.rs_spent_owner where owner_id is null)
    and (select count(*)=1 from private.rs_spent)
    and (select count(*)=1 from private.rs_spent_owner where owner_id=another)
    and private.prune_rs_technical(64)->>'cleared'='0','bounded continuation');
  perform pg_temp.expect((select count(*)=2 and bool_and(metering is null) and bool_and(user_id<>member)
    and sum(charged)=190 from private.model_usage where rs_detached_measured is not null),
    'today cost remains, no owner link');
  update private.model_usage set started_at=now()-interval '720 hours';
  pass:=private.prune_rs_technical(4);
  perform pg_temp.expect(pass->>'models'='2' and pass->>'omitted'='1' and
    (select measured_tokens=40 and unmeasured_ceiling=150 from private.rs_trace_totals)
    and (select count(*)=1 and min(model)='other' from private.model_usage)
    and (select count(*)=1 from private.rs_spent_owner where owner_id=another),
    'known closed costs retired, origin unknown untouched, no owner restored');
end $case$;
rollback to savepoint technical_closure;
release savepoint technical_closure;

-- Limits, metering, exact cutoffs, overlapping holds and continuation past skipped rows.
savepoint technical_boundaries;
do $case$
declare
  u uuid:=pg_temp.person('Primer'); v uuid:=pg_temp.person('Drugi','BA'); author uuid:=pg_temp.person('Autor');
  old timestamptz:=now()-interval '720 hours'; guard timestamptz:=now()-interval '2160 hours';
  one interval:=interval '1 microsecond'; d uuid:=gen_random_uuid(); res jsonb; again jsonb;
  talk uuid:=gen_random_uuid(); corr uuid:=gen_random_uuid(); claim uuid:=gen_random_uuid(); image uuid:=gen_random_uuid();
  activeq uuid:=gen_random_uuid(); speech uuid:=gen_random_uuid(); recent uuid:=gen_random_uuid();
  held uuid:=gen_random_uuid(); meter uuid:=gen_random_uuid(); unknown_id uuid:=gen_random_uuid();
  file_id uuid:=gen_random_uuid(); rejected uuid:=gen_random_uuid(); approved uuid:=gen_random_uuid();
  task uuid:=pg_temp.task(author); prompt_id uuid; q_hold uuid:=gen_random_uuid();
  activation timestamptz:=now()-interval '24 hours'; admin uuid:=gen_random_uuid();
  max_n int;
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','private.prune_rs_technical(integer)','execute')
    and not has_function_privilege('authenticated','private.rs_close_spent()','execute')
    and not has_function_privilege('service_role','private.rs_close_spent()','execute')
    and not has_function_privilege('service_role','private.rs_drop_spent(uuid,integer)','execute')
    and not has_table_privilege('anon','private.rs_spent','select')
    and not has_table_privilege('authenticated','private.rs_spent_owner','select')
    and not has_table_privilege('service_role','private.rs_trace_holds','insert'),'no new access');
  insert into private.rate_buckets(user_id,operation,bucket) values
    (u,'post',guard),(u,'writes',guard+one),(v,'post',guard);
  insert into private.geo_calls(at) values(activation),(activation+one);
  insert into private.receipts(user_id,request_id,operation,fingerprint,result,created_at)
    values(u,gen_random_uuid(),'alerts.read','\x','{}',old),
          (u,gen_random_uuid(),'alerts.read','\x','{}',old+one),
          (v,gen_random_uuid(),'alerts.read','\x','{}',old);
  insert into private.drafts(id,owner_id,kind,market,stage,version,service_claim)
    values(d,u,'NEED','RS','READY',1,jsonb_build_object('claim',claim));
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,started_at,correction_id)
    values(u,talk,d,0,'SENT','Primer upita',now(),corr);
  insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at)
    select id,version,private.question_terms(j),u,'Treba li poneti alat?',old from private.jobs j where id=task
    returning id into prompt_id;
  insert into private.question_attempts(owner_id,request_id,fingerprint,terms_key,started_at,state,question_id)
    values(u,activeq,'\x','\x',now(),'SENT',null),(u,approved,'\x','\x',old,'FAILED',null),
      (u,q_hold,'\x','\x',old,'DONE',prompt_id);
  insert into private.question_attempts(owner_id,request_id,fingerprint,terms_key,started_at,state,reason)
    values(u,rejected,'\x','\x',old,'REJECTED','CONTACT');
  insert into private.support_cases(id,owner_id,topic,target_kind,target_id,author_id,target_excerpt)
    values(admin,author,'REPORT','QUESTION',prompt_id,u,'Primer');
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    values(file_id,u,'TASK_PHOTO','image/jpeg',256,repeat('e',64),'READY');
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,session_key,lease,retry_at)
    values(u,gen_random_uuid(),file_id,'TASK_PHOTO',repeat('e',64),'qa','SENT',gen_random_uuid(),image,now()+interval '1 minute');
  insert into private.model_usage(user_id,request_id,model,started_at,reserved,charged)
    select u,k,'synthetic',old,200,200 from unnest(array[talk,corr,claim,image,activeq,speech,recent,held,unknown_id]) k;
  insert into private.model_usage(user_id,request_id,model,started_at,reserved,charged,metering)
    values(u,meter,'synthetic',old,200,65,'{"totalTokenCount":65}'),
    (u,gen_random_uuid(),'synthetic',old+one,200,65,'{"totalTokenCount":65}'),
    (v,gen_random_uuid(),'synthetic',old,200,65,'{"totalTokenCount":65}');
  insert into private.dictation_attempts(user_id,request_id,finished_at)
    values(u,speech,null),(u,recent,old+one),(u,unknown_id,old);
  insert into private.rs_trace_holds values(gen_random_uuid(),u,'models',held,'CLAIM',now()-interval '1 day');
  perform pg_temp.expect(private.prune_rs_technical(0)='{"ran":false}' and
    private.prune_rs_technical(65)='{"ran":false}' and private.prune_rs_technical(null)='{"ran":false}'
    and (select count(*)=2 from private.geo_calls),'invalid limits do nothing');
  res:=private.prune_rs_technical();
  perform pg_temp.expect(res->>'geo'='1' and (select count(*)=1 and min(at)=activation+one from private.geo_calls)
    and res->>'limits'='1' and exists(select from private.rate_buckets where user_id=u and bucket=guard+one)
    and exists(select from private.rate_buckets where user_id=v and bucket=guard)
    and res->>'receipts'='1' and (select count(*)=2 from private.receipts where created_at<=old+one),'cutoffs');
  perform pg_temp.expect((select count(*)=10 from private.model_usage)
    and (select count(*)=2 from private.dictation_attempts)
    and (select count(*)=2 from private.question_attempts where request_id in (activeq,q_hold))
    and exists(select from private.task_questions where id=prompt_id)
    and res->>'models'='2' and res->>'questions'='2' and res->>'unmeasured'='1'
    and res->>'held'='2' and res->>'reviewDueCapped'='1'
    and not exists(select from private.model_usage where request_id in (meter,unknown_id))
    and (select measured_calls=1 and measured_tokens=65 and unmeasured_calls=1 and unmeasured_ceiling=200
        from private.rs_trace_totals),'active leases, holds, correction, unconfirmed ceiling');
  update private.support_cases set status='CLOSED' where id=admin;
  again:=private.prune_rs_technical();
  perform pg_temp.expect(again->>'questions'='0' and again->>'models'='0' and again->>'held'='2','evidence after closure');
  update private.support_cases set target_excerpt=null where id=admin;
  delete from private.rs_trace_holds where owner_id=u;
  again:=private.prune_rs_technical();
  perform pg_temp.expect(again->>'questions'='1' and again->>'models'='1' and again->>'held'='0'
    and exists(select from private.task_questions where id=prompt_id),'explicit releases, own topic survives');

  -- Isti zapisi bez ikakvog ishoda ostaju neizvesni u zbiru. Stara
  -- naplata ne može finansirati ponovljeni zahtev. Sam sadržaj se ne dira.
  update private.question_attempts set started_at=old where request_id=activeq and owner_id=u;
  update private.turns set started_at=old where owner_id=u and request_id=talk;
  again:=private.prune_rs_technical();
  perform pg_temp.expect(again->>'questions'='1' and again->>'models'='3' and again->>'unmeasured'='3'
    and exists(select from private.turns where owner_id=u and request_id=talk)
    and not exists(select from private.model_usage where user_id=u and request_id in (activeq,talk,corr))
    and exists(select from private.model_usage where user_id=u and request_id=speech)
    and exists(select from private.model_usage where user_id=u and request_id=claim),'expired lease handling');

  -- Preskočeni korisnici na čelu čekaju sledeći krug, ostatak napreduje.
  insert into private.rate_buckets(user_id,operation,bucket)
    select v,'held-'||k,guard-interval '200 days' from generate_series(1,20) k;
  insert into private.rate_buckets(user_id,operation,bucket)
    select u,'active-'||k,guard-interval '70 days' from generate_series(1,24) k;
  max_n:=0;
  for k in 1..8 loop
    again:=private.prune_rs_technical(8);
    max_n:=greatest(max_n,(again->>'limitsSeen')::int);
  end loop;
  perform pg_temp.expect(max_n=8 and not exists(select from private.rate_buckets where user_id=u and bucket<=guard)
    and (select count(*)=21 from private.rate_buckets where user_id=v),'bounded keyset not blocked by earlier holds');
end $case$;
rollback to savepoint technical_boundaries;
release savepoint technical_boundaries;

-- A disputed device never changes hands, nor can a retired delivery be rescheduled.
savepoint technical_delivery;
do $case$
declare
  person uuid:=pg_temp.person('Prvi'); waiting uuid:=pg_temp.person('Drugi');
  current_sid uuid:=gen_random_uuid(); expired_sid uuid:=gen_random_uuid();
  blocked_sid uuid:=gen_random_uuid(); pending_sid uuid:=gen_random_uuid();
  other_sid uuid:=gen_random_uuid();
  raw jsonb:='{"token":"ExpoPushToken[synthetic_stale_route]"}';
  first_key jsonb:=jsonb_build_object('installationKey',repeat('a',64));
  second_key jsonb:=jsonb_build_object('installationKey',repeat('b',64));
  fresh uuid; confirmed uuid; stale uuid; unknown uuid; pending uuid; response jsonb;
  expected uuid; warm uuid; row_until timestamptz:=now()-interval '720 hours';
  just_inside timestamptz:=row_until+interval '1 microsecond';
  old_entry uuid; earlier jsonb; remaining integer;
begin
  insert into auth.users(id,email_confirmed_at) values(person,now()),(waiting,now());
  insert into auth.sessions(id,user_id,not_after) values(current_sid,person,null),
    (expired_sid,person,now()),(blocked_sid,person,null),(pending_sid,person,now()-interval '5 days'),
    (other_sid,waiting,null);
  perform pg_temp.rs_login(person,blocked_sid);
  perform public.uskoci_commit('alerts.register',first_key||raw,gen_random_uuid());
  perform pg_temp.rs_login(waiting,other_sid);
  perform pg_temp.expect(public.uskoci_commit('alerts.register',second_key||raw,gen_random_uuid())->>'error'
    ='DEVICE_UNAVAILABLE','conflicting registration');
  update auth.sessions set not_after=now() where id=blocked_sid;
  insert into private.push_devices(owner_id,session_id,installation_hash,token,registered_at)
    values(person,current_sid,extensions.digest('one','sha256'),'ExpoPushToken[synthetic_active_device]',now()-interval '3 years'),
      (person,expired_sid,extensions.digest('two','sha256'),'ExpoPushToken[synthetic_ended_device]',now()),
      (person,pending_sid,extensions.digest('held','sha256'),'ExpoPushToken[synthetic_protected_device]',now()),
      (person,current_sid,extensions.digest('lost','sha256'),null,now());
  insert into private.rs_trace_holds(case_ref,owner_id,lane,target_id,basis,review_at)
    select gen_random_uuid(),person,'devices',id,'INCIDENT',now()-interval '30 days' from private.push_devices
      where session_id=pending_sid;
  -- Privremena zabrana nije prestanak sesije.
  update auth.users set banned_until=now()+interval '1 hour' where id=person;
  earlier:=private.prune_rs_technical(32);
  perform pg_temp.expect(earlier->>'devices'='2' and earlier->>'held'='1' and earlier->>'reviewDueCapped'='1'
    and (select count(*)=1 from private.push_devices where session_id=current_sid and token is not null)
    and not exists(select from private.push_devices where session_id=expired_sid or token is null)
    and exists(select from private.push_devices where session_id=blocked_sid and assignment_blocked)
    and exists(select from private.push_devices where session_id=pending_sid),'expiry, temporary ban, held and contested');
  perform pg_temp.expect(public.uskoci_commit('alerts.register',second_key||raw,gen_random_uuid())->>'error'
    ='DEVICE_UNAVAILABLE','no transfer of contested route');
  update auth.users set banned_until=null where id=person;
  delete from private.rs_trace_holds where owner_id=person and lane='devices';
  response:=private.prune_rs_technical();
  perform pg_temp.expect(response->>'devices'='1'
    and not exists(select from private.push_devices where session_id=pending_sid),'explicit release only');
  perform pg_temp.rs_login(person,current_sid);
  perform pg_temp.expect(public.uskoci_read('alerts.device')->>'enabled'='true','current route visible');

  -- Stvarni red, uz samo sintetičku lokalnu potvrdu. Nema poziva pružaocu.
  confirmed:=private.notify(person,'ACCOUNT','{}','technical:accepted');
  response:=private.next_push(false);
  perform pg_temp.expect(response->>'eventId'=confirmed::text,'lease event');
  perform private.finish_push(jsonb_build_object('eventId',confirmed,'lease',response->'lease',
    'result','TICKET','ticket','synthetic_ticket'));
  update private.push_queue set due_at=now() where event_id=confirmed;
  response:=private.next_push(true);
  perform private.finish_push(jsonb_build_object('eventId',confirmed,'lease',response->'lease',
    'result','PROVIDER_ACCEPTED'));
  unknown:=private.notify(person,'ACCOUNT','{}','technical:uncertain');
  response:=private.next_push(false);
  perform private.finish_push(jsonb_build_object('eventId',unknown,'lease',response->'lease','result','UNCERTAIN'));
  pending:=private.notify(person,'ACCOUNT','{}','technical:receipt');
  response:=private.next_push(false);
  perform private.finish_push(jsonb_build_object('eventId',pending,'lease',response->'lease',
    'result','TICKET','ticket','pending_synthetic_ticket'));
  warm:=private.notify(person,'ACCOUNT','{}','technical:warm');
  response:=private.next_push(false);
  perform pg_temp.expect(response->>'eventId'=warm::text,'open lease');
  stale:=private.notify(person,'ACCOUNT','{}','technical:expired');
  fresh:=private.notify(person,'ACCOUNT','{}','technical:new');
  expected:=private.notify(person,'ACCOUNT','{}','technical:fresh');
  old_entry:=private.notify(person,'ACCOUNT','{}','technical:quiet');
  update private.push_queue set updated_at=row_until,send_until=row_until,
    ticket_at=case when ticket_at is not null then row_until end
    where event_id in (confirmed,unknown,stale,pending,warm);
  update private.push_attempts set started_at=row_until,
    accepted_at=case when accepted_at is not null then row_until end,
    resolved_at=case when resolved_at is not null then row_until end
    where event_id in (confirmed,unknown,pending,warm);
  update private.push_queue set updated_at=just_inside,send_until=row_until where event_id=fresh;
  update private.push_queue set updated_at=row_until,send_until=now()+interval '1 hour' where event_id=expected;
  update private.push_queue set updated_at=row_until,state='SUPPRESSED',quiet_since=row_until,
    due_at=now()+interval '5 minutes',send_until=now()+interval '1 hour' where event_id=old_entry;
  response:=private.prune_rs_technical();
  perform pg_temp.expect(response->>'queue'='3' and response->>'attempts'='2' and
    not exists(select from private.push_queue where event_id in (confirmed,unknown,stale))
    and not exists(select from private.push_attempts where event_id in (confirmed,unknown,stale))
    and (select count(*)=5 from private.push_queue where event_id in (pending,warm,fresh,expected,old_entry))
    and (select count(*)=2 from private.push_attempts where event_id in (pending,warm))
    and (select count(*)=8 from private.alert_events where recipient_id=person),'receipt hold, open lease, window, active and inbox');
  perform pg_temp.expect(private.notify(person,'ACCOUNT','{}','technical:uncertain')=unknown,'existing event identity');
  perform pg_temp.expect(not exists(select from private.push_queue where event_id=unknown)
    and (private.prune_rs_technical()->>'queue')='0','never retry an unknown delivery');
end $case$;
rollback to savepoint technical_delivery;
release savepoint technical_delivery;
