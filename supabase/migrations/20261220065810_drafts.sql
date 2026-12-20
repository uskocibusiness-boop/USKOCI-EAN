-- A draft is never public. Only the interview worker may write extracted
-- facts. The client may confirm locations and attachments at a known version.
create table private.drafts (
  id uuid primary key,
  owner_id uuid not null references private.accounts,
  kind text not null check (kind in ('NEED','WORKER')),
  market text not null references private.markets,
  stage text not null default 'EMPTY' check (stage in ('EMPTY','ASK','READY','REVIEW','BLOCK','PUBLISHED','DELETED')),
  facts jsonb not null default '{"services":[]}' check (jsonb_typeof(facts)='object'),
  missing jsonb not null default '[]',
  version integer not null default 0,
  points jsonb not null default '[]' check (jsonb_typeof(points)='array'),
  attachments uuid[] not null default '{}',
  result_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index drafts_by_owner on private.drafts(owner_id,updated_at desc) where stage<>'DELETED';
create index drafts_market on private.drafts(market);

create table private.turns (
  owner_id uuid not null references private.accounts,
  request_id uuid not null,
  draft_id uuid not null references private.drafts,
  version integer not null,
  state text not null default 'STARTED' check (state in ('STARTED','SENT','DONE','FAILED')),
  question text not null check (char_length(question) between 1 and 8192),
  answer text,
  method text check (method in ('LOCAL','GEMINI')),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  primary key (owner_id,request_id)
);
create index turns_by_draft on private.turns(draft_id,started_at desc);
create unique index one_active_turn on private.turns(draft_id) where state in ('STARTED','SENT');

-- No API key or prompt here. A disabled budget means local extraction only.
-- Unknown provider outcomes keep their full reservation.
create table private.model_limits (
  singleton boolean primary key default true check(singleton),
  enabled boolean not null default false,
  model text not null default '',
  day_tokens bigint not null default 0 check(day_tokens>=0),
  user_day_tokens bigint not null default 0 check(user_day_tokens>=0),
  max_turn_tokens integer not null default 0 check(max_turn_tokens>=0),
  check(not enabled or (model<>'' and max_turn_tokens>0 and user_day_tokens>=max_turn_tokens and day_tokens>=user_day_tokens))
);
insert into private.model_limits default values;
create table private.model_usage (
  user_id uuid not null,
  request_id uuid not null,
  model text not null,
  started_at timestamptz not null default now(),
  reserved integer not null check (reserved>0),
  charged integer not null check(charged>=0),
  metering jsonb,
  primary key (user_id,request_id)
);
create index usage_by_day on private.model_usage(started_at);
create index usage_by_account on private.model_usage(user_id,started_at);
alter table private.drafts enable row level security;
alter table private.turns enable row level security;
alter table private.model_limits enable row level security;
alter table private.model_usage enable row level security;

create function private.draft_view(actor uuid, draft_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,'version',d.version,
    'facts',d.facts,'missing',d.missing,'points',d.points,'mediaIds',d.attachments,
    'updatedAt',d.updated_at,'resultId',d.result_id,
    'turns',coalesce((select jsonb_agg(jsonb_build_object('requestId',t.request_id,
      'state',case when t.state in ('STARTED','SENT') and t.started_at<=now()-interval '90 seconds' then 'FAILED' else t.state end,
      'text',t.question,'reply',t.answer,'at',t.started_at) order by t.started_at)
      from (select tr.* from private.turns tr where tr.draft_id=d.id order by tr.started_at desc limit 60) t),'[]'::jsonb)
  ) from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
$$;

create function private.read_drafts(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare v jsonb;
begin
  if op='drafts.get' then
    v:=private.draft_view(actor,(body->>'id')::uuid);
    if v is null then perform private.fail('UNAVAILABLE'); end if;
    return v;
  elsif op='drafts.list' then
    return coalesce((
      select jsonb_agg(jsonb_build_object('id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,
        'title',coalesce(d.facts->>'title',d.facts#>>'{services,0,label}',
          (select left(t.question,100) from private.turns t where t.draft_id=d.id order by started_at limit 1)),
        'version',d.version,'updatedAt',d.updated_at,'resultId',d.result_id) order by d.updated_at desc)
      from (select * from private.drafts where owner_id=actor and stage<>'DELETED'
        and (body->>'role' is null or kind=body->>'role')
        and (not coalesce((body->>'open')::boolean,false) or stage<>'PUBLISHED')
        and (body->>'before' is null or updated_at<(body->>'before')::timestamptz)
        order by updated_at desc limit 50) d
    ),'[]'::jsonb);
  elsif op='drafts.turn' then
    select jsonb_build_object('id',t.draft_id,'state',case when t.state in ('STARTED','SENT')
      and t.started_at<=now()-interval '90 seconds' then 'FAILED' else t.state end)
      into v from private.turns t where t.owner_id=actor and t.request_id=(body->>'requestId')::uuid;
    return coalesce(v,'{"state":"UNKNOWN"}'::jsonb);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create function private.lock_draft(actor uuid, draft_id uuid, expected integer)
returns private.drafts language plpgsql set search_path = '' as $$
declare d private.drafts;
begin
  select * into d from private.drafts where id=$2 and owner_id=actor and stage<>'DELETED' for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  if expected is distinct from d.version then perform private.fail('STALE'); end if;
  if exists(select from private.turns t where t.draft_id=d.id and t.state in ('STARTED','SENT')
    and t.started_at>now()-interval '90 seconds') then perform private.fail('TURN_IN_PROGRESS'); end if;
  update private.turns t set state='FAILED',finished_at=now()
    where t.draft_id=d.id and state in ('STARTED','SENT');
  return d;
end $$;

create function private.write_drafts(actor uuid, op text, body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  d private.drafts;
  p jsonb;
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
      coords:=coords||jsonb_build_object('placeId',place.id,'latitude',lat,'longitude',lon,
        'note',nullif(private.clean_line(p->>'note'),''),'confirmed',true);
    end loop;
    update private.drafts set points=coords,version=version+1,updated_at=now() where id=d.id;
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

-- Called exclusively from the verified Edge worker. Bind the provider's current
-- session to the account again at the start, the point of spend and the save.
create function gateway.interview_step(actor uuid, session_key uuid, step text, args jsonb)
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
  perform private.check_account(actor);
  select * into a from private.accounts where id=actor;
  if step='begin' then
    requested:=btrim(args->>'text');
    request_version:=(args->>'version')::int;
    if char_length(requested) not between 1 and 8192 or requested is null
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
    from (select * from private.turns where draft_id=draft_key and state='DONE'
      order by started_at desc limit 5) q;
    insert into private.turns(owner_id,request_id,draft_id,version,question)
      values(actor,rid,draft_key,d.version,requested);
    select case when c.version=coalesce((args->>'catalogVersion')::bigint,-1) then null else c.snapshot end
      into snapshot from private.catalog_state c where c.singleton;
    return jsonb_build_object('id',draft_key,'state','ACQUIRED','market',m.id,'language',a.language,
      'timeZone',m.zone,'currency',m.currency,'now',now(),'role',d.kind,'facts',d.facts,
      'text',requested,'catalog',snapshot,'history',history);
  end if;

  select * into d from private.drafts where id=draft_key and owner_id=actor and stage not in ('PUBLISHED','DELETED') for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  select * into started from private.turns where owner_id=actor and request_id=rid and draft_id=draft_key for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  if started.state='DONE' then return jsonb_build_object('id',d.id,'state','DONE','draft',private.draft_view(actor,d.id)); end if;
  if started.version<>d.version or started.state='FAILED' or started.started_at<=now()-interval '90 seconds'
    then perform private.fail('STALE'); end if;

  if step='reserve' then
    if started.state<>'STARTED' then perform private.fail('REQUEST_REUSED'); end if;
    select * into limits from private.model_limits where singleton for update;
    tokens:=(args->>'reserve')::integer;
    if not limits.enabled or limits.model is distinct from args->>'model' or tokens is null
      or tokens not between 1 and limits.max_turn_tokens then return '{"allowed":false}'::jsonb; end if;
    day_start:=date_trunc('day',now(),'UTC');
    if (select coalesce(sum(charged),0) from private.model_usage where started_at>=day_start)+tokens>limits.day_tokens
      or (select coalesce(sum(charged),0) from private.model_usage where started_at>=day_start and user_id=actor)
        +tokens>limits.user_day_tokens then return '{"allowed":false}'::jsonb; end if;
    insert into private.model_usage(user_id,request_id,model,reserved,charged)
      values(actor,rid,limits.model,tokens,tokens);
    update private.turns set state='SENT' where owner_id=actor and request_id=rid;
    return '{"allowed":true}'::jsonb;
  elsif step='fail' then
    update private.turns set state='FAILED',finished_at=now() where owner_id=actor and request_id=rid;
    return '{"state":"FAILED"}'::jsonb;
  elsif step='finish' then
    result:=args->'result';
    payload:=result->'facts';
    if jsonb_typeof(payload) is distinct from 'object' or jsonb_typeof(payload->'services') is distinct from 'array'
      or jsonb_typeof(result->'missing') is distinct from 'array'
      or coalesce(result->>'status','') not in ('ASK','READY','BLOCK','REVIEW')
      or coalesce(length(result->>'reply'),0) not between 1 and 4000
      then perform private.fail('INVALID_DRAFT'); end if;
    if started.state='SENT' and result->'usage' is not null then
      tokens:=(result#>>'{usage,totalTokenCount}')::integer;
      if tokens>0 then
        update private.model_usage set charged=tokens,metering=result->'usage' where user_id=actor and request_id=rid;
      end if;
    end if;
    update private.turns set state='DONE',finished_at=now(),answer=result->>'reply',
      method=case when started.state='SENT' then 'GEMINI' else 'LOCAL' end
      where owner_id=actor and request_id=rid;
    update private.drafts set stage=result->>'status',missing=result->'missing',facts=payload,version=version+1,
      points=case when facts->'locations' is distinct from payload->'locations'
          or facts->'areas' is distinct from payload->'areas'
          or facts#>'{services,0,modes}' is distinct from payload#>'{services,0,modes}'
        then '[]'::jsonb else points end,updated_at=now()
      where id=draft_key;
    return jsonb_build_object('id',d.id,'state','DONE','draft',private.draft_view(actor,d.id));
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;
grant execute on function gateway.interview_step(uuid,uuid,text,jsonb) to service_role;
create function public.uskoci_interview_step(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language sql security invoker set search_path = '' as $$
  select gateway.interview_step(actor,session_key,step,args)
$$;
grant execute on function public.uskoci_interview_step(uuid,uuid,text,jsonb) to service_role;

create or replace function private.read_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.read_account(actor,op,body);
    when 'media' then return private.read_media(actor,op,body);
    when 'drafts' then return private.read_drafts(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

create or replace function private.write_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.write_account(actor,op,body);
    when 'media' then return private.write_media(actor,op,body);
    when 'drafts' then return private.write_drafts(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

notify pgrst,'reload schema';
