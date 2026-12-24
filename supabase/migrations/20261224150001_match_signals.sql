-- A tasks revision already refreshes home, search, the inbox and unread
-- counts. Share it only with the notification for this exact publication.
-- The fifth parameter keeps its historical name and signature. It identifies
-- the following revision's thread or task, never an unrelated notification.
create or replace function private.notify(recipient uuid,kind text,data jsonb,dedupe_key text,following_chat uuid) returns uuid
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
  if following_chat is null or following_chat::text is distinct from
    (case kind when 'MESSAGE' then data->>'threadId' when 'TASK_MATCH' then data->>'taskId' end) then
    perform private.signal(recipient,'alerts',e.id);
  end if;
  return e.id;
end $$;

-- The caller locks this match. Keep both the persisted event and the task
-- signal in that transaction, including the existing skip-locked path.
create or replace function private.dispatch_locked_match(m private.publication_matches) returns boolean
language plpgsql set search_path = '' as $$
declare j private.jobs;
begin
  if m.processed_at is not null then return false; end if;
  select * into j from private.jobs where id=m.job_id;
  if private.allowed(m.user_id) and private.allowed(j.owner_id) and private.fits_job(m.user_id,j)
    and exists(select from private.preferences p where p.user_id=m.user_id and p.tasks)
    and not exists(select from private.applications a where a.job_id=j.id and a.worker_id=m.user_id)
    and (j.time_kind<>'FIXED_WINDOW' or not private.conflict(m.user_id,j.starts_at,j.ends_at))
  then
    -- Two publishers may need each other's signal row. A busy recipient
    -- stays pending rather than delaying either transaction.
    perform 1 from public.changes c where c.user_id=m.user_id for no key update skip locked;
    if not found and exists(select from public.changes c where c.user_id=m.user_id) then
      return false;
    end if;
    -- The transport may deliver later, including after quiet hours.
    -- Never let its TTL outlive the application window. Flexible jobs
    -- without a deadline retain the ordinary delivery window.
    perform private.notify(m.user_id,'TASK_MATCH',jsonb_strip_nulls(jsonb_build_object(
      'actorId',j.owner_id,'taskId',j.id,'expiresAt',case when isfinite(j.closes_at) then j.closes_at end)),
      'match:'||j.id,j.id);
    perform private.signal(m.user_id,'tasks',j.id);
  end if;
  update private.publication_matches set processed_at=clock_timestamp()
    where job_id=m.job_id and user_id=m.user_id;
  return true;
end $$;
