-- One private inbox row per intended recipient and source event. The push
-- queue is a separate, optional channel; it cannot create another inbox row.
create table private.alert_events (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references private.accounts,
  kind text not null check (kind in ('MESSAGE','TASK_MATCH','APPLICATION','OFFER','SELECTION',
    'AGREEMENT','QUESTION','REVIEW','REMINDER','SUPPORT','ACCOUNT')),
  data jsonb not null check (jsonb_typeof(data)='object' and octet_length(data::text)<=1536),
  dedupe_key text not null check (dedupe_key ~ '^[a-zA-Z0-9:._-]{1,160}$'),
  created_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz,
  read_at timestamptz,
  unique (recipient_id,dedupe_key)
);
create index alert_inbox on private.alert_events(recipient_id,created_at desc,id desc);
create index alert_unread on private.alert_events(recipient_id,created_at desc) where read_at is null;

-- Keep registration separate from preferences. Logout removes the token via
-- the session FK. Rotating the device credential invalidates previously queued work.
create table private.push_devices (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references private.accounts,
  session_id uuid not null references auth.sessions(id) on delete cascade,
  installation_hash bytea not null unique check (octet_length(installation_hash)=32),
  generation uuid not null default gen_random_uuid(),
  token text unique check (token ~ '^Expo(nent)?PushToken\[[a-zA-Z0-9_-]{12,180}\]$'),
  registered_at timestamptz not null default clock_timestamp()
);
create index push_devices_owner on private.push_devices(owner_id,registered_at desc) where token is not null;
create index push_devices_session on private.push_devices(session_id);

create table private.push_queue (
  event_id uuid primary key references private.alert_events on delete cascade,
  device_id uuid,
  generation uuid,
  state text not null check (state in ('READY','SENDING','RECEIPT','CHECKING','PROVIDER_ACCEPTED',
    'SUPPRESSED','FAILED','UNCERTAIN')),
  priority smallint not null,
  due_at timestamptz not null,
  send_until timestamptz not null,
  lease uuid,
  lease_until timestamptz,
  attempts smallint not null default 0,
  checks smallint not null default 0,
  ticket text,
  ticket_at timestamptz,
  reason text,
  updated_at timestamptz not null default clock_timestamp()
);
create index push_send_lane on private.push_queue(priority,due_at,event_id) where state='READY';
create index push_receipt_lane on private.push_queue(due_at,event_id) where state='RECEIPT';
create index push_watchdog on private.push_queue(lease_until) where state in ('SENDING','CHECKING');

create table private.push_attempts (
  event_id uuid not null references private.alert_events on delete cascade,
  attempt smallint not null,
  started_at timestamptz not null default clock_timestamp(),
  accepted_at timestamptz,
  resolved_at timestamptz,
  ticket text unique,
  outcome text not null,
  primary key(event_id,attempt)
);

alter table private.alert_events enable row level security;
alter table private.push_devices enable row level security;
alter table private.push_queue enable row level security;
alter table private.push_attempts enable row level security;
revoke all on private.alert_events,private.push_devices,private.push_queue,private.push_attempts
  from public,anon,authenticated,service_role;

-- Domain integrations replace these two functions. Fail closed before they do.
create function private.alert_thread_open(recipient uuid,thread_id uuid) returns boolean
language sql stable set search_path = '' as $$ select true $$;
create function private.alert_target_allowed(recipient uuid,kind text,data jsonb) returns boolean
language sql stable set search_path = '' as $$ select kind='ACCOUNT' $$;

create function private.alert_visible(e private.alert_events) returns boolean
language sql stable set search_path = '' as $$
  select coalesce(
    ((e).expires_at is null or (e).expires_at>now()) and private.allowed((e).recipient_id)
    and (not ((e).data ? 'actorId') or not private.is_blocked((e).recipient_id,((e).data->>'actorId')::uuid))
    and private.alert_target_allowed((e).recipient_id,(e).kind,(e).data), false)
$$;

