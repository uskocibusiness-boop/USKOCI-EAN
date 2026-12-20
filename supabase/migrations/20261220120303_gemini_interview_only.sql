-- Only the trusted interview Edge worker can attest a Gemini response.
-- Existing turns, including legacy replies and their report links, stay intact.
-- Reject partial/invalid counters and discard all other provider metadata.
create function private.interview_metering(receipt jsonb) returns jsonb
language plpgsql immutable strict set search_path = '' as $$
declare
  key_name text;
  n bigint;
  parts bigint:=0;
  total bigint;
  counters jsonb:='{}';
begin
  if jsonb_typeof(receipt)<>'object' or not (receipt?'totalTokenCount') then return null; end if;
  foreach key_name in array array['totalTokenCount','promptTokenCount','candidatesTokenCount','thoughtsTokenCount','cachedContentTokenCount'] loop
    if not (receipt?key_name) then continue; end if;
    if jsonb_typeof(receipt->key_name)<>'number' or (receipt->>key_name)!~'^(0|[1-9][0-9]{0,9})$'
      then return null; end if;
    n:=(receipt->>key_name)::bigint;
    if n>2147483647 then return null; end if;
    if key_name='totalTokenCount' then total:=n;
    elsif key_name<>'cachedContentTokenCount' then parts:=parts+n; end if;
    counters:=counters||jsonb_build_object(key_name,n);
  end loop;
  -- Cached tokens are a subset of the prompt, not extra output.
  if counters?'cachedContentTokenCount' and (not counters?'promptTokenCount'
     or (counters->>'cachedContentTokenCount')::bigint>(counters->>'promptTokenCount')::bigint)
    then return null; end if;
  if total>0 and total>=parts then return counters; end if;
  return null;
end $$;
revoke all on function private.interview_metering(jsonb) from public,anon,authenticated,service_role;

-- Old text remains available for reports and data portability. A legacy
-- template is never presented to a user or model as an assistant response.
alter table private.turns
  add column provider_reply boolean not null default false,
  add column places_changed boolean not null default false,
  add constraint attested_reply check (not provider_reply or (state='DONE' and method is not distinct from 'GEMINI' and answer is not null));
create or replace function private.initial_draft_view(actor uuid, draft_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,'version',d.version,
    'facts',d.facts,'missing',d.missing,'points',d.points,'mediaIds',d.attachments,
    'updatedAt',d.updated_at,'resultId',d.result_id,
    'turns',coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'requestId',t.request_id,
          'state',case when t.state in ('STARTED','SENT') and t.started_at<=now()-interval '90 seconds'
            then 'FAILED' else t.state end,
          'text',t.question,'reply',case when t.provider_reply then t.answer end,
          'placesChanged',t.places_changed,'at',t.started_at
        ) || case when t.edit_focus is null then '{}'::jsonb
          else jsonb_build_object('focus',t.edit_focus,'version',t.version) end
        order by t.started_at, t.request_id
      )
      from (select tr.* from private.turns tr where tr.draft_id=d.id and tr.owner_id=d.owner_id
        order by tr.started_at desc,tr.request_id desc limit 60) t
    ),'[]'::jsonb)
  ) from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
$$;

