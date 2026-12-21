-- The installation secret authorizes a normal account switch. A provider
-- token alone does not prove which installation currently owns that route.
alter table private.push_devices add column assignment_blocked boolean not null default false;

create or replace function private.push_session_active(d private.push_devices) returns boolean
language sql stable set search_path = '' as $$
  select not (d).assignment_blocked and (d).token is not null and exists (
    select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=(d).session_id and s.user_id=(d).owner_id and (s.not_after is null or s.not_after>now())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now()))
$$;

-- The existing public write RPC persists the result. A conflict must commit
-- the suspension instead of throwing and rolling it back.
create or replace function private.write_event(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  item private.alert_events;
  secret_hash bytea;
  sid uuid := (auth.jwt()->>'session_id')::uuid;
  token_value text := body->>'token';
  bound private.push_devices;
begin
  perform private.check_account(actor);
  if op in ('alerts.register','alerts.unregister') then
    if jsonb_typeof(body->'installationKey') is distinct from 'string'
       or body->>'installationKey' !~ '^[0-9a-f]{64}$' then perform private.fail('INVALID_INPUT'); end if;
    secret_hash:=extensions.digest(body->>'installationKey','sha256');
    perform pg_advisory_xact_lock(hashtextextended(body->>'installationKey',811));
    if op='alerts.register' then
      if jsonb_typeof(body->'token') is distinct from 'string'
         or token_value !~ '^Expo(nent)?PushToken\[[a-zA-Z0-9_-]{12,180}\]$'
        then perform private.fail('INVALID_INPUT'); end if;
      -- Also protect an unseen destination, where no row exists yet.
      perform pg_advisory_xact_lock(hashtextextended(token_value,812));
    end if;
    perform from auth.sessions s where s.id=sid and s.user_id=actor
      and (s.not_after is null or s.not_after>now()) for key share;
    if not found then perform private.fail('INVALID_INPUT'); end if;
    if op='alerts.register' then
      -- A rotation can touch two existing rows. Lock in the same order even
      -- when two installations simultaneously report each other's tokens.
      perform from private.push_devices d where d.installation_hash=secret_hash or d.token=token_value
        order by d.id for update;
      if exists(select from private.push_devices d where d.token=token_value
          and (d.installation_hash<>secret_hash or d.assignment_blocked)) then
        -- Retain the unique token, invalidate all earlier leases and never
        -- move the previous owner's history, preferences or preview. Also
        -- retire a stale destination on the installation reporting rotation.
        update private.push_devices d set assignment_blocked=true,preview='SUMMARY',generation=gen_random_uuid()
          where (d.token=token_value or d.installation_hash=secret_hash) and not d.assignment_blocked;
        return '{"enabled":false,"error":"DEVICE_UNAVAILABLE"}'::jsonb;
      end if;
      insert into private.push_devices as old(owner_id,session_id,installation_hash,token)
        values(actor,sid,secret_hash,token_value)
        on conflict (installation_hash) do update set owner_id=actor,session_id=sid,token=token_value,
          registered_at=clock_timestamp(),assignment_blocked=false,
          generation=case when old.owner_id=actor and old.session_id=sid and old.token=token_value
                          then old.generation else gen_random_uuid() end
        returning * into bound;
      if not private.push_session_active(bound) then perform private.fail('UNAVAILABLE'); end if;
    else
      delete from private.push_devices d where d.owner_id=actor and d.session_id=sid
        and d.installation_hash=secret_hash;
    end if;
    return jsonb_build_object('id',actor,'enabled',op='alerts.register');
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

-- The mobile client checks its own key as well as its account and session.
-- Keep the session-only result for clients which predate keyed readback.
create or replace function private.read_alerts(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  item private.alert_events; level text; result jsonb;
  sid uuid:=(auth.jwt()->>'session_id')::uuid;
  cursor_id uuid:=(body->>'before')::uuid;
  through_id uuid:=(body->>'through')::uuid;
  cursor_at timestamptz; through_at timestamptz;
  page_size integer:=greatest(1,least(coalesce((body->>'limit')::integer,30),50));
  rows jsonb; unread integer;
  requested_hash bytea;
begin
  perform private.check_account(actor);
  if op='alerts.device' then
    if body?'installationKey' then
      if jsonb_typeof(body->'installationKey') is distinct from 'string'
         or body->>'installationKey' !~ '^[0-9a-f]{64}$' then perform private.fail('INVALID_INPUT'); end if;
      requested_hash:=extensions.digest(body->>'installationKey','sha256');
    end if;
    select d.preview into level from private.push_devices d where d.owner_id=actor and d.session_id=sid
      and (requested_hash is null or d.installation_hash=requested_hash)
      and private.push_session_active(d) order by d.registered_at desc,d.id limit 1;
    return jsonb_build_object('enabled',level is not null,'preview',coalesce(level,'SUMMARY'));
  elsif op='alerts.open' then
    result:=private.read_event(actor,op,body);
    select * into strict item from private.alert_events e where e.id=(result->>'id')::uuid and e.recipient_id=actor;
    return result||jsonb_build_object('present',private.alert_suppression(item) is null and exists(
      select from private.push_queue q join private.push_devices d on d.id=q.device_id and d.generation=q.generation
      where q.event_id=item.id and q.send_until>now() and q.state in
        ('SENDING','RECEIPT','CHECKING','PROVIDER_ACCEPTED','UNCERTAIN')
        and d.owner_id=actor and d.session_id=sid and private.push_session_active(d)));
  elsif op in ('alerts.unread','alerts.list') then
    select count(*) into unread from (select from private.alert_events e where e.recipient_id=actor
      and e.read_at is null and private.alert_visible(e) and private.alert_head(e,null,null,true) limit 100) n;
    if op='alerts.unread' then return jsonb_build_object('unread',unread); end if;
    if cursor_id is not null then
      select e.created_at into cursor_at from private.alert_events e where e.id=cursor_id and e.recipient_id=actor;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    end if;
    if through_id is not null then
      select e.created_at into through_at from private.alert_events e where e.id=through_id and e.recipient_id=actor;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    else
      select e.created_at,e.id into through_at,through_id from private.alert_events e
        where e.recipient_id=actor and private.alert_visible(e) order by e.created_at desc,e.id desc limit 1;
    end if;
    select coalesce(jsonb_agg(private.alert_row(x.item) order by x.created_at desc,x.id desc),'[]') into rows
      from (select e as item,e.id,e.created_at from private.alert_events e
        where e.recipient_id=actor and (e.created_at,e.id)<=(through_at,through_id)
          and (cursor_id is null or (e.created_at,e.id)<(cursor_at,cursor_id))
          and private.alert_visible(e) and private.alert_head(e,through_at,through_id,false)
        order by e.created_at desc,e.id desc limit (page_size+1)) x;
    return jsonb_build_object('items',rows-page_size,'through',through_id,
      'hasMore',jsonb_array_length(rows)>page_size,'unread',unread);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;
