-- An event remains one independent deduplicated record. A message group
-- is a presentation and delivery boundary for just one user and thread.
alter table private.alert_events add column message_group uuid,add column cue text;
alter table private.push_devices add column preview text not null default 'SUMMARY'
  check (preview in ('SUMMARY','TASK','PLACE'));
create index alert_messages_by_chat on private.alert_events(recipient_id,(data->>'threadId'),created_at desc,id desc)
  where kind='MESSAGE';
create index alert_groups on private.alert_events(recipient_id,message_group,created_at desc,id desc)
  where message_group is not null;
create index push_visible on private.push_queue(due_at,event_id)
  where state='SUPPRESSED' and reason='VISIBLE';

create function private.assign_alert_context() returns trigger language plpgsql set search_path = '' as $$
declare prior private.alert_events;
begin
  new.cue:=new.kind;
  new.message_group:=null;
  if new.kind='MESSAGE' then
    -- Messages are committed under the parent thread lock. Never group a
    -- notification with a different account, hidden post or already read row.
    select e.* into prior from private.alert_events e
      where e.recipient_id=new.recipient_id and e.kind='MESSAGE'
        and e.data->>'threadId'=new.data->>'threadId'
        and e.created_at between new.created_at-interval '45 seconds' and new.created_at
      order by e.created_at desc,e.id desc limit 1;
    if prior.id is not null and prior.read_at is null and private.alert_visible(prior) then
      new.message_group:=prior.message_group;
    end if;
    new.message_group:=coalesce(new.message_group,gen_random_uuid());
  elsif new.kind='AGREEMENT' then
    select x.kind into new.cue from private.agreement_events x join private.agreements g on g.id=x.agreement_id
      where g.id=(new.data->>'agreementId')::uuid and new.recipient_id in (g.owner_id,g.worker_id)
      order by x.id desc limit 1;
    if new.cue is null or new.cue not in ('SUBMITTED','CONFIRMED','AUTO_CONFIRMED','PROBLEM',
      'CANCEL_PROPOSED','CANCEL_ACCEPTED','CANCELLED','CANCEL_DECLINED','CANCEL_EXPIRED','CANCEL_RETRACTED')
      then new.cue:='AGREEMENT'; end if;
  elsif new.kind='APPLICATION' and exists(select from private.applications a
      where a.id=(new.data->>'applicationId')::uuid and a.worker_id=new.recipient_id and a.state='DECLINED') then
    new.cue:='DECLINED';
  elsif new.kind='QUESTION' and exists(select from private.task_questions q
      where q.id=(new.data->>'questionId')::uuid and q.author_id=new.recipient_id and q.answer is not null) then
    new.cue:='ANSWER';
  end if;
  return new;
end $$;
create trigger assign_alert_context before insert on private.alert_events
  for each row execute function private.assign_alert_context();

create function private.reset_preview() returns trigger language plpgsql set search_path = '' as $$
begin
  if (old.owner_id,old.session_id,old.installation_hash) is distinct from
     (new.owner_id,new.session_id,new.installation_hash) then new.preview:='SUMMARY'; end if;
  return new;
end $$;
create trigger reset_preview before update on private.push_devices
  for each row execute function private.reset_preview();

-- Presence on a revoked session may never silence another installation.
create or replace function private.alert_thread_open(recipient uuid,thread_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.open_chats c join auth.sessions s on s.id=c.session_id and s.user_id=c.user_id
    join auth.users u on u.id=s.user_id where c.user_id=$1 and c.thread_id=$2 and c.valid_until>now()
      and (s.not_after is null or s.not_after>now()) and u.deleted_at is null and u.email_confirmed_at is not null
      and not u.is_anonymous and (u.banned_until is null or u.banned_until<=now()))
$$;

