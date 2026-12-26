-- Scope: the two interview histories and their internal allowance.
-- Match all three definitions first. Apply as one transaction.
do $check$
begin
  if not exists (select from pg_catalog.pg_proc p
    where p.oid='gateway.interview_step(uuid,uuid,text,jsonb)'::regprocedure and p.prosecdef
      and encode(sha256(convert_to(replace(p.prosrc,E'\r\n',E'\n'),'UTF8')),'hex')
        ='bfcae14408ebaffa9ea8923e66fc0143a579c4ce00b3def894b0bfad1da7fcd4') then raise exception 'PROJECTION_BASE_MISMATCH'; end if;
  if not exists (select from pg_catalog.pg_proc p
    where p.oid='gateway.confirmed_map_context(uuid,uuid,jsonb)'::regprocedure and p.prosecdef
      and encode(sha256(convert_to(replace(p.prosrc,E'\r\n',E'\n'),'UTF8')),'hex')
        ='d9cfeea35f0eb3f2cf81ff1fce4afc3f08c7bed7c21a824d870ad41db66c937e') then raise exception 'PROJECTION_BASE_MISMATCH'; end if;
  if not exists (select from pg_catalog.pg_proc p
    where p.oid='gateway.interview_clarification(uuid,uuid,text,jsonb)'::regprocedure and p.prosecdef
      and encode(sha256(convert_to(replace(p.prosrc,E'\r\n',E'\n'),'UTF8')),'hex')
        ='14c386b849ce8d88603e4b48329735a7f899ab669fd4f328e58d15b75e0c8d22') then raise exception 'PROJECTION_BASE_MISMATCH'; end if;
end $check$;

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
  shared_turn_budget boolean;
  expanded_limit integer;
  repeat_map_question boolean;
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
  correction_key uuid;
  correction_tokens bigint;
  request_version int;
  card boolean;
  lookup jsonb;
  include_draft boolean:=args->'includeDraft'='true'::jsonb;
