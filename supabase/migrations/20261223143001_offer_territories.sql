-- An area assigned to one offer must not silently become the default for
-- the next trade when the other offers disappear. Keep this distinction
-- once per profile, even if every current area equals the compact union.
alter table private.work_profiles add column areas_per_offer boolean not null default false;

-- Store only narrower scopes. No rows means the union matches every
-- current offer and the existing discovery fast path is still valid.
create table private.offer_territories (
  user_id uuid not null,
  service_id uuid not null,
  mode private.work_mode not null default 'ON_SITE' check (mode='ON_SITE'),
  territory_id text not null references private.territories,
  position integer not null check (position>0),
  primary key(user_id,service_id,territory_id),
  unique(user_id,service_id,position),
  foreign key(user_id,service_id,mode) references private.offers(user_id,service_id,mode) on delete cascade
);
alter table private.offer_territories enable row level security;
revoke all on private.offer_territories from public,anon,authenticated,service_role;

-- Global names and IDs have already passed check_work_territories. Every
-- explicit selection must be a descendant of a member of that union, and
-- every member must actually occur unless an offer inherits the union.
create function private.check_offer_territories(f jsonb,market_id text) returns boolean
language plpgsql stable set search_path='' as $$
declare s jsonb; inherits boolean:=false; assigned boolean:=false;
begin
  for s in select value from jsonb_array_elements(f->'services') loop
    if not coalesce(s->'modes'?'ON_SITE',false) then
      if s ?| array['territoryIds','areas'] then perform private.fail('LOCATION_REQUIRED'); end if;
      continue;
    end if;
    if coalesce(s->'territoryIds','[]')='[]' and coalesce(s->'areas','[]')='[]' then
      inherits:=true;
      continue;
    end if;
    if not f?'territoryIds' then perform private.fail('LOCATION_REQUIRED'); end if;
    perform private.check_work_territories(s,market_id,true);
    assigned:=true;
    if exists(select from jsonb_array_elements_text(s->'territoryIds') x(id)
      where not exists(select from private.territory_members m
        where m.member_id=x.id and f->'territoryIds'?m.territory_id))
      then perform private.fail('LOCATION_REQUIRED'); end if;
  end loop;
  if not inherits and exists(select from jsonb_array_elements_text(f->'territoryIds') g(id)
    where not exists(select from jsonb_array_elements(f->'services') svc where svc->'territoryIds'?g.id))
    then perform private.fail('LOCATION_REQUIRED'); end if;
  return assigned;
end $$;

create function private.offer_scope(worker uuid,service uuid) returns jsonb
language sql stable set search_path='' as $$
  select jsonb_build_object('territoryIds',jsonb_agg(z.territory_id order by z.position),
    'areas',jsonb_agg(t.name order by z.position))
    from private.offer_territories z join private.territories t on t.id=z.territory_id
    where z.user_id=$1 and z.service_id=$2 having count(*)>0
$$;
revoke all on function private.check_offer_territories(jsonb,text),private.offer_scope(uuid,uuid)
  from public,anon,authenticated,service_role;

