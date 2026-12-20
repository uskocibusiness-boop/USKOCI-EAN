-- Public clarifications belong to a specific set of terms. Filling a slot
-- increments the job version, but does not by itself change those terms.
create function private.question_terms(j private.jobs) returns bytea
language sql stable strict set search_path = '' as $$
  select extensions.digest(jsonb_build_array(
    j.owner_id,j.market,j.service_id,j.mode,j.handoff,j.title,j.description,j.people,j.currency,
    j.price_mode,j.price_minor,j.basis,j.zone,j.time_kind,extract(epoch from j.starts_at),
    extract(epoch from j.ends_at),j.duration_minutes,j.public_point::text,j.media_ids
  )::text,'sha256')
$$;

create table private.task_questions (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references private.jobs,
  job_version integer not null check (job_version>0),
  terms_key bytea not null,
  author_id uuid not null references private.accounts,
  question text not null check(char_length(question) between 1 and 500),
  created_at timestamptz not null default clock_timestamp(),
  answer text check(char_length(answer) between 1 and 1000),
  answered_at timestamptz,
  answered_version integer,
  hidden boolean not null default false,
  check ((answer is null)=(answered_at is null) and (answer is null)=(answered_version is null)),
  check (answered_at>=created_at and answered_version>=job_version),
  unique(job_id,created_at)
);
create index questions_by_author on private.task_questions(author_id,created_at desc) include(job_id);
create unique index duplicate_question on private.task_questions(
  job_id,terms_key,author_id,private.service_key(question)
);
alter table private.task_questions enable row level security;

-- A failed attempt retains a code and fingerprint only. Even the transient
-- record contains no submitted text, private location, token or model output.
create table private.question_attempts (
  owner_id uuid not null references private.accounts,
  request_id uuid not null,
  fingerprint bytea not null,
  terms_key bytea not null,
  started_at timestamptz not null default clock_timestamp(),
  state text not null default 'STARTED' check (state in ('STARTED','SENT','DONE','REJECTED','FAILED')),
  question_id uuid references private.task_questions,
  reason text,
  primary key(owner_id,request_id),
  check ((state='DONE')=(question_id is not null)),
  check ((state='REJECTED')=(reason is not null))
);
create index question_attempts_age on private.question_attempts(started_at);
create index question_attempt_result on private.question_attempts(question_id) where question_id is not null;
alter table private.question_attempts enable row level security;
revoke all on private.task_questions,private.question_attempts from public,anon,authenticated,service_role;

create function private.question_visible(actor uuid,q private.task_questions,j private.jobs)
returns boolean language sql stable strict set search_path = '' as $$
  select q.job_id=j.id and not q.hidden and q.terms_key=private.question_terms(j)
    and private.visible_job(actor,j) and private.allowed(j.owner_id) and private.allowed(q.author_id)
    and not private.is_blocked(actor,q.author_id) and not private.is_blocked(q.author_id,j.owner_id)
$$;

create or replace function private.support_question_author(actor uuid,question_id uuid)
returns uuid language sql stable strict set search_path = '' as $$
  select q.author_id from private.task_questions q join private.jobs j on j.id=q.job_id
    where q.id=question_id and private.question_visible(actor,q,j)
$$;
create or replace function private.support_answer_author(actor uuid,question_id uuid)
returns uuid language sql stable strict set search_path = '' as $$
  select j.owner_id from private.task_questions q join private.jobs j on j.id=q.job_id
    where q.id=question_id and q.answer is not null and private.question_visible(actor,q,j)
$$;

create function private.support_question_excerpt(actor uuid,question_id uuid,answer boolean)
returns text language sql stable strict set search_path = '' as $$
  select case when $3 then q.answer else q.question end
    from private.task_questions q join private.jobs j on j.id=q.job_id
    where q.id=question_id and private.question_visible(actor,q,j)
$$;

create function private.read_questions(actor uuid,op text,body jsonb)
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
      'text',q.question,'at',q.created_at,'answer',q.answer,'answeredAt',q.answered_at,
      'canAnswer',j.owner_id=actor and private.is_open(j) and q.answer is null
    ) order by q.created_at desc),'[]')
    from (
      select x.* from private.task_questions x where x.job_id=j.id
        and x.created_at<coalesce(before_at,'infinity'::timestamptz)
        and private.question_visible(actor,x,j) order by x.created_at desc limit 25
    ) q
  );
end $$;

create function private.check_question_rate(actor uuid,jid uuid,terms bytea,proposed text)
returns void language plpgsql set search_path = '' as $$
declare
  moment timestamptz := clock_timestamp();
  total integer;
  per_job integer;
  latest timestamptz;
