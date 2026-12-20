-- Enforcement is additive. It never rewrites the source post, account,
-- contract or built-in hidden flag. Lifting one order must respect the rest.
alter table private.support_cases add column material_digest bytea;
alter table private.support_cases add column material_ids uuid[] not null default '{}';
alter table private.support_decisions add column public_basis text check
  (public_basis in ('ABUSE','PERSONAL_DATA','SPAM','DANGER','DECEPTION'));

create table private.support_measures (
  id uuid primary key default gen_random_uuid(),
  source_decision_id uuid not null unique references private.support_decisions,
  subject_id uuid not null references private.accounts,
  target_kind text not null check(target_kind in ('PERSON','TASK','MESSAGE','QUESTION','ANSWER','REVIEW','AGREEMENT')),
  target_id uuid not null,
  basis text not null check(basis in ('ABUSE','PERSONAL_DATA','SPAM','DANGER','DECEPTION','PRIVACY')),
  other_id uuid references private.accounts,
  notice_case_id uuid unique references private.support_cases,
  created_at timestamptz not null default clock_timestamp(),
  lifted_by uuid references private.support_decisions,
  lifted_at timestamptz,
  check ((target_kind='AGREEMENT')=(other_id is not null)),
  check ((basis='PRIVACY')=(notice_case_id is null)),
  check ((lifted_at is null)=(lifted_by is null)),
  check (subject_id<>other_id)
);
alter table private.support_measures enable row level security;
revoke all on private.support_measures from public,anon,authenticated,service_role;
create index support_subject_history on private.support_measures(subject_id,created_at);
create index support_other_history on private.support_measures(other_id) where other_id is not null;
create index support_lift_order on private.support_measures(lifted_by) where lifted_by is not null;
create index support_restriction on private.support_measures(target_kind,target_id,subject_id) where lifted_at is null;
create index support_contact on private.support_measures(subject_id,other_id)
  where target_kind='AGREEMENT' and lifted_at is null;
create index support_evidence on private.support_cases using gin(material_ids) where assignee_id is not null;

create function private.restricted(kind text,ref uuid,author uuid default null) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.support_measures m where m.target_kind=$1 and m.target_id=$2
    and m.lifted_at is null and ($3 is null or m.subject_id=$3))
