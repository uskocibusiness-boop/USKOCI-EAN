-- Each application is its own private conversation. A selection changes
-- the relationship in place. No copied messages, aliases or shared history.
create table private.threads (
  id uuid primary key,
  job_id uuid not null references private.jobs,
  application_id uuid unique references private.applications,
  last_position integer not null default 0 check(last_position>=0),
  last_at timestamptz,
  check (case when application_id is null then id=job_id else id=application_id end)
);
create index threads_job on private.threads(job_id);
create index threads_recent on private.threads(last_at desc,id) where last_position>0;
create table private.posts (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references private.threads,
  position integer not null check(position>=1),
  author_id uuid not null references private.accounts,
  text_body text check(char_length(text_body) between 1 and 4000),
  kind text not null check (kind in ('TEXT','MESSAGE_PHOTO','MESSAGE_VOICE')),
  media_id uuid unique references private.media,
  created_at timestamptz not null default clock_timestamp(),
  hidden boolean not null default false,
  unique(thread_id,position),
  check (case when kind='TEXT' then text_body is not null and media_id is null
    else text_body is null and media_id is not null end)
);
create index posts_author on private.posts(author_id,created_at);
create table private.read_positions (
  user_id uuid not null references private.accounts,
  thread_id uuid not null references private.threads,
  position integer not null check(position>0),
  primary key(user_id,thread_id)
);
create index read_positions_thread on private.read_positions(thread_id);
create table private.open_chats (
  session_id uuid primary key references auth.sessions on delete cascade,
  user_id uuid not null references private.accounts,
  thread_id uuid not null references private.threads,
  marker uuid not null,
  valid_until timestamptz not null
);
create index open_chats_user on private.open_chats(user_id,thread_id,valid_until);
create index open_chats_thread on private.open_chats(thread_id);
alter table private.threads enable row level security;
alter table private.posts enable row level security;
alter table private.read_positions enable row level security;
alter table private.open_chats enable row level security;

create function private.open_contact() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_table_name='applications' then
    insert into private.threads(id,job_id,application_id) values(new.id,new.job_id,new.id);
  elsif tg_table_name='agreements' then
    insert into private.threads(id,job_id) values(new.job_id,new.job_id) on conflict do nothing;
  end if;
  return new;
end $$;
create trigger private_pair after insert on private.applications for each row execute function private.open_contact();
create trigger shared_space after insert on private.agreements for each row execute function private.open_contact();
insert into private.threads(id,job_id,application_id) select id,job_id,id from private.applications;
insert into private.threads(id,job_id) select distinct job_id,job_id from private.agreements;

-- Only a current executor can write to the shared thread. Completed
-- participants retain their own period of history. Cancellation removes
-- access to the group. A block also excludes the other person's content.
create function private.chat_members(t private.threads)
returns table(member uuid,joined timestamptz,departed timestamptz)
language sql stable set search_path = '' as $$
  select j.owner_id,'-infinity'::timestamptz,null::timestamptz from private.jobs j where j.id=t.job_id
  union all
  select a.worker_id,'-infinity'::timestamptz,null::timestamptz
    from private.applications a where t.application_id=a.id
  union all
  select g.worker_id,g.agreed_at,g.done_at from private.agreements g
    where t.application_id is null and g.job_id=t.job_id and g.state<>'CANCELLED'
       and not private.is_blocked(g.owner_id,g.worker_id)