begin
  if exists(select from private.task_questions q where q.job_id=jid and q.author_id=actor
      and q.terms_key=terms and private.service_key(q.question)=private.service_key(proposed))
    then perform private.fail('DUPLICATE_QUESTION'); end if;
  -- Hidden questions count as well. A block or moderator decision cannot
  -- be used to work around the rolling limit.
  select count(*),count(*) filter(where job_id=jid),max(created_at) into total,per_job,latest
    from private.task_questions where author_id=actor and created_at>moment-interval '24 hours';
  if total>=10 or per_job>=3 or latest>moment-interval '60 seconds' then perform private.fail('TOO_FAST'); end if;
end $$;

-- Called by the Edge moderator, never from the app itself. Every phase is
-- bound to verified identity, request body and the checked job revision.
create function gateway.question_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  rid uuid := (args->>'requestId')::uuid;
  jid uuid := (args->>'taskId')::uuid;
  qid uuid := (args->>'questionId')::uuid;
  expected integer := (args->>'version')::integer;
  submitted text := private.clean_line(args->>'text');
  purpose text := case when qid is null then 'QUESTION' else 'ANSWER' end;
  j private.jobs;
  q private.task_questions;
  attempt private.question_attempts;
  limits private.model_limits;
  counterpart uuid;
  terms bytea;
  body_key bytea;
  tokens integer;
  day_start timestamptz;
  result jsonb;
  reason text;
  published_at timestamptz;
