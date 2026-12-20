create function private.post_fields(actor uuid,p private.posts,author jsonb) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object('id',p.id,'author',author,'mine',p.author_id=actor,
    'position',p.position,'at',p.created_at,'kind',p.kind,'text',p.text_body,'mediaId',p.media_id,
    'durationMs',case when p.kind='MESSAGE_VOICE' then (select duration_ms from private.media where id=p.media_id) end)
$$;

create or replace function private.post_view(actor uuid,p private.posts) returns jsonb
language sql stable set search_path = '' as $$
  select private.post_fields(actor,p,private.person(p.author_id))
$$;

-- Shared JSON shape for the inbox and a single conversation. Neither
-- helper grants access. Callers check can_chat and post_allowed first.
create function private.thread_fields(actor uuid,t private.threads,j private.jobs,
  agreement_id uuid,partner jsonb,latest jsonb,unseen integer,last_read integer,peer_read integer,members jsonb)
returns jsonb language plpgsql stable set search_path = '' as $$
declare hidden boolean:=private.task_restricted(j.id);
begin
  return jsonb_build_object(
    'id',t.id,'taskId',j.id,'title',case when hidden then '…' else j.title end,
    'restricted',hidden,'owner',actor=j.owner_id,
    'kind',case when t.application_id is null then 'GROUP' when agreement_id is not null then 'AGREEMENT' else 'APPLICATION' end,
    'applicationId',t.application_id,'agreementId',agreement_id,'writable',private.can_chat(actor,t,true),
    'partner',partner,'last',latest,'unread',unseen,'readThrough',last_read,
    'canOpenTask',private.visible_job(actor,j),'otherReadThrough',peer_read,'members',members);
end $$;

revoke execute on function private.post_fields(uuid,private.posts,jsonb),
  private.thread_fields(uuid,private.threads,private.jobs,uuid,jsonb,jsonb,integer,integer,integer,jsonb)
  from public,anon,authenticated,service_role;

create or replace function private.chat_card(actor uuid,t private.threads,include_members boolean default false) returns jsonb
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
  return private.thread_fields(actor,t,j,g.id,
    case when partner is not null then private.person(partner) end,
    case when last_post.id is not null then private.post_view(actor,last_post) end,
    unseen,last_read,
    case when partner is not null then coalesce((select r.position from private.read_positions r
      where r.user_id=partner and r.thread_id=t.id),0) end,
    case when include_members and t.application_id is null then
      (select jsonb_agg(private.person(m.member)||jsonb_build_object('owner',m.member=j.owner_id)
        order by m.joined,m.member) from private.chat_members(t) m
        where not private.contact_restricted(m.member,actor) and m.departed is null and private.allowed(m.member)
        and (m.member=actor or not exists(select from private.agreements h
          where h.job_id=t.job_id and h.worker_id=actor and h.done_at is not null and h.done_at<m.joined))) end
  );
end $$;

create or replace function private.read_messages(actor uuid,op text,body jsonb) returns jsonb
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
    -- chat_card authorizes the read. Get a fresh, redacted author once
    -- per distinct person on this page, only after message visibility.
    return result||jsonb_build_object('posts',(
      with visible as materialized (
        select x as post,x.position,x.author_id from private.posts x
          where x.thread_id=t.id and (first_pos is null or x.position<first_pos)
            and private.post_allowed(actor,t,x)
          order by x.position desc limit 40
      ), authors as materialized (
        select a.author_id,private.person(a.author_id) as profile from (select distinct author_id from visible) a
      )
      select coalesce(jsonb_agg(private.post_fields(actor,v.post,h.profile) order by v.position desc),'[]')
        from visible v join authors h using(author_id)));
  elsif op='messages.list' then
    if length(body->>'query')>120 then perform private.fail('INVALID_FILTER'); end if;
    -- Authorize before applying text search or sorting. Blocked/late members
    -- cannot infer the timestamps of other people's private messages.
    with participant as (
      select k.id from private.jobs j join private.threads k on k.job_id=j.id where j.owner_id=actor
      union all select a.id from private.applications a where a.worker_id=actor
      union all select g.job_id from private.agreements g where g.worker_id=actor and g.state<>'CANCELLED'
    ), involved as materialized (
      select k.* from participant i join private.threads k on i.id=k.id
        where k.last_position>0 and (jid is null or jid=k.job_id)
    ), candidates as materialized (
      select k.* from involved k where private.can_chat(actor,k::private.threads,false)
    ), limited as materialized (
      select k.id,recent.created_at,recent.post from candidates k
        join private.jobs j on j.id=k.job_id
        cross join lateral (select p.created_at,p as post from private.posts p
          where p.thread_id=k.id and private.post_allowed(actor,k::private.threads,p) order by p.position desc limit 1) recent
      where (before_at is null or (recent.created_at,k.id)<(before_at,before_id))
        and (not only_unread or exists(select from private.posts p where p.thread_id=k.id and p.author_id<>actor
          and p.position>coalesce((select r.position from private.read_positions r
            where r.user_id=actor and r.thread_id=k.id),0) and private.post_allowed(actor,k::private.threads,p)))
        and (search is null or (not private.task_restricted(j.id) and private.service_key(j.title) like '%'||search||'%') or
          (k.application_id is not null and exists(select from private.chat_members(k::private.threads) m join private.accounts u
            on m.member=u.id where u.status='ACTIVE' and m.member<>actor
            and not private.profile_restricted(m.member) and private.service_key(u.display_name) like '%'||search||'%')))
        order by recent.created_at desc,k.id desc limit 25
    ), page as materialized (
      -- Reuse exactly the visible post that determined this row's order.
      select k as thread,j as job,l.post,l.created_at,g.id as agreement_id,coalesce(r.position,0) as seen,
        case when a.id is not null then case when actor=j.owner_id then a.worker_id else j.owner_id end end as partner
      from limited l join private.threads k on k.id=l.id join private.jobs j on j.id=k.job_id
        left join private.applications a on a.id=k.application_id
        left join private.agreements g on g.application_id=k.application_id
        left join private.read_positions r on r.thread_id=k.id and r.user_id=actor
    ), profiles as materialized (
      select people.person,private.person(people.person) as profile from (
        select partner as person from page where partner is not null
        union select (post).author_id from page
      ) people
    )
    select coalesce(jsonb_agg(private.thread_fields(actor,v.thread,v.job,v.agreement_id,peer.profile,
        private.post_fields(actor,v.post,author.profile),
        (select count(*)::int from (select from private.posts p
          where p.thread_id=(v.thread).id and p.author_id<>actor and p.position>v.seen
            and private.post_allowed(actor,v.thread,p) limit 100) unread),
        v.seen,case when v.partner is not null then coalesce(r.position,0) end,null)
        order by v.created_at desc,(v.thread).id desc),'[]') into result
      from page v join profiles author on author.person=(v.post).author_id
        left join profiles peer on peer.person=v.partner
        left join private.read_positions r on r.thread_id=(v.thread).id and r.user_id=v.partner;
    return result;
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;
