-- A participant can mark one private period and note per agreement.
-- No event, update or invitation is ever sent to the other participant.
create table private.schedule_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references private.accounts on delete cascade,
  agreement_id uuid not null references private.agreements on delete cascade,
  local_date date not null,
  zone text not null,
  starts_at timestamptz,
  ends_at timestamptz,
  note text check (char_length(note) between 1 and 1000),
  remind_at timestamptz,
  processed_at timestamptz,
  notified_at timestamptz,
  version integer not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(user_id,agreement_id),
  check (starts_at is null or (starts_at at time zone zone)::date=local_date),
  check (ends_at is null or (starts_at is not null and ends_at>starts_at)),
  check (remind_at is null or (starts_at is not null and remind_at<=starts_at)),
  check (processed_at is null or remind_at is not null),
  check (notified_at is null or processed_at is not null)
);
create index schedule_by_agreement on private.schedule_entries(agreement_id);
create index schedule_due on private.schedule_entries(remind_at,id)
  where remind_at is not null and processed_at is null;
alter table private.schedule_entries enable row level security;
revoke all on private.schedule_entries from public,anon,authenticated,service_role;

-- Calendar days are civil days in the job's zone. An exclusive end at
-- midnight does not claim the next day, including across a clock change.
create function private.schedule_windows(actor uuid)
returns table(agreement_id uuid,fixed_days daterange,personal_days daterange,current_agreement boolean,
  fixed_at timestamptz,personal_at timestamptz,agreed_at timestamptz)
language sql stable set search_path = '' as $$
  select g.id,
    case when g.state<>'CANCELLED' and j.time_kind='FIXED_WINDOW' and g.starts_at<g.ends_at
      then daterange((g.starts_at at time zone j.zone)::date,
        ((g.ends_at-interval '1 microsecond') at time zone j.zone)::date,'[]') end,
    case when e.id is not null then daterange(e.local_date,
      coalesce(((e.ends_at-interval '1 microsecond') at time zone e.zone)::date,e.local_date),'[]') end,
    g.state not in ('DONE','CANCELLED'),g.starts_at,
    coalesce(e.starts_at,e.local_date::timestamp at time zone e.zone),g.agreed_at
  from private.agreements g
    join private.jobs j on j.id=g.job_id
    left join private.schedule_entries e on e.agreement_id=g.id and e.user_id=actor
  where actor in (g.owner_id,g.worker_id)
$$;

-- Start from the same access-controlled view as the agreement. Keep exact
-- addresses, media, negotiation history and private notes of others out.
create function private.schedule_item(actor uuid,g private.agreements,j private.jobs,e private.schedule_entries)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
  v jsonb:=private.agreement_view(actor,g,j);
  fixed boolean:=g.state<>'CANCELLED' and j.time_kind='FIXED_WINDOW' and g.starts_at<g.ends_at;
begin
  return jsonb_build_object('id',g.id,'version',g.version,'state',g.state,'owner',v->'owner',
    'restricted',v->'restricted','title',v#>>'{task,title}','person',v#>>'{person,name}','zone',j.zone,
    'startsAt',case when fixed then g.starts_at end,'endsAt',case when fixed then g.ends_at end,
    'entry',case when e.user_id=actor and e.agreement_id=g.id then jsonb_build_object(
      'id',e.id,'version',e.version,'date',e.local_date,'note',e.note,
      'startsAt',e.starts_at,'endsAt',e.ends_at,'remindAt',e.remind_at,
      'processedAt',e.processed_at,'notifiedAt',e.notified_at) end);
end $$;

