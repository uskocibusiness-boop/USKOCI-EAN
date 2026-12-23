-- Record only the permission used on the original turn. Neither an old
-- lookup nor a later opt-in grants permission retroactively.
alter table private.turns add column location_shared boolean not null default false;
-- Store offsets into the owner's existing text, never an extra copy of a
-- search, label or coordinate. Retire them with the original turn.
alter table private.turns add column map_spans jsonb;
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
    -- Complete exchanges in chronological order. Bound the SQL result by
    -- the same raw byte ceiling as transport, which accounts for the actual
    -- model prefix, images and escaped JSON before choosing the final suffix.
    select coalesce(jsonb_agg(jsonb_build_array(
      jsonb_build_object('role','user','text',case when q.map_lookup and not q.can_share then '' else q.question end)
        || case when q.can_share then '{"sharedLocation":true}'::jsonb else '{}'::jsonb end
        || case when q.can_share and q.map_lookup and q.map_spans is not null
             then jsonb_build_object('mapSpans',q.map_spans) else '{}'::jsonb end,
      -- The owner's private answer may repeat their street. Withhold both
      -- sides together whenever that location is no longer authorized.
      jsonb_build_object('role','assistant','text',case when q.map_lookup and not q.can_share then ''
        else concat_ws(E'\n',q.answer,q.after_map_reply) end)
        || case when q.map_lookup and not q.can_share then '{"privateMap":true}'::jsonb else '{}'::jsonb end
    ) order by q.started_at,q.version),'[]'),
      -- A saved follow-up can repeat the same private landmark even when
      -- neither half of the source exchange is present in the next request.
      coalesce(bool_or((not q.map_lookup or q.can_share)
        and q.request_id::text=d.facts#>>'{afterMap,turnId}'),false)
      into history,repeat_map_question
    from (select h.*,
        sum(case when h.map_lookup and not h.can_share then 0
          else octet_length(h.answer)+octet_length(h.question)+coalesce(octet_length(h.after_map_reply),0) end)
          over(order by h.started_at desc,h.version desc rows unbounded preceding) as history_bytes
      from (select t.request_id,t.started_at,t.version,t.question,t.answer,t.after_map_reply,t.map_lookup,t.map_spans,
          (t.location_shared and d.kind='NEED' and coalesce(args->'locationAllowed'='true'::jsonb,false)) can_share
        from private.turns t where t.draft_id=draft_key and t.owner_id=actor and t.state='DONE' and t.provider_reply) h) q
    where q.history_bytes<=42000;
    insert into private.turns(owner_id,request_id,draft_id,version,question,chat_media_ids,chat_media_digest,location_shared)
      values(actor,rid,draft_key,d.version,requested,chat_ids,chat_digest,
        d.kind='NEED' and coalesce(args->'locationAllowed'='true'::jsonb,false));
    select case when c.version=coalesce((args->>'catalogVersion')::bigint,-1) then null else c.snapshot end
      into snapshot from private.catalog_state c where c.singleton;
    return jsonb_build_object('id',draft_key,'state','ACQUIRED','market',m.id,'language',a.language,
      'timeZone',m.zone,'currency',m.currency,'now',now(),'role',d.kind,'facts',private.active_interview_facts(d.facts),
      'businessEnabled',m.business_enabled,'chatFiles',chat_files,'photoCount',0,'selectedPhotoCount',0,
      'confirmedPlaces',(select count(*) from jsonb_array_elements(d.points) p where p->'confirmed'='true'::jsonb),
      'canRepeatMapQuestion',repeat_map_question,'text',requested,'catalog',snapshot,'history',history);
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
    where id=draft_key;
  return jsonb_build_object('id',d.id,'state','DONE','draft',private.draft_view(actor,d.id));
end $$;

revoke all on function gateway.interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;

-- The private answer is not a key. Bind the short-lived exception to the
-- preceding successful version and its position in this same draft.
create or replace function gateway.focused_interview_step(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  receipt jsonb;
  focus jsonb := nullif(args->'focus','null'::jsonb);
  field_name text := focus->>'field';
  supplied_role text := args->>'role';
  previous_focus jsonb;
  previous_role text;
  idx int;
  place_field text;
  marker jsonb;
  prior_question text;
begin
  -- The original step owns authorization, account / session checks, throttles,
  -- version checks, token reservations and the lock for (actor, request_id).
  receipt := gateway.interview_step(actor, session_key, step, args);
  if step='finish' and receipt#>'{draft,facts,pendingStreet}' is not null
      and receipt#>>'{draft,role}'='NEED' and receipt->>'state'='DONE' then
    update private.turns t set map_lookup=true
      where t.owner_id=actor and t.request_id=(args->>'requestId')::uuid
        and t.draft_id=(args->>'draftId')::uuid and t.state='DONE' and t.provider_reply
        and t.version+1=(receipt#>>'{draft,version}')::int and not t.map_lookup;
  end if;
  if step <> 'begin' then return receipt; end if;

  if receipt->>'state' <> 'ACQUIRED' then
    select t.edit_focus, d.kind::text into previous_focus, previous_role
      from private.turns t join private.drafts d on d.id = t.draft_id
      where t.owner_id = actor and t.request_id = (args->>'requestId')::uuid;
    if not found or previous_focus is distinct from focus or previous_role is distinct from supplied_role
      then perform private.fail('REQUEST_REUSED'); end if;
    return receipt;
  end if;
  -- Never grant the exception on a receipt replay. The underlying step
  -- has already locked the draft and inserted this one STARTED turn.
  marker:=receipt#>'{facts,pendingStreet}';
  if marker is not null then
    if supplied_role='NEED' and args->'locationAllowed'='true'::jsonb
        and marker->'stop'='1'::jsonb and marker->>'expiresAt' ~ '^[0-9]{13}$'
        and marker->>'start' ~ '^[0-9]{1,3}$' and marker->>'size' ~ '^[0-9]{1,3}$'
        and marker->>'length' ~ '^[0-9]{1,3}$'
        and receipt#>>'{history,-1,0,text}'='' and receipt#>>'{history,-1,1,privateMap}'='true' then
      select prev.question into prior_question
      from private.turns cur join private.turns prev
        on prev.draft_id=cur.draft_id and prev.owner_id=cur.owner_id and prev.version=cur.version-1
      where cur.owner_id=actor and cur.request_id=(args->>'requestId')::uuid and cur.state='STARTED'
        and prev.state='DONE' and prev.provider_reply and prev.map_lookup
        and char_length(prev.question)<=900 and prev.started_at>clock_timestamp()-interval '15 minutes'
        and not exists (select from private.turns recent
          where recent.draft_id=prev.draft_id and recent.owner_id=prev.owner_id
            and recent.state='DONE' and recent.provider_reply
            and (recent.started_at,recent.version)>(prev.started_at,prev.version))
        and (marker->>'expiresAt')::bigint>floor(extract(epoch from clock_timestamp())*1000)
        and (marker->>'size')::int between 3 and 120
        and (marker->>'length')::int between (marker->>'start')::int+(marker->>'size')::int and 900
        -- A fresh ID after a failed request is safe only for an identical
        -- previously authorized continuation. A new answer cannot reuse it.
        and not exists (
          select from private.turns attempt
          where attempt.owner_id=cur.owner_id and attempt.draft_id=cur.draft_id
            and attempt.version=cur.version and attempt.request_id<>cur.request_id
            and (attempt.state<>'FAILED' or not attempt.map_lookup or attempt.question<>cur.question
              or attempt.edit_focus is distinct from focus
              or attempt.chat_media_digest is distinct from cur.chat_media_digest)
        );
    end if;
    if prior_question is null then
      receipt:=receipt #- '{facts,pendingStreet}';
    else
      -- This flag survives FAILED for retry checks. A successful finish
      -- replaces it with that turn's actual map usage as before.
      update private.turns set map_lookup=true
        where owner_id=actor and request_id=(args->>'requestId')::uuid and state='STARTED';
      receipt:=jsonb_set(receipt,'{history,-1,0,text}',to_jsonb(prior_question),false);
    end if;
  end if;
  if focus is null then return receipt; end if;

  -- A failed validation rolls back acquisition. A client cannot bind an index
  -- to a different saved revision or invent entries by passing an extra key.
  if (args->>'version')::int <= 0 or jsonb_typeof(focus) <> 'object'
    or coalesce(field_name,'') not in ('title','description','service','mode','handoff','places',
      'people','time','duration','price','bio','capacity','radius')
    or (supplied_role = 'NEED' and field_name in ('bio','capacity','radius'))
    or (supplied_role = 'WORKER' and field_name in ('title','description','people','time','duration','price'))
  then perform private.fail('INVALID_INPUT'); end if;
  if focus - 'field' - 'serviceIndex' - 'placeIndex' <> '{}'::jsonb then perform private.fail('INVALID_INPUT'); end if;

  if focus ? 'serviceIndex' then
    if field_name not in ('service','mode','capacity','handoff')
      or jsonb_typeof(focus->'serviceIndex') <> 'number'
      or (focus->>'serviceIndex') !~ '^(0|[1-9][0-9]?)$' then perform private.fail('INVALID_INPUT'); end if;
    idx := (focus->>'serviceIndex')::int;
    if (supplied_role = 'NEED' and idx <> 0)
      or idx >= coalesce(jsonb_array_length(receipt#>'{facts,services}'),0) then perform private.fail('INVALID_INPUT'); end if;
  end if;
  if focus ? 'placeIndex' then
    if field_name <> 'places' or jsonb_typeof(focus->'placeIndex') <> 'number'
      or (focus->>'placeIndex') !~ '^(0|[1-9][0-9]{0,8})$' then perform private.fail('INVALID_INPUT'); end if;
    place_field := case when supplied_role = 'NEED' then 'locations' else 'areas' end;
    idx := (focus->>'placeIndex')::int;
    if (idx>=12 and (supplied_role<>'WORKER' or not (receipt->'facts'?'territoryIds')))
      or idx >= coalesce(jsonb_array_length(receipt->'facts'->place_field),0) then perform private.fail('INVALID_INPUT'); end if;
  end if;
  update private.turns set edit_focus = focus
    where owner_id = actor and request_id = (args->>'requestId')::uuid and state = 'STARTED';
  if not found then perform private.fail('STALE'); end if;
  return receipt || jsonb_build_object('focus',focus);
end
$$;

-- Retain the confirmed points while asking about an ambiguous change.
create or replace function private.update_drafts(actor uuid,op text,body jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
  d private.drafts;
  p jsonb;
  verified jsonb;
  prior jsonb;
  place private.places;
  coords jsonb := '[]';
  files uuid[] := '{}';
  item uuid;
  lat double precision;
  lon double precision;
  n integer;
begin
  d:=private.lock_draft(actor,(body->>'id')::uuid,(body->>'version')::int);
  if op='drafts.remove' then
    delete from private.turns where draft_id=d.id;
    update private.drafts set stage='DELETED',facts='{"services":[]}',missing='[]',points='[]',attachments='{}',
      updated_at=now(),version=version+1 where id=d.id;
    if d.stage<>'PUBLISHED' then
      foreach item in array d.attachments loop perform private.retire_media(item); end loop;
    end if;
  elsif d.stage='PUBLISHED' then
    perform private.fail('ALREADY_PUBLISHED');
  elsif op='drafts.points' then
    if d.facts?'partialRoute' then perform private.fail('LOCATION_REQUIRED'); end if;
    if jsonb_typeof(body->'points') is distinct from 'array' then perform private.fail('LOCATION_REQUIRED'); end if;
    n:=jsonb_array_length(body->'points');
    if n not between 1 and 12 or not exists (
      select from jsonb_array_elements(d.facts->'services') s where s->'modes'?'ON_SITE'
    ) or (d.kind='NEED' and n<>coalesce(jsonb_array_length(d.facts->'locations'),0))
      then perform private.fail('LOCATION_REQUIRED'); end if;
    for p in select * from jsonb_array_elements(body->'points') loop
      select * into place from private.places where id=p->>'placeId' and market=d.market;
      if not found then perform private.fail('LOCATION_REQUIRED'); end if;
      lat:=(p->>'latitude')::double precision;
      lon:=(p->>'longitude')::double precision;
      if lat is null or lon is null or lat not between -90 and 90 or lon not between -180 and 180
        or p->'confirmed' is distinct from 'true'::jsonb or length(p->>'note')>250
        or not extensions.st_dwithin(
          extensions.st_setsrid(extensions.st_makepoint(lon,lat),4326)::extensions.geography,
          extensions.st_setsrid(extensions.st_makepoint(place.longitude,place.latitude),4326)::extensions.geography,75000)
        then perform private.fail('INVALID_LOCATION'); end if;
      verified:='{}';
      if p->>'manualTerritoryId' is not null then
        if d.kind<>'NEED' or d.market<>'RS' or p->>'resolutionId' is not null
          or jsonb_typeof(p->'manualTerritoryId') is distinct from 'string'
          then perform private.fail('INVALID_LOCATION'); end if;
        -- An urban place and its villages share a municipality. In
        -- Belgrade the municipality itself is the map anchor.
        select jsonb_build_object('territoryId',s.id,'manualTerritoryId',s.id,
            'city',regexp_replace(m.name,' [(]područje[)]$',''),
            'area',regexp_replace(s.name,' [(][^()]+[)]$','')) into verified
        from private.territories s
        join private.territories m on m.id=s.parent_id and m.market=s.market and m.kind='MUNICIPALITY'
        join private.territories a on a.id=place.id and a.market=s.market
        where s.id=p->>'manualTerritoryId' and s.market=d.market and s.kind='PLACE'
          and s.id ~ '^rs:n:[0-9]{6}$'
          and (a.id=m.id or (a.kind='PLACE' and a.parent_id=m.id));
        if not found then perform private.fail('INVALID_LOCATION'); end if;
      elsif p->>'resolutionId' is not null then
        if d.kind<>'NEED' then perform private.fail('INVALID_LOCATION'); end if;
        -- Re-submitting a saved pin while editing an unrelated stop or note
        -- does not depend on the lifetime of the short-lived receipt.
        select oldpin into prior from jsonb_array_elements(d.points||d.point_hints) oldpin
          where oldpin->>'resolutionId'=p->>'resolutionId' and oldpin->>'placeId'=place.id
          and (oldpin->>'latitude')::float8=lat and (oldpin->>'longitude')::float8=lon limit 1;
        if found then
          verified:=prior-array['placeId','latitude','longitude','note','confirmed'];
        else
          select jsonb_build_object('resolutionId',g.id,'territoryId',g.territory_id,'city',g.city,'area',g.area)
            || case when g.private_label is not null then jsonb_build_object('privateLabel',g.private_label)
                    else '{}'::jsonb end
            into verified from private.geo_proofs g where g.id=(p->>'resolutionId')::uuid and g.owner_id=actor
            and g.place_id=place.id and g.pin_hash=private.geo_fingerprint(actor,g.id,lat,lon)
            and g.expires_at>clock_timestamp();
          if not found then perform private.fail('INVALID_LOCATION'); end if;
        end if;
      end if;
      coords:=coords||jsonb_build_array(verified||jsonb_build_object('placeId',place.id,'latitude',lat,'longitude',lon,
        'note',nullif(private.clean_line(p->>'note'),''),'confirmed',true));
    end loop;
    update private.drafts set points=coords,version=version+1,updated_at=now() where id=d.id;
    -- Once a labelled stop is confirmed, its only draft copy belongs to
    -- the versioned draft. Retries use the saved pin or its retained hint.
    delete from private.geo_proofs g where g.owner_id=actor and g.private_label is not null
      and g.id in (select (stop->>'resolutionId')::uuid from jsonb_array_elements(coords) stop);
  elsif op='drafts.photos' and d.kind='NEED' then
    if jsonb_typeof(body->'mediaIds') is distinct from 'array' or jsonb_array_length(body->'mediaIds')>6
      then perform private.fail('INVALID_MEDIA'); end if;
    for item in select value::uuid from jsonb_array_elements_text(body->'mediaIds') loop
      if item is null or item=any(files) then perform private.fail('INVALID_MEDIA'); end if;
      if not item=any(d.attachments) then
        perform private.attach_media(actor,item,'TASK_PHOTO');
      end if;
      files:=array_append(files,item);
    end loop;
    update private.drafts set attachments=files,version=version+1,updated_at=now() where id=d.id;
    foreach item in array d.attachments loop
      if not item=any(files) then perform private.retire_media(item); end if;
    end loop;
  else perform private.fail('UNKNOWN_OPERATION');
  end if;
  return jsonb_build_object('id',d.id,'version',d.version+1);
end $$;

-- A failed turn's attachments are no longer readable. Only link two
-- consecutive attempts with matching permissions, edit and ordered media.
-- Keep the 60 original receipts and do not send the digest to the client.
create or replace function private.initial_draft_view(actor uuid, draft_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,'version',d.version,
    'facts',private.active_interview_facts(d.facts),'missing',d.missing,'points',d.points,'mediaIds',d.attachments,
    'updatedAt',d.updated_at,'resultId',d.result_id,
    'turns',coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'requestId',t.request_id,
          'state',case when t.state in ('STARTED','SENT') and t.started_at<=now()-interval '90 seconds'
            then 'FAILED' else t.state end,
          'text',t.question,'reply',case when t.provider_reply then t.answer end,
          'placesChanged',t.places_changed,'at',t.started_at
        ) || case when t.repeat_of is null then '{}'::jsonb
          else jsonb_build_object('repeatOf',t.repeat_of) end
          || case when t.state='DONE' and cardinality(t.chat_media_ids)>0
          then jsonb_build_object('chatMediaIds',t.chat_media_ids) else '{}'::jsonb end
          || case when t.after_map_reply is not null and d.facts#>>'{afterMap,turnId}' is distinct from t.request_id::text
            then jsonb_build_object('afterMapReply',t.after_map_reply) else '{}'::jsonb end
          || case when t.edit_focus is null then '{}'::jsonb
          else jsonb_build_object('focus',t.edit_focus,'version',t.version) end
        order by t.started_at, t.request_id
      )
      from (
        select r.*,case when d.kind='NEED' and d.stage not in ('BLOCK','REVIEW')
            and r.state in ('DONE','FAILED') and lag(r.state) over w='FAILED'
            and r.question=lag(r.question) over w
            and r.version=lag(r.version) over w
            and r.edit_focus is not distinct from lag(r.edit_focus) over w
            and r.location_shared=lag(r.location_shared) over w
            and r.chat_media_digest is not distinct from lag(r.chat_media_digest) over w
            -- Empty captions only identify a retry with the same ordered attachments.
            and (r.chat_media_digest is not null or
                 (r.question<>'' and cardinality(r.chat_media_ids)=0 and lag(cardinality(r.chat_media_ids)) over w=0))
          then lag(r.request_id) over w end repeat_of
        from (select tr.* from private.turns tr where tr.draft_id=d.id and tr.owner_id=d.owner_id
          order by tr.started_at desc,tr.request_id desc limit 60) r
        window w as (order by r.started_at,r.request_id)
      ) t
    ),'[]'::jsonb)
  ) from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
$$;