create function private.alert_suppression(e private.alert_events) returns text
language plpgsql stable set search_path = '' as $$
declare pref private.preferences; local_time time; enabled boolean;
begin
  if e.read_at is not null then return 'ALREADY_READ'; end if;
  if not private.alert_visible(e) then return 'UNAVAILABLE'; end if;
  if e.kind='MESSAGE' and coalesce(private.alert_thread_open(e.recipient_id,(e.data->>'threadId')::uuid),true)
    then return 'VISIBLE'; end if;
  select * into pref from private.preferences where user_id=e.recipient_id;
  enabled := case
    when e.kind='TASK_MATCH' then pref.tasks
    when e.kind='REMINDER' then pref.reminders
    when e.kind in ('MESSAGE','SUPPORT','ACCOUNT') then pref.messages
    else pref.agreements end;
  if enabled is not true then return 'PREFERENCE'; end if;
  if pref.quiet_from is not null then
    select (now() at time zone m.zone)::time into local_time from private.accounts a
      join private.markets m on m.id=a.market where a.id=e.recipient_id;
    if (case when pref.quiet_from<pref.quiet_until
      then local_time>=pref.quiet_from and local_time<pref.quiet_until
      else local_time>=pref.quiet_from or local_time<pref.quiet_until end)
      then return 'QUIET'; end if;
  end if;
  return null;
end $$;

create function private.push_session_active(d private.push_devices) returns boolean
language sql stable set search_path = '' as $$
  select (d).token is not null and exists (
    select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=(d).session_id and s.user_id=(d).owner_id and (s.not_after is null or s.not_after>now())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now()))
$$;

create function private.notify(recipient uuid,kind text,data jsonb,dedupe_key text) returns uuid
language plpgsql set search_path = '' as $$
declare
  e private.alert_events;
  d private.push_devices;
  suppressed text;
  end_at timestamptz;
  k text;
begin
  if recipient is null or not private.allowed(recipient) then return null; end if;
  if jsonb_typeof(data) is distinct from 'object' or dedupe_key is null
       or dedupe_key !~ '^[a-zA-Z0-9:._-]{1,160}$' then perform private.fail('INVALID_ALERT'); end if;
  for k in select jsonb_object_keys(data) loop
    if k='expiresAt' then
      if coalesce(data->>k,'') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+(Z|[+-][0-9]{2}:[0-9]{2})$'
        then perform private.fail('INVALID_ALERT'); end if;
      end_at:=(data->>k)::timestamptz;
    elsif k not in ('taskId','threadId','messageId','actorId','applicationId','offerId',
                     'agreementId','questionId','caseId')
       or coalesce(data->>k,'') !~ '^[0-9a-f]{8}-([0-9a-f]{4}-){3}[0-9a-f]{12}$'
       then perform private.fail('INVALID_ALERT');
    end if;
  end loop;
  if (kind='MESSAGE' and not (data ?& array['threadId','messageId','actorId']))
    or (kind='TASK_MATCH' and not (data ? 'taskId'))
    or (kind='REMINDER' and end_at is null) then perform private.fail('INVALID_ALERT'); end if;
  if end_at<=now() or (data?'actorId' and (recipient=(data->>'actorId')::uuid
       or private.is_blocked(recipient,(data->>'actorId')::uuid))) then return null; end if;

  insert into private.alert_events(recipient_id,kind,data,dedupe_key,expires_at)
    values(recipient,kind,data,dedupe_key,end_at) on conflict do nothing returning * into e;
  if not found then
    select * into e from private.alert_events x where x.recipient_id=recipient and x.dedupe_key=notify.dedupe_key;
    if e.kind is distinct from kind or e.data is distinct from data then perform private.fail('ALERT_REUSED'); end if;
    return e.id;
  end if;
  suppressed:=private.alert_suppression(e);
  if suppressed is null then
    select * into d from private.push_devices x where x.owner_id=recipient and x.token is not null
      and private.push_session_active(x) order by x.registered_at desc,x.id limit 1;
    if not found then suppressed:='NO_DEVICE'; end if;
  end if;
  insert into private.push_queue(event_id,device_id,generation,state,priority,due_at,send_until,reason)
    values(e.id,d.id,d.generation,case when suppressed is null then 'READY' else 'SUPPRESSED' end,
      case when kind='SELECTION' then 0 when kind='MESSAGE' then 1 else 2 end,
      e.created_at+case when kind='MESSAGE' then interval '2 seconds' else interval '0' end,
      least(end_at,e.created_at+case when kind='SELECTION' then interval '6 hours'
        when kind='MESSAGE' then interval '2 hours' else interval '1 hour' end),suppressed);
  perform private.signal(recipient,'alerts',e.id);
  return e.id;
