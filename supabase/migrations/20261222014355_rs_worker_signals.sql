-- Wake only for existing work. No job, secrets, public endpoint, or clock
-- is provisioned by this migration. The database owner's normal minute pass
-- also recovers quiet periods, worker interruptions and missed notifications.
create table private.rs_worker_routes(
  lane text primary key check(lane in ('push','maintenance')),
  project_ref text not null check(project_ref ~ '^[a-z0-9]{20}$'),
  enabled boolean not null default false,
  pending uuid,
  receipt uuid,
  offered_at timestamptz,
  claimed_at timestamptz,
  settled_at timestamptz,
  retry_at timestamptz not null default '-infinity',
  offered bigint not null default 0,
  started bigint not null default 0,
  succeeded bigint not null default 0,
  failed bigint not null default 0,
  missed bigint not null default 0,
  problem text,
  check(pending is null or receipt is null)
);
alter table private.rs_worker_routes enable row level security;
revoke all on private.rs_worker_routes from public,anon,authenticated,service_role;

-- Never forward a service key or a persistent job credential through pg_net.
-- This public gateway token must belong to this project's anonymous role.
create function private.rs_anon_gateway(token text, project text) returns boolean
language plpgsql immutable set search_path='' as $$
declare part text; claims jsonb;
begin
  if token is null or octet_length(token)>4096
    or token !~ '^[a-zA-Z0-9_-]+[.][a-zA-Z0-9_-]+[.][a-zA-Z0-9_-]+$' then return false; end if;
  part:=translate(split_part(token,'.',2),'-_','+/');
  claims:=convert_from(decode(part||repeat('=',(4-length(part)%4)%4),'base64'),'UTF8')::jsonb;
  return coalesce(claims->>'role'='anon' and claims->>'ref'=project,false);
exception when others then return false;
end $$;

create function private.rs_post_signal(lane text, project text, ticket uuid) returns void
language plpgsql set search_path='' as $$
declare anon_key text; queued bigint;
begin
  if lane not in ('push','maintenance') or project !~ '^[a-z0-9]{20}$' or ticket is null
    then raise exception 'Invalid worker target'; end if;
  select decrypted_secret into strict anon_key from vault.decrypted_secrets where name='uskoci_wake_anon';
  if not private.rs_anon_gateway(anon_key,project) then raise exception 'Invalid gateway'; end if;
  -- The signal contains neither recipients nor event data. pg_net starts
  -- only after COMMIT. A rollback also rolls back the pending ticket.
  select net.http_post(
    url:='https://'||project||'.supabase.co/functions/v1/'||lane,
    headers:=jsonb_build_object('Authorization','Bearer '||anon_key,
      'Content-Type','application/json','x-uskoci-wake',ticket::text),
    body:='{}'::jsonb,timeout_milliseconds:=45000
  ) into queued;
  if queued is null then raise exception 'Worker did not queue'; end if;
end $$;

-- Priority is the send order, but the wake check needs the earliest due time.
create index rs_ready_deadline on private.push_queue(due_at) where state='READY';

create function private.rs_work_due(kind text, at_time timestamptz) returns boolean
language plpgsql stable set search_path='' as $$
begin
  if kind='push' then
    return exists(select from private.push_queue where state='READY' and due_at<=at_time+interval '2 seconds')
        or exists(select from private.push_queue where state='RECEIPT' and due_at<=at_time)
        or exists(select from private.push_queue where state in ('SENDING','CHECKING') and lease_until<=at_time)
        or exists(select from private.push_queue where quiet_since is not null and due_at<=at_time)
        or exists(select from private.push_queue where state='SUPPRESSED' and reason='VISIBLE' and due_at<=at_time);
  elsif kind='maintenance' then
    return exists(select from private.media where state in ('PENDING','READY') and expires_at<=at_time)
        or exists(select from private.media where state='REMOVED' and purged_at is null and purge_after<=at_time)
        or exists(select from private.photo_reviews where phase in ('STARTED','SENT') and retry_at<=at_time)
        or exists(select from private.account_closures where completed_at is null and scrubbed_at is not null
                    and coalesce(auth_next_at,requested_at)<=at_time);
  end if;
  return false;
end $$;

