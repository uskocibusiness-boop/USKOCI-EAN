-- Separate authority, private case records, minimized evidence and accountable
-- staff access. No assignment or permission is created by installing this file.
create table private.support_agents (
  user_id uuid not null references private.accounts,
  scope text not null check (scope in ('TECHNICAL','SERVICE','REPORT','SAFETY','PRIVACY')),
  can_appeal boolean not null default false,
  grant_id uuid not null default gen_random_uuid(),
  granted_at timestamptz not null default now(),
  expires_at timestamptz not null,
  revoked_at timestamptz,
  primary key (user_id,scope),
  check (expires_at>granted_at)
);
create table private.support_cases (
  id uuid primary key default gen_random_uuid(),
  case_number text generated always as ('U-'||upper(left(replace(id::text,'-',''),12))) stored unique,
  owner_id uuid not null references private.accounts,
  topic text not null check (topic in ('TECHNICAL','SERVICE','REPORT','SAFETY','PRIVACY')),
  target_kind text check (target_kind in ('TASK','PERSON','AGREEMENT','MESSAGE','QUESTION','ANSWER','REVIEW')),
  target_id uuid,
  author_id uuid references private.accounts,
  target_version integer,
  target_excerpt text check (length(target_excerpt)<=4500),
  status text not null default 'RECEIVED'
    check (status in ('RECEIVED','IN_REVIEW','WAITING','DECIDED','APPEAL','CLOSED')),
  assignee_id uuid references private.accounts,
  first_decided_at timestamptz,
  version integer not null default 1 check (version>0),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp(),
  check ((target_kind is null)=(target_id is null) and (target_id is null)=(author_id is null)),
  check (topic<>'REPORT' or target_id is not null),
  check (assignee_id<>owner_id and assignee_id is distinct from author_id or assignee_id is null)
);
create index support_owner on private.support_cases(owner_id,updated_at desc,id desc);
create index support_target on private.support_cases(target_kind,target_id);
create index support_author on private.support_cases(author_id) where author_id is not null;
create index support_assignee on private.support_cases(assignee_id,updated_at desc) where assignee_id is not null;
create index support_queue on private.support_cases(topic,updated_at desc,id desc) where status<>'CLOSED';
create unique index support_open_report on private.support_cases(owner_id,target_kind,target_id,author_id)
  where topic='REPORT' and first_decided_at is null;

create table private.support_events (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references private.support_cases,
  version integer not null check (version>0),
  actor_id uuid not null references private.accounts,
  role text not null check (role in ('OWNER','AGENT')),
  kind text not null check (kind in ('OPEN','COMMENT','CLAIM','REQUEST','DECIDE','APPEAL','CLOSE')),
  body text check (length(body) between 1 and 3000),
  media_id uuid unique references private.media,
  created_at timestamptz not null default clock_timestamp(),
  unique(case_id,version)
);
create index support_by_actor on private.support_events(actor_id,created_at desc);
create table private.support_decisions (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references private.support_cases,
  event_id uuid not null unique references private.support_events,
  operator_id uuid not null references private.accounts,
  outcome text not null check (outcome in ('ACCEPTED','REJECTED')),
  reason text not null check (reason in ('RESOLVED','RULE_BREACH','NO_BREACH','INSUFFICIENT','PRIVACY')),
  explanation text not null check (length(explanation) between 12 and 3000),
  prior_id uuid unique references private.support_decisions,
  created_at timestamptz not null default clock_timestamp()
);
create unique index support_initial_decision on private.support_decisions(case_id) where prior_id is null;
create index support_decision_case on private.support_decisions(case_id);
create index support_decided_by on private.support_decisions(operator_id,created_at desc);
create table private.support_views (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references private.support_cases,
  viewer_id uuid not null references private.accounts,
  version integer not null,
  session_id uuid not null,
  grant_id uuid,
  viewed_at timestamptz not null default clock_timestamp()
);
create index support_view_lookup on private.support_views(case_id,viewer_id,version,session_id,viewed_at desc);
create index support_view_actor on private.support_views(viewer_id,viewed_at desc);

alter table private.support_cases enable row level security;
alter table private.support_agents enable row level security;
alter table private.support_events enable row level security;
alter table private.support_decisions enable row level security;
alter table private.support_views enable row level security;
revoke all on private.support_cases,private.support_agents,private.support_events,private.support_decisions,
  private.support_views from public,anon,authenticated,service_role;