end $$;

create function private.read_alerts(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  item private.alert_events;
  cursor_id uuid := (body->>'before')::uuid;
  cursor_at timestamptz;
  page_size integer := greatest(1,least(coalesce((body->>'limit')::integer,30),50));
  rows jsonb;
  count_unread integer;
begin
  perform private.check_account(actor);
  if op='alerts.device' then
    return jsonb_build_object('enabled',exists(
      select from private.push_devices d where d.owner_id=actor
        and d.session_id=(auth.jwt()->>'session_id')::uuid and private.push_session_active(d)));
  elsif op='alerts.open' then
    select * into item from private.alert_events e where e.id=(body->>'id')::uuid and e.recipient_id=actor;
    if not found or not private.alert_visible(item) then perform private.fail('UNAVAILABLE'); end if;
    return jsonb_build_object('id',item.id,'kind',item.kind,'data',item.data-array['actorId','expiresAt'],
      'visible',case when item.kind='MESSAGE' then coalesce(private.alert_thread_open(actor,
        (item.data->>'threadId')::uuid),true) else false end);
  elsif op in ('alerts.list','alerts.unread') then
    select count(*) into count_unread from (select 1 from private.alert_events e
      where e.recipient_id=actor and e.read_at is null and private.alert_visible(e) limit 100) s;
    if op='alerts.unread' then return jsonb_build_object('unread',count_unread); end if;
    if cursor_id is not null then
      select e.created_at into cursor_at from private.alert_events e where e.id=cursor_id and e.recipient_id=actor;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'kind',x.kind,'createdAt',x.created_at,
      'read',x.read_at is not null) order by x.created_at desc,x.id desc),'[]'::jsonb) into rows
      from (select e.id,e.kind,e.created_at,e.read_at from private.alert_events e where e.recipient_id=actor
        and (cursor_id is null or (e.created_at,e.id)<(cursor_at,cursor_id)) and private.alert_visible(e)
        order by e.created_at desc,e.id desc limit (page_size+1)) x;
    return jsonb_build_object('items',rows-page_size,'hasMore',jsonb_array_length(rows)>page_size,
      'unread',count_unread);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create function private.write_alerts(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  item private.alert_events;
  secret_hash bytea;
  sid uuid := (auth.jwt()->>'session_id')::uuid;
  token_value text := body->>'token';
begin
  perform private.check_account(actor);
  if op in ('alerts.register','alerts.unregister') then
    if coalesce(body->>'installationKey','') !~ '^[0-9a-f]{64}$'
       or not exists(select from auth.sessions s where s.id=sid and s.user_id=actor and
                    (s.not_after is null or s.not_after>now())) then perform private.fail('INVALID_INPUT'); end if;
    secret_hash:=extensions.digest(body->>'installationKey','sha256');
    if op='alerts.register' then
      if coalesce(token_value,'') !~ '^Expo(nent)?PushToken\[[a-zA-Z0-9_-]{12,180}\]$'
        then perform private.fail('INVALID_INPUT'); end if;
      insert into private.push_devices as old(owner_id,session_id,installation_hash,token)
        values(actor,sid,secret_hash,token_value)
        on conflict (installation_hash) do update set owner_id=actor,session_id=sid,token=token_value,
          registered_at=clock_timestamp(),
          generation=case when old.owner_id=actor and old.session_id=sid and old.token=token_value
                          then old.generation else gen_random_uuid() end;
    else
      delete from private.push_devices d where d.owner_id=actor and d.session_id=sid
        and d.installation_hash=secret_hash;
    end if;
    return jsonb_build_object('id',actor);
  elsif op in ('alerts.read','alerts.readAll') then
    select * into item from private.alert_events e where e.recipient_id=actor and e.id=(body->>'id')::uuid;
    if not found or not private.alert_visible(item) then perform private.fail('UNAVAILABLE'); end if;
    -- Mark only the requested item or a snapshot no newer than the top of
    -- the displayed page. A newer notification must survive a slow client.
    update private.alert_events e set read_at=clock_timestamp() where e.recipient_id=actor and e.read_at is null
      and (e.id=item.id or (op='alerts.readAll' and (e.created_at,e.id)<(item.created_at,item.id)))
      and private.alert_visible(e);
    if found then perform private.signal(actor,'alerts',item.id); end if;
    return jsonb_build_object('id',item.id);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
exception when unique_violation then perform private.fail('UNAVAILABLE');
end $$;

-- Lease one operation immediately before HTTP. No provider credentials,
-- recipient identifiers or domain payloads are returned for a receipt check.
create function private.next_push(check_receipt boolean) returns jsonb
language plpgsql set search_path = '' as $$
declare
  q private.push_queue;
  e private.alert_events;
  d private.push_devices;
  message_language text;
  reason_text text;
  ticket_lease uuid;
  now_at timestamptz := clock_timestamp();
  ttl integer;
begin
  -- Never repeat a send whose result might have been lost. A receipt lookup
  -- is read-only and can be repeated safely after an interrupted worker.
  with stale as (
    select event_id from private.push_queue where state in ('SENDING','CHECKING') and lease_until<=now_at
      order by lease_until limit 25 for update skip locked
  ), expired as (
    update private.push_queue x set state=case when x.state='CHECKING' then 'RECEIPT' else 'UNCERTAIN' end,
      reason='LEASE_TIMEOUT',due_at=now_at,lease=null,lease_until=null,updated_at=now_at
      from stale where stale.event_id=x.event_id returning x.event_id,x.state,x.attempts
  )
  update private.push_attempts a set outcome='UNCERTAIN',resolved_at=now_at
    from expired x where x.state='UNCERTAIN' and x.event_id=a.event_id and x.attempts=a.attempt;

  if check_receipt then
    select * into q from private.push_queue x where x.state='RECEIPT' and x.due_at<=now_at
      order by x.due_at,x.event_id limit 1 for update skip locked;
    if not found then return null; end if;
    if q.ticket_at<=now_at-interval '23 hours' then
      update private.push_queue set state='UNCERTAIN',reason='NO_RECEIPT',updated_at=now_at where event_id=q.event_id;
      update private.push_attempts set outcome='NO_RECEIPT',resolved_at=now_at
        where event_id=q.event_id and attempt=q.attempts;
      return jsonb_build_object('skipped',true);
    end if;
    update private.push_queue set state='CHECKING',lease=gen_random_uuid(),lease_until=now_at+interval '60 seconds',
      checks=checks+1,updated_at=now_at where event_id=q.event_id returning lease into ticket_lease;
    return jsonb_build_object('eventId',q.event_id,'lease',ticket_lease,'ticket',q.ticket);
  end if;

  select * into q from private.push_queue x where x.state='READY' and x.due_at<=now_at
    order by x.priority,x.due_at,x.event_id limit 1 for update skip locked;
  if not found then return null; end if;
  select * into e from private.alert_events where id=q.event_id;
  select * into d from private.push_devices x where x.id=q.device_id and x.owner_id=e.recipient_id
    and x.generation=q.generation and private.push_session_active(x);
  ttl:=floor(extract(epoch from q.send_until-clock_timestamp()))::integer;
  reason_text:=case
    when ttl<=0 then 'EXPIRED'
    when d.id is null then 'DEVICE_CHANGED'
    else private.alert_suppression(e) end;
  if reason_text is not null then
    update private.push_queue set state='SUPPRESSED',reason=reason_text,updated_at=now_at where event_id=q.event_id;
    return jsonb_build_object('skipped',true);
  end if;
  select language into message_language from private.accounts where id=e.recipient_id;
  update private.push_queue set state='SENDING',lease=gen_random_uuid(),lease_until=now_at+interval '60 seconds',
    attempts=attempts+1,updated_at=now_at where event_id=q.event_id returning lease into ticket_lease;
  insert into private.push_attempts(event_id,attempt,outcome) values(e.id,q.attempts+1,'SENDING');
  return jsonb_build_object('eventId',e.id,'lease',ticket_lease,'language',message_language,
    'priority',q.priority,'ttl',ttl,'token',d.token);
end $$;

create function private.finish_push(body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  q private.push_queue;
  result text := body->>'result';
  ticket_value text := body->>'ticket';
  now_at timestamptz := clock_timestamp();
  next_at timestamptz;
  next_state text;
begin
  select * into q from private.push_queue x where x.event_id=(body->>'eventId')::uuid
    and x.state in ('SENDING','CHECKING') and x.lease=(body->>'lease')::uuid for update;
  if not found then return jsonb_build_object('recorded',false); end if;
  if result='TICKET' and q.state='SENDING' and ticket_value ~ '^[a-zA-Z0-9_-]{8,160}$' then
    update private.push_attempts set outcome='TICKET',ticket=ticket_value,accepted_at=now_at
      where event_id=q.event_id and attempt=q.attempts;
    update private.push_queue set state='RECEIPT',due_at=now_at+interval '15 minutes',ticket=ticket_value,
      ticket_at=now_at,lease=null,lease_until=null,reason=null,updated_at=now_at,checks=0 where event_id=q.event_id;
  elsif result='PENDING' and q.state='CHECKING' then
    next_at:=now_at+make_interval(mins=>least(60,5*(1<<least(4,q.checks-1))));
    update private.push_queue set state='RECEIPT',due_at=least(next_at,q.ticket_at+interval '23 hours'),
      lease=null,lease_until=null,updated_at=now_at where event_id=q.event_id;
  else
    if result='PROVIDER_ACCEPTED' and q.state='CHECKING' then
      next_state:='PROVIDER_ACCEPTED';
    elsif result='UNCERTAIN' and q.state='SENDING' then
      next_state:='UNCERTAIN';
    elsif result='RATE_LIMIT' then
      next_at:=now_at+make_interval(secs=>least(900,30*(1<<least(5,q.attempts-1))));
      next_state:=case when q.attempts<5 and next_at<q.send_until then 'READY' else 'FAILED' end;
    elsif result in ('REJECTED','DEVICE_GONE','CREDENTIALS','PAYLOAD') then
      next_state:='FAILED';
      if result='DEVICE_GONE' then
        -- A stale receipt must not revoke a newly registered device.
        update private.push_devices d set token=null,generation=gen_random_uuid()
          where d.id=q.device_id and d.generation=q.generation;
      end if;
    else
      perform private.fail('INVALID_INPUT');
    end if;
    update private.push_attempts set outcome=result,resolved_at=now_at
      where event_id=q.event_id and attempt=q.attempts;
    update private.push_queue set state=next_state,reason=result,due_at=coalesce(next_at,now_at),
      lease=null,lease_until=null,updated_at=now_at,
      ticket=case when next_state='READY' then null else ticket end,
      ticket_at=case when next_state='READY' then null else ticket_at end
      where event_id=q.event_id;
  end if;
  return jsonb_build_object('recorded',true);
end $$;

create function gateway.push_service(action text,body jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if action='send' then return private.next_push(false);
  elsif action='receipt' then return private.next_push(true);
  elsif action='finish' then return private.finish_push(body);
  else perform private.fail('UNKNOWN_OPERATION'); end if;
end $$;
create function public.uskoci_push_service(action text,body jsonb) returns jsonb
language sql security invoker set search_path = '' as $$ select gateway.push_service(action,body) $$;
revoke all on function public.uskoci_push_service(text,jsonb),gateway.push_service(text,jsonb)
  from public,anon,authenticated;
grant execute on function public.uskoci_push_service(text,jsonb),gateway.push_service(text,jsonb) to service_role;
notify pgrst,'reload schema';