create function private.rs_signal(kind text) returns boolean
language plpgsql set search_path='' set lock_timeout='50ms' as $$
declare route private.rs_worker_routes; at_time timestamptz:=clock_timestamp(); nonce uuid;
begin
  -- The read does not lock. Ineligible notifications and quiet minutes never
  -- touch a row, Vault or pg_net. A slow worker never blocks a chat writer.
  if not exists(select from private.rs_worker_routes r where r.lane=kind and r.enabled and r.retry_at<=at_time)
    or not private.rs_work_due(kind,at_time) then return false; end if;
  select * into route from private.rs_worker_routes r where r.lane=kind and r.enabled and r.retry_at<=at_time
    for update skip locked;
  if not found then return false; end if;
  nonce:=gen_random_uuid();
  begin
    perform private.rs_post_signal(kind,route.project_ref,nonce);
  exception when others then
    update private.rs_worker_routes set failed=failed+1,problem=sqlstate,
        retry_at=at_time+interval '1 minute' where lane=kind;
    return false;
  end;
  update private.rs_worker_routes set pending=nonce,receipt=null,offered_at=at_time,
      offered=offered+1,missed=missed+(pending is not null or receipt is not null)::integer,
      retry_at=at_time+interval '90 seconds' where lane=kind;
  return true;
exception when others then
  raise warning 'worker signal unavailable (%)',sqlstate;
  return false;
end $$;

create function private.rs_alert_added() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if exists(select from inserted_push where state='READY' and due_at<=clock_timestamp()+interval '2 seconds') then
    perform private.rs_signal('push');
  end if;
  return null;
exception when others then
  raise warning 'push signal unavailable (%)',sqlstate;
  return null;
end $$;
create trigger rs_alert_added after insert on private.push_queue
  referencing new table as inserted_push for each statement execute function private.rs_alert_added();