-- Grant revocation must invalidate visible staff queues, not just future writes.
create function private.support_grants_changed() returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op<>'INSERT' then perform private.signal(old.user_id,'support'); end if;
  if tg_op='INSERT' or (tg_op='UPDATE' and old.user_id<>new.user_id)
    then perform private.signal(new.user_id,'support'); end if;
  if tg_op='DELETE' then return old; end if;
  new.grant_id:=gen_random_uuid();
  return new;
end $$;
create trigger support_grant_signal before insert or update or delete on private.support_agents
  for each row execute function private.support_grants_changed();

create function private.support_agent(actor uuid,c private.support_cases) returns boolean
language sql stable set search_path = '' as $$
  select private.allowed(actor) and actor<>(c).owner_id and actor is distinct from (c).author_id
    and exists (select from private.support_agents a where a.user_id=actor and a.scope=(c).topic
      and a.revoked_at is null and a.granted_at<=now() and a.expires_at>now() and (
        not exists(select from private.support_events e where e.case_id=(c).id and e.kind='APPEAL')
        or (a.can_appeal and not exists(select from private.support_decisions d
          where d.case_id=(c).id and d.prior_id is null and d.operator_id=actor))))
$$;
create function private.support_audited(actor uuid,c private.support_cases) returns boolean
language sql stable set search_path = '' as $$
  select (c).owner_id=actor or ((c).assignee_id is not null and (c).assignee_id=actor and (c).status<>'CLOSED'
    and private.support_agent(actor,c) and exists(
      select from private.support_views v join private.support_agents a
        on a.user_id=v.viewer_id and a.grant_id=v.grant_id and a.scope=(c).topic
      where v.case_id=(c).id and v.viewer_id=actor
        and v.version=(c).version and v.session_id=(auth.jwt()->>'session_id')::uuid
        and v.viewed_at>now()-interval '2 minutes'))
$$;
create function private.support_media_visible(actor uuid,media_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.support_events e join private.support_cases c on c.id=e.case_id
    where e.media_id=$2 and private.support_audited(actor,c))
$$;
create function private.support_claimable(actor uuid,c private.support_cases) returns boolean
language sql stable set search_path = '' as $$
  select (c).status in ('RECEIVED','IN_REVIEW','WAITING','APPEAL') and private.support_agent(actor,c)
    and ((c).assignee_id is null or not private.support_agent((c).assignee_id,c))
$$;
-- Replace in the moderation migration. The decision must never grant the
-- reporter access to any protected record or reveal them to the reported party.
create function private.support_effect(decision_id uuid) returns void
language plpgsql set search_path = '' as $$
begin return; end $$;