begin
  if actor is null or session_key is null or rid is null or draft_key is null or
    auth.jwt()->>'role' is distinct from 'service_role' or not exists (
      select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>now())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now())
    ) then perform private.fail('SESSION_EXPIRED'); end if;
  if step is null or step not in ('begin','reserve','correct','fail','finish')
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
    -- The same request has already returned above. A conflict here rolls
    -- back the tentative claim before adding a turn or contacting the model.
    if d.kind='WORKER' and d.base_profile_version is distinct from coalesce(
      (select w.version from private.work_profiles w where w.user_id=actor),0)
      then perform private.fail('STALE'); end if;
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
    -- Sharing needs both consents on NEED. A previous pair is indivisible.
    -- The default policy keeps its exact historical accounting. Expanded
    -- history also counts every LF inserted between two model responses.
    with eligible as (
      select t.request_id,t.started_at,t.version,t.question,t.answer,t.after_map_reply,
        t.map_lookup,t.map_spans,t.location_shared,(t.location_shared and d.kind='NEED' and coalesce(args->'locationAllowed'='true'::jsonb,false)) can_share
      from private.turns t where t.owner_id=actor and t.draft_id=draft_key
        and t.state='DONE' and t.provider_reply
    ), measured as (
      select e.*,
        case when e.map_lookup and not e.can_share then 0 else octet_length(e.question)
          +octet_length(e.answer)+coalesce(octet_length(e.after_map_reply),0) end as payload,
        case when (not e.map_lookup or e.can_share) and e.answer<>''
          and e.after_map_reply is not null then 1 else 0 end as separator
      from eligible e
    ), policy as materialized (
      select least(l.max_turn_tokens,65536,
        case when l.day_tokens is not null then (
          select least(l.day_tokens-coalesce(sum(u.charged),0),
            l.user_day_tokens-coalesce(sum(u.charged) filter (where u.user_id=actor),0))
          from private.model_usage u
          where u.started_at>=(select date_trunc('day',clock_timestamp(),'UTC'))
        ) end) as allowance,l.day_tokens is not null as shared
      from private.model_limits l where l.singleton and l.enabled and l.max_turn_tokens>42000
    ), bounds as materialized (
      select greatest(42000,(select p.allowance from policy p))::integer as cap
    ), ranked as (
      -- Keep one continuous suffix. Only expanded windows count extra line feeds.
      select r.*,b.cap,
        sum(r.payload+case when b.cap>42000 then r.separator else 0 end)
          over (order by r.started_at desc,r.version desc rows unbounded preceding) as used
      from measured r cross join bounds b
    )
    select coalesce(jsonb_agg(jsonb_build_array(
      jsonb_build_object('role','user','text',case when q.map_lookup and not q.can_share then '' else q.question end)
        || case when q.can_share then '{"sharedLocation":true}'::jsonb else '{}'::jsonb end
        || case when q.can_share and q.map_lookup and q.map_spans is not null
             then jsonb_build_object('mapSpans',q.map_spans) else '{}'::jsonb end,
      -- The owner's private answer may repeat their street. Withhold both
      -- sides together whenever that location is no longer authorized.
      jsonb_build_object('role','assistant','text',case when q.map_lookup and not q.can_share then ''
        else concat_ws(E'\n',nullif(q.answer,''),q.after_map_reply) end)
        || case when q.map_lookup and not q.can_share then '{"privateMap":true}'::jsonb else '{}'::jsonb end
    ) order by q.started_at,q.version),'[]'),
      -- A saved follow-up can repeat the same private landmark even when
      -- neither half of the source exchange is present in the next request.
      coalesce(bool_or((not q.map_lookup or q.can_share)
        and q.request_id::text=d.facts#>>'{afterMap,turnId}'),false),
      (select b.cap from bounds b),(select p.shared from policy p)
      into history,repeat_map_question,expanded_limit,shared_turn_budget
    from ranked q where q.used<=q.cap;
    insert into private.turns(owner_id,request_id,draft_id,version,question,chat_media_ids,chat_media_digest,location_shared,accepts_map_ack)
      values(actor,rid,draft_key,d.version,requested,chat_ids,chat_digest,
        d.kind='NEED' and coalesce(args->'locationAllowed'='true'::jsonb,false),
        d.kind='NEED' and d.market='RS' and args @> '{"mapAck":true,"locationAllowed":true}'::jsonb);
    select case when c.version=coalesce((args->>'catalogVersion')::bigint,-1) then null else c.snapshot end
      into snapshot from private.catalog_state c where c.singleton;
    return jsonb_build_object('id',draft_key,'state','ACQUIRED','market',m.id,'language',a.language,
      'timeZone',m.zone,'currency',m.currency,'now',now(),'role',d.kind,'facts',private.active_interview_facts(d.facts),
      'businessEnabled',m.business_enabled,'chatFiles',chat_files,'photoCount',0,'selectedPhotoCount',0,
      'confirmedPlaces',(select count(*) from jsonb_array_elements(d.points) p where p->'confirmed'='true'::jsonb),
      'canRepeatMapQuestion',repeat_map_question,'text',requested,'catalog',snapshot,'history',history)
      -- Leave subsequent work room only on a finite plan. This is not a grant.
      || case when shared_turn_budget and expanded_limit>42000 then '{"sharedTurnBudget":true}'::jsonb else '{}'::jsonb end
      || case when expanded_limit>42000 then jsonb_build_object('turnLimit',expanded_limit) else '{}'::jsonb end;
  end if;

  select * into d from private.drafts where id=draft_key and owner_id=actor and stage not in ('PUBLISHED','DELETED') for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  select * into started from private.turns where owner_id=actor and request_id=rid and draft_id=draft_key for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  -- A repeated "correct" is never a new grant, even after terminal delivery.
  if step='correct' and (started.state<>'SENT' or started.correction_id is not null)
    then perform private.fail('REQUEST_REUSED'); end if;
  if started.state='DONE' then return jsonb_build_object('id',d.id,'state','DONE','draft',private.draft_view(actor,d.id)); end if;
  if started.state='FAILED' and (step='fail' or (step='finish' and include_draft)) then
    if include_draft and started.version=d.version then
      return jsonb_build_object('state','FAILED','draft',private.draft_view(actor,d.id));
    end if;
    return '{"state":"FAILED"}'::jsonb;
  end if;
  if started.version<>d.version or started.state='FAILED' or started.started_at<=now()-interval '90 seconds'
    then perform private.fail('STALE'); end if;

  if step='reserve' then
    if started.state<>'STARTED' then perform private.fail('REQUEST_REUSED'); end if;
    -- The profile may also have changed between acquisition and dispatch.
    -- The normal failure receipt closes the claim without a token debit.
    if d.kind='WORKER' and d.base_profile_version is distinct from coalesce(
      (select w.version from private.work_profiles w where w.user_id=actor),0)
      then perform private.fail('STALE'); end if;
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
    select * into bill from private.model_usage u
      where u.user_id=actor and u.request_id=coalesce(started.correction_id,rid) for update;
    if not found or bill.started_at<started.started_at or bill.model!~'^gemini-[a-z0-9.-]{2,55}$'
      or bill.metering is not null or bill.charged<>bill.reserved
      then perform private.fail('INVALID_DRAFT'); end if;
    metered:=private.interview_metering(case when step='finish' then args#>'{result,usage}' else args->'usage' end);
    tokens:=(metered->>'totalTokenCount')::integer;
  end if;
  if step='correct' then
    -- Only the trusted validator can attest a rejected result. Neither the
    -- rejected text nor its diagnostics become part of the conversation.
    if metered is null or tokens>bill.reserved or args->>'model' is distinct from bill.model
      or coalesce(args->>'issue','') not in ('INCOMPLETE_FIELDS','INVALID_MODEL_RESPONSE',
        'CONFLICTING_STATUS','INVALID_COVERAGE','INVALID_REPLY','PRIVATE_REPLY')
      or args-array['requestId','draftId','model','reserve','usage','issue']<>'{}'::jsonb
      or jsonb_typeof(args->'reserve') is distinct from 'number'
      or (args->>'reserve')!~'^[1-9][0-9]{0,9}$'
      then return '{"allowed":false}'::jsonb; end if;
    correction_tokens:=(args->>'reserve')::bigint;
    -- Bounded plans must count the first actual charge, not its upper
    -- bound. Roll it back too if the new reservation is not authorized.
    begin
      update private.model_usage set charged=tokens,metering=metered
        where user_id=actor and request_id=rid;
      if not private.can_reserve_model(actor,'interview',bill.model,correction_tokens)
         or started.started_at<=clock_timestamp()-interval '90 seconds'
        then raise sqlstate 'UC001'; end if;
      correction_key:=gen_random_uuid();
      insert into private.model_usage(user_id,request_id,model,reserved,charged)
        values(actor,correction_key,bill.model,correction_tokens::integer,correction_tokens::integer);
      update private.turns set correction_id=correction_key where owner_id=actor and request_id=rid;
    exception when sqlstate 'UC001' then
      return '{"allowed":false}'::jsonb;
    end;
    return '{"allowed":true}'::jsonb;
  end if;
  if step='finish' then
    result:=args->'result';
    payload:=result->'facts';
    card:=coalesce(result->'mapAck'='true'::jsonb,false);
    if started.state<>'SENT' or metered is null or result->>'source' is distinct from 'GEMINI'
      or (result?'model' and result->>'model' is distinct from bill.model)
      or jsonb_typeof(payload) is distinct from 'object' or jsonb_typeof(payload->'services') is distinct from 'array'
      or jsonb_typeof(result->'missing') is distinct from 'array'
      or coalesce(result->>'status','') not in ('ASK','READY','BLOCK','REVIEW')
      or jsonb_typeof(result->'reply') is distinct from 'string'
      or (not card and (char_length(result->>'reply') not between 1 and 4000 or private.clean_line(result->>'reply')=''))
      then perform private.fail('INVALID_DRAFT'); end if;
    if exists(select from jsonb_array_elements(result->'missing') item where jsonb_typeof(item)<>'string')
      or exists(select from jsonb_array_elements(payload->'services') item where jsonb_typeof(item)<>'object')
      then perform private.fail('INVALID_DRAFT'); end if;
    if card then
      -- Empty text only attests the model's map action. Every slot needs
      -- a new hit. track_map_request still verifies the owner, coordinates,
      -- label, place and expiry of each proof in this very transaction.
      lookup:=payload->'mapRequest';
      if not started.accepts_map_ack or not started.location_shared or started.map_answer_id is not null
        or d.kind<>'NEED' or d.market<>'RS' or result->>'reply'<>''
        or result->>'status' not in ('ASK','READY') or payload->>'intent' is distinct from 'REQUEST'
        or payload ?| array['partialRoute','pendingStreet','afterMap','awaitingAddress']
        or result->'missing'?'locations'
        or jsonb_array_length(payload->'services')<>1
        or payload#>'{services,0,modes}' is distinct from '["ON_SITE"]'::jsonb
        or lookup->>'turnId' is distinct from rid::text
        or jsonb_typeof(payload->'locations') is distinct from 'array'
        or jsonb_typeof(lookup->'queries') is distinct from 'array'
        or jsonb_typeof(lookup->'suggestions') is distinct from 'array'
        then perform private.fail('INVALID_DRAFT'); end if;
      if jsonb_array_length(payload->'locations') not between 1 and 12
        or jsonb_array_length(lookup->'queries')<>jsonb_array_length(payload->'locations')
        or jsonb_array_length(lookup->'suggestions')<>jsonb_array_length(payload->'locations')
        or exists(select from jsonb_array_elements(payload->'locations') l
          where jsonb_typeof(l)<>'string' or private.clean_line(l#>>'{}')='')
        or exists(select from jsonb_array_elements(lookup->'queries') q
          where jsonb_typeof(q)<>'string' or private.clean_line(q#>>'{}')='')
        or exists(select from jsonb_array_elements(lookup->'suggestions') hit
          where jsonb_typeof(hit)<>'object' or jsonb_typeof(hit->'latitude') is distinct from 'number'
            or jsonb_typeof(hit->'longitude') is distinct from 'number')
        then perform private.fail('INVALID_DRAFT'); end if;
    end if;
    -- Reject invalid state from any Edge version without losing usage or
    -- overwriting a draft. An existing broken draft can still be repaired.
    if result?'mapSpans' and (d.kind<>'NEED' or not started.location_shared or
        not (payload?'partialRoute' or coalesce(payload#>>'{mapRequest,turnId}'=rid::text,false)) or
        case when jsonb_typeof(result->'mapSpans')='array' then
          jsonb_array_length(result->'mapSpans') not between 1 and 12 or exists (
            select from jsonb_array_elements(result->'mapSpans') x
             where case when jsonb_typeof(x)='array' and jsonb_typeof(x->0)='number' and jsonb_typeof(x->1)='number'
                then jsonb_array_length(x)<>2 or (x->>0) !~ '^[0-9]{1,5}$' or (x->>1) !~ '^[0-9]{1,3}$'
                  or (x->>1)::numeric not between 3 and 120 or (x->>0)::numeric+(x->>1)::numeric>16384
                else true end)
        else true end)
      then step:='fail'; end if;
    if (payload?'partialRoute' and (d.kind<>'NEED' or result->>'status'='READY'))
      or (payload#>>'{schedule,startsAt}')::timestamptz >= (payload#>>'{schedule,endsAt}')::timestamptz
      then step:='fail'; end if;
    select * into limits from private.model_limits where singleton for share;
  end if;

  -- Settle even a rejected model response when Gemini supplied valid usage.
  -- Unknown outcomes keep the full reservation. No answer or draft change
  -- survives an interruption, a revoked model or an over-budget response.
  if metered is not null then
    update private.model_usage set charged=tokens,metering=metered
      where user_id=actor and request_id=bill.request_id;
  end if;
  if step='fail' or limits.enabled is not true or limits.model is distinct from bill.model or tokens>bill.reserved then
    update private.turns set state='FAILED',finished_at=now(),chat_media_ids='{}' where owner_id=actor and request_id=rid;
    if include_draft then return jsonb_build_object('state','FAILED','draft',private.draft_view(actor,d.id)); end if;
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
      if include_draft then return jsonb_build_object('state','FAILED','draft',private.draft_view(actor,d.id)); end if;
      return '{"state":"FAILED"}'::jsonb;
    end;
  end if;
  update private.turns set state='DONE',finished_at=now(),answer=result->>'reply',method='GEMINI',
    -- A street waiting for a city belongs to the short-lived continuation
    -- in focused_interview_step. It is never replayable as a confirmed lookup.
    location_shared=location_shared and not (payload?'pendingStreet'),
    map_spans=result->'mapSpans',
    provider_reply=true,map_lookup=payload?'partialRoute' or coalesce(payload#>>'{mapRequest,turnId}'=rid::text,false),
    places_changed=coalesce(d.facts->'locations','[]'::jsonb) is distinct from coalesce(payload->'locations','[]'::jsonb)
    where owner_id=actor and request_id=rid;
  -- The answer to an aside belongs in the conversation. The draft keeps
  -- its last decision and its home-screen destination only if no business
  -- field changed. A request to show the author's own pin is display-only.
  if payload->>'intent'='TALK' and result->>'status'='ASK' and result->'missing' <@ d.missing
     and d.stage in ('ASK','READY') and (d.stage='ASK' or d.missing='[]'::jsonb)
     and (not (payload?'partialRoute') or (d.stage='ASK' and d.missing?'locations'))
     and (d.facts->>'intent'=case d.kind when 'NEED' then 'REQUEST' else 'OFFER' end
       or (not (d.facts?'intent') and jsonb_array_length(d.facts->'services')>0))
     -- A street awaiting its city is valid for one turn. Ignore its removal
     -- only on the old side; never copy offsets onto the new question.
     and payload-array['intent','showPointsAt'] =
       private.active_interview_facts(d.facts)-
         (case when d.kind='NEED' and d.stage='ASK' and not (payload?'pendingStreet')
           then array['intent','showPointsAt','pendingStreet']
           else array['intent','showPointsAt'] end)
  then
    payload:=(payload-'intent') || case when d.facts?'intent'
      then jsonb_build_object('intent',d.facts->'intent') else '{}'::jsonb end;
    result:=result||jsonb_build_object('status',d.stage,'missing',d.missing);
  end if;
  update private.drafts set stage=result->>'status',missing=result->'missing',facts=payload,version=version+1,
    points=case when facts->'locations' is distinct from payload->'locations'
        or facts->'areas' is distinct from payload->'areas'
        or facts#>'{services,0,modes}' is distinct from payload#>'{services,0,modes}'
      then '[]'::jsonb else points end,updated_at=now()
    where id=draft_key returning facts into payload;
  -- A valid but expiring proof may have been removed or shortened by
  -- the draft triggers. Never acknowledge a card the owner cannot open.
  if card and (payload#>>'{mapRequest,turnId}' is distinct from rid::text
      or coalesce((payload#>>'{mapRequest,expiresAt}')::bigint,0)<=extract(epoch from clock_timestamp())*1000)
    then perform private.fail('INVALID_DRAFT'); end if;
  return jsonb_build_object('id',d.id,'state','DONE','draft',private.draft_view(actor,d.id));
end $$;

create or replace function gateway.confirmed_map_context(actor uuid,session_key uuid,args jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  result jsonb:=gateway.map_followup_step(actor,session_key,'map.begin',args);
  d private.drafts;
  plan jsonb;
  route jsonb;
  areas jsonb;
  history jsonb;
  expanded_limit integer;
  snapshot jsonb;
  scope text;
  known jsonb;
begin
  -- Receipt, active turn, session, actor, expected revision, complete route
  -- and pending grants are checked under this same lock by map_followup_step.
  if result->>'state' is distinct from 'ACQUIRED' then return result; end if;
  select * into strict d from private.drafts
    where id=(args->>'draftId')::uuid and owner_id=actor and version=(args->>'version')::int
      and kind='NEED' and market='RS' and stage='ASK';

  -- Same ordered public registry names as interview_with_localities. A
  -- district may only come from the verified/public part of a saved point.
  select jsonb_agg(private.confirmed_interview_name(x.pin,p.name) order by x.n),jsonb_agg(case
      when x.pin ?| array['resolutionId','manualTerritoryId']
        and char_length(x.pin->>'area') between 1 and 100
        and private.service_key(x.pin->>'area') is distinct from private.service_key(x.pin->>'privateLabel')
        then x.pin->>'area' end order by x.n)
    into route,areas
    from jsonb_array_elements(d.points) with ordinality x(pin,n)
    join private.places p on p.id=x.pin->>'placeId' and p.market=d.market and x.pin->'confirmed'='true';
  if jsonb_array_length(route) is distinct from jsonb_array_length(d.points) then return '{"state":"SKIP"}'; end if;

  -- No map consent is inferred from a confirmed pin. A previous pair is indivisible.
  -- The default policy keeps its exact historical accounting. Expanded
  -- history also counts every LF inserted between two model responses.
  with eligible as (
    select t.started_at,t.version,t.question,t.answer,t.after_map_reply,t.map_lookup
    from private.turns t where t.owner_id=actor and t.draft_id=d.id and t.version<=d.version-2
      and t.state='DONE' and t.provider_reply
  ), measured as (
    select e.*,
      case when e.map_lookup then 0 else octet_length(e.question)
        +octet_length(e.answer)+coalesce(octet_length(e.after_map_reply),0) end as payload,
      case when not e.map_lookup and e.after_map_reply is not null then 1 else 0 end as separator
    from eligible e
  ), policy as materialized (
    select least(l.max_turn_tokens,65536,
      case when l.day_tokens is not null then (
        select least(l.day_tokens-coalesce(sum(u.charged),0),
          l.user_day_tokens-coalesce(sum(u.charged) filter (where u.user_id=actor),0))
        from private.model_usage u
        where u.started_at>=(select date_trunc('day',clock_timestamp(),'UTC'))
      ) end) as allowance
    from private.model_limits l where l.singleton and l.enabled and l.max_turn_tokens>42000
  ), bounds as materialized (
    select greatest(42000,(select p.allowance from policy p))::integer as cap
  ), ranked as (
    -- Keep one continuous suffix. Only expanded windows count extra line feeds.
    select r.*,b.cap,
      sum(r.payload+case when b.cap>42000 then r.separator else 0 end)
        over (order by r.started_at desc,r.version desc rows unbounded preceding) as used
    from measured r cross join bounds b
  )
  select coalesce(jsonb_agg(jsonb_build_array(
    jsonb_build_object('role','user','text',case when q.map_lookup then '' else q.question end),
    case when q.map_lookup then '{"role":"assistant","text":"","privateMap":true}'::jsonb
      else jsonb_build_object('role','assistant','text',concat_ws(E'\n',q.answer,q.after_map_reply)) end
    ) order by q.started_at,q.version),'[]'),
    (select b.cap from bounds b) into history,expanded_limit
  from ranked q where q.used<=q.cap;

  known:=result->'known';
  scope:=d.facts->>'scope';
  if jsonb_typeof(d.facts->'scope')='string' and char_length(scope) between 2 and 4000
    then known:=known||jsonb_build_object('scope',scope); end if;

  -- Only the selected service, never a whole arbitrary facts object. The
  -- server converts its catalogue ID(s) to model references. A new service
  -- keeps its proposed parent and path, not any private provider metadata.
  plan:=d.facts#>'{services,0}';
  plan:=jsonb_build_object('id',plan->'id','label',known->'service','modes',plan->'modes')
    || case when plan->>'id' is null and jsonb_typeof(plan->'path')='array' then
      jsonb_strip_nulls(jsonb_build_object('parentId',plan->'parentId','proposedAt',plan->'proposedAt',
        'path',(select jsonb_agg(jsonb_build_object('kind',p->'kind','label',p->'label') order by n)
          from jsonb_array_elements(plan->'path') with ordinality x(p,n)
          having bool_and(coalesce(p->>'kind' in ('GROUP','SERVICE') and jsonb_typeof(p->'label')='string'
            and char_length(p->>'label') between 1 and 120,false)))))
      else '{}'::jsonb end;

  select case when c.version=(args->>'catalogVersion')::bigint then null else c.snapshot end
    into snapshot from private.catalog_state c where c.singleton;
  return result||jsonb_build_object('role','NEED','text','','known',known,'history',history,
    'catalog',snapshot,'businessEnabled',(select business_enabled from private.markets where id=d.market),
    'facts',(known-'service')||jsonb_build_object('intent','REQUEST','services',jsonb_build_array(plan),'locations',route),
    'confirmedPlaces',jsonb_array_length(route),'confirmedLocalities',route,'canRepeatMapQuestion',false)
    -- Match an ordinary ACQUIRED interview. map.reserve still checks
    -- the live policy. This is not the separate after-search grant.
    || case when expanded_limit>42000 then jsonb_build_object('turnLimit',expanded_limit) else '{}'::jsonb end
    || case when areas @? '$[*] ? (@ != null)' then jsonb_build_object('confirmedAreas',areas) else '{}'::jsonb end;
end $$;

create or replace function gateway.interview_clarification(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  receipt jsonb;
  draft_key uuid:=(args->>'draftId')::uuid;
  rid uuid:=(args->>'requestId')::uuid;
  sent boolean;
  hint text;
  hint_at text;
begin
  if step='fail' then
    -- A replay cannot turn an already FAILED receipt into permission. Do
    -- not lock a turn before its draft. The authorized step takes both locks.
    if args @> '{"mayClarify":true}' then
      select t.state='SENT' into sent from private.turns t
      where t.owner_id=actor and t.draft_id=draft_key and t.request_id=rid;
    end if;
    receipt:=gateway.focused_interview_step(actor,session_key,step,args);
    if sent and receipt->>'state'='FAILED' then
      update private.turns t set may_clarify=true
      from private.model_usage u, private.model_limits l, private.drafts d
      where t.owner_id=actor and t.draft_id=draft_key and t.request_id=rid
        and t.state='FAILED' and t.finished_at=now() and t.answer is null and not t.provider_reply
        and t.edit_focus is null and t.chat_media_digest is null and not t.map_lookup
        and t.map_answer_id is null and t.map_spans is null
        and d.id=draft_key and d.owner_id=actor and d.version=t.version
        and d.stage in ('EMPTY','ASK','READY') and (d.kind='WORKER' or t.location_shared)
        and u.user_id=actor and u.request_id=coalesce(t.correction_id,rid)
        and u.metering is not null and u.charged<=u.reserved and l.singleton and l.enabled and l.model=u.model;
    end if;
    return receipt;
  end if;
  if step is distinct from 'begin' then perform private.fail('UNKNOWN_OPERATION'); end if;
  receipt:=case when args->>'role'='NEED' then gateway.interview_with_localities(actor,session_key,args)
    else gateway.focused_interview_step(actor,session_key,step,args) end;
  -- The history query already computed any optional allowance. Do not
  -- overwrite it with an unconditional per-turn maximum here.
  if receipt->>'state' is distinct from 'ACQUIRED' then return receipt; end if;
  if receipt?'focus'
      or receipt->'chatFiles'<>'[]'::jsonb
      or (receipt->>'role'='NEED' and args->'locationAllowed' is distinct from 'true'::jsonb)
      or receipt->'facts' ?| array['partialRoute','pendingStreet','locationChange','mapNext'] then return receipt; end if;

  -- Look at exactly one predecessor, including attempts with inadequate
  -- evidence. Never search past a newer decision for an eligible older one.
  select prev.question,to_char(prev.started_at at time zone (receipt->>'timeZone'),'YYYY-MM-DD"T"HH24:MI')
    into hint,hint_at from (
    select t.may_clarify,t.state,t.version,t.question,t.started_at,t.finished_at from private.turns t
    where t.owner_id=actor and t.draft_id=draft_key and t.request_id<>rid
    order by t.started_at desc,t.version desc,(t.state='FAILED'),t.request_id desc limit 1
  ) prev join private.drafts d on d.id=draft_key and d.owner_id=actor
  where prev.may_clarify and prev.state='FAILED' and prev.version=(args->>'version')::int
    and d.stage in ('EMPTY','ASK','READY') and d.version=prev.version
    and prev.finished_at is not null and char_length(prev.question) between 1 and 8192
    and lower(private.clean_line(prev.question))<>lower(private.clean_line(receipt->>'text'));
  if hint is not null then receipt:=receipt||jsonb_build_object('unappliedText',hint,'unappliedAt',hint_at); end if;
  return receipt;
end $$;