$$;
create function private.can_chat(actor uuid,t private.threads,writing boolean) returns boolean
language plpgsql stable set search_path = '' as $$
declare j private.jobs; a private.applications; g private.agreements; members integer;
begin
  if t.id is null then return false; end if;
  select * into j from private.jobs where id=t.job_id;
  if t.application_id is not null then
    select * into a from private.applications where id=t.application_id;
    if actor not in (j.owner_id,a.worker_id) or private.is_blocked(j.owner_id,a.worker_id) then return false; end if;
    if not writing then return true; end if;
    if not private.allowed(a.worker_id) or not private.allowed(j.owner_id) then return false; end if;
    if a.state='PENDING' then
      return private.is_open(j) and (actor=j.owner_id or t.last_position>0);
    end if;
    return exists(select from private.agreements x where x.application_id=a.id and x.state not in ('CANCELLED','DONE'));
  end if;
  if actor<>j.owner_id then
    select * into g from private.agreements x where x.job_id=j.id and x.worker_id=actor;
    if not found or g.state='CANCELLED' or private.is_blocked(actor,j.owner_id) or (writing and g.state='DONE')
      then return false; end if;
  end if;
  if not writing and t.last_position>0 then return true; end if;
  if not private.allowed(j.owner_id) then return false; end if;
  select count(*) into members from private.agreements x where x.job_id=j.id and x.state not in ('CANCELLED','DONE')
    and private.allowed(x.worker_id) and not private.is_blocked(x.worker_id,j.owner_id);
  return members>=2;
end $$;

create function private.post_allowed(actor uuid,t private.threads,p private.posts) returns boolean
language sql stable set search_path = '' as $$
  select not p.hidden and p.thread_id=t.id and not private.is_blocked(actor,p.author_id) and
    (t.application_id is not null or exists(
      select from private.chat_members(t) m where m.member=actor and p.created_at>=m.joined
        and (m.departed is null or p.created_at<=m.departed)))