create function private.read_schedule(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  chosen date;
  scope text:=coalesce(body->>'scope','DAY');
  cutoff timestamptz:=(body->>'after')::timestamptz;
  last_id uuid:=(body->>'afterId')::uuid;
  page integer:=greatest(1,least(25,coalesce((body->>'limit')::integer,25)));
  answer jsonb;
begin
  if op='schedule.get' then
    select private.schedule_item(actor,g,j,e) into answer from private.agreements g
      join private.jobs j on j.id=g.job_id
      left join private.schedule_entries e on e.agreement_id=g.id and e.user_id=actor
      where g.id=(body->>'agreementId')::uuid and actor in (g.owner_id,g.worker_id);
    if not found then perform private.fail('UNAVAILABLE'); end if;
    return answer;
  end if;
  if op='schedule.days' or (op='schedule.list' and scope='DAY') then
    if coalesce(body->>'date','') !~ '^[1-9][0-9]{3}-[0-9]{2}-[0-9]{2}$'
      then perform private.fail('INVALID_INPUT'); end if;
    chosen:=(body->>'date')::date;
  end if;
  if op='schedule.days' then
    -- Six full weeks fit every Gregorian calendar month. Return counts only.
    return (with windows as materialized (select * from private.schedule_windows(actor)),
      days as (select chosen+n d from generate_series(0,41) n),
      marks as (
        select d,count(*) filter(where fixed_days @> d) fixed,
          count(*) filter(where personal_days @> d) personal
        from windows w join days on fixed_days @> d or personal_days @> d group by d)
      select jsonb_build_object('days',coalesce((select jsonb_object_agg(to_char(d,'YYYY-MM-DD'),
        jsonb_build_object('fixed',fixed,'personal',personal)) from marks),'{}'),
        'flexible',(select count(*) from windows where current_agreement and fixed_days is null)));
  elsif op='schedule.list' then
    if scope not in ('DAY','FLEXIBLE','ACTIVE') or (cutoff is null)<>(last_id is null)
      then perform private.fail('INVALID_INPUT'); end if;
    return (with candidates as (
        select w.agreement_id,case when scope='DAY' then
          least(case when w.fixed_days @> chosen then w.fixed_at end,
                case when w.personal_days @> chosen then w.personal_at end)
          else w.agreed_at end sorted
        from private.schedule_windows(actor) w
        where case scope when 'DAY' then w.fixed_days @> chosen or w.personal_days @> chosen
          when 'FLEXIBLE' then w.current_agreement and w.fixed_days is null
          else w.current_agreement end),
      part as (select * from candidates where cutoff is null or (sorted,agreement_id)>(cutoff,last_id)
        order by sorted,agreement_id limit page)
      select coalesce(jsonb_agg(private.schedule_item(actor,g,j,e)||jsonb_build_object('cursor',p.sorted)
        order by p.sorted,p.agreement_id),'[]')
      from part p join private.agreements g on g.id=p.agreement_id
        join private.jobs j on j.id=g.job_id
        left join private.schedule_entries e on e.agreement_id=g.id and e.user_id=actor);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

-- Requiring both wall time and its chosen UTC instant rejects a spring gap,
-- and lets the user explicitly choose either occurrence of a repeated hour.
create function private.schedule_instant(day_text text,clock_text text,utc_text text,zone text)
returns timestamptz language plpgsql stable set search_path = '' as $$
declare stamp timestamptz;
begin
  if coalesce(day_text,'') !~ '^[1-9][0-9]{3}-[0-9]{2}-[0-9]{2}$'
    or coalesce(clock_text,'') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
    or coalesce(utc_text,'') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T([01][0-9]|2[0-3]):[0-5][0-9]:00([.]000)?Z$'
    then perform private.fail('INVALID_INPUT'); end if;
  stamp:=utc_text::timestamptz;
  if to_char(stamp at time zone zone,'YYYY-MM-DD HH24:MI')<>day_text||' '||clock_text
    then perform private.fail('INVALID_LOCAL_TIME'); end if;
  return stamp;
end $$;

create function private.write_schedule(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  g private.agreements;
  prior private.schedule_entries;
  saved private.schedule_entries;
  work_zone text;
  chosen date;
  start_at timestamptz;
  end_at timestamptz;
  minutes integer;
  reminder timestamptz;
  memo text;
begin
  if op not in ('schedule.save','schedule.remove') then perform private.fail('UNKNOWN_OPERATION'); end if;
  select * into g from private.agreements x where x.id=(body->>'agreementId')::uuid
    and actor in (x.owner_id,x.worker_id) for share;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  select * into prior from private.schedule_entries e
    where e.user_id=actor and e.agreement_id=g.id for update;
  if (body->>'id')::uuid is distinct from prior.id
    or (body->>'version')::integer is distinct from coalesce(prior.version,0)
    then perform private.fail('STALE'); end if;
  if op='schedule.remove' then
    if prior.id is null or body->'confirm' is distinct from 'true'::jsonb or
      body-array['id','version','agreementId','confirm']<>'{}'
      then perform private.fail('INVALID_INPUT'); end if;
    delete from private.schedule_entries where id=prior.id and user_id=actor returning * into saved;
  else
    if g.state in ('CANCELLED','DONE') then perform private.fail('UNAVAILABLE'); end if;
    if (body->>'agreementVersion')::integer is distinct from g.version then perform private.fail('STALE'); end if;
    if body-array['id','version','agreementId','agreementVersion','date','time','startsAt','endDate',
      'endTime','endsAt','note','reminderMinutes']<>'{}'
      or coalesce(body->>'date','') !~ '^[1-9][0-9]{3}-[0-9]{2}-[0-9]{2}$'
      or jsonb_typeof(body->'note') not in ('string','null')
      then perform private.fail('INVALID_INPUT'); end if;
    chosen:=(body->>'date')::date;
    memo:=nullif(btrim(body->>'note',E' \t\r\n'),'');
    if char_length(memo)>1000 then perform private.fail('INVALID_INPUT'); end if;
    select zone into work_zone from private.jobs where id=g.job_id;
    if body->>'time' is not null or body->>'startsAt' is not null then
      start_at:=private.schedule_instant(body->>'date',body->>'time',body->>'startsAt',work_zone);
    end if;
    if body->>'endDate' is not null or body->>'endTime' is not null or body->>'endsAt' is not null then
      end_at:=private.schedule_instant(body->>'endDate',body->>'endTime',body->>'endsAt',work_zone);
      if start_at is null or end_at<=start_at then perform private.fail('INVALID_INPUT'); end if;
    end if;
    if body->>'reminderMinutes' is not null then
      minutes:=(body->>'reminderMinutes')::integer;
      if start_at is null or minutes not in (0,15,60,1440) then perform private.fail('INVALID_INPUT'); end if;
      reminder:=start_at-make_interval(mins=>minutes);
      if reminder is distinct from prior.remind_at and reminder<=clock_timestamp()
        then perform private.fail('REMINDER_PAST'); end if;
    end if;
    if prior.id is null then
      insert into private.schedule_entries(user_id,agreement_id,local_date,zone,starts_at,ends_at,note,remind_at)
        values(actor,g.id,chosen,work_zone,start_at,end_at,memo,reminder)
        on conflict(user_id,agreement_id) do nothing returning * into saved;
      if not found then perform private.fail('STALE'); end if;
    else
      update private.schedule_entries e set local_date=chosen,zone=work_zone,starts_at=start_at,
        ends_at=end_at,note=memo,remind_at=reminder,
        processed_at=case when reminder=prior.remind_at then prior.processed_at end,
        notified_at=case when reminder=prior.remind_at then prior.notified_at end,
        version=e.version+1,updated_at=clock_timestamp()
        where e.id=prior.id and e.user_id=actor returning * into saved;
    end if;
  end if;
  if prior.notified_at is not null and (op='schedule.remove' or reminder is distinct from prior.remind_at) then
    -- Visibility and delivery both recheck expiry. Retire an already queued
    -- notification when the owner removes or changes the reminder.
    update private.alert_events set expires_at=now() where recipient_id=actor and kind='REMINDER'
      and data->>'agreementId'=g.id::text and expires_at>now();
  end if;
  perform private.signal(actor,'schedule',g.id);
  return jsonb_build_object('id',saved.id,'version',saved.version);
end $$;

-- The local scheduler calls this once a minute. It creates no external call.
-- Disabled or obsolete reminders are consumed once, never replayed later.
create function private.dispatch_reminders(batch_size integer default 100)
returns integer language plpgsql set search_path = '' as $$
declare
  due private.schedule_entries;
  event_id uuid;
  sent integer:=0;
  payload jsonb;
begin
  for due in select * from private.schedule_entries e
    where e.processed_at is null and e.remind_at is not null and e.remind_at<=now()
    order by e.remind_at,e.id limit greatest(1,least(500,coalesce(batch_size,100)))
    for update skip locked
  loop
    event_id:=null;
    if due.remind_at>now()-interval '1 hour' and due.starts_at+interval '15 minutes'>now()
      and exists(select from private.preferences p where p.user_id=due.user_id and p.reminders)
      and exists(select from private.agreements g where g.id=due.agreement_id
        and due.user_id in (g.owner_id,g.worker_id) and g.state not in ('DONE','CANCELLED')
        and not private.contact_restricted(g.owner_id,g.worker_id))
    then
      payload:=jsonb_build_object('agreementId',due.agreement_id,'expiresAt',due.starts_at+interval '15 minutes');
      if private.alert_target_allowed(due.user_id,'REMINDER',payload) then
        -- notify checks account access and deduplication, then applies quiet
        -- hours, device registration and suppression before push delivery.
        event_id:=private.notify(due.user_id,'REMINDER',payload,'reminder:'||due.id||':'||due.version);
      end if;
    end if;
    update private.schedule_entries set processed_at=now(),notified_at=case when event_id is not null then now() end
      where id=due.id;
    if event_id is not null then sent:=sent+1; end if;
  end loop;
  return sent;
end $$;

revoke execute on function private.schedule_windows(uuid),
  private.schedule_item(uuid,private.agreements,private.jobs,private.schedule_entries),
  private.schedule_instant(text,text,text,text),private.read_schedule(uuid,text,jsonb),
  private.write_schedule(uuid,text,jsonb),private.dispatch_reminders(integer)
  from public,anon,authenticated,service_role;

create or replace function private.read_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.read_account(actor,op,body);
    when 'media' then return private.read_media(actor,op,body);
    when 'drafts' then return private.read_drafts(actor,op,body);
    when 'work' then return private.read_work(actor,op,body);
    when 'tasks' then return private.read_tasks(actor,op,body);
    when 'applications' then return private.read_applications(actor,op,body);
    when 'alerts' then return private.read_alerts(actor,op,body);
    when 'messages' then return private.read_messages(actor,op,body);
    when 'support' then return private.read_support(actor,op,body);
    when 'agreements' then return private.read_agreements(actor,op,body);
    when 'schedule' then return private.read_schedule(actor,op,body);
    when 'questions' then return private.read_questions(actor,op,body);
    when 'home' then return private.read_home(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

create or replace function private.write_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.write_account(actor,op,body);
    when 'media' then return private.write_media(actor,op,body);
    when 'drafts' then return private.write_drafts(actor,op,body);
    when 'work' then return private.write_work(actor,op,body);
    when 'tasks' then return private.write_tasks(actor,op,body);
    when 'applications' then return private.write_applications(actor,op,body);
    when 'alerts' then return private.write_alerts(actor,op,body);
    when 'messages' then return private.write_messages(actor,op,body);
    when 'support' then return private.write_support(actor,op,body);
    when 'agreements' then return private.write_agreements(actor,op,body);
    when 'schedule' then return private.write_schedule(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

notify pgrst,'reload schema';