create or replace function private.work_view(actor uuid,target_user uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
declare base jsonb:=private.work_before_territories(actor,target_user); extra jsonb;
  fallback jsonb; rows_with_scopes jsonb;
begin
  if base is null then return null; end if;
  -- Keep the two empty arrays expected by older clients. Never reveal
  -- offers, their capacities, handoff, areas, exceptions or pin data.
  if actor is distinct from target_user then
    return jsonb_build_object('active',true,'bio',base->'bio','services','[]'::jsonb,'areas','[]'::jsonb);
  end if;
  select jsonb_build_object(
    'territoryIds',jsonb_agg(t.id order by w.position),
    'territories',jsonb_agg(jsonb_build_object('id',t.id,'name',t.name,'kind',t.kind) order by w.position)
  ) into extra from private.work_territories w join private.territories t on t.id=w.territory_id
      where w.user_id=target_user having count(*)>0;
  if extra is not null and exists(select from private.work_profiles p where p.user_id=actor and p.areas_per_offer) then
    -- work.edit uses this owner-only view to rebuild draft facts. Make
    -- inheritance explicit for every on-site row of a split profile.
    fallback:=jsonb_build_object('territoryIds',extra->'territoryIds',
      'areas',jsonb_path_query_array(extra,'$.territories[*].name'));
    select jsonb_agg(case when s->'modes'?'ON_SITE'
        then s||coalesce(private.offer_scope(actor,(s->>'id')::uuid),fallback)
        else s end order by n)
      into rows_with_scopes from jsonb_array_elements(base->'services') with ordinality q(s,n);
    base:=jsonb_set(base,'{services}',rows_with_scopes);
  end if;
  return base || coalesce(extra,'{}'::jsonb);
end $$;

-- Preserve the existing export format. The old WORK_TERRITORY rows are
-- the compact default. Only narrower WORK_OFFER rows need extra fields.
alter function private.own_records(uuid) rename to records_before_offer_scopes;
create function private.own_records(actor uuid) returns table(kind text,data jsonb)
language sql stable set search_path='' as $$
  select r.kind,case when r.kind='WORK_OFFER' and r.data->>'mode'='ON_SITE'
      then r.data||coalesce(private.offer_scope($1,(r.data->>'serviceId')::uuid),'{}'::jsonb)
      else r.data end
    from private.records_before_offer_scopes($1) r
$$;
revoke all on function private.own_records(uuid),private.records_before_offer_scopes(uuid)
  from public,anon,authenticated,service_role;

create or replace function private.write_work_profile(actor uuid, op text, body jsonb) returns jsonb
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
  assigned boolean:=false;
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
        jsonb_strip_nulls((f-'areas'-'territories'-'active'-'userId'-'version')||jsonb_build_object('areas',
          coalesce((select jsonb_agg(q->>'name' order by n)
            from jsonb_array_elements(coalesce(f->'territories',f->'areas')) with ordinality items(q,n)),'[]'::jsonb))),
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
    if f?'territoryIds' then
      perform private.check_work_territories(f,d.market,onsite);
    elsif onsite and (jsonb_array_length(d.points)=0 or coalesce((f->>'radiusKm')::int,0) not between 1 and 500)
      then perform private.fail('LOCATION_REQUIRED'); end if;
    if exists(select from jsonb_array_elements(f->'services') s where s ?| array['territoryIds','areas'])
      then assigned:=private.check_offer_territories(f,d.market); end if;
    select coalesce(array_agg(distinct value::uuid),'{}') into excluded_ids
      from jsonb_array_elements_text(f->'excludedServiceIds');
    if cardinality(excluded_ids)<>(select count(*) from private.services where id=any(excluded_ids) and kind='SERVICE')
      then perform private.fail('INVALID_EXCLUSION'); end if;
    perform private.assert_public(f->>'bio','BIO');
    insert into private.work_profiles(user_id,active,bio,radius_km,excluded,areas_per_offer)
      values(actor,true,nullif(f->>'bio',''),case when onsite then (f->>'radiusKm')::int end,excluded_ids,assigned)
    on conflict(user_id) do update set active=true,bio=excluded.bio,radius_km=excluded.radius_km,
      excluded=excluded.excluded,areas_per_offer=excluded.areas_per_offer,updated_at=now(),version=private.work_profiles.version+1
    returning version into current_version;
    delete from private.offers where user_id=actor;
    delete from private.work_areas where user_id=actor;
    delete from private.work_territories where user_id=actor;
    if f?'territoryIds' then
      insert into private.work_territories(user_id,position,territory_id)
        select actor,x.n,x.id from jsonb_array_elements_text(f->'territoryIds') with ordinality x(id,n);
    elsif onsite then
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
      -- Geography belongs to an offer, never to the shared catalogue.
      svc_id:=private.resolve_service(svc-array['territoryIds','areas']);
      if svc_id=any(excluded_ids) then perform private.fail('INVALID_EXCLUSION'); end if;
      for xmode in select jsonb_array_elements_text(svc->'modes') loop
        if exists(select from private.offers o where o.user_id=actor and o.service_id=svc_id and o.mode=xmode)
          then perform private.fail('DUPLICATE_SERVICE'); end if;
        insert into private.offers(user_id,service_id,mode,capacity,handoff)
          values(actor,svc_id,xmode,capacity_value,svc->'handoff');
        if xmode='ON_SITE' and jsonb_array_length(svc->'territoryIds')>0
            and not (svc->'territoryIds' @> (f->'territoryIds')) then
          insert into private.offer_territories(user_id,service_id,position,territory_id)
            select actor,svc_id,x.n,x.id from jsonb_array_elements_text(svc->'territoryIds')
              with ordinality x(id,n);
        end if;
      end loop;
    end loop;
    update private.drafts set stage='PUBLISHED',result_id=actor,updated_at=now(),version=version+1 where id=d.id;
  else perform private.fail('UNKNOWN_OPERATION');
  end if;
  perform private.signal(actor,'work');
  return jsonb_build_object('id',actor,'version',current_version);
end $$;

-- Service reach, capacity and territory must all come from the same
-- offer. Publication, rechecks at delivery and home already call fits_job.
create or replace function private.fits_job(actor uuid, j private.jobs) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select j.owner_id<>actor and private.is_open(j) and not private.contact_restricted(actor,j.owner_id)
      and exists(
        select from private.work_profiles p join private.accounts a on a.id=p.user_id
          join private.offers o on o.user_id=p.user_id and o.mode=j.mode
        where p.user_id=actor and p.active and a.status='ACTIVE'
          and private.route_allowed(a.market,j,o.capacity)
          and private.service_matches(j.service_id,o.service_id,j.mode,p.excluded)
          and case when j.mode='REMOTE' then private.handoff_matches(j.handoff,o.handoff,j.market)
            when p.radius_km is null then private.covers_place(p.user_id,j.id,j.market)
              and (not exists(select from private.offer_territories z
                     where z.user_id=p.user_id and z.service_id=o.service_id)
                or exists(select from private.job_points pt
                     join private.territory_members tm on tm.member_id=coalesce(pt.territory_id,pt.place_id)
                     join private.offer_territories z on z.territory_id=tm.territory_id
                   where pt.job_id=j.id and pt.position=1 and z.user_id=p.user_id and z.service_id=o.service_id))
            else exists(select from private.work_areas z where z.user_id=p.user_id
              and extensions.st_dwithin(z.center,j.public_point,p.radius_km*1000.0)) end
      )
  );
