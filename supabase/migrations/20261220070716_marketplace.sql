-- One account may publish and help at the same time. These are work
-- preferences, not a second identity. An accepted job captures its own terms.
create table private.work_profiles (
  user_id uuid primary key references private.accounts,
  active boolean not null,
  bio text check (char_length(bio)<=1500),
  radius_km integer check (radius_km between 1 and 500),
  excluded uuid[] not null default '{}',
  version integer not null default 1,
  updated_at timestamptz not null default now()
);
create table private.offers (
  user_id uuid not null references private.work_profiles,
  service_id uuid not null references private.services,
  mode private.work_mode not null,
  capacity private.capacity not null,
  handoff jsonb,
  primary key (user_id,service_id,mode)
);
create index offers_for_match on private.offers(service_id,mode,user_id);
create table private.work_areas (
  user_id uuid not null references private.work_profiles,
  position smallint not null check (position between 1 and 12),
  place_id text not null references private.places,
  center extensions.geography(point,4326) not null,
  primary key (user_id,position)
);
create index area_location on private.work_areas using gist(center);
create index area_place on private.work_areas(place_id);

-- Cross-border coverage is directional. A new market opens no other market.
create table private.market_routes (
  worker_market text not null references private.markets,
  job_market text not null references private.markets,
  mode private.work_mode not null,
  capacity private.capacity not null,
  service_id uuid not null references private.services,
  primary key (worker_market,job_market,mode,capacity,service_id),
  check (worker_market<>job_market)
);
create index market_routes_jobs on private.market_routes(job_market,mode);
create index market_routes_service on private.market_routes(service_id);

create table private.jobs (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references private.accounts,
  draft_id uuid not null unique references private.drafts,
  version integer not null default 1,
  state text not null default 'OPEN' check (state in ('OPEN','FILLED','CLOSED','CANCELLED','FINISHED')),
  market text not null references private.markets,
  service_id uuid not null references private.services,
  mode private.work_mode not null,
  handoff jsonb,
  title text not null check (char_length(title) between 2 and 160),
  description text not null check (char_length(description) between 2 and 4000),
  people smallint not null check (people between 1 and 50),
  free_slots integer[] not null,
  currency text not null,
  price_mode text not null check (price_mode in ('MY_PRICE','OFFERS')),
  price_minor private.amount,
  basis text check (basis in ('TOTAL','PER_PERSON','HOURLY')),
  zone text not null,
  time_kind text not null check (time_kind in ('FLEXIBLE','FIXED_WINDOW')),
  starts_at timestamptz,
  ends_at timestamptz,
  duration_minutes integer check (duration_minutes>0),
  closes_at timestamptz not null,
  public_point extensions.geography(point,4326),
  media_ids uuid[] not null default '{}',
  published_at timestamptz not null default now(),
  changed_at timestamptz not null default now(),
  check ((price_mode='OFFERS' and price_minor is null and basis is null)
    or (price_mode='MY_PRICE' and price_minor is not null and basis is not null and (basis<>'TOTAL' or price_minor>=people))),
  check ((mode='ON_SITE')=(public_point is not null)),
  check (time_kind='FLEXIBLE' or (starts_at is not null and ends_at is not null)),
  check (starts_at is null or ends_at is null or ends_at>starts_at),
  check (cardinality(free_slots)<=people and (state<>'OPEN' or cardinality(free_slots)>0))
);
create index jobs_feed on private.jobs(market,published_at desc,id) where state='OPEN';
create index jobs_service on private.jobs(service_id,mode,closes_at) where state='OPEN';
create index jobs_map on private.jobs using gist(public_point) where state='OPEN';
create index jobs_owner on private.jobs(owner_id,published_at desc);
create table private.job_points (
  job_id uuid not null references private.jobs,
  position smallint not null check (position between 1 and 12),
  place_id text not null references private.places,
  exact_point extensions.geography(point,4326) not null,
  note text check (length(note)<=250),
  primary key (job_id,position)
);
create index job_points_place on private.job_points(place_id,job_id);
create index job_points_geo on private.job_points using gist(exact_point);
create table private.applications (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references private.jobs,
  worker_id uuid not null references private.accounts,
  version integer not null default 1,
  capacity private.capacity not null,
  covers smallint not null check(covers between 1 and 50),
  -- Agreed sum for these places, or hourly rate per person. Original
  -- price and total number of positions remain on the immutable job.
  amount bigint not null check(amount between 1 and 4999999999950),
  basis text not null check(basis in ('TOTAL','HOURLY')),
  note text check (length(note)<=1000),
  state text not null default 'PENDING' check(state in ('PENDING','SELECTED','DECLINED','WITHDRAWN','EXPIRED')),
  applied_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(job_id,worker_id)
);
create index applications_worker on private.applications(worker_id,updated_at desc);
create index applications_job on private.applications(job_id,state,applied_at desc);