-- Evaluate durable suppression first. Only transient, visible conversations
-- qualify for a later reminder, never disabled categories or quiet hours.
create or replace function private.alert_suppression(e private.alert_events) returns text
language plpgsql stable set search_path = '' as $$
declare pref private.preferences; local_time time; enabled boolean;
begin
  if e.read_at is not null then return 'ALREADY_READ'; end if;
  if not private.alert_visible(e) or not private.alert_push_relevant(e) then return 'UNAVAILABLE'; end if;
  select * into pref from private.preferences where user_id=e.recipient_id;
  enabled:=case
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
  if e.kind='MESSAGE' then
    if exists(select from private.posts p join private.read_positions r on r.thread_id=p.thread_id
      and r.user_id=e.recipient_id and r.position>=p.position
      where p.id=(e.data->>'messageId')::uuid and p.thread_id=(e.data->>'threadId')::uuid)
      then return 'ALREADY_READ'; end if;
    if coalesce(private.alert_thread_open(e.recipient_id,(e.data->>'threadId')::uuid),true)
      then return 'VISIBLE'; end if;
  end if;
  return null;
end $$;

-- Opted-in details are reconstructed from a live, public task only. Never
-- use the message, an applicant's note or bid, the address or a pin.
create function private.alert_summary(e private.alert_events,preview text) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  result jsonb:=jsonb_build_object('cue',coalesce(e.cue,e.kind));
  j private.jobs;
  public_title text;
  coarse_place text;
begin
  if preview is null or preview not in ('TASK','PLACE') or e.kind in ('SUPPORT','ACCOUNT')
    or not private.alert_visible(e) then return result; end if;
  if e.kind='MESSAGE' then
    select task.* into j from private.threads t join private.jobs task on task.id=t.job_id
      where t.id=(e.data->>'threadId')::uuid;
  elsif e.kind in ('SELECTION','AGREEMENT','REVIEW','REMINDER') then
    select task.* into j from private.agreements g join private.jobs task on task.id=g.job_id
      where g.id=(e.data->>'agreementId')::uuid and e.recipient_id in (g.owner_id,g.worker_id);
  else
    select task.* into j from private.jobs task where task.id=(e.data->>'taskId')::uuid;
  end if;
  if j.id is null or (e.data?'taskId' and j.id<>(e.data->>'taskId')::uuid)
    or private.task_restricted(j.id) or private.profile_restricted(j.owner_id)
    or not private.visible_job(e.recipient_id,j) or private.contact_restricted(e.recipient_id,j.owner_id)
    then return result; end if;
  if private.is_open(j) and char_length(j.title)<=100 and j.title ~ '^[[:alpha:] ,–-]+$'
    and private.public_text_reason(j.title,'TASK') is null
    and private.service_key(j.title) !~ '\y(?:ul|ulic\w*|bulevar\w*|trg\w*|adres\w*|ulaz\w*|sprat\w*|stan br|broj\w*|bb|cesta|naselj\w*|blok\w*|rrug\w*|street|avenue|road|floor|apartment|flat|https?|www)\y'
    then public_title:=j.title;
  else
    -- A private or ended listing may only contribute its curated category.
    select s.label into public_title from private.services s where s.id=j.service_id and s.source='SYSTEM';
  end if;
  if preview='PLACE' and j.mode='ON_SITE' and private.is_open(j) then
    select p.name into coarse_place from private.job_points z join private.places p on p.id=z.place_id
      where z.job_id=j.id and p.market=j.market order by z.position limit 1;
  end if;
  return result||jsonb_strip_nulls(jsonb_build_object('title',public_title,
    'amount',j.price_minor,'basis',j.basis,'currency',j.currency,'byAgreement',j.price_mode='OFFERS','place',coarse_place));
end $$;

-- A visible conversation temporarily suppresses delivery. Freeze the same
-- eligible registration at creation time. Enrollment later is never retroactive.
create function private.group_push() returns trigger language plpgsql set search_path = '' as $$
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
create trigger group_push before insert on private.push_queue
  for each row execute function private.group_push();

create function private.wake_chat() returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op='UPDATE' and old.thread_id=new.thread_id and old.user_id=new.user_id then return null; end if;
  update private.push_queue q set due_at=greatest(e.created_at+interval '2 seconds',clock_timestamp())
    from private.alert_events e where q.event_id=e.id and q.state='SUPPRESSED' and q.reason='VISIBLE'
      and e.recipient_id=old.user_id and e.kind='MESSAGE' and e.data->>'threadId'=old.thread_id::text;
  return null;
