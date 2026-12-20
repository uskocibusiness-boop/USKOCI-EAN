-- A flexible listing without a requested deadline stays flexible. Do not
-- impose an additional application period. A fixed appointment requires
-- the executor to be chosen before the agreed start.
create function private.job_cutoff() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.closes_at:=case when new.time_kind='FIXED_WINDOW' then new.starts_at
    else coalesce(new.ends_at,'infinity'::timestamptz) end;
  return new;
end $$;
create trigger job_cutoff before insert or update of time_kind,starts_at,ends_at,closes_at on private.jobs
  for each row execute function private.job_cutoff();
update private.jobs set closes_at='infinity' where time_kind='FLEXIBLE' and ends_at is null;

-- Keep the public shape independent of private work preferences and of
-- the live status of the account's unpublished draft.
alter function private.read_work(uuid,text,jsonb) rename to work_record;
create function private.read_work(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare target_user uuid:=coalesce((body->>'userId')::uuid,actor);
  answer jsonb:=private.work_record(actor,op,body);
begin
  if op='work.person' then
    if actor<>target_user then answer:=answer #- '{work,excludedServiceIds}'; end if;
    return answer||jsonb_build_object('completed',(select count(*) from private.agreements g
      where g.state='DONE' and target_user in (g.owner_id,g.worker_id)));
  end if;
  if actor<>target_user then return answer-'excludedServiceIds'; end if;
  return answer;
end $$;

-- No new label enters the shared namespace before the database checks it.
create function private.check_service_text() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.source='DISCOVERED' then perform private.assert_public(new.label,'TASK'); end if;
  return new;
end $$;
create trigger public_service_text before insert or update of label on private.services
  for each row execute function private.check_service_text();
alter table private.jobs add constraint hourly_duration check (basis<>'HOURLY' or duration_minutes is not null);
create index job_media on private.jobs using gin(media_ids);

create or replace function private.media_visible(actor uuid,media_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.media m where m.id=media_id and m.state='ATTACHED'
    and (m.owner_id=actor or (not private.is_blocked(actor,m.owner_id) and (
      (m.kind='AVATAR' and private.allowed(m.owner_id)
        and exists(select from private.accounts a where a.id=m.owner_id and a.avatar_id=m.id))
      or (m.kind='TASK_PHOTO' and exists(select from private.jobs j
        where j.media_ids @> array[m.id] and private.visible_job(actor,j)))
    ))))
$$;

-- A slot has a stable share, even if later cancellation frees the middle
-- of a group. The final sum of all slots equals the posted amount exactly.
create function private.slot_cost(j private.jobs,slot_ids integer[]) returns bigint
language sql immutable set search_path = '' as $$
  select case j.basis
    when 'TOTAL' then (select sum(j.price_minor/j.people+(n<=j.price_minor%j.people)::int)
      from unnest(slot_ids) n)
    when 'PER_PERSON' then j.price_minor*cardinality(slot_ids)
    when 'HOURLY' then j.price_minor
  end::bigint
$$;

create function private.job_card(actor uuid,j private.jobs) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id',j.id,'version',j.version,'mine',j.owner_id=actor,'owner',private.person(j.owner_id),
    'title',j.title,'market',j.market,'mode',j.mode,'places',private.job_locations(j.id),
    'people',j.people,'free',cardinality(j.free_slots),
    'priceMode',j.price_mode,'amount',j.price_minor,'basis',j.basis,'currency',j.currency,
    'zone',j.zone,'timeKind',j.time_kind,'startsAt',j.starts_at,'endsAt',j.ends_at,
    'durationMinutes',j.duration_minutes,'publishedAt',j.published_at,'closesAt',case when isfinite(j.closes_at) then j.closes_at end,
    'state',case when j.state='OPEN' and not private.is_open(j) then 'EXPIRED' else j.state end,
    'pending',case when j.owner_id=actor then (select count(*) from private.applications a
      where a.job_id=j.id and a.state='PENDING' and private.is_open(j)
        and not private.is_blocked(actor,a.worker_id)) end,
    'applied',(select a.state from private.applications a where a.job_id=j.id and a.worker_id=actor))
$$;

create function private.job_detail(actor uuid,j private.jobs) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  if j.id is null or not private.visible_job(actor,j) then perform private.fail('UNAVAILABLE'); end if;
  return private.job_card(actor,j)||jsonb_build_object(
    'description',j.description,'mediaIds',j.media_ids,'handoff',j.handoff,
    'service',(select jsonb_build_object('id',id,'label',label) from private.services where id=j.service_id),
    'exactPlaces',case when actor=j.owner_id then private.job_locations(j.id,true) end,
    'slotPrices',case when j.price_mode='MY_PRICE' and private.is_open(j)
      then (select jsonb_agg(private.slot_cost(j,j.free_slots[1:n]) order by n)
        from generate_series(1,cardinality(j.free_slots)) n) end,
    'capacities',(select coalesce(jsonb_agg(c),'[]') from private.accounts a
      cross join unnest(array['PRIVATE','BUSINESS']) c where a.id=actor and private.route_allowed(a.market,j,c)),
    'workActive',exists(select from private.work_profiles p where p.user_id=actor and p.active),
    'agreementId',(select g.id from private.agreements g where g.job_id=j.id and g.worker_id=actor),
    'agreementCount',case when j.owner_id=actor then (select count(*) from private.agreements g where g.job_id=j.id) end,
    'applicationId',(select a.id from private.applications a where a.job_id=j.id and a.worker_id=actor)
  );
