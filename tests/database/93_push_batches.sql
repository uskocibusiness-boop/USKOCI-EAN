-- Synthetic recipients in a rollback-only database. No external transport.
create function pg_temp.push_rpc(operation text,request jsonb) returns jsonb language plpgsql as $$
declare reply jsonb;
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  set local role service_role;
  reply:=public.uskoci_push_service(operation,request);
  reset role;
  return reply;
end $$;
create function pg_temp.invalid_batch(operation text,request jsonb) returns void language plpgsql as $$
begin
  perform pg_temp.push_rpc(operation,request);
  raise exception 'Invalid batch accepted';
exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if;
end $$;

do $$
declare entry text; invalid jsonb;
begin
  if exists(select from private.push_queue where state in ('READY','SENDING','CHECKING','RECEIPT')
    or quiet_since is not null) then raise exception 'Use an isolated queue'; end if;
  foreach entry in array array['public.uskoci_push_service(text,jsonb)','gateway.push_service(text,jsonb)'] loop
    perform pg_temp.expect(has_function_privilege('service_role',entry,'execute')
      and not has_function_privilege('anon',entry,'execute')
      and not has_function_privilege('authenticated',entry,'execute'),'batch dispatch remains service-only');
  end loop;
  perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
  begin
    perform public.uskoci_push_service('send_batch','{"limit":1}');
    raise exception 'Missing service claim accepted';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  foreach invalid in array array['null'::jsonb,'{}','[]','{"limit":0}','{"limit":-1}','{"limit":1.5}',
      '{"limit":"2"}','{"limit":101}','{"limit":1,"user":"override"}'] loop
    perform pg_temp.invalid_batch('send_batch',invalid);
    perform pg_temp.invalid_batch('receipt_batch',invalid);
  end loop;
  perform pg_temp.invalid_batch('finish_batch','{"items":[]}');
  perform pg_temp.invalid_batch('finish_batch','{"items":[null]}');
  perform pg_temp.invalid_batch('finish_batch','{"items":[{}]}');
  perform pg_temp.invalid_batch('finish_batch',jsonb_build_object('items',array_fill('{}'::jsonb,array[101])));
  perform pg_temp.expect(pg_temp.push_rpc('send_batch','{"limit":100}')='[]'
    and pg_temp.push_rpc('receipt_batch','{"limit":1}')='[]','no null elements or empty placeholders');
end $$;

do $$
declare
  author uuid:=pg_temp.person('Andrea');
  member_id uuid; sid uuid; task_id uuid; first_event uuid; claim jsonb; result jsonb;
  jobs jsonb; receipts jsonb; reports jsonb; responses jsonb; sent jsonb; ticket text;
  local_now time:=(now() at time zone 'Europe/Belgrade')::time;
  audience uuid[]:=array[]::uuid[];