-- Service-only redemption. Bind each signal to a single lane, rotate it on
-- first use, and never accept a late completion for a newer lease.
create function private.rs_worker_gate(operation text, body jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare target text:=body->>'lane'; code uuid; ack uuid; accepted timestamptz:=clock_timestamp();
  previous timestamptz; first_due timestamptz; delay_ms integer:=0;
begin
  if auth.jwt()->>'role' is distinct from 'service_role' or target is null or target not in ('push','maintenance')
    or jsonb_typeof(body) is distinct from 'object' or not coalesce(pg_input_is_valid(body->>'ticket','uuid'),false)
    then return 'false'::jsonb; end if;
  code:=(body->>'ticket')::uuid;
  if operation='take_signal' and body-'lane'-'ticket'='{}'::jsonb then
    update private.rs_worker_routes set pending=null,claimed_at=accepted,started=started+1,receipt=gen_random_uuid(),
        retry_at=accepted+interval '90 seconds'
      where lane=target and enabled and pending=code and offered_at>accepted-interval '45 seconds'
      returning receipt,settled_at into ack,previous;
    if ack is null then return 'false'::jsonb; end if;
    if target='push' then
      -- Chats coalesce for two seconds. Sleep at the edge, never inside
      -- the user's transaction. SQL still checks eligibility at send time.
      select min(due_at) into first_due from private.push_queue
        where state='READY' and due_at<=accepted+interval '2 seconds';
      delay_ms:=least(2100,greatest(0,ceil(extract(epoch from
        (greatest(first_due+interval '30 ms',previous+interval '1 second',accepted)-accepted))*1000)::int));
    end if;
    return jsonb_build_object('receipt',ack,'delayMs',delay_ms);
  elsif operation='settle_signal' and body-'lane'-'ticket'-'ok'='{}'::jsonb
      and jsonb_typeof(body->'ok')='boolean' then
    update private.rs_worker_routes set receipt=null,settled_at=accepted,
      succeeded=succeeded+case when body->'ok'='true' then 1 else 0 end,
      failed=failed+case when body->'ok'='true' then 0 else 1 end,
      problem=case when body->'ok'='true' then null else 'TRANSPORT' end,
      retry_at=accepted+case when body->'ok'='true' then interval '0 seconds' else interval '1 minute' end
      where lane=target and receipt=code and retry_at>accepted returning claimed_at into previous;
    if not found then return 'false'::jsonb; end if;
    -- A newer arrival may have occurred after the worker's last check.
    -- Only a fresh deadline can continue this handoff. Older backlog,
    -- quiet hours and failures rely on the normal minute recovery.
    if target='push' and body->'ok'='true' and exists(
      select from private.push_queue where state='READY' and due_at>previous
        and due_at<=accepted+interval '2 seconds') then
      perform private.rs_signal('push');
    end if;
    return 'true'::jsonb;
  end if;
  return 'false'::jsonb;
end $$;
revoke all on function private.rs_anon_gateway(text,text),private.rs_post_signal(text,text,uuid),
  private.rs_work_due(text,timestamptz),private.rs_signal(text),private.rs_alert_added(),
  private.rs_worker_gate(text,jsonb) from public,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION gateway.maintenance(action text, body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
 SET lock_timeout TO '800ms'
AS $function$
declare
  summary jsonb;
  matches integer;
  reminders integer;
  windows integer;
  observed timestamptz;
  candidate private.account_closures;
begin
  if action in ('take_signal','settle_signal') then return private.rs_worker_gate(action,body); end if;
  if action='auth_ready' then
    if jsonb_typeof(body) is distinct from 'object' or not (body ?& array['userId','requestId'])
      or (body-'userId'-'requestId')<>'{}'::jsonb
      or not coalesce(pg_input_is_valid(body->>'userId','uuid'),false)
      or not coalesce(pg_input_is_valid(body->>'requestId','uuid'),false) then return 'false'::jsonb; end if;
    -- Nikad ne prihvatati broj iz account.close umesto broja rezervacije.
    -- Uspešan ili odbijen pokušaj troši samo tačno tu rezervaciju.
    select q.* into candidate from private.account_closures q
      where q.user_id=(body->>'userId')::uuid and q.auth_ticket=(body->>'requestId')::uuid
        and q.completed_at is null for update;
    if not found then return 'false'::jsonb; end if;
    update private.account_closures set auth_ticket=null,auth_until=null where id=candidate.id;
    if candidate.auth_until<=clock_timestamp()
      or not coalesce(private.account_auth_ready(candidate.user_id,candidate.id),false)
      then return 'false'::jsonb; end if;
    return to_jsonb(candidate.auth_until>clock_timestamp());
  end if;
  if body is distinct from '{}'::jsonb then perform private.fail('INVALID_INPUT'); end if;
  if action='auth_work' then
    observed:=clock_timestamp();
    -- Najstarije dospelo mesto, bez čekanja na drugi prolaz. Pokušaji po nalogu
    -- dobijaju razmak od 1, 2, 4, 8 i najviše 16 minuta čak i ako se odgovor izgubi.
    with due as materialized (
      select a.request_id as id, a.n from private.account_auth_work(10) with ordinality a(user_id,request_id,n)
    ), claimed as (
      update private.account_closures q
        set auth_ticket=gen_random_uuid(),auth_until=observed+interval '30 seconds',
            auth_next_at=observed+interval '1 minute'*(1 << q.auth_round),
            auth_round=least(q.auth_round+1,4)
        from due where q.id=due.id
        returning q.user_id,q.auth_ticket,due.n
    )
    select coalesce(jsonb_agg(jsonb_build_object('userId',a.user_id,'requestId',a.auth_ticket)
      order by a.n),'[]'::jsonb) into summary from claimed a;
    return summary;
  elsif action='housekeeping' then
    perform private.geo_purge();
    return private.account_housekeeping(50);
  elsif action='tick' then
    if not pg_try_advisory_xact_lock(524007,1) then return '{"busy":true}'::jsonb; end if;
    perform private.geo_purge();
    summary:=private.advance_work();
    windows:=private.close_review_windows();
    reminders:=private.dispatch_reminders(100);
    matches:=private.dispatch_matches(100);
    summary:=summary||jsonb_build_object('busy',false,'reviews',windows,'reminders',reminders,
      'matches',matches,'accounts',private.account_housekeeping(50));
    if exists(select from private.markets where id='RS' and state in ('TRIAL','LIVE')) then
      begin
        summary:=summary||jsonb_build_object('retention',private.rs_maintenance_pass());
      exception when others then
        -- Protect the time-critical work even if the health row is unavailable.
        raise warning 'retention unavailable (%)',sqlstate;
        summary:=summary||'{"retention":{"unavailable":true}}'::jsonb;
      end;
      perform private.rs_signal('push');
      perform private.rs_signal('maintenance');
    end if;
    return summary;
  else perform private.fail('UNKNOWN_OPERATION'); end if;
end $function$;
