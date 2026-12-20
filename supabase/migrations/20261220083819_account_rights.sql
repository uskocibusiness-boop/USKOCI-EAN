-- Owned projections are explicit. Internal credentials, model diagnostics,
-- operator identities and the counterparty's private content stay out.
create table private.account_exports (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references private.accounts,
  session_id uuid not null unique references auth.sessions(id) on delete cascade,
  created_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null
);
create index export_user on private.account_exports(user_id);
create index export_expiration on private.account_exports(expires_at,id);
create table private.account_export_rows (
  export_id uuid not null references private.account_exports on delete cascade,
  ordinal bigint not null,
  kind text not null,
  data jsonb not null,
  primary key(export_id,ordinal)
);
alter table private.account_exports enable row level security;
alter table private.account_export_rows enable row level security;
revoke all on private.account_exports,private.account_export_rows from public,anon,authenticated,service_role;

create function private.own_records(actor uuid) returns table(kind text,data jsonb)
language sql stable set search_path = '' as $$
  select 'ACCOUNT',jsonb_build_object('id',a.id,'name',a.display_name,'email',u.email,
    'avatarId',a.avatar_id,'market',a.market,'language',a.language,'createdAt',a.created_at,'changedAt',a.changed_at)
    from private.accounts a join auth.users u on u.id=a.id where a.id=$1
  union all
  select 'ACCEPTANCE',jsonb_build_object('market',v.market,'language',v.language,
    'termsVersion',v.terms_version,'privacyVersion',v.privacy_version,'confirmedAdult',v.confirmed_adult,
    'agreedAt',v.agreed_at) from private.acceptances v where v.user_id=$1
  union all
  select 'PREFERENCES',jsonb_build_object('messages',p.messages,'tasks',p.tasks,'agreements',p.agreements,
    'reminders',p.reminders,'quietFrom',p.quiet_from,'quietUntil',p.quiet_until)
    from private.preferences p where p.user_id=$1
  union all
  select 'SESSION',jsonb_build_object('startedAt',s.created_at,'lastSeen',s.refreshed_at,
    'current',s.id::text=auth.jwt()->>'session_id') from auth.sessions s where s.user_id=$1
  union all
  select 'BLOCK',jsonb_build_object('since',b.created_at) from private.blocks b where b.by_user=$1
  union all
  select 'WORK_PROFILE',jsonb_build_object('active',w.active,'bio',w.bio,'radiusKm',w.radius_km,
    'excludedServices',w.excluded,'updatedAt',w.updated_at) from private.work_profiles w where w.user_id=$1
  union all
  select 'WORK_OFFER',jsonb_build_object('serviceId',o.service_id,'mode',o.mode,'capacity',o.capacity,
    'handoff',o.handoff) from private.offers o where o.user_id=$1
  union all
  select 'WORK_AREA',jsonb_build_object('position',z.position,'placeId',z.place_id,
    'center',private.geo_json(z.center)) from private.work_areas z where z.user_id=$1
  union all
  select 'DRAFT',jsonb_build_object('id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,
    'facts',d.facts,'missing',d.missing,'confirmedPoints',d.points,'pointHints',d.point_hints,
    'mediaIds',d.attachments,'resultId',d.result_id,'createdAt',d.created_at,'updatedAt',d.updated_at)
    from private.drafts d where d.owner_id=$1 and d.stage<>'DELETED'
  union all
  select 'INTERVIEW',jsonb_build_object('draftId',t.draft_id,'text',t.question,'reply',t.answer,
    'state',t.state,'method',t.method,'startedAt',t.started_at,'finishedAt',t.finished_at)
    from private.turns t join private.drafts d on d.id=t.draft_id
    where t.owner_id=$1 and d.owner_id=$1 and d.stage<>'DELETED'
  union all
  select 'MODEL_USAGE',jsonb_build_object('model',m.model,'startedAt',m.started_at,
    'reserved',m.reserved,'charged',m.charged,'dictation',d.request_id is not null)
    from private.model_usage m left join private.dictation_attempts d on (d.user_id,d.request_id)=(m.user_id,m.request_id)
    where m.user_id=$1
  union all
  select 'TASK',jsonb_build_object('id',j.id,'draftId',j.draft_id,'title',j.title,'description',j.description,
    'market',j.market,'serviceId',j.service_id,'mode',j.mode,'handoff',j.handoff,'people',j.people,
    'priceMode',j.price_mode,'amount',j.price_minor,'basis',j.basis,'currency',j.currency,
    'zone',j.zone,'timeKind',j.time_kind,'startsAt',j.starts_at,'endsAt',j.ends_at,'durationMinutes',j.duration_minutes,
    'state',j.state,'mediaIds',j.media_ids,'publishedAt',j.published_at,'closesAt',j.closes_at,'changedAt',j.changed_at)
    from private.jobs j where j.owner_id=$1
  union all
  select 'TASK_POINT',jsonb_build_object('taskId',p.job_id,'position',p.position,'placeId',p.place_id,
    'point',private.geo_json(p.exact_point),'note',p.note)
    from private.job_points p join private.jobs j on j.id=p.job_id where j.owner_id=$1
  union all
  select 'APPLICATION',jsonb_build_object('id',a.id,'taskId',case when private.visible_job($1,j) then j.id end,
    'capacity',a.capacity,'covers',a.covers,'amount',a.amount,'minimum',a.minimum_amount,'basis',a.basis,
    'currency',j.currency,'note',a.note,'state',a.state,'appliedAt',a.applied_at,'updatedAt',a.updated_at)
    from private.applications a join private.jobs j on j.id=a.job_id where a.worker_id=$1
  union all
  select 'AGREEMENT',jsonb_build_object('id',g.id,'role',case when $1=g.worker_id then 'WORKER' else 'OWNER' end,
    'taskId',case when $1=g.owner_id or not private.contact_restricted(g.owner_id,g.worker_id) then j.id end,
    'state',g.state,'capacity',a.capacity,'covers',a.covers,'amount',g.amount,'basis',a.basis,'currency',j.currency,
    'startsAt',g.starts_at,'endsAt',g.ends_at,'agreedAt',g.agreed_at,'submittedAt',g.submitted_at,'dueAt',g.due_at,
    'problemAt',g.problem_at,'doneAt',g.done_at,'autoDone',g.auto_done,'cancelByMe',g.cancel_by=$1,
    'cancelUntil',g.cancel_until,'updatedAt',g.updated_at)
    from private.agreements g join private.applications a on a.id=g.application_id
      join private.jobs j on j.id=g.job_id where $1 in (g.owner_id,g.worker_id)
  union all
  select 'AGREEMENT_EVENT',jsonb_build_object('agreementId',e.agreement_id,'kind',e.kind,
    'mine',e.actor=$1,'detail',case when e.actor=$1 then e.detail end,'createdAt',e.created_at)
    from private.agreement_events e join private.agreements g on g.id=e.agreement_id
    where $1 in (g.owner_id,g.worker_id)
  union all
  select 'SCHEDULE',jsonb_build_object('id',s.id,'agreementId',s.agreement_id,'localDate',s.local_date,
    'zone',s.zone,'startsAt',s.starts_at,'endsAt',s.ends_at,'note',s.note,'remindAt',s.remind_at,
    'notifiedAt',s.notified_at,'createdAt',s.created_at,'updatedAt',s.updated_at)
    from private.schedule_entries s where s.user_id=$1
  union all
  select 'MESSAGE',jsonb_build_object('id',p.id,'threadId',p.thread_id,'kind',p.kind,'text',p.text_body,
    'mediaId',p.media_id,'createdAt',p.created_at) from private.posts p where p.author_id=$1 and not p.hidden
  union all
  select 'QUESTION',jsonb_build_object('id',q.id,'question',q.question,'createdAt',q.created_at)
    from private.task_questions q where q.author_id=$1 and not q.hidden
  union all
  select 'ANSWER',jsonb_build_object('questionId',q.id,'taskId',q.job_id,'answer',q.answer,'answeredAt',q.answered_at)
    from private.task_questions q join private.jobs j on j.id=q.job_id
    where j.owner_id=$1 and q.answer is not null and not q.hidden
  union all
  select 'REVIEW',jsonb_build_object('agreementId',r.agreement_id,'score',r.score,'comment',r.comment,
    'published',private.review_public(r),'createdAt',r.created_at) from private.reviews r where r.author_id=$1
  union all
  select 'ALERT',jsonb_build_object('kind',n.kind,'createdAt',n.created_at,'readAt',n.read_at)
    from private.alert_events n where n.recipient_id=$1
  union all
  select 'DEVICE',jsonb_build_object('registeredAt',d.registered_at,'enabled',d.token is not null)
    from private.push_devices d where d.owner_id=$1
  union all
  select 'MEDIA',jsonb_build_object('id',m.id,'kind',m.kind,'type',m.mime,'bytes',m.bytes,
    'durationMs',m.duration_ms,'createdAt',m.created_at,'attachedAt',m.attached_at)
    from private.media m where m.owner_id=$1 and m.state in ('ATTACHED','READY')
  union all
  select 'SUPPORT_CASE',jsonb_build_object('id',c.id,'number',c.case_number,'topic',c.topic,
    'targetKind',c.target_kind,'status',c.status,'createdAt',c.created_at,'updatedAt',c.updated_at)
    from private.support_cases c where c.owner_id=$1
  union all
  select 'SUPPORT_EVENT',jsonb_build_object('id',e.id,'caseId',e.case_id,'version',e.version,
    'role',e.role,'kind',e.kind,'body',e.body,'mediaId',e.media_id,'createdAt',e.created_at)
    from private.support_events e join private.support_cases c on c.id=e.case_id where c.owner_id=$1
  union all
  select 'SUPPORT_DECISION',jsonb_build_object('id',d.id,'caseId',d.case_id,'eventId',d.event_id,
    'outcome',d.outcome,'reason',d.reason,'basis',d.public_basis,'explanation',d.explanation,
    'previous',d.prior_id,'createdAt',d.created_at)
    from private.support_decisions d join private.support_cases c on c.id=d.case_id where c.owner_id=$1
