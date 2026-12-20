-- The service catalogue is append-only in the product. Resolve relationships
-- at catalogue write time, never by climbing the tree once per listed job.
-- A row (A,B) means A offers B. Grouping nodes do not confer expertise.
create table private.service_reach (
  offered uuid not null references private.services on delete cascade,
  requested uuid not null references private.services on delete cascade,
  primary key(offered,requested)
);
create index service_reach_inverse on private.service_reach(requested,offered);
alter table private.service_reach enable row level security;
revoke all on private.service_reach from public,anon,authenticated,service_role;

create function private.index_services(ids uuid[]) returns void
language sql set search_path = '' as $$
  with recursive paths(offered,requested,parent_id) as (
    select id,id,parent_id from private.services where kind='SERVICE' and ($1 is null or id=any($1))
    union
    select s.id,p.requested,s.parent_id from paths p join private.services s on s.id=p.parent_id
      where s.kind='SERVICE'
  )
  insert into private.service_reach(offered,requested)
    select offered,requested from paths on conflict do nothing
$$;
select private.index_services(null);

create function private.update_reach() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op='INSERT' then
    -- Includes parents created in this very statement, independent of row order.
    perform private.index_services(array(select id from added where kind='SERVICE'));
  elsif exists(select from added a left join prior p on a.id=p.id
               where p.id is null or (p.parent_id,p.kind) is distinct from (a.parent_id,a.kind)) then
    -- A maintenance reclassification can move a whole subtree. A change of
    -- name, modes or handoff alone does not require any work here.
    delete from private.service_reach;
    perform private.index_services(null);
  end if;
  return null;
end $$;
create trigger service_reach_add after insert on private.services
  referencing new table as added for each statement execute function private.update_reach();
create trigger service_reach_change after update on private.services
  referencing old table as prior new table as added for each statement execute function private.update_reach();
revoke all on function private.index_services(uuid[]),private.update_reach() from public,anon,authenticated,service_role;

create or replace function private.service_matches(requested uuid, offered uuid, mode text, excluded uuid[] default '{}')
returns boolean language plpgsql stable set search_path = '' as $$
begin
  return exists(
    select from private.service_reach r
      join private.services task on task.id=r.requested
      join private.services offer on offer.id=r.offered
    where r.requested=$1 and r.offered=$2 and $3=any(task.modes) and $3=any(offer.modes)
      and not exists(select from private.service_reach skip where skip.requested=$1 and skip.offered=any($4))
  );
end $$;

-- An offer and its more specific variants can overlap. Materialize each
-- requested service once per mode without storing a per-worker expansion.
create function private.offered_services(worker uuid)
returns table(onsite uuid[], remote uuid[])
language sql stable set search_path = '' as $$
  select coalesce(array_agg(distinct r.requested) filter(where o.mode='ON_SITE'),'{}'),
         coalesce(array_agg(distinct r.requested) filter(where o.mode='REMOTE'),'{}')
    from private.work_profiles p
    join private.offers o on o.user_id=p.user_id
    join private.service_reach r on r.offered=o.service_id
    join private.services task on task.id=r.requested
    join private.services offer on offer.id=o.service_id
    where p.user_id=$1 and p.active and o.mode=any(task.modes) and o.mode=any(offer.modes)
      and not exists(select from private.service_reach skip
        where skip.requested=r.requested and skip.offered=any(p.excluded))
$$;
revoke all on function private.offered_services(uuid) from public,anon,authenticated,service_role;

-- Freeze the intended audience on publication. This does not grant
-- delivery rights. Dispatch and transport evaluate the current profile,
-- blocks, open slots, consent and alert preferences again.
create function private.match_recipients(j private.jobs)
returns table(user_id uuid,profile_version integer)
language sql stable set search_path = '' as $$
  with candidates as materialized (
    select distinct p.user_id,p.version,p.radius_km from private.service_reach r
      join private.offers o on o.service_id=r.offered and o.mode=j.mode
      join private.work_profiles p on p.user_id=o.user_id and p.active
      join private.preferences prefs on prefs.user_id=p.user_id and prefs.tasks
      where r.requested=j.service_id and p.user_id<>j.owner_id
        and not exists(select from private.service_reach skip
          where skip.requested=j.service_id and skip.offered=any(p.excluded))
  ), nearby as materialized (
    select p.user_id,p.version from candidates p
      where case when j.mode='REMOTE' then true
        when p.radius_km is null then private.covers_place(p.user_id,j.id,j.market)
        else exists(select from private.work_areas z where z.user_id=p.user_id
          and extensions.st_dwithin(z.center,j.public_point,p.radius_km*1000.0)) end
  )
  select n.user_id,n.version from nearby n where private.allowed(n.user_id) and private.fits_job(n.user_id,j)