end $$;
create trigger wake_chat after delete or update of thread_id on private.open_chats
  for each row execute function private.wake_chat();

create function private.reconsider_messages() returns void language plpgsql set search_path = '' as $$
declare q private.push_queue; item private.alert_events; reason_now text;
begin
  for q in select p.* from private.push_queue p where p.state='SUPPRESSED' and p.reason='VISIBLE'
      and p.due_at<=now() order by p.due_at,p.event_id limit 25 for update skip locked
  loop
    select * into item from private.alert_events e where e.id=q.event_id;
    reason_now:=case
      when item.kind is distinct from 'MESSAGE' or q.send_until<=clock_timestamp() then 'EXPIRED'
      when not exists(select from private.push_devices d where d.id=q.device_id and d.owner_id=item.recipient_id
        and d.generation=q.generation and private.push_session_active(d)) then 'DEVICE_CHANGED'
      else private.alert_suppression(item) end;
    update private.push_queue p set reason=reason_now,
      state=case when reason_now is null then 'READY' else 'SUPPRESSED' end,
      due_at=case when reason_now='VISIBLE' then least(p.send_until,clock_timestamp()+interval '20 seconds')
        else now() end,updated_at=clock_timestamp() where p.event_id=q.event_id;
  end loop;
end $$;

alter function private.next_push(boolean) rename to lease_delivery;
create function private.next_push(check_receipt boolean) returns jsonb
language plpgsql set search_path = '' as $$
declare result jsonb; item private.alert_events; level text; affected integer;
begin
  if not check_receipt then perform private.reconsider_messages(); end if;
  result:=private.lease_delivery(check_receipt);
  if check_receipt or result is null or result?'skipped' then return result; end if;
  select * into item from private.alert_events e where e.id=(result->>'eventId')::uuid;
  select d.preview into level from private.push_queue q join private.push_devices d
    on d.id=q.device_id and d.generation=q.generation and d.owner_id=item.recipient_id
    where q.event_id=item.id and d.token=result->>'token' and private.push_session_active(d);
  if not found then
    update private.push_queue q set state='SUPPRESSED',reason='DEVICE_CHANGED',lease=null,lease_until=null,
      updated_at=clock_timestamp() where q.event_id=item.id and q.lease=(result->>'lease')::uuid returning attempts into affected;
    update private.push_attempts a set outcome='DEVICE_CHANGED',resolved_at=clock_timestamp()
      where a.event_id=item.id and a.attempt=affected;
    return jsonb_build_object('skipped',true);
  end if;
  return result||jsonb_build_object('summary',private.alert_summary(item,level),'preview',level,
    'groupId',item.message_group);
end $$;