begin
  for i in 1..100 loop
    member_id:=pg_temp.person('Mila','RS',true);
    audience:=array_append(audience,member_id);
    sid:=gen_random_uuid();
    insert into auth.users(id,email_confirmed_at) values(member_id,now());
    insert into auth.sessions(id,user_id) values(sid,member_id);
    insert into private.push_devices(owner_id,session_id,installation_hash,token,preview)
      values(member_id,sid,extensions.digest('test-push-'||i,'sha256'),'ExpoPushToken[synthetic_batch_'||i||']',
        case i%3 when 0 then 'PLACE' when 1 then 'TASK' else 'SUMMARY' end);
  end loop;
  task_id:=pg_temp.task(author);
  perform private.dispatch_matches(100);
  jobs:=pg_temp.push_rpc('send_batch','{"limit":100}');
  perform pg_temp.expect(jsonb_array_length(jobs)=100 and (select count(distinct q.lease)=100
    and count(distinct e.recipient_id)=100 and count(distinct d.token)=100
    and bool_and(q.state='SENDING' and q.lease=(x->>'lease')::uuid and d.owner_id=e.recipient_id
      and d.generation=q.generation and d.token=x->>'token' and d.preview=x->>'preview'
      and x->>'language'='sr-Latn' and e.data->>'taskId'=task_id::text
      and x-array['eventId','lease','priority','token','ttl','language','summary','preview','groupId']='{}'::jsonb
      and (d.preview<>'SUMMARY' or x->'summary'='{"cue":"TASK_MATCH"}'::jsonb)
      and (d.preview='PLACE' or not (x->'summary'?'place')))
    from jsonb_array_elements(jobs) x join private.push_queue q on q.event_id=(x->>'eventId')::uuid
      join private.alert_events e on e.id=q.event_id join private.push_devices d on d.id=q.device_id),
    'one authorized token, lease and safe preview per recipient');
  perform pg_temp.expect(pg_temp.push_rpc('send_batch','{"limit":100}')='[]','no second lease');
  -- Reverse order, mismatch one lease and present the same ticket twice.
  -- A stale item must not discard later valid confirmations.
  select jsonb_agg(jsonb_build_object('eventId',x->>'eventId','lease',x->>'lease','result','TICKET',
      'ticket','synthetic_93_ticket_'||n) order by n desc) into reports
    from jsonb_array_elements(jobs) with ordinality as src(x,n);
  perform pg_temp.invalid_batch('finish_batch',jsonb_build_object('items',
    jsonb_build_array(reports->0,(reports->1)||'{"token":"bad"}')));
  perform pg_temp.expect((select count(*)=100 from private.push_queue where state='SENDING'),
    'an invalid envelope never partially commits');
  responses:=pg_temp.push_rpc('finish_batch',jsonb_build_object('items',
    jsonb_set(jsonb_set(reports,'{2,lease}',to_jsonb(gen_random_uuid())),'{4,ticket}',reports#>'{0,ticket}')));
  perform pg_temp.expect(jsonb_array_length(responses)=100 and
    (select bool_and(x=jsonb_build_object('recorded',n not in (3,5))) from
      jsonb_array_elements(responses) with ordinality as src(x,n))
    and (select count(*)=98 from private.push_queue where state='RECEIPT'),
    'per-item outcomes preserve input order, including a conflict and a stale lease');
  responses:=pg_temp.push_rpc('finish_batch',jsonb_build_object('items',reports));
  perform pg_temp.expect((select bool_and(x=jsonb_build_object('recorded',n in (3,5)))
      from jsonb_array_elements(responses) with ordinality as src(x,n))
    and (select count(*)=100 and count(distinct q.ticket)=100 from private.push_queue q where state='RECEIPT'),
    'only unconfirmed leases remain eligible to record');
  responses:=pg_temp.push_rpc('finish_batch',jsonb_build_object('items',reports));
  perform pg_temp.expect((select bool_and(x='{"recorded":false}') from jsonb_array_elements(responses) x)
    and pg_temp.push_rpc('receipt_batch','{"limit":100}')='[]' and pg_temp.push_rpc('send_batch','{"limit":1}')='[]',
    'an acknowledgement retry never duplicates a provider send or bypasses the wait for receipts');

  update private.push_queue set due_at=now()-interval '1 second' where state='RECEIPT';
  receipts:=pg_temp.push_rpc('receipt_batch','{"limit":100}');
  perform pg_temp.expect(jsonb_array_length(receipts)=100 and (select count(distinct q.ticket)=100 and bool_and(
      q.state='CHECKING' and q.lease=(x->>'lease')::uuid and q.ticket=x->>'ticket'
      and x-array['eventId','lease','ticket']='{}'::jsonb)
    from jsonb_array_elements(receipts) x join private.push_queue q on q.event_id=(x->>'eventId')::uuid)
    and pg_temp.push_rpc('receipt_batch','{"limit":100}')='[]','receipt checks contain no delivery credentials or metadata');
  first_event:=(receipts#>>'{0,eventId}')::uuid;
  ticket:=receipts#>>'{0,ticket}';
  select jsonb_agg(jsonb_build_object('eventId',x->>'eventId','lease',x->>'lease',
    'result',case when n=1 then 'PENDING' else 'PROVIDER_ACCEPTED' end) order by n) into reports
    from jsonb_array_elements(receipts) with ordinality as src(x,n);
  responses:=pg_temp.push_rpc('finish_batch',jsonb_build_object('items',reports));
  perform pg_temp.expect(jsonb_array_length(responses)=100 and
    (select bool_and(x='{"recorded":true}') from jsonb_array_elements(responses) x)
    and (select count(*)=99 from private.push_queue where state='PROVIDER_ACCEPTED')
    and (select state='RECEIPT' and due_at>now() from private.push_queue where event_id=first_event),
    'only an outstanding receipt is polled again');
  update private.push_queue set due_at=now()-interval '1 second' where event_id=first_event;
  claim:=pg_temp.push_rpc('receipt','{}');
  perform pg_temp.expect(claim->>'eventId'=first_event::text and claim->>'ticket'=ticket,
    'single-item receipt flow remains available');
  update private.push_queue set lease_until=now()-interval '1 second' where event_id=first_event;
  receipts:=pg_temp.push_rpc('receipt_batch','{"limit":1}');
  perform pg_temp.expect(jsonb_array_length(receipts)=1 and receipts#>>'{0,eventId}'=first_event::text
    and receipts#>>'{0,ticket}'=ticket and receipts#>>'{0,lease}'<>claim->>'lease',
    'a lost receipt lookup can be reclaimed, without a new notification');
  result:=pg_temp.push_rpc('finish',(receipts->0)||'{"result":"PROVIDER_ACCEPTED"}');
  perform pg_temp.expect(result='{"recorded":true}','single-item completion accepts the latest lease');

  -- The first batch may wake at most one hundred rows from the quiet queue.
  -- A second independent task remains available for the next batch.
  update private.preferences set quiet_from=local_now-interval '1 hour',quiet_until=local_now+interval '6 hours'
    where user_id=any(audience);
  for i in 1..2 loop
    task_id:=pg_temp.task(author);
    perform private.dispatch_matches(100);
  end loop;
  perform pg_temp.expect((select count(*)=200 from private.push_queue where quiet_since is not null)
    and pg_temp.push_rpc('send_batch','{"limit":100}')='[]','batch claims respect quiet hours');
  update private.preferences set quiet_from=null,quiet_until=null where user_id=any(audience);
  jobs:=pg_temp.push_rpc('send_batch','{"limit":100}');
  perform pg_temp.expect(jsonb_array_length(jobs)=100 and (select count(*)=100 from private.push_queue
      where quiet_since is not null) and (select count(distinct x->>'eventId')=100
      and bool_and((x->>'ttl')::int between 1 and 3600) from jsonb_array_elements(jobs) x),
    'one wave of one hundred wakes, rechecks rights and preserves the TTL');
  sent:=pg_temp.push_rpc('send_batch','{"limit":100}');
  perform pg_temp.expect(jsonb_array_length(sent)=100 and not exists(
      select from jsonb_array_elements(jobs) a join jsonb_array_elements(sent) b on a->>'eventId'=b->>'eventId')
    and (select count(*)=200 from private.push_queue where state='SENDING'),
    'distinct leases for the remaining wave without overlapping the first');
  update private.push_queue set lease_until=now()-interval '1 second' where state='SENDING';
  for i in 1..8 loop
    perform pg_temp.expect(pg_temp.push_rpc('send_batch','{"limit":100}')='[]',
      'an interrupted batch send is never automatically repeated');
  end loop;
  perform pg_temp.expect((select count(*)=200 from private.push_queue where state='UNCERTAIN'
    and reason='LEASE_TIMEOUT' and attempts=1),'watchdog eventually marks all unknown sends');
  responses:=pg_temp.push_rpc('finish_batch',jsonb_build_object('items',jsonb_build_array(
    jsonb_build_object('eventId',jobs#>>'{0,eventId}','lease',jobs#>>'{0,lease}','result','RATE_LIMIT'))));
  perform pg_temp.expect(responses='[{"recorded":false}]','a stale failure cannot put an unknown send back on the queue');

  member_id:=audience[1];
  first_event:=private.notify(member_id,'ACCOUNT','{}','batch-read');
  perform private.write_alerts(member_id,'alerts.read',jsonb_build_object('id',first_event));
  first_event:=private.notify(member_id,'ACCOUNT','{}','batch-send');
  perform private.notify(audience[2],'ACCOUNT','{}','batch-single');
  jobs:=pg_temp.push_rpc('send_batch','{"limit":2}');
  perform pg_temp.expect(jsonb_array_length(jobs)=2 and jobs->0='{"skipped":true}'
    and jobs#>>'{1,eventId}'=first_event::text,'a skipped record occupies one slot without exposing its identity');
  claim:=pg_temp.push_rpc('send','{}');
  perform pg_temp.expect(claim->>'eventId'<>first_event::text and claim->>'token'<>jobs#>>'{1,token}'
    and pg_temp.push_rpc('send_batch','{"limit":2}')='[]','a single claim stays isolated from a partial batch');

  update private.push_devices set generation=gen_random_uuid() where owner_id=member_id;
  responses:=pg_temp.push_rpc('finish_batch',jsonb_build_object('items',jsonb_build_array(
    jsonb_build_object('eventId',first_event,'lease',jobs#>>'{1,lease}','result','DEVICE_GONE'),
    jsonb_build_object('eventId',claim->>'eventId','lease',claim->>'lease','result','UNCERTAIN'))));
  perform pg_temp.expect(responses='[{"recorded":true},{"recorded":true}]'
    and (select token is not null from private.push_devices where owner_id=member_id)
    and (select state='UNCERTAIN' from private.push_queue where event_id=(claim->>'eventId')::uuid),
    'an invalidated old generation cannot revoke its replacement or change another result');
end $$;