create function private.support_target(actor uuid,body jsonb) returns private.support_cases
language plpgsql stable set search_path = '' as $$
declare c private.support_cases; ref text;
begin
  c.topic:=body->>'topic';
  if c.topic is null or c.topic not in ('TECHNICAL','SERVICE','REPORT','SAFETY','PRIVACY')
    then perform private.fail('INVALID_INPUT'); end if;
  foreach ref in array array['taskId','personId','agreementId','messageId','questionId','answerId','reviewId'] loop
    if body?ref then
      if c.target_kind is not null or body->>ref is null then perform private.fail('INVALID_INPUT'); end if;
      c.target_kind:=upper(left(ref,length(ref)-2));
      c.target_id:=(body->>ref)::uuid;
    end if;
  end loop;
  if (body?'authorId')<>(body?'reviewId') then perform private.fail('INVALID_INPUT'); end if;
  if c.target_kind is null then
    if c.topic='REPORT' then perform private.fail('INVALID_INPUT'); end if;
    return c;
  end if;
  case c.target_kind
    when 'TASK' then
      select j.owner_id,j.version,j.title||E'\n'||j.description into c.author_id,c.target_version,c.target_excerpt
        from private.jobs j where j.id=c.target_id and private.visible_job(actor,j);
    when 'PERSON' then
      select a.id,a.version,a.display_name into c.author_id,c.target_version,c.target_excerpt
        from private.accounts a where a.id=c.target_id and private.allowed(a.id) and not private.is_blocked(actor,a.id);
    when 'AGREEMENT' then
      select case when g.owner_id=actor then g.worker_id else g.owner_id end,g.version,g.state
        into c.author_id,c.target_version,c.target_excerpt from private.agreements g
        where g.id=c.target_id and actor in (g.owner_id,g.worker_id);
    when 'MESSAGE' then
      select p.author_id,p.position,coalesce(p.text_body,p.kind) into c.author_id,c.target_version,c.target_excerpt
        from private.posts p join private.threads t on t.id=p.thread_id where p.id=c.target_id and
         private.can_chat(actor,t,false) and private.post_allowed(actor,t,p);
    when 'REVIEW' then
      select r.author_id,r.score::text||'/5 '||coalesce(r.comment,'') into c.author_id,c.target_excerpt
        from private.reviews r where r.agreement_id=c.target_id and r.author_id=(body->>'authorId')::uuid
          and ((r.author_id=actor and c.topic='PRIVACY') or (private.review_public(r)
            and not private.is_blocked(actor,r.author_id) and not private.is_blocked(actor,r.recipient_id)
            and private.allowed(r.recipient_id)));
    when 'QUESTION','ANSWER' then
      c.author_id:=case when c.target_kind='QUESTION' then private.support_question_author(actor,c.target_id)
        else private.support_answer_author(actor,c.target_id) end;
      c.target_excerpt:=private.support_question_excerpt(actor,c.target_id,c.target_kind='ANSWER');
    else perform private.fail('INVALID_INPUT');
  end case;
  if c.author_id is null or (c.topic='REPORT' and c.author_id=actor)
    then perform private.fail('UNAVAILABLE'); end if;
  return c;
end $$;

create function private.support_summary(actor uuid,c private.support_cases) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object('id',(c).id,'number',(c).case_number,'topic',(c).topic,'targetKind',(c).target_kind,
    'status',(c).status,'version',(c).version,'updatedAt',(c).updated_at,
    'canClaim',(c).owner_id<>actor and private.support_claimable(actor,c),
    'unread',not exists(select from private.support_views v where v.case_id=(c).id
      and v.viewer_id=actor and v.version=(c).version))
$$;