-- Bind release to all four identifiers. A delayed blur from a different
-- conversation or a previous visit cannot remove the current marker.
alter function private.write_messages(uuid,text,jsonb) rename to write_chat;
create function private.write_messages(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  sid uuid:=(auth.jwt()->>'session_id')::uuid;
  ref uuid:=(body->>'id')::uuid;
  visit uuid:=(body->>'marker')::uuid;
begin
  if op='messages.leave' then
    if sid is null or visit is null or ref is null then perform private.fail('INVALID_INPUT'); end if;
    delete from private.open_chats c where c.session_id=sid and c.user_id=actor and c.marker=visit and c.thread_id=ref;
    return jsonb_build_object('id',ref);
  elsif op='messages.focus' and body->'renew'='true'::jsonb then
    update private.open_chats c set valid_until=clock_timestamp()+interval '80 seconds'
      where c.session_id=sid and c.user_id=actor and c.marker=visit and c.thread_id=ref
        and exists(select from private.threads t where t.id=ref and private.can_chat(actor,t,false));
    return jsonb_build_object('id',ref,'renewed',found);
  end if;
  return private.write_chat(actor,op,body);
end $$;

-- Count only accessible rows. A head is evaluated relative to the first
-- visible event of the page sequence, so late arrivals cannot jump the cursor.
create function private.alert_head(e private.alert_events,through_at timestamptz,through_id uuid,unread_only boolean)
returns boolean language sql stable set search_path = '' as $$
  select e.message_group is null or not exists(
    select from private.alert_events newer where newer.recipient_id=e.recipient_id
      and newer.message_group=e.message_group and (newer.created_at,newer.id)>(e.created_at,e.id)
      and (through_id is null or (newer.created_at,newer.id)<=(through_at,through_id))
      and (not unread_only or newer.read_at is null) and private.alert_visible(newer))
$$;
create function private.alert_row(e private.alert_events) returns jsonb language plpgsql stable set search_path = '' as $$
declare total integer:=1; unseen integer:=case when e.read_at is null then 1 else 0 end;
begin
  if e.message_group is not null then
    select count(*),count(*) filter (where x.read_at is null) into total,unseen
      from private.alert_events x where x.recipient_id=e.recipient_id and x.message_group=e.message_group
        and (x.created_at,x.id)<=(e.created_at,e.id) and private.alert_visible(x);
  end if;
  return jsonb_build_object('id',e.id,'kind',e.kind,'read',unseen=0,'createdAt',e.created_at,
    'count',total,'unreadCount',unseen,'summary',private.alert_summary(e,'PLACE'));
end $$;

alter function private.read_alerts(uuid,text,jsonb) rename to read_event;
create function private.read_alerts(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  item private.alert_events; level text; result jsonb;
  sid uuid:=(auth.jwt()->>'session_id')::uuid;
  cursor_id uuid:=(body->>'before')::uuid;
  through_id uuid:=(body->>'through')::uuid;
  cursor_at timestamptz; through_at timestamptz;
  page_size integer:=greatest(1,least(coalesce((body->>'limit')::integer,30),50));
  rows jsonb; unread integer;
begin
  perform private.check_account(actor);
  if op='alerts.device' then
    select d.preview into level from private.push_devices d where d.owner_id=actor and d.session_id=sid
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

alter function private.write_alerts(uuid,text,jsonb) rename to write_event;
create function private.write_alerts(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare item private.alert_events; result jsonb;
begin
  if op='alerts.preview' then
    perform private.check_account(actor);
    if coalesce(body->>'installationKey','') !~ '^[0-9a-f]{64}$'
      or coalesce(body->>'preview','') not in ('SUMMARY','TASK','PLACE')
      or body-'installationKey'-'preview'<>'{}'::jsonb then perform private.fail('INVALID_INPUT'); end if;
    update private.push_devices d set preview=body->>'preview'
      where d.owner_id=actor and d.session_id=(auth.jwt()->>'session_id')::uuid
        and d.installation_hash=extensions.digest(body->>'installationKey','sha256')
        and private.push_session_active(d);
    if not found then perform private.fail('UNAVAILABLE'); end if;
    return jsonb_build_object('id',actor);
  end if;
  result:=private.write_event(actor,op,body);
  if op='alerts.read' then
    select * into strict item from private.alert_events e where e.id=(result->>'id')::uuid and e.recipient_id=actor;
    if item.message_group is not null then
      update private.alert_events e set read_at=clock_timestamp()
        where e.recipient_id=actor and e.message_group=item.message_group and e.read_at is null
          and (e.created_at,e.id)<=(item.created_at,item.id) and private.alert_visible(e);
      if found then perform private.signal(actor,'alerts',item.id); end if;
    end if;
  end if;
  return result;
end $$;

alter function private.own_records(uuid) rename to records_before_previews;
create function private.own_records(actor uuid) returns table(kind text,data jsonb)
language sql stable set search_path = '' as $$
  select * from private.records_before_previews($1)
  union all
  select 'PUSH_PREVIEW',jsonb_build_object('registeredAt',d.registered_at,'preview',d.preview,
    'current',d.session_id::text=auth.jwt()->>'session_id')
    from private.push_devices d where d.owner_id=$1
$$;
notify pgrst,'reload schema';
