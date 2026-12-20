-- Only a link survives. No quote snapshot, attachment, message content or
-- excerpt is copied to the reply, notification, receipt, inbox or export.
create table private.post_replies (
  message_id uuid primary key references private.posts(id) on delete cascade,
  source_id uuid references private.posts(id) on delete set null,
  check (source_id is null or message_id<>source_id)
);
create index post_replies_source on private.post_replies(source_id) where source_id is not null;
alter table private.post_replies enable row level security;
revoke all on table private.post_replies from public,anon,authenticated,service_role;

-- Edits and erasure must not substitute a different photo or text for the
-- original reference. Ordinary temporary visibility restrictions stay live.
create function private.detach_reply_source() returns trigger
language plpgsql set search_path = '' as $$
begin
  update private.post_replies set source_id=null where source_id=old.id;
  return new;
end $$;
create trigger detach_reply_source after update of media_id,kind,text_body,thread_id,author_id,position on private.posts
  for each row when (row(old.media_id,old.kind,old.text_body,old.thread_id,old.author_id,old.position)
    is distinct from row(new.media_id,new.kind,new.text_body,new.thread_id,new.author_id,new.position))
  execute function private.detach_reply_source();

create function private.reply_peer(actor uuid,room private.threads) returns uuid
language plpgsql stable set search_path = '' as $$
declare peer uuid;
begin
  if actor is null or room.application_id is null or not private.can_chat(actor,room,false)
      or not private.allowed(actor) then return null; end if;
  select m.member into peer from private.chat_members(room) m where m.member<>actor and m.departed is null;
  if peer is null or not private.allowed(peer) or not private.can_chat(peer,room,false) then return null; end if;
  return peer;
end $$;

create function private.reply_view(actor uuid,peer uuid,room private.threads,source_id uuid,
  cutoff integer,full_post boolean) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  source private.posts;
  attachment private.media;
  missing constant jsonb:='{"available":false}';
begin
  if source_id is null or actor is null or peer is null or room.application_id is null then return missing; end if;
  select * into source from private.posts p where p.id=source_id and p.thread_id=room.id and p.position<cutoff
    and p.author_id in (actor,peer);
  if not found or not private.post_allowed(actor,room,source) or not private.post_allowed(peer,room,source)
    then return missing; end if;
  if source.kind<>'TEXT' then
    select * into attachment from private.media m where m.id=source.media_id and m.kind=source.kind
      and m.state='ATTACHED' and m.owner_id=source.author_id;
    if not found or not private.media_visible(actor,source.media_id)
      or not private.media_visible(peer,source.media_id) then return missing; end if;
  end if;
  if full_post then
    return jsonb_build_object('available',true,'post',private.post_view(actor,source));
  end if;
  return jsonb_build_object('available',true,'id',source.id,'position',source.position,
    'mine',source.author_id=actor,'kind',source.kind,
    'text',case when char_length(source.text_body)>160 then left(source.text_body,159)||'…'
      else source.text_body end,'mediaId',source.media_id,'durationMs',attachment.duration_ms);
end $$;

alter function private.write_messages(uuid,text,jsonb) rename to write_messages_before_replies;
create function private.write_messages(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  source uuid;
  file_id uuid;
  room private.threads;
  receipt jsonb;
  peer uuid;
begin
  if op<>'messages.send' or not (body ? 'replyTo') then
    return private.write_messages_before_replies(actor,op,body);
  end if;
  begin
    source:=(body->>'replyTo')::uuid;
  exception when invalid_text_representation then perform private.fail('REPLY_UNAVAILABLE');
  end;
  if source is null then perform private.fail('REPLY_UNAVAILABLE'); end if;

  -- The ordinary send acquires the job and room locks and checks membership,
  -- capacity, throttle, text, and the new attachment. A rejected reference
  -- rolls back that send, its attachment claim and queued signal together.
  receipt:=private.write_messages_before_replies(actor,op,body-'replyTo');
  select * into room from private.threads where id=(body->>'id')::uuid;
  peer:=private.reply_peer(actor,room);
  if peer is null then perform private.fail('REPLY_UNAVAILABLE'); end if;
  select p.media_id into file_id from private.posts p where p.id=source and p.thread_id=room.id for share;
  if not found then perform private.fail('REPLY_UNAVAILABLE'); end if;
  if file_id is not null then perform 1 from private.media m where m.id=file_id for share; end if;
  if (private.reply_view(actor,peer,room,source,(receipt->>'position')::integer,false)->>'available')
      is distinct from 'true' then perform private.fail('REPLY_UNAVAILABLE'); end if;
  insert into private.post_replies(message_id,source_id) values((receipt->>'id')::uuid,source);
  return receipt;
end $$;

alter function private.read_messages(uuid,text,jsonb) rename to read_messages_before_replies;
create function private.read_messages(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  room private.threads;
  answer jsonb;
  peer uuid;
  parent private.posts;
  source uuid;
  missing constant jsonb:='{"available":false}';
begin
  if op='messages.original' then
    -- Never use a free-standing source supplied by the client. Resolve it
    -- through a visible reply and recheck both directions on every open.
    select * into room from private.threads where id=(body->>'id')::uuid;
    peer:=private.reply_peer(actor,room);
    if peer is null then return missing; end if;
    select * into parent from private.posts p where p.id=(body->>'replyId')::uuid
      and p.thread_id=room.id and p.author_id in (actor,peer);
    if not found or not private.post_allowed(actor,room,parent) or not private.post_allowed(peer,room,parent)
      then return missing; end if;
    select q.source_id into source from private.post_replies q where q.message_id=parent.id;
    return private.reply_view(actor,peer,room,source,parent.position,true);
  end if;

  answer:=private.read_messages_before_replies(actor,op,body);
  if op<>'messages.thread' or answer->>'kind'='GROUP' or not exists(
    select from jsonb_array_elements(answer->'posts') p
      join private.post_replies q on q.message_id=(p.value->>'id')::uuid)
    then return answer; end if;
  select * into room from private.threads where id=(body->>'id')::uuid;
  peer:=private.reply_peer(actor,room);
  -- Only extend the authenticated page. Avoid nested quotes, previews on
  -- inbox rows or a second client query for every rendered quote.
  return jsonb_set(answer,'{posts}',(
    select jsonb_agg(case when q.message_id is null then p.item else
      p.item || jsonb_build_object('reply',private.reply_view(actor,peer,room,
        q.source_id,(p.item->>'position')::integer,false)) end order by p.idx)
    from jsonb_array_elements(answer->'posts') with ordinality p(item,idx)
    left join private.post_replies q on q.message_id=(p.item->>'id')::uuid));
end $$;

revoke all on function private.detach_reply_source(),private.reply_peer(uuid,private.threads),
  private.reply_view(uuid,uuid,private.threads,uuid,integer,boolean),
  private.write_messages_before_replies(uuid,text,jsonb),private.write_messages(uuid,text,jsonb),
  private.read_messages_before_replies(uuid,text,jsonb),private.read_messages(uuid,text,jsonb)
  from public,anon,authenticated,service_role;
