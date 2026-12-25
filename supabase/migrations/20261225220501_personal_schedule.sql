-- Personal recommendations use the same fixed-time conflict rule as applying
-- and dispatching a task match. Do this before counts, pages, pins and the
-- six home suggestions. General discovery and a deliberate retry after
-- withdrawal remain available. Writes still recheck under a schedule lock.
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
  service_search text:=nullif(private.catalog_key(body->>'query'),'');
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
      and (coalesce(search,service_search) is null or private.service_key(j.title||' '||j.description) like '%'||search||'%'
        or exists(select from private.service_names sn where sn.service_id=j.service_id and sn.name_key like '%'||service_search||'%')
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
        -- service modes and open slots. Check coverage and current availability.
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
          select from private.applications a where a.job_id=j.id and a.worker_id=actor)
          and (j.time_kind<>'FIXED_WINDOW' or not private.conflict(actor,j.starts_at,j.ends_at)) end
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

revoke all on function private.discover(uuid,jsonb) from public,anon,authenticated,service_role;

create or replace function private.read_home(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  suggestions jsonb:='[]'; requests jsonb;
  recently jsonb:='{"active":true,"limit":6}';
  onsite_services uuid[];
  remote_services uuid[];
  centers extensions.geography[];
  territorial_market text;
  radius_m double precision;
  last_draft jsonb;
  home_agreements jsonb;
begin
  if op<>'home.feed' then perform private.fail('UNKNOWN_OPERATION'); end if;
  -- Preselect plausible services and nearby jobs. Full matching remains
  -- authoritative for service ancestry, exclusions, handoff and every route.
  select p.radius_km*1000.0,
    array(select z.center from private.work_areas z where z.user_id=p.user_id),
    case when p.radius_km is null and exists(select from private.work_territories w where w.user_id=p.user_id)
       then a.market end
    into radius_m,centers,territorial_market from private.work_profiles p
      join private.accounts a on a.id=p.user_id where p.user_id=actor and p.active;
  if found then
    select x.onsite,x.remote into onsite_services,remote_services from private.offered_services(actor) x;
    select coalesce(jsonb_agg(private.job_card(actor,q) order by q.published_at desc,q.id desc),'[]') into suggestions
      from (
        select z.* from private.jobs z where z.state='OPEN' and z.closes_at>now()
          and z.owner_id<>actor
          and ((z.mode='ON_SITE' and z.service_id=any(onsite_services))
            or (z.mode='REMOTE' and z.service_id=any(remote_services)))
          and not exists(select from private.applications x where x.worker_id=actor and x.job_id=z.id)
          and case when z.mode='REMOTE' or z.market=territorial_market or exists(select from unnest(centers) c(pt)
              where extensions.st_dwithin(c.pt,z.public_point,radius_m))
            -- A fit requires an open, unrestricted job, no contact block
            -- and an allowed route for this user's active offer. For an
            -- eligible publisher these imply visible_job. Preserve all
            -- exceptional access rules by calling visible_job otherwise.
            then private.fits_job(actor,z) and (private.allowed(z.owner_id) or private.visible_job(actor,z))
              and (z.time_kind<>'FIXED_WINDOW' or not private.conflict(actor,z.starts_at,z.ends_at))
            else false end
        order by z.published_at desc,z.id desc limit 6
      ) q;
  end if;
  select coalesce(jsonb_agg(private.application_view(actor,p,t,true) order by p.updated_at desc,p.id desc),'[]')
    into requests from (
      select x.* from private.applications x join private.jobs k on k.id=x.job_id
        where x.worker_id=actor and x.state='PENDING' and private.is_open(k)
          and not private.contact_restricted(x.worker_id,k.owner_id)
        order by x.updated_at desc,x.id desc limit 6
    ) p join private.jobs t on t.id=p.job_id;

  select jsonb_build_object('id',d.id,'role',d.kind,'stage',d.stage)
    into last_draft
    from private.drafts d
    where d.owner_id=actor and d.stage<>'DELETED'
      and d.updated_at>statement_timestamp()-interval '720 hours'
      and d.stage in ('ASK','READY') and d.result_id is null
      and d.market='RS' and exists(
        select from private.accounts a where a.id=actor and a.market='RS' and a.status='ACTIVE')
      and (d.kind='NEED' or (d.kind='WORKER' and d.base_profile_version=coalesce(
        (select p.version from private.work_profiles p where p.user_id=actor),0)))
      -- A role redirect or a greeting is not an unfinished task. Older
      -- conversations without an intent need an actual service selection.
      and (d.facts->>'intent'=case d.kind when 'NEED' then 'REQUEST' else 'OFFER' end
        or (not (d.facts?'intent') and coalesce(d.facts#>>'{services,0,id}',
            d.facts#>>'{services,0,parentId}','')<>''))
      -- Opening the editor alone can create a READY copy of a work profile.
      and exists(select from private.turns t where t.draft_id=d.id and t.owner_id=actor
        and t.state='DONE' and t.provider_reply)
    order by d.updated_at desc,d.id desc limit 1;

  if body->'byTask'='true'::jsonb then
    -- Let agreements.list order active cards and limit them to six. Keep
    -- its order, but open an owner's only active agreement directly.
    select coalesce(jsonb_agg(case
      when c.item @> '{"owner":true,"ownerSummary":{"count":1}}'::jsonb then (
        select private.agreement_view(actor,a,j)
        from private.agreements a join private.jobs j on j.id=a.job_id
        where a.owner_id=actor and a.job_id=(c.item->>'taskId')::uuid
          and a.state not in ('DONE','CANCELLED')
      )
      else c.item end order by c.pos),'[]'::jsonb)
    into home_agreements
    from jsonb_array_elements(private.read_agreements(actor,'agreements.list',
      recently||'{"byTask":true}'::jsonb)) with ordinality c(item,pos);
  else
    home_agreements:=private.read_agreements(actor,'agreements.list',recently);
  end if;

  return jsonb_build_object(
    'agreements',home_agreements,
    'suggestions',suggestions,
    'tasks',private.read_tasks(actor,'tasks.mine',recently),
    'applications',requests) ||
    case when last_draft is not null then jsonb_build_object('resume',last_draft) else '{}'::jsonb end;
end $$;

revoke all on function private.read_home(uuid,text,jsonb) from public,anon,authenticated,service_role;
