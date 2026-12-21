-- Only new deliveries eligible for deferral carry this marker. Keep previous
-- suppressions final, including historical QUIET rows with unknown permission.
alter table private.push_queue add column quiet_since timestamptz;
create index push_quiet_due on private.push_queue(due_at,quiet_since desc,event_id)
  where quiet_since is not null;
create index push_quiet_device on private.push_queue(device_id,generation)
  where quiet_since is not null;

create function private.quiet_end(moment timestamptz,zone_key text,starts time,ends time)
returns timestamptz language plpgsql stable strict set search_path = '' as $$
declare
  local_at timestamp:=moment at time zone zone_key;
  boundary timestamp;
  deadline timestamptz;
begin
  if not (case when starts<ends then local_at::time>=starts and local_at::time<ends
               else local_at::time>=starts or local_at::time<ends end) then return null; end if;
  boundary:=local_at::date+ends;
  if starts>ends and local_at::time>=starts then boundary:=boundary+interval '1 day'; end if;
  -- In Belgrade the spring transition skips the entire 02:00 hour.
  -- A repeated autumn hour resolves to the later occurrence.
  deadline:=boundary at time zone zone_key;
  if (deadline at time zone zone_key)>boundary then
    deadline:=date_trunc('hour',deadline at time zone zone_key) at time zone zone_key;
  end if;
  return deadline;
end $$;

create function private.delivery_window(kind text) returns interval
language sql immutable set search_path = '' as $$
  select case $1 when 'SELECTION' then interval '6 hours' when 'MESSAGE' then interval '2 hours'
    else interval '1 hour' end
$$;

-- The inbox event is already present in notify's transaction. This trigger
-- affects only the optional phone delivery, also when quiet hours first apply
-- at lease time (including a previously refused, rate-limited attempt).
create function private.defer_quiet_push() returns trigger language plpgsql set search_path = '' as $$
declare item private.alert_events; resumes timestamptz;
begin
  select * into strict item from private.alert_events e where e.id=new.event_id;
  if tg_op='INSERT' then
    select d.id,d.generation into new.device_id,new.generation from private.push_devices d
      where d.owner_id=item.recipient_id and d.token is not null and private.push_session_active(d)
      order by d.registered_at desc,d.id limit 1;
  end if;
  if new.device_id is null or new.generation is null then return new; end if;
  select private.quiet_end(now(),m.zone,p.quiet_from,p.quiet_until) into resumes
    from private.preferences p join private.accounts a on a.id=p.user_id
      join private.markets m on m.id=a.market where p.user_id=item.recipient_id;
  if resumes is null then return new; end if;
  new.quiet_since:=item.created_at;
  new.due_at:=greatest(new.due_at,resumes);
  new.send_until:=least(item.expires_at,resumes+private.delivery_window(item.kind));
  return new;
end $$;
create trigger defer_quiet_push before insert or update of reason on private.push_queue
  for each row when (new.state='SUPPRESSED' and new.reason='QUIET')
  execute function private.defer_quiet_push();

-- A shorter or longer interval applies to existing waits. Disabling a
-- category permanently drops the held target, even if re-enabled later.
create function private.reschedule_quiet_push() returns trigger language plpgsql set search_path = '' as $$
declare
  changed boolean:=(old.quiet_from,old.quiet_until) is distinct from (new.quiet_from,new.quiet_until);
  resumes timestamptz;
begin
  if changed then
    select private.quiet_end(now(),m.zone,new.quiet_from,new.quiet_until) into resumes
      from private.accounts a join private.markets m on m.id=a.market where a.id=new.user_id;
  end if;
  resumes:=coalesce(resumes,now());
  with affected as (
    select e.id,e.kind,e.created_at,e.expires_at,case
      when e.kind='TASK_MATCH' then new.tasks
      when e.kind='REMINDER' then new.reminders
      when e.kind in ('MESSAGE','SUPPORT','ACCOUNT') then new.messages
      else new.agreements end as enabled
    from private.push_devices d
      join private.push_queue h on h.device_id=d.id and h.generation=d.generation
      join private.alert_events e on e.id=h.event_id
    where d.owner_id=new.user_id and d.token is not null and e.recipient_id=new.user_id
      and h.quiet_since is not null and h.send_until>now()
  )
  update private.push_queue q set
    quiet_since=case when e.enabled then q.quiet_since end,
    device_id=case when e.enabled then q.device_id end,
    generation=case when e.enabled then q.generation end,
    due_at=case when e.kind='MESSAGE' then greatest(resumes,e.created_at+interval '2 seconds') else resumes end,
    send_until=least(e.expires_at,resumes+private.delivery_window(e.kind)),updated_at=clock_timestamp()
    from affected e where q.event_id=e.id and q.quiet_since is not null and (changed or not e.enabled);
  return null;
end $$;
create trigger reschedule_quiet_push after update on private.preferences
  for each row when ((old.quiet_from,old.quiet_until,old.tasks,old.reminders,old.messages,old.agreements)
    is distinct from (new.quiet_from,new.quiet_until,new.tasks,new.reminders,new.messages,new.agreements))
  execute function private.reschedule_quiet_push();

-- Across a long quiet interval, one audible message per recipient and
-- conversation can represent several normal 45-second inbox groups. Do not
-- hide an older unread message behind one that is no longer accessible.
create function private.newer_chat_push(item private.alert_events) returns boolean
language sql stable set search_path = '' as $$
  select exists(
    select from private.alert_events e join private.push_queue q on q.event_id=e.id
      join private.push_devices d on d.id=q.device_id and d.generation=q.generation
    where e.recipient_id=item.recipient_id and e.kind='MESSAGE' and e.read_at is null
      and e.data->>'threadId'=item.data->>'threadId' and (e.created_at,e.id)>(item.created_at,item.id)
      and d.owner_id=e.recipient_id and q.send_until>now() and private.push_session_active(d)
      and (q.quiet_since is not null or (q.state='SUPPRESSED' and q.reason='VISIBLE')
        or q.state in ('READY','SENDING','RECEIPT','CHECKING','PROVIDER_ACCEPTED','UNCERTAIN'))
      and private.alert_visible(e))
$$;

-- The existing send pass already calls this function before leasing one
-- delivery. Keep presence work independent of the morning backlog.
alter function private.reconsider_messages() rename to reconsider_visible;
create function private.reconsider_messages() returns void language plpgsql set search_path = '' as $$
declare q private.push_queue; item private.alert_events; held text;
begin
  perform private.reconsider_visible();
  for q in select p.* from private.push_queue p where p.quiet_since is not null
      and p.due_at<=now() order by p.due_at,p.quiet_since desc,p.event_id limit 25 for update skip locked
  loop
    select * into strict item from private.alert_events e where e.id=q.event_id;
    held:=case
      when q.send_until<=clock_timestamp() then 'EXPIRED'
      when not exists(select from private.push_devices d where d.id=q.device_id and d.owner_id=item.recipient_id
        and d.generation=q.generation and private.push_session_active(d)) then 'DEVICE_CHANGED'
      else private.alert_suppression(item) end;
    if item.kind='MESSAGE' and (held is null or held='VISIBLE') and private.newer_chat_push(item)
      then held:='GROUPED'; end if;
    update private.push_queue p set quiet_since=null,reason=held,
      state=case when held is null then 'READY' else 'SUPPRESSED' end,
      due_at=case when held='VISIBLE' then least(p.send_until,clock_timestamp()+interval '20 seconds')
        else now() end,updated_at=clock_timestamp() where p.event_id=q.event_id;
  end loop;
end $$;