$$;
revoke all on function private.match_recipients(private.jobs) from public,anon,authenticated,service_role;

create or replace function private.publish_job(actor uuid,body jsonb) returns uuid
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
  insert into private.publication_matches(job_id,user_id,profile_version)
    select j.id,c.user_id,c.profile_version from private.match_recipients(j) c;
  perform private.signal(actor,'tasks',j.id);
  return j.id;
end $$;

create or replace function private.discover(actor uuid,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  offers boolean:=coalesce((body->>'offersOnly')::boolean,false);
  currency_key text:=body->>'currency';
  unit text:=body->>'basis';
  price_limit bigint:=(body->>'minAmount')::bigint;
  first_date date:=(body->>'fromDate')::date;
  through_date date:=(body->>'toDate')::date;
  picked uuid[];
  onsite_services uuid[];
  remote_services uuid[];
  wanted_mode text:=coalesce(body->>'mode','ON_SITE');
  matching boolean:=coalesce((body->>'forMe')::boolean,false);
  paid boolean:=coalesce((body->>'withPrice')::boolean,false);
  own_only boolean:=coalesce((body->>'mine')::boolean,false);
  search text:=nullif(private.service_key(body->>'query'),'');
  wanted_market text:=body->>'market';
  city text:=body->>'placeId';
  geo_center extensions.geography;
  radius integer:=(body->>'radiusKm')::int;
  viewport extensions.geometry;
  w float8:=(body#>>'{bounds,west}')::float8;
  e float8:=(body#>>'{bounds,east}')::float8;
  s float8:=(body#>>'{bounds,south}')::float8;
  n float8:=(body#>>'{bounds,north}')::float8;
  ordering text:=coalesce(body->>'order','NEW');
  cutoff timestamptz:=least((body->>'asOf')::timestamptz,now());
  first_metric numeric:=(body#>>'{cursor,key}')::numeric;
  first_id uuid:=(body#>>'{cursor,id}')::uuid;
  page integer:=least(greatest(coalesce((body->>'limit')::int,20),1),50);
  want_map boolean:=first_id is null and wanted_mode<>'REMOTE' and coalesce((body->>'map')::boolean,true);
  from_market text:=(select a.market from private.accounts a where a.id=actor);
  same_market boolean:=exists(select from private.markets m where m.id=from_market and m.state<>'CLOSED');
  day_filter text:=body->>'day';
  result jsonb;
begin
  if (offers and paid) or (not paid and num_nonnulls(unit,price_limit)>0)
    or (price_limit is not null and (price_limit not between 1 and 99999999999 or currency_key is null))
    or (currency_key is not null and not exists(select from private.markets m where m.currency=currency_key))
    or (unit is not null and unit not in ('HOURLY','TOTAL','PER_PERSON'))
    or (first_date is null)<>(through_date is null)
    or (first_date is not null and (body->>'day' is not null or not isfinite(first_date) or not isfinite(through_date)
        or first_date>through_date or (body->>'fromDate')<>first_date::text or (body->>'toDate')<>through_date::text))
    or coalesce(body->>'day','TODAY') not in ('TODAY','TOMORROW','WEEKEND')
    then perform private.fail('INVALID_FILTER'); end if;
  if body->>'ids' is not null then
    if jsonb_typeof(body->'ids')<>'array' or jsonb_array_length(body->'ids') not between 1 and 300 then
      perform private.fail('INVALID_FILTER');
    end if;
    picked:=array(select value::uuid from jsonb_array_elements_text(body->'ids'));
  end if;
  if wanted_mode not in ('ON_SITE','REMOTE','ALL') or ordering not in ('NEW','NEAR','CLOSING')
    or length(body->>'query')>120 or radius not between 1 and 500
    or ((first_metric is null)<>(first_id is null)) then perform private.fail('INVALID_FILTER'); end if;
  if body->>'center' is not null then
    if not (coalesce((body#>>'{center,latitude}')::float8,100) between -85 and 85
      and coalesce((body#>>'{center,longitude}')::float8,200) between -180 and 180)
      then perform private.fail('INVALID_FILTER'); end if;
    geo_center:=private.geo((body#>>'{center,latitude}')::float8,(body#>>'{center,longitude}')::float8);
  end if;
  if body->>'bounds' is not null then
    if num_nonnulls(w,s,e,n)<>4 or w>=e or s>=n or w < -180 or e>180 or s < -86 or n>86
      then perform private.fail('INVALID_FILTER'); end if;
    viewport:=extensions.st_makeenvelope(w,s,e,n,4326);
  end if;
  if (geo_center is null and (ordering='NEAR' or radius is not null))
    or (wanted_mode='REMOTE' and num_nonnulls(geo_center,city,viewport)>0)
    then perform private.fail('INVALID_FILTER'); end if;

  if matching then
    select x.onsite,x.remote into onsite_services,remote_services from private.offered_services(actor) x;
  end if;

  -- Branches are disjoint by construction. A remote listing does not
  -- acquire a location constraint when shown alongside an on-site one.
  with area as not materialized (
    select j.* from private.jobs j
      where wanted_mode<>'REMOTE' and j.state='OPEN' and j.mode='ON_SITE'
        and (not matching or j.service_id=any(onsite_services))
        and (city is null or exists(select from private.job_points p where p.place_id=city and p.job_id=j.id))
        and (radius is null or extensions.st_dwithin(j.public_point,geo_center,radius*1000.0))
        and (viewport is null or extensions.st_covers(viewport,j.public_point::extensions.geometry))
    union all
    select j.* from private.jobs j
      where wanted_mode<>'ON_SITE' and j.state='OPEN' and j.mode='REMOTE'
        and (not matching or j.service_id=any(remote_services))
  ), unavailable as (
    -- Same two directions as contact_restricted, including measures on agreements.
    select blocked_user as person from private.blocks where by_user=actor
    union all select by_user from private.blocks where blocked_user=actor
    union all select other_id from private.support_measures
      where target_kind='AGREEMENT' and subject_id=actor and lifted_at is null
    union all select subject_id from private.support_measures
      where target_kind='AGREEMENT' and other_id=actor and lifted_at is null
  ), candidates as materialized (
    select j.id,j.mode,j.public_point,j.price_minor,j.currency,j.basis,
      case ordering
        when 'NEW' then -extract(epoch from j.published_at)
        when 'NEAR' then coalesce(round(extensions.st_distance(j.public_point,geo_center)),50000000)
        else extract(epoch from j.closes_at)
      end::numeric as metric
    from area j
      join private.accounts publisher on publisher.id=j.owner_id
      join private.markets home on home.id=publisher.market
      left join private.acceptances consent on consent.user_id=publisher.id and consent.market=home.id
        and consent.terms_version=home.terms_version and consent.privacy_version=home.privacy_version
    -- Apply is_open to every listing, including our own. Never use a
    -- cached authorization result for this query, even for a selected pin.
    where j.published_at<=cutoff and j.closes_at>now() and cardinality(j.free_slots)>0
      and publisher.status not in ('CLOSING','REMOVED')
      and not exists(select from private.support_measures m
        where m.target_kind='TASK' and m.target_id=j.id and m.lifted_at is null)
      and (picked is null or j.id=any(picked))
      and (wanted_market is null or j.market=wanted_market)
      and (not own_only or j.owner_id=actor) and (not paid or j.price_mode='MY_PRICE')
      and (search is null or private.service_key(j.title||' '||j.description) like '%'||search||'%'
        or exists(select from private.service_names sn where sn.service_id=j.service_id and sn.name_key like '%'||search||'%')
        or exists(select from private.job_points p join private.places pc on pc.id=p.place_id
          where p.job_id=j.id and private.service_key(pc.name) like '%'||search||'%'))
      and (not offers or j.price_mode='OFFERS')
      and (currency_key is null or currency_key=j.currency)
      and (unit is null or j.basis=unit)
      and (price_limit is null or j.price_minor>=price_limit)
      and case
        when first_date is not null then
          (j.starts_at is null or j.starts_at < (through_date+1)::timestamp at time zone j.zone)
          and (j.ends_at is null or j.ends_at > first_date::timestamp at time zone j.zone)
        when day_filter is null then true
        when day_filter='TOMORROW' then private.in_date_range(j::private.jobs,
          (now() at time zone j.zone)::date+1,(now() at time zone j.zone)::date+1)
        else private.matches_day(j::private.jobs,day_filter) end
      -- The publisher's current account market can differ from the job's
      -- market. Validate acceptances there, and routes against the job.
      and (j.owner_id=actor or (publisher.status='ACTIVE'
        and (home.state='TRIAL' or (home.state='LIVE' and
          (publisher.id,home.id,home.terms_version,home.privacy_version) in
            (select r.user_id,r.market,r.terms_version,r.privacy_version from private.current_receipts r)))
        and consent.user_id is not null and not exists(select from unavailable where person=j.owner_id)
        and case when j.market=from_market then same_market
          else private.route_allowed(from_market,j::private.jobs,'PRIVATE')
            or private.route_allowed(from_market,j::private.jobs,'BUSINESS') end))
      -- Index preselection is useful even if a cached plan orders
      -- predicates differently. CASE fences the costly exact check.
      and case when not matching then true
        when j.owner_id=actor or j.service_id<>all(case j.mode when 'REMOTE' then remote_services else onsite_services end)
          then false
        else private.fits_job(actor,j::private.jobs) and not exists(
          select from private.applications a where a.job_id=j.id and a.worker_id=actor) end
  ), counted as (
    select count(*) total, count(public_point) points from candidates
  ), paged as (
    select id,metric from candidates where first_id is null or (metric,id)>(first_metric,first_id)
      order by metric,id limit page+1
  ), visible as (
    select * from paged order by metric,id limit page
  ), pins as (
    select c.*,extensions.st_x(public_point::extensions.geometry) x,
      extensions.st_y(public_point::extensions.geometry) y
      from candidates c where want_map and c.public_point is not null
  ), buckets as (
    select pins.*,width_bucket(x,min(x) over(),max(x) over()+0.00001,15) col,
      width_bucket(y,min(y) over(),max(y) over()+0.00001,15) row_no
    from pins where (select points from counted)>300
  )
  select jsonb_build_object(
    'asOf',cutoff,'serverTime',now(),'total',total,'onSite',points,
    'items',coalesce((select jsonb_agg(private.job_card(actor,j)||jsonb_build_object(
        'meters',round(extensions.st_distance(geo_center,j.public_point))) order by p.metric,p.id)
      from visible p join private.jobs j on j.id=p.id),'[]'::jsonb),
    'next',case when (select count(*) from paged)>page then
      (select jsonb_build_object('key',p.metric::text,'id',p.id) from visible p order by p.metric desc,p.id desc limit 1) end,
    'pins',case when not want_map then null when points<=300 then
      coalesce((select jsonb_agg(private.geo_json(p.public_point)||jsonb_build_object(
        'id',p.id,'amount',p.price_minor,'currency',p.currency,'basis',p.basis,'count',1) order by p.id) from pins p),'[]')
      else (select jsonb_agg(item order by col,row_no) from (
        select col,row_no,jsonb_build_object('id',case when count(*)=1 then min(id::text)
            else 'grid-'||col||'-'||row_no end,
          'longitude',avg(x),'latitude',avg(y),'count',count(*),
          'bounds',jsonb_build_object('west',min(x),'east',max(x),'south',min(y),'north',max(y))) item
          from buckets group by col,row_no) tiles) end
  ) into result from counted;
  return result;
end $$;