end $$;
-- All day boundaries are interpreted in the job's own civil time zone,
-- including the two daylight-saving weekends.
create function private.matches_day(j private.jobs, scope text) returns boolean
language plpgsql stable set search_path = '' as $$
declare
  today date:=(now() at time zone j.zone)::date;
  first_date date;
  after_last date;
begin
  if scope is null then return true; end if;
  if scope='TODAY' then first_date:=today; after_last:=first_date+1;
  elsif scope='WEEKEND' then
    first_date:=today+(6-extract(isodow from today)::int);
    after_last:=first_date+2;
  else perform private.fail('INVALID_FILTER'); end if;
  return (j.starts_at is null or j.starts_at < after_last::timestamp at time zone j.zone)
    and (j.ends_at is null or j.ends_at > first_date::timestamp at time zone j.zone);
end $$;

-- Compute membership once for page, count and map. Later pages omit the map.
-- No location supplied by the viewer is persisted.
create function private.discover(actor uuid,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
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
  result jsonb;
begin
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

  with candidates as materialized (
    select j.id,j.mode,j.public_point,j.price_minor,j.currency,j.basis,
      case ordering
        when 'NEW' then -extract(epoch from j.published_at)
        when 'NEAR' then coalesce(round(extensions.st_distance(j.public_point,geo_center)),50000000)
        else extract(epoch from j.closes_at)
      end::numeric as metric
    from private.jobs j
    where j.state='OPEN' and j.published_at<=cutoff and j.closes_at>now()
      and (wanted_market is null or j.market=wanted_market)
      and (wanted_mode='ALL' or j.mode=wanted_mode)
      and (not own_only or j.owner_id=actor) and (not paid or j.price_mode='MY_PRICE')
      and (j.mode='REMOTE' or (
        (city is null or exists(select from private.job_points p where p.place_id=city and p.job_id=j.id))
        and (radius is null or extensions.st_dwithin(j.public_point,geo_center,radius*1000.0))
        and (viewport is null or extensions.st_covers(viewport,j.public_point::extensions.geometry))
      ))
      and (search is null or private.service_key(j.title||' '||j.description) like '%'||search||'%'
        or exists(select from private.service_names sn where sn.service_id=j.service_id and sn.name_key like '%'||search||'%')
        or exists(select from private.job_points p join private.places pc on pc.id=p.place_id
          where p.job_id=j.id and private.service_key(pc.name) like '%'||search||'%'))
      and private.matches_day(j,body->>'day')
      and (j.owner_id=actor or ((private.route_allowed(from_market,j,'PRIVATE') or private.route_allowed(from_market,j,'BUSINESS'))
        and private.allowed(j.owner_id) and not private.is_blocked(actor,j.owner_id)))
      and (not matching or (private.fits_job(actor,j) and not exists (
        select from private.applications a where a.job_id=j.id and a.worker_id=actor)))
  ), counted as (
    select count(*) total, count(public_point) points, min(metric) first_key from candidates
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

create function private.read_tasks(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare j private.jobs;
begin
  if op='tasks.search' then return private.discover(actor,body); end if;
  if op='tasks.get' then
    select * into j from private.jobs where id=(body->>'id')::uuid;
    return private.job_detail(actor,j);
  end if;
  if op='tasks.mine' then
    return coalesce((select jsonb_agg(private.job_card(actor,q) order by q.published_at desc,q.id) from (
      select * from private.jobs x where x.owner_id=actor
        and (body->>'active' is null or (body->>'active')::boolean=(private.is_open(x) or exists(
          select from private.agreements g where g.job_id=x.id and g.state not in ('CANCELLED','DONE'))))
        and (body->>'before' is null or x.published_at<(body->>'before')::timestamptz)
      order by x.published_at desc,x.id limit least(25,coalesce((body->>'limit')::integer,25))
    ) q),'[]'::jsonb);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create function private.write_tasks(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
begin
  if op='tasks.publish' then return jsonb_build_object('id',private.publish_job(actor,body)); end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;

create or replace function private.read_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.read_account(actor,op,body);
    when 'media' then return private.read_media(actor,op,body);
    when 'drafts' then return private.read_drafts(actor,op,body);
    when 'work' then return private.read_work(actor,op,body);
    when 'tasks' then return private.read_tasks(actor,op,body);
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
    when 'work' then return private.write_work(actor,op,body);
    when 'tasks' then return private.write_tasks(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

notify pgrst,'reload schema';