$$;
create or replace function private.profile_restricted(person_id uuid) returns boolean
language sql stable set search_path = '' as $$ select not private.allowed($1) or private.restricted('PERSON',$1) $$;
create function private.task_restricted(job_id uuid) returns boolean
language sql stable set search_path = '' as $$ select private.restricted('TASK',$1) $$;
create or replace function private.contact_restricted(owner_id uuid,worker_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select private.is_blocked($1,$2) or exists(select from private.support_measures m
    where m.target_kind='AGREEMENT' and m.lifted_at is null and
      ((m.subject_id=$1 and m.other_id=$2) or (m.subject_id=$2 and m.other_id=$1)))
$$;

-- Only what the reporter could see. Never snapshot exact pins, addresses,
-- private account fields, peer contact details, or an entire chat.
create function private.support_material(kind text,ref uuid,author uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
declare value jsonb;
begin
  case kind
    when 'PERSON' then
      select jsonb_build_object('name',a.display_name,'bio',case when w.active then w.bio end,
        'media',array_remove(array[a.avatar_id],null)) into value
        from private.accounts a left join private.work_profiles w on w.user_id=a.id
        where a.id=ref and a.id=author and a.status='ACTIVE';
    when 'TASK' then
      select jsonb_build_object('title',j.title,'description',j.description,'media',j.media_ids) into value
        from private.jobs j where j.id=ref and j.owner_id=author;
    when 'MESSAGE' then
      select jsonb_build_object('text',p.text_body,'media',array_remove(array[p.media_id],null)) into value
        from private.posts p where p.id=ref and p.author_id=author;
    when 'QUESTION' then
      select jsonb_build_object('text',q.question) into value from private.task_questions q
        where q.id=ref and q.author_id=author;
    when 'ANSWER' then
      select jsonb_build_object('text',q.answer) into value from private.task_questions q
        join private.jobs j on j.id=q.job_id where q.id=ref and j.owner_id=author and q.answer is not null;
    when 'REVIEW' then
      select jsonb_build_object('text',r.comment,'score',r.score) into value from private.reviews r
        where r.agreement_id=ref and r.author_id=author;
    when 'AGREEMENT' then
      select jsonb_build_object('agreement',g.id) into value from private.agreements g
        where g.id=ref and author in (g.owner_id,g.worker_id);
    else return null;
  end case;
  return value;
end $$;

create function private.support_capture() returns trigger language plpgsql set search_path = '' as $$
declare item jsonb;
begin
  -- The notice is an independent, sanitized projection of a decision.
  if new.status<>'RECEIVED' or new.target_id is null then return new; end if;
  item:=private.support_material(new.target_kind,new.target_id,new.author_id);
  if item is null then perform private.fail('UNAVAILABLE'); end if;
  new.material_digest:=extensions.digest(item::text,'sha256');
  if new.topic in ('REPORT','SAFETY') or (new.topic='PRIVACY' and new.author_id=new.owner_id) then
    new.material_ids:=array(select uid::uuid from jsonb_array_elements_text(item->'media') uid);
    if new.target_kind='PERSON' then new.target_excerpt:=concat_ws(E'\n',item->>'name',item->>'bio'); end if;
  end if;
  return new;
end $$;
create trigger support_capture before insert on private.support_cases for each row execute function private.support_capture();

create function private.support_current(c private.support_cases) returns boolean
language sql stable set search_path = '' as $$
  select (c).material_digest is not null and coalesce((c).material_digest=extensions.digest(
    private.support_material((c).target_kind,(c).target_id,(c).author_id)::text,'sha256'),false)
$$;

-- A staff member who reported a violation is also conflicted on the affected
-- author's separate appeal, even if their job permissions change afterwards.
alter function private.support_agent(uuid,private.support_cases) rename to support_scope;
create function private.support_agent(actor uuid,c private.support_cases) returns boolean
language sql stable set search_path = '' as $$
  select private.support_scope(actor,c) and not private.contact_restricted(actor,(c).owner_id)
    and ((c).author_id is null or not private.contact_restricted(actor,(c).author_id))
    and not exists(
    select from private.support_measures m join private.support_decisions d on d.id=m.source_decision_id
      join private.support_cases source on source.id=d.case_id
      where m.notice_case_id=(c).id and (actor=source.owner_id
        or exists(select from private.support_events e where e.case_id=source.id and e.actor_id=actor)))
$$;

create function private.support_evidence_visible(actor uuid,media_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.support_cases c where c.assignee_id=actor and c.owner_id<>actor
    and c.material_ids @> array[$2] and c.status in ('IN_REVIEW','WAITING')
    and private.support_audited(actor,c) and private.support_current(c))
$$;

-- Invalidate private views without publishing case ids or reporter metadata.
create function private.support_refresh(m private.support_measures) returns void
language plpgsql set search_path = '' as $$
declare peer uuid; job uuid;
begin
  perform private.signal(m.subject_id,'account');
  case m.target_kind
    when 'AGREEMENT' then perform private.signal(m.other_id,'account');
    when 'REVIEW' then
      select r.recipient_id into peer from private.reviews r where r.agreement_id=m.target_id and r.author_id=m.subject_id;
      if peer is not null then perform private.signal(peer,'account'); end if;
    when 'MESSAGE' then
      for peer in select h.member from private.posts p join private.threads t on t.id=p.thread_id
        cross join lateral private.chat_members(t) h where p.id=m.target_id order by h.member
      loop perform private.signal(peer,'messages'); end loop;
    when 'QUESTION','ANSWER','TASK' then
      if m.target_kind='TASK' then job:=m.target_id;
      else select q.job_id into job from private.task_questions q where q.id=m.target_id; end if;
      for peer in select j.owner_id from private.jobs j where j.id=job
        union select a.worker_id from private.applications a where a.job_id=job
        union select q.author_id from private.task_questions q where q.job_id=job order by 1
      loop perform private.signal(peer,'tasks'); end loop;
    else null;
  end case;
end $$;

create function private.support_lift(m private.support_measures,d private.support_decisions) returns void
language plpgsql set search_path = '' as $$
declare v integer;
begin
  update private.support_measures x set lifted_at=clock_timestamp(),lifted_by=d.id
    where x.id=m.id and x.lifted_at is null;
  if not found then return; end if;
  perform private.support_refresh(m);
  if m.notice_case_id is not null and d.case_id<>m.notice_case_id then
    update private.support_cases set status='CLOSED',version=version+1,updated_at=clock_timestamp()
      where id=m.notice_case_id returning version into v;
    insert into private.support_events(case_id,version,role,actor_id,kind)
      values(m.notice_case_id,v,'AGENT',d.operator_id,'CLOSE');
    perform private.notify(m.subject_id,'SUPPORT',jsonb_build_object('caseId',m.notice_case_id),'measure-lift:'||m.id);
    perform private.signal(m.subject_id,'support',m.notice_case_id);
  end if;
end $$;

create or replace function private.support_effect(decision_id uuid) returns void
language plpgsql set search_path = '' as $$
declare
  c private.support_cases; d private.support_decisions; m private.support_measures;
  notice uuid; event uuid; basis text; other uuid;
begin
  select * into strict d from private.support_decisions x where x.id=decision_id;
  select * into strict c from private.support_cases x where x.id=d.case_id for update;
  -- Author appeal. A favorable decision lifts this precise measure only.
  select * into m from private.support_measures x where x.notice_case_id=c.id for update;
  if found then
    if m.lifted_at is not null or d.prior_id is null or d.reason not in ('RESOLVED','INSUFFICIENT')
      then perform private.fail('UNAVAILABLE'); end if;
    if d.outcome='ACCEPTED' then perform private.support_lift(m,d); end if;
    return;
  end if;
  if d.reason='RULE_BREACH' and d.outcome='ACCEPTED' and c.topic in ('REPORT','SAFETY') then
    if c.author_id is null or c.author_id=c.owner_id or d.public_basis is null
      then perform private.fail('INVALID_INPUT'); end if;
    basis:=d.public_basis;
  elsif d.reason='PRIVACY' and d.outcome='ACCEPTED' and c.topic='PRIVACY'
    and c.author_id=c.owner_id and c.target_kind<>'AGREEMENT' then
    basis:='PRIVACY';
  end if;
  -- Reconsidering the original report never creates a second order for
  -- an already-acted-on decision and cannot resurrect a lifted order.
  if d.prior_id is not null then
    select * into m from private.support_measures x where x.source_decision_id=d.prior_id;
    if found then
      if basis is null then
        -- Always lock the separate notice before its order. Its owner may
        -- simultaneously request independent reconsideration.
        if m.notice_case_id is not null then
          perform 1 from private.support_cases x where x.id=m.notice_case_id for update;
        end if;
        perform private.support_lift(m,d);
      end if;
      return;
    end if;
  end if;
  if basis is null then return; end if;
  -- Fail closed on stale evidence. Lock mutable records before the final
  -- comparison. Assignment and sending also take the corresponding job lock.
  case c.target_kind
    when 'PERSON' then
      perform 1 from private.accounts a where a.id=c.author_id for update;
      perform 1 from private.work_profiles w where w.user_id=c.author_id for update;
    when 'TASK' then perform 1 from private.jobs j where j.id=c.target_id for update;
    when 'MESSAGE' then perform 1 from private.posts p where p.id=c.target_id for update;
    when 'QUESTION','ANSWER' then perform 1 from private.task_questions q where q.id=c.target_id for update;
    when 'REVIEW' then perform 1 from private.reviews r
      where r.agreement_id=c.target_id and r.author_id=c.author_id for update;
    when 'AGREEMENT' then
      perform 1 from private.jobs j join private.agreements g on g.job_id=j.id
        where g.id=c.target_id and c.owner_id in (g.worker_id,g.owner_id)
          and c.author_id in (g.worker_id,g.owner_id) for update of j;
      if not found then perform private.fail('UNAVAILABLE'); end if;
      other:=c.owner_id;
      perform private.lock_pair(c.author_id,other);
    else perform private.fail('INVALID_INPUT');
  end case;
  if private.support_current(c) is not true then perform private.fail('TARGET_CHANGED'); end if;
  if basis<>'PRIVACY' then
    -- No submitted text, reporter identity, original case id or prior event
    -- is included in this separate case. It follows the normal appeal flow.
    insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id,target_version,
        target_excerpt,status,first_decided_at,material_digest,material_ids)
      values(c.author_id,'SAFETY',c.target_kind,c.target_id,c.author_id,c.target_version,
        c.target_excerpt,'DECIDED',clock_timestamp(),c.material_digest,c.material_ids)
      returning id into notice;
    insert into private.support_events(case_id,version,actor_id,role,kind)
      values(notice,1,d.operator_id,'AGENT','DECIDE') returning id into event;
    insert into private.support_decisions(case_id,event_id,operator_id,outcome,reason,explanation,public_basis)
      values(notice,event,d.operator_id,'ACCEPTED','RULE_BREACH','Ograničenje sadržaja ili kontakta.',basis);
  end if;
  insert into private.support_measures(source_decision_id,subject_id,target_kind,target_id,basis,other_id,notice_case_id)
    values(d.id,c.author_id,c.target_kind,c.target_id,basis,other,notice) returning * into m;
  perform private.support_refresh(m);
  if notice is not null then
    perform private.notify(m.subject_id,'SUPPORT',jsonb_build_object('caseId',notice),'measure:'||m.id);
    perform private.signal(m.subject_id,'support',notice);
  end if;
end $$;

alter function private.read_support(uuid,text,jsonb) rename to read_support_core;
create function private.read_support(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  result jsonb:=private.read_support_core(actor,op,body);
  c private.support_cases;
  m private.support_measures;
  attachments jsonb:='[]'::jsonb;
  current_material boolean;
begin
  if op<>'support.get' then return result; end if;
  select * into strict c from private.support_cases x where x.id=(body->>'caseId')::uuid;
  select * into m from private.support_measures x where x.notice_case_id=c.id;
  if m.id is not null then
    result:=result||jsonb_build_object('notice',jsonb_build_object('basis',m.basis,'active',m.lifted_at is null,
      'excerpt',case when c.owner_id=actor and c.target_kind<>'AGREEMENT' then c.target_excerpt end),
      'canAppeal',m.lifted_at is null and (result->>'canAppeal')::boolean);
  end if;
  if c.owner_id=actor then return result; end if;
  current_material:=private.support_current(c);
  if c.status in ('IN_REVIEW','WAITING') and current_material then
    select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'kind',f.kind,'durationMs',f.duration_ms)
      order by array_position(c.material_ids,f.id)),'[]') into attachments
      from private.media f where f.id=any(c.material_ids) and f.state='ATTACHED'
        and f.owner_id=c.author_id and private.allowed(f.owner_id) and not private.contact_restricted(actor,f.owner_id);
  end if;
  return result||jsonb_build_object('evidence',attachments,
    'canRestrict',current_material and c.topic in ('REPORT','SAFETY') and c.owner_id<>c.author_id,
    'ownPrivacy',c.topic='PRIVACY' and c.author_id=c.owner_id and c.target_kind<>'AGREEMENT',
    'targetChanged',c.target_id is not null and m.id is null and not current_material);
