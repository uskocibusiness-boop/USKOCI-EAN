-- Re-evaluate short-lived actions separately from historical inbox access.
-- A selected worker retains the agreement after the application window closes.
create function private.alert_push_relevant(e private.alert_events) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  if e.kind in ('APPLICATION','OFFER') then
    return exists(select from private.applications a join private.jobs j on j.id=a.job_id
      where a.id=(e.data->>'applicationId')::uuid and j.id=(e.data->>'taskId')::uuid
        and j.state not in ('CANCELLED','FINISHED') and j.closes_at>now()
        and ((a.state='PENDING' and e.recipient_id=j.owner_id and private.is_open(j))
          or (a.state='DECLINED' and e.recipient_id=a.worker_id)));
  elsif e.kind='SELECTION' then
    return exists(select from private.agreements g join private.jobs j on j.id=g.job_id
      where g.id=(e.data->>'agreementId')::uuid and e.recipient_id=g.worker_id and g.state='ACTIVE'
        and j.state not in ('CANCELLED','FINISHED'));
  elsif e.kind='TASK_MATCH' then
    return exists(select from private.jobs j where j.id=(e.data->>'taskId')::uuid and private.is_open(j)
      and (j.time_kind<>'FIXED_WINDOW' or not private.conflict(e.recipient_id,j.starts_at,j.ends_at)));
  end if;
  return true;
end $$;

create or replace function private.alert_suppression(e private.alert_events) returns text
language plpgsql stable set search_path = '' as $$
declare pref private.preferences; local_time time; enabled boolean;
begin
  if e.read_at is not null then return 'ALREADY_READ'; end if;
  if not private.alert_visible(e) or not private.alert_push_relevant(e) then return 'UNAVAILABLE'; end if;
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
