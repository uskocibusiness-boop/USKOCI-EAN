-- Both sides may lift a mutual block at the same time. Serialize by pair
-- before DELETE takes the row lock, just as block_barrier does for INSERT.
-- Otherwise both removals can still see the opposite block and skip refresh.
create or replace function private.write_account(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare pair private.legal_pairs; result jsonb; instant timestamptz;
begin
  if op='account.close' then return private.close_account(actor,body); end if;
  if private.closing(actor) then perform private.fail('ACCOUNT_REQUIRED'); end if;
  if op='account.export' then
    perform private.require_rights(actor);
    return private.start_export(actor,body);
  elsif op='account.accept' then
    pair:=private.verify_acceptance(body);
    result:=private.account_write_core(actor,op,body);
    if pair.market is not null then
      instant:=clock_timestamp();
      insert into private.acceptance_proofs(user_id,market,language,terms_version,privacy_version,
        terms_digest,privacy_digest,adult_confirmed,terms_accepted,privacy_notified_at,recorded_at)
        values(actor,pair.market,pair.language,pair.terms_version,pair.privacy_version,
          pair.terms_digest,pair.privacy_digest,true,true,instant,instant) on conflict do nothing;
      if not private.allowed(actor) then perform private.fail('CONSENT_REQUIRED'); end if;
    end if;
    return result;
  elsif op='account.unblock' then
    perform private.lock_pair(actor,(body->>'userId')::uuid);
  end if;
  return private.account_write_core(actor,op,body);
end $$;

-- Losing a member can close an empty group, or make an existing group
-- read-only, without changing any agreement. The two people changing
-- contact already get an account revision. Wake only their active peers.
create function private.refresh_contact_groups() returns trigger
language plpgsql set search_path = '' as $$
declare
  a uuid;
  b uuid;
  peers uuid[];
  peer uuid;
begin
  if tg_table_name='blocks' then
    if tg_op='DELETE' then a:=old.by_user; b:=old.blocked_user;
    else a:=new.by_user; b:=new.blocked_user; end if;
  else
    a:=new.subject_id;
    b:=new.other_id;
    -- Lifting a measure can overlap a block removal for the same pair.
    perform private.lock_pair(a,b);
  end if;

  -- Before adding a restriction, or after removing one, an existing block
  -- in either direction or another active measure means nothing changed.
  if private.contact_restricted(a,b) then return new; end if;
  select array_agg(distinct g.worker_id order by g.worker_id) into peers
    from private.agreements x join private.agreements g on g.job_id=x.job_id and g.id<>x.id
    where ((x.worker_id=a and x.owner_id=b) or (x.worker_id=b and x.owner_id=a))
      and x.state not in ('DONE','CANCELLED') and g.state not in ('DONE','CANCELLED')
      and private.allowed(g.worker_id) and not private.contact_restricted(g.owner_id,g.worker_id);
  -- Same lock order as group joins and departures. A worker in several
  -- affected jobs needs just one refresh. No participant or case reference.
  perform 1 from public.changes c where c.user_id=any(array[a,b]||peers)
    order by c.user_id for no key update;
  if peers is null then return new; end if;
  foreach peer in array peers loop
    perform private.signal(peer,'agreements');
  end loop;
  return new;
end $$;
revoke all on function private.refresh_contact_groups() from public,anon,authenticated,service_role;

-- PostgreSQL runs the existing block_barrier first on insertion.
create trigger refresh_group_block before insert on private.blocks
  for each row execute function private.refresh_contact_groups();
create trigger refresh_group_unblock after delete on private.blocks
  for each row execute function private.refresh_contact_groups();
create trigger refresh_group_measure before insert on private.support_measures
  for each row when (new.target_kind='AGREEMENT' and new.lifted_at is null)
  execute function private.refresh_contact_groups();
create trigger refresh_group_lift after update of lifted_at on private.support_measures
  for each row when (new.target_kind='AGREEMENT' and old.lifted_at is null and new.lifted_at is not null)
  execute function private.refresh_contact_groups();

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
    -- Include the author's signal in the same UUID order as the receivers.
    -- A simultaneous change in group membership acquires rows in this order.
    for dest in
      select m.member from private.chat_members(t) m where m.member<>actor and m.departed is null
        and private.allowed(m.member) and not private.is_blocked(actor,m.member)
      union all select actor
      order by 1
    loop
      if dest<>actor then
        perform private.notify(dest,'MESSAGE',jsonb_build_object('actorId',actor,'threadId',thread,
          'messageId',p.id,'taskId',t.job_id),'post:'||p.id,thread);
      end if;
      perform private.signal(dest,'messages',thread);
    end loop;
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

create or replace function private.seen(actor uuid,t private.threads,upto integer) returns void
language plpgsql set search_path = '' as $$
declare other_user uuid;
begin
  if upto is null or upto<1 or not exists(
      select from private.posts p where p.thread_id=t.id and p.position=upto and private.post_allowed(actor,t,p))
    then perform private.fail('UNAVAILABLE'); end if;
  insert into private.read_positions as old(user_id,thread_id,position) values(actor,t.id,upto)
    on conflict(user_id,thread_id) do update set position=excluded.position where excluded.position>old.position;
  if not found then return; end if;
  update private.alert_events e set read_at=clock_timestamp() where e.recipient_id=actor and e.kind='MESSAGE'
    and e.read_at is null and e.data->>'threadId'=t.id::text and exists(
      select from private.posts p where p.id=(e.data->>'messageId')::uuid and p.thread_id=t.id and p.position<=upto);
  -- A read receipt may race the next private message or another receipt.
  if t.application_id is not null then
    select member into other_user from private.chat_members(t) where member<>actor;
    if other_user is not null then
      perform private.signal(least(actor,other_user),'messages',t.id);
      perform private.signal(greatest(actor,other_user),'messages',t.id);
      return;
    end if;
  end if;
  perform private.signal(actor,'messages',t.id);
end $$;