end $$;

-- Existing signatures stay intact. A restricted listing cannot receive new
-- applications or reappear in map clusters. Parties keep contract operations.
create or replace function private.is_open(j private.jobs) returns boolean
language sql stable set search_path = '' as $$
  select j.state='OPEN' and j.closes_at>now() and cardinality(j.free_slots)>0
    and not private.task_restricted(j.id)
$$;

create or replace function private.visible_job(actor uuid,j private.jobs) returns boolean
language sql stable set search_path = '' as $$
  select j.owner_id=actor or (
    not private.contact_restricted(actor,j.owner_id) and (
      exists(select from private.agreements g where g.worker_id=actor and g.job_id=j.id and g.state<>'CANCELLED')
      or (not private.task_restricted(j.id) and (
        exists(select from private.applications a where a.worker_id=actor and a.job_id=j.id)
        or (private.is_open(j) and private.allowed(j.owner_id) and exists(
          select from private.accounts a where a.id=actor and
            (private.route_allowed(a.market,j,'PRIVATE') or private.route_allowed(a.market,j,'BUSINESS'))
        ))
      ))
    )
  )
$$;

alter function private.job_detail(uuid,private.jobs) rename to job_detail_core;
create function private.job_detail(actor uuid,j private.jobs) returns jsonb
language sql stable set search_path = '' as $$
  select private.job_detail_core(actor,j)||case when private.task_restricted(j.id)
    then jsonb_build_object('description','','handoff',null,'mediaIds','[]'::jsonb,'exactPlaces',null)
    else '{}'::jsonb end