create table private.agreements (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null unique references private.applications,
  job_id uuid not null references private.jobs,
  owner_id uuid not null references private.accounts,
  worker_id uuid not null references private.accounts,
  assigned_slots integer[] not null check(cardinality(assigned_slots) between 1 and 50),
  version integer not null default 1,
  state text not null default 'ACTIVE'
    check(state in ('ACTIVE','AWAITING','PROBLEM','CANCEL_PENDING','CANCELLED','DONE')),
  starts_at timestamptz,
  ends_at timestamptz,
  agreed_at timestamptz not null default now(),
  submitted_at timestamptz,
  due_at timestamptz,
  problem_at timestamptz,
  done_at timestamptz,
  auto_done boolean not null default false,
  cancel_by uuid,
  cancel_at timestamptz,
  cancel_until timestamptz,
  prior_state text check (prior_state in ('ACTIVE','PROBLEM','AWAITING')),
  updated_at timestamptz not null default now(),
  check(owner_id<>worker_id),
  check(problem_at is null or (due_at is null and not auto_done)),
  check((state='DONE')=(done_at is not null)),
  check((state='CANCEL_PENDING')=(cancel_until is not null)),
  check(cancel_by is null or cancel_by in (owner_id,worker_id)),
  unique (job_id,worker_id)
);
create index agreements_worker on private.agreements(worker_id,state,updated_at desc);
create index agreements_owner on private.agreements(owner_id,state,updated_at desc);
create index agreements_deadlines on private.agreements(due_at) where state='AWAITING' and due_at is not null;
create index cancellation_deadlines on private.agreements(cancel_until) where state='CANCEL_PENDING';

create table private.agreement_events (
  id bigint generated always as identity primary key,
  agreement_id uuid not null references private.agreements,
  kind text not null,
  actor uuid references private.accounts,
  detail text check(char_length(detail)<=1500),
  created_at timestamptz not null default now()
);
create index events_agreement on private.agreement_events(agreement_id,created_at);
create index events_by_actor on private.agreement_events(actor);

create table private.reviews (
  agreement_id uuid not null references private.agreements,
  author_id uuid not null references private.accounts,
  recipient_id uuid not null references private.accounts,
  score smallint not null check(score between 1 and 5),
  comment text check (length(comment)<=800),
  hidden boolean not null default false,
  created_at timestamptz not null default now(),
  primary key(agreement_id,author_id),
  check (author_id<>recipient_id)
);
create index reviews_recipient on private.reviews(recipient_id,created_at desc);
create index reviews_written on private.reviews(author_id,created_at desc);

-- Eligibility to find a job now and eligibility for a notification at
-- publication are intentionally different. Never notify a retroactive match.
create table private.publication_matches (
  job_id uuid not null references private.jobs,
  user_id uuid not null references private.work_profiles,
  profile_version integer not null,
  created_at timestamptz not null default now(),
  primary key (job_id,user_id)
);
create index matches_recipient on private.publication_matches(user_id,created_at desc);
alter table private.work_profiles enable row level security;
alter table private.offers enable row level security;
alter table private.work_areas enable row level security;
alter table private.market_routes enable row level security;
alter table private.jobs enable row level security;
alter table private.job_points enable row level security;
alter table private.applications enable row level security;
alter table private.agreements enable row level security;
alter table private.agreement_events enable row level security;
alter table private.reviews enable row level security;
alter table private.publication_matches enable row level security;

create function private.geo(lat double precision,lon double precision)
returns extensions.geography language sql immutable strict set search_path = '' as $$
  select extensions.st_setsrid(extensions.st_makepoint(lon,lat),4326)::extensions.geography
$$;
create function private.geo_json(pt extensions.geography)
returns jsonb language sql immutable strict set search_path = '' as $$
  select jsonb_build_object('latitude',extensions.st_y(pt::extensions.geometry),
    'longitude',extensions.st_x(pt::extensions.geometry))