-- Use the existing service-only, focus-aware entry point. It retains the
-- identity of a replay (account, request, draft, revision, role, focus, text).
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
  snapshot jsonb;
  result jsonb;
  requested text;
  tokens integer;
  metered jsonb;
  bill private.model_usage;
  day_start timestamptz;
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
    requested:=btrim(args->>'text');
    request_version:=(args->>'version')::int;
    if jsonb_typeof(args->'text') is distinct from 'string' or char_length(requested) not between 1 and 8192
      or private.clean_line(requested)=''
      or args->>'role' is null or args->>'role' not in ('NEED','WORKER')
      or request_version<0 or request_version is null then perform private.fail('INVALID_INPUT'); end if;
    perform pg_advisory_xact_lock(hashtextextended(actor::text||rid::text,1));
    select * into started from private.turns where owner_id=actor and request_id=rid;
    if found then
      if started.draft_id<>draft_key or started.question<>requested or started.version<>request_version
        then perform private.fail('REQUEST_REUSED'); end if;
      return jsonb_build_object('id',draft_key,'state',case when started.state in ('STARTED','SENT')
        and started.started_at<=now()-interval '90 seconds' then 'FAILED' else started.state end,
        'draft',private.draft_view(actor,draft_key));
    end if;
    perform private.throttle(actor,'interview',20,60);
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
    -- Bounded context for follow-up and corrections. Exact confirmed map
    -- points, attachment paths, email and account identity never enter it.
    select coalesce(jsonb_agg(jsonb_build_array(
      jsonb_build_object('role','user','text',left(q.question,900)),
      jsonb_build_object('role','assistant','text',left(q.answer,420))
    ) order by q.started_at),'[]') into history
    from (select * from private.turns where draft_id=draft_key and owner_id=actor and state='DONE' and provider_reply
      order by started_at desc limit 5) q;
    insert into private.turns(owner_id,request_id,draft_id,version,question)
      values(actor,rid,draft_key,d.version,requested);
    select case when c.version=coalesce((args->>'catalogVersion')::bigint,-1) then null else c.snapshot end
      into snapshot from private.catalog_state c where c.singleton;
    return jsonb_build_object('id',draft_key,'state','ACQUIRED','market',m.id,'language',a.language,
      'timeZone',m.zone,'currency',m.currency,'now',now(),'role',d.kind,'facts',d.facts,
      'businessEnabled',m.business_enabled,'photoCount',cardinality(d.attachments),'selectedPhotoCount',cardinality(d.public_photos),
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
    select * into limits from private.model_limits where singleton for update;
    if not found or not limits.enabled or limits.model!~'^gemini-[a-z0-9.-]{2,55}$'
      or limits.model is distinct from args->>'model'
      or jsonb_typeof(args->'reserve') is distinct from 'number'
      or (args->>'reserve')!~'^[1-9][0-9]{0,9}$' then return '{"allowed":false}'::jsonb; end if;
    if (args->>'reserve')::bigint>limits.max_turn_tokens then return '{"allowed":false}'::jsonb; end if;
    tokens:=(args->>'reserve')::integer;
    day_start:=date_trunc('day',now(),'UTC');
    if (select coalesce(sum(charged),0) from private.model_usage where started_at>=day_start)+tokens>limits.day_tokens
      or (select coalesce(sum(charged),0) from private.model_usage where started_at>=day_start and user_id=actor)
        +tokens>limits.user_day_tokens then return '{"allowed":false}'::jsonb; end if;
    -- Shared budget with dictation, photo checks and moderation. A request
    -- already billed by a different operation can never fund this turn.
    insert into private.model_usage(user_id,request_id,model,reserved,charged)
      values(actor,rid,limits.model,tokens,tokens) on conflict do nothing;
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
    update private.turns set state='FAILED',finished_at=now() where owner_id=actor and request_id=rid;
    return '{"state":"FAILED"}'::jsonb;
  end if;
  update private.turns set state='DONE',finished_at=now(),answer=result->>'reply',method='GEMINI',
    provider_reply=true,places_changed=coalesce(d.facts->'locations','[]'::jsonb) is distinct from coalesce(payload->'locations','[]'::jsonb)
    where owner_id=actor and request_id=rid;
  update private.drafts set stage=result->>'status',missing=result->'missing',facts=payload,version=version+1,
    points=case when facts->'locations' is distinct from payload->'locations'
        or facts->'areas' is distinct from payload->'areas'
        or facts#>'{services,0,modes}' is distinct from payload#>'{services,0,modes}'
      then '[]'::jsonb else points end,updated_at=now()
    where id=draft_key;
  return jsonb_build_object('id',d.id,'state','DONE','draft',private.draft_view(actor,d.id));
end $$;

-- No direct calls around gateway.focused_interview_step.
revoke all on function gateway.interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;