$$;

alter function private.work_view(uuid,uuid) rename to work_view_core;
create function private.work_view(actor uuid,target_user uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  if actor<>target_user and (private.profile_restricted(target_user) or private.contact_restricted(actor,target_user))
    then perform private.fail('UNAVAILABLE'); end if;
  return private.work_view_core(actor,target_user);
end $$;

alter function private.support_target(uuid,jsonb) rename to support_target_core;
create function private.support_target(actor uuid,body jsonb) returns private.support_cases
language plpgsql stable set search_path = '' as $$
declare c private.support_cases:=private.support_target_core(actor,body);
begin
  if actor<>c.author_id and (private.restricted(c.target_kind,c.target_id,c.author_id)
      or (c.target_kind<>'AGREEMENT' and private.contact_restricted(actor,c.author_id)))
    then perform private.fail('UNAVAILABLE'); end if;
  return c;
end $$;

-- A reviewer can inspect only the exact attached evidence from the current
-- snapshot of an assigned case, never other files in that profile or thread.
alter function private.media_visible(uuid,uuid) rename to domain_media_visible;
create function private.media_visible(actor uuid,media_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.media f where f.id=$2 and f.state='ATTACHED'
    and not private.contact_restricted(actor,f.owner_id) and (
      (f.kind in ('AVATAR','TASK_PHOTO','MESSAGE_PHOTO','MESSAGE_VOICE')
        and private.support_evidence_visible(actor,$2))
      or (private.domain_media_visible(actor,$2)
        and (f.owner_id=actor or f.kind<>'AVATAR' or not private.profile_restricted(f.owner_id))
        and (f.owner_id=actor or f.kind<>'TASK_PHOTO' or not exists(
          select from private.jobs j where j.media_ids @> array[$2] and private.task_restricted(j.id))))
    ))
$$;

alter function private.alert_target_allowed(uuid,text,jsonb) rename to domain_alert_target;
create function private.alert_target_allowed(recipient uuid,kind text,data jsonb) returns boolean
language sql stable set search_path = '' as $$
  select private.domain_alert_target(recipient,kind,data)
    and (not (data?'actorId') or not private.contact_restricted(recipient,(data->>'actorId')::uuid))
    and (kind not in ('TASK_MATCH','APPLICATION','OFFER','QUESTION')
      or not private.task_restricted((data->>'taskId')::uuid))
    and (kind<>'QUESTION' or not private.restricted('ANSWER',(data->>'questionId')::uuid))
    and (kind<>'REVIEW' or not private.restricted('REVIEW',(data->>'agreementId')::uuid,(data->>'actorId')::uuid))
$$;

create or replace function private.review_public(r private.reviews) returns boolean
language sql stable set search_path = '' as $$
  select not r.hidden and not private.restricted('REVIEW',r.agreement_id,r.author_id) and exists(
    select from private.agreements g where g.id=r.agreement_id and g.state='DONE' and (
      g.done_at+interval '336 hours'<=now() or exists(
        select from private.reviews other where other.agreement_id=r.agreement_id and other.author_id=r.recipient_id)))
$$;

create or replace function private.person(person_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object('id',a.id,
    'name',case when a.status='ACTIVE' and not private.profile_restricted(a.id) then a.display_name else null end,
    'avatarId',case when a.status='ACTIVE' and not private.profile_restricted(a.id) then a.avatar_id else null end,
    'rating',r.average,'reviews',r.n)
    from private.accounts a cross join lateral (
      select count(*) n,round(avg(v.score),2) average from private.reviews v
        where v.recipient_id=a.id and private.review_public(v)
    ) r where a.id=person_id
$$;

create or replace function private.fits_job(actor uuid,j private.jobs) returns boolean
language sql stable set search_path = '' as $$
  select j.owner_id<>actor and private.is_open(j) and not private.contact_restricted(actor,j.owner_id)
    and exists(
      select from private.work_profiles p join private.accounts a on a.id=p.user_id
        join private.offers o on o.user_id=p.user_id and o.mode=j.mode
      where p.user_id=actor and p.active and a.status='ACTIVE'
        and private.route_allowed(a.market,j,o.capacity)
        and private.service_matches(j.service_id,o.service_id,j.mode,p.excluded)
        and case when j.mode='REMOTE' then private.handoff_matches(j.handoff,o.handoff,j.market)
          else exists(select from private.work_areas z where z.user_id=p.user_id
            and extensions.st_dwithin(z.center,j.public_point,p.radius_km*1000.0)) end
    )
$$;

create or replace function private.job_card(actor uuid,j private.jobs) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id',j.id,'version',j.version,'mine',j.owner_id=actor,'owner',private.person(j.owner_id),
    'title',case when private.task_restricted(j.id) then '…' else j.title end,
    'restricted',private.task_restricted(j.id),'market',j.market,'mode',j.mode,'places',case when private.task_restricted(j.id) then '[]'::jsonb else private.job_locations(j.id) end,
    'people',j.people,'free',cardinality(j.free_slots),
    'priceMode',j.price_mode,'amount',j.price_minor,'basis',j.basis,'currency',j.currency,
    'zone',j.zone,'timeKind',j.time_kind,'startsAt',j.starts_at,'endsAt',j.ends_at,
    'durationMinutes',j.duration_minutes,'publishedAt',j.published_at,'closesAt',case when isfinite(j.closes_at) then j.closes_at end,
    'state',case when j.state='OPEN' and not private.is_open(j) then 'EXPIRED' else j.state end,
    'pending',case when j.owner_id=actor then (select count(*) from private.applications a
      where a.job_id=j.id and a.state='PENDING' and private.is_open(j)
        and not private.contact_restricted(actor,a.worker_id)) end,
    'applied',(select a.state from private.applications a where a.job_id=j.id and a.worker_id=actor))
$$;

create or replace function private.check_candidate(worker uuid,j private.jobs,as_capacity text,slots integer) returns void
language plpgsql volatile set search_path = '' as $$
declare person_market text;
begin
  if worker is null or j.owner_id=worker then perform private.fail('OWN_TASK'); end if;
  perform private.lock_pair(worker,j.owner_id);
  perform private.lock_schedule(worker);
  if not private.allowed(worker) or not private.allowed(j.owner_id) or private.contact_restricted(worker,j.owner_id)
    then perform private.fail('UNAVAILABLE'); end if;
  if not private.is_open(j) or j.closes_at<=clock_timestamp() then perform private.fail('CLOSED'); end if;
  if slots is null or slots not between 1 and cardinality(j.free_slots) then perform private.fail('CAPACITY_CHANGED'); end if;
  select a.market into person_market from private.accounts a join private.work_profiles p on p.user_id=a.id
    where a.id=worker and p.active for share of p;
  if not found then perform private.fail('WORK_REQUIRED'); end if;
  if as_capacity is null or not private.route_allowed(person_market,j,as_capacity) then
    perform private.fail('CAPACITY_REQUIRED');
  end if;
  if j.time_kind='FIXED_WINDOW' and private.conflict(worker,j.starts_at,j.ends_at) then
    perform private.fail('SCHEDULE_CONFLICT');
  end if;
end $$;

create or replace function private.application_view(actor uuid,a private.applications,j private.jobs,with_job boolean) returns jsonb
language plpgsql stable set search_path = '' as $$
declare g private.agreements; blocked boolean:=private.contact_restricted(j.owner_id,a.worker_id);
begin
  if a.id is null or a.job_id<>j.id or actor not in (j.owner_id,a.worker_id) then
    perform private.fail('UNAVAILABLE');
  end if;
  select * into g from private.agreements x where x.application_id=a.id;
  return jsonb_build_object(
    'id',a.id,'version',a.version,'taskId',j.id,'taskVersion',j.version,'mine',actor=a.worker_id,
    'worker',case when not blocked or a.worker_id=actor then private.person(a.worker_id) end,
    'blocked',blocked,'capacity',a.capacity,'covers',a.covers,'amount',a.amount,'minimum',a.minimum_amount,
    'basis',a.basis,'currency',j.currency,'note',case when not blocked or a.worker_id=actor then a.note end,
    'state',case when a.state='PENDING' and not private.is_open(j) then 'EXPIRED' else a.state end,
    'appliedAt',a.applied_at,'updatedAt',a.updated_at,'agreementId',g.id,'agreementState',g.state,
    'selectionAmount',case
      when g.id is not null then g.amount
      when a.state='PENDING' and private.is_open(j) and a.covers<=cardinality(j.free_slots) then
        coalesce(private.slot_cost(j,j.free_slots[1:a.covers]),a.amount) end,
    'task',case when with_job and not blocked then private.job_card(actor,j) end
  );
end $$;

create or replace function private.chat_members(t private.threads)
returns table(member uuid,joined timestamptz,departed timestamptz)
language sql stable set search_path = '' as $$
  select j.owner_id,'-infinity'::timestamptz,null::timestamptz from private.jobs j where j.id=t.job_id
  union all
  select a.worker_id,'-infinity'::timestamptz,null::timestamptz
    from private.applications a where t.application_id=a.id
  union all
  select g.worker_id,g.agreed_at,g.done_at from private.agreements g
    where t.application_id is null and g.job_id=t.job_id and g.state<>'CANCELLED'
       and not private.contact_restricted(g.owner_id,g.worker_id)
$$;

create or replace function private.can_chat(actor uuid,t private.threads,writing boolean) returns boolean
language plpgsql stable set search_path = '' as $$
declare j private.jobs; a private.applications; g private.agreements; members integer;
begin
  if t.id is null then return false; end if;
  select * into j from private.jobs where id=t.job_id;
  if t.application_id is not null then
    select * into a from private.applications where id=t.application_id;
    if actor not in (j.owner_id,a.worker_id) or private.contact_restricted(j.owner_id,a.worker_id) then return false; end if;
    if not writing then return true; end if;
    if not private.allowed(a.worker_id) or not private.allowed(j.owner_id) then return false; end if;
    if a.state='PENDING' then
      return private.is_open(j) and (actor=j.owner_id or t.last_position>0);
    end if;
    return exists(select from private.agreements x where x.application_id=a.id and x.state not in ('CANCELLED','DONE'));
  end if;
  if actor<>j.owner_id then
    select * into g from private.agreements x where x.job_id=j.id and x.worker_id=actor;
    if not found or g.state='CANCELLED' or private.contact_restricted(actor,j.owner_id) or (writing and g.state='DONE')
      then return false; end if;
  end if;
  if not writing and t.last_position>0 then return true; end if;
  if not private.allowed(j.owner_id) then return false; end if;
  select count(*) into members from private.agreements x where x.job_id=j.id and x.state not in ('CANCELLED','DONE')
    and private.allowed(x.worker_id) and not private.contact_restricted(x.worker_id,j.owner_id);
  return members>=2;
end $$;

create or replace function private.post_allowed(actor uuid,t private.threads,p private.posts) returns boolean
language sql stable set search_path = '' as $$
  select not p.hidden and not private.restricted('MESSAGE',p.id) and p.thread_id=t.id and not private.contact_restricted(actor,p.author_id) and
    (t.application_id is not null or exists(
      select from private.chat_members(t) m where m.member=actor and p.created_at>=m.joined
        and (m.departed is null or p.created_at<=m.departed)))
$$;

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
  return jsonb_build_object(
    'id',t.id,'taskId',j.id,'title',case when private.task_restricted(j.id) then '…' else j.title end,
    'restricted',private.task_restricted(j.id),'owner',actor=j.owner_id,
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
        and (search is null or (not private.task_restricted(j.id) and private.service_key(j.title) like '%'||search||'%') or
          (k.application_id is not null and exists(select from private.chat_members(k) m join private.accounts u
            on m.member=u.id where u.status='ACTIVE' and m.member<>actor
            and not private.profile_restricted(m.member) and private.service_key(u.display_name) like '%'||search||'%')))
        order by recent.created_at desc,k.id desc limit 25
    )
    select coalesce(jsonb_agg(private.chat_card(actor,k) order by l.created_at desc,k.id desc),'[]') into result
      from limited l join private.threads k on k.id=l.id;
    return result;
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create or replace function private.question_visible(actor uuid,q private.task_questions,j private.jobs)
returns boolean language sql stable strict set search_path = '' as $$
  select q.job_id=j.id and not q.hidden and not private.restricted('QUESTION',q.id)
    and not private.task_restricted(j.id) and q.terms_key=private.question_terms(j)
    and private.visible_job(actor,j) and private.allowed(j.owner_id) and private.allowed(q.author_id)
    and not private.contact_restricted(actor,q.author_id) and not private.contact_restricted(q.author_id,j.owner_id)
$$;

create or replace function private.support_answer_author(actor uuid,question_id uuid)
returns uuid language sql stable strict set search_path = '' as $$
  select j.owner_id from private.task_questions q join private.jobs j on j.id=q.job_id
    where q.id=question_id and q.answer is not null and not private.restricted('ANSWER',q.id) and private.question_visible(actor,q,j)
$$;

create or replace function private.support_question_excerpt(actor uuid,question_id uuid,answer boolean)
returns text language sql stable strict set search_path = '' as $$
  select case when $3 then q.answer else q.question end
    from private.task_questions q join private.jobs j on j.id=q.job_id
    where q.id=question_id and (not $3 or not private.restricted('ANSWER',q.id)) and private.question_visible(actor,q,j)
$$;

create or replace function private.read_questions(actor uuid,op text,body jsonb)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
  j private.jobs;
  before_at timestamptz := (body->>'before')::timestamptz;
begin
  if op is distinct from 'questions.list' then perform private.fail('UNKNOWN_OPERATION'); end if;
  if before_at is not null and (body->>'before') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+(Z|[+-][0-9]{2}:[0-9]{2})$'
    then perform private.fail('INVALID_INPUT'); end if;
  select * into j from private.jobs where id=(body->>'taskId')::uuid;
  if not found or not private.visible_job(actor,j) then perform private.fail('UNAVAILABLE'); end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id',q.id,'taskId',q.job_id,'author',private.person(q.author_id),'mine',q.author_id=actor,
      'text',q.question,'at',q.created_at,'answer',case when not private.restricted('ANSWER',q.id) then q.answer end,
      'answeredAt',case when not private.restricted('ANSWER',q.id) then q.answered_at end,
      'canAnswer',j.owner_id=actor and private.is_open(j) and q.answer is null
    ) order by q.created_at desc),'[]')
    from (
      select x.* from private.task_questions x where x.job_id=j.id
        and x.created_at<coalesce(before_at,'infinity'::timestamptz)
        and private.question_visible(actor,x,j) order by x.created_at desc limit 25
    ) q
  );
