-- A search result may be shown only while its owner's geo proof is usable.
-- A saved pin is a separate user decision. It survives expiry and cleanup.
create function private.active_interview_facts(f jsonb) returns jsonb
language sql stable strict set search_path='' as $$
  select case when f#>'{mapRequest,suggestions}' is not null
    and coalesce((f#>>'{mapRequest,expiresAt}')::bigint,0)<=floor(extract(epoch from statement_timestamp())*1000)::bigint
    then f-'mapRequest' else f end
$$;
revoke all on function private.active_interview_facts(jsonb) from public,anon,authenticated,service_role;

create index drafts_map_expiry on private.drafts
  ((coalesce((facts#>>'{mapRequest,expiresAt}')::bigint,0)))
  where facts#>'{mapRequest,suggestions}' is not null;

-- Preserve full chat history for its owner, but never resend an address lookup as user history.
alter table private.turns add column map_lookup boolean not null default false;
update private.turns t set map_lookup=true from private.drafts d
  where d.id=t.draft_id and d.owner_id=t.owner_id and d.facts?'mapRequest'
    and d.facts#>>'{mapRequest,turnId}'=t.request_id::text;

-- A turn reserves staged files only. Joining a published job remains a
-- different, explicit transaction through drafts.photos. Keep a fingerprint
-- so that even a replay after cleanup cannot silently switch the ordered input.
alter table private.turns
  add column chat_media_ids uuid[] not null default '{}'
    check(cardinality(chat_media_ids)<=6 and array_position(chat_media_ids,null) is null),
  add column chat_media_digest bytea,
  drop constraint turns_question_check,
  add constraint turns_question_check check(char_length(question) between 1 and 8192
    or (question='' and chat_media_digest is not null));
create index turns_held_chat_files on private.turns(owner_id,started_at)
  where state in ('STARTED','SENT') and cardinality(chat_media_ids)>0;

-- A competing publication picker cannot claim a READY file between begin
-- and finish. All acquisition paths first lock the same media rows.
create function private.protect_chat_photos() returns trigger
language plpgsql set search_path='' as $$
begin
  if exists(select from private.turns t where t.owner_id=new.owner_id and t.state in ('STARTED','SENT')
    and cardinality(t.chat_media_ids)>0 and t.started_at>now()-interval '90 seconds'
    and t.chat_media_ids && new.attachments) then perform private.fail('INVALID_MEDIA'); end if;
  return new;
end $$;
create trigger protect_chat_photos before update of attachments on private.drafts
  for each row when (new.attachments is distinct from old.attachments and cardinality(new.attachments)>0)
  execute function private.protect_chat_photos();

-- Only DONE owns attachments. Failed/abandoned turns never gain the power
-- to retire a file which another successful turn may have attached later.
create function private.retire_chat_photos() returns trigger
language plpgsql set search_path='' as $$
declare item uuid;
begin
  if old.state='DONE' then
    foreach item in array old.chat_media_ids loop
      if tg_op='DELETE' or not item=any(new.chat_media_ids) then
        perform private.retire_media(item);
      end if;
    end loop;
  end if;
  return null;
end $$;
create trigger retire_chat_photos after delete or update of chat_media_ids on private.turns
  for each row when (cardinality(old.chat_media_ids)>0) execute function private.retire_chat_photos();

create function private.clear_published_chat_photos() returns trigger
language plpgsql set search_path='' as $$
begin
  update private.turns set chat_media_ids='{}' where draft_id=new.id and owner_id=new.owner_id
    and cardinality(chat_media_ids)>0;
  return null;
end $$;
create trigger clear_published_chat_photos after update of stage on private.drafts
  for each row when (new.stage='PUBLISHED' and old.stage<>'PUBLISHED')
  execute function private.clear_published_chat_photos();
revoke all on function private.protect_chat_photos(),private.retire_chat_photos(),
  private.clear_published_chat_photos() from public,anon,authenticated,service_role;

create or replace function private.geo_purge() returns void
language plpgsql set search_path = '' as $$
begin
  delete from private.geo_proofs where id in (
    select x.id from private.geo_proofs x where x.expires_at<=now()
    order by x.expires_at for update skip locked limit 250
  );
  -- No extra job or full table scan. Skip a draft in use by a concurrent turn.
  update private.drafts set facts=facts-'mapRequest' where id in (
    select d.id from private.drafts d
    where d.facts#>'{mapRequest,suggestions}' is not null
      and coalesce((d.facts#>>'{mapRequest,expiresAt}')::bigint,0)<=floor(extract(epoch from now())*1000)::bigint
    order by coalesce((d.facts#>>'{mapRequest,expiresAt}')::bigint,0)
    for update skip locked limit 100
  );
end $$;

create or replace function private.track_map_request() returns trigger
language plpgsql set search_path = '' as $$
declare
  lookup jsonb := new.facts->'mapRequest';
  hit jsonb;
  proof private.geo_proofs;
  expiry timestamptz := statement_timestamp()+interval '55 minutes';
  query_list jsonb := lookup->'queries';
begin
  if new.stage in ('PUBLISHED','DELETED') or lookup is null then
    new.facts := new.facts-'mapRequest';
  elsif lookup is distinct from old.facts->'mapRequest' then
    if new.stage not in ('ASK','READY') or jsonb_typeof(query_list) is distinct from 'array'
       or jsonb_array_length(query_list) not between 1 and 12
       or jsonb_array_length(query_list) is distinct from jsonb_array_length(new.facts->'locations')
       or exists(select from jsonb_array_elements(query_list) q where jsonb_typeof(q) not in ('string','null') or length(q#>>'{}')>200)
       or not exists(select from jsonb_array_elements(query_list) q where jsonb_typeof(q)='string') then
      perform private.fail('INVALID_DRAFT');
    end if;
    if lookup?'suggestions' then
      if jsonb_typeof(lookup->'suggestions') is distinct from 'array'
        or jsonb_array_length(lookup->'suggestions')<>jsonb_array_length(query_list)
        then perform private.fail('INVALID_DRAFT'); end if;
      for hit in select value from jsonb_array_elements(lookup->'suggestions') loop
        if hit in ('null'::jsonb,'"several"'::jsonb,'"missing"'::jsonb,'"unavailable"'::jsonb) then continue; end if;
        if jsonb_typeof(hit)<>'object' or hit-array['latitude','longitude','placeId','resolutionId','city','area','privateLabel']<>'{}'
          then perform private.fail('INVALID_DRAFT'); end if;
        select * into proof from private.geo_proofs p where p.owner_id=new.owner_id
          and p.id=(hit->>'resolutionId')::uuid and p.place_id=hit->>'placeId'
          and p.pin_hash=private.geo_fingerprint(p.owner_id,p.id,(hit->>'latitude')::float8,(hit->>'longitude')::float8)
          and p.city=hit->>'city' and p.area is not distinct from hit->>'area'
          and p.private_label is not distinct from hit->>'privateLabel'
          and p.expires_at>statement_timestamp();
        if not found then perform private.fail('INVALID_DRAFT'); end if;
        expiry:=least(expiry,proof.expires_at-interval '1 minute');
      end loop;
      new.facts:=jsonb_set(new.facts,'{mapRequest,expiresAt}',to_jsonb(floor(extract(epoch from expiry)*1000)::bigint));
    end if;
    update private.turns set places_changed=true
      where owner_id=new.owner_id and draft_id=new.id and request_id=(lookup->>'turnId')::uuid
        and version=old.version and state='DONE' and provider_reply;
    if not found then perform private.fail('INVALID_DRAFT'); end if;
    new.points := '[]';
    select coalesce(jsonb_agg(case when q='null'::jsonb and
      old.facts->'locations'->(n::int-1)=new.facts->'locations'->(n::int-1) then
      coalesce(old.points->(n::int-1),old.point_hints->(n::int-1)) else null end order by n),'[]')
      into new.point_hints from jsonb_array_elements(query_list) with ordinality as e(q,n);
  elsif new.points<>'[]'::jsonb then
    -- The confirmed pin and its verified name supersede the private search.
    new.facts := new.facts-'mapRequest';
  end if;
  return new;
end $$;
revoke all on function private.track_map_request() from public,anon,authenticated;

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
        ) || case when t.state='DONE' and cardinality(t.chat_media_ids)>0
          then jsonb_build_object('chatMediaIds',t.chat_media_ids) else '{}'::jsonb end
          || case when t.edit_focus is null then '{}'::jsonb
          else jsonb_build_object('focus',t.edit_focus,'version',t.version) end
        order by t.started_at, t.request_id
      )
      from (select tr.* from private.turns tr where tr.draft_id=d.id and tr.owner_id=d.owner_id
        order by tr.started_at desc,tr.request_id desc limit 60) t
    ),'[]'::jsonb)
  ) from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
$$;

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

-- No direct calls around gateway.focused_interview_step.
revoke all on function gateway.interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;

create or replace function private.own_records(actor uuid) returns table(kind text,data jsonb)
language sql stable set search_path = '' as $$
  select r.kind,case when r.kind='DRAFT' and r.data?'facts' then jsonb_set(r.data,'{facts}',private.active_interview_facts(r.data->'facts')) else r.data end from private.records_before_territories($1) r where r.kind<>'TASK_POINT'
  union all
  select 'TASK_POINT',jsonb_build_object('taskId',p.job_id,'position',p.position,'placeId',p.place_id,
    'point',private.geo_json(p.exact_point),'note',p.note,'city',p.locality,'area',p.area,'territoryId',p.territory_id)
    || case when p.private_label is not null then jsonb_build_object('privateLabel',p.private_label)
            else '{}'::jsonb end
    from private.job_points p join private.jobs j on j.id=p.job_id where j.owner_id=$1
  union all
  select 'WORK_TERRITORY',jsonb_build_object('position',w.position,'id',t.id,'market',t.market,
    'kind',t.kind,'name',t.name)
    from private.work_territories w join private.territories t on t.id=w.territory_id where w.user_id=$1
$$;
