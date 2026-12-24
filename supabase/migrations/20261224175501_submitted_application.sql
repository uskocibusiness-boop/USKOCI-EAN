-- The declaration is part of the submitted quote. The applicant still
-- chooses it on applications.apply, independently of their work profile.
-- Removing the edit options also makes older clients read-only on refresh.
create or replace function private.read_applications(actor uuid,op text,body jsonb) returns jsonb
language sql stable set search_path = '' as $$
  select private.read_application_state(actor,op,body)
$$;

create or replace function private.write_applications(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
begin
  -- A panel opened on a previous release must refresh without mutating
  -- the quote, revisions, queue position or notifications.
  if op='applications.capacity' then perform private.fail('STALE'); end if;
  return private.write_declared_application(actor,op,body);
end $$;

-- Reuse the note on its own private conversation. Never create a post,
-- open up writing, change receipts, or keep another copy past retention.
create or replace function private.read_messages(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  room private.threads;
  answer jsonb;
  intro jsonb;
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
  if op<>'messages.thread' or answer->>'kind'='GROUP' then return answer; end if;

  -- chat_card already checked both participants and retention. Only the
  -- oldest visible page can display this context. An exact page of 40
  -- posts is followed by an empty page, just like ordinary pagination.
  if jsonb_array_length(answer->'posts')<40 and answer->'restricted'='false'::jsonb
      and answer#>>'{partner,id}' is not null and answer->>'kind' in ('APPLICATION','AGREEMENT') then
    select jsonb_build_object('text',a.note,'at',a.applied_at) into intro
      from private.applications a
      where a.id=(answer->>'applicationId')::uuid and a.job_id=(answer->>'taskId')::uuid
        and a.note is not null and btrim(a.note)<>'';
    if intro is not null then answer:=answer||jsonb_build_object('applicationNote',intro); end if;
  end if;
  if not exists(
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
