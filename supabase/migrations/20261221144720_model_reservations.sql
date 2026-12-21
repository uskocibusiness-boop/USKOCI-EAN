-- Operators may opt out of BOTH daily budgets. The default is unchanged.
-- An uncapped request does no daily ledger scan and holds no global write
-- lock. Each call still requires a live session, an enabled model, an
-- individual reservation and a unique request receipt.
alter table private.model_limits
  alter column day_tokens drop not null,
  alter column user_day_tokens drop not null,
  add constraint daily_budgets_together check ((day_tokens is null) = (user_day_tokens is null)),
  add column live_dictation boolean not null default false;

create function private.can_reserve_model(
  member_id uuid, feature text, model_name text, amount bigint, reserving boolean default true
) returns boolean
language plpgsql volatile security invoker set search_path = '' as $$
declare
  limits private.model_limits;
  day_start timestamptz;
begin
  if member_id is null or amount is null or amount < 1 or model_name is null or reserving is null
    or feature is null or feature not in ('interview','question','dictation','speech','photo')
    then return false; end if;
  select * into limits from private.model_limits where singleton;
  if limits.day_tokens is not null and reserving then
    -- Only bounded plans must serialize reservations across features.
    select * into limits from private.model_limits where singleton for update;
  end if;
  if limits.enabled is not true or amount>limits.max_turn_tokens then return false; end if;
  if feature='speech' then
    if not limits.live_dictation or model_name<>'gemini-3.5-transcribe-live' then return false; end if;
  elsif feature='photo' then
    -- Photo screening has its own independently authorized model.
    if not exists(select from private.photo_settings where singleton and enabled and model=model_name)
      then return false; end if;
  elsif limits.model is distinct from model_name then return false;
  end if;
  if limits.day_tokens is null then return true; end if;

  day_start:=date_trunc('day',clock_timestamp(),'UTC');
  return (select coalesce(sum(charged),0)+amount<=limits.day_tokens
        and coalesce(sum(charged) filter (where user_id=member_id),0)+amount<=limits.user_day_tokens
      from private.model_usage where started_at>=day_start);
end $$;
revoke all on function private.can_reserve_model(uuid,text,text,bigint,boolean)
  from public,anon,authenticated,service_role;

