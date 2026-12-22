-- Reuse statement plans for chat and change notifications. Read membership,
-- current sessions, visibility and the author on every request as before.
-- Keep signatures, volatility, privileges and the empty search path unchanged.
create or replace function private.chat_members(t private.threads)
returns table(member uuid,joined timestamptz,departed timestamptz)
language plpgsql stable set search_path = '' as $$
begin
  return query
  select j.owner_id,'-infinity'::timestamptz,null::timestamptz from private.jobs j where j.id=t.job_id
  union all
  select a.worker_id,'-infinity'::timestamptz,null::timestamptz
    from private.applications a where t.application_id=a.id
  union all
  select g.worker_id,g.agreed_at,g.done_at from private.agreements g
    where t.application_id is null and g.job_id=t.job_id and g.state<>'CANCELLED'
       and not private.contact_restricted(g.owner_id,g.worker_id);
end $$;

create or replace function private.alert_thread_open(recipient uuid,thread_id uuid) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
  select exists(select from private.open_chats c join auth.sessions s on s.id=c.session_id and s.user_id=c.user_id
    join auth.users u on u.id=s.user_id where c.user_id=$1 and c.thread_id=$2 and c.valid_until>now()
      and (s.not_after is null or s.not_after>now()) and u.deleted_at is null and u.email_confirmed_at is not null
      and not u.is_anonymous and (u.banned_until is null or u.banned_until<=now()))
  );
end $$;

create or replace function private.post_fields(actor uuid,p private.posts,author jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  return (
  select jsonb_build_object('id',p.id,'author',author,'mine',p.author_id=actor,
    'position',p.position,'at',p.created_at,'kind',p.kind,'text',p.text_body,'mediaId',p.media_id,
    'durationMs',case when p.kind='MESSAGE_VOICE' then (select duration_ms from private.media where id=p.media_id) end)
  );
end $$;

create or replace function private.signal(recipient uuid,event_topic text,object_id uuid default null)
returns void language plpgsql set search_path = '' as $$
begin
  insert into public.changes(user_id,topic,ref)
    select a.id,case when a.status='CLOSING' then 'account' else $2 end,
      case when a.status<>'CLOSING' then $3 end
    from private.accounts a where a.id=$1 and a.status<>'REMOVED'
    on conflict(user_id) do update set topic=excluded.topic,ref=excluded.ref,
      revision=public.changes.revision+1,updated_at=clock_timestamp();
end $$;
