-- Keep the two latest profile replies intact for selecting a proposed bio.
-- The private map history boundary also covers unresolved route segments.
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
    -- Bounded context for follow-up and corrections. Exact confirmed map
    -- points, attachment paths, email and account identity never enter it.
    select coalesce(jsonb_agg(jsonb_build_array(
      jsonb_build_object('role','user','text',case when q.map_lookup then '' else left(q.question,900) end),
      -- The focused gate still verifies the original answer for a pending
      -- street. The model adapter omits this entire pair from its context.
      jsonb_build_object('role','assistant','text',left(q.answer,
        case when d.kind='WORKER' and q.recency<=2 then 4000 else 420 end)) ||
        case when q.map_lookup then '{"privateMap":true}'::jsonb else '{}'::jsonb end
    ) order by q.started_at,q.version),'[]') into history
    from (select recent.*,row_number() over(order by started_at desc,version desc) recency
      from (select * from private.turns where draft_id=draft_key and owner_id=actor and state='DONE' and provider_reply
      order by started_at desc,version desc limit 12) recent) q;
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
    provider_reply=true,map_lookup=payload?'partialRoute' or coalesce(payload#>>'{mapRequest,turnId}'=rid::text,false),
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

revoke all on function gateway.interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;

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