$$;
-- Never publish a household pin. Public filtering and the public map use
-- this same approximate grid point. Rounding does not depend on the viewer.
create function private.approximate(pt extensions.geography)
returns extensions.geography language sql immutable strict set search_path = '' as $$
  select extensions.st_transform(extensions.st_snaptogrid(
    extensions.st_transform(pt::extensions.geometry,3857),1100.0),4326)::extensions.geography
$$;
create function private.is_open(j private.jobs) returns boolean
language sql stable set search_path = '' as $$
  select j.state='OPEN' and j.closes_at>now() and cardinality(j.free_slots)>0
$$;
create function private.route_allowed(worker_market text,j private.jobs,c private.capacity) returns boolean
language sql stable set search_path = '' as $$
  select exists (
    select from private.markets w join private.markets m on m.id=j.market
    where w.id=$1 and w.state<>'CLOSED' and m.state<>'CLOSED'
      and (c='PRIVATE' or (c='BUSINESS' and w.business_enabled and m.business_enabled))
      and (w.id=m.id or exists(select from private.market_routes r
        where r.worker_market=w.id and r.job_market=m.id and r.mode=j.mode and r.capacity=c and r.service_id=j.service_id))
  )
$$;
create function private.visible_job(actor uuid,j private.jobs) returns boolean
language sql stable set search_path = '' as $$
  select j.owner_id=actor or (
    not private.is_blocked(actor,j.owner_id) and (
      exists(select from private.applications a where a.worker_id=actor and a.job_id=j.id)
      or (private.is_open(j) and private.allowed(j.owner_id) and exists(
        select from private.accounts a where a.id=actor and
          (private.route_allowed(a.market,j,'PRIVATE') or private.route_allowed(a.market,j,'BUSINESS'))
      ))
    )
  )
$$;

create function private.review_public(r private.reviews) returns boolean
language sql stable set search_path = '' as $$
  select not r.hidden and exists(
    select from private.agreements g where g.id=r.agreement_id and g.state='DONE' and (
      g.done_at+interval '336 hours'<=now() or exists(
        select from private.reviews other where other.agreement_id=r.agreement_id and other.author_id=r.recipient_id)))
$$;
create function private.person(person_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object('id',a.id,
    'name',case when a.status='ACTIVE' then a.display_name else null end,
    'avatarId',case when a.status='ACTIVE' then a.avatar_id else null end,
    'rating',r.average,'reviews',r.n)
    from private.accounts a cross join lateral (
      select count(*) n,round(avg(v.score),2) average from private.reviews v
        where v.recipient_id=a.id and private.review_public(v)
    ) r where a.id=person_id
$$;

create function private.job_locations(jid uuid,allow_exact boolean default false) returns jsonb
language sql stable set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('placeId',p.place_id,'name',c.name)
    || case when allow_exact then private.geo_json(p.exact_point)||jsonb_build_object('note',p.note)
       else private.geo_json(private.approximate(p.exact_point)) end order by p.position),'[]'::jsonb)
  from private.job_points p join private.places c on c.id=p.place_id where p.job_id=jid
$$;