create or replace function gateway.interview_step(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  d private.drafts;
  a private.accounts;
  m private.markets;
  draft_key uuid := (args->>'draftId')::uuid;
  rid uuid := (args->>'requestId')::uuid;
  started private.turns;
  payload jsonb;
  limits private.model_limits;
  history jsonb;
  chat_ids uuid[]:='{}';
  chat_digest bytea;
  chat_files jsonb:='[]';
  file_id uuid;
  total_bytes bigint;
  snapshot jsonb;
  result jsonb;
  requested text;
  tokens integer;
  metered jsonb;
  bill private.model_usage;
  request_version int;
begin
  if actor is null or session_key is null or rid is null or draft_key is null or
    auth.jwt()->>'role' is distinct from 'service_role' or not exists (
      select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>now())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now())
    ) then perform private.fail('SESSION_EXPIRED'); end if;
  if step is null or step not in ('begin','reserve','fail','finish')
    then perform private.fail('UNKNOWN_OPERATION'); end if;
  perform private.check_account(actor);
  select * into a from private.accounts where id=actor;
  if step='begin' then
    if args?'chatMediaIds' then
      if args->>'role' is distinct from 'NEED' or jsonb_typeof(args->'chatMediaIds') is distinct from 'array'
        then perform private.fail('INVALID_MEDIA'); end if;
      if jsonb_array_length(args->'chatMediaIds')>6 then perform private.fail('INVALID_MEDIA'); end if;
      begin
        chat_ids:=array(select value::uuid from jsonb_array_elements_text(args->'chatMediaIds') with ordinality e(value,n) order by n);
      exception when invalid_text_representation then perform private.fail('INVALID_MEDIA'); end;
      if cardinality(chat_ids)<>(select count(distinct id) from unnest(chat_ids) id)
        then perform private.fail('INVALID_MEDIA'); end if;
      if cardinality(chat_ids)>0 then chat_digest:=extensions.digest(chat_ids::text,'sha256'); end if;
    end if;
    requested:=btrim(args->>'text');
    request_version:=(args->>'version')::int;
    if jsonb_typeof(args->'text') is distinct from 'string' or char_length(requested)>8192
      or (private.clean_line(requested)='' and (args->>'text'<>'' or cardinality(chat_ids)=0))
      or args->>'role' is null or args->>'role' not in ('NEED','WORKER')
      or request_version<0 or request_version is null then perform private.fail('INVALID_INPUT'); end if;
    perform pg_advisory_xact_lock(hashtextextended(actor::text||rid::text,1));
    select * into started from private.turns where owner_id=actor and request_id=rid;
    if found then
      if started.draft_id<>draft_key or started.question<>requested or started.version<>request_version
        or started.chat_media_digest is distinct from chat_digest
        then perform private.fail('REQUEST_REUSED'); end if;
      return jsonb_build_object('id',draft_key,'state',case when started.state in ('STARTED','SENT')
        and started.started_at<=now()-interval '90 seconds' then 'FAILED' else started.state end,
        'draft',private.draft_view(actor,draft_key));
    end if;
    perform private.throttle(actor,'interview',60,60);
    if request_version=0 then
      -- Work in another jurisdiction needs its own consent and pairing policy.
      -- A client's current GPS or UI language never overrides a market.
      if coalesce(args->>'market',a.market)<>a.market then perform private.fail('MARKET_CLOSED'); end if;
      insert into private.drafts(id,owner_id,kind,market) values(draft_key,actor,args->>'role',a.market)
      on conflict(id) do nothing;
    end if;
    d:=private.lock_draft(actor,draft_key,request_version);
    if d.kind<>args->>'role' or d.stage='PUBLISHED' then perform private.fail('UNAVAILABLE'); end if;
    select * into m from private.markets where id=d.market and state<>'CLOSED';
    if not found then perform private.fail('MARKET_CLOSED'); end if;
    -- Only this turn's staged files reach Edge, never public preview files,
    -- storage paths, previous images or client-supplied descriptions.
    if cardinality(chat_ids)>0 then
      perform 1 from private.media f where f.id=any(chat_ids) and f.owner_id=actor order by f.id for update;
      select jsonb_agg(jsonb_build_object('mediaId',f.id,'bytes',f.bytes,'sha256',f.sha256) order by item.n),
        sum(f.bytes) into chat_files,total_bytes
        from unnest(chat_ids) with ordinality item(id,n)
        join private.media f on f.id=item.id and f.owner_id=actor and f.kind='TASK_PHOTO'
          and f.mime='image/jpeg' and f.state='READY' and f.expires_at>clock_timestamp();
      if jsonb_array_length(chat_files) is distinct from cardinality(chat_ids) or total_bytes>12582912
        or exists(select from private.turns t where t.owner_id=actor and t.state in ('STARTED','SENT')
          and cardinality(t.chat_media_ids)>0 and t.started_at>now()-interval '90 seconds'
          and t.chat_media_ids && chat_ids) then perform private.fail('INVALID_MEDIA'); end if;
    end if;
    -- Bounded context for follow-up and corrections. Exact confirmed map
    -- points, attachment paths, email and account identity never enter it.
    select coalesce(jsonb_agg(jsonb_build_array(
      jsonb_build_object('role','user','text',case when q.map_lookup then '' else left(q.question,900) end),
      jsonb_build_object('role','assistant','text',left(q.answer,420))
    ) order by q.started_at),'[]') into history
    from (select * from private.turns where draft_id=draft_key and owner_id=actor and state='DONE' and provider_reply
      order by started_at desc limit 5) q;
    insert into private.turns(owner_id,request_id,draft_id,version,question,chat_media_ids,chat_media_digest)
      values(actor,rid,draft_key,d.version,requested,chat_ids,chat_digest);
    select case when c.version=coalesce((args->>'catalogVersion')::bigint,-1) then null else c.snapshot end
      into snapshot from private.catalog_state c where c.singleton;
    return jsonb_build_object('id',draft_key,'state','ACQUIRED','market',m.id,'language',a.language,
      'timeZone',m.zone,'currency',m.currency,'now',now(),'role',d.kind,'facts',private.active_interview_facts(d.facts),
      'businessEnabled',m.business_enabled,'chatFiles',chat_files,'photoCount',0,'selectedPhotoCount',0,
      'confirmedPlaces',(select count(*) from jsonb_array_elements(d.points) p where p->'confirmed'='true'::jsonb),
      'text',requested,'catalog',snapshot,'history',history);
  end if;

  select * into d from private.drafts where id=draft_key and owner_id=actor and stage not in ('PUBLISHED','DELETED') for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  select * into started from private.turns where owner_id=actor and request_id=rid and draft_id=draft_key for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  if started.state='DONE' then return jsonb_build_object('id',d.id,'state','DONE','draft',private.draft_view(actor,d.id)); end if;
  if started.state='FAILED' and step='fail' then return '{"state":"FAILED"}'::jsonb; end if;
  if started.version<>d.version or started.state='FAILED' or started.started_at<=now()-interval '90 seconds'
    then perform private.fail('STALE'); end if;

  if step='reserve' then
    if started.state<>'STARTED' then perform private.fail('REQUEST_REUSED'); end if;
    if (args->>'model')!~'^gemini-[a-z0-9.-]{2,55}$'
      or jsonb_typeof(args->'reserve') is distinct from 'number'
      or (args->>'reserve')!~'^[1-9][0-9]{0,9}$' then return '{"allowed":false}'::jsonb; end if;
    if not private.can_reserve_model(actor,'interview',args->>'model',(args->>'reserve')::bigint)
      then return '{"allowed":false}'::jsonb; end if;
    tokens:=(args->>'reserve')::integer;
    -- Shared ledger with dictation, photo checks and moderation. A request
    -- already billed by a different operation can never fund this turn.
    insert into private.model_usage(user_id,request_id,model,reserved,charged)
      values(actor,rid,args->>'model',tokens,tokens) on conflict do nothing;
    if not found then perform private.fail('REQUEST_REUSED'); end if;
    update private.turns set state='SENT' where owner_id=actor and request_id=rid;
    return '{"allowed":true}'::jsonb;
  end if;

  if started.state='SENT' then
    select * into bill from private.model_usage u where u.user_id=actor and u.request_id=rid for update;
    if not found or bill.started_at<started.started_at or bill.model!~'^gemini-[a-z0-9.-]{2,55}$'
      or bill.metering is not null or bill.charged<>bill.reserved
      then perform private.fail('INVALID_DRAFT'); end if;
    metered:=private.interview_metering(case when step='finish' then args#>'{result,usage}' else args->'usage' end);
    tokens:=(metered->>'totalTokenCount')::integer;
  end if;
  if step='finish' then
    result:=args->'result';
    payload:=result->'facts';
    if started.state<>'SENT' or metered is null or result->>'source' is distinct from 'GEMINI'
      or (result?'model' and result->>'model' is distinct from bill.model)
      or jsonb_typeof(payload) is distinct from 'object' or jsonb_typeof(payload->'services') is distinct from 'array'
      or jsonb_typeof(result->'missing') is distinct from 'array'
      or coalesce(result->>'status','') not in ('ASK','READY','BLOCK','REVIEW')
      or jsonb_typeof(result->'reply') is distinct from 'string'
      or char_length(result->>'reply') not between 1 and 4000 or private.clean_line(result->>'reply')=''
      then perform private.fail('INVALID_DRAFT'); end if;
    if exists(select from jsonb_array_elements(result->'missing') item where jsonb_typeof(item)<>'string')
      or exists(select from jsonb_array_elements(payload->'services') item where jsonb_typeof(item)<>'object')
      then perform private.fail('INVALID_DRAFT'); end if;
    select * into limits from private.model_limits where singleton for share;
  end if;

  -- Settle even a rejected model response when Gemini supplied valid usage.
  -- Unknown outcomes keep the full reservation. No answer or draft change
  -- survives an interruption, a revoked model or an over-budget response.
  if metered is not null then
    update private.model_usage set charged=tokens,metering=metered where user_id=actor and request_id=rid;
  end if;
  if step='fail' or limits.enabled is not true or limits.model is distinct from bill.model or tokens>bill.reserved then
    update private.turns set state='FAILED',finished_at=now(),chat_media_ids='{}' where owner_id=actor and request_id=rid;
    return '{"state":"FAILED"}'::jsonb;
  end if;
  if cardinality(started.chat_media_ids)>0 then
    -- Content and ownership are immutable while READY. Claim the whole batch
    -- under stable lock ordering, or roll it back without undoing metering.
    begin
      for file_id in select id from unnest(started.chat_media_ids) id order by id loop
        perform private.attach_media(actor,file_id,'TASK_PHOTO');
      end loop;
    exception when raise_exception then
      if sqlerrm<>'UNAVAILABLE' then raise; end if;
      update private.turns set state='FAILED',finished_at=now(),chat_media_ids='{}' where owner_id=actor and request_id=rid;
      return '{"state":"FAILED"}'::jsonb;
    end;
  end if;
  update private.turns set state='DONE',finished_at=now(),answer=result->>'reply',method='GEMINI',
    provider_reply=true,map_lookup=coalesce(payload#>>'{mapRequest,turnId}'=rid::text,false),
    places_changed=coalesce(d.facts->'locations','[]'::jsonb) is distinct from coalesce(payload->'locations','[]'::jsonb)
    where owner_id=actor and request_id=rid;
  update private.drafts set stage=result->>'status',missing=result->'missing',facts=payload,version=version+1,
    points=case when facts->'locations' is distinct from payload->'locations'
        or facts->'areas' is distinct from payload->'areas'
        or facts#>'{services,0,modes}' is distinct from payload#>'{services,0,modes}'
      then '[]'::jsonb else points end,updated_at=now()
    where id=draft_key;
  return jsonb_build_object('id',d.id,'state','DONE','draft',private.draft_view(actor,d.id));
end $$;

create or replace function gateway.question_step(actor uuid,session_key uuid,step text,args jsonb)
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
  counterpart uuid;
  terms bytea;
  body_key bytea;
  tokens integer;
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
    tokens:=(args->>'reserve')::integer;
    if not private.can_reserve_model(actor,'question',args->>'model',tokens)
      then return '{"allowed":false}'::jsonb; end if;
    insert into private.model_usage(user_id,request_id,model,reserved,charged)
      values(actor,rid,args->>'model',tokens,tokens) on conflict do nothing;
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

create or replace function gateway.dictation_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  rid uuid := (args->>'requestId')::uuid;
  seconds integer;
  tokens integer;
  attempt private.dictation_attempts;
  metered jsonb;
  prompt integer;
  output integer;
  thinking integer;
begin
  if actor is null or session_key is null or auth.jwt()->>'role' is distinct from 'service_role'
    or not exists(select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>clock_timestamp())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now()))
    then perform private.fail('SESSION_EXPIRED'); end if;
  perform private.check_account(actor);
  if step is null or step not in ('check','reserve','finish') then perform private.fail('UNKNOWN_OPERATION'); end if;
  if step<>'check' and rid is null then perform private.fail('INVALID_INPUT'); end if;

  if step='finish' then
    select * into attempt from private.dictation_attempts where user_id=actor and request_id=rid for update;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    if attempt.finished_at is null then
      metered:=args->'usage';
      prompt:=(metered->>'promptTokenCount')::integer;
      output:=(metered->>'candidatesTokenCount')::integer;
      thinking:=(metered->>'thoughtsTokenCount')::integer;
      tokens:=(metered->>'totalTokenCount')::integer;
      if prompt>0 and output>=0 and thinking>=0 and tokens>=prompt::bigint+output+thinking then
        update private.model_usage set charged=tokens,metering=jsonb_build_object(
          'promptTokenCount',prompt,'candidatesTokenCount',output,'thoughtsTokenCount',thinking,'totalTokenCount',tokens
        ) where user_id=actor and request_id=rid;
      end if;
      update private.dictation_attempts set finished_at=clock_timestamp() where user_id=actor and request_id=rid;
    end if;
    return '{"finished":true}'::jsonb;
  end if;

  if step='reserve' then
    perform private.throttle(actor,'dictation',60,60);
    seconds:=(args->>'seconds')::integer;
  else
    seconds:=30;
  end if;
  if args->>'model'='gemini-3.5-transcribe-live' then
    if seconds is null or seconds not between 1 and 120 then perform private.fail('INVALID_INPUT'); end if;
    tokens:=4096+32*seconds;
    if not private.can_reserve_model(actor,'speech',args->>'model',tokens,step='reserve')
      then return '{"allowed":false}'::jsonb; end if;
  else
    if seconds is null or seconds not between 1 and 30 then perform private.fail('INVALID_INPUT'); end if;
    tokens:=2048+32*seconds;
    if not private.can_reserve_model(actor,'dictation',args->>'model',tokens,step='reserve')
      then return '{"allowed":false}'::jsonb; end if;
  end if;
  if step='reserve' then
    insert into private.model_usage(user_id,request_id,model,reserved,charged)
      values(actor,rid,args->>'model',tokens,tokens) on conflict do nothing;
    if not found then perform private.fail('REQUEST_REUSED'); end if;
    insert into private.dictation_attempts(user_id,request_id) values(actor,rid);
  end if;
  return '{"allowed":true}'::jsonb;