$$;
alter function private.media_visible(uuid,uuid) rename to listing_media_visible;
create function private.media_visible(actor uuid,media_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select case when exists(select from private.posts p where p.media_id=$2) then
    exists(select from private.posts p join private.threads t on t.id=p.thread_id where p.media_id=$2
      and private.can_chat(actor,t,false) and private.post_allowed(actor,t,p))
    else private.listing_media_visible(actor,$2) end
$$;

create or replace function private.alert_thread_open(recipient uuid,thread_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.open_chats c where c.user_id=recipient
    and c.thread_id=$2 and c.valid_until>now())
$$;
create or replace function private.alert_target_allowed(recipient uuid,kind text,data jsonb) returns boolean
language plpgsql stable set search_path = '' as $$
declare jid uuid:=(data->>'taskId')::uuid;
begin
  case kind
    when 'ACCOUNT' then return true;
    when 'MESSAGE' then
      return exists(select from private.threads t join private.posts p on t.id=p.thread_id
        where p.id=(data->>'messageId')::uuid and p.thread_id=(data->>'threadId')::uuid
          and p.author_id=(data->>'actorId')::uuid and private.can_chat(recipient,t,false)
          and private.post_allowed(recipient,t,p));
    when 'TASK_MATCH' then
      return exists(select from private.jobs j join private.publication_matches m on m.job_id=j.id
        where j.id=jid and m.user_id=recipient and private.allowed(j.owner_id) and private.fits_job(recipient,j)
        and not exists(select from private.applications a where a.job_id=j.id and a.worker_id=recipient));
    when 'APPLICATION','OFFER' then
      return exists(select from private.applications a join private.jobs j on j.id=a.job_id
        where a.id=(data->>'applicationId')::uuid and a.job_id=jid and recipient in (j.owner_id,a.worker_id)
          and not private.is_blocked(j.owner_id,a.worker_id));
    when 'SELECTION','AGREEMENT','REVIEW','REMINDER' then
      return exists(select from private.agreements g where g.id=(data->>'agreementId')::uuid
        and recipient in (g.owner_id,g.worker_id) and not private.is_blocked(g.owner_id,g.worker_id)
        and (kind<>'REMINDER' or g.state not in ('DONE','CANCELLED')));
    else return false;
  end case;
end $$;

create function private.post_view(actor uuid,p private.posts) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object('id',p.id,'author',private.person(p.author_id),'mine',p.author_id=actor,
    'position',p.position,'at',p.created_at,'kind',p.kind,'text',p.text_body,'mediaId',p.media_id,
    'durationMs',case when p.kind='MESSAGE_VOICE' then (select duration_ms from private.media where id=p.media_id) end)
$$;
create function private.chat_card(actor uuid,t private.threads,include_members boolean default false) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  j private.jobs;
  a private.applications;
  g private.agreements;
  last_post private.posts;
  last_read integer:=coalesce((select r.position from private.read_positions r where r.user_id=actor and r.thread_id=t.id),0);
  partner uuid;
  unseen integer;
begin
  if not private.can_chat(actor,t,false) then perform private.fail('UNAVAILABLE'); end if;
  select * into j from private.jobs where id=t.job_id;
  if t.application_id is not null then
    select * into a from private.applications where id=t.application_id;
    select * into g from private.agreements where application_id=t.application_id;
    partner:=case when actor=j.owner_id then a.worker_id else j.owner_id end;
  end if;
  select * into last_post from private.posts p where p.thread_id=t.id and private.post_allowed(actor,t,p)
    order by p.position desc limit 1;
  select count(*) into unseen from (select from private.posts p where p.thread_id=t.id and p.author_id<>actor
    and p.position>last_read and private.post_allowed(actor,t,p) limit 100) r;
  return jsonb_build_object(
    'id',t.id,'taskId',j.id,'title',j.title,'owner',actor=j.owner_id,
    'kind',case when a.id is null then 'GROUP' when g.id is not null then 'AGREEMENT' else 'APPLICATION' end,
    'applicationId',a.id,'agreementId',g.id,'writable',private.can_chat(actor,t,true),
    'partner',case when partner is not null then private.person(partner) end,
    'last',case when last_post.id is not null then private.post_view(actor,last_post) end,
    'unread',unseen,'readThrough',last_read,'canOpenTask',private.visible_job(actor,j),
    'otherReadThrough',case when partner is not null then coalesce((select r.position from private.read_positions r
      where r.user_id=partner and r.thread_id=t.id),0) end,
    'members',case when include_members and t.application_id is null then
      (select jsonb_agg(private.person(m.member)||jsonb_build_object('owner',m.member=j.owner_id)
        order by m.joined,m.member) from private.chat_members(t) m
        where not private.is_blocked(m.member,actor) and m.departed is null and private.allowed(m.member)
        and (m.member=actor or not exists(select from private.agreements h
          where h.job_id=t.job_id and h.worker_id=actor and h.done_at is not null and h.done_at<m.joined))) end
  );
end $$;

create function private.read_messages(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  t private.threads; result jsonb;
  jid uuid:=(body->>'taskId')::uuid;
  before_at timestamptz:=(body->>'beforeAt')::timestamptz;
  first_pos integer:=(body->>'before')::int;
  only_unread boolean:=coalesce((body->>'unread')::boolean,false);
  search text:=nullif(private.service_key(body->>'query'),'');
  before_id uuid:=coalesce((body->>'beforeId')::uuid,'00000000-0000-0000-0000-000000000000');
begin
  if op='messages.thread' then
    select * into t from private.threads where id=(body->>'id')::uuid;
    result:=private.chat_card(actor,t,true);
    return result||jsonb_build_object('posts',coalesce((select jsonb_agg(private.post_view(actor,p) order by p.position desc)
      from (select x.* from private.posts x where x.thread_id=t.id and (first_pos is null or x.position<first_pos)
        and private.post_allowed(actor,t,x) order by x.position desc limit 40) p),'[]'));
  elsif op='messages.list' then
    if length(body->>'query')>120 then perform private.fail('INVALID_FILTER'); end if;
    -- Authorize before applying text search or sorting. Blocked/late members
    -- cannot infer the timestamps of other people's private messages.
    with participant as (
      select k.id from private.jobs j join private.threads k on k.job_id=j.id where j.owner_id=actor
      union all select a.id from private.applications a where a.worker_id=actor
      union all select g.job_id from private.agreements g where g.worker_id=actor and g.state<>'CANCELLED'
    ), candidates as materialized (
      select k.* from participant i join private.threads k on i.id=k.id
      where k.last_position>0 and (jid is null or jid=k.job_id) and private.can_chat(actor,k,false)
    ), limited as (
      select k.id,recent.created_at from candidates k
        join private.jobs j on j.id=k.job_id
        cross join lateral (select p.created_at from private.posts p
          where p.thread_id=k.id and private.post_allowed(actor,k,p) order by p.position desc limit 1) recent
      where (before_at is null or (recent.created_at,k.id)<(before_at,before_id))
        and (not only_unread or exists(select from private.posts p where p.thread_id=k.id and p.author_id<>actor
          and p.position>coalesce((select r.position from private.read_positions r
            where r.user_id=actor and r.thread_id=k.id),0) and private.post_allowed(actor,k,p)))
        and (search is null or private.service_key(j.title) like '%'||search||'%' or
          (k.application_id is not null and exists(select from private.chat_members(k) m join private.accounts u
            on m.member=u.id where u.status='ACTIVE' and m.member<>actor
            and private.service_key(u.display_name) like '%'||search||'%')))
        order by recent.created_at desc,k.id desc limit 25
    )
    select coalesce(jsonb_agg(private.chat_card(actor,k) order by l.created_at desc,k.id desc),'[]') into result
      from limited l join private.threads k on k.id=l.id;
    return result;
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create function private.seen(actor uuid,t private.threads,upto integer) returns void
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
  perform private.signal(actor,'messages',t.id);
  if t.application_id is not null then
    select member into other_user from private.chat_members(t) where member<>actor;
    if other_user is not null then perform private.signal(other_user,'messages',t.id); end if;
  end if;
end $$;

create function private.write_messages(actor uuid,op text,body jsonb) returns jsonb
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
        'messageId',p.id,'taskId',t.job_id),'post:'||p.id);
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

