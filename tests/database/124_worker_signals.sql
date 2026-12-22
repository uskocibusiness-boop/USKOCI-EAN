-- No network, secrets or hosted changes. Replace only the delivery boundary
-- inside this test transaction, never the eligibility or scheduling checks.
create temporary table offered(lane text, project text, ticket uuid) on commit drop;
create or replace function private.rs_post_signal(lane text, project text, ticket uuid) returns void
language plpgsql set search_path='' as $$
begin
  if current_setting('test.worker_fail',true)='yes' then raise exception 'test'; end if;
  insert into pg_temp.offered values(lane,project,ticket);
end $$;

grant execute on function pg_temp.expect(boolean,text) to service_role;

do $test$
declare
  a uuid:=pg_temp.person('Autor'); b uuid; sid uuid; j uuid;
  project text:=repeat('a',20); token text; t uuid; ack jsonb; data jsonb; stats jsonb;
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','private.rs_signal(text)','execute')
      and not has_function_privilege('anon','private.rs_anon_gateway(text,text)','execute')
      and not has_function_privilege('authenticated','private.rs_worker_gate(text,jsonb)','execute')
      and not has_table_privilege('service_role','private.rs_worker_routes','select')
      and not has_table_privilege('anon','private.rs_worker_routes','insert')
      and not has_function_privilege('authenticated','public.uskoci_maintenance(text,jsonb)','execute'),
    'operator resources remain private');
  token:='header.'||rtrim(translate(encode(convert_to(jsonb_build_object('ref',project,
    'role','anon')::text,'UTF8'),'base64'),E'+/\n','-_'),'=')||'.unused';
  perform pg_temp.expect(private.rs_anon_gateway(token,project)
    and not private.rs_anon_gateway(token,repeat('b',20))
    and not private.rs_anon_gateway('header.'||rtrim(translate(encode(convert_to(jsonb_build_object(
      'ref',project,'role','service_role')::text,'UTF8'),'base64'),E'+/\n','-_'),'=')||'.unused',project)
    and not private.rs_anon_gateway('bad.key.value',project)
    and not private.rs_anon_gateway(null,project),'only the anonymous project gateway key');
  perform pg_temp.expect(not exists(select from private.rs_worker_routes),'no preconfigured routing');
  -- Isolate the idle-queue assertion from a previously open local test
  -- conversation. Never move a live lease. All changes roll back.
  update private.push_queue set due_at=clock_timestamp()+interval '1 hour'
    where state='SUPPRESSED' and (reason='VISIBLE' or quiet_since is not null);
  insert into private.rs_worker_routes(lane,project_ref,enabled) values('push',project,true),('maintenance',project,false);
  perform pg_temp.expect(not private.rs_signal('push') and not private.rs_signal('maintenance')
    and not exists(select from pg_temp.offered),'no work, no network');

  for i in 1..7 loop
    b:=pg_temp.person('Mila','RS',true); sid:=gen_random_uuid();
    insert into auth.users(id,email_confirmed_at) values(b,now());
    insert into auth.sessions(id,user_id) values(sid,b);
    insert into private.push_devices(owner_id,session_id,installation_hash,token)
      values(b,sid,extensions.digest('test-notify-'||i,'sha256'),'ExpoPushToken[synthetic_notify_'||i||']');
  end loop;
  j:=pg_temp.task(a);
  perform private.dispatch_matches(100);
  perform pg_temp.expect((select count(*)=7 from private.push_queue where state='READY')
     and (select count(*)=1 from pg_temp.offered where lane='push') and not private.rs_signal('push'),
    'one wake serves the whole batch of seven');
  -- Make the first batch explicitly overdue. A fast host can reach the
  -- service RPC inside the normal 30 ms grouping allowance.
  update private.push_queue set due_at=clock_timestamp()-interval '1 second' where state='READY';
  select ticket into strict t from pg_temp.offered;
  data:=jsonb_build_object('ticket',t,'lane','push');
  perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
  perform pg_temp.expect(gateway.maintenance('take_signal',data)='false','a session cannot accept a ticket');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  set local role service_role;
  perform pg_temp.expect(public.uskoci_maintenance('take_signal',data||'{"lane":"maintenance"}')='false'
    and public.uskoci_maintenance('take_signal',data||'{"to":"whoever"}')='false'
    and public.uskoci_maintenance('take_signal',data||'{"ticket":"bad"}')='false',
    'lane, scope and reference are fixed');
  ack:=public.uskoci_maintenance('take_signal',data);
  perform pg_temp.expect(jsonb_typeof(ack->'receipt')='string' and ack->'receipt'<>to_jsonb(t) and ack->'delayMs'='0' and not (ack ? 'activation')
     and public.uskoci_maintenance('take_signal',data)='false'
     and public.uskoci_maintenance('settle_signal',data||'{"ok":true}')='false','consumed once');
  data:=data||jsonb_build_object('ok',true,'ticket',ack->'receipt');
  perform pg_temp.expect(public.uskoci_maintenance('settle_signal',data)='true','acknowledgement accepted');
  perform pg_temp.expect(public.uskoci_maintenance('settle_signal',data)='false','late double ack ignored');
  reset role;
  perform pg_temp.expect((select started=1 and offered=1 and succeeded=1 and receipt is null
    and pending is null and retry_at=settled_at from private.rs_worker_routes where lane='push'),
    'success recorded without a body');
  update private.rs_worker_routes set retry_at=now()-interval '1 minute' where lane='push';
  perform set_config('test.worker_fail','yes',true);
  perform pg_temp.expect(not private.rs_signal('push'),'post failed safely');
  perform pg_temp.expect((select count(*)=7 from private.push_queue where state='READY')
    and (select failed=1 and problem='P0001' and retry_at>clock_timestamp() from private.rs_worker_routes where lane='push'),
    'transient failure did not change work or record a message');
  perform set_config('test.worker_fail','no',true);
  update private.rs_worker_routes set retry_at=now()-interval '1 minute' where lane='push';
  stats:=gateway.maintenance('tick','{}');
  perform pg_temp.expect(stats->'busy'='false' and (select count(*)=2 from pg_temp.offered),
    'existing tick wakes pending work');
  update private.rs_worker_routes set offered_at=clock_timestamp()-interval '50 seconds' where lane='push' returning pending into t;
  data:=jsonb_build_object('lane','push','ticket',t);
  perform pg_temp.expect(gateway.maintenance('take_signal',data)='false','expired invitation rejected');
  update private.rs_worker_routes set retry_at=now()-interval '1 minute' where lane='push';
  perform pg_temp.expect(private.rs_signal('push'),'unknown attempt recovered');
  perform pg_temp.expect((select missed=1 and pending<>t from private.rs_worker_routes where lane='push'),
    'replacement ticket only');
  update private.rs_worker_routes set enabled=false where lane='push' returning pending into t;
  perform pg_temp.expect(gateway.maintenance('take_signal',jsonb_build_object('lane','push','ticket',t))='false',
    'disabled even after commit');

  update private.push_queue set due_at=clock_timestamp()+interval '2 seconds' where state='READY';
  begin
    update private.rs_worker_routes set activation='cleanup' where lane='push';
    raise exception 'wrong activation accepted';
  exception when check_violation then null;
  end;
  begin
    update private.rs_worker_routes set activation='standard' where lane='maintenance';
    raise exception 'wrong activation accepted';
  exception when check_violation then null;
  end;
  update private.rs_worker_routes set enabled=true,retry_at=now(),pending=null,receipt=null,settled_at=null,
    activation='standard' where lane='push';
  perform pg_temp.expect(private.rs_signal('push'),'two-second grouping window can wake early');
  select pending into t from private.rs_worker_routes where lane='push';
  ack:=gateway.maintenance('take_signal',jsonb_build_object('lane','push','ticket',t));
  perform pg_temp.expect(ack->>'activation'='standard','explicit push authorization survives redemption');
  perform pg_temp.expect((ack->>'delayMs')::int between 50 and 2100,'send waits outside transaction for the grouping window');
  update private.push_queue set due_at=clock_timestamp()+interval '2 seconds' where state='READY';
  perform pg_temp.expect(gateway.maintenance('settle_signal',
    jsonb_build_object('lane','push','ticket',ack->'receipt','ok',true))='true','newer message handled');
  perform pg_temp.expect((select pending is not null and pending<>t from private.rs_worker_routes where lane='push'),
    'one follow-up for newer work');
  update private.rs_worker_routes set enabled=true,activation='cleanup' where lane='maintenance';
  insert into private.media(id,owner_id,kind,mime,state,expires_at,purge_after)
    values(gen_random_uuid(),a,'MESSAGE_PHOTO','image/jpeg','REMOVED',now(),now()-interval '1 minute');
  perform pg_temp.expect(private.rs_signal('maintenance') and not private.rs_signal('maintenance'),
    'a single independent cleanup for pending media');
  select pending into t from private.rs_worker_routes where lane='maintenance';
  ack:=gateway.maintenance('take_signal',jsonb_build_object('lane','maintenance','ticket',t));
  perform pg_temp.expect(ack->>'activation'='cleanup','only authorized cleanup');
  perform pg_temp.expect(ack->'delayMs'='0' and gateway.maintenance('settle_signal',
    jsonb_build_object('lane','maintenance','ticket',ack->'receipt','ok',false))='true','cleanup reports failure separately');
  perform pg_temp.expect((select failed=1 and retry_at>clock_timestamp() from private.rs_worker_routes
    where lane='maintenance'),'backoff for transport errors');
end $test$;