$$;

-- The export never outlives the session or the token authorizing its snapshot.
-- The page cursor is a sequential row position, never a credential.
create function private.start_export(actor uuid,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  sid uuid:=(auth.jwt()->>'session_id')::uuid;
  deadline timestamptz:=to_timestamp((auth.jwt()->>'exp')::double precision);
  item uuid;
begin
  if body is distinct from '{"confirm":true}'::jsonb then perform private.fail('CONFIRM_REQUIRED'); end if;
  if actor is distinct from private.uid() or deadline is null or deadline<=clock_timestamp()
    then perform private.fail('SESSION_EXPIRED'); end if;
  perform private.throttle(actor,'account.export',3,600);
  perform pg_advisory_xact_lock(hashtextextended(sid::text,476));
  delete from private.account_exports x where x.session_id=sid;
  insert into private.account_exports(user_id,session_id,expires_at)
    select actor,s.id,least(deadline,s.not_after) from auth.sessions s where s.id=sid and s.user_id=actor
    returning id into item;
  if item is null then perform private.fail('SESSION_EXPIRED'); end if;
  insert into private.account_export_rows(export_id,ordinal,kind,data)
    select item,row_number() over(),e.kind,e.data from private.own_records(actor) e;
  return jsonb_build_object('id',item);
end $$;

create function private.export_page(actor uuid,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  item uuid:=(body->>'id')::uuid;
  cursor_at bigint:=coalesce((body->>'cursor')::bigint,0);
  items jsonb;
begin
  if body-'id'-'cursor'<>'{}'::jsonb or (body?'cursor' and jsonb_typeof(body->'cursor')<>'number')
    or cursor_at<0 or cursor_at>9007199254740991 then perform private.fail('INVALID_INPUT'); end if;
  if actor is distinct from private.uid() or not exists(
      select from private.account_exports x where x.id=item and x.user_id=actor
        and x.session_id=(auth.jwt()->>'session_id')::uuid and x.expires_at>clock_timestamp())
    then perform private.fail('UNAVAILABLE'); end if;
  select coalesce(jsonb_agg(jsonb_build_object('kind',p.kind,'data',p.data) order by p.ordinal),'[]') into items
    from (select r.ordinal,r.kind,r.data from private.account_export_rows r
      where r.export_id=item and r.ordinal>cursor_at order by r.ordinal limit 51) p;
  return jsonb_build_object('rows',items-50,'next',case when jsonb_array_length(items)>50 then cursor_at+50 end);
end $$;


-- Keep a technical party id for shared contracts. A held dispute does not
-- keep the account active, or justify keeping unrelated drafts or uploads.
create table private.account_closures (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references private.accounts,
  requested_at timestamptz not null default clock_timestamp(),
  examined_at timestamptz,
  scrubbed_at timestamptz,
  completed_at timestamptz,
  check (completed_at is null or scrubbed_at is not null)
);
create index pending_closures on private.account_closures(examined_at nulls first,requested_at)
  where completed_at is null;
create table private.dispute_holds (
  closure_id uuid not null references private.account_closures,
  agreement_id uuid not null references private.agreements,
  placed_at timestamptz not null default clock_timestamp(),
  released_at timestamptz,
  release_reference uuid,
  primary key (closure_id,agreement_id),
  check ((released_at is null)=(release_reference is null) and released_at>=placed_at)
);
alter table private.account_closures enable row level security;
alter table private.dispute_holds enable row level security;
revoke all on private.account_closures,private.dispute_holds from public,anon,authenticated,service_role;

-- After retirement only the generated storage key and queue state are
-- needed for late object reconciliation. Do not keep a content fingerprint.
alter table private.media alter column sha256 drop not null,alter column bytes drop not null;
alter table private.media add constraint live_media_integrity
  check (state='REMOVED' or (sha256 is not null and bytes is not null));

-- Deleting the coordinates of a terminal task must not permit a new,
-- discoverable listing without a confirmed public pin.
alter table private.jobs add column scrubbed boolean not null default false;
alter table private.jobs drop constraint jobs_check1;
alter table private.jobs add constraint task_coordinates check (
  case when scrubbed then state in ('CANCELLED','FINISHED') and public_point is null
    else (mode='ON_SITE')=(public_point is not null) end
);

create function private.closing(person_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.accounts x where x.id=$1 and x.status in ('CLOSING','REMOVED'))
$$;
create function private.active_work(person_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.agreements g
    where $1 in (g.owner_id,g.worker_id) and g.state not in ('DONE','CANCELLED'))
$$;
create function private.unsettled_case(c private.support_cases) returns boolean
language sql immutable set search_path = '' as $$
  select (c).status in ('RECEIVED','IN_REVIEW','WAITING','APPEAL')
$$;
create function private.case_involves(c private.support_cases,person_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select (c).owner_id=$2 or coalesce((c).author_id=$2,false)
    or coalesce((c).target_kind='AGREEMENT' and exists(select from private.agreements g
      where g.id=(c).target_id and $2 in (g.owner_id,g.worker_id)),false)
$$;
create function private.awaiting_review(person_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.support_cases c
      where private.unsettled_case(c) and private.case_involves(c,$1))
    or exists(select from private.dispute_holds h join private.account_closures x on x.id=h.closure_id
      where x.user_id=$1 and h.released_at is null)
$$;
create function private.disputed(person_id uuid,contract uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.dispute_holds h join private.account_closures x on x.id=h.closure_id
      where x.user_id=$1 and h.agreement_id=$2 and h.released_at is null)
    or exists(select from private.support_cases c where c.target_kind='AGREEMENT' and c.target_id=$2
      and private.unsettled_case(c) and private.case_involves(c,$1))
$$;
create function private.retained_item(person_id uuid,item_kind text,item_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.support_cases c where c.author_id=$1
    and c.target_kind=$2 and c.target_id=$3 and private.unsettled_case(c))
$$;
create index case_source on private.support_cases(author_id,target_kind,target_id)
  where status in ('RECEIVED','IN_REVIEW','WAITING','APPEAL');

-- Shared checks never wait behind a closing transaction while holding a job
-- lock. Closing first takes the exclusive counterpart of this advisory lock.
create function private.account_guard(person_id uuid) returns void
language plpgsql stable set search_path = '' as $$
begin
  if not pg_try_advisory_xact_lock_shared(hashtextextended(person_id::text,477))
    then perform private.fail('ACCOUNT_CHANGED'); end if;
end $$;
create or replace function private.check_account(actor uuid) returns void
language plpgsql stable set search_path = '' as $$
begin
  perform private.account_guard(actor);
  if not private.allowed(actor) then perform private.fail('ACCOUNT_REQUIRED'); end if;
end $$;
create function private.guard_selection() returns trigger language plpgsql set search_path = '' as $$
begin
  perform private.check_account(new.owner_id);
  perform private.check_account(new.worker_id);
  perform 1 from private.accounts a where a.id=new.worker_id and a.status='ACTIVE' for key share;
  if not found then perform private.fail('ACCOUNT_CHANGED'); end if;
  perform 1 from private.accounts a where a.id=new.owner_id and a.status='ACTIVE' for key share;
  if not found then perform private.fail('ACCOUNT_CHANGED'); end if;
  return new;
end $$;
create trigger guard_selection before insert on private.agreements
  for each row execute function private.guard_selection();

-- An in-flight report must not race past the finalised account.
create function private.guard_case() returns trigger language plpgsql set search_path = '' as $$
begin
  if private.unsettled_case(new) then
    perform private.account_guard(new.owner_id);
    if new.author_id is not null then perform private.account_guard(new.author_id); end if;
    if tg_op='INSERT' and (private.closing(new.owner_id) or private.closing(new.author_id))
      then perform private.fail('UNAVAILABLE'); end if;
  end if;
  return new;
end $$;
create trigger account_case_guard before insert or update of status on private.support_cases
  for each row execute function private.guard_case();

create or replace function private.task_restricted(job_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select private.restricted('TASK',$1) or exists(
    select from private.jobs j where j.id=$1 and private.closing(j.owner_id))
$$;
alter function private.person(uuid) rename to active_person;
create function private.person(person_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select case when private.closing($1) then jsonb_build_object(
    'id',null,'name',null,'avatarId',null,'rating',null,'reviews',0) else private.active_person($1) end
$$;
alter function private.alert_target_allowed(uuid,text,jsonb) rename to active_alert_target;
create function private.alert_target_allowed(recipient uuid,kind text,data jsonb) returns boolean
language sql stable set search_path = '' as $$
  select not private.closing($1) and not private.closing(($3->>'actorId')::uuid)
    and private.active_alert_target($1,$2,$3)
$$;
alter function private.application_view(uuid,private.applications,private.jobs,boolean)
  rename to application_view_core;
create function private.application_view(actor uuid,a private.applications,j private.jobs,with_job boolean)
returns jsonb language plpgsql stable set search_path = '' as $$
declare result jsonb:=private.application_view_core(actor,a,j,with_job);
begin
  if actor<>a.worker_id and private.closing(a.worker_id) then
    result:=result||jsonb_build_object('blocked',true,'worker',null,'note',null);
  end if;
  if actor<>j.owner_id and private.closing(j.owner_id) then
    result:=result||jsonb_build_object('blocked',true,'task',null);
  end if;
  return result;
end $$;

-- No private signal for the old session except a generic refresh.
create or replace function private.signal(recipient uuid,event_topic text,object_id uuid default null)
returns void language sql set search_path = '' as $$
  insert into public.changes(user_id,topic,ref)
    select a.id,case when a.status='CLOSING' then 'account' else $2 end,
      case when a.status<>'CLOSING' then $3 end
    from private.accounts a where a.id=$1 and a.status<>'REMOVED'
    on conflict(user_id) do update set topic=excluded.topic,ref=excluded.ref,
      revision=public.changes.revision+1,updated_at=clock_timestamp()
$$;

-- Only an audited, assigned operator may fetch the exact held attachment.
-- Reporter access never expands to the subject's hidden profile or chat.
create function private.held_evidence(viewer uuid,file_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.media f join private.support_cases c on c.assignee_id=$1
    where f.id=$2 and f.state='ATTACHED' and c.owner_id<>$1 and c.status in ('IN_REVIEW','WAITING')
      and exists(select from private.accounts a where a.id=f.owner_id and a.status='CLOSING')
      and not private.contact_restricted($1,f.owner_id) and private.support_audited($1,c)
      and ((c.author_id=f.owner_id and c.material_ids @> array[$2])
        or (c.owner_id=f.owner_id and exists(select from private.support_events e
          where e.case_id=c.id and e.media_id=$2 and e.role='OWNER'))))
$$;
alter function private.read_media(uuid,text,jsonb) rename to read_media_active;
create function private.read_media(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  if op='media.get' and private.held_evidence(actor,(body->>'mediaId')::uuid) then
    perform private.check_account(actor);
    return (select jsonb_build_object('id',f.id,'kind',f.kind,'mime',f.mime,'bytes',f.bytes,
      'durationMs',f.duration_ms,'state',f.state) from private.media f where f.id=(body->>'mediaId')::uuid);
  end if;
  return private.read_media_active(actor,op,body);
end $$;
alter function private.read_support(uuid,text,jsonb) rename to read_support_active;
create function private.read_support(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare result jsonb:=private.read_support_active(actor,op,body); held jsonb;
begin
  if op='support.get' then
    select jsonb_agg(jsonb_build_object('id',f.id,'kind',f.kind,'durationMs',f.duration_ms)
      order by array_position(c.material_ids,f.id)) into held
      from private.support_cases c join private.media f on f.id=any(c.material_ids) and f.owner_id=c.author_id
      where c.id=(body->>'caseId')::uuid and private.held_evidence(actor,f.id)
        and c.assignee_id=actor and c.owner_id<>actor and c.status in ('IN_REVIEW','WAITING')
        and private.support_audited(actor,c);
    if held is not null then
      result:=result||jsonb_build_object('evidence',held,'canRestrict',false,'ownPrivacy',false);
    end if;
  end if;
  return result;
end $$;

-- Preserve only the material actually tied to a pending case or reviewed
-- disagreement. Scrubbing runs again when the reason for holding it ends.
create function private.keep_thread(person_id uuid,conversation uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.threads t join private.agreements g on g.job_id=t.job_id
    and (t.application_id is null or t.application_id=g.application_id)
    where t.id=$2 and $1 in (g.owner_id,g.worker_id) and private.disputed($1,g.id))
$$;
create function private.keep_file(person_id uuid,file_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.support_cases c where private.unsettled_case(c)
    and ((c.author_id=$1 and c.material_ids @> array[$2]) or (c.owner_id=$1 and exists(
      select from private.support_events e where e.case_id=c.id and e.media_id=$2 and e.role='OWNER'))))
    or exists(select from private.posts p where p.author_id=$1 and p.media_id=$2
      and private.keep_thread($1,p.thread_id))
    or exists(select from private.jobs j join private.agreements g on g.job_id=j.id
      where j.owner_id=$1 and j.media_ids @> array[$2] and private.disputed($1,g.id))
$$;

create function private.scrub_account(person_id uuid) returns void
language plpgsql set search_path = '' as $$
begin
  if not exists(select from private.accounts a where a.id=person_id and a.status='CLOSING')
    or private.active_work(person_id) then perform private.fail('UNAVAILABLE'); end if;

  update private.posts p set kind='TEXT',text_body='…',media_id=null
    where p.author_id=person_id and p.hidden and (p.kind<>'TEXT' or p.text_body<>'…')
      and not private.retained_item(person_id,'MESSAGE',p.id) and not private.keep_thread(person_id,p.thread_id);
  update private.task_questions q set question='…'
    where q.author_id=person_id and q.question<>'…' and not private.retained_item(person_id,'QUESTION',q.id);
  update private.task_questions q set answer=null,answered_at=null,answered_version=null from private.jobs j
    where q.job_id=j.id and j.owner_id=person_id and q.answer is not null
      and not private.retained_item(person_id,'ANSWER',q.id);
  update private.reviews r set comment=null
    where r.author_id=person_id and r.comment is not null
      and not private.retained_item(person_id,'REVIEW',r.agreement_id);
  update private.agreement_events e set detail=null where e.actor=person_id and e.detail is not null
    and not private.disputed(person_id,e.agreement_id);
  update private.applications a set note=null where a.worker_id=person_id and a.note is not null
    and not exists(select from private.agreements g where g.application_id=a.id and private.disputed(person_id,g.id));

  -- An ordinary report on a public task never justifies retaining exact pins.
  delete from private.job_points p using private.jobs j where j.id=p.job_id and j.owner_id=person_id
    and not exists(select from private.agreements g where g.job_id=j.id and private.disputed(person_id,g.id));
  update private.jobs j set title='Uklonjeno',description='Uklonjeno',handoff=null,media_ids='{}',
      public_point=null,scrubbed=true,changed_at=clock_timestamp(),version=j.version+1
    where j.owner_id=person_id and not j.scrubbed and not private.retained_item(person_id,'TASK',j.id)
      and not exists(select from private.agreements g where g.job_id=j.id and private.disputed(person_id,g.id));
  update private.support_cases c set target_excerpt=null,material_digest=null,material_ids='{}'
    where (c.author_id=person_id or c.owner_id=person_id) and not private.unsettled_case(c)
      and (c.target_excerpt is not null or c.material_digest is not null or cardinality(c.material_ids)>0);
  update private.support_events e set body=null,media_id=null from private.support_cases c
    where e.case_id=c.id and c.owner_id=person_id and e.role='OWNER' and e.actor_id=person_id
      and not private.unsettled_case(c) and (e.body is not null or e.media_id is not null);

  -- Use the same quarantine as the media worker, including for interrupted
  -- uploads. The worker verifies physical absence before acknowledging purge.
  update private.media f set state='REMOVED',purge_after=clock_timestamp()+interval '5 minutes'
    where f.owner_id=person_id and f.state<>'REMOVED'
      and (f.state<>'ATTACHED' or not private.keep_file(person_id,f.id));
  update private.media f set sha256=null,bytes=null,duration_ms=null
    where f.owner_id=person_id and f.state='REMOVED' and f.sha256 is not null;
  update private.account_closures q set
    scrubbed_at=case when not private.awaiting_review(person_id) then coalesce(q.scrubbed_at,clock_timestamp()) end,
    examined_at=clock_timestamp() where q.user_id=person_id;
end $$;

create function private.close_account(person_id uuid,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare item uuid; peer uuid; account_status text;
begin
  if body is distinct from '{"confirm":true}'::jsonb then perform private.fail('CONFIRM_REQUIRED'); end if;
  if private.uid() is distinct from person_id then perform private.fail('SESSION_EXPIRED'); end if;
  perform pg_advisory_xact_lock(hashtextextended(person_id::text,477));
  select a.status into account_status from private.accounts a where a.id=person_id for update;
  if account_status='CLOSING' then
    select c.id into strict item from private.account_closures c where c.user_id=person_id;
    return jsonb_build_object('id',item,'status','CLOSING');
  end if;
  perform private.check_account(person_id);
  if private.active_work(person_id) then perform private.fail('ACTIVE_AGREEMENTS'); end if;
  insert into private.account_closures(user_id) values(person_id) returning id into item;
  insert into private.dispute_holds(closure_id,agreement_id)
    select item,g.id from private.agreements g where person_id in (g.owner_id,g.worker_id) and g.problem_at is not null;
  update private.accounts set status='CLOSING',display_name='Korisnik',avatar_id=null,
    version=version+1,changed_at=clock_timestamp() where id=person_id;
  update private.support_agents set revoked_at=clock_timestamp() where user_id=person_id and revoked_at is null;
  delete from private.account_exports where user_id=person_id;
  delete from private.schedule_entries where user_id=person_id;
  delete from private.preferences where user_id=person_id;
  delete from private.open_chats where user_id=person_id;
  delete from private.read_positions where user_id=person_id;
  delete from private.alert_events where recipient_id=person_id;
  delete from private.push_devices where owner_id=person_id;
  delete from private.receipts where user_id=person_id;
  delete from private.rate_buckets where user_id=person_id;
  delete from private.publication_matches p where p.user_id=person_id or exists(
    select from private.jobs j where j.id=p.job_id and j.owner_id=person_id);
  delete from private.work_areas where user_id=person_id;
  delete from private.offers where user_id=person_id;
  delete from private.work_profiles where user_id=person_id;
  delete from private.question_attempts where owner_id=person_id;
  delete from private.turns where owner_id=person_id;
  delete from private.dictation_attempts where user_id=person_id;
  -- Keep aggregate cost control intact without a reusable user or request id.
  update private.model_usage set user_id=gen_random_uuid(),request_id=gen_random_uuid(),metering=null
    where user_id=person_id;
  update private.drafts d set stage='DELETED',facts='{"services":[]}',missing='[]',points='[]',point_hints='[]',
    attachments='{}',updated_at=clock_timestamp(),version=d.version+1 where d.owner_id=person_id;
  update private.jobs j set state=case when exists(select from private.agreements g
      where g.job_id=j.id and g.state='DONE') then 'FINISHED' else 'CANCELLED' end,
    free_slots='{}',changed_at=clock_timestamp(),version=j.version+1 where j.owner_id=person_id;
  update private.applications a set state=case when a.worker_id=person_id then 'WITHDRAWN' else 'EXPIRED' end,
    updated_at=clock_timestamp(),version=a.version+1
    where a.state='PENDING' and (a.worker_id=person_id or exists(
      select from private.jobs j where j.id=a.job_id and j.owner_id=person_id));
  update private.posts p set hidden=true where p.author_id=person_id and not p.hidden;
  update private.reviews r set hidden=true where r.author_id=person_id and not r.hidden;
  update private.task_questions q set hidden=true where not q.hidden and
    (q.author_id=person_id or exists(select from private.jobs j where j.id=q.job_id and j.owner_id=person_id));
  perform private.scrub_account(person_id);

  -- Only related, active accounts receive a generic invalidation. No report
  -- participant, case id, new address, closure id or reason is disclosed.
  for peer in
    select a.worker_id from private.applications a join private.jobs j on j.id=a.job_id where j.owner_id=person_id
    union select j.owner_id from private.applications a join private.jobs j on j.id=a.job_id where a.worker_id=person_id
    union select q.author_id from private.task_questions q join private.jobs j on j.id=q.job_id where j.owner_id=person_id
    union select j.owner_id from private.task_questions q join private.jobs j on j.id=q.job_id where q.author_id=person_id
    union select b.by_user from private.blocks b where b.blocked_user=person_id order by 1
  loop
    if private.allowed(peer) then perform private.signal(peer,'account'); end if;
  end loop;
  perform private.signal(person_id,'account');
  return jsonb_build_object('id',item,'status','CLOSING');
end $$;

alter function private.read_account(uuid,text,jsonb) rename to account_read_core;
create function private.read_account(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  if op<>'account.self' and private.closing(actor) then perform private.fail('ACCOUNT_REQUIRED'); end if;
  if op='account.page' then
    perform private.check_account(actor);
    return private.export_page(actor,body);
  elsif op='account.blocked' then
    return coalesce((select jsonb_agg(jsonb_build_object('id',b.blocked_user,
      'name',case when not private.profile_restricted(b.blocked_user) then a.display_name end,
      'since',b.created_at) order by b.created_at desc,b.blocked_user)
      from private.blocks b join private.accounts a on a.id=b.blocked_user
      where b.by_user=actor),'[]'::jsonb);
  end if;
  return private.account_read_core(actor,op,body);
end $$;
alter function private.write_account(uuid,text,jsonb) rename to account_write_core;
create function private.write_account(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
begin
  if op='account.close' then return private.close_account(actor,body); end if;
  if private.closing(actor) then perform private.fail('ACCOUNT_REQUIRED'); end if;
  if op='account.export' then
    perform private.check_account(actor);
    return private.start_export(actor,body);
  end if;
  return private.account_write_core(actor,op,body);
end $$;

-- Lock before validating/replaying. A closed account can only repeat the same
-- confirmed request. It must not replay an old write or reactivate itself.
create or replace function gateway.uskoci_commit(op text,body jsonb,request_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  actor uuid:=private.uid();
  rid uuid:=request_id;
  digest bytea;
  saved private.receipts;
  answer jsonb;
begin
  if op is null or length(op)>64 or rid is null or jsonb_typeof(body) is distinct from 'object'
    or octet_length(body::text)>65536 then perform private.fail('INVALID_INPUT'); end if;
  if op='account.close' then
    perform pg_advisory_xact_lock(hashtextextended(actor::text,477));
    if private.closing(actor) then return private.close_account(actor,body); end if;
  elsif op='account.accept' then
    perform private.account_guard(actor);
    if private.closing(actor) then perform private.fail('ACCOUNT_REQUIRED'); end if;
  end if;
  if op<>'account.accept' then perform private.check_account(actor); end if;
  digest:=extensions.digest(body::text,'sha256');
  perform pg_advisory_xact_lock(hashtextextended(actor::text||rid::text,0));
  select * into saved from private.receipts r where r.user_id=actor and r.request_id=rid;
  if found then
    if saved.operation<>op or saved.fingerprint<>digest then perform private.fail('REQUEST_REUSED'); end if;
    return saved.result;
  end if;
  perform private.throttle(actor,'writes',90,60);
  answer:=private.write_domain(actor,op,body);
  insert into private.receipts(user_id,request_id,operation,fingerprint,result) values(actor,rid,op,digest,answer);
  return answer;
exception when data_exception or not_null_violation or check_violation then
  perform private.fail('INVALID_INPUT');
end $$;

-- These helpers have no public RPC and no direct grant to service_role.
-- The trusted maintenance adapter must recheck the exact pair immediately
-- before calling the Auth Admin API and process failures idempotently.
create function private.account_clear(target_user uuid,request_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.account_closures q join private.accounts a on a.id=q.user_id
      where q.id=$2 and q.user_id=$1 and a.status='CLOSING'
        and q.scrubbed_at is not null and q.completed_at is null)
    and not private.active_work($1) and not private.awaiting_review($1)
    and not exists(select from private.push_devices d where d.owner_id=$1)
    and not exists(select from private.account_exports x where x.user_id=$1)
    and not exists(select from private.media f where f.owner_id=$1
      and (f.state<>'REMOVED' or f.purged_at is null or f.purge_token is not null))
    and not exists(select from storage.objects o where o.owner=$1 or o.owner_id=$1::text)
    and not exists(select from private.media f join storage.objects o on o.name=f.object_path
      and o.bucket_id='uskoci-media' where f.owner_id=$1)
$$;
create function private.account_auth_ready(target_user uuid,request_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select private.account_clear($1,$2) and exists(select from auth.users u where u.id=$1)
$$;
create function private.account_auth_work(batch_size integer default 10)
returns table(user_id uuid,request_id uuid)
language sql stable set search_path = '' as $$
  select q.user_id,q.id from private.account_closures q
    where q.completed_at is null and q.scrubbed_at is not null and private.account_auth_ready(q.user_id,q.id)
    order by q.requested_at,q.id limit least(greatest(batch_size,0),50)
$$;
create function private.account_housekeeping(batch_size integer default 50) returns jsonb
language plpgsql set search_path = '' as $$
declare
  cap integer:=least(greatest(batch_size,0),100);
  q private.account_closures;
  n_exports integer; n_checked integer:=0; n_completed integer:=0;
begin
  delete from private.account_exports d using (
    select e.id from private.account_exports e where e.expires_at<=clock_timestamp()
      or not exists(select from auth.sessions s join auth.users u on u.id=s.user_id
        where s.id=e.session_id and s.user_id=e.user_id and (s.not_after is null or s.not_after>clock_timestamp())
          and u.deleted_at is null and (u.banned_until is null or u.banned_until<=clock_timestamp()))
    order by e.expires_at,e.id limit cap for update skip locked
  ) old where old.id=d.id;
  get diagnostics n_exports=row_count;
  for q in select x.* from private.account_closures x where x.completed_at is null
      order by x.examined_at nulls first,x.requested_at,x.id limit cap for update skip locked
  loop
    if not pg_try_advisory_xact_lock(hashtextextended(q.user_id::text,477)) then continue; end if;
    if private.active_work(q.user_id) or not exists(select from private.accounts a
        where a.id=q.user_id and a.status='CLOSING') then
      update private.account_closures set examined_at=clock_timestamp(),scrubbed_at=null where id=q.id;
      continue;
    end if;
    perform private.scrub_account(q.user_id);
    n_checked:=n_checked+1;
    if not exists(select from auth.users u where u.id=q.user_id)
      and not exists(select from auth.sessions s where s.user_id=q.user_id)
      and private.account_clear(q.user_id,q.id) then
      delete from private.receipts where user_id=q.user_id;
      delete from private.rate_buckets where user_id=q.user_id;
      delete from private.blocks where by_user=q.user_id;
      delete from public.changes where user_id=q.user_id;
      update private.accounts set status='REMOVED',changed_at=clock_timestamp(),version=version+1
        where id=q.user_id and status='CLOSING';
      update private.account_closures set completed_at=clock_timestamp() where id=q.id;
      n_completed:=n_completed+1;
    end if;
  end loop;
  return jsonb_build_object('exportsRemoved',n_exports,'checked',n_checked,'completed',n_completed);
end $$;
revoke all on function private.account_auth_ready(uuid,uuid),private.account_auth_work(integer),
  private.account_housekeeping(integer) from public,anon,authenticated,service_role;
notify pgrst,'reload schema';