end $$;

-- Keep the global fast path for existing profiles. For split offers the
-- final authority is fits_job, including on the map and in counts.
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
  profile_meters float8;
  profile_centers extensions.geography[];
  named_area boolean;
  market_places text[];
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
    -- Reuse one local coverage set only for profiles without per-offer
    -- restrictions and when all possible capacities are allowed.
    -- The snapshot is read afresh for this call. Nothing is stored on a job.
    if wanted_mode<>'REMOTE' and cardinality(onsite_services)>0 then
      select p.radius_km*1000.0, array(select z.center from private.work_areas z where z.user_id=p.user_id),
          p.radius_km is null and not exists(select from private.offer_territories z where z.user_id=actor)
        into profile_meters,profile_centers,named_area
        from private.work_profiles p
        join private.accounts a on a.id=p.user_id and a.status='ACTIVE'
        join private.markets m on m.id=a.market and m.state<>'CLOSED'
        where p.user_id=actor and p.active
          and (m.business_enabled or not exists(
            select from private.offers o where o.user_id=p.user_id and o.mode='ON_SITE' and o.capacity='BUSINESS'));
      if named_area then
        market_places:=array(select z.id from private.places z where z.market=from_market);
      end if;
    end if;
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
        when first_date is not null then private.in_date_range(j::private.jobs,first_date,through_date)
        when day_filter is null then true
        when day_filter='TOMORROW' then private.in_date_range(j::private.jobs,
          (now() at time zone j.zone)::date+1,(now() at time zone j.zone)::date+1)
        else private.matches_day(j::private.jobs,day_filter) end
      -- The publisher's current account market can differ from the job's
      -- market. Validate acceptances there, and routes against the job.
      -- Correlate both checks with the publisher. A small viewport
      -- should not require a set of receipts from every account.
      and (j.owner_id=actor or (publisher.status='ACTIVE'
        and (home.state='TRIAL' or (home.state='LIVE' and
          exists(select from private.current_receipts r
            where r.user_id=publisher.id and r.market=home.id
              and r.terms_version=home.terms_version and r.privacy_version=home.privacy_version)))
        and exists(select from private.acceptances consent
          where consent.user_id=publisher.id and consent.market=home.id
            and consent.terms_version=home.terms_version and consent.privacy_version=home.privacy_version)
        and j.owner_id not in (select person from unavailable where person is not null)
        and case when j.market=from_market then same_market
          else private.route_allowed(from_market,j::private.jobs,'PRIVATE')
            or private.route_allowed(from_market,j::private.jobs,'BUSINESS') end))
      -- Index preselection is useful even if a cached plan orders
      -- predicates differently. CASE fences the costly exact check.
      and case when not matching then true
        when j.owner_id=actor or j.service_id<>all(case j.mode when 'REMOTE' then remote_services else onsite_services end)
          then false
        -- The query already checked visibility, blocks in both directions,
        -- agreement measures, publisher consent, offer reach, exclusions,
        -- service modes and open slots. Only coverage varies per local row.
        else (case when j.mode='ON_SITE' and j.market=from_market and profile_meters is not null then
          case when cardinality(profile_centers)=1 then
            extensions.st_dwithin(profile_centers[1],j.public_point,profile_meters)
          else exists(select from unnest(profile_centers) c(point)
            where extensions.st_dwithin(c.point,j.public_point,profile_meters)) end
          -- A job has at most one first stop. Read its resolved member only for
          -- eligible jobs; the set of accepted members is local to this query.
          when j.mode='ON_SITE' and j.market=from_market and named_area then
            (select coalesce(pt.territory_id,pt.place_id)
              from private.job_points pt
             where pt.position=1 and pt.job_id=j.id and pt.place_id=any(market_places)) in (
              select tm.member_id from private.work_territories wt
                join private.territories t on t.id=wt.territory_id and t.market=from_market
                join private.territory_members tm on tm.territory_id=t.id
              where wt.user_id=actor)
          else private.fits_job(actor,j::private.jobs) end) and not exists(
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