end $$;

create or replace function private.discover(actor uuid,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  offers boolean:=coalesce((body->>'offersOnly')::boolean,false);
  currency_key text:=body->>'currency';
  unit text:=body->>'basis';
  price_limit bigint:=(body->>'minAmount')::bigint;
  first_date date:=(body->>'fromDate')::date;
  through_date date:=(body->>'toDate')::date;
  picked uuid[];
  wanted_mode text:=coalesce(body->>'mode','ON_SITE');
  matching boolean:=coalesce((body->>'forMe')::boolean,false);
  paid boolean:=coalesce((body->>'withPrice')::boolean,false);
  own_only boolean:=coalesce((body->>'mine')::boolean,false);
  search text:=nullif(private.service_key(body->>'query'),'');
  wanted_market text:=body->>'market';
  city text:=body->>'placeId';
  geo_center extensions.geography;
  radius integer:=(body->>'radiusKm')::int;
  viewport extensions.geometry;
  w float8:=(body#>>'{bounds,west}')::float8;
  e float8:=(body#>>'{bounds,east}')::float8;
  s float8:=(body#>>'{bounds,south}')::float8;
  n float8:=(body#>>'{bounds,north}')::float8;
  ordering text:=coalesce(body->>'order','NEW');
  cutoff timestamptz:=least((body->>'asOf')::timestamptz,now());
  first_metric numeric:=(body#>>'{cursor,key}')::numeric;
  first_id uuid:=(body#>>'{cursor,id}')::uuid;
  page integer:=least(greatest(coalesce((body->>'limit')::int,20),1),50);
  want_map boolean:=first_id is null and wanted_mode<>'REMOTE' and coalesce((body->>'map')::boolean,true);
  from_market text:=(select a.market from private.accounts a where a.id=actor);
  result jsonb;
begin
  if (offers and paid) or (not paid and num_nonnulls(unit,price_limit)>0)
    or (price_limit is not null and (price_limit not between 1 and 99999999999 or currency_key is null))
    or (currency_key is not null and not exists(select from private.markets m where m.currency=currency_key))
    or (unit is not null and unit not in ('HOURLY','TOTAL','PER_PERSON'))
    or (first_date is null)<>(through_date is null)
    or (first_date is not null and (body->>'day' is not null or not isfinite(first_date) or not isfinite(through_date)
        or first_date>through_date or (body->>'fromDate')<>first_date::text or (body->>'toDate')<>through_date::text))
    or coalesce(body->>'day','TODAY') not in ('TODAY','TOMORROW','WEEKEND')
    then perform private.fail('INVALID_FILTER'); end if;
  if body->>'ids' is not null then
    if jsonb_typeof(body->'ids')<>'array' or jsonb_array_length(body->'ids') not between 1 and 300 then
      perform private.fail('INVALID_FILTER');
    end if;
    picked:=array(select value::uuid from jsonb_array_elements_text(body->'ids'));
  end if;
  if wanted_mode not in ('ON_SITE','REMOTE','ALL') or ordering not in ('NEW','NEAR','CLOSING')
    or length(body->>'query')>120 or radius not between 1 and 500
    or ((first_metric is null)<>(first_id is null)) then perform private.fail('INVALID_FILTER'); end if;
  if body->>'center' is not null then
    if not (coalesce((body#>>'{center,latitude}')::float8,100) between -85 and 85
      and coalesce((body#>>'{center,longitude}')::float8,200) between -180 and 180)
      then perform private.fail('INVALID_FILTER'); end if;
    geo_center:=private.geo((body#>>'{center,latitude}')::float8,(body#>>'{center,longitude}')::float8);
  end if;
  if body->>'bounds' is not null then
    if num_nonnulls(w,s,e,n)<>4 or w>=e or s>=n or w < -180 or e>180 or s < -86 or n>86
      then perform private.fail('INVALID_FILTER'); end if;
    viewport:=extensions.st_makeenvelope(w,s,e,n,4326);
  end if;
  if (geo_center is null and (ordering='NEAR' or radius is not null))
    or (wanted_mode='REMOTE' and num_nonnulls(geo_center,city,viewport)>0)
    then perform private.fail('INVALID_FILTER'); end if;

  with candidates as materialized (
    select j.id,j.mode,j.public_point,j.price_minor,j.currency,j.basis,
      case ordering
        when 'NEW' then -extract(epoch from j.published_at)
        when 'NEAR' then coalesce(round(extensions.st_distance(j.public_point,geo_center)),50000000)
        else extract(epoch from j.closes_at)
      end::numeric as metric
    from private.jobs j
    where j.state='OPEN' and j.published_at<=cutoff and j.closes_at>now() and private.is_open(j)
      and (picked is null or j.id=any(picked))
      and (wanted_market is null or j.market=wanted_market)
      and (wanted_mode='ALL' or j.mode=wanted_mode)
      and (not own_only or j.owner_id=actor) and (not paid or j.price_mode='MY_PRICE')
      and (j.mode='REMOTE' or (
        (city is null or exists(select from private.job_points p where p.place_id=city and p.job_id=j.id))
        and (radius is null or extensions.st_dwithin(j.public_point,geo_center,radius*1000.0))
        and (viewport is null or extensions.st_covers(viewport,j.public_point::extensions.geometry))
      ))
      and (search is null or private.service_key(j.title||' '||j.description) like '%'||search||'%'
        or exists(select from private.service_names sn where sn.service_id=j.service_id and sn.name_key like '%'||search||'%')
        or exists(select from private.job_points p join private.places pc on pc.id=p.place_id
          where p.job_id=j.id and private.service_key(pc.name) like '%'||search||'%'))
      and (not offers or j.price_mode='OFFERS')
      and (currency_key is null or currency_key=j.currency)
      and (unit is null or j.basis=unit)
      and (price_limit is null or j.price_minor>=price_limit)
      and (case when body->>'day'='TOMORROW' then private.in_date_range(j,
              (now() at time zone j.zone)::date+1,(now() at time zone j.zone)::date+1)
         when first_date is not null then private.in_date_range(j,first_date,through_date)
         else private.matches_day(j,body->>'day') end)
      and (j.owner_id=actor or ((private.route_allowed(from_market,j,'PRIVATE') or private.route_allowed(from_market,j,'BUSINESS'))
        and private.allowed(j.owner_id) and not private.contact_restricted(actor,j.owner_id)))
      and (not matching or (private.fits_job(actor,j) and not exists (
        select from private.applications a where a.job_id=j.id and a.worker_id=actor)))
  ), counted as (
    select count(*) total, count(public_point) points from candidates
  ), paged as (
    select id,metric from candidates where first_id is null or (metric,id)>(first_metric,first_id)
      order by metric,id limit page+1
  ), visible as (
    select * from paged order by metric,id limit page
  ), pins as (
    select c.*,extensions.st_x(public_point::extensions.geometry) x,
      extensions.st_y(public_point::extensions.geometry) y
      from candidates c where want_map and c.public_point is not null
  ), buckets as (
    select pins.*,width_bucket(x,min(x) over(),max(x) over()+0.00001,15) col,
      width_bucket(y,min(y) over(),max(y) over()+0.00001,15) row_no
    from pins where (select points from counted)>300
  )
  select jsonb_build_object(
    'asOf',cutoff,'serverTime',now(),'total',total,'onSite',points,
    'items',coalesce((select jsonb_agg(private.job_card(actor,j)||jsonb_build_object(
        'meters',round(extensions.st_distance(geo_center,j.public_point))) order by p.metric,p.id)
      from visible p join private.jobs j on j.id=p.id),'[]'::jsonb),
    'next',case when (select count(*) from paged)>page then
      (select jsonb_build_object('key',p.metric::text,'id',p.id) from visible p order by p.metric desc,p.id desc limit 1) end,
    'pins',case when not want_map then null when points<=300 then
      coalesce((select jsonb_agg(private.geo_json(p.public_point)||jsonb_build_object(
        'id',p.id,'amount',p.price_minor,'currency',p.currency,'basis',p.basis,'count',1) order by p.id) from pins p),'[]')
      else (select jsonb_agg(item order by col,row_no) from (
        select col,row_no,jsonb_build_object('id',case when count(*)=1 then min(id::text)
            else 'grid-'||col||'-'||row_no end,
          'longitude',avg(x),'latitude',avg(y),'count',count(*),
          'bounds',jsonb_build_object('west',min(x),'east',max(x),'south',min(y),'north',max(y))) item
          from buckets group by col,row_no) tiles) end
  ) into result from counted;
  return result;
end $$;

create or replace function private.write_support(actor uuid,op text,body jsonb) returns jsonb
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
    if op='support.appeal' and exists(select from private.support_measures m
      where m.notice_case_id=c.id and m.lifted_at is not null) then perform private.fail('UNAVAILABLE'); end if;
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
      if (body->>'reason'='RULE_BREACH' or (body->>'reason'='PRIVACY' and c.author_id=c.owner_id))
        and body->'confirmed' is distinct from 'true'::jsonb then perform private.fail('CONFIRM_REQUIRED'); end if;
      if body->>'reason'='RULE_BREACH' and coalesce(body->>'basis','') not in
        ('ABUSE','PERSONAL_DATA','SPAM','DANGER','DECEPTION') then perform private.fail('INVALID_INPUT'); end if;
      if body->>'reason'<>'RULE_BREACH' and body?'basis' then perform private.fail('INVALID_INPUT'); end if;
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
    insert into private.support_decisions(case_id,event_id,operator_id,outcome,reason,explanation,prior_id,public_basis)
      values(c.id,event_id,actor,body->>'outcome',body->>'reason',message,previous,body->>'basis') returning id into decision;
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