-- Immutable snapshot of eligibility in publication_matches, followed by a
-- live check at dispatch and again before a push is allowed to leave.
alter table private.publication_matches add column processed_at timestamptz;
create index matches_awaiting on private.publication_matches(created_at,job_id,user_id) where processed_at is null;
create function private.dispatch_matches(batch_size integer default 100) returns integer
language plpgsql set search_path = '' as $$
declare m private.publication_matches; j private.jobs; n integer:=0;
begin
  for m in select * from private.publication_matches x where x.processed_at is null
      order by x.created_at,x.job_id,x.user_id for update skip locked limit greatest(1,least(batch_size,500))
  loop
    select * into j from private.jobs where id=m.job_id;
    if private.allowed(m.user_id) and private.allowed(j.owner_id) and private.fits_job(m.user_id,j)
      and exists(select from private.preferences p where p.user_id=m.user_id and p.tasks)
      and not exists(select from private.applications a where a.job_id=j.id and a.worker_id=m.user_id)
      and (j.time_kind<>'FIXED_WINDOW' or not private.conflict(m.user_id,j.starts_at,j.ends_at))
    then
      perform private.notify(m.user_id,'TASK_MATCH',jsonb_build_object('actorId',j.owner_id,'taskId',j.id),
        'match:'||j.id);
      perform private.signal(m.user_id,'tasks',j.id);
    end if;
    update private.publication_matches set processed_at=clock_timestamp()
      where job_id=m.job_id and user_id=m.user_id;
    n:=n+1;
  end loop;
  return n;
end $$;

create function private.application_alert() returns trigger
language plpgsql set search_path = '' as $$
declare j private.jobs; g private.agreements; who uuid; sender uuid; event text;
begin
  select * into j from private.jobs where id=new.job_id;
  if new.state='PENDING' then
    event:=case when j.price_mode='OFFERS' then 'OFFER' else 'APPLICATION' end;
    sender:=new.worker_id;
    who:=j.owner_id;
  elsif new.state='SELECTED' then
    select * into g from private.agreements where application_id=new.id;
    perform private.notify(new.worker_id,'SELECTION',jsonb_build_object('actorId',j.owner_id,
      'taskId',j.id,'agreementId',g.id),'selection:'||g.id);
    return new;
  elsif new.state='DECLINED' then
    event:='APPLICATION';
    who:=new.worker_id;
    sender:=j.owner_id;
  else return new;
  end if;
  perform private.notify(who,event,jsonb_build_object('taskId',new.job_id,'applicationId',new.id,
    'actorId',sender),'application:'||new.id||':'||new.state);
  return new;
end $$;
create trigger application_alert after insert or update of state on private.applications
  for each row execute function private.application_alert();
alter table private.agreements alter column agreed_at set default clock_timestamp();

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
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

notify pgrst,'reload schema';