create function private.read_support(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  c private.support_cases;
  items jsonb;
  staff boolean;
  staff_until timestamptz;
  cursor_id uuid:=(body->>'before')::uuid;
  cursor_at timestamptz;
  cutoff integer;
  mine boolean;
  prior boolean;
begin
  perform private.check_account(actor);
  select min(a.expires_at) into staff_until from private.support_agents a where a.user_id=actor
    and a.revoked_at is null and a.granted_at<=now() and a.expires_at>now();
  staff:=staff_until is not null;
  if op in ('support.inbox','support.queue') then
    if op='support.queue' and not staff then perform private.fail('UNAVAILABLE'); end if;
    if cursor_id is not null then
      select x.updated_at into cursor_at from private.support_cases x where x.id=cursor_id and (
        (op='support.inbox' and x.owner_id=actor) or (op='support.queue' and x.status<>'CLOSED'
          and private.support_agent(actor,x) and (x.assignee_id=actor or private.support_claimable(actor,x))));
      if not found then perform private.fail('UNAVAILABLE'); end if;
    end if;
    select coalesce(jsonb_agg(private.support_summary(actor,page::private.support_cases) order by page.updated_at desc,page.id desc),'[]')
      into items from (
        select x.* from private.support_cases x where (
          (op='support.inbox' and x.owner_id=actor) or
          (op='support.queue' and x.status<>'CLOSED' and private.support_agent(actor,x)
            and (x.assignee_id=actor or private.support_claimable(actor,x))))
          and (cursor_id is null or (x.updated_at,x.id)<(cursor_at,cursor_id))
        order by x.updated_at desc,x.id desc limit 31
      ) page;
    return jsonb_build_object('items',items-30,'hasMore',jsonb_array_length(items)>30,
      'staff',staff,'staffUntil',staff_until);
  elsif op='support.get' then
    select * into c from private.support_cases x where x.id=(body->>'caseId')::uuid;
    if not found or private.support_audited(actor,c) is not true then perform private.fail('UNAVAILABLE'); end if;
    mine:=c.owner_id=actor;
    if (body?'version') and (body->>'version')::integer is distinct from c.version
      then perform private.fail('STALE'); end if;
    if not mine then
      select a.expires_at into staff_until from private.support_agents a where a.user_id=actor and a.scope=c.topic;
    end if;
    prior:=exists(select from private.support_events e where e.case_id=c.id and e.kind='APPEAL');
    cutoff:=least(c.version+1,coalesce((body->>'beforeVersion')::integer,c.version+1));
    select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'kind',e.kind,'role',e.role,'version',e.version,
      'text',e.body,'mediaId',e.media_id,'createdAt',e.created_at,'outcome',d.outcome,'reason',d.reason)
      order by e.version),'[]') into items
      from private.support_events e left join private.support_decisions d on d.event_id=e.id
      where e.case_id=c.id and e.version<cutoff and e.version>=cutoff-30;
    return private.support_summary(actor,c)||jsonb_build_object(
      'mine',mine,'events',items,'hasEarlier',cutoff>31,'appealed',prior,
      'canAppeal',mine and c.status in ('DECIDED','CLOSED') and not prior,
      'canReply',c.status in ('RECEIVED','IN_REVIEW','WAITING','APPEAL'),
      'canDecide',not mine and c.status in ('IN_REVIEW','WAITING'),
      'canClose',c.status='DECIDED',
      'staffUntil',case when not mine then staff_until end,
      'excerpt',case when not mine then c.target_excerpt end);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create function private.write_support(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  c private.support_cases;
  target private.support_cases;
  mine boolean;
  kind_value text;
  message text:=nullif(btrim(normalize(body->>'text',NFC),E' \n\r\t'),'');
  photo uuid:=(body->>'mediaId')::uuid;
  next_status text;
  agent uuid;
  sid uuid:=(auth.jwt()->>'session_id')::uuid;
  event_id uuid;
  decision uuid;
  previous uuid;
  last_agent uuid;
begin
  perform private.check_account(actor);
  if length(message)>3000 or translate(message,E'\r\n\t','') ~ '[[:cntrl:]]'
    then perform private.fail('INVALID_INPUT'); end if;
  if op='support.create' then
    perform private.throttle(actor,'support.create',6,3600);
    perform private.throttle(actor,'support.create.daily',20,86400);
    target:=private.support_target(actor,body);
    if message is null or length(message)<5 then perform private.fail('INVALID_INPUT'); end if;
    begin
      insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id,target_version,target_excerpt)
        values(actor,target.topic,target.target_kind,target.target_id,target.author_id,target.target_version,target.target_excerpt)
        returning * into c;
    exception when unique_violation then perform private.fail('REPORT_EXISTS'); end;
    mine:=true;
    kind_value:='OPEN';
  else
    select * into c from private.support_cases x where x.id=(body->>'caseId')::uuid for update;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    mine:=c.owner_id=actor;
    if not mine then
      if op='support.claim' then
        if private.support_claimable(actor,c) is not true then perform private.fail('UNAVAILABLE'); end if;
      elsif c.assignee_id is distinct from actor or c.status='CLOSED' or private.support_agent(actor,c) is not true then
        perform private.fail('UNAVAILABLE');
      end if;
    end if;
    if op='support.view' then
      if sid is null or not exists(select from auth.sessions s where s.id=sid and s.user_id=actor)
        then perform private.fail('SESSION_EXPIRED'); end if;
      perform private.throttle(actor,'support.view',120,600);
      insert into private.support_views(case_id,viewer_id,session_id,version,grant_id)
        values(c.id,actor,sid,c.version,case when not mine then
          (select a.grant_id from private.support_agents a where a.user_id=actor and a.scope=c.topic) end);
      return jsonb_build_object('id',c.id,'version',c.version);
    end if;
    if (body->>'version')::integer is distinct from c.version then perform private.fail('STALE'); end if;
    if not mine and op<>'support.claim' and private.support_audited(actor,c) is not true
      then perform private.fail('UNAVAILABLE'); end if;
    perform private.throttle(actor,'support.reply',24,600);
    select d.id into previous from private.support_decisions d where d.case_id=c.id and d.prior_id is null;
    last_agent:=c.assignee_id;
    agent:=c.assignee_id;
    if op='support.claim' and not mine then
      agent:=actor;
      kind_value:='CLAIM';
      next_status:='IN_REVIEW';
      message:=null;
    elsif op='support.reply' and c.status in ('RECEIVED','IN_REVIEW','WAITING','APPEAL') then
      if message is null and photo is null then perform private.fail('INVALID_INPUT'); end if;
      kind_value:='COMMENT';
      next_status:=case when c.status='WAITING' then 'IN_REVIEW' else c.status end;
    elsif op='support.request' and not mine and c.status in ('IN_REVIEW','WAITING') then
      if message is null then perform private.fail('INVALID_INPUT'); end if;
      kind_value:='REQUEST';
      next_status:='WAITING';
    elsif op='support.decide' and not mine and c.status in ('IN_REVIEW','WAITING') then
      if message is null or length(message)<12 or coalesce(body->>'outcome','') not in ('ACCEPTED','REJECTED')
        or coalesce(body->>'reason','') not in ('RESOLVED','RULE_BREACH','NO_BREACH','INSUFFICIENT','PRIVACY')
        then perform private.fail('INVALID_INPUT'); end if;
      if (body->>'outcome'='ACCEPTED') is distinct from (body->>'reason' in ('RESOLVED','RULE_BREACH','PRIVACY'))
        then perform private.fail('INVALID_INPUT'); end if;
      if ((body->>'reason')='RULE_BREACH' and (c.topic not in ('REPORT','SAFETY') or c.target_id is null))
        or ((body->>'reason')='PRIVACY' and c.topic<>'PRIVACY')
        or ((body->>'reason')='RESOLVED' and c.topic in ('REPORT','PRIVACY'))
        then perform private.fail('INVALID_INPUT'); end if;
      kind_value:='DECIDE';
      next_status:='DECIDED';
    elsif op='support.appeal' and mine and c.status in ('DECIDED','CLOSED') and previous is not null
      and not exists(select from private.support_events e where e.case_id=c.id and e.kind='APPEAL') then
      if message is null or length(message)<5 then perform private.fail('INVALID_INPUT'); end if;
      kind_value:='APPEAL';
      next_status:='APPEAL';
      agent:=null;
    elsif op='support.close' and c.status='DECIDED' then
      kind_value:='CLOSE';
      next_status:='CLOSED';
      message:=null;
    else perform private.fail('UNAVAILABLE'); end if;

    update private.support_cases set version=version+1,status=next_status,assignee_id=agent,
      first_decided_at=case when kind_value='DECIDE' and previous is null then clock_timestamp() else first_decided_at end,
      updated_at=clock_timestamp() where id=c.id returning * into c;
  end if;

  if photo is not null then
    if not mine or kind_value not in ('OPEN','COMMENT','APPEAL') then perform private.fail('INVALID_INPUT'); end if;
    perform private.attach_media(actor,photo,'SUPPORT_PHOTO');
  end if;
  insert into private.support_events(case_id,version,actor_id,role,kind,body,media_id)
    values(c.id,c.version,actor,case when mine then 'OWNER' else 'AGENT' end,kind_value,message,photo)
    returning id into event_id;
  if kind_value='DECIDE' then
    insert into private.support_decisions(case_id,event_id,operator_id,outcome,reason,explanation,prior_id)
      values(c.id,event_id,actor,body->>'outcome',body->>'reason',message,previous) returning id into decision;
    perform private.support_effect(decision);
  end if;
  if not mine and kind_value in ('COMMENT','REQUEST','DECIDE','CLOSE') then
    perform private.notify(c.owner_id,'SUPPORT',jsonb_build_object('caseId',c.id),'support:'||event_id);
  end if;
  perform private.signal(c.owner_id,'support',c.id);
  if c.assignee_id is not null then perform private.signal(c.assignee_id,'support',c.id); end if;
  if last_agent is not null and last_agent is distinct from c.assignee_id then
    perform private.signal(last_agent,'support');
  end if;
  if kind_value in ('OPEN','APPEAL') then
    for agent in select a.user_id from private.support_agents a where a.scope=c.topic
      and private.support_claimable(a.user_id,c) order by a.user_id loop
      perform private.signal(agent,'support');
    end loop;
  end if;
  return jsonb_build_object('id',c.id,'version',c.version);
end $$;