create function private.handoff_matches(job jsonb, offer jsonb, market text)
returns boolean language sql immutable set search_path = '' as $$
  select case when coalesce(job->'required','false')<>'true'::jsonb then true
    when (offer->'required') is distinct from 'true'::jsonb then false
    else coalesce((
      (job->'shippingCountries'?market and offer->'shippingCountries'?market)
      or (job#>>'{localExchange,countryCode}'=offer#>>'{localExchange,countryCode}'
        and private.service_key(job#>>'{localExchange,city}')=private.service_key(offer#>>'{localExchange,city}'))
    ),false) end
$$;
create function private.fits_job(actor uuid,j private.jobs) returns boolean
language sql stable set search_path = '' as $$
  select j.owner_id<>actor and private.is_open(j) and not private.is_blocked(actor,j.owner_id)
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

-- Business text is checked before it is public, not just when it is typed.
create function private.assert_public(value text, purpose text) returns void
language plpgsql stable set search_path = '' as $$
declare reason text;
begin
  if value is null or btrim(value)='' then return; end if;
  reason:=private.public_text_reason(value,purpose);
  if reason is not null then perform private.fail('PUBLIC_'||reason); end if;
end $$;

create function private.work_view(actor uuid, target_user uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
declare w private.work_profiles; mine boolean := actor=target_user;
begin
  if not mine and (not private.allowed(target_user) or private.is_blocked(actor,target_user)) then
    perform private.fail('UNAVAILABLE');
  end if;
  select * into w from private.work_profiles where user_id=target_user;
  if not found or (not mine and not w.active) then return null; end if;
  return jsonb_build_object(
    'userId',w.user_id,'active',w.active,'bio',w.bio,'radiusKm',w.radius_km,'version',w.version,
    'excludedServiceIds',w.excluded,
    'services',coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        'id',q.service_id,'label',s.label,'modes',q.modes,'capacity',q.capacity,'handoff',q.handoff))
        order by s.label)
      from (select service_id,capacity,handoff,array_agg(mode order by mode) modes
        from private.offers where user_id=w.user_id group by service_id,capacity,handoff) q
        join private.services s on s.id=q.service_id),'[]'::jsonb),
    'areas',coalesce((select jsonb_agg(jsonb_build_object('placeId',z.place_id,'name',p.name)
        ||case when mine then private.geo_json(z.center) else '{}'::jsonb end order by z.position)
      from private.work_areas z join private.places p on p.id=z.place_id where z.user_id=w.user_id),'[]'::jsonb)
  );
end $$;

