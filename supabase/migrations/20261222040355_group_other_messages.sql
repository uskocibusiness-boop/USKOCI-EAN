-- Before inserting a message, only earlier events can share its delivery.
-- Skip the new event before checking the visibility of previous messages.
create or replace function private.group_push() returns trigger language plpgsql set search_path = '' as $$
declare item private.alert_events; old_job private.push_queue; target private.push_devices;
begin
  select * into item from private.alert_events e where e.id=new.event_id;
  if item.kind<>'MESSAGE' or (new.state<>'READY' and new.reason is distinct from 'VISIBLE') then return new; end if;
  if new.reason='VISIBLE' then
    select * into target from private.push_devices d where d.owner_id=item.recipient_id
      and d.token is not null and private.push_session_active(d)
      order by d.registered_at desc,d.id limit 1;
    if not found then new.reason:='NO_DEVICE'; return new; end if;
    new.device_id:=target.id;
    new.generation:=target.generation;
  end if;
  for old_job in select q.* from private.push_queue q join private.alert_events e on e.id=q.event_id
      where e.recipient_id=item.recipient_id and e.message_group=item.message_group
        and e.id<>new.event_id
        and e.kind='MESSAGE' and e.read_at is null and private.alert_visible(e)
        and (q.state in ('READY','SENDING','RECEIPT','CHECKING','PROVIDER_ACCEPTED','UNCERTAIN')
          or (q.state='SUPPRESSED' and q.reason='VISIBLE'))
      order by q.event_id for update of q
  loop
    if old_job.state in ('READY','SUPPRESSED') then
      -- Follow the latest authorized target without pushing back the original
      -- grace window or bypassing an explicit rate-limit backoff.
      new.due_at:=case when old_job.attempts>0 then greatest(new.due_at,old_job.due_at)
        else least(new.due_at,old_job.due_at) end;
      update private.push_queue q set state='SUPPRESSED',reason='GROUPED',updated_at=clock_timestamp()
        where q.event_id=old_job.event_id;
    else
      new.state:='SUPPRESSED';
      new.reason:='GROUPED';
    end if;
  end loop;
  return new;
end $$;