begin
  if actor is null or session_key is null or auth.jwt()->>'role' is distinct from 'service_role'
    or not exists(select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>clock_timestamp())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now()))
    then perform private.fail('SESSION_EXPIRED'); end if;
  perform private.check_account(actor);
  if rid is null or jid is null or expected is null or expected<1 or submitted is null
    or jsonb_typeof(args->'text') is distinct from 'string'
    or length(submitted)<1 or length(submitted)>(case when qid is null then 500 else 1000 end)
    or private.service_key(submitted)='' then perform private.fail('INVALID_INPUT'); end if;
  if step is null or step not in ('begin','reserve','finish','fail') then perform private.fail('UNKNOWN_OPERATION'); end if;
  body_key:=extensions.digest(jsonb_build_array(jid,expected,qid,submitted)::text,'sha256');
  perform pg_advisory_xact_lock(hashtextextended(actor::text||rid::text,64));
  select * into attempt from private.question_attempts where owner_id=actor and request_id=rid for update;
  if found then
    if attempt.fingerprint<>body_key then perform private.fail('REQUEST_REUSED'); end if;
    -- A receipt contains only the opaque id, never the old answer or access.
    if attempt.state='DONE' then return jsonb_build_object('id',attempt.question_id); end if;
    if attempt.state='REJECTED' then return jsonb_build_object('error','PUBLIC_'||attempt.reason); end if;
    if attempt.state='FAILED' or attempt.started_at<=clock_timestamp()-interval '90 seconds'
      then return '{"error":"PUBLIC_UNCONFIRMED"}'::jsonb; end if;
    if step='begin' then return '{"error":"QUESTION_PENDING"}'::jsonb; end if;
  elsif step<>'begin' then perform private.fail('UNAVAILABLE');
  end if;
  if step='fail' then
    update private.question_attempts set state='FAILED' where owner_id=actor and request_id=rid;
    return '{"error":"PUBLIC_UNCONFIRMED"}'::jsonb;
  end if;

  if step='finish' then
    select * into j from private.jobs where id=jid for update;
  else
    select * into j from private.jobs where id=jid;
  end if;
  if not found or (qid is null)=(j.owner_id=actor) then perform private.fail('UNAVAILABLE'); end if;
  if qid is not null then
    if step='finish' then
      select * into q from private.task_questions where id=qid and job_id=jid for update;
    else
      select * into q from private.task_questions where id=qid and job_id=jid;
    end if;
    if not found then perform private.fail('UNAVAILABLE'); end if;
  end if;
  counterpart:=case when qid is null then j.owner_id else q.author_id end;
  if step='finish' then
    perform private.lock_pair(actor,counterpart);
    if qid is null then perform pg_advisory_xact_lock(hashtextextended(actor::text,65)); end if;
    perform private.check_account(actor);
  end if;
  if not private.visible_job(actor,j) or not private.allowed(counterpart)
    or private.is_blocked(actor,counterpart) or (qid is not null and not private.question_visible(actor,q,j))
    then perform private.fail('UNAVAILABLE'); end if;
  terms:=private.question_terms(j);
  if j.version<>expected or (step<>'begin' and attempt.terms_key<>terms)
    or (qid is not null and q.answer is not null) then perform private.fail('STALE'); end if;
  if not private.is_open(j) or j.closes_at<=clock_timestamp() then perform private.fail('UNAVAILABLE'); end if;
  if qid is null then perform private.check_question_rate(actor,jid,terms,submitted); end if;
  perform private.assert_public(submitted,purpose);
  if step='begin' then
    perform private.throttle(actor,'questions',20,60);
    insert into private.question_attempts(owner_id,request_id,fingerprint,terms_key) values(actor,rid,body_key,terms);
    -- No locations, participants or media in the model context. A question
    -- needs no copy of the job. An answer must be compared to its terms.
    return jsonb_strip_nulls(jsonb_build_object(
      'state','ACQUIRED','kind',purpose,'text',submitted,'market',j.market,'currency',j.currency,
      'language',(select a.language from private.accounts a where a.id=actor),'now',now(),
      'question',q.question,
      'terms',case when qid is not null then jsonb_build_object(
        'title',j.title,'description',j.description,'mode',j.mode,'people',j.people,
        'priceMode',j.price_mode,'priceBasis',j.basis,'durationMinutes',j.duration_minutes,
        'price',case when j.price_minor is not null then jsonb_build_object('minor',j.price_minor,'currency',j.currency) end,
        'schedule',jsonb_build_object('kind',j.time_kind,'startsAt',j.starts_at,'endsAt',j.ends_at)
      ) end
    ));
  end if;

  if step='reserve' then
    if attempt.state<>'STARTED' then perform private.fail('REQUEST_REUSED'); end if;
    select * into limits from private.model_limits where singleton for update;
    tokens:=(args->>'reserve')::integer;
    if not found or not limits.enabled or limits.model is distinct from args->>'model' or tokens is null
      or tokens not between 1 and limits.max_turn_tokens then return '{"allowed":false}'::jsonb; end if;
    day_start:=date_trunc('day',clock_timestamp(),'UTC');
    if (select coalesce(sum(charged),0) from private.model_usage where started_at>=day_start)+tokens>limits.day_tokens
      or (select coalesce(sum(charged),0) from private.model_usage where started_at>=day_start and user_id=actor)
        +tokens>limits.user_day_tokens then return '{"allowed":false}'::jsonb; end if;
    insert into private.model_usage(user_id,request_id,model,reserved,charged)
      values(actor,rid,limits.model,tokens,tokens) on conflict do nothing;
    if not found then return '{"allowed":false}'::jsonb; end if;
    update private.question_attempts set state='SENT' where owner_id=actor and request_id=rid;
    return '{"allowed":true}'::jsonb;
  end if;

  result:=args->'result';
  reason:=result->>'reason';
  if coalesce(result->>'decision','') not in ('ALLOW','BLOCK','REVIEW')
    or coalesce(reason,'') not in ('OK','INVALID_TEXT','CONTACT','PRIVATE_ADDRESS','PRIVATE_DATA','THREAT',
      'ABUSE','UNSAFE','REGULATED','TERMS_CHANGE','TERMS_UNCLEAR','CONTEXT','UNCONFIRMED')
    or (result->>'decision'='ALLOW')<>(reason='OK')
    or (result->>'decision'='ALLOW' and result->>'source' is distinct from
      case when attempt.state='SENT' then 'GEMINI' else 'LOCAL' end)
    then perform private.fail('INVALID_INPUT'); end if;
  if attempt.state='SENT' and result->'usage' is not null then
    tokens:=(result#>>'{usage,totalTokenCount}')::integer;
    if tokens>0 then
      update private.model_usage set charged=tokens,metering=result->'usage' where user_id=actor and request_id=rid;
    end if;
  end if;
  if result->>'decision'<>'ALLOW' then
    update private.question_attempts set state='REJECTED',reason=result->>'reason' where owner_id=actor and request_id=rid;
    return jsonb_build_object('error','PUBLIC_'||reason);
  end if;

  if qid is null then
    -- Strictly increasing per-job cursor even if two messages arrive in
    -- the same microsecond. The job row is locked until the notification.
    select greatest(clock_timestamp(),max(created_at)+interval '1 microsecond')
      into published_at from private.task_questions where job_id=jid;
    insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at)
      values(jid,j.version,terms,actor,submitted,published_at) returning id into qid;
  else
    update private.task_questions set answer=submitted,answered_at=greatest(clock_timestamp(),created_at),
      answered_version=j.version where id=qid and answer is null and not hidden;
    if not found then perform private.fail('STALE'); end if;
  end if;
  update private.question_attempts set state='DONE',question_id=qid where owner_id=actor and request_id=rid;
  perform private.notify(counterpart,'QUESTION',jsonb_build_object('actorId',actor,'taskId',jid,'questionId',qid),
    lower(purpose)||':'||qid::text);
  perform private.signal(actor,'tasks',jid);
  return jsonb_build_object('id',qid);
exception when data_exception or check_violation or not_null_violation then perform private.fail('INVALID_INPUT');
end $$;

create function public.uskoci_question_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language sql security invoker set search_path = '' as $$
  select gateway.question_step(actor,session_key,step,args)
$$;
revoke all on function gateway.question_step(uuid,uuid,text,jsonb),
  public.uskoci_question_step(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function gateway.question_step(uuid,uuid,text,jsonb),
  public.uskoci_question_step(uuid,uuid,text,jsonb) to service_role;