exception when data_exception then perform private.fail('INVALID_INPUT');
end $$;

create or replace function gateway.photo_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  f private.media;
  r private.photo_reviews;
  prior private.photo_reviews;
  lang text;
  ids uuid[];
  list jsonb;
  rid uuid;
  lease_id uuid;
  wants_description boolean;
  cfg private.photo_settings;
  ceiling_tokens constant integer:=8192;
  policy_id text:=private.photo_policy();
  phase_now text;
  reason_now text;
  subject_now text;
  metered jsonb;
  prompt integer;
  output integer;
  thinking integer;
  tokens integer;
  bill private.model_usage;
begin
  if actor is null or session_key is null or auth.jwt()->>'role' is distinct from 'service_role'
    or not exists(select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>clock_timestamp())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=clock_timestamp()))
    then perform private.fail('SESSION_EXPIRED'); end if;
  perform private.check_account(actor);
  perform private.account_guard(actor);
  if step is null or step not in ('status','statuses','begin','reserve','finish','abort')
    or jsonb_typeof(args) is distinct from 'object' or octet_length(args::text)>4096
    then perform private.fail('INVALID_INPUT'); end if;
  select a.language into strict lang from private.accounts a where a.id=actor;
  if step in ('status','statuses') then
    perform private.throttle(actor,'photo.status',120,60);
    if step='status' then
      if args-'mediaId'<>'{}'::jsonb or args->>'mediaId' is null then perform private.fail('INVALID_INPUT'); end if;
      ids:=array[(args->>'mediaId')::uuid];
    else
      if args-'mediaIds'<>'{}'::jsonb or jsonb_typeof(args->'mediaIds') is distinct from 'array'
        then perform private.fail('INVALID_INPUT'); end if;
      if jsonb_array_length(args->'mediaIds') not between 1 and 6 then perform private.fail('INVALID_INPUT'); end if;
      select array_agg(x::uuid order by pos) into ids
        from jsonb_array_elements_text(args->'mediaIds') with ordinality a(x,pos);
      if (select count(distinct e) from unnest(ids) e)<>cardinality(ids) then perform private.fail('INVALID_INPUT'); end if;
    end if;
    select coalesce(jsonb_agg(private.photo_status(m,v,lang) order by a.pos),'[]'::jsonb) into list
      from unnest(ids) with ordinality a(mid,pos)
      join private.media m on m.id=a.mid and m.owner_id=actor and m.kind in ('AVATAR','TASK_PHOTO')
        and (m.state='ATTACHED' or (m.state='READY' and m.expires_at>clock_timestamp()))
      left join private.photo_reviews v on v.media_id=m.id and v.policy=policy_id and v.is_current
        and v.owner_id=m.owner_id and v.kind=m.kind and v.sha256=m.sha256;
    if step='statuses' then return jsonb_build_object('items',list); end if;
    if jsonb_array_length(list)<>1 then perform private.fail('UNAVAILABLE'); end if;
    return list->0;
  end if;

  rid:=(args->>'requestId')::uuid;
  if rid is null or args->>'policy' is distinct from policy_id then perform private.fail('INVALID_INPUT'); end if;
  select * into f from private.media m where m.id=(args->>'mediaId')::uuid and m.owner_id=actor
    and m.kind in ('AVATAR','TASK_PHOTO') and m.mime='image/jpeg'
    and (m.state='ATTACHED' or (m.state='READY' and m.expires_at>clock_timestamp())) for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  select * into r from private.photo_reviews v where v.media_id=f.id and v.policy=policy_id and v.is_current
    and v.owner_id=actor and v.sha256=f.sha256 and v.kind=f.kind for update;
  if step='begin' then
    if args->'confirm' is distinct from 'true'::jsonb or jsonb_typeof(args->'describe') is distinct from 'boolean'
      or (f.kind='AVATAR' and args->'describe'='true'::jsonb)
      then perform private.fail('INVALID_INPUT'); end if;
    wants_description:=(args->>'describe')::boolean;
    select * into prior from private.photo_reviews v where v.owner_id=actor and v.request_id=rid;
    if found then
      if (prior.media_id,prior.policy,prior.describe) is distinct from (f.id,policy_id,wants_description)
        then perform private.fail('REQUEST_REUSED'); end if;
      return private.photo_status(f,r,lang);
    end if;
    if r.phase in ('ALLOW','BLOCK','REVIEW') then return private.photo_status(f,r,lang); end if;
    perform private.throttle(actor,'photo.begin',24,600);
    if r.retry_at>clock_timestamp() then
      insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,is_current,phase,finished_at)
        values(actor,rid,f.id,f.kind,f.sha256,policy_id,wants_description,false,'SKIPPED',clock_timestamp());
      return private.photo_status(f,r,lang);
    end if;
    if r.media_id is not null then
      update private.photo_reviews v set is_current=false,phase='RETRY',lease=null,session_key=null,
        reason='UNCONFIRMED',finished_at=coalesce(v.finished_at,clock_timestamp())
        where v.owner_id=actor and v.request_id=r.request_id;
    end if;
    select * into cfg from private.photo_settings where singleton;
    if cfg.enabled is not true or cfg.model is distinct from args->>'model'
      or not exists(select from private.model_limits l where l.singleton and l.enabled and l.max_turn_tokens>=ceiling_tokens)
      then
      insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,phase,reason,retry_at,finished_at)
        values(actor,rid,f.id,f.kind,f.sha256,policy_id,wants_description,'RETRY','UNCONFIRMED',
          clock_timestamp()+interval '30 seconds',clock_timestamp()) returning * into r;
      return private.photo_status(f,r,lang);
    end if;
    insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,describe,phase,session_key,lease,retry_at)
      values(actor,rid,f.id,f.kind,f.sha256,policy_id,wants_description,'STARTED',session_key,gen_random_uuid(),
        clock_timestamp()+interval '60 seconds') returning * into r;
    return jsonb_build_object('state','ACQUIRED','mediaId',f.id,'kind',f.kind,'language',lang,'bytes',f.bytes,
      'sha256',f.sha256,'lease',r.lease,'policy',r.policy);
  end if;


  lease_id:=(args->>'lease')::uuid;
  if r.media_id is null or r.request_id<>rid or r.session_key is distinct from session_key
    or lease_id is null or r.lease is distinct from lease_id or r.retry_at<=clock_timestamp()
    or args->>'sha256' is distinct from f.sha256 then perform private.fail('UNAVAILABLE'); end if;
  if step='reserve' then
    if r.phase<>'STARTED' then perform private.fail('REQUEST_REUSED'); end if;
    select * into cfg from private.photo_settings where singleton for share;
    if cfg.enabled is not true or cfg.model is distinct from args->>'model'
      or r.retry_at<=clock_timestamp()
      or not private.can_reserve_model(actor,'photo',cfg.model,ceiling_tokens) then
      update private.photo_reviews v set phase='RETRY',reason='UNCONFIRMED',session_key=null,lease=null,
        retry_at=clock_timestamp()+interval '60 seconds',finished_at=clock_timestamp()
        where v.owner_id=actor and v.request_id=rid;
      return '{"allowed":false}'::jsonb;
    end if;
    insert into private.model_usage(user_id,request_id,model,reserved,charged,started_at)
      values(actor,lease_id,cfg.model,ceiling_tokens,ceiling_tokens,clock_timestamp());
    update private.photo_reviews v set phase='SENT' where v.owner_id=actor and v.request_id=rid;
    return '{"allowed":true}'::jsonb;
  end if;

  if step='abort' then
    -- The provider may have accepted an interrupted request. Retain the
    -- entire charge, and never resend on a read or a repeated request id.
    if r.phase='STARTED' and args->>'reason'='INVALID_MEDIA' then
      phase_now:='BLOCK'; reason_now:='INVALID_MEDIA';
    else
      phase_now:='RETRY'; reason_now:='UNCONFIRMED';
    end if;
  else
    if r.phase<>'SENT' then perform private.fail('UNAVAILABLE'); end if;
    select * into bill from private.model_usage u where u.user_id=actor and u.request_id=lease_id for update;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    phase_now:=args->>'decision'; reason_now:=args->>'reason'; subject_now:=args->>'subject';
    if (phase_now='ALLOW' and reason_now='OK' or phase_now='REVIEW' and reason_now='UNCONFIRMED'
      or phase_now='BLOCK' and reason_now in ('CONTACT','PRIVATE_DATA','PRIVACY','MINOR','EXPLICIT','UNSAFE'))
      is not true then perform private.fail('INVALID_INPUT'); end if;
    if subject_now is not null and (phase_now<>'ALLOW' or r.describe is not true) then
      perform private.fail('INVALID_INPUT');
    end if;
    metered:=args->'usage';
    prompt:=(metered->>'promptTokenCount')::integer;
    output:=(metered->>'candidatesTokenCount')::integer;
    thinking:=(metered->>'thoughtsTokenCount')::integer;
    tokens:=(metered->>'totalTokenCount')::integer;
    if prompt>0 and output>=0 and thinking>=0 and tokens>=prompt::bigint+output+thinking then
      update private.model_usage set charged=tokens,metering=jsonb_build_object(
        'promptTokenCount',prompt,'candidatesTokenCount',output,'thoughtsTokenCount',thinking,'totalTokenCount',tokens
      ) where user_id=actor and request_id=lease_id;
    else
      tokens:=null;
    end if;
    if tokens is null or tokens>bill.reserved or output not between 1 and 1024
      or not exists(select from private.photo_settings s where s.singleton and s.enabled and s.model=bill.model)
      or not exists(select from private.model_limits l where l.singleton and l.enabled)
      then phase_now:='REVIEW'; reason_now:='UNCONFIRMED'; subject_now:=null; end if;
  end if;
  update private.photo_reviews v set phase=phase_now,subject=subject_now,reason=reason_now,lease=null,
    session_key=null,finished_at=clock_timestamp(),
    retry_at=case when phase_now='RETRY' then clock_timestamp()+
      case when r.phase='SENT' then interval '90 seconds' else interval '30 seconds' end end
    where v.owner_id=actor and v.request_id=rid returning * into r;
  return private.photo_status(f,r,lang);
exception
  when data_exception or not_null_violation or check_violation then perform private.fail('INVALID_INPUT');
  when unique_violation then perform private.fail('REQUEST_REUSED');
end $$;