create function private.read_work(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare target_user uuid:=coalesce((body->>'userId')::uuid,actor);
begin
  if op='work.profile' then return private.work_view(actor,target_user); end if;
  if op='work.person' then
    if actor<>target_user and (not private.allowed(target_user) or private.is_blocked(actor,target_user)) then
      perform private.fail('UNAVAILABLE');
    end if;
    return jsonb_build_object('person',private.person(target_user),'work',private.work_view(actor,target_user),
      'ratings',coalesce((select jsonb_agg(jsonb_build_object('id',r.agreement_id,'score',r.score,
        'comment',r.comment,'author',private.person(r.author_id),'date',r.created_at,
        'asWorker',g.worker_id=target_user) order by r.created_at desc)
        from (select * from private.reviews v where v.recipient_id=target_user and private.review_public(v)
          and not private.is_blocked(actor,v.author_id)
          and (body->>'before' is null or v.created_at<(body->>'before')::timestamptz) order by v.created_at desc limit 25) r
          join private.agreements g on g.id=r.agreement_id),'[]'::jsonb));
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create function private.write_work(actor uuid, op text, body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  d private.drafts;
  a private.accounts;
  f jsonb;
  svc jsonb;
  svc_id uuid;
  xmode text;
  capacity_value text;
  onsite boolean;
  excluded_ids uuid[];
  current_version integer;
  previous_ver integer;
begin
  select * into a from private.accounts where id=actor for update;
  select version into previous_ver from private.work_profiles where user_id=actor for update;
  if op='work.pause' or op='work.resume' then
    if previous_ver is null or previous_ver is distinct from (body->>'version')::integer then
      perform private.fail('STALE');
    end if;
    update private.work_profiles set active=(op='work.resume'),version=version+1,updated_at=now()
      where user_id=actor returning version into current_version;
  elsif op='work.edit' then
    if previous_ver is null or previous_ver is distinct from (body->>'version')::integer then
      perform private.fail('STALE');
    end if;
    -- Fork an editable draft. A paused or live profile keeps its state until
    -- the explicit acceptance of this draft.
    f:=private.work_view(actor,actor);
    insert into private.drafts(id,owner_id,kind,market,stage,facts,version,points)
      values(gen_random_uuid(),actor,'WORKER',a.market,'READY',
        (f-'areas'-'active'-'userId'-'version')||jsonb_build_object('areas',
          coalesce((select jsonb_agg(q->>'name') from jsonb_array_elements(f->'areas') q),'[]'::jsonb)),
        1,coalesce((select jsonb_agg(q||'{"confirmed":true}'::jsonb) from jsonb_array_elements(f->'areas') q),'[]'))
      returning * into d;
    return jsonb_build_object('id',d.id,'version',d.version);
  elsif op='work.accept' then
    d:=private.lock_draft(actor,(body->>'draftId')::uuid,(body->>'version')::int);
    if d.kind<>'WORKER' or d.stage<>'READY' or d.market<>a.market then perform private.fail('NOT_READY'); end if;
    if coalesce(previous_ver,0) is distinct from (body->>'profileVersion')::integer then perform private.fail('STALE'); end if;
    f:=d.facts;
    if jsonb_array_length(f->'services') not between 1 and 100 then perform private.fail('SERVICE_REQUIRED'); end if;
    select exists(select from jsonb_array_elements(f->'services') s where s->'modes'?'ON_SITE') into onsite;
    if onsite and (jsonb_array_length(d.points)=0 or coalesce((f->>'radiusKm')::int,0) not between 1 and 500)
      then perform private.fail('LOCATION_REQUIRED'); end if;
    select coalesce(array_agg(distinct value::uuid),'{}') into excluded_ids
      from jsonb_array_elements_text(f->'excludedServiceIds');
    if cardinality(excluded_ids)<>(select count(*) from private.services where id=any(excluded_ids) and kind='SERVICE')
      then perform private.fail('INVALID_EXCLUSION'); end if;
    perform private.assert_public(f->>'bio','BIO');
    insert into private.work_profiles(user_id,active,bio,radius_km,excluded)
      values(actor,true,nullif(f->>'bio',''),case when onsite then (f->>'radiusKm')::int end,excluded_ids)
    on conflict(user_id) do update set active=true,bio=excluded.bio,radius_km=excluded.radius_km,
      excluded=excluded.excluded,updated_at=now(),version=private.work_profiles.version+1
    returning version into current_version;
    delete from private.offers where user_id=actor;
    delete from private.work_areas where user_id=actor;
    if onsite then
      insert into private.work_areas(user_id,position,place_id,center)
        select actor,n,p->>'placeId',private.geo((p->>'latitude')::float8,(p->>'longitude')::float8)
        from jsonb_array_elements(d.points) with ordinality q(p,n);
    end if;
    for svc in select value from jsonb_array_elements(f->'services') loop
      capacity_value:=svc->>'capacity';
      if coalesce(capacity_value,'') not in ('BUSINESS','PRIVATE') then perform private.fail('CAPACITY_REQUIRED'); end if;
      if capacity_value='BUSINESS' and not exists(
        select from private.markets where id=a.market and business_enabled
      ) then perform private.fail('BUSINESS_UNAVAILABLE'); end if;
      svc_id:=private.resolve_service(svc);
      if svc_id=any(excluded_ids) then perform private.fail('INVALID_EXCLUSION'); end if;
      for xmode in select jsonb_array_elements_text(svc->'modes') loop
        if exists(select from private.offers o where o.user_id=actor and o.service_id=svc_id and o.mode=xmode)
          then perform private.fail('DUPLICATE_SERVICE'); end if;
        insert into private.offers(user_id,service_id,mode,capacity,handoff)
          values(actor,svc_id,xmode,capacity_value,svc->'handoff');
      end loop;
    end loop;
    update private.drafts set stage='PUBLISHED',result_id=actor,updated_at=now(),version=version+1 where id=d.id;
  else perform private.fail('UNKNOWN_OPERATION');
  end if;
  perform private.signal(actor,'work');
  return jsonb_build_object('id',actor,'version',current_version);
end $$;

create function private.publish_job(actor uuid,body jsonb) returns uuid
language plpgsql set search_path = '' as $$
declare
  d private.drafts;
  m private.markets;
  j private.jobs;
  f jsonb;
  svc jsonb;
  sid uuid;
  price_mode text;
  job_mode text;
  qty integer;
  from_at timestamptz;
  to_at timestamptz;
  cutoff timestamptz;
  time_kind text;
  anchor extensions.geography;
  basis text;
begin
  perform private.throttle(actor,'publish',25,86400);
  d:=private.lock_draft(actor,(body->>'draftId')::uuid,(body->>'version')::int);
  if d.kind<>'NEED' or d.stage<>'READY' then perform private.fail('NOT_READY'); end if;
  select * into m from private.markets where id=d.market and state<>'CLOSED' for share;
  if not found then perform private.fail('MARKET_CLOSED'); end if;
  f:=d.facts;
  if jsonb_array_length(f->'services')<>1 or jsonb_array_length(f#>'{services,0,modes}') is distinct from 1 then
    perform private.fail('SERVICE_REQUIRED');
  end if;
  svc:=f#>'{services,0}';
  job_mode:=svc#>>'{modes,0}';
  qty:=(f->>'people')::int;
  price_mode:=f->>'priceMode';
  time_kind:=f#>>'{schedule,kind}';
  from_at:=(f#>>'{schedule,startsAt}')::timestamptz;
  to_at:=(f#>>'{schedule,endsAt}')::timestamptz;
  if qty is null or qty not between 1 and 50 or coalesce(price_mode,'') not in ('MY_PRICE','OFFERS')
    or coalesce(time_kind,'') not in ('FLEXIBLE','FIXED_WINDOW') then perform private.fail('NOT_READY'); end if;
  if (time_kind='FIXED_WINDOW' and (from_at is null or from_at<=now() or to_at is null))
    or (to_at is not null and (to_at<=now() or (from_at is not null and to_at<=from_at))) then
    perform private.fail('TIME_EXPIRED');
  end if;
  -- The start of a fixed window stops applications. Flexible work is open
  -- through its requested deadline. An unbounded listing must be renewed.
  cutoff:=case when time_kind='FIXED_WINDOW' then from_at
    else coalesce(to_at,greatest(now(),from_at)+interval '30 days') end;
  if price_mode='MY_PRICE' then
    basis:=f->>'priceBasis';
    if f#>>'{price,currency}' is distinct from m.currency or coalesce(basis,'') not in ('TOTAL','PER_PERSON','HOURLY')
      or coalesce((f#>>'{price,minor}')::bigint,0) not between (case when basis='TOTAL' then qty else 1 end) and 99999999999
      then perform private.fail('INVALID_PRICE'); end if;
  end if;
  if job_mode='ON_SITE' then
    if coalesce(jsonb_array_length(f->'locations'),0)=0 or jsonb_array_length(d.points)<>jsonb_array_length(f->'locations')
      then perform private.fail('LOCATION_REQUIRED'); end if;
    anchor:=private.approximate(private.geo((d.points#>>'{0,latitude}')::float8,(d.points#>>'{0,longitude}')::float8));
  end if;
  if cardinality(d.attachments)<>(select count(*) from private.media
      where id=any(d.attachments) and owner_id=actor and kind='TASK_PHOTO' and state='ATTACHED')
      then perform private.fail('INVALID_MEDIA'); end if;
  perform private.assert_public(f->>'title','TASK');
  perform private.assert_public(f->>'description','TASK');
  sid:=private.resolve_service(svc);
  insert into private.jobs(owner_id,draft_id,market,service_id,mode,handoff,title,description,people,free_slots,currency,
      price_mode,price_minor,basis,zone,time_kind,starts_at,ends_at,duration_minutes,closes_at,public_point,media_ids)
    values(actor,d.id,d.market,sid,job_mode,svc->'handoff',private.clean_line(f->>'title'),btrim(f->>'description'),
      qty,array(select generate_series(1,qty)),m.currency,price_mode,
      case when price_mode='MY_PRICE' then (f#>>'{price,minor}')::bigint end,basis,
      m.zone,time_kind,from_at,to_at,(f->>'durationMinutes')::int,cutoff,anchor,d.attachments)
    returning * into j;
  if job_mode='ON_SITE' then
    insert into private.job_points(job_id,position,place_id,exact_point,note)
      select j.id,n,p->>'placeId',private.geo((p->>'latitude')::float8,(p->>'longitude')::float8),p->>'note'
      from jsonb_array_elements(d.points) with ordinality q(p,n);
  end if;
  update private.drafts set stage='PUBLISHED',result_id=j.id,updated_at=now(),version=version+1 where id=d.id;
  -- Restrict candidates before the distance and permissions checks.
  insert into private.publication_matches(job_id,user_id,profile_version)
    with recursive service_path as (
      select id,parent_id from private.services where id=j.service_id
      union all select s.id,s.parent_id from private.services s join service_path child on child.parent_id=s.id
        where s.kind='SERVICE'
    )
    select distinct j.id,p.user_id,p.version from private.offers o join service_path path on path.id=o.service_id
      join private.work_profiles p on p.user_id=o.user_id and p.active
      join private.preferences prefs on prefs.user_id=p.user_id and prefs.tasks
      where o.mode=j.mode and private.allowed(p.user_id) and private.fits_job(p.user_id,j);
  perform private.signal(actor,'tasks',j.id);
  return j.id;
end $$;
