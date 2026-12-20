-- Only write_chat follows a MESSAGE alert with a guaranteed 'messages'
-- signal for this recipient and room in the same transaction. That topic
-- refreshes both inboxes, unread counts and the matching conversation on
-- each installation. Keep the four-argument entry point independent.
create function private.notify(recipient uuid,kind text,data jsonb,dedupe_key text,following_chat uuid) returns uuid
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
  if following_chat is null or kind<>'MESSAGE' or data->>'threadId' is distinct from following_chat::text then
    perform private.signal(recipient,'alerts',e.id);
  end if;
  return e.id;
end $$;

create or replace function private.notify(recipient uuid,kind text,data jsonb,dedupe_key text) returns uuid
language sql set search_path = '' as $$
  select private.notify($1,$2,$3,$4,null::uuid)
$$;

-- Preserve the independent thread signal even when no event was enqueued.
-- Leave read receipts, attachment claims, group eligibility and lock order
-- in the original writer, beneath the presence and reply wrappers.
create or replace function private.write_chat(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  t private.threads;
  p private.posts;
  sid uuid:=(auth.jwt()->>'session_id')::uuid;
  marker uuid:=(body->>'marker')::uuid;
  thread uuid:=(body->>'id')::uuid;
  dest uuid;
  content text:=nullif(btrim(body->>'text'),'');
  format text:=coalesce(body->>'kind','TEXT');
  media uuid:=(body->>'mediaId')::uuid;
begin
  if op='messages.leave' then
    delete from private.open_chats c where c.session_id=sid and c.user_id=actor and c.marker=marker and c.thread_id=thread;
    return jsonb_build_object('id',thread);
  end if;
  if op='messages.send' then
    -- Serializing against selection/closure keeps the application boundary exact.
    perform 1 from private.jobs j join private.threads k on j.id=k.job_id where k.id=thread for share of j;
    select * into t from private.threads where id=thread for update;
    if not private.can_chat(actor,t,true) then perform private.fail('CHAT_CLOSED'); end if;
    perform private.throttle(actor,'post',35,60);
    if format='TEXT' then
      if content is null or length(content)>4000 or media is not null then perform private.fail('INVALID_INPUT'); end if;
      if t.application_id is not null and not exists(
        select from private.agreements g where g.application_id=t.application_id)
      then perform private.assert_public(content,'TASK'); end if;
    elsif format in ('MESSAGE_PHOTO','MESSAGE_VOICE') then
      if media is null or content is not null then perform private.fail('INVALID_MEDIA'); end if;
      perform private.attach_media(actor,media,format);
    else perform private.fail('INVALID_INPUT'); end if;
    insert into private.posts(thread_id,position,author_id,text_body,kind,media_id)
      values(thread,t.last_position+1,actor,content,format,media) returning * into p;
    update private.threads set last_position=p.position,last_at=p.created_at where id=t.id;
    for dest in select m.member from private.chat_members(t) m where m.member<>actor and m.departed is null
      and private.allowed(m.member) and not private.is_blocked(actor,m.member) order by m.member
    loop
      perform private.notify(dest,'MESSAGE',jsonb_build_object('actorId',actor,'threadId',thread,
        'messageId',p.id,'taskId',t.job_id),'post:'||p.id,thread);
      perform private.signal(dest,'messages',thread);
    end loop;
    perform private.signal(actor,'messages',thread);
    return jsonb_build_object('id',p.id,'position',p.position);
  end if;
  select * into t from private.threads where id=thread;
  if not private.can_chat(actor,t,false) then perform private.fail('UNAVAILABLE'); end if;
  if op='messages.seen' then
    perform private.seen(actor,t,(body->>'position')::integer);
  elsif op='messages.focus' then
    if marker is null or sid is null then perform private.fail('INVALID_INPUT'); end if;
    -- One short lease per logged-in device. A late blur from the previous
    -- screen cannot clear the visible conversation.
    insert into private.open_chats(session_id,user_id,thread_id,marker,valid_until)
      values(sid,actor,thread,marker,clock_timestamp()+interval '80 seconds')
      on conflict(session_id) do update set thread_id=excluded.thread_id,marker=excluded.marker,valid_until=excluded.valid_until;
  else perform private.fail('UNKNOWN_OPERATION'); end if;
  return jsonb_build_object('id',thread);
end $$;

revoke all on function private.notify(uuid,text,jsonb,text,uuid),
  private.notify(uuid,text,jsonb,text),private.write_chat(uuid,text,jsonb)
  from public,anon,authenticated,service_role;
