-- LAB-only source preimage stage 4/7; source SHA256 d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d

BEGIN;

SET LOCAL statement_timeout = '120s';

SET LOCAL lock_timeout = '5s';

SET LOCAL search_path = pg_catalog;

SET LOCAL check_function_bodies = off;

DO $lab_guard$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT designation FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 3
    OR (3 > 0 AND NOT EXISTS (
      SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage = 3 AND source_sha256 = 'd761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d'
    ))
    OR EXISTS (SELECT 1 FROM uskoci_lab.replay_progress WHERE stage = 4)
  THEN RAISE EXCEPTION 'LAB_REPLAY_WRONG_TARGET_OR_ORDER'; END IF;
  IF EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_REPLAY_EXTERNAL_STATE_CHANGED'; END IF;
END $lab_guard$;

CREATE OR REPLACE FUNCTION public.rpc_discovery_v1(p_request jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
 r jsonb:=p_request; f jsonb; a jsonb; scope jsonb; cursor_doc jsonb; result jsonb;
 min_budget_rsd integer;
 query_text text; locality text; price text; location_mode text; when_mode text; scope_mode text; request_mode text;
 filter_key text; scope_key text; need_id uuid; people integer; page_limit integer; for_me boolean:=false; for_me_doc jsonb; for_me_cats uuid[];
 now_at timestamptz:=statement_timestamp(); time_at timestamptz; through_at timestamptz; expires_at timestamptz;
 before_at timestamptz; before_id uuid; before_section integer;
 west numeric; south numeric; east numeric; north numeric; point_lat numeric; point_lng numeric;
 grid integer; grid_cells numeric; grid_w numeric; grid_e numeric; grid_s numeric; grid_n numeric; grid_width numeric;
 prefix_text text; facet_area jsonb; before_count bigint; before_text text; before_key text;
 fold_text text; fold_place text; fold_prefix text; place_level text:='AREA';
 range_from text; range_to text; iso_pattern text:='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,6})?(Z|[+-][0-9]{2}:[0-9]{2})$';
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if jsonb_typeof(r) is distinct from 'object' then raise exception 'P6_INVALID_REQUEST' using errcode='22023'; end if;
 request_mode:=r->>'mode';
 if request_mode='EXACT_PUBLIC' then
  if r-array['mode','needId']<>'{}' or not(r?&array['mode','needId']) or jsonb_typeof(r->'needId')<>'string'
    or r->>'needId' !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then raise exception 'P6_INVALID_REQUEST' using errcode='22023'; end if;
  need_id:=(r->>'needId')::uuid; time_at:=now_at; through_at:=now_at; page_limit:=1;
  f:='{"text":"","price":"all","where":"any","places":1,"when":"any","dates":null,"place":null}';
  scope:='{"kind":"ALL"}';
 elsif request_mode='PAGE' then
  if r-array['mode','filter','anchor','scope','limit','after']<>'{}' or not(r?&array['mode','filter','anchor','scope','limit','after'])
    or jsonb_typeof(r->'limit')<>'number' or (r->>'limit')::numeric<>trunc((r->>'limit')::numeric)
    or (r->>'limit')::numeric not between 1 and 100 then raise exception 'P6_INVALID_REQUEST' using errcode='22023'; end if;
  page_limit:=(r->>'limit')::integer; f:=r->'filter'; scope:=r->'scope';
 elsif request_mode='MAP' then
  if r-array['mode','filter','anchor','bounds','grid']<>'{}' or not(r?&array['mode','filter','anchor','bounds','grid'])
    or jsonb_typeof(r->'grid') is distinct from 'number' or (r->>'grid')::numeric<>trunc((r->>'grid')::numeric)
    or (r->>'grid')::numeric not between 1 and 24 then raise exception 'P6_INVALID_REQUEST' using errcode='22023'; end if;
  grid:=(r->>'grid')::integer; f:=r->'filter'; scope:=jsonb_build_object('kind','AREA','bounds',r->'bounds'); page_limit:=1;
 elsif request_mode='PLACES' then
  if r-array['mode','filter','anchor','prefix','facetArea','limit','after','groupBy']<>'{}'
    or not(r?&array['mode','filter','anchor','prefix','facetArea','limit','after'])
    or (r?'groupBy' and (jsonb_typeof(r->'groupBy') is distinct from 'string' or r->>'groupBy' not in ('AREA','CITY')))
    or jsonb_typeof(r->'prefix') is distinct from 'string' or length(r->>'prefix')>500
    or jsonb_typeof(r->'limit') is distinct from 'number' or (r->>'limit')::numeric<>trunc((r->>'limit')::numeric)
    or (r->>'limit')::numeric not between 1 and 30 then raise exception 'P6_INVALID_REQUEST' using errcode='22023'; end if;
  prefix_text:=public.p6_discovery_key(r->>'prefix'); f:=r->'filter'; page_limit:=(r->>'limit')::integer;
  -- DISCOVERY-GRAD (owner 2026-10-07): the optional groupBy CITY lists cities instead of place texts; absent or AREA is the list of before.
  place_level:=coalesce(r->>'groupBy','AREA'); fold_prefix:=public.discovery_fold_v1(prefix_text);
  facet_area:=r->'facetArea';
  scope:=case when facet_area='null'::jsonb then '{"kind":"ALL"}'::jsonb else jsonb_build_object('kind','AREA','bounds',facet_area) end;
 else raise exception 'P6_MODE_NOT_IMPLEMENTED' using errcode='22023'; end if;
 if jsonb_typeof(f) is distinct from 'object' or f-array['text','price','where','places','when','dates','place','forMe','minBudgetRsd']<>'{}'
   or not(f?&array['text','price','where','places','when','dates','place'])
   or (f?'forMe' and jsonb_typeof(f->'forMe') is distinct from 'boolean')
   or jsonb_typeof(f->'text')<>'string' or octet_length(f->>'text')>16000
   or coalesce(f->>'price','') not in ('all','MY_PRICE','OFFERS') or coalesce(f->>'where','') not in ('any','onsite','remote')
   or coalesce(f->>'when','') not in ('any','today','tomorrow','week','weekend','next7')
   or jsonb_typeof(f->'places')<>'number' or (f->>'places')::numeric<>trunc((f->>'places')::numeric)
   or (f->>'places')::numeric not between 1 and 10 then raise exception 'P6_INVALID_FILTER' using errcode='22023'; end if;
 -- R05: an optional minimum filters the STATED RSD number; it never divides
 -- by people or converts TOTAL/PER_PERSON/HOURLY. OFFERS remain in all mode.
 if f?'minBudgetRsd' then
  if jsonb_typeof(f->'minBudgetRsd') is distinct from 'number' or f->>'price' not in ('all','MY_PRICE')
  then raise exception 'P6_INVALID_FILTER' using errcode='22023'; end if;
  if (f->>'minBudgetRsd')::numeric<>trunc((f->>'minBudgetRsd')::numeric)
    or (f->>'minBudgetRsd')::numeric not between 1 and 2147483647
  then raise exception 'P6_INVALID_FILTER' using errcode='22023'; end if;
  min_budget_rsd:=(f->>'minBudgetRsd')::integer;
 end if;
 -- DISCOVERY-ZAMENE (owner 2026-10-07): the optional "forMe" key narrows PAGE, MAP, PLACES and their counts to the
 -- caller's "Odgovara mi" (private.worker_need_match_v1: kind of work + area + time), the same rule as the
 -- notifications. Absent or false keeps the request, its filterKey and the response exactly as before.
 for_me:=coalesce((f->>'forMe')::boolean,false);
 if for_me then
  for_me_doc:=public.discovery_for_me_state_v1();
  if for_me_doc->>'state' is distinct from 'ACTIVE' then
   raise exception 'P6_FOR_ME_PROFILE_REQUIRED' using errcode='22023',detail=coalesce(for_me_doc->>'state','MISSING');
  end if;
  -- Load 09.12: a task can match only below a service the caller confirmed, so the matcher is asked only about those.
  for_me_cats:=public.discovery_for_me_categories_v1();
  -- R05: the existing matcher owns saved work areas, remote handoff and time.
  -- A legacy profile-circle prefilter would discard valid distant saved areas.
 end if;
 query_text:=lower(public.p6_discovery_trim(f->>'text') collate pg_catalog."sr-Latn-RS-x-icu");
 price:=f->>'price'; location_mode:=f->>'where'; people:=(f->>'places')::integer; when_mode:=f->>'when';
 if f->'dates'<>'null'::jsonb then
  if jsonb_typeof(f->'dates')<>'object' or (f->'dates')-array['from','to']<>'{}'
    or not public.p6_discovery_civil(f#>>'{dates,from}') or not public.p6_discovery_civil(f#>>'{dates,to}')
    or f#>>'{dates,from}'>f#>>'{dates,to}' then raise exception 'P6_INVALID_FILTER' using errcode='22023'; end if;
  range_from:=f#>>'{dates,from}'; range_to:=f#>>'{dates,to}'; when_mode:='any';
 end if;
 if f->'place'<>'null'::jsonb then
  if jsonb_typeof(f->'place')<>'string' or octet_length(f->>'place')>16000 then raise exception 'P6_INVALID_FILTER' using errcode='22023'; end if;
  locality:=nullif(public.p6_discovery_key(f->>'place'),'');
 end if;
 if request_mode='PLACES' then query_text:=''; locality:=null; end if;
 if location_mode='remote' then
  locality:=null;
  if request_mode<>'MAP' then scope:='{"kind":"ALL"}'; facet_area:='null'::jsonb; end if;
 end if;
 -- DISCOVERY-GRAD (owner 2026-10-07): words and places are FOUND through discovery_fold_v1 (Serbian letters and case do not
 -- matter); what the request binds (filterKey, anchors, cursors) and every text that is shown stay exactly as before.
 fold_text:=public.discovery_fold_v1(query_text); fold_place:=public.discovery_fold_v1(locality);
 f:=jsonb_build_object('text',query_text,'price',price,'where',location_mode,'places',people,'when',when_mode,
   'dates',case when range_from is null then null else jsonb_build_object('from',range_from,'to',range_to) end,'place',locality);
 if for_me then f:=f||jsonb_build_object('forMe',true,'forMeAccountId',auth.uid()); end if;
 if min_budget_rsd is not null then f:=f||jsonb_build_object('minBudgetRsd',min_budget_rsd); end if;
 -- PLACES binds its prefix/area too; the documented count/text/key cursor
 -- cannot be reused under another facet context without a fresh anchor.
 filter_key:=md5(case when request_mode='PLACES' then (jsonb_build_object('filter',f,'prefix',prefix_text,'facetArea',facet_area)
   ||case when place_level='CITY' then '{"groupBy":"CITY"}'::jsonb else '{}'::jsonb end)::text else f::text end);
 if request_mode in ('PAGE','MAP','PLACES') then
  if r->'anchor'='null'::jsonb then
   if request_mode<>'MAP' and r->'after'<>'null'::jsonb then raise exception 'P6_INVALID_CURSOR' using errcode='22023'; end if;
   time_at:=now_at; through_at:=now_at; expires_at:=now_at+interval '30 minutes';
  else
   a:=r->'anchor';
   if jsonb_typeof(a)<>'object' or a-array['version','filterKey','timeAt','publishedThrough','expiresAt']<>'{}'
     or not(a?&array['version','filterKey','timeAt','publishedThrough','expiresAt'])
     or a->>'version' is distinct from 'DISCOVERY_V1' or a->>'filterKey' is distinct from filter_key
     or coalesce(a->>'timeAt','')!~iso_pattern or coalesce(a->>'publishedThrough','')!~iso_pattern or coalesce(a->>'expiresAt','')!~iso_pattern
     then raise exception 'P6_INVALID_ANCHOR' using errcode='22023'; end if;
   time_at:=(a->>'timeAt')::timestamptz; through_at:=(a->>'publishedThrough')::timestamptz; expires_at:=(a->>'expiresAt')::timestamptz;
   if not isfinite(time_at) or time_at>now_at or through_at<>time_at or expires_at<>time_at+interval '30 minutes' then raise exception 'P6_INVALID_ANCHOR' using errcode='22023'; end if;
   if expires_at<=now_at then raise exception 'P6_ANCHOR_EXPIRED' using errcode='22023'; end if;
  end if;
 end if;
 if jsonb_typeof(scope) is distinct from 'object' then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
 scope_mode:=scope->>'kind';
 if scope_mode='ALL' then
  if scope-array['kind']<>'{}' then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
 elsif scope_mode='AREA' then
  if scope-array['kind','bounds']<>'{}' or jsonb_typeof(scope->'bounds') is distinct from 'array' or jsonb_array_length(scope->'bounds')<>4
    or exists(select 1 from jsonb_array_elements(scope->'bounds') x where jsonb_typeof(x)<>'number') then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
  west:=(scope#>>'{bounds,0}')::numeric; south:=(scope#>>'{bounds,1}')::numeric; east:=(scope#>>'{bounds,2}')::numeric; north:=(scope#>>'{bounds,3}')::numeric;
  if abs(west)>180 or abs(east)>180 or south< -90 or north>90 or south>north then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
  scope:=jsonb_build_object('kind',scope_mode,'bounds',jsonb_build_array(west::double precision,south::double precision,east::double precision,north::double precision));
 elsif scope_mode in ('POINT_LIST','POINT_MEMBERS') then
  if scope-array['kind','point']<>'{}' or jsonb_typeof(scope->'point') is distinct from 'object' or (scope->'point')-array['lat','lng']<>'{}'
    or jsonb_typeof(scope#>'{point,lat}') is distinct from 'number' or jsonb_typeof(scope#>'{point,lng}') is distinct from 'number' then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
  point_lat:=(scope#>>'{point,lat}')::numeric; point_lng:=(scope#>>'{point,lng}')::numeric;
  if abs(point_lat)>90 or abs(point_lng)>180 or point_lat*500<>round(point_lat*500) or point_lng*500<>round(point_lng*500) then raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
  scope:=jsonb_build_object('kind',scope_mode,'point',jsonb_build_object('lat',point_lat::double precision,'lng',point_lng::double precision));
 else raise exception 'P6_INVALID_SCOPE' using errcode='22023'; end if;
 scope_key:=md5(jsonb_build_object('filterKey',filter_key,'scope',scope,'timeAt',to_char(time_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'))::text);
 cursor_doc:=r->'after';
 if request_mode='PAGE' and cursor_doc<>'null'::jsonb then
  if jsonb_typeof(cursor_doc)<>'object' or cursor_doc-array['scopeKey','section','sortAt','id']<>'{}'
    or not(cursor_doc?&array['scopeKey','section','sortAt','id']) or cursor_doc->>'scopeKey' is distinct from scope_key
    or cursor_doc->'section' not in ('0'::jsonb,'1'::jsonb) or coalesce(cursor_doc->>'sortAt','')!~iso_pattern
    or coalesce(cursor_doc->>'id','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    then raise exception 'P6_INVALID_CURSOR' using errcode='22023'; end if;
  before_at:=(cursor_doc->>'sortAt')::timestamptz; before_id:=(cursor_doc->>'id')::uuid; before_section:=(cursor_doc->>'section')::integer;
  if before_at>through_at or (scope_mode in ('ALL','POINT_MEMBERS') and before_section<>0) then raise exception 'P6_INVALID_CURSOR' using errcode='22023'; end if;
 end if;
 if request_mode='PLACES' and cursor_doc<>'null'::jsonb then
  if jsonb_typeof(cursor_doc) is distinct from 'object' or cursor_doc-array['count','text','key']<>'{}'
    or not(cursor_doc?&array['count','text','key']) or jsonb_typeof(cursor_doc->'count') is distinct from 'number'
    or (cursor_doc->>'count')::numeric<>trunc((cursor_doc->>'count')::numeric)
    or (cursor_doc->>'count')::numeric not between 1 and 9007199254740991
    or jsonb_typeof(cursor_doc->'text') is distinct from 'string' or length(cursor_doc->>'text') not between 1 and 500
    or jsonb_typeof(cursor_doc->'key') is distinct from 'string' or length(cursor_doc->>'key') not between 1 and 500
    or public.p6_discovery_key(cursor_doc->>'text') is distinct from cursor_doc->>'key'
    then raise exception 'P6_INVALID_CURSOR' using errcode='22023'; end if;
  before_count:=(cursor_doc->>'count')::bigint; before_text:=cursor_doc->>'text'; before_key:=cursor_doc->>'key';
 end if;
 if request_mode='MAP' then
  -- World-anchored grid covers the whole box; never truncate the first N pins.
  loop
   grid_cells:=power(2::numeric,grid);
   grid_w:=least(grid_cells-1,floor((west+180)/360*grid_cells));
   grid_e:=least(grid_cells-1,floor((east+180)/360*grid_cells));
   grid_s:=least(grid_cells-1,floor((south+90)/180*grid_cells));
   grid_n:=least(grid_cells-1,floor((north+90)/180*grid_cells));
   grid_width:=case when west<=east then grid_e-grid_w+1 else least(grid_cells,grid_cells-grid_w+grid_e+1) end;
   exit when grid_width*(grid_n-grid_s+1)<=256;
   grid:=grid-1;
   if grid<1 then raise exception 'P6_GRID_BOUND_FAILED'; end if;
  end loop;
 end if;
 if request_mode='PLACES' then
  with place_base as materialized (
   select n.id,n.published_at,n.execution_location_mode,n.approximate_city,n.approximate_area,
    n.approximate_lat,n.approximate_lng,n.required_slots,n.mode,n.schedule_kind,n.starts_at,n.ends_at,n.task_timezone,
    case when when_mode='any' and range_from is null then null::text[]
      else public.p6_discovery_days(n.schedule_kind,n.starts_at,n.ends_at,n.task_timezone,time_at) end as days,
    case when n.execution_location_mode='REMOTE' or n.approximate_lat is null or n.approximate_lng is null then false else true end as has_point,
    (time_at at time zone coalesce(n.task_timezone,'UTC'))::date as today
   from public.needs n
   where n.status in ('PUBLISHED','SELECTION') and n.published_at is not null
    and n.remaining_search_closed_at is null and n.published_at<=through_at
    and public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,time_at)
    and (price='all' or n.mode=price)
    and (min_budget_rsd is null or n.mode='OFFERS' or (n.mode='MY_PRICE' and n.requester_price_rsd>=min_budget_rsd))
    and (location_mode='any' or location_mode='remote' and (n.execution_location_mode='REMOTE' OR public.discovery_remote_admitted_v1(n.id))
      or location_mode='onsite' and n.execution_location_mode is not null and n.execution_location_mode<>'REMOTE')
    and (people=1 or greatest(0,coalesce(nullif(n.required_slots,0),1)
      -coalesce(public.covered_slots(jsonb_populate_record(null::public.needs,jsonb_build_object('id',n.id))),0))>=people)
    and (not for_me or (for_me_cats is null or n.category_id=any(for_me_cats)) and public.discovery_for_me_v1(n.id))
  ), place_wanted as materialized (
   select b.*,case when range_from is not null then array[range_from,range_to] else case when_mode
    when 'today' then array[today::text,today::text]
    when 'tomorrow' then array[(today+1)::text,(today+1)::text]
    when 'week' then array[today::text,(today+7-extract(isodow from today)::integer)::text]
    when 'next7' then array[today::text,(today+6)::text]
    when 'weekend' then array[(today+greatest(0,6-extract(isodow from today)::integer))::text,
                              (today+7-extract(isodow from today)::integer)::text]
    else null end end as wanted,
    case when scope_mode='ALL' then true when not has_point then false else
      approximate_lat between south and north and
      (west<=east and approximate_lng between west and east or west>east and (approximate_lng>=west or approximate_lng<=east))
    end as in_area
   from place_base b
  ), place_qualified as materialized (
   select w.*,(wanted is null or days[1]<=wanted[2] and days[2]>=wanted[1]) is true as time_ok
   from place_wanted w
  ), facet_raw_counts as materialized (
   select approximate_area,approximate_city,count(*)::bigint as raw_count
   from place_qualified
   where time_ok and execution_location_mode is distinct from 'REMOTE'
   group by approximate_area,approximate_city
  ), facet_raw_representatives as materialized (
   select distinct on(approximate_area,approximate_city)
    approximate_area,approximate_city,published_at,id
   from place_qualified
   where time_ok and execution_location_mode is distinct from 'REMOTE'
   order by approximate_area,approximate_city,published_at desc,id desc
  ), facet_raw as materialized (
   select c.approximate_area,c.approximate_city,c.raw_count,r.published_at,r.id,
    public.p6_discovery_area(c.approximate_area,c.approximate_city,false) as area_text
   from facet_raw_counts c join facet_raw_representatives r using(approximate_area,approximate_city)
  ), facet_keys as materialized (
   -- DISCOVERY-GRAD: a row is a place text (AREA, as before) or, with groupBy CITY, the task's city: approximate_city, and
   -- for a task that names no city the last part of its place text after a comma. The key stays p6_discovery_key(text).
   select public.p6_discovery_key(p.shown) as key,p.shown as text,public.p6_discovery_key(area_text) as area_key,raw_count,id,published_at
   from facet_raw cross join lateral (select case when place_level='CITY' then coalesce(public.p6_discovery_unquote(approximate_city),
     nullif(public.p6_discovery_trim(substring(area_text from '[^,]*$')),''),area_text) else area_text end as shown) p
  ), facet_members as materialized (
   -- One row per place as people find it: texts that differ only by Serbian letters or case are one place (discovery_fold_v1).
   select k.key,k.text,k.raw_count,k.id,k.published_at,public.discovery_fold_v1(k.key) as fold_key from facet_keys k
   where k.area_key not in ('na daljinu','lokacija nije navedena')
    and (prefix_text='' or strpos(public.discovery_fold_v1(k.key),fold_prefix)>0)
  ), facet_representatives as materialized (
   select distinct on(fold_key) fold_key,key,text from facet_members order by fold_key,published_at desc,id desc
  ), facet_counts as materialized (
   select fold_key,sum(raw_count)::bigint as count from facet_members group by fold_key
  ), facets as materialized (
   select r.key,r.text,c.count from facet_counts c join facet_representatives r using(fold_key)
  ), facet_page as materialized (
   select * from facets
   where before_count is null or count<before_count or count=before_count and
    (text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C")>
    (before_text collate pg_catalog."sr-Latn-RS-x-icu",before_key collate pg_catalog."C")
   order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C"
   limit page_limit+1
  ), facet_shown as materialized (
   select * from facet_page
   order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C"
   limit page_limit
  )
  select jsonb_build_object(
   'version','DISCOVERY_V1','mode','PLACES','asOf',now_at,'filterKey',filter_key,
   'anchor',jsonb_build_object('version','DISCOVERY_V1','filterKey',filter_key,
    'timeAt',to_char(time_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'publishedThrough',to_char(through_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'expiresAt',to_char(expires_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')),
   'items',coalesce((select jsonb_agg(jsonb_build_object('key',key,'text',text,'count',count)
     order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C") from facet_shown),'[]'::jsonb),
   'hasMore',(select count(*)>page_limit from facet_page),
   'nextCursor',case when (select count(*)>page_limit from facet_page) then
    (select jsonb_build_object('count',count,'text',text,'key',key) from facet_shown
     order by count,text collate pg_catalog."sr-Latn-RS-x-icu" desc,key collate pg_catalog."C" desc limit 1)
    else null end,
   'counts',jsonb_build_object('kind','exact_live','observedAt',now_at,
    'everywhere',(select count(*) from place_qualified where time_ok),
    'inArea',case when scope_mode='ALL' then null else
      (select count(*) from place_qualified where time_ok and has_point and in_area) end)
  ) into result;
  if exists(select 1 from jsonb_array_elements(result->'items') x
    where length(x->>'text')>500 or length(x->>'key')>500)
   then raise exception 'P6_PLACE_LABEL_TOO_LONG' using errcode='22023'; end if;
  return result;
 end if;
 with unfiltered as not materialized (
  select n.execution_location_mode,n.mode,n.schedule_kind,n.starts_at,n.ends_at,n.task_timezone
  from public.needs n where n.status in ('PUBLISHED','SELECTION') and n.published_at is not null and n.remaining_search_closed_at is null
   and (request_mode='EXACT_PUBLIC' and n.id=need_id or request_mode in ('PAGE','MAP','PLACES') and n.published_at<=through_at and public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,time_at))
 ), base as materialized (
  select n.id,n.revision,n.published_at,n.title,n.category,n.status,n.schedule_kind,n.starts_at,n.ends_at,n.execution_location_mode,
   n.task_country_code,n.task_timezone,n.verified_identity_required,n.approximate_city,n.approximate_area,n.approximate_lat,n.approximate_lng,
   n.required_slots,n.required_skills,n.required_tools,n.required_vehicles,n.required_licenses,n.minimum_experience_years,n.mode,
   n.requester_price_rsd,n.price_basis,n.requester_profile_id,n.category_id,
   case when people>1 then public.covered_slots(jsonb_populate_record(null::public.needs,jsonb_build_object('id',n.id))) else null::integer end as covered_now,
   case when when_mode='any' and range_from is null then null::text[] else public.p6_discovery_days(n.schedule_kind,n.starts_at,n.ends_at,n.task_timezone,time_at) end as days,
   case when request_mode='PLACES'
     or query_text<>''
    then public.p6_discovery_area(n.approximate_area,n.approximate_city,n.execution_location_mode='REMOTE')
    else null::text end as area_text,
   case when n.execution_location_mode='REMOTE' or n.approximate_lat is null or n.approximate_lng is null then false else true end as has_point,
   (time_at at time zone coalesce(n.task_timezone,'UTC'))::date as today
  from public.needs n where n.status in ('PUBLISHED','SELECTION') and n.published_at is not null and n.remaining_search_closed_at is null
   and (request_mode='EXACT_PUBLIC' and n.id=need_id or request_mode in ('PAGE','MAP','PLACES') and n.published_at<=through_at and public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,time_at))
   and (price='all' or n.mode=price)
   and (min_budget_rsd is null or n.mode='OFFERS' or (n.mode='MY_PRICE' and n.requester_price_rsd>=min_budget_rsd))
   and (location_mode='any' or location_mode='remote' and (n.execution_location_mode='REMOTE' OR public.discovery_remote_admitted_v1(n.id))
     or location_mode='onsite' and n.execution_location_mode is not null and n.execution_location_mode<>'REMOTE')
 ), place_keys as materialized (
  -- DISCOVERY-GRAD (owner 2026-10-07): a place is the task's whole place text OR its city (approximate_city; for a task that
  -- names no city, the last part of its place text after a comma), both compared through discovery_fold_v1. Decided once per
  -- distinct (area, city) text of the rows base read (never once per task, never a second read of the tasks); a task then only
  -- looks up its key (length-prefixed, so no two texts share one). OFFSET 0 fences: the test would otherwise be pushed below the
  -- GROUP BY (it reads only grouping columns) and the place text repeated per use. A remote task and a task without a place text
  -- never match a place; a task without a point but with a city does. Both columns are NOT NULL (default ''); coalesce only guards.
  select length(p.place_area)::text||':'||p.place_area||p.place_city as place_key from (
    select coalesce(b.approximate_area,'') as place_area,coalesce(b.approximate_city,'') as place_city from base b
    where locality is not null and b.execution_location_mode is distinct from 'REMOTE' group by 1,2 offset 0) p
   cross join lateral (select public.p6_discovery_area(p.place_area,p.place_city,false) as label offset 0) l
  where public.p6_discovery_key(l.label) not in ('na daljinu','lokacija nije navedena')
   and (public.discovery_fold_v1(public.p6_discovery_key(l.label))=fold_place
    or public.discovery_fold_v1(public.p6_discovery_key(coalesce(public.p6_discovery_unquote(p.place_city),
      nullif(public.p6_discovery_trim(substring(l.label from '[^,]*$')),''),l.label)))=fold_place)
 ), shared as materialized (
  select b.*,case when range_from is not null then array[range_from,range_to] else case when_mode
   when 'today' then array[today::text,today::text] when 'tomorrow' then array[(today+1)::text,(today+1)::text]
   when 'week' then array[today::text,(today+7-extract(isodow from today)::integer)::text]
   when 'next7' then array[today::text,(today+6)::text]
   when 'weekend' then array[(today+greatest(0,6-extract(isodow from today)::integer))::text,(today+7-extract(isodow from today)::integer)::text] else null end end as wanted
  from base b where (price='all' or b.mode=price)
   and (min_budget_rsd is null or b.mode='OFFERS' or (b.mode='MY_PRICE' and b.requester_price_rsd>=min_budget_rsd))
   and (location_mode='any' or location_mode='remote' and (b.execution_location_mode='REMOTE' OR public.discovery_remote_admitted_v1(b.id))
     or location_mode='onsite' and b.execution_location_mode is not null and b.execution_location_mode<>'REMOTE')
   and (people=1 or greatest(0,coalesce(nullif(b.required_slots,0),1)-coalesce(b.covered_now,0))>=people)
   -- DISCOVERY-GRAD: the place (its key among place_keys) and the words, found in the title, the place text and the needed
   -- skills, tools and vehicles through discovery_fold_v1, one fold per task (the title is the start of that text).
   and (locality is null or b.execution_location_mode is distinct from 'REMOTE'
     and length(coalesce(b.approximate_area,''))::text||':'||coalesce(b.approximate_area,'')||coalesce(b.approximate_city,'') in (select place_key from place_keys))
   and (query_text='' or strpos(public.discovery_fold_v1(coalesce(b.title,'')||' '||b.area_text||' '||array_to_string(coalesce(b.required_skills,'{}')||coalesce(b.required_tools,'{}')||coalesce(b.required_vehicles,'{}'),' ')),fold_text)>0)
   and (not for_me or (for_me_cats is null or b.category_id=any(for_me_cats)) and public.discovery_for_me_v1(b.id))
 ), qualified as materialized (
  select s.*,(wanted is null or days[1]<=wanted[2] and days[2]>=wanted[1]) is true as time_ok,
   case when scope_mode='ALL' then true when not has_point then false when scope_mode='AREA' then
    approximate_lat between south and north and (west<=east and approximate_lng between west and east or west>east and (approximate_lng>=west or approximate_lng<=east))
    else approximate_lat=point_lat and approximate_lng=point_lng end as in_area
  from shared s
 ), scoped as materialized (
  select q.*,case when scope_mode in ('AREA','POINT_LIST') and not has_point then 1 else 0 end as section
  from qualified q where in_area or not has_point and scope_mode in ('AREA','POINT_LIST')
 ), page as materialized (
  select * from scoped where request_mode in ('PAGE','EXACT_PUBLIC') and time_ok and (before_id is null or section>before_section or section=before_section and (published_at,id)<(before_at,before_id))
  order by section,published_at desc,id desc limit page_limit+1
 ), shown as materialized (select * from page order by section,published_at desc,id desc limit page_limit),
 shown_covered as materialized (
  select s.*,coalesce(s.covered_now,public.covered_slots(jsonb_populate_record(null::public.needs,jsonb_build_object('id',s.id)))) as projected_covered from shown s
 ), projected as (
  select s.section,s.published_at,s.id,jsonb_build_object(
   'id',s.id,'revision',s.revision,'sortAt',to_char(s.published_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'publishedAt',s.published_at,'title',s.title,'category',s.category,'status',s.status,
   'scheduleKind',s.schedule_kind,'startsAt',s.starts_at,'endsAt',s.ends_at,'executionLocationMode',s.execution_location_mode,
    'executionScopes',CASE WHEN s.execution_location_mode='REMOTE' THEN '["REMOTE"]'::jsonb
      WHEN s.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN CASE WHEN public.discovery_remote_admitted_v1(s.id) THEN '["ON_SITE","REMOTE"]'::jsonb ELSE '["ON_SITE"]'::jsonb END ELSE '[]'::jsonb END,
   'taskCountryCode',s.task_country_code,'taskTimezone',s.task_timezone,'verifiedIdentityRequired',s.verified_identity_required,
   'approximateCity',nullif(btrim(s.approximate_city),''),'approximateArea',nullif(btrim(s.approximate_area),''),
   'pin',case when not s.has_point then null else jsonb_build_object('lat',s.approximate_lat,'lng',s.approximate_lng,'precision','COARSE_1KM') end,
   'requiredSlots',s.required_slots,'coveredSlots',s.projected_covered,'requiredSkills',to_jsonb(s.required_skills),'requiredTools',to_jsonb(s.required_tools),
   'requiredVehicles',to_jsonb(s.required_vehicles),'requiredLicenses',to_jsonb(s.required_licenses),'minimumExperienceYears',s.minimum_experience_years,
   'priceMode',s.mode,'requesterPriceRsd',s.requester_price_rsd,'priceBasis',s.price_basis,'requesterProfileId',s.requester_profile_id,
   'responseDeadline',null,'acceptsApplications',s.required_slots>s.projected_covered,
   'publicTopology',(select g.public_topology from public.need_geography g where g.need_id=s.id),
   'criticalConditions',(select to_jsonb(d.critical_conditions) from public.need_requirement_details d where d.need_id=s.id)) as item from shown_covered s
 ), map_points as materialized (
  select q.id,q.published_at,q.approximate_lat as lat,q.approximate_lng as lng,
   least(grid_cells-1,floor((q.approximate_lng+180)/360*grid_cells)) as gx,
   least(grid_cells-1,floor((q.approximate_lat+90)/180*grid_cells)) as gy
  from qualified q where request_mode='MAP' and time_ok and has_point and in_area
 ), map_representatives as materialized (
  select distinct on(gx,gy) gx,gy,id,lat,lng from map_points order by gx,gy,published_at desc,id desc
 ), map_groups as (
  select gx,gy,count(*) as tasks,count(distinct (lat,lng)) as points,
   min(lng) as left_edge,min(lat) as bottom_edge,max(lng) as right_edge,max(lat) as top_edge
  from map_points group by gx,gy
 ), map_buckets as (
  select g.gx,g.gy,
   case when g.tasks=1 then jsonb_build_object('kind','TASK','key','task:'||m.id,'point',jsonb_build_object('lat',m.lat,'lng',m.lng),'taskId',m.id)
    when g.points=1 then jsonb_build_object('kind','PLACE','key','place:'||m.lat||':'||m.lng,'point',jsonb_build_object('lat',m.lat,'lng',m.lng),'taskCount',g.tasks)
    else jsonb_build_object('kind','CLUSTER','key','cluster:'||grid||':'||g.gx||':'||g.gy,'point',jsonb_build_object('lat',m.lat,'lng',m.lng),
      'taskCount',g.tasks,'distinctPointCount',g.points,'memberBounds',jsonb_build_array(g.left_edge,g.bottom_edge,g.right_edge,g.top_edge)) end as bucket
  from map_groups g join map_representatives m using(gx,gy)
 ), facet_keys as materialized (
  select public.p6_discovery_key(area_text) as key,area_text as text,id,published_at
  from qualified where request_mode='PLACES' and time_ok and execution_location_mode is distinct from 'REMOTE'
 ), facet_members as materialized (
  select * from facet_keys where key not in ('na daljinu','lokacija nije navedena') and (prefix_text='' or strpos(key,prefix_text)>0)
 ), facet_representatives as materialized (
  select distinct on(key) key,text from facet_members order by key,published_at desc,id desc
 ), facet_counts as (select key,count(*) as count from facet_members group by key), facets as (
  select c.key,r.text,c.count from facet_counts c join facet_representatives r using(key)
 ), facet_page as materialized (
  select * from facets where before_count is null or count<before_count or count=before_count and
   (text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C")>(before_text collate pg_catalog."sr-Latn-RS-x-icu",before_key collate pg_catalog."C")
  order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C" limit page_limit+1
 ), facet_shown as (
  select * from facet_page order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C" limit page_limit
 ) select case when request_mode='MAP' then jsonb_build_object(
  'version','DISCOVERY_V1','mode','MAP','asOf',now_at,'filterKey',filter_key,
  'anchor',jsonb_build_object('version','DISCOVERY_V1','filterKey',filter_key,'timeAt',to_char(time_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'publishedThrough',to_char(through_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'expiresAt',to_char(expires_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')),
  'coverageBounds',scope->'bounds','effectiveGrid',grid,
  'wholeBounds',(select case when count(*)=0 then null else jsonb_build_array(min(approximate_lng),min(approximate_lat),max(approximate_lng),max(approximate_lat)) end from qualified where time_ok and has_point),
  'buckets',coalesce((select jsonb_agg(bucket order by gx,gy) from map_buckets),'[]'::jsonb),
  'counts',jsonb_build_object('kind','exact_live','observedAt',now_at,'mapped',(select count(*) from qualified where time_ok),
   'withoutPoint',(select count(*) from qualified where time_ok and not has_point)))
 when request_mode='PLACES' then jsonb_build_object(
  'version','DISCOVERY_V1','mode','PLACES','asOf',now_at,'filterKey',filter_key,
  'anchor',jsonb_build_object('version','DISCOVERY_V1','filterKey',filter_key,'timeAt',to_char(time_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'publishedThrough',to_char(through_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'expiresAt',to_char(expires_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')),
  'items',coalesce((select jsonb_agg(jsonb_build_object('key',key,'text',text,'count',count) order by count desc,text collate pg_catalog."sr-Latn-RS-x-icu",key collate pg_catalog."C") from facet_shown),'[]'::jsonb),
  'hasMore',(select count(*)>page_limit from facet_page),
  'nextCursor',case when (select count(*)>page_limit from facet_page) then
   (select jsonb_build_object('count',count,'text',text,'key',key) from facet_shown
    order by count,text collate pg_catalog."sr-Latn-RS-x-icu" desc,key collate pg_catalog."C" desc limit 1) else null end,
  'counts',jsonb_build_object('kind','exact_live','observedAt',now_at,'everywhere',(select count(*) from qualified where time_ok),
   'inArea',case when scope_mode='ALL' then null else (select count(*) from qualified where time_ok and has_point and in_area) end))
 else jsonb_build_object('version','DISCOVERY_V1','mode',request_mode,'asOf',now_at,'filterKey',filter_key,
  'anchor',jsonb_build_object('version','DISCOVERY_V1','filterKey',filter_key,'timeAt',to_char(time_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
   'publishedThrough',to_char(through_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'expiresAt',to_char(expires_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"')),
  'items',coalesce((select jsonb_agg(item order by section,published_at desc,id desc) from projected),'[]'::jsonb),
  'hasMore',(select count(*)>page_limit from page),
  'nextCursor',case when (select count(*)>page_limit from page) then (select jsonb_build_object('scopeKey',scope_key,'section',section,
   'sortAt',to_char(published_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'id',id) from shown order by section desc,published_at,id limit 1) else null end,
  'counts',jsonb_build_object('kind','exact_live','observedAt',now_at,
   'mapped',case when scope_mode='POINT_MEMBERS' then (select count(*) from scoped where time_ok) else (select count(*) from qualified where time_ok) end,
   'listed',(select count(*) from scoped where time_ok),'inArea',(select count(*) from scoped where time_ok and in_area),
   'withoutPoint',(select count(*) from scoped where time_ok and section=1),
   'undated',(select count(*) from scoped where wanted is not null and days is null)),
  'availability',case when price='all' and min_budget_rsd is null and location_mode='any'
   then jsonb_build_object('hasKnownWorkMode',exists(select 1 from base where execution_location_mode is not null),
   'hasKnownSchedule',case when when_mode='any' and range_from is null
    then exists(select 1 from unfiltered where public.p6_discovery_days(schedule_kind,starts_at,ends_at,task_timezone,time_at) is not null)
    else exists(select 1 from base where days is not null) end,'priceModes',(select coalesce(jsonb_agg(mode order by mode),'[]') from (select distinct mode from base) modes))
   else jsonb_build_object('hasKnownWorkMode',exists(select 1 from unfiltered where execution_location_mode is not null),
   'hasKnownSchedule',exists(select 1 from unfiltered where (case when request_mode in ('MAP','PLACES') and when_mode='any' and range_from is null then null::text[]
     else public.p6_discovery_days(schedule_kind,starts_at,ends_at,task_timezone,time_at) end) is not null),
   'priceModes',(select coalesce(jsonb_agg(mode order by mode),'[]') from (select distinct mode from unfiltered) modes)) end) end into result;
 if request_mode='EXACT_PUBLIC' then return result-array['anchor','filterKey','counts','availability']; end if;
 if request_mode='MAP' and jsonb_array_length(result->'buckets')>256 then raise exception 'P6_MAP_BOUND_FAILED'; end if;
 if request_mode='PLACES' and exists(select 1 from jsonb_array_elements(result->'items') x
   where length(x->>'text')>500 or length(x->>'key')>500) then raise exception 'P6_PLACE_LABEL_TOO_LONG' using errcode='22023'; end if;
 return result;
exception when invalid_text_representation or datetime_field_overflow or invalid_datetime_format or numeric_value_out_of_range then
 raise exception 'P6_INVALID_REQUEST' using errcode='22023';
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_dispatch_account_closure_action_service(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;a private.closure_actions_v5;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then perform private.closure_erasure_assert_current_v5(e);else perform private.closure_assert_current_v5(e);end if;
 select * into a from private.closure_actions_v5 where id=p_action_id and generation=e.generation and account_id=p_account_id;
 if not found or p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'CLOSURE_ATTEMPT_STALE' using errcode='PT409';end if;
 if a.state<>'PENDING' then return jsonb_build_object('admitted',false,'action',private.closure_action_document_v5(a,e));end if;
 if a.kind='STORAGE_DELETE' and a.bucket='profile-media' and private.closure_erasure_media_protected_v5(p_account_id,a.object_path) then raise exception 'CLOSURE_SCOPED_EXCEPTION' using errcode='55000';end if;
 if a.kind in('RELATIONAL_REDACT','AUTH_IDENTITY_ERASE') and exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED') then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
 if a.kind='AUTH_IDENTITY_ERASE' then
  if exists(select 1 from storage.objects where owner_id=p_account_id::text or split_part(name,'/',1)=p_account_id::text) then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
  if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and (
   cardinality(private.closure_erasure_exceptions_v5(p_account_id))>0
   or not exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='RELATIONAL_REDACT' and state='VERIFIED')
   or exists(select 1 from private.closure_redaction_steps_v5 where generation=e.generation and state<>'VERIFIED')) then raise exception 'CLOSURE_RELATIONAL_NOT_CLEAN' using errcode='55000';end if;
 end if;
 update private.closure_actions_v5 set state='DISPATCHED',dispatched_at=clock_timestamp() where id=a.id returning * into a;
 return jsonb_build_object('admitted',true,'action',private.closure_action_document_v5(a,e));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_dispatch_media_upload_service(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found or p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'MEDIA_ATTEMPT_STALE' using errcode='PT409'; end if;
 if a.state<>'STAGED' or a.dispatch_state<>'NOT_DISPATCHED' then return false; end if;
 update private.owned_media_assets set dispatch_state='DISPATCHING' where id=a.id;
 return true;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_dispatch_qa_classification_service(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.qa_ai_commands;src jsonb;
begin
 if p_account_id is null or p_need_id is null or p_client_request_id is null or p_attempt_id is null then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('v5-qa:'||p_account_id::text||':'||p_client_request_id::text,0));
 select * into c from private.qa_ai_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or c.need_id<>p_need_id or c.attempt_id is distinct from p_attempt_id or c.state<>'PROCESSING' or c.provider_dispatched or c.lease_expires_at<=clock_timestamp() then return false;end if;
 perform private.qa_ai_assert_actor(c.account_id,c.need_id,c.need_revision,c.question_id,c.command_type);
 src:=private.qa_ai_source(c.need_id,c.need_revision,c.question_id);
 if src->>'sourceHash' is distinct from c.source_hash then update private.qa_ai_commands set state='STALE',updated_at=clock_timestamp() where id=c.id;return false;end if;
 update private.qa_ai_commands set provider_dispatched=true,updated_at=clock_timestamp() where id=c.id;return true;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_dispatch_worker_ai_turn_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; t private.worker_ai_turns; parent_open boolean;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_assert_open(p_account_id);
 if p_client_request_id is null or p_attempt_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||p_account_id::text||p_client_request_id::text,0));
 select * into s from private.worker_ai_sessions where account_id=p_account_id and conversation_id=p_conversation_id for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and account_id=p_account_id and purpose='PROFILE' and status='OPEN' for update;parent_open:=found;
 select * into t from private.worker_ai_turns where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or t.conversation_id is distinct from p_conversation_id or t.attempt_id is distinct from p_attempt_id then raise exception 'WORKER_AI_DENIED' using errcode='42501';end if;
 if t.state<>'PROCESSING' or t.provider_dispatched or t.cancelled_at is not null or t.lease_expires_at<=clock_timestamp()
 or t.source_revision<>s.revision or not parent_open or s.safety not in('ALLOW','CLARIFY') or s.base_hash is distinct from private.worker_ai_source_hash(p_account_id)
 then return jsonb_build_object('dispatched',false,'turn',private.worker_ai_turn_document(t.turn_id));end if;
 update private.worker_ai_turns set provider_dispatched=true where turn_id=t.turn_id;
 return jsonb_build_object('dispatched',true,'turn',private.worker_ai_turn_document(t.turn_id));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_execute_retention_job(p_job_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if coalesce(auth.role(),'')<>'service_role' then raise exception 'TRUSTED_SERVER_REQUIRED' using errcode='42501';end if;
 return private.execute_retention_job(p_job_id,p_attempt_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_fail_data_export(p_receipt_id uuid, p_attempt_id uuid, p_failure_code text, p_retryable boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; retry boolean; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_failure_code is null or p_failure_code not in ('EXPORT_STORAGE_UNAVAILABLE','EXPORT_UPLOAD_FAILED','EXPORT_VERIFY_FAILED','EXPORT_WORKER_FAILED') or p_retryable is null then raise exception 'EXPORT_FAILURE_CODE_INVALID' using errcode='22023'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=p_attempt_id and receipt_id=r.id for update;
 if not found or r.active_export_attempt_id is distinct from a.id or r.export_revoked_at is not null or r.status<>'PROCESSING' or a.lease_until<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 retry:=p_retryable and r.export_attempt_count<5;
 update private.data_export_artifacts set cleanup_not_before=greatest(lease_until,v_now),download_grant_id=null,download_grant_expires_at=null where id=a.id;
 update public.data_export_requests set status=case when retry then 'REQUESTED' else 'FAILED' end,completed_at=case when retry then null else v_now end,
 failure_code=case when retry then null else p_failure_code end,export_next_attempt_at=case when retry then v_now+make_interval(secs=>30*r.export_attempt_count) else null end,updated_at=v_now where id=r.id;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_ATTEMPT_FAILED','SYSTEM',r.id,null,jsonb_build_object('attempt',a.attempt_number,'code',p_failure_code,'retryScheduled',retry));
 return jsonb_build_object('receiptId',r.id,'status',case when retry then 'REQUESTED' else 'FAILED' end,'retryScheduled',retry);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_fail_media_upload_service(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'MEDIA_ATTEMPT_STALE' using errcode='PT409'; end if;
 if a.state='PROCESSING' then update private.owned_media_assets set state='FAILED',selected=false where id=a.id returning * into a; end if;
 return private.media_asset_document(a);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_fail_qa_classification_service(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.qa_ai_commands;
begin
 if p_account_id is null or p_need_id is null or p_client_request_id is null or p_attempt_id is null then
  raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('v5-qa:'||p_account_id::text||':'||p_client_request_id::text,0));
 select * into c from private.qa_ai_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if not found or c.need_id<>p_need_id or c.attempt_id is distinct from p_attempt_id then
  raise exception 'QA_CLASSIFICATION_NOT_FOUND' using errcode='42501';end if;
 if c.state<>'PROCESSING' then return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);end if;
 -- Honor retained canonical writers as well; never claim cancellation over an
 -- existing receipt. The owned client reads that receipt before classification.
 perform pg_advisory_xact_lock(hashtextextended(p_account_id::text||E'\n'||p_client_request_id::text,
  case when c.command_type='ASK' then 4412 else 4413 end));
 if exists(select 1 from private.preselection_qa_commands where actor_account_id=p_account_id and request_id=p_client_request_id) then
  return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);end if;
 -- Reuse the existing technical cancellation state (also used by the sweep).
 -- No policy decision, refund, lease refresh or repeat provider dispatch.
 update private.qa_ai_commands set state='CANCELLED',safe_reason_codes=array['QA_PROCESSING_FAILED'],updated_at=clock_timestamp()
  where id=c.id;
 return private.qa_ai_status(p_account_id,p_need_id,p_client_request_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_fail_worker_ai_turn_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare t private.worker_ai_turns;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into t from private.worker_ai_turns where account_id=p_account_id and conversation_id=p_conversation_id and client_request_id=p_client_request_id for update;
 if not found or t.attempt_id is distinct from p_attempt_id then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 if t.state='PROCESSING' and t.lease_expires_at>=clock_timestamp() then update private.worker_ai_turns set state='FAILED' where turn_id=t.turn_id; end if;
 return private.worker_ai_turn_document(t.turn_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_finalize_account_closure_service(p_account_id uuid, p_generation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;v_receipt jsonb;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 if not found then raise exception 'CLOSURE_GENERATION_STALE' using errcode='PT409';end if;
 if e.state='CLOSED' then return e.receipt;end if;
 if (not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null and coalesce(encrypted_password,'')='' and coalesce(raw_user_meta_data,'{}')='{}' and coalesce(raw_app_meta_data,'{}')='{}' and coalesce(confirmation_token,'')='' and coalesce(recovery_token,'')='' and coalesce(email_change_token_current,'')='' and coalesce(email_change_token_new,'')='' and coalesce(phone_change_token,'')='')
 or exists(select 1 from auth.sessions where user_id=p_account_id)
 or exists(select 1 from auth.mfa_factors where user_id=p_account_id)
 or exists(select 1 from auth.refresh_tokens where user_id=p_account_id::text and revoked is distinct from true)
 or exists(select 1 from auth.one_time_tokens where user_id=p_account_id)
 or exists(select 1 from auth.webauthn_credentials where user_id=p_account_id)
 or exists(select 1 from auth.identities where user_id=p_account_id and identity_data is distinct from '{}'::jsonb)) then raise exception 'CLOSURE_AUTH_NOT_CLOSED' using errcode='55000';end if;
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then
  perform private.closure_erasure_assert_current_v5(e);
  if cardinality(private.closure_erasure_exceptions_v5(p_account_id))>0 or exists(select 1 from private.closure_redaction_steps_v5 where generation=e.generation and state<>'VERIFIED')
  or not exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='RELATIONAL_REDACT' and state='VERIFIED') then raise exception 'CLOSURE_RELATIONAL_NOT_CLEAN' using errcode='55000';end if;
 else perform private.closure_assert_current_v5(e);end if;
 if exists(select 1 from private.closure_actions_v5 where generation=e.generation and state<>'VERIFIED')
 or exists(select 1 from storage.objects where owner_id=p_account_id::text or split_part(name,'/',1)=p_account_id::text)
 or not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null)
 or exists(select 1 from auth.sessions where user_id=p_account_id) then raise exception 'CLOSURE_EVIDENCE_INCOMPLETE' using errcode='55000';end if;
 v_receipt:=jsonb_build_object('accountId',e.account_id,'requestId',e.request_id,'generation',e.generation,'state','CLOSED','closedAt',clock_timestamp(),'policySha256',e.policy_sha256,
 'authOutcome','AUTH_IDENTITY_ERASED_SUBJECT_RETAINED','mediaOutcome','OWNED_OBJECTS_DELETED',
 'relationalOutcome',case when e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then 'ORDINARY_PERSONAL_CONTENT_ERASED' else 'RETAINED_RESTRICTED' end,
 'retainedDatasets',case when e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then '[]'::jsonb else e.binding#>'{execution,datasets}' end,'authoritative',true);
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then v_receipt:=v_receipt||jsonb_build_object('adapterVersion','OWNER_AF_D22_EVENT_ERASURE_V1','pseudonymousAuditRetained',true,'exceptions','[]'::jsonb);end if;
 update private.closure_executions_v5 set state='CLOSED',closed_at=(v_receipt->>'closedAt')::timestamptz,receipt=v_receipt where account_id=p_account_id;
 update private.account_closure_requests set state='CLOSED',revision=revision+1,closed_at=(v_receipt->>'closedAt')::timestamptz,execution_receipt=v_receipt,updated_at=clock_timestamp() where account_id=p_account_id;
 return v_receipt;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_account_block(p_target_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.account_blocks;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_target_account_id is null or u=p_target_account_id then raise exception 'BLOCK_INPUT_INVALID' using errcode='22023'; end if;
 select * into r from private.account_blocks where blocker_account_id=u and blocked_account_id=p_target_account_id;
 -- Only the caller's outgoing choice is visible. Never disclose an incoming block.
 return jsonb_build_object('accountId',u,'targetAccountId',p_target_account_id,'blocked',coalesce(r.active,false),'revision',coalesce(r.revision,0),'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_account_closure(p_expected_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.account_closure_requests;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 select * into r from private.account_closure_requests where account_id=u;
 if not found then return jsonb_build_object('accountId',u,'request',null,'revision',0,'restricted',false,'canExecute',false,'authoritative',true); end if;
 return jsonb_build_object('accountId',u,'request',private.account_closure_document(r),'revision',r.revision,
  'restricted',private.closure_account_restricted(u),'canExecute',false,'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_account_closure_receipt(p_expected_user_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); c private.account_closure_commands;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 if p_client_request_id is null then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023'; end if;
 select * into c from private.account_closure_commands where account_id=u and client_request_id=p_client_request_id;
 return jsonb_build_object('accountId',u,'clientRequestId',p_client_request_id,'found',found,
  'receipt',case when found then c.receipt else null end,'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_account_reputation(p_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_account_id is null or not exists(select 1 from public.app_accounts where id=p_account_id)
 or private.closure_account_restricted(auth.uid()) or private.closure_account_restricted(p_account_id)
 or (auth.uid()<>p_account_id and private.safety_pair_blocked(auth.uid(),p_account_id)) then
  raise exception 'REPUTATION_NOT_AVAILABLE' using errcode='42501';
 end if;
 return private.account_reputation(p_account_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_agreement_workspace(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  select jsonb_build_object(
      'id', a.id,
      'currentVersion', a.current_version,
      'status', coalesce(ae.state, a.status),
      'agreementStatus', a.status,
      'title', n.title,
      'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,
      'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,
      'requiredSlots', n.required_slots,
      'startsAt', n.starts_at,
      'terms', av.terms,
      'requesterAccountId', a.requester_account_id,
      'workerAccountId', a.worker_account_id, 'requesterProfileId', a.requester_profile_id, 'workerProfileId', a.worker_profile_id,
      'requesterName', rp.display_name,
      'workerName', wp.display_name,
      'executionMode', ae.mode,
      'requesterDeadlineAt', ae.requester_deadline_at,
      'problemOpened', (ae.problem_opened_at is not null),
      'myPhoneShared', exists (
        select 1 from public.access_grants g
         where g.agreement_id = a.id
           and g.channel = 'PHONE'
           and g.granted_by_account_id = v_uid
           and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at)
           and (g.expires_at is null or g.expires_at > statement_timestamp())
      ),
      -- Phone numbers are never shared; the key stays for compatible clients.
      'theirPhone', null::text,
      'needId', a.need_id,
      'applicationId', a.selected_response_id,
      'createdAt', a.created_at
    )
    into v_result
    from public.agreements a
    join public.agreement_versions av
      on av.agreement_id = a.id and av.version = a.current_version
    join public.needs n on n.id = a.need_id
    join public.app_profiles rp on rp.id = a.requester_profile_id
    join public.app_profiles wp on wp.id = a.worker_profile_id
    left join public.agreement_execution ae on ae.agreement_id = a.id
   where a.id = p_agreement_id
     and v_uid in (a.requester_account_id, a.worker_account_id);

  if v_result is null then
    raise exception 'AGREEMENT_NOT_FOUND_OR_FORBIDDEN' using errcode = 'P0002';
  end if;
  return v_result || jsonb_build_object('actionState', private.agreement_action_state(p_agreement_id,v_uid));
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_application_provider_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=auth.uid(); n public.needs; cap jsonb;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=p_worker_profile_id AND p.account_id=u AND p.kind='WORKER' AND p.profile_status='ACTIVE')
 THEN RAISE EXCEPTION 'PROFILE_NOT_OWNED_BY_ACCOUNT' USING ERRCODE='42501'; END IF;
 SELECT * INTO n FROM public.needs WHERE id=p_need_id AND status IN ('PUBLISHED','SELECTION') AND requester_account_id<>u
 AND private.accounts_same_world(requester_account_id,u)
 AND NOT (requester_account_id=ANY(coalesce(rls_private.viewer_block_counterparties(),ARRAY[]::uuid[])));
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_NOT_FOUND' USING ERRCODE='P0002'; END IF;
 IF n.revision IS DISTINCT FROM p_need_revision THEN RAISE EXCEPTION 'STALE_REVIEW_REQUIRED' USING ERRCODE='P0001'; END IF;
 IF n.category_id IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 cap:=private.provider_service_capacity_snapshot_v1(u,n.category_id);
 RETURN jsonb_build_object('accountId',u,'needId',n.id,'needRevision',n.revision,'profileId',p_worker_profile_id,
 'categoryId',n.category_id,'capacity',coalesce(cap->>'capacity','UNKNOWN'),'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true) || CASE WHEN (private.taxonomy_need_mixed_declared_v2(n.id) OR (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE'))) THEN jsonb_build_object('matchingExecutionScopes',to_jsonb(private.application_execution_scopes_v1(n.id,u,private.match_detail_without_calendar(n.id,p_worker_profile_id)))) ELSE '{}'::jsonb END;
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_data_export_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  r public.data_export_requests%rowtype;
  descriptor jsonb;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select * into r
  from public.data_export_requests d
  where d.account_id=u
  order by d.requested_at desc, d.id desc
  limit 1;

  if r.id is null then
    return jsonb_build_object(
      'hasRequest',false,'request',null,'fulfillment',null,
      'downloadAvailable',false,'serverFulfillmentRequired',true,'externalDsrChannelReady',false
    );
  end if;

  descriptor:=private.data_export_descriptor(r.id,u);
  return jsonb_build_object(
    'hasRequest',true,
    'request',jsonb_build_object(
      'receiptId',r.id,'clientRequestId',r.client_request_id,
      'kind',r.request_kind,'source',r.request_source,'status',r.status,
      'requestedAt',r.requested_at,'updatedAt',r.updated_at,
      'cancelledAt',r.cancelled_at,'completedAt',r.completed_at,
      'failureCode',r.failure_code
    ),
    'fulfillment',descriptor,'downloadAvailable',descriptor is not null,'serverFulfillmentRequired',true,'externalDsrChannelReady',false
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_legal_bundle()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  terms_row private.legal_document_versions%rowtype;
  privacy_row private.legal_document_versions%rowtype;
  u uuid:=auth.uid();
  accepted_current boolean:=false;
begin
  select * into terms_row
  from private.legal_document_versions d
  where d.document_kind='TERMS' and d.is_active
    and d.published_at<=statement_timestamp() and d.effective_at<=statement_timestamp()
    and d.retired_at is null;

  select * into privacy_row
  from private.legal_document_versions d
  where d.document_kind='PRIVACY' and d.is_active
    and d.published_at<=statement_timestamp() and d.effective_at<=statement_timestamp()
    and d.retired_at is null;

  if terms_row.id is null or privacy_row.id is null then
    return jsonb_build_object(
      'ready',false,
      'acceptedCurrentBundle',false,
      'documents','[]'::jsonb,
      'reason','LEGAL_DOCUMENTS_NOT_PUBLISHED'
    );
  end if;

  if u is not null then
    select exists(
      select 1 from public.account_legal_acceptance_events a
      where a.account_id=u
        and a.terms_document_id=terms_row.id
        and a.terms_content_sha256=terms_row.content_sha256
        and a.privacy_document_id=privacy_row.id
        and a.privacy_content_sha256=privacy_row.content_sha256
    ) into accepted_current;
  end if;

  return jsonb_build_object(
    'ready',true,
    'acceptedCurrentBundle',accepted_current,
    'reason',null,
    'documents',jsonb_build_array(
      jsonb_build_object('kind','TERMS','version',terms_row.version_label,'sha256',terms_row.content_sha256,'url',terms_row.public_url,'publishedAt',terms_row.published_at,'effectiveAt',terms_row.effective_at),
      jsonb_build_object('kind','PRIVACY','version',privacy_row.version_label,'sha256',privacy_row.content_sha256,'url',privacy_row.public_url,'publishedAt',privacy_row.published_at,'effectiveAt',privacy_row.effective_at)
    )
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_my_agreement_periods(p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_uid uuid := auth.uid(); v_rows jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode = '28000'; END IF;
  PERFORM private.closure_assert_open(v_uid, NULL);
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to OR NOT isfinite(p_from) OR NOT isfinite(p_to) OR p_to - p_from > interval '800 days' THEN
    RAISE EXCEPTION 'PERIOD_RANGE_INVALID' USING errcode = '22023';
  END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object('agreementId', p.agreement_id, 'startsAt', p.starts_at, 'endsAt', p.ends_at,
    'agreementStatus', a.status) ORDER BY p.starts_at, p.agreement_id), '[]'::jsonb) INTO v_rows
  FROM private.agreement_personal_periods p
  JOIN public.agreements a ON a.id = p.agreement_id AND v_uid IN (a.requester_account_id, a.worker_account_id)
  WHERE p.account_id = v_uid AND p.starts_at < p_to AND p.ends_at > p_from;
  RETURN jsonb_build_object('authoritative', true, 'from', p_from, 'to', p_to, 'periods', v_rows);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_my_agreement_review(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; r private.agreement_reviews; own_review jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id);
 if not found then raise exception 'REVIEW_NOT_ALLOWED' using errcode='42501'; end if;
 select * into r from private.agreement_reviews where agreement_id=a.id and reviewer_account_id=u;
 own_review:=case when found then private.review_receipt(r,false) else null end;
 return jsonb_build_object('accountId',u,'agreementId',a.id,
 'targetAccountId',case when u=a.requester_account_id then a.worker_account_id else a.requester_account_id end,
 'eligible',coalesce(own_review is null and not private.closure_account_restricted(u)
   and statement_timestamp()<private.agreement_review_deadline_v1(a.id),false),
 'review',own_review,'tagCatalog',jsonb_build_object('version','PRE_V3_REVIEW_TAGS_V1','maxTags',3,'tags',to_jsonb(private.review_tag_catalog())),
 'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_my_agreement_review_v2(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; r private.agreement_reviews; own_review jsonb; own_comment text;
begin
 -- D12: the legacy context (same participant gate, same eligibility incl. the closure restriction, same tag catalog) plus the author's OWN comment inside the review and the comment policy.
 -- The presence of THIS function is the capability a new client tests; an older server answers PGRST202 and the client falls back to the legacy pair.
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id);
 if not found then raise exception 'REVIEW_NOT_ALLOWED' using errcode='42501'; end if;
 select * into r from private.agreement_reviews where agreement_id=a.id and reviewer_account_id=u;
 if found then
  select c.comment into own_comment from private.agreement_review_comments_v1 c where c.review_id=r.id;
  own_review:=private.review_receipt(r,false)||jsonb_build_object('comment',own_comment);
 end if;
 return jsonb_build_object('accountId',u,'agreementId',a.id,
 'targetAccountId',case when u=a.requester_account_id then a.worker_account_id else a.requester_account_id end,
 'eligible',coalesce(own_review is null and not private.closure_account_restricted(u)
   and statement_timestamp()<private.agreement_review_deadline_v1(a.id),false),
 'review',own_review,'tagCatalog',jsonb_build_object('version','PRE_V3_REVIEW_TAGS_V1','maxTags',3,'tags',to_jsonb(private.review_tag_catalog())),
 'commentPolicy',jsonb_build_object('supported',true,'maxLength',500,'version','REVIEW_COMMENT_V1'),
 'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_my_provider_capacity_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=private.provider_capacity_actor_v1(); r private.provider_capacity_declarations_v1;
BEGIN
 SELECT * INTO r FROM private.provider_capacity_declarations_v1 WHERE account_id=u AND category_id IS NULL ORDER BY revision DESC LIMIT 1;
 RETURN jsonb_build_object('accountId',u,'capacity',coalesce(r.capacity,'UNKNOWN'),'revision',coalesce(r.revision,0),'declaredAt',r.declared_at,'selfDeclared',r.revision IS NOT NULL,'authoritative',true);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_my_safety_report(p_report_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r private.safety_reports;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into r from private.safety_reports where id=p_report_id and reporter_account_id=auth.uid();
 if not found then raise exception 'REPORT_NOT_AVAILABLE' using errcode='42501'; end if;
 return jsonb_build_object('reportId',r.id,'received',true,'createdAt',r.created_at,'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_my_task_relations(p_need_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_need_ids is null or cardinality(p_need_ids) < 1 or cardinality(p_need_ids) > 100
     or array_position(p_need_ids, null) is not null then
    raise exception 'INVALID_INPUT' using errcode = '22023';
  end if;

  select coalesce(jsonb_agg(x.item order by x.need_id), '[]'::jsonb) into v_items
  from (
    select n.id as need_id, jsonb_build_object(
        'needId', n.id, 'relation', 'OWNER',
        'applicationId', null, 'applicationState', null, 'agreementId', null) as item
      from public.needs n
     where n.id = any(p_need_ids)
       and n.requester_account_id = v_uid
    union all
    -- The newest application that was ever sent; a DRAFT was never sent and is nobody's relation.
    select mine.need_id, jsonb_build_object(
        'needId', mine.need_id, 'relation', 'APPLIED',
        'applicationId', mine.application_id,
        'applicationState', private.my_application_state(
          mine.raw_status, mine.submitted_revision, mine.current_revision, mine.need_status, mine.agreement_id is not null),
        'agreementId', mine.agreement_id) as item
      from (
        select distinct on (r.need_id)
          r.need_id, r.id as application_id, r.status as raw_status,
          r.submitted_against_need_revision as submitted_revision,
          n.revision as current_revision, n.status as need_status,
          (select a.id from public.agreements a
            where a.selected_response_id = r.id
            order by a.created_at desc, a.id desc limit 1) as agreement_id
        from public.marketplace_responses r
        join public.needs n on n.id = r.need_id
        where r.need_id = any(p_need_ids)
          and r.worker_account_id = v_uid
          and r.status <> 'DRAFT'
          and n.requester_account_id <> v_uid
        order by r.need_id, r.created_at desc, r.id desc
      ) mine
  ) x;

  return jsonb_build_object('items', v_items, 'asOf', statement_timestamp());
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_need_lifecycle_receipt(p_need_id uuid, p_need_revision integer, p_action text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  revision_now integer;
  receipt jsonb;
begin
  if u is null then raise exception using errcode='42501', message='AUTH_REQUIRED'; end if;
  if p_need_id is null or p_need_revision is null or p_need_revision < 1
     or p_action is null or p_action not in ('CANCEL','DELETE_DRAFT') then
    raise exception using errcode='22023', message='NEED_COMMAND_INVALID_INPUT';
  end if;
  if p_action = 'DELETE_DRAFT' then
    if exists (select 1 from private.marketplace_audit_log a
      where a.actor_user_id=u and a.entity_type='NEED' and a.entity_id=p_need_id
        and a.entity_version=p_need_revision and a.event_type='NEED_DRAFT_DELETED') then
      receipt := jsonb_build_object('needId',p_need_id,'revision',p_need_revision,'deleted',true,'idempotentReplay',true);
    end if;
  else
    select n.revision into revision_now from public.needs n
      where n.id=p_need_id and n.requester_account_id=u and n.status='CANCELLED';
    if revision_now is not null and exists (select 1 from private.marketplace_audit_log a
      where a.actor_user_id=u and a.entity_type='NEED' and a.entity_id=p_need_id
        and a.entity_version=revision_now and a.event_type='NEED_CANCELLED') then
      receipt := jsonb_build_object('needId',p_need_id,'revision',revision_now,
        'status','CANCELLED','affectedResponses',0,'idempotentReplay',true);
    end if;
  end if;
  -- Absence is deliberately NOT a failure/deletion claim. A timed-out write can still commit later.
  return jsonb_build_object('authoritative',true,'action',p_action,
    'state',case when receipt is null then 'NOT_CONFIRMED' else 'CONFIRMED' end,
    'receipt',receipt);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_need_location_review(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if not exists(select 1 from public.ai_conversations where id=p_conversation_id and account_id=auth.uid()
    and purpose='NEED_INTAKE' and fact_schema_version='NEED_FACT_V2') then
    raise exception 'LOCATION_REVIEW_NOT_FOUND' using errcode='42501';
  end if;
  return private.need_location_review_document(p_conversation_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_need_publication_context(p_need_id uuid, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  return private.need_publication_context(p_need_id,p_expected_revision,auth.uid());
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_need_search_state(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  actor uuid := auth.uid(); n public.needs%rowtype;
  covered integer; missing integer; timed boolean; closing boolean; allowed boolean;
  why text; next_action text; total_agreements integer; active_agreements integer;
  awaiting integer; problems integer; at_now timestamptz := statement_timestamp();
begin
  if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null then raise exception 'NEED_ID_REQUIRED' using errcode='22023'; end if;
  select * into n from public.needs where id=p_need_id and requester_account_id=actor;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  covered := public.fn_need_covered_slots(n.id);
  missing := greatest(0,n.required_slots-covered);
  timed := private.need_search_time_admitted_v1(n.id,at_now);
  closing := private.closure_account_restricted(actor);
  allowed := n.status in ('PUBLISHED','SELECTION') and missing>0
    and n.remaining_search_closed_at is not null and timed and not closing;
  why := case when closing then 'ACCOUNT_CLOSING'
    when n.status not in ('PUBLISHED','SELECTION','ACTIVE') then 'TASK_NOT_OPEN'
    when missing=0 then 'NO_MISSING_CAPACITY'
    when not timed then 'SEARCH_WINDOW_CLOSED'
    when n.remaining_search_closed_at is null then 'SEARCH_ALREADY_OPEN'
    when n.status not in ('PUBLISHED','SELECTION') then 'TASK_NOT_REOPENABLE'
    else 'CAN_REOPEN' end;
  select count(*)::integer,
    count(*) filter(where a.status in ('CONFIRMED','SUPERSEDED'))::integer,
    count(*) filter(where a.status='CONFIRMED' and x.state='AWAITING_REQUESTER')::integer,
    count(*) filter(where a.status='CONFIRMED' and x.problem_opened_at is not null)::integer
    into total_agreements,active_agreements,awaiting,problems
    from public.agreements a left join public.agreement_execution x on x.agreement_id=a.id
    where a.need_id=n.id;
  -- Navigation guidance only; existing Agreement workspace still authorizes its actions.
  next_action := case when closing then 'REVIEW_ACCOUNT' when why='TASK_NOT_OPEN' then 'VIEW_TASK_HISTORY'
    when problems>0 or awaiting>0 then 'OPEN_AGREEMENTS'
    when allowed then 'REOPEN_SEARCH'
    when active_agreements>0 then 'OPEN_AGREEMENTS'
    when not timed then 'REVIEW_TASK_TIME'
    when n.remaining_search_closed_at is not null then 'REVIEW_TASK'
    when missing>0 then 'SEARCH_IN_PROGRESS' else 'VIEW_TASK' end;
  return jsonb_build_object('schemaVersion',1,'authoritative',true,'serverAsOf',at_now,
    'needId',n.id,'revision',n.revision,'status',n.status,
    'requiredSlots',n.required_slots,'coveredSlots',covered,'missingSlots',missing,
    'searchAuthority',case when n.remaining_search_closed_at is null then 'OPEN' else 'CLOSED' end,
    'closedAt',n.remaining_search_closed_at,'searchTimeAdmitted',timed,
    'canReopen',allowed,'reason',why,'nextAction',next_action,
    'agreementCount',total_agreements,'activeAgreementCount',active_agreements,
    'awaitingConfirmationCount',awaiting,'openProblemCount',problems);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_notification_preferences(p_expected_user_id uuid, p_role text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid:=auth.uid(); d public.notification_preferences%rowtype; v_exists boolean:=true;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_expected_user_id is null or p_expected_user_id<>v_uid then
    raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
  if p_role is null or p_role not in ('REQUESTER','WORKER') then
    raise exception 'INVALID_NOTIFICATION_ROLE' using errcode='22023'; end if;
  select * into d from public.notification_preferences where user_id=v_uid and role_context=p_role;
  if not found then
    v_exists:=false;
    -- An absent row is revision0, with the existing emitter defaults. Reading
    -- never inserts a row and never acquires transport permission.
    d:=jsonb_populate_record(null::public.notification_preferences,
      '{"revision":0,"in_app_enabled":true,"push_enabled":false,"opportunities_enabled":true,
        "responses_enabled":true,"dogovor_enabled":true,"execution_enabled":true,
        "recovery_enabled":true,"account_enabled":true,"quiet_hours_enabled":false,
        "quiet_start":null,"quiet_end":null,"quiet_timezone":"Europe/Belgrade",
        "urgent_overrides_quiet_hours":false}'::jsonb);
    d.role_context:=p_role;
  end if;
  return jsonb_build_object('userId',v_uid,'exists',v_exists,'roleContext',d.role_context,'revision',d.revision,
    'updatedAt',d.updated_at,'settings',private.notification_preferences_settings(d));
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_processor_map_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  p private.processor_map_sets%rowtype;
  active_count integer;
  technical_count integer;
  required_count integer;
  covered_count integer;
  missing jsonb;
  mapped jsonb;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select count(*) into technical_count from private.processor_provider_inventory x;
  select count(*) into required_count from private.processor_provider_inventory x where x.active and x.required_current;
  select count(*) into active_count from private.processor_map_sets x where x.retired_at is null and x.effective_at<=statement_timestamp();

  if active_count=0 then
    return jsonb_build_object('ready',false,'reason','PROCESSOR_MAP_NOT_PUBLISHED',
      'technicalProviderCount',technical_count,'requiredCurrentProviders',required_count,'runtimeProviderGateAdmitted',false);
  end if;
  if active_count<>1 then
    return jsonb_build_object('ready',false,'reason','PROCESSOR_MAP_AMBIGUOUS',
      'technicalProviderCount',technical_count,'requiredCurrentProviders',required_count,'runtimeProviderGateAdmitted',false);
  end if;

  select * into p from private.processor_map_sets x
  where x.retired_at is null and x.effective_at<=statement_timestamp()
  order by x.effective_at desc limit 1;

  select count(*) into covered_count
  from private.processor_provider_inventory i
  where i.active and i.required_current
    and exists(select 1 from private.processor_map_entries e where e.map_id=p.id and e.provider_code=i.code);

  select coalesce(jsonb_agg(i.code order by i.code),'[]'::jsonb) into missing
  from private.processor_provider_inventory i
  where i.active and i.required_current
    and not exists(select 1 from private.processor_map_entries e where e.map_id=p.id and e.provider_code=i.code);

  if covered_count<>required_count then
    return jsonb_build_object('ready',false,'reason','PROCESSOR_MAP_INCOMPLETE','mapVersion',p.map_version,
      'technicalProviderCount',technical_count,'requiredCurrentProviders',required_count,'coveredCurrentProviders',covered_count,
      'missingProviders',missing,'runtimeProviderGateAdmitted',false);
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'providerCode',e.provider_code,'providerDisplayName',i.display_name,'legalEntityName',e.legal_entity_name,
    'legalRole',e.legal_role,'purpose',e.purpose,'dataCategories',e.data_categories,'processingRegions',e.processing_regions,
    'crossBorderTransfer',e.cross_border_transfer,'transferMechanism',e.transfer_mechanism,'dpaReference',e.dpa_reference,
    'privacyNoticeUrl',e.privacy_notice_url,'retentionDeletionTerms',e.retention_deletion_terms,
    'subprocessorTerms',e.subprocessor_terms,'legalBasisReference',e.legal_basis_reference
  ) order by i.display_name),'[]'::jsonb) into mapped
  from private.processor_map_entries e
  join private.processor_provider_inventory i on i.code=e.provider_code
  where e.map_id=p.id and i.active;

  return jsonb_build_object('ready',true,'reason',null,'mapVersion',p.map_version,'effectiveAt',p.effective_at,
    'counselReference',p.counsel_reference,'technicalProviderCount',technical_count,'requiredCurrentProviders',required_count,
    'coveredCurrentProviders',covered_count,'providers',mapped,'runtimeProviderGateAdmitted',false);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_public_profile(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_profile public.app_profiles;
  v_completed bigint := 0;
  v_reputation jsonb;
begin
  if v_actor is null then
    raise exception 'AUTH_REQUIRED' using errcode = '42501';
  end if;

  if p_profile_id is null then
    raise exception 'PROFILE_ID_REQUIRED' using errcode = '22023';
  end if;

  select p.*
  into v_profile
  from public.app_profiles p
  where p.id = p_profile_id
    and p.profile_status = 'ACTIVE'
    and p.kind in ('REQUESTER', 'WORKER');

  if not found then
    return null;
  end if;

  if private.closure_account_restricted(v_actor) or private.closure_account_restricted(v_profile.account_id) then return null; end if;
  if private.safety_pair_blocked(v_actor,v_profile.account_id) then return null; end if;
  if not private.accounts_same_world(v_actor, v_profile.account_id) then return null; end if;
  if v_profile.kind = 'REQUESTER' then
    select count(*)
    into v_completed
    from public.agreements a
    where a.requester_profile_id = v_profile.id
      and a.status = 'COMPLETED';
  else
    select count(*)
    into v_completed
    from public.agreements a
    where a.worker_profile_id = v_profile.id
      and a.status = 'COMPLETED';
  end if;

  v_reputation:=private.account_reputation(v_profile.account_id);
  return jsonb_build_object(
    'profileId', v_profile.id,
    'role', v_profile.kind,
    'displayName', nullif(btrim(v_profile.display_name), ''),
    'avatarPath', v_profile.avatar_path,
    'city', null::text,
    'publicSummary', jsonb_build_object(
      'headline', case when v_profile.kind = 'WORKER' then nullif(btrim(v_profile.headline), '') else null end,
      'bio', case when v_profile.kind = 'WORKER' then nullif(btrim(v_profile.bio), '') else null end
    ),
    'trust', jsonb_build_object(
      'ratingAverage', v_reputation->'averageRating',
      'reviewCount', v_reputation->'reviewCount',
      'completedCount', v_completed,
      'identityVerified', false,
      'ratingAvailable', (v_reputation->>'reviewCount')::bigint>0,
      'reviewsAvailable', true,
      'identityVerificationAvailable', false
    )
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_public_profiles_batch(p_expected_user_id uuid, p_profile_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_profile_id uuid;
  v_profiles jsonb := '[]'::jsonb;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE = '42501'; END IF;
  IF p_expected_user_id IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'AUTH_CONTEXT_CHANGED' USING ERRCODE = '42501';
  END IF;
  IF p_profile_ids IS NULL OR cardinality(p_profile_ids) > 100
    OR array_ndims(p_profile_ids) > 1
    OR EXISTS (SELECT 1 FROM unnest(p_profile_ids) value WHERE value IS NULL)
    OR cardinality(p_profile_ids) <> (SELECT count(DISTINCT value) FROM unnest(p_profile_ids) value) THEN
    RAISE EXCEPTION 'PUBLIC_PROFILE_BATCH_INPUT_INVALID' USING ERRCODE = '22023';
  END IF;
  FOREACH v_profile_id IN ARRAY p_profile_ids LOOP
    v_profiles := v_profiles || jsonb_build_array(jsonb_build_object(
      'profileId', v_profile_id,
      'profile', public.rpc_get_public_profile(v_profile_id)
    ));
  END LOOP;
  RETURN jsonb_build_object('schema', 'PUBLIC_PROFILES_BATCH_V1', 'accountId', v_actor,
    'profiles', v_profiles, 'asOf', statement_timestamp(), 'authoritative', true);
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_push_device(p_expo_push_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid:=auth.uid(); d public.notification_push_devices%rowtype;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_expo_push_token is null or p_expo_push_token !~ '^(ExpoPushToken|ExponentPushToken)\[[A-Za-z0-9_-]+\]$' then
    raise exception 'INVALID_PUSH_TOKEN' using errcode='22023'; end if;
  select * into d from public.notification_push_devices where user_id=v_uid and expo_push_token=p_expo_push_token;
  if not found then return jsonb_build_object('exists',false,'revision',0,'active',false); end if;
  return jsonb_build_object('exists',true,'id',d.id,'revision',d.revision,'active',d.active,'platform',d.platform,'lastSeenAt',d.last_seen_at);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_push_device_owned(p_expected_user_id uuid, p_expo_push_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); sid uuid; d public.notification_push_devices%rowtype; result jsonb;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 begin sid:=(auth.jwt()->>'session_id')::uuid; exception when invalid_text_representation then raise exception 'AUTH_REQUIRED' using errcode='28000'; end;
 if not private.push_session_valid(u,sid) then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_expo_push_token is null or length(p_expo_push_token)>256 then raise exception 'INVALID_PUSH_TOKEN' using errcode='22023'; end if;
 result:=public.rpc_get_push_device(p_expo_push_token);
 select * into d from public.notification_push_devices where user_id=u and expo_push_token=p_expo_push_token;
 return result||jsonb_build_object('sessionBound',coalesce(d.active and d.bound_session_id=sid and d.bound_revision=d.revision,false));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_push_outcome_metrics(p_window_hours integer DEFAULT 24)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_now timestamptz:=clock_timestamp(); v_from timestamptz; r record;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_window_hours is null or p_window_hours not between 1 and 720 then raise exception 'WINDOW_INVALID' using errcode='22023'; end if;
 v_from:=v_now-make_interval(hours=>p_window_hours);
 select count(*) filter (where a.transport_state='PROVIDER_ACCEPTED') receipt_ok,
        count(*) filter (where a.transport_state='TICKET_PENDING') awaiting_receipt,
        count(*) filter (where a.transport_state='UNKNOWN') unknown,
        count(*) filter (where a.transport_state='FINAL' and a.error_code='DEVICE_NOT_REGISTERED') device_not_registered,
        count(*) filter (where a.transport_state='FINAL' and a.error_code is distinct from 'DEVICE_NOT_REGISTERED') final_other,
        count(*) filter (where a.transport_state in ('PENDING','SEND_LEASED','RETRYABLE','SEND_STARTED','RECEIPT_LEASED')) in_progress,
        count(*) filter (where a.transport_state='SUPPRESSED') suppressed,
        count(*) total
   into r from public.notification_push_attempts a where a.created_at>=v_from;
 return jsonb_build_object('observedAt',v_now,'windowHours',p_window_hours,'attempts',r.total,
  'deliveredByReceipt',r.receipt_ok,'awaitingReceipt',r.awaiting_receipt,'unknown',r.unknown,
  'deviceNotRegistered',r.device_not_registered,'finalOther',r.final_other,'inProgress',r.in_progress,'suppressed',r.suppressed,
  'receiptOkRate',case when r.receipt_ok+r.unknown+r.device_not_registered+r.final_other=0 then null
   else round(r.receipt_ok::numeric/(r.receipt_ok+r.unknown+r.device_not_registered+r.final_other),4) end);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_push_readiness()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r private.push_runtime_readiness; t timestamptz:=statement_timestamp(); fresh boolean; expired boolean; overdue boolean; state text; reason text;
begin
 if auth.uid() is null and auth.role() is distinct from 'service_role' then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into r from private.push_runtime_readiness where singleton;
 fresh:=r.observed_at is not null and r.observed_at<=t and r.observed_at>t-interval '300 seconds';
 -- Existence uses existing partial lease/delivery indexes; no per-user lists,
 -- token/attempt IDs or full backlog counts escape through the read model.
 expired:=exists(select 1 from public.notification_push_attempts where lease_until<=t);
 overdue:=exists(select 1 from public.notification_deliveries d where d.channel='PUSH' and d.state in('CREATED','QUEUED','FAILED_RETRYABLE')
  and d.created_at<t-interval '15 minutes' and (d.expires_at is null or d.expires_at>t));
 if not fresh then state:='UNKNOWN';reason:=case when r.observed_at is null then 'NO_RUNTIME_OBSERVATION' else 'STALE_RUNTIME_OBSERVATION' end;
 elsif r.observation='PROBE_DISABLED' then state:='NOT_READY';reason:='DEPLOYMENT_DISABLED';
 elsif expired or overdue then state:='DEGRADED';reason:=case when expired then 'EXPIRED_LEASE' else 'OVERDUE_BACKLOG' end;
 elsif r.observation in('TICK_DEGRADED','TICK_FAILED') then state:='DEGRADED';reason:='LAST_TICK_UNHEALTHY';
 elsif r.observation='TICK_OK' and r.last_success_at=r.observed_at then state:='OPERATIONAL';reason:='HEALTHY_TRANSPORT_TICK';
 else state:='UNKNOWN';reason:='SUCCESSFUL_TICK_NOT_OBSERVED';end if;
 return jsonb_build_object('state',state,'reason',reason,'checkedAt',t,'observedAt',r.observed_at,'lastSuccessAt',r.last_success_at,
  'freshnessSeconds',300,'overdueWindowSeconds',900,'fresh',fresh,'senderVersion',r.sender_version,
  'senderDeployment',case when fresh then 'RUNTIME_OBSERVED' else 'UNKNOWN' end,
  'senderConfiguration',case when not fresh then 'UNKNOWN' when r.observation='PROBE_DISABLED' then 'DISABLED' else 'ENABLED' end,
  'expiredLease',expired,'overdueBacklog',overdue,'evidenceScope','TRANSPORT_ONLY','authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_push_session_device(p_expected_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); sid uuid; d public.notification_push_devices%rowtype; n integer;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 begin sid:=(auth.jwt()->>'session_id')::uuid; exception when invalid_text_representation then raise exception 'AUTH_REQUIRED' using errcode='28000'; end;
 if not private.push_session_valid(u,sid) then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select count(*) into n from public.notification_push_devices where user_id=u and active and bound_session_id=sid and bound_revision=revision;
 if n<>1 then return jsonb_build_object('kind',case when n=0 then 'NONE' else 'AMBIGUOUS' end); end if;
 select * into d from public.notification_push_devices where user_id=u and active and bound_session_id=sid and bound_revision=revision;
 return jsonb_build_object('kind','DEVICE','id',d.id,'revision',d.revision,'expoPushToken',d.expo_push_token,'platform',d.platform);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_push_transport_metrics()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
 v_now timestamptz:=clock_timestamp();
 pending_count bigint; send_count bigint; receipt_count bigint; lease_count bigint;
 oldest_pending timestamptz; oldest_send timestamptz; oldest_receipt timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 -- Counts are labelled by ledger unit: an unprepared delivery is not yet one
 -- device attempt. No token, account, event identity or message body is exposed.
 select count(*),min(d.created_at) into pending_count,oldest_pending
 from public.notification_deliveries d
 where d.channel='PUSH' and d.push_started_at is null
  and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE')
  and not exists(select 1 from public.notification_push_attempts a where a.delivery_id=d.id);
 select count(*),min(a.next_attempt_at) into send_count,oldest_send
 from public.notification_push_attempts a
 where a.single_target_admission is null and a.transport_state in ('PENDING','RETRYABLE')
  and a.send_count<3 and a.next_attempt_at<=v_now;
 select count(*),min(a.next_attempt_at) into receipt_count,oldest_receipt
 from public.notification_push_attempts a
 where a.single_target_admission is null and a.transport_state='TICKET_PENDING' and a.next_attempt_at<=v_now;
 select count(*) into lease_count from public.notification_push_attempts where lease_until>v_now;
 return jsonb_build_object('observedAt',v_now,
  'pendingDeliveries',pending_count,'sendAttemptsDue',send_count,'receiptAttemptsDue',receipt_count,'activeLeases',lease_count,
  'oldestPendingDeliverySeconds',case when oldest_pending is null then null else greatest(0,extract(epoch from v_now-oldest_pending)) end,
  'oldestSendAttemptSeconds',case when oldest_send is null then null else greatest(0,extract(epoch from v_now-oldest_send)) end,
  'oldestReceiptAttemptSeconds',case when oldest_receipt is null then null else greatest(0,extract(epoch from v_now-oldest_receipt)) end);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_reopen_remaining_search_receipt(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  actor uuid := auth.uid(); request_id text:=btrim(coalesce(p_client_request_id,''));
  reason_text text:=left(btrim(coalesce(p_reason,'')),500); request_hash text;
  stored private.remaining_search_close_commands%rowtype;
begin
  if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null or p_expected_revision is null or p_expected_revision<1
     or p_expected_closed_at is null or not isfinite(p_expected_closed_at)
     or char_length(request_id) not between 8 and 193 then
    raise exception 'SEARCH_RECEIPT_INPUT_INVALID' using errcode='22023';
  end if;
  perform 1 from public.needs where id=p_need_id and requester_account_id=actor;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  request_hash:=encode(extensions.digest(convert_to(jsonb_build_object(
    'command','REOPEN_REMAINING_SEARCH_V1','needId',p_need_id,'expectedRevision',p_expected_revision,
    'reason',reason_text,'expectedClosedAtEpoch',extract(epoch from p_expected_closed_at)
  )::text,'UTF8'),'sha256'),'hex');
  select * into stored from private.remaining_search_close_commands
    where requester_account_id=actor and client_request_id='reopen:'||request_id;
  if not found then
    return jsonb_build_object('authoritative',true,'command','REOPEN_REMAINING_SEARCH_V1',
      'needId',p_need_id,'state','NOT_CONFIRMED','receipt',null);
  end if;
  if stored.request_hash is distinct from request_hash or stored.need_id<>p_need_id
     or stored.result->>'command' is distinct from 'REOPEN_REMAINING_SEARCH_V1'
     or stored.result->'remainingSearchClosed' is distinct from 'false'::jsonb
     or stored.result->'authoritative' is distinct from 'true'::jsonb then
    raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='PT409';
  end if;
  return jsonb_build_object('authoritative',true,'command','REOPEN_REMAINING_SEARCH_V1',
    'needId',p_need_id,'state','CONFIRMED','receipt',stored.result||jsonb_build_object('idempotentReplay',true));
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_requester_profile_for_edit()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into p from public.app_profiles where account_id=auth.uid() and kind='REQUESTER';
 if not found then raise exception 'REQUESTER_PROFILE_REQUIRED' using errcode='55000'; end if;
 if p.profile_status not in('ACTIVE','DRAFT') then raise exception 'REQUESTER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 return private.requester_identity_document(p.id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;source_ready boolean;ready boolean;unsupported jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 b:=private.retention_execution_binding();source_ready:=coalesce(private.retention_ai_source_ready(),false);ready:=b is not null and source_ready;
 select coalesce(jsonb_agg(code order by code),'[]'::jsonb) into unsupported from private.retention_data_classes where active and code<>'AI_VOLATILE';
 return jsonb_build_object('engineVersion','P3_AI_ABANDONED_UNBOUND_V1','executionAdmitted',ready,'policyVersion',b->>'policyVersion',
 'datasets',jsonb_build_array(jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',ready,
 'reason',case when b is null then 'POLICY_NOT_READY' when not source_ready then 'SOURCE_NOT_READY' else null end)),
 'unsupportedDataClasses',unsupported,'storageCleanup','NOT_APPLICABLE');
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_retention_policy_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  p private.retention_policy_sets%rowtype;
  active_count integer;
  required_count integer;
  rule_count integer;
  missing jsonb;
  rules jsonb;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select count(*) into required_count from private.retention_data_classes d where d.active and d.required;
  select count(*) into active_count from private.retention_policy_sets x where x.retired_at is null and x.effective_at<=statement_timestamp();
  if active_count=0 then
    return jsonb_build_object('ready',false,'reason','RETENTION_POLICY_NOT_PUBLISHED','requiredDataClasses',required_count,'executionAdmitted',false);
  end if;
  if active_count<>1 then
    return jsonb_build_object('ready',false,'reason','RETENTION_POLICY_AMBIGUOUS','requiredDataClasses',required_count,'executionAdmitted',false);
  end if;
  select * into p from private.retention_policy_sets x where x.retired_at is null and x.effective_at<=statement_timestamp() order by x.effective_at desc limit 1;
  select count(*) into rule_count
  from private.retention_policy_rules r join private.retention_data_classes d on d.code=r.data_class
  where r.policy_id=p.id and d.active and d.required;
  select coalesce(jsonb_agg(d.code order by d.code),'[]'::jsonb) into missing
  from private.retention_data_classes d
  where d.active and d.required and not exists(select 1 from private.retention_policy_rules r where r.policy_id=p.id and r.data_class=d.code);
  if rule_count<>required_count then
    return jsonb_build_object('ready',false,'reason','RETENTION_POLICY_INCOMPLETE','policyVersion',p.policy_version,
      'requiredDataClasses',required_count,'coveredDataClasses',rule_count,'missingDataClasses',missing,'executionAdmitted',false);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('dataClass',r.data_class,'purpose',r.purpose,'retentionPeriod',r.retention_period_text,
    'deletionTrigger',r.deletion_trigger,'exceptionRule',r.exception_rule,'legalBasis',r.legal_basis_reference) order by r.data_class),'[]'::jsonb)
  into rules from private.retention_policy_rules r where r.policy_id=p.id;
  return jsonb_build_object('ready',true,'reason',null,'policyVersion',p.policy_version,'effectiveAt',p.effective_at,'counselReference',p.counsel_reference,
    'rules',rules,'requiredDataClasses',required_count,'coveredDataClasses',rule_count,'executionAdmitted',false);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_stale_response_capacity_v1(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE a uuid:=auth.uid(); r public.marketplace_responses; n public.needs; cap jsonb;
BEGIN
 IF a IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000'; END IF;
 PERFORM private.closure_assert_open(a);
 SELECT * INTO r FROM public.marketplace_responses WHERE id=p_response_id AND worker_account_id=a;
 IF NOT FOUND THEN RAISE EXCEPTION 'RESPONSE_NOT_OWNED' USING ERRCODE='42501'; END IF;
 SELECT * INTO n FROM public.needs WHERE id=r.need_id;
 IF NOT FOUND OR r.current_version IS DISTINCT FROM p_expected_response_version
   OR n.revision IS DISTINCT FROM p_expected_need_revision THEN
   RAISE EXCEPTION 'STALE_REVIEW_REQUIRED' USING ERRCODE='PT409';
 END IF;
 IF n.category_id IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 cap:=private.stale_response_capacity_v1(a,r.id,r.current_version,n.category_id);
 RETURN jsonb_build_object('responseId',r.id,'responseVersion',r.current_version,'needRevision',n.revision,
   'categoryId',n.category_id,'capacity',coalesce(cap->>'capacity','UNKNOWN'),
   'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true)
   || CASE WHEN (private.taxonomy_need_mixed_declared_v2(n.id) OR (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE'))) THEN jsonb_build_object('matchingExecutionScopes',to_jsonb(private.application_execution_scopes_v1(n.id,a,private.match_detail_without_calendar(n.id,r.worker_profile_id)))) ELSE '{}'::jsonb END;
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_worker_availability()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare pid uuid; status text;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  select p.id,p.profile_status into pid,status from public.app_profiles p
    where p.account_id=auth.uid() and p.kind='WORKER';
  if pid is null then raise exception 'WORKER_PROFILE_REQUIRED' using errcode='55000'; end if;
  if status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  return private.worker_availability_document(pid);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_worker_calendar(p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_profile_id uuid;
  v_events jsonb;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;
  if p_from is null or p_to is null or p_from >= p_to or not isfinite(p_from) or not isfinite(p_to) then
    raise exception 'CALENDAR_RANGE_INVALID' using errcode = '22023';
  end if;

  select p.id into v_profile_id
  from public.app_profiles p
  where p.account_id = v_uid and p.kind = 'WORKER';

  if v_profile_id is null then
    return jsonb_build_object(
      'from', p_from,
      'to', p_to,
      'events', '[]'::jsonb,
      'authoritative', true
    );
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'eventId', e.id,
        'agreementId', e.agreement_id,
        'agreementVersion', e.agreement_version,
        'startsAt', e.starts_at,
        'endsAt', e.ends_at,
        'agreementStatus', e.agreement_status,
        'source', 'AGREEMENT'
      ) order by e.starts_at, e.ends_at, e.id
    ),
    '[]'::jsonb
  ) into v_events
  from private.worker_calendar_events e
  where e.worker_account_id = v_uid
    and e.worker_profile_id = v_profile_id
    and e.state = 'BLOCKING'
    and e.starts_at < p_to
    and e.ends_at > p_from;

  return jsonb_build_object(
    'from', p_from,
    'to', p_to,
    'events', v_events,
    'authoritative', true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_worker_capacity()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER';
  if not found then raise exception 'WORKER_PROFILE_REQUIRED' using errcode='55000'; end if;
  if p.profile_status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  return private.worker_capacity_document(p.id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_worker_execution_modes(p_worker_profile_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ SELECT public.rpc_get_worker_execution_modes(p_worker_profile_id,false) $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_worker_execution_modes(p_worker_profile_id uuid, p_include_provider_capacity boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_account uuid:=auth.uid(); v_profile public.app_profiles; v_modes text[]; v_at timestamptz; v_services jsonb;
BEGIN
 IF v_account IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
 SELECT p.* INTO v_profile FROM public.app_profiles p
 WHERE p.id=p_worker_profile_id AND p.account_id=v_account AND p.kind='WORKER';
 IF NOT FOUND THEN RAISE EXCEPTION 'WORKER_PROFILE_NOT_OWNED' USING errcode='42501'; END IF;
 SELECT m.modes,m.confirmed_at INTO v_modes,v_at
 FROM private.worker_execution_mode_choices m
 WHERE m.worker_profile_id=p_worker_profile_id AND m.worker_account_id=v_account;

 WITH names AS (
  SELECT skill AS service,private.taxonomy_normalize_v1(skill) AS service_key,min(ord) AS ord
  FROM unnest(v_profile.skills) WITH ORDINALITY n(skill,ord) GROUP BY skill
 ), latest AS (
  -- A malformed/newer Save must not silently fall back to an older review.
  SELECT s.* FROM private.worker_ai_saves s
  WHERE s.account_id=v_account AND s.receipt->>'profileId'=p_worker_profile_id::text
  ORDER BY s.created_at DESC,s.review_id DESC LIMIT 1
 ), saved AS (
  SELECT s.*,r.envelope FROM private.worker_ai_saves s
  JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
  WHERE s.account_id=v_account AND s.receipt->>'profileId'=p_worker_profile_id::text
   AND (s.review_id IN (SELECT review_id FROM latest) OR EXISTS(
    SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m WHERE m.worker_account_id=v_account
     AND m.active AND m.source_review_id=s.review_id AND m.source_request_key=s.client_request_id))
   AND s.receipt->>'accountId'=v_account::text AND s.receipt->>'reviewId'=r.id::text
   AND s.receipt->'saved'='true'::jsonb AND s.receipt->'authoritative'='true'::jsonb
   AND r.envelope->>'profileId'=p_worker_profile_id::text AND r.envelope->>'accountId'=v_account::text
   AND r.envelope->>'reviewId'=r.id::text AND r.envelope->'canAccept'='true'::jsonb
   AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
   AND r.envelope->>'displayedContentDigest'=encode(extensions.digest(
     ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 ), current_saved AS (
  SELECT s.* FROM saved s JOIN latest l ON l.review_id=s.review_id
  WHERE NOT EXISTS(SELECT 1 FROM private.worker_ai_saves tie WHERE tie.account_id=v_account
   AND tie.receipt->>'profileId'=p_worker_profile_id::text AND tie.created_at=s.created_at AND tie.review_id<>s.review_id)
 ), requested AS (
  SELECT n.service,m.value->>'mode' AS mode,
   CASE WHEN m.value->>'mode'='REMOTE' AND private.taxonomy_handoff_valid_v1(plan.value->'handoff')
    THEN plan.value->'handoff' ELSE NULL END AS handoff,
   s.review_id,s.client_request_id
  FROM names n JOIN current_saved s ON s.envelope#>'{profile,skills}' @> jsonb_build_array(n.service)
  CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(s.envelope->'reviewedServiceModes')='array'
   THEN s.envelope->'reviewedServiceModes' ELSE '[]'::jsonb END) m(value)
  LEFT JOIN LATERAL (SELECT p.value FROM jsonb_array_elements(CASE
   WHEN jsonb_typeof(s.envelope->'classificationCandidates')='array' THEN s.envelope->'classificationCandidates'
   ELSE '[]'::jsonb END) p(value) WHERE p.value->>'service'=n.service AND p.value->>'mode'=m.value->>'mode'
   LIMIT 1) plan ON true
  WHERE m.value->>'service'=n.service AND m.value->>'mode' IN ('ON_SITE','REMOTE')
   AND (SELECT count(*) FROM names same WHERE same.service_key=n.service_key)=1
   AND (SELECT count(*) FROM jsonb_array_elements(s.envelope->'reviewedServiceModes') duplicate
    WHERE duplicate->>'service'=n.service AND duplicate->>'mode'=m.value->>'mode')=1
 ), bound AS (
  -- Per-service survival is independent of newer unrelated edits. Current mode
  -- and capability rows remain the authority; a pending addition cannot erase them.
  SELECT n.service,m.execution_scope AS mode,m.handoff,c.id AS category_id
  FROM names n JOIN private.work_taxonomy_categories c ON c.state='ESTABLISHED'
  JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
  JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id=c.id AND m.execution_scope=cm.execution_scope
   AND m.worker_account_id=v_account AND m.active
  JOIN private.work_taxonomy_worker_capabilities cap ON cap.category_id=c.id AND cap.worker_account_id=v_account
   AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED' AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
  JOIN saved s ON s.review_id=m.source_review_id AND s.client_request_id=m.source_request_key
   AND s.envelope->>'classificationState'='READY'
  JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=v_account
   AND b.profile_id=p_worker_profile_id AND b.source_review_id=s.review_id AND b.request_key=s.client_request_id
   AND b.bound_at=m.confirmed_at AND b.bound_at>=s.created_at
   AND b.result->>'status'='BOUND_WORKER_SERVICES' AND b.result->>'workerProfileId'=p_worker_profile_id::text
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=v_account
   AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id AND batch.purpose='WORKER_CAPABILITY'
   AND batch.result->>'status'='COMMITTED' AND batch.result->'requiresBinding'='true'::jsonb
   AND batch.catalog_version=b.catalog_version AND batch.plans=s.envelope->'classificationCandidates'
   AND batch.review_digest=s.envelope->>'displayedContentDigest'
   AND jsonb_typeof(batch.plans)='array' AND jsonb_typeof(batch.result->'items')='array'
   AND b.result->'serviceModeCount'=to_jsonb(jsonb_array_length(batch.plans))
   AND jsonb_array_length(batch.result->'items')=jsonb_array_length(batch.plans)
   AND jsonb_array_length(s.envelope->'reviewedServiceModes')=jsonb_array_length(batch.plans)
  WHERE m.execution_scope IN ('ON_SITE','REMOTE')
   AND v_at IS NOT NULL AND m.execution_scope=ANY(v_modes)
   -- Compare the saved service key, preserving n.service for display. Formatting
   -- changes are not a new skill; arbitrary synonyms still require signed IDs.
   AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(s.envelope#>'{profile,skills}') skill(value)
     WHERE private.taxonomy_normalize_v1(skill.value)=n.service_key)
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(s.envelope->'reviewedServiceModes') selected(value)
     WHERE private.taxonomy_normalize_v1(selected.value->>'service')=n.service_key
       AND selected.value->>'mode'=m.execution_scope)
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.result->'items') result(value)
     WHERE private.taxonomy_normalize_v1(result.value->>'service')=n.service_key
       AND result.value->>'mode'=m.execution_scope AND result.value->>'categoryId'=c.id::text)
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.plans) plan WHERE private.taxonomy_normalize_v1(plan->>'service')=n.service_key
    AND plan->>'mode'=m.execution_scope AND (plan->'handoff') IS NOT DISTINCT FROM m.handoff)
   AND (m.handoff IS NULL OR (m.execution_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(m.handoff)))
   AND (SELECT count(*) FROM names same WHERE same.service_key=n.service_key)=1
   AND (
    -- Preserve exact/registered-alias resolution, including ambiguity refusal.
    ((c.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=c.id AND a.normalized_key=n.service_key))
     AND (SELECT count(*) FROM private.work_taxonomy_categories other WHERE other.state='ESTABLISHED'
      AND (other.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=other.id AND a.normalized_key=n.service_key)))=1)
    OR
    -- A local signed service may name an already-bound ID without a global alias.
    -- This branch only describes existing active authority; it never grants it.
    ((SELECT count(*) FROM private.work_taxonomy_categories other WHERE other.state='ESTABLISHED'
      AND (other.canonical_key=n.service_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=other.id AND a.normalized_key=n.service_key)))=0
     AND s.receipt->>'profileStatus' IN ('ACTIVE','DRAFT')
     AND private.taxonomy_category_path_valid_v1(c.id)
     AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
       WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
     AND EXISTS(SELECT 1 FROM jsonb_array_elements(batch.plans) WITH ORDINALITY plan(value,ord)
       WHERE plan.value->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
        AND private.taxonomy_normalize_v1(plan.value->>'service')=n.service_key AND plan.value->>'mode'=m.execution_scope
        AND (plan.value->'handoff') IS NOT DISTINCT FROM m.handoff
        AND plan.value->>'categoryId'=c.id::text
        AND jsonb_typeof(plan.value->'categoryLabel')='string'
        AND c.label IS NOT DISTINCT FROM plan.value->>'categoryLabel'
        AND plan.value ? 'categoryParentId'
        AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)
            IS NOT DISTINCT FROM plan.value->'categoryParentId'
        AND batch.result->'items'->(plan.ord::integer-1)->>'categoryId'=c.id::text
        AND batch.result->'items'->(plan.ord::integer-1)->>'mode'=m.execution_scope
        AND private.taxonomy_normalize_v1(batch.result->'items'->(plan.ord::integer-1)->>'service')=n.service_key))
   )
 ), mode_rows AS (
  SELECT b.service,b.mode,'CONFIRMED'::text AS status,b.handoff FROM bound b
  UNION ALL
  SELECT r.service,r.mode,CASE WHEN EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 b
   WHERE b.owner_account_id=v_account AND b.profile_id=p_worker_profile_id
    AND b.source_review_id=r.review_id AND b.request_key=r.client_request_id)
   THEN 'UNCONFIRMED' ELSE 'PENDING' END,r.handoff
  FROM requested r WHERE NOT EXISTS(SELECT 1 FROM bound b WHERE b.service=r.service AND b.mode=r.mode
   AND b.handoff IS NOT DISTINCT FROM r.handoff)
 ), projected AS (
  SELECT n.service,n.ord,coalesce((SELECT jsonb_agg(jsonb_build_object('mode',m.mode,'status',m.status,'handoff',m.handoff)
   ORDER BY m.mode,m.status) FROM mode_rows m WHERE m.service=n.service),'[]'::jsonb) AS modes,
   CASE WHEN EXISTS(SELECT 1 FROM mode_rows m WHERE m.service=n.service AND m.status='PENDING') THEN 'PENDING'
    WHEN EXISTS(SELECT 1 FROM mode_rows m WHERE m.service=n.service AND m.status='UNCONFIRMED') THEN 'UNCONFIRMED'
    WHEN EXISTS(SELECT 1 FROM mode_rows m WHERE m.service=n.service AND m.status='CONFIRMED') THEN 'CONFIRMED'
    WHEN EXISTS(SELECT 1 FROM current_saved s WHERE s.envelope#>'{profile,skills}' @> jsonb_build_array(n.service)
     AND s.envelope->>'classificationState' IN ('PENDING_CLASSIFICATION','SERVICE_MODE_CONFIRMATION_REQUIRED',
      'REVIEW_REQUIRED','CATALOG_UNAVAILABLE','STALE_CATALOG')) THEN 'PENDING'
    ELSE 'UNCONFIRMED' END AS status
  FROM names n
 ) SELECT coalesce(jsonb_agg(jsonb_build_object('service',p.service,'modes',p.modes,'status',p.status)
   || CASE WHEN p_include_provider_capacity IS TRUE THEN jsonb_build_object('providerCapacity',coalesce(cap.snapshot,
      jsonb_build_object('capacity','UNKNOWN','revision',0))) ELSE '{}'::jsonb END ORDER BY p.ord),'[]'::jsonb)
 INTO v_services FROM projected p
 LEFT JOIN LATERAL (
   SELECT private.provider_service_capacity_snapshot_v1(v_account,min(b.category_id::text)::uuid)-'categoryId' AS snapshot
   FROM bound b WHERE b.service=p.service HAVING count(DISTINCT b.category_id)=1
 ) cap ON p_include_provider_capacity IS TRUE;
 RETURN jsonb_build_object('workerProfileId',p_worker_profile_id,'modes',to_jsonb(coalesce(v_modes,ARRAY[]::text[])),
  'confirmed',v_at IS NOT NULL,'confirmedAt',v_at,'matchingAuthority','NONE','notificationAuthority','NONE',
  'servicesVersion',CASE WHEN p_include_provider_capacity IS TRUE THEN 'WORKER_SAVED_SERVICES_V2' ELSE 'WORKER_SAVED_SERVICES_V1' END,'services',v_services);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_worker_location()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER';
  if not found then raise exception 'WORKER_PROFILE_REQUIRED' using errcode='55000'; end if;
  if p.profile_status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  return private.worker_location_document(p.id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_worker_profile_for_edit()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER';
  if not found then return null; end if;
  if p.profile_status not in ('DRAFT','ACTIVE','SUSPENDED') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  return jsonb_build_object('id',p.id,'account_id',p.account_id,'kind',p.kind,
    'display_name',p.display_name,'city',p.city,'bio',p.bio,'skills',p.skills,'tools',p.tools,
    'vehicles',p.vehicles,'licenses',p.licenses,'profile_status',p.profile_status,
    'radius_km',p.radius_km,'team_capacity',p.team_capacity,
    'capacity_revision',private.worker_capacity_document(p.id)->>'revision',
    'work_areas',private.worker_saved_areas_v1(p.account_id));
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_home_agreement_prompts_page_v1(p_limit integer DEFAULT 20, p_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_now timestamptz:=statement_timestamp();
  v_view_at timestamptz;
  v_before_at timestamptz;
  v_before_id uuid;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
  IF NOT public.rpc_storage_account_open() OR private.closure_account_restricted(v_uid) THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_OPEN' USING errcode='42501';
  END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>30 THEN RAISE EXCEPTION 'HOME_PROMPTS_INVALID_PAGE' USING errcode='22023'; END IF;
  v_view_at:=v_now;
  IF p_cursor IS NOT NULL THEN
    IF jsonb_typeof(p_cursor)<>'object'
      OR p_cursor-ARRAY['schemaVersion','accountId','viewAt','at','id']<>'{}'::jsonb
      OR NOT(p_cursor ?& ARRAY['schemaVersion','accountId','viewAt','at','id'])
      OR p_cursor->'schemaVersion'<>'1'::jsonb
      OR jsonb_typeof(p_cursor->'accountId')<>'string' OR p_cursor->>'accountId'<>v_uid::text
      OR jsonb_typeof(p_cursor->'id')<>'string'
      OR p_cursor->>'id' !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
      OR private.agreement_list_instant_v1(p_cursor->>'viewAt') IS NULL
      OR private.agreement_list_instant_v1(p_cursor->>'at') IS NULL THEN
      RAISE EXCEPTION 'HOME_PROMPTS_INVALID_PAGE' USING errcode='22023';
    END IF;
    v_view_at:=private.agreement_list_instant_v1(p_cursor->>'viewAt');
    v_before_at:=private.agreement_list_instant_v1(p_cursor->>'at');
    v_before_id:=(p_cursor->>'id')::uuid;
    IF v_view_at>v_now OR v_before_at>v_view_at THEN RAISE EXCEPTION 'HOME_PROMPTS_INVALID_PAGE' USING errcode='22023'; END IF;
    IF v_now>v_view_at+interval '30 minutes' THEN RAISE EXCEPTION 'HOME_PROMPTS_EXPIRED' USING errcode='22023'; END IF;
  END IF;
  WITH prompts AS MATERIALIZED (
    SELECT f.*,CASE WHEN change_id IS NOT NULL THEN 'CHANGE' ELSE 'TERM' END AS reason
    FROM private.home_agreement_facts_v1() f WHERE created_at<=v_view_at
      AND state IN('CONFIRMED','AWAITING_REQUESTER')
      AND (change_id IS NOT NULL AND NOT change_mine
        OR state='CONFIRMED' AND terms_known AND start_at IS NULL AND change_id IS NULL)
  ), remaining AS MATERIALIZED (
    SELECT * FROM prompts WHERE p_cursor IS NULL OR (created_at,id)<(v_before_at,v_before_id)
  ), page AS MATERIALIZED (SELECT * FROM remaining ORDER BY created_at DESC,id DESC LIMIT p_limit)
  SELECT jsonb_build_object('schemaVersion',1,'accountId',v_uid,'asOf',v_now,'viewAt',v_view_at,
    'counts',jsonb_build_object('total',(SELECT count(*) FROM prompts),'remaining',(SELECT count(*) FROM remaining)),
    'items',coalesce((SELECT jsonb_agg(jsonb_build_object('id',id,'needId',need_id,'version',current_version,
      'title',title,'reason',reason,'changeId',change_id,'createdAt',created_at)
      ORDER BY created_at DESC,id DESC) FROM page),'[]'::jsonb),
    'hasMore',(SELECT count(*)>p_limit FROM remaining),
    'nextCursor',CASE WHEN (SELECT count(*)>p_limit FROM remaining) THEN
      (SELECT jsonb_build_object('schemaVersion',1,'accountId',v_uid,'viewAt',v_view_at,'at',created_at,'id',id)
        FROM page ORDER BY created_at,id LIMIT 1) END) INTO v_result;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_home_agreements_summary_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_now timestamptz:=statement_timestamp();
  v_week_from timestamptz;
  v_week_to timestamptz;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
  IF NOT public.rpc_storage_account_open() OR private.closure_account_restricted(v_uid) THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_OPEN' USING errcode='42501';
  END IF;
  v_week_from:=date_trunc('week',v_now AT TIME ZONE 'Europe/Belgrade') AT TIME ZONE 'Europe/Belgrade';
  v_week_to:=(date_trunc('week',v_now AT TIME ZONE 'Europe/Belgrade')+interval '1 week') AT TIME ZONE 'Europe/Belgrade';
  WITH facts AS MATERIALIZED (SELECT * FROM private.home_agreement_facts_v1()),
  active AS MATERIALIZED (SELECT * FROM facts WHERE state IN ('CONFIRMED','AWAITING_REQUESTER')),
  upcoming AS MATERIALIZED (SELECT * FROM active WHERE state='CONFIRMED' AND start_at IS NOT NULL
    AND CASE WHEN end_at IS NOT NULL THEN end_at>v_now ELSE start_at>=v_now END),
  featured AS (SELECT * FROM upcoming ORDER BY start_at,created_at DESC,id DESC LIMIT 1),
  prompts AS MATERIALIZED (
    SELECT a.*,CASE WHEN change_id IS NOT NULL THEN 'CHANGE' ELSE 'TERM' END AS reason,
      CASE WHEN change_id IS NOT NULL THEN 0 ELSE 1 END AS rank
    FROM active a WHERE change_id IS NOT NULL AND NOT change_mine
      OR state='CONFIRMED' AND terms_known AND start_at IS NULL AND change_id IS NULL
  ), preview AS (SELECT * FROM prompts ORDER BY rank,created_at DESC,id DESC LIMIT 4)
  SELECT jsonb_build_object('schemaVersion',1,'accountId',v_uid,'asOf',v_now,
    'counts',jsonb_build_object(
      'hasAny',EXISTS(SELECT 1 FROM public.agreements a WHERE v_uid IN(a.requester_account_id,a.worker_account_id)),
      'active',(SELECT count(*) FROM active),
      'upcoming',(SELECT count(*) FROM upcoming),
      'withoutExactTerm',(SELECT count(*) FROM active WHERE terms_known AND end_at IS NULL),
      'awaitingFinish',(SELECT count(*) FROM active WHERE state='CONFIRMED' AND end_at<=v_now),
      'remainingThisWeek',(SELECT count(*) FROM upcoming u WHERE u.end_at IS NOT NULL
        AND u.start_at<v_week_to AND u.end_at>v_week_from AND u.id<>(SELECT id FROM featured))),
    'next',(SELECT jsonb_build_object('id',id,'needId',need_id,'version',current_version,
      'title',title,'role',mine_role,'counterpartProfileId',counterpart_profile_id,'counterpartName',counterpart_name,
      'startAt',start_at,'endAt',end_at) FROM featured),
    'ratings',jsonb_build_object('due',(SELECT count(*) FROM facts WHERE rating_due),
      'agreementId',(SELECT CASE WHEN count(*)=1 THEN (array_agg(id))[1] END FROM facts WHERE rating_due)),
    'prompts',jsonb_build_object('total',(SELECT count(*) FROM prompts),
      'changes',(SELECT count(*) FROM prompts WHERE reason='CHANGE'),
      'terms',(SELECT count(*) FROM prompts WHERE reason='TERM'),
      'items',coalesce((SELECT jsonb_agg(jsonb_build_object('id',id,'needId',need_id,'version',current_version,
        'title',title,'reason',reason,'changeId',change_id,'createdAt',created_at)
        ORDER BY rank,created_at DESC,id DESC) FROM preview),'[]'::jsonb))) INTO v_result;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_home_attention()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
  v_restricted boolean;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  -- Match the restrictive direct-read fence, including its denial for a closed account.
  -- Definer is required for own applications on non-public tasks, just like the existing readers.
  -- Never accept a caller-supplied account, and never grant private-schema access to the client.
  if not public.rpc_storage_account_open() then
    raise exception 'ACCOUNT_NOT_OPEN' using errcode = '42501';
  end if;
  v_restricted := private.closure_account_restricted(v_uid);

  with own_needs as materialized (
    select n.id, n.title, n.status, n.created_at,
      greatest(1, n.required_slots) - greatest(0, least(greatest(1, n.required_slots), public.covered_slots(n))) as remaining,
      -- PKG-035: attention means an application the owner can currently select, not history.
      public.selectable_application_count(n)::bigint as application_count
    from public.needs n where n.requester_account_id = v_uid
      and n.status not in ('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')
  ), own_applications as materialized (
    select r.id, r.need_id, n.title, r.submitted_at,
      private.my_application_state(r.status, r.submitted_against_need_revision, n.revision, n.status,
        exists(select 1 from public.agreements a where a.selected_response_id = r.id and a.status <> 'CANCELLED')) as state
    from public.marketplace_responses r join public.needs n on n.id = r.need_id
    where r.worker_account_id = v_uid and r.status <> 'DRAFT'
  ), flagged_applications as (
    select o.*, state = 'STALE_REVIEW_REQUIRED' as requires_stale_review,
      state in ('STALE_REVIEW_REQUIRED','SELECTED') as attention_required
    from own_applications o
  ), own_agreements as materialized (
    select a.id, a.need_id, n.title, a.created_at, a.requester_account_id,
      coalesce(ae.state, a.status) as state, ae.problem_opened_at is not null as problem_opened
    from public.agreements a
    join public.agreement_versions av on av.agreement_id = a.id and av.version = a.current_version
    join public.needs n on n.id = a.need_id
    join public.app_profiles rp on rp.id = a.requester_profile_id
    join public.app_profiles wp on wp.id = a.worker_profile_id
    left join public.agreement_execution ae on ae.agreement_id = a.id
    where v_uid in (a.requester_account_id, a.worker_account_id)
      and coalesce(ae.state, a.status) in ('CONFIRMED','AWAITING_REQUESTER')
  ), rating_due as materialized (
    -- EX-04 S3 (RC-03): the finished Dogovori that wait for MY rating, by the answer of rpc_get_my_agreement_review(...).eligible, in one bounded pass.
    select a.id from public.agreements a
      join public.agreement_execution ae on ae.agreement_id = a.id and ae.state = 'COMPLETED'
    where v_uid in (a.requester_account_id, a.worker_account_id) and a.status = 'COMPLETED' and not v_restricted
      and statement_timestamp()<private.agreement_review_deadline_v1(a.id)
      and not exists (select 1 from private.agreement_reviews rv where rv.agreement_id = a.id and rv.reviewer_account_id = v_uid)
  ), attention as materialized (
    select 1 as priority, 'AGREEMENT_CONFIRM_COMPLETION'::text as reason,
      a.id as subject_id, a.need_id as task_id, a.id as agreement_id, null::uuid as application_id,
      a.title as task_title, null::bigint as application_count, a.created_at as sort_at
    from own_agreements a where a.state = 'AWAITING_REQUESTER' and a.requester_account_id = v_uid
    union all
    select 2, 'AGREEMENT_OPEN_PROBLEM', a.id, a.need_id, a.id, null::uuid, a.title, null::bigint, a.created_at
    from own_agreements a where a.problem_opened
    union all
    select 3, case when a.state = 'STALE_REVIEW_REQUIRED' or a.requires_stale_review
        then 'APPLICATION_STALE' else 'APPLICATION_ATTENTION' end,
      a.id, a.need_id, null::uuid, a.id, a.title, null::bigint, a.submitted_at
    from flagged_applications a
    where a.state in ('SUBMITTED','VIEWED','SHORTLISTED','STALE_REVIEW_REQUIRED')
      and (a.state = 'STALE_REVIEW_REQUIRED' or a.requires_stale_review or a.attention_required)
    union all
    select 4, 'TASK_APPLICATIONS', n.id, n.id, null::uuid, null::uuid, n.title, n.application_count, n.created_at
    from own_needs n where n.status <> 'DRAFT' and n.remaining > 0 and n.application_count > 0
  ), preview as (
    select * from attention
    order by priority, sort_at desc nulls last,
      case when priority = 3 then subject_id end asc,
      case when priority <> 3 then subject_id end desc
    limit 3
  ), totals as (
    select (select count(*) from attention) as attention_count,
      (select count(*) from own_agreements) as agreement_count,
      (select count(*) from own_needs) as need_count,
      (select count(*) from own_applications where state in
        ('SUBMITTED','VIEWED','SHORTLISTED','STALE_REVIEW_REQUIRED')) as application_count,
      (select count(*) from rating_due) as ratings_due,
      (select case when count(*) = 1 then (array_agg(id))[1] end from rating_due) as rating_due_agreement_id
  )
  select jsonb_build_object(
    'schemaVersion', 1,
    'asOf', statement_timestamp(),
    'items', (select coalesce(jsonb_agg(jsonb_build_object(
      'reason', reason, 'subjectId', subject_id, 'taskId', task_id,
      'agreementId', agreement_id, 'applicationId', application_id,
      'taskTitle', task_title, 'applicationCount', application_count, 'sortAt', sort_at
    ) order by priority, sort_at desc nulls last,
      case when priority = 3 then subject_id end asc,
      case when priority <> 3 then subject_id end desc), '[]'::jsonb) from preview),
    'counts', jsonb_build_object(
      'attention', t.attention_count, 'attentionMore', greatest(0, t.attention_count - 3),
      'activeAgreements', t.agreement_count, 'agreementsMore', greatest(0, t.agreement_count - 2),
      'ownActiveTasks', t.need_count, 'activeApplications', t.application_count,
      'activities', t.need_count + t.application_count,
      'activitiesMore', greatest(0, t.need_count + t.application_count - 5)),
    'ratings', jsonb_build_object('due', t.ratings_due, 'dueAgreementId', t.rating_due_agreement_id)
  ) into v_result from totals t;
  return v_result;
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_account_closure_work_service(p_limit integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;result jsonb;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_limit is null or p_limit<1 or p_limit>8 then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 b:=private.closure_erasure_binding_v5();if b is null then return '[]'::jsonb;end if;
 select coalesce(jsonb_agg(jsonb_build_object('accountId',x.account_id,'generation',x.generation)),'[]') into result from(
 select e.account_id,e.generation from private.closure_executions_v5 e where e.state='EXECUTING' and e.policy_sha256=b->>'sha256'
 and cardinality(private.closure_erasure_hard_blockers_v5(e.account_id))=0
 and (exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind in('STORAGE_DELETE','RELATIONAL_REDACT') and state<>'VERIFIED') or cardinality(private.closure_erasure_exceptions_v5(e.account_id))=0)
 order by coalesce(e.last_checked_at,e.requested_at),e.account_id limit p_limit) x;return result;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_list_inbox(p_role text DEFAULT NULL::text, p_limit integer DEFAULT 30, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
  v_unread bigint;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_role is not null and p_role not in ('REQUESTER','WORKER') then
    raise exception 'INVALID_ROLE' using errcode='22023'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 100
     or (p_before_at is null) <> (p_before_id is null) then
    raise exception 'INVALID_PAGE' using errcode='22023'; end if;
  select count(*) into v_unread from public.user_activity_events e
    where e.recipient_user_id=v_uid and (p_role is null or e.recipient_role=p_role) and e.read_at is null
      -- F-173 (owner, 05.12.2026): an expired notification stays in the list but is no longer counted as unread.
      and exists(select 1 from public.notification_deliveries visible
        where visible.event_id=e.id and visible.recipient_user_id=v_uid
          and visible.channel='IN_APP' and visible.state not in ('SUPPRESSED','EXPIRED')
          and (visible.expires_at is null or visible.expires_at>statement_timestamp()));
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',q.id,'eventType',q.event_type,'role',q.recipient_role,'occurredAt',q.created_at,
    'readAt',q.read_at,'title',coalesce(d.title,'Novo obaveštenje'),
    'body',coalesce(d.body,'Otvori za trenutne informacije.'),
    'family',private.category_of_event(q.event_type),
    'taskTitle',t.task_title
  ) order by q.created_at desc,q.id desc),'[]'::jsonb) into v_items
  from (
    select e.id,e.event_type,e.recipient_role,e.created_at,e.read_at,e.entity_type,e.entity_id
    from public.user_activity_events e
    where e.recipient_user_id=v_uid and (p_role is null or e.recipient_role=p_role)
      and exists(select 1 from public.notification_deliveries visible
        where visible.event_id=e.id and visible.recipient_user_id=v_uid
          and visible.channel='IN_APP' and visible.state<>'SUPPRESSED')
      and (p_before_at is null or (e.created_at,e.id)<(p_before_at,p_before_id))
    order by e.created_at desc,e.id desc limit p_limit+1
  ) q
  left join lateral (
    select nd.title,nd.body from public.notification_deliveries nd
    where nd.event_id=q.id and nd.recipient_user_id=v_uid and nd.channel='IN_APP' and nd.state<>'SUPPRESSED'
    order by nd.created_at,nd.id limit 1
  ) d on true
  -- INBOX-NASLOV (owner 2026-10-08): taskTitle = the title of the task (need) the event is about, or null. NEED: that need;
  -- RESPONSE: the need of that application; AGREEMENT: the need of that Dogovor. Only for the requester of that need, the
  -- worker of that application, a party of that Dogovor or, for a NEED event, the worker it offered the task to
  -- (OPPORTUNITY_AVAILABLE: its body already names the task) or who applied to it. Null for every other entity kind, a missing
  -- row, a task an account closure erased (private.closure_redaction_patch_v5 writes 'Obrisan zadatak' and 'OBRISANO') and
  -- anyone without that right. The title only: no address, no other field. At most p_limit+1 rows reach this join: primary-key
  -- lookups, and for 'applied to it' one index range over the applications of that one task (marketplace_responses_need_idx).
  left join lateral (
    select x.title as task_title from (
      select n.title,n.category from public.needs n
      where q.entity_type='NEED' and n.id=q.entity_id
        and (n.requester_account_id=v_uid or q.event_type='OPPORTUNITY_AVAILABLE'
          or exists(select 1 from public.marketplace_responses mine where mine.need_id=n.id and mine.worker_account_id=v_uid))
      union all
      select n.title,n.category from public.marketplace_responses r join public.needs n on n.id=r.need_id
      where q.entity_type='RESPONSE' and r.id=q.entity_id and (r.worker_account_id=v_uid or n.requester_account_id=v_uid)
      union all
      select n.title,n.category from public.agreements a join public.needs n on n.id=a.need_id
      where q.entity_type='AGREEMENT' and a.id=q.entity_id and v_uid in (a.requester_account_id,a.worker_account_id)
    ) x
    where x.category<>'OBRISANO' and x.title<>'Obrisan zadatak'
    limit 1
  ) t on true;
  return jsonb_build_object('items',case when jsonb_array_length(v_items)>p_limit
      then v_items - p_limit else v_items end,
    'hasMore',jsonb_array_length(v_items)>p_limit,'unreadCount',v_unread,'asOf',statement_timestamp());
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_location_markets()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('countryCode',country_code,'productStatus',product_status,
    'defaultCurrencyCode',default_currency_code,'defaultLanguageTag',default_language_tag,'defaultTimezone',default_timezone)
    order by country_code),'[]'::jsonb) from private.location_market_configs);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_my_account_blocks(p_after uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); items jsonb; next_id uuid;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 with page as (
  select b.* from private.account_blocks b
  where b.blocker_account_id=u and b.active and (p_after is null or b.blocked_account_id>p_after)
  order by b.blocked_account_id limit 50
 ) select coalesce(jsonb_agg(jsonb_build_object('accountId',u,'targetAccountId',b.blocked_account_id,
   'blocked',true,'revision',b.revision,'authoritative',true,
   'displayName',(select nullif(btrim(p.display_name),'') from public.app_profiles p
    where p.account_id=b.blocked_account_id and p.profile_status='ACTIVE' and nullif(btrim(p.display_name),'') is not null
    order by p.kind limit 1)) order by b.blocked_account_id),'[]'::jsonb) into items from page b;
 if jsonb_array_length(items)=50 then
  next_id:=(items->49->>'targetAccountId')::uuid;
  if not exists(select 1 from private.account_blocks b where b.blocker_account_id=u and b.active and b.blocked_account_id>next_id) then next_id:=null; end if;
 end if;
 return jsonb_build_object('accountId',u,'items',items,'nextCursor',next_id,'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_my_agreement_groups_page(p_view jsonb, p_limit integer DEFAULT 20, p_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_now timestamptz:=statement_timestamp();
  v_view_at timestamptz;
  v_today date;
  v_week_end date;
  v_section text;
  v_role text;
  v_outcome text;
  v_confirmation boolean;
  v_words text[];
  v_before_at timestamptz;
  v_before_id uuid;
  v_before_role text;
  v_before_rank integer;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
  IF private.closure_account_restricted(v_uid) THEN RAISE EXCEPTION 'ACCOUNT_CLOSING' USING errcode='42501'; END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>30 THEN RAISE EXCEPTION 'INVALID_PAGE' USING errcode='22023'; END IF;
  IF p_view IS NULL OR jsonb_typeof(p_view)<>'object'
    OR p_view-ARRAY['section','role','outcome','confirmationOnly','query']<>'{}'::jsonb
    OR NOT (p_view ?& ARRAY['section','role','outcome','confirmationOnly','query'])
    OR jsonb_typeof(p_view->'section')<>'string' OR jsonb_typeof(p_view->'role')<>'string' OR jsonb_typeof(p_view->'outcome')<>'string'
    OR p_view->>'section' NOT IN ('active','history') OR p_view->>'role' NOT IN ('all','narucilac','uskocer')
    OR p_view->>'outcome' NOT IN ('all','completed','cancelled')
    OR jsonb_typeof(p_view->'confirmationOnly')<>'boolean' OR jsonb_typeof(p_view->'query')<>'string'
    OR length(p_view->>'query')>480
    OR p_view->>'query'<>private.agreement_list_search_v1(p_view->>'query') THEN
    RAISE EXCEPTION 'INVALID_VIEW' USING errcode='22023';
  END IF;
  v_section:=p_view->>'section'; v_role:=p_view->>'role'; v_outcome:=p_view->>'outcome';
  v_confirmation:=(p_view->>'confirmationOnly')::boolean;
  IF (v_section='active' AND v_outcome<>'all') OR (v_section='history' AND v_confirmation) THEN
    RAISE EXCEPTION 'INVALID_VIEW' USING errcode='22023';
  END IF;
  v_words:=string_to_array(p_view->>'query',' ');
  v_view_at:=v_now;
  IF p_cursor IS NOT NULL THEN
    IF jsonb_typeof(p_cursor)<>'object'
      OR p_cursor-ARRAY['rank','at','id','role','viewAt','view']<>'{}'::jsonb
      OR NOT (p_cursor ?& ARRAY['rank','at','id','role','viewAt','view'])
      OR p_cursor->'view'<>p_view OR jsonb_typeof(p_cursor->'rank')<>'number'
      OR jsonb_typeof(p_cursor->'id')<>'string' OR jsonb_typeof(p_cursor->'role')<>'string'
      OR p_cursor->>'rank' !~ '^[0-6]$' OR p_cursor->>'role' NOT IN ('narucilac','uskocer')
      OR p_cursor->>'id' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      OR private.agreement_list_instant_v1(p_cursor->>'at') IS NULL
      OR private.agreement_list_instant_v1(p_cursor->>'viewAt') IS NULL THEN
      RAISE EXCEPTION 'INVALID_PAGE' USING errcode='22023';
    END IF;
    v_view_at:=private.agreement_list_instant_v1(p_cursor->>'viewAt');
    v_before_at:=private.agreement_list_instant_v1(p_cursor->>'at');
    v_before_id:=(p_cursor->>'id')::uuid; v_before_role:=p_cursor->>'role'; v_before_rank:=(p_cursor->>'rank')::integer;
    IF v_view_at>v_now OR (v_section='history' AND v_before_rank<>0) THEN
      RAISE EXCEPTION 'INVALID_PAGE' USING errcode='22023';
    END IF;
  END IF;
  -- View time freezes day ordering through this cursor walk. Authorization and
  -- review eligibility always use the current statement, never this client value.
  v_today:=(v_view_at AT TIME ZONE 'Europe/Belgrade')::date;
  v_week_end:=v_today+(7-extract(isodow FROM v_today)::integer);

  WITH owned AS MATERIALIZED (
    SELECT a.id,a.need_id,a.selected_response_id,a.current_version,a.status AS agreement_status,a.created_at,
      a.requester_account_id,a.worker_account_id,a.requester_profile_id,a.worker_profile_id,
      CASE WHEN a.requester_account_id=v_uid THEN 'narucilac' ELSE 'uskocer' END AS mine_role
    FROM public.agreements a
    WHERE a.requester_account_id=v_uid OR a.worker_account_id=v_uid
  ), facts AS MATERIALIZED (
    SELECT a.*,av.terms,n.title,n.approximate_area,n.approximate_city,n.required_slots,n.starts_at,
      rp.display_name AS requester_name,wp.display_name AS worker_name,
      coalesce(ae.state,a.agreement_status) AS state,ae.mode,ae.requester_deadline_at,ae.problem_opened_at,
      change.id AS change_id,change.proposed_by_account_id,change.created_at AS change_at,
      coalesce(a.agreement_status='COMPLETED' AND ae.state='COMPLETED'
        AND v_now<private.agreement_review_deadline_v1(a.id)
        AND NOT EXISTS(SELECT 1 FROM private.agreement_reviews rv WHERE rv.agreement_id=a.id AND rv.reviewer_account_id=v_uid),false) AS rating_due,
      coalesce(private.agreement_list_instant_v1(av.terms->>'proposed_start_at'),
        private.agreement_list_instant_v1(av.terms->>'declared_start_at')) AS start_at,
      CASE WHEN private.agreement_list_instant_v1(av.terms->>'proposed_start_at')<private.agreement_list_instant_v1(av.terms->>'proposed_end_at')
        THEN private.agreement_list_instant_v1(av.terms->>'proposed_end_at') END AS end_at
    FROM owned a
    JOIN public.agreement_versions av ON av.agreement_id=a.id AND av.version=a.current_version
    JOIN public.needs n ON n.id=a.need_id
    JOIN public.app_profiles rp ON rp.id=a.requester_profile_id
    JOIN public.app_profiles wp ON wp.id=a.worker_profile_id
    LEFT JOIN public.agreement_execution ae ON ae.agreement_id=a.id
    LEFT JOIN LATERAL (SELECT c.id,c.proposed_by_account_id,c.created_at FROM public.agreement_change_proposals c
      WHERE c.agreement_id=a.id AND c.status='PENDING' AND a.agreement_status='CONFIRMED' ORDER BY c.created_at DESC,c.id DESC LIMIT 1) change ON true
  ), classified AS MATERIALIZED (
    SELECT f.*,state IN ('CONFIRMED','AWAITING_REQUESTER') OR rating_due AS active,
      state='AWAITING_REQUESTER' AND mine_role='narucilac' AS confirmation,
      (change_id IS NOT NULL AND proposed_by_account_id<>v_uid)
        OR (change_id IS NULL AND state='AWAITING_REQUESTER' AND mine_role='narucilac') OR rating_due AS attention,
      CASE WHEN (change_id IS NOT NULL AND proposed_by_account_id<>v_uid)
        OR (change_id IS NULL AND state='AWAITING_REQUESTER' AND mine_role='narucilac') OR rating_due THEN 0
        WHEN start_at IS NULL THEN 6
        WHEN start_at<=v_view_at AND v_view_at<end_at THEN 2
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date<v_today THEN 1
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date=v_today THEN 2
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date=v_today+1 THEN 3
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date<=v_week_end THEN 4 ELSE 5 END AS rank
    FROM facts f
  ), groups AS MATERIALIZED (
    SELECT need_id,mine_role,max(created_at) AS latest_at,bool_or(active) AS active,
      bool_or(active AND attention) AS attention,bool_or(confirmation) AS confirmation,
      bool_or(state IN ('COMPLETED','CANCELLED')) AS has_terminal,
      bool_or(state='COMPLETED') AS completed,bool_or(state='CANCELLED') AS cancelled
    FROM classified GROUP BY need_id,mine_role
  ), eligible AS MATERIALIZED (
    SELECT g.*,CASE WHEN v_section='active' THEN choice.rank ELSE 0 END AS sort_rank,
      CASE WHEN v_section='history' THEN g.latest_at
        ELSE coalesce(choice.start_at,'9999-12-31T23:59:59.999999Z'::timestamptz) END AS sort_at
    FROM groups g
    LEFT JOIN LATERAL (SELECT c.rank,c.start_at FROM classified c
      WHERE c.need_id=g.need_id AND c.mine_role=g.mine_role AND c.active
      ORDER BY c.rank,c.start_at NULLS LAST,c.created_at DESC,c.id DESC LIMIT 1) choice ON true
    WHERE (v_section='active')=g.active AND (v_role='all' OR v_role=g.mine_role)
      AND (NOT v_confirmation OR g.confirmation)
      AND (v_outcome='all' OR (v_outcome='completed' AND g.completed) OR (v_outcome='cancelled' AND g.cancelled))
      AND (p_view->>'query'='' OR EXISTS (
        SELECT 1 FROM classified c WHERE c.need_id=g.need_id AND c.mine_role=g.mine_role
          AND (v_outcome='all' OR (v_outcome='completed' AND c.state='COMPLETED') OR (v_outcome='cancelled' AND c.state='CANCELLED'))
          AND NOT EXISTS (SELECT 1 FROM unnest(v_words) word WHERE NOT EXISTS (
            SELECT 1 FROM unnest(string_to_array(private.agreement_list_search_v1(concat_ws(' ',c.title,
              coalesce(nullif(CASE WHEN c.mine_role='narucilac' THEN c.worker_name ELSE c.requester_name END,''),'Druga strana'),
              CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN 'Na daljinu' ELSE concat_ws(', ',c.approximate_area,c.approximate_city) END)),' ')) token
            WHERE starts_with(token,word)))))
  ), picked AS MATERIALIZED (
    SELECT e.* FROM eligible e
    WHERE p_cursor IS NULL
      OR (v_section='active' AND (e.sort_rank,e.sort_at,e.need_id,e.mine_role)>(v_before_rank,v_before_at,v_before_id,v_before_role))
      OR (v_section='history' AND (e.sort_at<v_before_at OR (e.sort_at=v_before_at AND (e.need_id,e.mine_role)>(v_before_id,v_before_role))))
    ORDER BY e.sort_rank,CASE WHEN v_section='active' THEN e.sort_at END,
      CASE WHEN v_section='history' THEN e.sort_at END DESC,e.need_id,e.mine_role LIMIT p_limit+1
  ), page AS MATERIALIZED (
    SELECT p.* FROM picked p ORDER BY p.sort_rank,CASE WHEN v_section='active' THEN p.sort_at END,
      CASE WHEN v_section='history' THEN p.sort_at END DESC,p.need_id,p.mine_role LIMIT p_limit
  ), payloads AS (
    SELECT p.*,jsonb_build_object('needId',p.need_id,'role',p.mine_role,'rank',p.sort_rank,
      'sortAt',to_char(p.sort_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'items',(SELECT jsonb_agg(jsonb_build_object(
        'id',c.id,'needId',c.need_id,'applicationId',c.selected_response_id,'sortAt',c.created_at,'createdAt',c.created_at,
        'currentVersion',c.current_version,'status',c.state,'agreementStatus',c.agreement_status,
        'title',c.title,'approximateArea', CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN NULL ELSE c.approximate_area END,'approximateCity', CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN NULL ELSE c.approximate_city END,
        'requiredSlots',c.required_slots,'startsAt',c.starts_at,'terms',c.terms,
        'requesterAccountId',c.requester_account_id,'workerAccountId',c.worker_account_id,
        'requesterProfileId',c.requester_profile_id,'workerProfileId',c.worker_profile_id,
        'requesterName',c.requester_name,'workerName',c.worker_name,
        'executionMode',c.mode,'requesterDeadlineAt',c.requester_deadline_at,'problemOpened',c.problem_opened_at IS NOT NULL,
        'ratingDue',c.rating_due,'pendingChange',CASE WHEN c.change_id IS NULL THEN NULL ELSE jsonb_build_object(
          'id',c.change_id,'proposedByMe',c.proposed_by_account_id=v_uid,'createdAt',c.change_at) END
      ) ORDER BY c.created_at DESC,c.id DESC) FROM classified c WHERE c.need_id=p.need_id AND c.mine_role=p.mine_role)) AS payload
    FROM page p
  )
  SELECT jsonb_build_object('view',p_view,'viewAt',v_view_at,'asOf',v_now,
    'groups',coalesce((SELECT jsonb_agg(payload ORDER BY sort_rank,CASE WHEN v_section='active' THEN sort_at END,
      CASE WHEN v_section='history' THEN sort_at END DESC,need_id,mine_role) FROM payloads),'[]'::jsonb),
    'hasMore',(SELECT count(*)>p_limit FROM picked),
    'counts',CASE WHEN p_cursor IS NULL THEN jsonb_build_object(
      'matching',(SELECT count(*) FROM eligible),'attention',(SELECT count(*) FROM eligible WHERE active AND attention),
      'confirmation',(SELECT count(*) FROM eligible WHERE confirmation),
      'active',(SELECT count(*) FROM groups WHERE active AND (v_role='all' OR mine_role=v_role)),
      'activeAttention',(SELECT count(*) FROM groups WHERE active AND attention AND (v_role='all' OR mine_role=v_role)),
      'history',(SELECT count(*) FROM groups WHERE NOT active AND (v_role='all' OR mine_role=v_role)),
      'hasAny',EXISTS(SELECT 1 FROM groups),'hasBothRoles',(SELECT count(DISTINCT mine_role)=2 FROM groups),
      'historyInActive',EXISTS(SELECT 1 FROM groups WHERE active AND has_terminal AND (v_role='all' OR mine_role=v_role))) END
  ) INTO v_result;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_my_agreements()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  select coalesce(jsonb_agg(x.payload order by x.created_at desc), '[]'::jsonb)
    into v_result
    from (
      select
        a.created_at,
        jsonb_build_object(
          'id', a.id,
          'currentVersion', a.current_version,
          'status', coalesce(ae.state, a.status),
          'agreementStatus', a.status,
          'title', n.title,
          'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,
          'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,
          'requiredSlots', n.required_slots,
          'startsAt', n.starts_at,
          'terms', av.terms,
          'requesterAccountId', a.requester_account_id,
          'workerAccountId', a.worker_account_id,
          'requesterName', rp.display_name,
          'workerName', wp.display_name,
          'executionMode', ae.mode,
          'requesterDeadlineAt', ae.requester_deadline_at,
          'problemOpened', (ae.problem_opened_at is not null),
          'myPhoneShared', exists (
            select 1 from public.access_grants g
             where g.agreement_id = a.id
               and g.channel = 'PHONE'
               and g.granted_by_account_id = v_uid
               and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at)
               and (g.expires_at is null or g.expires_at > statement_timestamp())
          ),
          'theirPhone', case
            when a.status = 'CONFIRMED' and exists (
              select 1 from public.access_grants g
               where g.agreement_id = a.id
                 and g.channel = 'PHONE'
                 and g.granted_to_account_id = v_uid
                 and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at)
                 and (g.expires_at is null or g.expires_at > statement_timestamp())
            ) then (
              select nullif(btrim(acc.phone), '')
                from public.app_accounts acc
               where acc.id = case when v_uid = a.requester_account_id then a.worker_account_id else a.requester_account_id end
            )
            else null
          end,
          'createdAt', a.created_at
        ) as payload
      from public.agreements a
      join public.agreement_versions av
        on av.agreement_id = a.id and av.version = a.current_version
      join public.needs n on n.id = a.need_id
      join public.app_profiles rp on rp.id = a.requester_profile_id
      join public.app_profiles wp on wp.id = a.worker_profile_id
      left join public.agreement_execution ae on ae.agreement_id = a.id
      where v_uid in (a.requester_account_id, a.worker_account_id)
    ) x;

  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_my_agreements_page(p_scope text DEFAULT 'ALL'::text, p_limit integer DEFAULT 30, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
  v_restricted boolean;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 100 or (p_before_at is null) <> (p_before_id is null) then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if p_scope is null or p_scope not in ('ALL','ACTIVE','HISTORY') then
    raise exception 'INVALID_SCOPE' using errcode = '22023';
  end if;

  -- EX-04 S3 (RC-03): whether MY rating of a finished Dogovor is still due is part of the page, so the client never has to ask once per Dogovor. It is exactly the answer of
  -- rpc_get_my_agreement_review(...).eligible: no review of mine yet, my account is not under a closure restriction, and the Dogovor and its execution are COMPLETED.
  v_restricted := private.closure_account_restricted(v_uid);
  select coalesce(jsonb_agg(x.payload order by x.created_at desc, x.id desc), '[]'::jsonb) into v_items
  from (
    select a.created_at, a.id,
      jsonb_build_object(
        'id', a.id, 'sortAt', a.created_at,
        'currentVersion', a.current_version,
        'status', coalesce(ae.state, a.status),
        'agreementStatus', a.status,
        'title', n.title,
        'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,
        'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,
        'requiredSlots', n.required_slots,
        'startsAt', n.starts_at,
        'terms', av.terms,
        'requesterAccountId', a.requester_account_id,
        'workerAccountId', a.worker_account_id, 'requesterProfileId', a.requester_profile_id, 'workerProfileId', a.worker_profile_id,
        'requesterName', rp.display_name,
        'workerName', wp.display_name,
        'executionMode', ae.mode,
        'requesterDeadlineAt', ae.requester_deadline_at,
        'problemOpened', (ae.problem_opened_at is not null),
        'myPhoneShared', exists (
          select 1 from public.access_grants g
           where g.agreement_id = a.id and g.channel = 'PHONE' and g.granted_by_account_id = v_uid
             and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at) and (g.expires_at is null or g.expires_at > statement_timestamp())),
        'theirPhone', case
          when a.status = 'CONFIRMED' and exists (
            select 1 from public.access_grants g
             where g.agreement_id = a.id and g.channel = 'PHONE' and g.granted_to_account_id = v_uid
               and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at) and (g.expires_at is null or g.expires_at > statement_timestamp())
          ) then (
            select nullif(btrim(acc.phone), '') from public.app_accounts acc
             where acc.id = case when v_uid = a.requester_account_id then a.worker_account_id else a.requester_account_id end)
          else null
        end,
        'pendingChange', (
          select jsonb_build_object('id', c.id, 'proposedByMe', c.proposed_by_account_id = v_uid, 'createdAt', c.created_at)
            from public.agreement_change_proposals c
           where c.agreement_id = a.id and c.status = 'PENDING' and a.status = 'CONFIRMED'
           order by c.created_at desc, c.id desc
           limit 1),
        'createdAt', a.created_at,
        'ratingDue', coalesce(a.status = 'COMPLETED' and ae.state = 'COMPLETED' and not v_restricted
          and statement_timestamp()<private.agreement_review_deadline_v1(a.id)
          and not exists (select 1 from private.agreement_reviews rv where rv.agreement_id = a.id and rv.reviewer_account_id = v_uid), false)
      ) as payload
    from public.agreements a
    join public.agreement_versions av on av.agreement_id = a.id and av.version = a.current_version
    join public.needs n on n.id = a.need_id
    join public.app_profiles rp on rp.id = a.requester_profile_id
    join public.app_profiles wp on wp.id = a.worker_profile_id
    left join public.agreement_execution ae on ae.agreement_id = a.id
    where v_uid in (a.requester_account_id, a.worker_account_id)
      and (p_scope = 'ALL' or (p_scope = 'ACTIVE') = (coalesce(ae.state, a.status) in ('CONFIRMED','AWAITING_REQUESTER')))
      and (p_before_at is null or (a.created_at, a.id) < (p_before_at, p_before_id))
    order by a.created_at desc, a.id desc
    limit p_limit + 1
  ) x;

  return jsonb_build_object(
    'items', case when jsonb_array_length(v_items) > p_limit then v_items - p_limit else v_items end,
    'hasMore', jsonb_array_length(v_items) > p_limit,
    'asOf', statement_timestamp());
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_my_applications()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_result jsonb;
begin
  if v_actor is null then
    raise exception using errcode='42501', message='AUTH_REQUIRED';
  end if;

  with own_rows as (
    select
      r.id as application_id,
      r.need_id,
      n.revision as current_need_revision,
      r.submitted_against_need_revision,
      r.current_version,
      r.status as raw_response_status,
      r.price_rsd,
      r.price_basis as application_price_basis,
      snap.pricing_mode as application_price_mode,
      snap.execution_scope,
      r.covered_slots,
      r.scope_note,
      r.submitted_at,
      n.title,
      n.description,
      n.status as raw_need_status,
      n.approximate_city,
      n.approximate_area,
      n.starts_at,
      (
        select a.id
          from public.agreements a
         where a.selected_response_id = r.id
         order by a.created_at desc, a.id desc
         limit 1
      ) as agreement_id
    from public.marketplace_responses r
    join public.needs n on n.id = r.need_id
    left join private.response_application_snapshots snap on snap.response_id=r.id and snap.response_version=r.current_version
    where r.worker_account_id = v_actor
      and r.status <> 'DRAFT'
  ), state_rows as (
    select
      o.*,
      case
        -- PKG-029b (deep read 7.49): an application whose Agreement was cancelled is no longer chosen.
        when (o.agreement_id is not null and not exists (select 1 from public.agreements ag
                where ag.id = o.agreement_id and ag.status = 'CANCELLED'))
             or o.raw_response_status = 'SELECTED'
          then 'SELECTED'
        when o.raw_response_status = 'WITHDRAWN'
          then 'WITHDRAWN'
        when (o.application_price_basis is null and o.raw_response_status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') and o.raw_need_status in ('PUBLISHED','SELECTION'))
             or o.raw_response_status in ('STALE','STALE_REVIEW_REQUIRED')
             or o.submitted_against_need_revision is distinct from o.current_need_revision
          then 'STALE_REVIEW_REQUIRED'
        when o.raw_response_status in ('NOT_SELECTED','EXPIRED')
             or o.raw_need_status not in ('PUBLISHED','SELECTION')
          then 'CLOSED'
        when o.raw_response_status = 'VIEWED'
          then 'VIEWED'
        when o.raw_response_status = 'SHORTLISTED'
          then 'SHORTLISTED'
        when o.raw_response_status in ('SUBMITTED','DELIVERED')
          then 'SUBMITTED'
        else 'CLOSED'
      end as application_state
    from own_rows o
  ), mapped as (
    select st.*, (st.application_state = 'STALE_REVIEW_REQUIRED'
        or (st.application_state = 'SELECTED' and exists (select 1 from public.agreements a
          left join public.agreement_execution ae on ae.agreement_id = a.id
          where a.id = st.agreement_id and a.status in ('CONFIRMED','SUPERSEDED')
            and coalesce(ae.state, a.status) in ('CONFIRMED','AWAITING_REQUESTER')))) as attention_required
    from state_rows st
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'applicationId', m.application_id,
        'needId', m.need_id,
        'needRevision', m.current_need_revision,
        'submittedNeedRevision', m.submitted_against_need_revision,
        'version', m.current_version,
        'state', m.application_state,
        'title', m.title,
        'description', m.description,
        'approximateCity', nullif(btrim(m.approximate_city), ''),
        'approximateArea', nullif(btrim(m.approximate_area), ''),
        'startsAt', m.starts_at,
        'priceRsd', m.price_rsd,
        'applicationPriceBasis', m.application_price_basis,
        'applicationPriceMode', m.application_price_mode,
        'executionScope', m.execution_scope,
        'currency', 'RSD',
        'priceReviewRequired', m.application_price_basis is null and m.application_state='STALE_REVIEW_REQUIRED',
        'coveredSlots', m.covered_slots,
        'scopeNote', coalesce(m.scope_note, ''),
        'agreementId', m.agreement_id,
        'requiresStaleReview', m.application_state = 'STALE_REVIEW_REQUIRED',
        'attentionRequired', m.attention_required,
        'canWithdraw',
          m.application_state in ('SUBMITTED','VIEWED','SHORTLISTED')
          and m.raw_response_status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
          and m.submitted_against_need_revision = m.current_need_revision
          and m.raw_need_status in ('PUBLISHED','SELECTION')
          and m.agreement_id is null,
        'submittedAt', m.submitted_at
      )
      order by
        case
          when m.attention_required then 0
          when m.application_state in ('SUBMITTED','VIEWED','SHORTLISTED') then 1
          else 2
        end,
        m.submitted_at desc nulls last,
        m.application_id
    ),
    '[]'::jsonb
  )
  into v_result
  from mapped m;

  -- CAL01: boolean only, behind the existing owner-scoped reader; no foreign agreement details.
  select coalesce(jsonb_agg(item || jsonb_build_object('calendarConflict',
    private.application_calendar_conflict_v1((item->>'applicationId')::uuid)) order by ord), '[]'::jsonb)
  into v_result from jsonb_array_elements(v_result) with ordinality as entries(item,ord);

  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_my_applications_page(p_scope text DEFAULT 'ALL'::text, p_limit integer DEFAULT 30, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid, p_before_rank integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_items jsonb;
  v_counts jsonb;
  v_scope_rank integer;
begin
  if v_actor is null then raise exception using errcode = '42501', message = 'AUTH_REQUIRED'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 100
     or (p_before_at is null) <> (p_before_id is null) or (p_before_at is null) <> (p_before_rank is null)
     or (p_before_rank is not null and p_before_rank not in (0, 1, 2)) then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if p_scope is null or p_scope not in ('ALL','ATTENTION','ACTIVE','HISTORY') then
    raise exception 'INVALID_SCOPE' using errcode = '22023';
  end if;
  -- ATTENTION = what waits for the applicant (rank 0), ACTIVE = a still-open application (rank 1), HISTORY = the rest (rank 2): the three sections of the screen.
  v_scope_rank := case p_scope when 'ATTENTION' then 0 when 'ACTIVE' then 1 when 'HISTORY' then 2 end;
  if p_before_rank is not null and v_scope_rank is not null and p_before_rank <> v_scope_rank then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;

  -- EX-04 S2 (B10 Moje prijave). The order is the one rpc_list_my_applications() has always had: what waits for me first, then the open ones, then the rest, each
  -- newest submission first, the id as the last tie-breaker. The keyset carries all three values of that order (rank, sortAt, id), so a page boundary can fall anywhere,
  -- inside a tie or between two sections, and no application is skipped or repeated for a reason of the order itself.
  with own as materialized (
    select o.*, r.price_basis as application_price_basis, snap.pricing_mode as application_price_mode, snap.execution_scope
    from private.own_application_rows(v_actor) o
    join public.marketplace_responses r on r.id=o.application_id
    left join private.response_application_snapshots snap on snap.response_id=r.id and snap.response_version=r.current_version
  ), page as (
    select o.* from own o
    where (v_scope_rank is null or o.application_rank = v_scope_rank)
      and (p_before_at is null
           or o.application_rank > p_before_rank
           or (o.application_rank = p_before_rank and (o.sort_at < p_before_at or (o.sort_at = p_before_at and o.application_id > p_before_id))))
    order by o.application_rank, o.sort_at desc, o.application_id
    limit p_limit + 1
  )
  select
    (select coalesce(jsonb_agg(jsonb_build_object(
        'applicationId', p.application_id, 'id', p.application_id, 'sortAt', p.sort_at,
        'needId', p.need_id, 'needRevision', p.current_need_revision,
        'submittedNeedRevision', p.submitted_against_need_revision, 'version', p.current_version,
        'state', p.application_state, 'title', p.title, 'description', p.description,
        'approximateCity', nullif(btrim(p.approximate_city), ''), 'approximateArea', nullif(btrim(p.approximate_area), ''),
        'startsAt', p.starts_at, 'endsAt', p.ends_at, 'scheduleKind', p.schedule_kind,
        'executionLocationMode', p.execution_location_mode, 'taskTimezone', p.task_timezone,
        'priceMode', p.price_mode, 'priceBasis', p.price_basis, 'requiredSlots', p.required_slots,
        'priceRsd', p.price_rsd, 'applicationPriceBasis', p.application_price_basis,
        'applicationPriceMode', p.application_price_mode, 'executionScope', p.execution_scope, 'currency', 'RSD',
        'priceReviewRequired', p.application_price_basis is null and p.application_state='STALE_REVIEW_REQUIRED', 'coveredSlots', p.covered_slots,
        'scopeNote', coalesce(p.scope_note, ''), 'agreementId', p.agreement_id,
        'requiresStaleReview', p.application_state = 'STALE_REVIEW_REQUIRED',
        'attentionRequired', p.application_rank = 0,
        'canWithdraw',
          p.application_state in ('SUBMITTED','VIEWED','SHORTLISTED')
          and p.raw_response_status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
          and p.submitted_against_need_revision = p.current_need_revision
          and p.raw_need_status in ('PUBLISHED','SELECTION')
          and p.agreement_id is null,
        'submittedAt', p.submitted_at
      ) order by p.application_rank, p.sort_at desc, p.application_id), '[]'::jsonb) from page p),
    -- The four counts of the tabs ride with the first page; a later page does not pay for them again.
    case when p_before_at is null then (select jsonb_build_object(
        'total', count(*),
        'attention', count(*) filter (where o.application_rank = 0),
        'active', count(*) filter (where o.application_rank = 1),
        'finished', count(*) filter (where o.application_rank = 2)) from own o) end
  into v_items, v_counts;

  -- CAL01: boolean only, behind the existing owner-scoped reader; no foreign agreement details.
  select coalesce(jsonb_agg(item || jsonb_build_object('calendarConflict',
    private.application_calendar_conflict_v1((item->>'applicationId')::uuid)) order by ord), '[]'::jsonb)
  into v_items from jsonb_array_elements(v_items) with ordinality as entries(item,ord);

  return jsonb_build_object(
    'items', case when jsonb_array_length(v_items) > p_limit then v_items - p_limit else v_items end,
    'hasMore', jsonb_array_length(v_items) > p_limit,
    'counts', v_counts,
    'asOf', statement_timestamp());
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_my_conversations_v1(p_expected_user_id uuid, p_limit integer DEFAULT 30, p_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := private.support_auth_v5(p_expected_user_id);
  snapshot_at timestamptz := statement_timestamp();
  cursor_at timestamptz; cursor_kind text; cursor_id uuid;
  selected jsonb; items jsonb; tail jsonb; next_cursor jsonb := null;
begin
  if private.closure_account_restricted(u) then
    raise exception 'ACCOUNT_CLOSING' using errcode = '42501';
  end if;
  if p_limit is null or p_limit not between 1 and 50 then
    raise exception 'INBOX_LIMIT_INVALID' using errcode = '22023';
  end if;
  if p_cursor is not null then
    if jsonb_typeof(p_cursor) is distinct from 'object' then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
    if (select count(*) from jsonb_object_keys(p_cursor)) <> 4
       or not (p_cursor ?& array['snapshotAt','lastAt','kind','id'])
       or jsonb_typeof(p_cursor->'snapshotAt') is distinct from 'string'
       or jsonb_typeof(p_cursor->'lastAt') is distinct from 'string'
       or jsonb_typeof(p_cursor->'kind') is distinct from 'string'
       or jsonb_typeof(p_cursor->'id') is distinct from 'string'
       or p_cursor->>'kind' not in ('AGREEMENT','GROUP')
       or (p_cursor->>'id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       or length(p_cursor->>'snapshotAt') > 40 or length(p_cursor->>'lastAt') > 40
       or (p_cursor->>'snapshotAt') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$'
       or (p_cursor->>'lastAt') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$' then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
    begin
      snapshot_at := (p_cursor->>'snapshotAt')::timestamptz;
      cursor_at := (p_cursor->>'lastAt')::timestamptz;
      cursor_kind := p_cursor->>'kind'; cursor_id := (p_cursor->>'id')::uuid;
    exception when invalid_text_representation or datetime_field_overflow or invalid_datetime_format then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end;
    if not isfinite(snapshot_at) or not isfinite(cursor_at)
       or snapshot_at > statement_timestamp() or cursor_at > snapshot_at then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
  end if;

  -- Positive party test is the same read boundary as agreement_voice_context_v1(false).
  -- Do not filter by writable state: closed Agreements retain their admitted history.
  with own_agreements as materialized (
    select a.* from public.agreements a
    where a.requester_account_id = u or a.worker_account_id = u
  ), private_rows as (
    select 'AGREEMENT'::text kind, a.id, m.created_at last_at,
      jsonb_build_object('kind','AGREEMENT','id',a.id,'routeAgreementId',a.id,
        'task',jsonb_build_object('id',a.need_id,'title',left(coalesce(nullif(btrim(n.title),''),'Zadatak'),1000)),
        'counterpart',case when p.id is null or private.closure_account_restricted(p.account_id) then null
          else jsonb_build_object('profileId',p.id,'displayName',left(coalesce(nullif(btrim(p.display_name),''),'Učesnik'),200)) end,
        'lastMessage',jsonb_build_object('id',m.id,'createdAt',m.created_at,'mine',m.sender_account_id = u,
          'kind',case when m.voice_asset_id is not null then 'VOICE'
            when cardinality(m.photo_asset_ids) > 0 then 'PHOTO' else 'TEXT' end,
          'preview',case when m.voice_asset_id is not null then null else nullif(left(btrim(m.body),240),'') end),
        -- Legacy Agreement read_at is not maintained by the measured-message ACK.
        'unreadMessageCount',null) document
    from own_agreements a join public.needs n on n.id = a.need_id
    left join public.app_profiles p on p.id = case when a.requester_account_id = u then a.worker_profile_id else a.requester_profile_id end
    join lateral (
      select x.* from public.agreement_messages x
      where x.agreement_id = a.id and x.created_at <= snapshot_at
      order by x.created_at desc,x.id desc limit 1
    ) m on true
  ), own_groups as materialized (
    select g.*, route.id route_agreement_id
    from private.group_conversations_v5 g
    join lateral (
      select a.id from own_agreements a where a.need_id = g.need_id order by a.id limit 1
    ) route on true
    where private.group_member_v5(g,u)
  ), group_rows as (
    select 'GROUP'::text kind,g.id,m.created_at last_at,
      jsonb_build_object('kind','GROUP','id',g.id,'routeAgreementId',g.route_agreement_id,
        'task',jsonb_build_object('id',g.need_id,'title',left(coalesce(nullif(btrim(n.title),''),'Zadatak'),1000)),
        'counterpart',null,
        'lastMessage',jsonb_build_object('id',m.id,'createdAt',m.created_at,'mine',m.sender_account_id = u,
          'kind','TEXT','preview',nullif(left(btrim(m.body),240),'')),
        'unreadMessageCount',(select count(*) from private.group_messages_v5 gm
          join private.group_message_visibility_v5 visible on visible.message_id = gm.id and visible.account_id = u
          where gm.group_id = g.id and gm.created_at <= snapshot_at and visible.read_at is null)) document
    from own_groups g join public.needs n on n.id = g.need_id
    join lateral (
      -- Membership does not imply access to messages sent before admission or after removal.
      select x.id,x.created_at,x.sender_account_id,x.body from private.group_messages_v5 x
      join private.group_message_visibility_v5 visible on visible.message_id = x.id and visible.account_id = u
      where x.group_id = g.id and x.created_at <= snapshot_at
      order by x.created_at desc,x.id desc limit 1
    ) m on true
  ), conversations as (
    select * from private_rows union all select * from group_rows
  ), page as (
    select c.* from conversations c
    where cursor_id is null or (c.last_at,c.kind collate "C",c.id) < (cursor_at,cursor_kind collate "C",cursor_id)
    order by c.last_at desc,c.kind collate "C" desc,c.id desc limit p_limit + 1
  )
  select coalesce(jsonb_agg(document order by page.last_at desc,kind collate "C" desc,id desc),'[]'::jsonb)
    into selected from page;

  select coalesce(jsonb_agg(value order by ord),'[]'::jsonb) into items
    from jsonb_array_elements(selected) with ordinality r(value,ord) where ord <= p_limit;
  if jsonb_array_length(selected) > p_limit then
    tail := items->(p_limit - 1);
    next_cursor := jsonb_build_object('snapshotAt',snapshot_at,'lastAt',tail->'lastMessage'->'createdAt',
      'kind',tail->'kind','id',tail->'id');
  end if;
  perform private.support_auth_v5(u);
  if private.closure_account_restricted(u) then
    raise exception 'ACCOUNT_CLOSING' using errcode = '42501';
  end if;
  return jsonb_build_object('schema','MY_CONVERSATIONS_PAGE_V1','accountId',u,'authoritative',true,
    'asOf',statement_timestamp(),'snapshotAt',snapshot_at,'items',items,'nextCursor',next_cursor);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_my_needs_page(p_scope text DEFAULT 'ALL'::text, p_limit integer DEFAULT 30, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 100 or (p_before_at is null) <> (p_before_id is null) then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if p_scope is null or p_scope not in ('ALL','ACTIVE','DRAFTS','HISTORY','WAITING') then
    raise exception 'INVALID_SCOPE' using errcode = '22023';
  end if;

  if not public.rpc_storage_account_open() then raise exception 'ACCOUNT_NOT_OPEN' using errcode='42501'; end if;

  -- EX-04 S1 (A09). Every item IS the rpc_read_task document that rpc_list_my_tasks returns, so the card, the price basis and the selectable count
  -- cannot drift from the ordinary read; sortAt is the keyset value. The scopes are the client's own sections: Aktivni = PUBLISHED, SELECTION, ACTIVE;
  -- Nacrti = DRAFT; Istorija = COMPLETED, CANCELLED, EXPIRED, ARCHIVED; WAITING = an active task with a place left and a selectable application.
  with page as materialized (
    select n.created_at, n.id
    from public.needs n
    where n.requester_account_id = v_uid
      and (p_before_at is null or (n.created_at, n.id) < (p_before_at, p_before_id))
      and case p_scope
            when 'ALL' then true
            when 'ACTIVE' then n.status in ('PUBLISHED','SELECTION','ACTIVE')
            when 'DRAFTS' then n.status = 'DRAFT'
            when 'HISTORY' then n.status in ('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')
            else n.status in ('PUBLISHED','SELECTION','ACTIVE')
              and greatest(1, n.required_slots) - greatest(0, least(greatest(1, n.required_slots), public.covered_slots(n))) > 0
              and coalesce(public.selectable_application_count(n), 0) > 0
          end
    order by n.created_at desc, n.id desc
    limit p_limit + 1
  )
  select coalesce(jsonb_agg(public.rpc_read_task(p.id) || jsonb_build_object('sortAt', p.created_at) order by p.created_at desc, p.id desc), '[]'::jsonb)
    into v_items from page p;

  return jsonb_build_object(
    'items', case when jsonb_array_length(v_items) > p_limit then v_items - p_limit else v_items end,
    'hasMore', jsonb_array_length(v_items) > p_limit,
    -- The five counts of the tabs ride with the first page; a later page does not pay for them again.
    'counts', case when p_before_at is null then private.own_task_counts(v_uid) end,
    'asOf', statement_timestamp());
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_my_service_capacity_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=private.provider_capacity_actor_v1(); rows jsonb;
BEGIN
 SELECT coalesce(jsonb_agg(jsonb_build_object('categoryId',c.category_id,'label',c.label,'capacity',coalesce(d.capacity,'UNKNOWN'),'revision',coalesce(d.revision,0),'declaredAt',d.declared_at) ORDER BY c.label,c.category_id),'[]'::jsonb) INTO rows
 FROM private.provider_service_categories_v1(u) c LEFT JOIN LATERAL
 (SELECT x.capacity,x.revision,x.declared_at FROM private.provider_capacity_declarations_v1 x WHERE x.account_id=u AND x.category_id=c.category_id AND x.declaration_scope='PROFILE' ORDER BY x.revision DESC LIMIT 1) d ON true;
 RETURN jsonb_build_object('accountId',u,'services',rows,'authoritative',true);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_list_my_tasks()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare actor uuid:=auth.uid(); result jsonb;
begin
  if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if not public.rpc_storage_account_open() then raise exception 'ACCOUNT_NOT_OPEN' using errcode='42501'; end if;
  -- The only elevated reader: no caller-supplied account; enumerate ONLY this account's own tasks.
  -- Its document reader omits internal account IDs, close reason and private location data.
  select coalesce(jsonb_agg(public.rpc_read_task(n.id) order by n.created_at desc, n.id desc), '[]'::jsonb)
    into result from public.needs n where n.requester_account_id=actor;
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_need_candidates(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_need public.needs;
  v_selected_slots integer := 0;
  v_remaining_slots integer := 0;
  v_result jsonb;
begin
  if v_actor is null then
    raise exception using errcode='42501', message='AUTH_REQUIRED';
  end if;
  if p_need_id is null then
    raise exception using errcode='22023', message='NEED_ID_REQUIRED';
  end if;

  select n.* into v_need
  from public.needs n
  where n.id = p_need_id;

  if not found then
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;
  if v_need.requester_account_id <> v_actor then
    raise exception using errcode='42501', message='NOT_REQUESTER';
  end if;

  select coalesce(sum(s.covered_slots),0)::integer
  into v_selected_slots
  from public.need_selections s
  where s.need_id = p_need_id
    and s.status = 'SELECTED';

  v_remaining_slots := greatest(coalesce(v_need.required_slots,1) - v_selected_slots, 0);

  with candidate_rows as (
    select
      r.id as response_id,
      r.worker_profile_id,
      r.worker_account_id,
      r.status as raw_response_status,
      r.current_version,
      r.submitted_against_need_revision,
      r.submitted_at,
      v.need_revision as version_need_revision,
      v.content_hash,
      v.price_rsd,
      v.price_basis as application_price_basis,
      v.covered_slots,
      v.proposed_start_at,
      v.proposed_end_at,
      v.scope_note,
      snap.snapshot_schema,
      snap.pricing_mode as application_price_mode,
      snap.worker_team_capacity,
      snap.worker_skills,
      snap.worker_tools,
      snap.worker_licenses,
      snap.provider_capacity,
      snap.provider_capacity_category_id,
      snap.provider_capacity_revision,
      snap.execution_scope,
      snap.worker_vehicles,
      p.profile_status as current_profile_status,
      p.display_name as current_display_name,
      p.city as current_city,
      p.skills as current_skills,
      p.team_capacity as current_team_capacity,
      public.rpc_get_public_profile(r.worker_profile_id) as public_profile,
      exists(
        select 1
        from public.agreements a
        where a.selected_response_id = r.id
      ) as has_agreement
    from public.marketplace_responses r
    left join public.marketplace_response_versions v
      on v.response_id = r.id
     and v.version = r.current_version
    left join private.response_application_snapshots snap
      on snap.response_id = r.id
     and snap.response_version = r.current_version
    left join public.app_profiles p
      on p.id = r.worker_profile_id
     and p.kind = 'WORKER'
    where r.need_id = p_need_id
      and r.status <> 'DRAFT'
      -- A blocked pair (either direction) is absent from the requester's candidates.
      and not private.safety_pair_blocked(v_actor, r.worker_account_id)
  ), classified as (
    select
      c.*,
      states.candidate_state,
      CASE WHEN states.candidate_state<>'SELECTABLE' THEN false
        WHEN (private.taxonomy_need_mixed_declared_v2(v_need.id) OR (v_need.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(v_need.id,'REMOTE'))) THEN NOT coalesce(c.execution_scope=ANY(
          private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        WHEN c.execution_scope IS NOT NULL THEN c.execution_scope IS DISTINCT FROM (CASE WHEN v_need.execution_location_mode='REMOTE' THEN 'REMOTE'
          WHEN v_need.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
          OR NOT coalesce(c.execution_scope=ANY(private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        ELSE false END AS execution_scope_review_required
    from candidate_rows c
    join private.need_candidate_states_v5(p_need_id) states on states.response_id=c.response_id
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'responseId', c.response_id,
        'workerProfileId', c.worker_profile_id,
        'needRevision', v_need.revision,
        'responseNeedRevision', c.version_need_revision,
        'version', c.current_version,
        'contentHash', c.content_hash,
        'providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,
        'executionScope', c.execution_scope,
        'executionScopeReviewRequired', c.execution_scope_review_required,
        'state', c.candidate_state,
        'canSelect', c.candidate_state = 'SELECTABLE' and not c.execution_scope_review_required and coalesce(c.provider_capacity IN ('PRIVATE','BUSINESS') and c.provider_capacity_revision>0 and c.provider_capacity_category_id=v_need.category_id,false) and coalesce(c.application_price_basis = (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),false),
          'priceReviewRequired', c.application_price_basis is distinct from (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
        'priceRsd', c.price_rsd,
          'applicationPriceBasis', c.application_price_basis,
          'applicationPriceMode', c.application_price_mode,
          'currency', 'RSD',
        'coveredSlots', c.covered_slots,
        'remainingSlots', v_remaining_slots,
        'proposedStartAt', c.proposed_start_at,
        'proposedEndAt', c.proposed_end_at,
        'scopeNote', coalesce(c.scope_note,''),
        'publicProfile', c.public_profile,
        'applicationEvidence', case
          when c.snapshot_schema is null then jsonb_build_object(
            'schema','LEGACY_UNPROVEN',
            'teamCapacity',null,
            'skills',null,
            'tools',null,
            'licenses',null,
            'vehicles',null
          )
          else jsonb_build_object(
            'schema',c.snapshot_schema,
            'teamCapacity',c.worker_team_capacity,
            'skills',to_jsonb(c.worker_skills),
            'tools',to_jsonb(c.worker_tools),
            'licenses',to_jsonb(c.worker_licenses),
            'vehicles',to_jsonb(c.worker_vehicles)
          )
        end
      )
      order by c.submitted_at asc nulls last, c.response_id
    ),
    '[]'::jsonb
  )
  into v_result
  from classified c;

  -- CAL01: boolean only, behind the existing owner-scoped reader; no foreign agreement details.
  select coalesce(jsonb_agg(item || jsonb_build_object('calendarConflict',
    private.application_calendar_conflict_v1((item->>'responseId')::uuid)) order by ord), '[]'::jsonb)
  into v_result from jsonb_array_elements(v_result) with ordinality as entries(item,ord);
  select coalesce(jsonb_agg(item || case when item->>'calendarConflict'='true' then '{"canSelect":false}'::jsonb else '{}'::jsonb end order by ord),'[]'::jsonb)
  into v_result from jsonb_array_elements(v_result) with ordinality as entries(item,ord);

  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_need_candidates_page(p_need_id uuid, p_limit integer DEFAULT 30, p_after_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_need public.needs;
  v_selected_slots integer := 0;
  v_remaining_slots integer := 0;
  v_items jsonb;
  v_has_more boolean;
  v_total bigint;
begin
  if v_actor is null then
    raise exception using errcode='42501', message='AUTH_REQUIRED';
  end if;
  if p_need_id is null then
    raise exception using errcode='22023', message='NEED_ID_REQUIRED';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 100 or (p_after_at is null) <> (p_after_id is null) then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;

  select n.* into v_need
  from public.needs n
  where n.id = p_need_id;

  if not found then
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;
  if v_need.requester_account_id <> v_actor then
    raise exception using errcode='42501', message='NOT_REQUESTER';
  end if;

  select coalesce(sum(s.covered_slots),0)::integer
  into v_selected_slots
  from public.need_selections s
  where s.need_id = p_need_id
    and s.status = 'SELECTED';

  v_remaining_slots := greatest(coalesce(v_need.required_slots,1) - v_selected_slots, 0);

  -- EX-04 S4 (A11). The same candidate document rpc_list_need_candidates returns, in its order (submission, then id), one keyset page at a time. The keys of the whole set are read
  -- with only the blocked-pair check; the state, the public profile and the evidence are computed for the candidates of THIS page only, so the work of a page does not grow with the task's applications.
  with keys as materialized (
    select r.id as response_id, coalesce(r.submitted_at, r.created_at) as sort_at
    from public.marketplace_responses r
    where r.need_id = p_need_id
      and r.status <> 'DRAFT'
      -- A blocked pair (either direction) is absent before paging: keyset cursor and total stay consistent.
      and not private.safety_pair_blocked(v_actor, r.worker_account_id)
  ), page as materialized (
    select k.response_id, k.sort_at
    from keys k
    where p_after_at is null or (k.sort_at, k.response_id) > (p_after_at, p_after_id)
    order by k.sort_at, k.response_id
    limit p_limit + 1
  ), shown as materialized (
    select pg.response_id, pg.sort_at
    from page pg
    order by pg.sort_at, pg.response_id
    limit p_limit
  ), candidate_rows as (
    select
      r.id as response_id,
      sh.sort_at,
      r.worker_profile_id,
      r.worker_account_id,
      r.current_version,
      v.need_revision as version_need_revision,
      v.content_hash,
      v.price_rsd,
      v.price_basis as application_price_basis,
      v.covered_slots,
      v.proposed_start_at,
      v.proposed_end_at,
      v.scope_note,
      snap.snapshot_schema,
      snap.pricing_mode as application_price_mode,
      snap.worker_team_capacity,
      snap.worker_skills,
      snap.worker_tools,
      snap.worker_licenses,
      snap.provider_capacity,
      snap.provider_capacity_category_id,
      snap.provider_capacity_revision,
      snap.execution_scope,
      snap.worker_vehicles
    from shown sh
    join public.marketplace_responses r on r.id = sh.response_id
    left join public.marketplace_response_versions v
      on v.response_id = r.id
     and v.version = r.current_version
    left join private.response_application_snapshots snap
      on snap.response_id = r.id
     and snap.response_version = r.current_version
  ), classified as (
    select
      c.*,
      states.candidate_state,
      CASE WHEN states.candidate_state<>'SELECTABLE' THEN false
        WHEN (private.taxonomy_need_mixed_declared_v2(v_need.id) OR (v_need.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(v_need.id,'REMOTE'))) THEN NOT coalesce(c.execution_scope=ANY(
          private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        WHEN c.execution_scope IS NOT NULL THEN c.execution_scope IS DISTINCT FROM (CASE WHEN v_need.execution_location_mode='REMOTE' THEN 'REMOTE'
          WHEN v_need.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
          OR NOT coalesce(c.execution_scope=ANY(private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        ELSE false END AS execution_scope_review_required
    from candidate_rows c
    join private.need_candidate_states_v5(p_need_id, (select array_agg(sh.response_id) from shown sh)) states on states.response_id = c.response_id
  )
  select
    (select coalesce(
      jsonb_agg(
        jsonb_build_object(
          'responseId', c.response_id,
          'workerProfileId', c.worker_profile_id,
          'needRevision', v_need.revision,
          'responseNeedRevision', c.version_need_revision,
          'version', c.current_version,
          'contentHash', c.content_hash,
        'providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,
        'executionScope', c.execution_scope,
        'executionScopeReviewRequired', c.execution_scope_review_required,
          'state', c.candidate_state,
          'canSelect', c.candidate_state = 'SELECTABLE' and not c.execution_scope_review_required and coalesce(c.provider_capacity IN ('PRIVATE','BUSINESS') and c.provider_capacity_revision>0 and c.provider_capacity_category_id=v_need.category_id,false) and coalesce(c.application_price_basis = (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),false),
          'priceReviewRequired', c.application_price_basis is distinct from (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
          'priceRsd', c.price_rsd,
          'applicationPriceBasis', c.application_price_basis,
          'applicationPriceMode', c.application_price_mode,
          'currency', 'RSD',
          'coveredSlots', c.covered_slots,
          'remainingSlots', v_remaining_slots,
          'proposedStartAt', c.proposed_start_at,
          'proposedEndAt', c.proposed_end_at,
          'scopeNote', coalesce(c.scope_note,''),
          'publicProfile', public.rpc_get_public_profile(c.worker_profile_id),
          'applicationEvidence', case
            when c.snapshot_schema is null then jsonb_build_object(
              'schema','LEGACY_UNPROVEN',
              'teamCapacity',null,
              'skills',null,
              'tools',null,
              'licenses',null,
              'vehicles',null
            )
            else jsonb_build_object(
              'schema',c.snapshot_schema,
              'teamCapacity',c.worker_team_capacity,
              'skills',to_jsonb(c.worker_skills),
              'tools',to_jsonb(c.worker_tools),
              'licenses',to_jsonb(c.worker_licenses),
              'vehicles',to_jsonb(c.worker_vehicles)
            )
          end,
          'sortAt', c.sort_at
        )
        order by c.sort_at, c.response_id
      ),
      '[]'::jsonb) from classified c),
    (select count(*) from page) > p_limit,
    -- The total rides with the first page; a later page does not pay for it again.
    case when p_after_at is null then (select count(*) from keys) end
  into v_items, v_has_more, v_total;

  -- CAL01: boolean only, behind the existing owner-scoped reader; no foreign agreement details.
  select coalesce(jsonb_agg(item || jsonb_build_object('calendarConflict',
    private.application_calendar_conflict_v1((item->>'responseId')::uuid)) order by ord), '[]'::jsonb)
  into v_items from jsonb_array_elements(v_items) with ordinality as entries(item,ord);
  select coalesce(jsonb_agg(item || case when item->>'calendarConflict'='true' then '{"canSelect":false}'::jsonb else '{}'::jsonb end order by ord),'[]'::jsonb)
  into v_items from jsonb_array_elements(v_items) with ordinality as entries(item,ord);

  return jsonb_build_object(
    'items', v_items,
    'hasMore', v_has_more,
    'counts', case when p_after_at is null then jsonb_build_object('total', v_total) end,
    'asOf', statement_timestamp());
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_open_tasks_v3(p_bbox jsonb DEFAULT NULL::jsonb, p_filters jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT 50, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_filters jsonb := coalesce(p_filters, '{}'::jsonb);
  v_west numeric; v_south numeric; v_east numeric; v_north numeric;
  v_env extensions.geography;
  v_category text; v_price_mode text; v_remote text := 'INCLUDE';
  v_starts_from timestamptz; v_starts_to timestamptz;
  v_items jsonb;
  v_need_id uuid;
  v_home_preview boolean := false;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 200 or (p_before_at is null) <> (p_before_id is null) then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;

  if jsonb_typeof(v_filters) is distinct from 'object'
     or v_filters - array['category','priceMode','remote','startsFrom','startsTo','needId','homePreview'] <> '{}'::jsonb then
    raise exception 'INVALID_FILTER' using errcode = '22023';
  end if;
  -- Home is a bounded public preview, not matching or a marketplace count.
  -- Reject mixed filters/cursors so ownership and eligibility are applied before the limit.
  if v_filters ? 'homePreview' then
    if v_filters->'homePreview' is distinct from 'true'::jsonb
       or v_filters - 'homePreview' <> '{}'::jsonb or p_limit <> 3
       or p_bbox is not null or p_before_at is not null or p_before_id is not null then
      raise exception 'INVALID_FILTER' using errcode = '22023';
    end if;
    v_home_preview := true;
  end if;
  -- Exact public landing is a separate mode, not another arbitrary search combination.
  -- Retain the existing page validation above, including paired cursor validation.
  if v_filters ? 'needId' then
    if jsonb_typeof(v_filters->'needId') is distinct from 'string'
       or (v_filters->>'needId') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
       or v_filters - 'needId' <> '{}'::jsonb
       or p_bbox is not null or p_before_at is not null or p_before_id is not null then
      raise exception 'INVALID_FILTER' using errcode = '22023';
    end if;
    v_need_id := (v_filters->>'needId')::uuid;
  end if;
  if v_filters ? 'category' then
    if jsonb_typeof(v_filters->'category') <> 'string' or btrim(v_filters->>'category') = ''
       or char_length(v_filters->>'category') > 120 then raise exception 'INVALID_FILTER' using errcode = '22023'; end if;
    v_category := btrim(v_filters->>'category');
  end if;
  if v_filters ? 'priceMode' then
    if jsonb_typeof(v_filters->'priceMode') <> 'string' or v_filters->>'priceMode' not in ('MY_PRICE','OFFERS') then
      raise exception 'INVALID_FILTER' using errcode = '22023'; end if;
    v_price_mode := v_filters->>'priceMode';
  end if;
  if v_filters ? 'remote' then
    if jsonb_typeof(v_filters->'remote') <> 'string' or v_filters->>'remote' not in ('INCLUDE','ONLY','EXCLUDE')
       or (p_bbox is not null and v_filters->>'remote' <> 'EXCLUDE') then
      raise exception 'INVALID_FILTER' using errcode = '22023'; end if;
    v_remote := v_filters->>'remote';
  end if;
  begin
    if v_filters ? 'startsFrom' then
      if jsonb_typeof(v_filters->'startsFrom') <> 'string' then raise exception 'INVALID_FILTER' using errcode = '22023'; end if;
      v_starts_from := (v_filters->>'startsFrom')::timestamptz;
    end if;
    if v_filters ? 'startsTo' then
      if jsonb_typeof(v_filters->'startsTo') <> 'string' then raise exception 'INVALID_FILTER' using errcode = '22023'; end if;
      v_starts_to := (v_filters->>'startsTo')::timestamptz;
    end if;
  exception when data_exception then
    raise exception 'INVALID_FILTER' using errcode = '22023';
  end;

  if p_bbox is not null then
    if jsonb_typeof(p_bbox) <> 'object'
       or p_bbox - array['west','south','east','north'] <> '{}'::jsonb
       or not (p_bbox ?& array['west','south','east','north'])
       or jsonb_typeof(p_bbox->'west') <> 'number' or jsonb_typeof(p_bbox->'south') <> 'number'
       or jsonb_typeof(p_bbox->'east') <> 'number' or jsonb_typeof(p_bbox->'north') <> 'number' then
      raise exception 'INVALID_BBOX' using errcode = '22023';
    end if;
    v_west := (p_bbox->>'west')::numeric; v_south := (p_bbox->>'south')::numeric;
    v_east := (p_bbox->>'east')::numeric; v_north := (p_bbox->>'north')::numeric;
    if v_west < -180 or v_east > 180 or v_south < -90 or v_north > 90
       or v_west >= v_east or v_south >= v_north
       or v_north - v_south > 3 or v_east - v_west > 5 then
      raise exception 'INVALID_BBOX' using errcode = '22023';
    end if;
    -- The index filters on the coarse point, which lies within one hundredth of a degree of the
    -- finer one; the margin keeps a task whose fine pin is inside the viewport from being cut off at
    -- its edge. The numeric comparison below is the exact test.
    v_env := extensions.ST_MakeEnvelope(
      greatest(v_west - 0.01, -180)::double precision, greatest(v_south - 0.01, -90)::double precision,
      least(v_east + 0.01, 180)::double precision, least(v_north + 0.01, 90)::double precision, 4326)::extensions.geography;
  end if;

  select coalesce(jsonb_agg(q.item order by q.published_at desc, q.id desc), '[]'::jsonb) into v_items
  from (
    select n.published_at, n.id, jsonb_build_object(
      'id', n.id, 'sortAt', n.published_at, 'publishedAt', n.published_at, 'revision', n.revision,
      'title', n.title, 'category', n.category, 'status', n.status,
      'scheduleKind', n.schedule_kind, 'startsAt', n.starts_at, 'endsAt', n.ends_at,
      'executionLocationMode', n.execution_location_mode,
      'taskCountryCode', n.task_country_code, 'taskTimezone', n.task_timezone,
      'verifiedIdentityRequired', n.verified_identity_required,
      'approximateCity', nullif(btrim(n.approximate_city), ''), 'approximateArea', nullif(btrim(n.approximate_area), ''),
      'pin', case when n.approximate_lat is null or n.approximate_lng is null then null
        else jsonb_build_object('lat', n.approximate_lat, 'lng', n.approximate_lng, 'precision', 'COARSE_1KM') end,
      'requiredSlots', n.required_slots, 'coveredSlots', n.covered_now,
      'requiredSkills', to_jsonb(n.required_skills), 'requiredTools', to_jsonb(n.required_tools),
      'requiredVehicles', to_jsonb(n.required_vehicles), 'requiredLicenses', to_jsonb(n.required_licenses),
      'minimumExperienceYears', n.minimum_experience_years,
      'priceMode', n.mode, 'requesterPriceRsd', n.requester_price_rsd, 'priceBasis', n.price_basis,
      'requesterProfileId', n.requester_profile_id,
      'responseDeadline', null,
      'acceptsApplications', n.required_slots > n.covered_now,
      'publicTopology', (select g.public_topology from public.need_geography g where g.need_id = n.id),
      'criticalConditions', (select to_jsonb(d.critical_conditions) from public.need_requirement_details d where d.need_id = n.id)
    ) as item
    from (
      -- Parameter-only gates select the ordinary viewport/list branch or exact-ID branch.
      -- Ordinary predicates and page limits are unchanged; exact landing uses the existing PK.
      (select m.id, m.requester_profile_id, m.status, m.title, m.description, m.category, m.approximate_city, m.approximate_area, m.approximate_lat, m.approximate_lng, m.schedule_kind, m.starts_at, m.ends_at, m.required_slots, m.mode, m.requester_price_rsd, m.required_skills, m.required_tools, m.required_vehicles, m.verified_identity_required, m.public_photo_paths, m.revision, m.published_at, m.created_at, m.updated_at, m.minimum_experience_years, m.execution_location_mode, m.approx_geog, m.required_licenses, m.remaining_search_closed_at, m.task_country_code, m.task_timezone, m.price_basis, public.covered_slots(jsonb_populate_record(null::public.needs, jsonb_build_object('id', m.id))) as covered_now from public.needs m
        where v_need_id is null and p_bbox is not null
          and m.status in ('PUBLISHED','SELECTION')
          and m.published_at is not null
          and m.remaining_search_closed_at is null
          and public.need_time_open_v1(m.schedule_kind,m.starts_at,m.ends_at,m.published_at,m.task_timezone,statement_timestamp())
          and m.approx_geog OPERATOR(extensions.&&) v_env
          and m.approximate_lat between v_south - 0.01 and v_north + 0.01
          and m.approximate_lng between v_west - 0.01 and v_east + 0.01
        and (v_category is null or m.category = v_category)
        and (v_price_mode is null or m.mode = v_price_mode)
        and (v_starts_from is null or m.starts_at >= v_starts_from)
        and (v_starts_to is null or m.starts_at <= v_starts_to)
        and (p_before_at is null or (m.published_at, m.id) < (p_before_at, p_before_id))
      order by m.published_at desc, m.id desc
      limit p_limit + 1)
      union all
      (select m.id, m.requester_profile_id, m.status, m.title, m.description, m.category, m.approximate_city, m.approximate_area, m.approximate_lat, m.approximate_lng, m.schedule_kind, m.starts_at, m.ends_at, m.required_slots, m.mode, m.requester_price_rsd, m.required_skills, m.required_tools, m.required_vehicles, m.verified_identity_required, m.public_photo_paths, m.revision, m.published_at, m.created_at, m.updated_at, m.minimum_experience_years, m.execution_location_mode, m.approx_geog, m.required_licenses, m.remaining_search_closed_at, m.task_country_code, m.task_timezone, m.price_basis, public.covered_slots(jsonb_populate_record(null::public.needs, jsonb_build_object('id', m.id))) as covered_now from public.needs m
        where v_need_id is null and p_bbox is null
          and m.status in ('PUBLISHED','SELECTION')
          and m.published_at is not null
          and m.remaining_search_closed_at is null
          and public.need_time_open_v1(m.schedule_kind,m.starts_at,m.ends_at,m.published_at,m.task_timezone,statement_timestamp())
          and (not v_home_preview or (
            not exists (select 1 from public.app_profiles own_profile
              where own_profile.id = m.requester_profile_id and own_profile.account_id = v_uid)
            and m.required_slots > public.covered_slots(jsonb_populate_record(null::public.needs, jsonb_build_object('id', m.id)))
          ))
          and (v_remote = 'INCLUDE'
            or (v_remote = 'ONLY' and m.execution_location_mode = 'REMOTE')
            or (v_remote = 'EXCLUDE' and m.execution_location_mode <> 'REMOTE'))
        and (v_category is null or m.category = v_category)
        and (v_price_mode is null or m.mode = v_price_mode)
        and (v_starts_from is null or m.starts_at >= v_starts_from)
        and (v_starts_to is null or m.starts_at <= v_starts_to)
        and (p_before_at is null or (m.published_at, m.id) < (p_before_at, p_before_id))
      order by m.published_at desc, m.id desc
      limit p_limit + 1)
      union all
      -- A primary-key predicate bounds exact landing to one candidate before the shared
      -- public JSON projection. Ordinary list/map branches are disabled in this mode.
      (select m.id, m.requester_profile_id, m.status, m.title, m.description, m.category, m.approximate_city, m.approximate_area, m.approximate_lat, m.approximate_lng, m.schedule_kind, m.starts_at, m.ends_at, m.required_slots, m.mode, m.requester_price_rsd, m.required_skills, m.required_tools, m.required_vehicles, m.verified_identity_required, m.public_photo_paths, m.revision, m.published_at, m.created_at, m.updated_at, m.minimum_experience_years, m.execution_location_mode, m.approx_geog, m.required_licenses, m.remaining_search_closed_at, m.task_country_code, m.task_timezone, m.price_basis, public.covered_slots(jsonb_populate_record(null::public.needs, jsonb_build_object('id', m.id))) as covered_now from public.needs m
        where v_need_id is not null and m.id = v_need_id
          and m.status in ('PUBLISHED','SELECTION')
          and m.published_at is not null
          and m.remaining_search_closed_at is null
          and public.need_time_open_v1(m.schedule_kind,m.starts_at,m.ends_at,m.published_at,m.task_timezone,statement_timestamp())
        limit 1)
    ) n
    order by n.published_at desc, n.id desc
    limit p_limit + 1
  ) q;

  return jsonb_build_object(
    'items', case when jsonb_array_length(v_items) > p_limit then v_items - p_limit else v_items end,
    'hasMore', jsonb_array_length(v_items) > p_limit,
    'asOf', statement_timestamp());
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_owned_ai_history_messages_v1(p_purpose text, p_conversation_id uuid, p_before_message_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  owner_id uuid := auth.uid();
  conversation_status text;
  before_sequence bigint;
  result_rows jsonb := '[]'::jsonb;
  next_before_message_id uuid := null;
  item record;
  row_count integer := 0;
begin
  if owner_id is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  perform private.closure_assert_open(owner_id);
  if p_purpose is null or p_purpose not in ('NEED_INTAKE','PROFILE')
  then raise exception 'AI_HISTORY_PURPOSE_INVALID' using errcode='22023'; end if;
  if p_conversation_id is null
  then raise exception 'AI_HISTORY_CONVERSATION_INVALID' using errcode='22023'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 50
  then raise exception 'AI_HISTORY_LIMIT_INVALID' using errcode='22023'; end if;

  -- SECURITY DEFINER bypasses RLS. Check the account and canonical H1 membership
  -- explicitly on every page; legacy task records and sessionless PROFILEs stay out.
  select c.status into conversation_status
  from public.ai_conversations c
  where c.id = p_conversation_id and c.account_id = owner_id and c.purpose = p_purpose
    and (p_purpose <> 'NEED_INTAKE' or c.fact_schema_version = 'NEED_FACT_V2')
    and (p_purpose <> 'PROFILE' or exists(
      select 1 from private.worker_ai_sessions s
      where s.conversation_id = c.id and s.account_id = owner_id))
  for share of c;
  if not found then raise exception 'AI_HISTORY_NOT_FOUND' using errcode='42501'; end if;
  if conversation_status not in ('COMPLETED','ABANDONED')
  then raise exception 'AI_HISTORY_NOT_CLOSED' using errcode='42501'; end if;

  -- The global identity sequence is internal only. A cursor must name an owned
  -- message in this exact conversation; foreign and unknown IDs fail alike.
  if p_before_message_id is not null then
    select m.sequence_no into before_sequence
    from public.ai_messages m
    where m.id = p_before_message_id and m.account_id = owner_id
      and m.conversation_id = p_conversation_id
      and m.role in ('USER','ASSISTANT');
    if not found then raise exception 'AI_HISTORY_CURSOR_INVALID' using errcode='22023'; end if;
  end if;

  for item in
    select m.id, m.role, m.body, m.created_at
    from public.ai_messages m
    where m.account_id = owner_id and m.conversation_id = p_conversation_id
      and m.role in ('USER','ASSISTANT')
      and (before_sequence is null or m.sequence_no < before_sequence)
    order by m.sequence_no desc
    limit p_limit + 1
  loop
    row_count := row_count + 1;
    if row_count > p_limit then exit; end if;
    result_rows := result_rows || jsonb_build_array(jsonb_build_object(
      'id', item.id, 'role', item.role, 'body', item.body, 'createdAt', item.created_at
    ));
    next_before_message_id := item.id;
  end loop;
  if row_count <= p_limit then next_before_message_id := null; end if;
  return jsonb_build_object(
    'schemaVersion', 'AI_HISTORY_MESSAGES_V1', 'accountId', owner_id,
    'purpose', p_purpose, 'conversationId', p_conversation_id,
    'status', conversation_status, 'observedAt', statement_timestamp(),
    'rows', result_rows, 'hasMore', row_count > p_limit,
    'nextBeforeMessageId', next_before_message_id, 'authoritative', true
  );
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_list_owned_ai_history_v1(p_purpose text, p_before_created_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 20)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  owner_id uuid := auth.uid();
  result_rows jsonb := '[]'::jsonb;
  next_cursor jsonb := null;
  item record;
  row_count integer := 0;
  row_title text;
  title_source text;
begin
  if owner_id is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  perform private.closure_assert_open(owner_id);
  if p_purpose is null or p_purpose not in ('NEED_INTAKE','PROFILE')
  then raise exception 'AI_HISTORY_PURPOSE_INVALID' using errcode='22023'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 20
  then raise exception 'AI_HISTORY_LIMIT_INVALID' using errcode='22023'; end if;
  if (p_before_created_at is null) <> (p_before_id is null)
  then raise exception 'AI_HISTORY_CURSOR_INVALID' using errcode='22023'; end if;

  for item in
    select c.id, c.created_at, c.completed_at, c.retention_abandoned_at, c.status, c.bound_need_id,
      n.title as linked_title,
      (select f.fact_value #>> '{}'
       from public.ai_structured_facts f
       where p_purpose = 'NEED_INTAKE' and f.account_id = owner_id and f.conversation_id = c.id
         and f.fact_key = 'need.title' and f.fact_schema_version = 'NEED_FACT_V2'
         and f.value_type = 'TEXT' and f.scope = 'NEED_DRAFT' and f.status = 'CONFIRMED'
         and f.superseded_at is null and jsonb_typeof(f.fact_value) = 'string'
       order by f.created_at desc, f.id desc limit 1) as confirmed_title,
      (p_purpose = 'PROFILE' and exists(
        select 1 from private.worker_ai_reviews r
        join private.worker_ai_saves s on s.review_id = r.id and s.account_id = owner_id
        where r.conversation_id = c.id and r.account_id = owner_id)) as has_saved_profile
    from public.ai_conversations c
    left join public.needs n on n.id = c.bound_need_id and n.requester_account_id = owner_id
    where c.account_id = owner_id and c.purpose = p_purpose
      and (p_purpose <> 'NEED_INTAKE' or c.fact_schema_version = 'NEED_FACT_V2')
      and (p_purpose <> 'PROFILE' or exists(
        select 1 from private.worker_ai_sessions s
        where s.conversation_id = c.id and s.account_id = owner_id))
      and (p_before_created_at is null or (c.created_at, c.id) < (p_before_created_at, p_before_id))
    order by c.created_at desc, c.id desc
    limit p_limit + 1
  loop
    row_count := row_count + 1;
    if row_count > p_limit then exit; end if;
    row_title := null;
    title_source := 'GENERIC';
    if p_purpose = 'NEED_INTAKE' then
      row_title := nullif(btrim(item.linked_title), '');
      if row_title is not null and char_length(row_title) <= 140 and row_title !~ '[[:cntrl:]]' then
        title_source := 'LINKED_TASK_TITLE';
      else
        row_title := nullif(btrim(item.confirmed_title), '');
        if row_title is not null and char_length(row_title) <= 140 and row_title !~ '[[:cntrl:]]' then
          title_source := 'CONFIRMED_NEED_TITLE';
        end if;
      end if;
      if title_source <> 'GENERIC' then
        row_title := btrim(left(regexp_replace(row_title, '[[:space:]]+', ' ', 'g'), 80));
      else
        row_title := 'Razgovor o zadatku';
      end if;
    else
      -- Initial candidate inherits the current profile, so it cannot prove which services this session proposed.
      row_title := 'Razgovor o radnom profilu';
    end if;
    result_rows := result_rows || jsonb_build_array(jsonb_build_object(
      'conversationId', item.id,
      'createdAt', item.created_at,
      'closedAt', case when item.status = 'OPEN' then null
        else coalesce(item.completed_at, item.retention_abandoned_at) end,
      'status', item.status,
      'title', row_title,
      'titleSource', title_source,
      'hasSavedProfile', item.has_saved_profile,
      'visibility', 'VISIBLE',
      -- Both a new task conversation and a bound edit can resume by conversation ID;
      -- the owning screen still rechecks status, scope and revision before any write.
      'canContinue', item.status = 'OPEN',
      -- H2 is deployed and admitted by the owner-only closed transcript RPC.
      'canRead', item.status in ('COMPLETED','ABANDONED')
    ));
    next_cursor := jsonb_build_object('createdAt', item.created_at, 'conversationId', item.id);
  end loop;
  if row_count <= p_limit then next_cursor := null; end if;
  return jsonb_build_object(
    'schemaVersion', 'AI_HISTORY_V1', 'accountId', owner_id, 'purpose', p_purpose,
    'observedAt', statement_timestamp(), 'rows', result_rows,
    'nextCursor', next_cursor, 'authoritative', true
  );
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_list_received_reviews_v1(p_limit integer DEFAULT 20, p_after text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_limit integer;
  v_after_at timestamptz;
  v_after_id uuid;
  v_mode text;
  v_page jsonb;
  v_items jsonb;
  v_more boolean;
  v_total bigint;
  v_listed bigint;
begin
  -- PROFILE-TRUST (2026-10-07): the CALLER's received reviews, newest first, keyset paged (createdAt, reviewId), at most 50 a page.
  -- Every item is the caller's own Dogovor (agreementId, taskTitle). Which reviews are listed one by one is the owner's open
  -- decision (private.received_reviews_detail_v1(), default COMMENTED_ONLY: the accepted D12 default keeps star-only reviews
  -- aggregate-only); totalCount and notListedCount make the list add up to the public reviewCount.
  -- The comment follows the D12 reader rules (public.rpc_list_review_comments_v1) for the reviewed person as viewer, with the owner's
  -- decision A09 (2026-10-02): a hidden (moderated) comment, an author under a closure restriction, an author in another world and an
  -- author whose profile is not ACTIVE show no comment and no face; a comment whose AUTHOR blocked the caller IS shown with the
  -- author's face masked (agreementId stays, so it can be reported); a comment by someone the CALLER blocked is not shown and the
  -- face is masked. Only bilaterally published reviews enter this list or its totals.
  -- Comment moderation/visibility never edits the immutable published stars.
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if private.closure_account_restricted(v_actor) then raise exception 'ACCOUNT_CLOSING' using errcode = '42501'; end if;
  v_limit := least(greatest(coalesce(p_limit, 20), 1), 50);
  if p_after is not null then
    if p_after !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}[.][0-9]{6}Z[|][0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'INVALID_PAGE' using errcode = '22023';
    end if;
    begin
      v_after_at := split_part(p_after, '|', 1)::timestamptz;
      v_after_id := split_part(p_after, '|', 2)::uuid;
    exception when data_exception then
      raise exception 'INVALID_PAGE' using errcode = '22023';
    end;
  end if;
  v_mode := private.received_reviews_detail_v1();
  with base as (
    select rv.id, rv.created_at, rv.rating, rv.tags, rv.agreement_id,
      rv.reviewer_account_id = ag.requester_account_id as by_requester,
      n.title,
      ap.id as author_profile_id, ap.display_name as author_name, ap.avatar_path as author_avatar,
      coalesce(ap.profile_status = 'ACTIVE' and ap.kind in ('REQUESTER', 'WORKER'), false) as author_active,
      cm.review_id is not null as has_comment, cm.comment, cm.hidden_at,
      exists(select 1 from private.account_blocks b where b.active
              and b.blocker_account_id = rv.reviewer_account_id and b.blocked_account_id = v_actor) as author_blocked_me,
      exists(select 1 from private.account_blocks b where b.active
              and b.blocker_account_id = v_actor and b.blocked_account_id = rv.reviewer_account_id) as i_blocked_author,
      private.closure_account_restricted(rv.reviewer_account_id) as author_restricted,
      private.accounts_same_world(v_actor, rv.reviewer_account_id) as same_world
    from private.agreement_reviews rv
    join public.agreements ag on ag.id = rv.agreement_id
    join public.needs n on n.id = ag.need_id
    left join public.app_profiles ap
      on ap.id = case when rv.reviewer_account_id = ag.requester_account_id then ag.requester_profile_id else ag.worker_profile_id end
     and ap.account_id = rv.reviewer_account_id
    left join private.agreement_review_comments_v1 cm
      on cm.review_id = rv.id and cm.author_account_id = rv.reviewer_account_id and cm.target_account_id = rv.target_account_id
    where rv.target_account_id = v_actor
      and private.agreement_review_published_v1(rv.id)
  ), decided as (
    select b.*,
      (b.author_active and not b.author_restricted and b.same_world and not b.author_blocked_me and not b.i_blocked_author) as face_visible,
      (b.has_comment and b.hidden_at is null and b.author_active and not b.author_restricted and b.same_world
        and not b.i_blocked_author) as comment_visible
    from base b
  ), listed as (
    select d.* from decided d where v_mode = 'ALL' or d.comment_visible
  ), page as (
    select l.* from listed l
     where v_after_at is null or (l.created_at, l.id) < (v_after_at, v_after_id)
     order by l.created_at desc, l.id desc
     limit v_limit + 1
  )
  select
    (select coalesce(jsonb_agg(jsonb_build_object(
        'reviewId', p.id,
        'rating', p.rating,
        'tags', to_jsonb(p.tags),
        'createdAt', p.created_at,
        'agreementId', p.agreement_id,
        'taskTitle', p.title,
        'receivedAs', case when p.by_requester then 'WORKER' else 'REQUESTER' end,
        'reviewer', case when p.face_visible
          then jsonb_build_object('profileId', p.author_profile_id, 'role', case when p.by_requester then 'REQUESTER' else 'WORKER' end,
                                  'displayName', nullif(btrim(p.author_name), ''), 'avatarPath', p.author_avatar, 'masked', false)
          else jsonb_build_object('profileId', null, 'role', case when p.by_requester then 'REQUESTER' else 'WORKER' end,
                                  'displayName', null, 'avatarPath', null, 'masked', true) end,
        'comment', case when p.comment_visible then p.comment end,
        'cursor', to_char(p.created_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') || '|' || p.id::text)
        order by p.created_at desc, p.id desc), '[]'::jsonb) from page p),
    (select count(*) from decided),
    (select count(*) from listed)
  into v_page, v_total, v_listed;
  v_more := jsonb_array_length(v_page) > v_limit;
  if v_more then v_page := v_page - v_limit; end if;
  select coalesce(jsonb_agg(e.item - 'cursor' order by e.ord), '[]'::jsonb) into v_items
    from jsonb_array_elements(v_page) with ordinality e(item, ord);
  return jsonb_build_object(
    'schema', 'RECEIVED_REVIEWS_V1',
    'mode', v_mode,
    'items', v_items,
    'hasMore', v_more,
    'nextAfter', case when v_more then v_page->(v_limit - 1)->>'cursor' end,
    'limit', v_limit,
    'totalCount', v_total,
    'notListedCount', v_total - v_listed,
    'asOf', statement_timestamp(),
    'authoritative', true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_review_comments_v1(p_profile_id uuid, p_limit integer DEFAULT 20, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_actor uuid:=auth.uid(); v_profile public.app_profiles; v_limit integer; v_after_at timestamptz; v_after_id uuid; v_items jsonb; v_more boolean;
begin
 -- D12: the gated reader of the written comments ABOUT the person whose public profile is open. One paged, account-level list (a review is account-level reputation, both roles pooled);
 -- only bilaterally published reviews that carry a visible comment appear (a star-only review has no text row, but the public count and average still include it, so for a small count the rating of a star-only review can be inferred by subtraction from the
 -- listed ratings: an owner-visible consequence, README_D12_CANDIDATE.md); stars, the count and the average are never changed by anything here.
 -- DESIGN DEFAULT D-DEC-7 (the owner accepted the defaults of the design): ONE account-level list usable from both profile kinds, so the same reviewIds and texts appear under the REQUESTER and the WORKER profile of one person and each item names the role
 -- of its author: an observer who has seen both faces can LINK them by comparing lists. A role-scoped list is a function-only change (add: and the target role of the Agreement equals v_profile.kind) that needs no certificate move; it is NOT implemented here.
 if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_profile_id is null then raise exception 'PROFILE_ID_REQUIRED' using errcode='22023'; end if;
 v_limit:=least(greatest(coalesce(p_limit,20),1),50);
 if p_after is not null and jsonb_typeof(p_after)<>'null' then
  if jsonb_typeof(p_after)<>'object' or jsonb_typeof(p_after->'createdAt') is distinct from 'string' or jsonb_typeof(p_after->'reviewId') is distinct from 'string' then
   raise exception 'INVALID_PAGE' using errcode='22023';
  end if;
  begin
   v_after_at:=(p_after->>'createdAt')::timestamptz; v_after_id:=(p_after->>'reviewId')::uuid;
  exception when data_exception then raise exception 'INVALID_PAGE' using errcode='22023';
  end;
 end if;
 -- The gate stack of rpc_get_public_profile, in the same order and with the same safe failure: an ACTIVE profile only, closure-restricted viewer or subject, a blocked pair and another world all read as "nothing here".
 select p.* into v_profile from public.app_profiles p where p.id=p_profile_id and p.profile_status='ACTIVE' and p.kind in('REQUESTER','WORKER');
 if not found then return null; end if;
 if private.closure_account_restricted(v_actor) or private.closure_account_restricted(v_profile.account_id) then return null; end if;
 if private.safety_pair_blocked(v_actor,v_profile.account_id) then return null; end if;
 if not private.accounts_same_world(v_actor,v_profile.account_id) then return null; end if;
 -- Read-time gating of every row: a hidden comment, an author under a closure restriction, a pair VIEWER/author that is blocked either way (the viewer-versus-subject pair is gated above), another world, or an author profile that is not ACTIVE is not listed.
 -- DELIBERATELY NO viewer-independent block gate: a block between the author and the reviewed person must NOT remove the comment for third viewers, otherwise either party could censor or re-publish the text for everybody by toggling a block (the author edit/delete path
 -- the owner forbade, through a side door). It still hides the text from the one person who blocked its author, because that person is the VIEWER here. Hiding for everyone is the audited moderation HIDE only.
 -- KNOWN CONSEQUENCE (owner-visible, NOT decided here): the block is symmetric, so when the AUTHOR blocks the reviewed person (or blocked them before writing) that person is the viewer of a blocked pair and no longer sees the comment
 -- about them (nor its agreementId, so they cannot report it from here), is not notified, and every third viewer still sees it; the block costs the author nothing and the only remedy is the audited service-role HIDE. Options: README_D12_CANDIDATE.md.
 -- No write-time refusal exists for any of this (it would reveal a block); the author's profile is the face of the Agreement role in which the review was written. The only place an account id can appear is inside avatarPath, exactly as rpc_get_public_profile returns it.
 select coalesce(jsonb_agg(x.item order by x.created_at desc,x.review_id desc),'[]'::jsonb) into v_items from (
  select c.created_at,c.review_id,
   jsonb_build_object('reviewId',c.review_id,'rating',rv.rating,'comment',c.comment,'createdAt',c.created_at,
    'agreementId',case when v_actor=c.target_account_id then rv.agreement_id else null end,
    'author',jsonb_build_object('profileId',ap.id,'role',ap.kind,'displayName',nullif(btrim(ap.display_name),''),'avatarPath',ap.avatar_path)) as item
  from private.agreement_review_comments_v1 c
  join private.agreement_reviews rv on rv.id=c.review_id
  join public.agreements ag on ag.id=rv.agreement_id
  join public.app_profiles ap on ap.id=case when ag.requester_account_id=c.author_account_id then ag.requester_profile_id else ag.worker_profile_id end
   and ap.account_id=c.author_account_id
  where c.target_account_id=v_profile.account_id and c.hidden_at is null
   and private.agreement_review_published_v1(rv.id)
   and ap.profile_status='ACTIVE' and ap.kind in('REQUESTER','WORKER')
   and not private.closure_account_restricted(c.author_account_id)
   and not private.safety_pair_blocked(v_actor,c.author_account_id)
   and private.accounts_same_world(v_actor,c.author_account_id)
   and (v_after_at is null or (c.created_at,c.review_id)<(v_after_at,v_after_id))
  order by c.created_at desc,c.review_id desc
  limit v_limit+1
 ) x;
 v_more:=jsonb_array_length(v_items)>v_limit;
 if v_more then v_items:=v_items-v_limit; end if;
 return jsonb_build_object('profileId',v_profile.id,'items',v_items,'hasMore',v_more,
  'nextAfter',case when v_more then jsonb_build_object('createdAt',v_items->(v_limit-1)->'createdAt','reviewId',v_items->(v_limit-1)->'reviewId') else null end,
  'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_mark_activity_event_read(p_event_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid := auth.uid(); v_read_at timestamptz;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  update public.user_activity_events e set read_at=coalesce(read_at,statement_timestamp())
    where id=p_event_id and recipient_user_id=v_uid
      and exists(select 1 from public.notification_deliveries visible
        where visible.event_id=e.id and visible.recipient_user_id=v_uid
          and visible.channel='IN_APP' and visible.state<>'SUPPRESSED') returning read_at into v_read_at;
  if not found then raise exception 'EVENT_NOT_FOUND' using errcode='P0002'; end if;
  return v_read_at;
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_mark_agreement_messages_read(p_agreement_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid := auth.uid(); v_count integer;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_agreement_id is null then raise exception 'INVALID_AGREEMENT' using errcode = '22023'; end if;
  -- Only a party of this Dogovor may settle its notifications; anyone else is told what the workspace tells them.
  if not exists (select 1 from public.agreements a where a.id = p_agreement_id
                   and v_uid in (a.requester_account_id, a.worker_account_id)) then
    raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002';
  end if;
  -- The same visibility rule as rpc_mark_activity_event_read: only an event with an in-app delivery counts.
  update public.user_activity_events e set read_at = statement_timestamp()
    where e.recipient_user_id = v_uid and e.entity_type = 'AGREEMENT' and e.entity_id = p_agreement_id
      and e.event_type = 'MESSAGE_RECEIVED' and not(e.payload ? 'group_message_id') and e.read_at is null
      and exists (select 1 from public.notification_deliveries visible
        where visible.event_id = e.id and visible.recipient_user_id = v_uid
          and visible.channel = 'IN_APP' and visible.state <> 'SUPPRESSED');
  get diagnostics v_count = row_count;
  return v_count;
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_mark_displayed_agreement_messages_v1(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);changed integer;ag public.agreements;
begin
  ag:=private.agreement_photo_context_v5(u,p_agreement_id,null,false);
  if u is distinct from ag.requester_account_id and u is distinct from ag.worker_account_id then
    raise exception 'MEDIA_NOT_FOUND' using errcode='42501';
  end if;
  perform private.closure_assert_open(u);
  if p_message_ids is null or cardinality(p_message_ids) not between 1 and 50
    or array_ndims(p_message_ids)<>1 or array_lower(p_message_ids,1)<>1
    or array_position(p_message_ids,null) is not null
    or (select count(distinct id) from unnest(p_message_ids) id)<>cardinality(p_message_ids) then
    raise exception 'CHAT_DISPLAYED_IDS_INVALID' using errcode='22023';
  end if;
  -- Fail the entire batch before any write if even one ID is unknown or belongs
  -- to another Agreement. The client must supply actual viewability, not a page.
  if (select count(*) from public.agreement_messages m
    where m.agreement_id=p_agreement_id and m.id=any(p_message_ids))<>cardinality(p_message_ids) then
    raise exception 'CHAT_MESSAGE_NOT_AVAILABLE' using errcode='42501';
  end if;
  update public.user_activity_events e set read_at=statement_timestamp()
    from public.agreement_messages m
    where m.agreement_id=p_agreement_id and m.id=any(p_message_ids) and m.sender_account_id<>u
      and e.recipient_user_id=u and e.entity_type='AGREEMENT' and e.entity_id=p_agreement_id
      and e.event_type='MESSAGE_RECEIVED' and e.read_at is null
      and e.dedupe_key='agreement_message:'||m.id::text and e.payload->>'message_id'=m.id::text
      and exists(select 1 from public.notification_deliveries d
        where d.event_id=e.id and d.recipient_user_id=u and d.channel='IN_APP' and d.state<>'SUPPRESSED');
  get diagnostics changed=row_count;
  perform private.support_auth_v5(u);
  return jsonb_build_object('schema','AGREEMENT_MESSAGE_READ_V1','accountId',u,'agreementId',p_agreement_id,
    'displayedMessageIds',to_jsonb(p_message_ids),'markedEventCount',changed,'authoritative',true);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_mark_group_messages_read_v5(p_expected_user_id uuid, p_group_id uuid, p_message_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();g private.group_conversations_v5;changed integer;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_message_ids is null or cardinality(p_message_ids) not between 1 and 50 or array_position(p_message_ids,null) is not null then raise exception 'GROUP_MESSAGE_INVALID' using errcode='22023';end if;
 perform private.closure_assert_open(u);
 select * into g from private.group_conversations_v5 where id=p_group_id;
 if not found or not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 update private.group_message_visibility_v5 v set read_at=clock_timestamp() from private.group_messages_v5 m
 where v.message_id=m.id and m.group_id=g.id and v.account_id=u and v.message_id=any(p_message_ids) and v.read_at is null;
 get diagnostics changed=row_count;
 return jsonb_build_object('accountId',u,'groupId',g.id,'markedCount',changed,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_mark_inbox_read(p_through timestamp with time zone, p_role text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid := auth.uid(); v_count integer;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_through is null or p_through>statement_timestamp()
     or (p_role is not null and p_role not in ('REQUESTER','WORKER')) then
    raise exception 'INVALID_READ_BOUNDARY' using errcode='22023'; end if;
  update public.user_activity_events e set read_at=statement_timestamp()
    where recipient_user_id=v_uid and (p_role is null or recipient_role=p_role)
      and created_at<=p_through and read_at is null
      and exists(select 1 from public.notification_deliveries visible
        where visible.event_id=e.id and visible.recipient_user_id=v_uid
          and visible.channel='IN_APP' and visible.state<>'SUPPRESSED');
  get diagnostics v_count=row_count;
  return v_count;
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_mark_response_viewed(p_response_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare actor uuid:=auth.uid(); need_id uuid; n public.needs; r public.marketplace_responses;
begin
 if actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select x.need_id into need_id from public.marketplace_responses x where x.id=p_response_id;
 if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode='P0002'; end if;
 -- Need then Response: compatible with submit/selection/revision/cancellation.
 select * into n from public.needs where id=need_id for share;
 if not found or n.requester_account_id<>actor then raise exception 'NOT_REQUESTER' using errcode='42501'; end if;
 select * into r from public.marketplace_responses where id=p_response_id for update;
 if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode='P0002'; end if;
 if r.status='DRAFT' then raise exception 'RESPONSE_NOT_SUBMITTED' using errcode='P0001'; end if;
 if r.viewed_at is not null or r.status not in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') then return; end if;
 update public.marketplace_responses set status=case when status in('SUBMITTED','DELIVERED') then 'VIEWED' else status end,
  viewed_at=statement_timestamp() where id=r.id;
 perform private.emit_event(r.worker_account_id,'WORKER','RESPONSE_VIEWED','RESPONSE',r.id,r.current_version,
  'Prijava je pregledana','Naručilac je pregledao Vašu prijavu.',
  'response-viewed:'||r.id::text,'NORMAL',jsonb_build_object('needId',r.need_id,'responseId',r.id),null);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_mark_work_done(p_agreement_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid:=auth.uid();
  v_need_id uuid;
  n public.needs%rowtype;
  a public.agreements%rowtype;
  x public.agreement_execution%rowtype;
  deadline timestamptz;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;

  select ag.need_id into v_need_id from public.agreements ag where ag.id=p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;

  select * into n from public.needs nd where nd.id=v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;

  select * into a from public.agreements ag where ag.id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  if a.need_id<>n.id then raise exception 'AGREEMENT_NEED_MISMATCH' using errcode='P0001'; end if;
  if a.worker_account_id<>uid then raise exception 'ONLY_WORKER_CAN_MARK_DONE' using errcode='42501'; end if;

  select * into x from public.agreement_execution ex where ex.agreement_id=a.id for update;
  if not found then raise exception 'EXECUTION_NOT_FOUND' using errcode='P0002'; end if;
  if x.agreement_version<>a.current_version then
    raise exception 'EXECUTION_VERSION_MISMATCH' using errcode='P0001';
  end if;

  if a.status='CANCELLED' or x.state='CANCELLED' then
    raise exception 'AGREEMENT_CANCELLED' using errcode='P0001';
  end if;
  if a.status='COMPLETED' or x.state='COMPLETED' then
    raise exception 'AGREEMENT_ALREADY_COMPLETED' using errcode='P0001';
  end if;
  if a.status<>'CONFIRMED' then
    raise exception 'AGREEMENT_NOT_ACTIVE' using errcode='P0001',detail=a.status;
  end if;

  if x.state='AWAITING_REQUESTER' then
    if x.requester_deadline_at is null or x.worker_marked_done_at is null then
      raise exception 'COMPLETION_STATE_CORRUPT' using errcode='P0001';
    end if;
    return x.requester_deadline_at; -- exact replay, no UPDATE, no new event
  end if;

  if x.state<>'CONFIRMED' then
    raise exception 'EXECUTION_NOT_MARKABLE_DONE' using errcode='P0001',detail=x.state;
  end if;

  if exists(select 1 from public.agreement_change_proposals where agreement_id=a.id and status='PENDING') then
    raise exception 'AGREEMENT_CHANGE_PENDING' using errcode='P0001';
  end if;

  deadline:=statement_timestamp()+interval '48 hours';

  update public.agreement_execution ex
     set state='AWAITING_REQUESTER',
         worker_marked_done_at=statement_timestamp(),
         requester_deadline_at=deadline,
         updated_at=statement_timestamp()
   where ex.agreement_id=a.id
     and ex.state='CONFIRMED'
  returning ex.* into x;

  if not found then
    raise exception 'COMPLETION_TRANSITION_RACE' using errcode='P0001';
  end if;

  perform private.emit_event(
    a.requester_account_id,'REQUESTER','COMPLETION_REQUIRED',
    'AGREEMENT',a.id,a.current_version,
    'Završetak čeka Vašu potvrdu',
    'Uskočer je označio Dogovor kao završen.',
    'completion-required:'||a.id::text||':'||a.current_version::text,
    'NORMAL',
    jsonb_build_object('requesterDeadlineAt',deadline),
    deadline
  );

  return deadline;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_mark_work_done(p_agreement_id uuid, p_expected_terms_version integer)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  return public.rpc_mark_work_done(p_agreement_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_moderate_review_comment_service_v1(p_review_id uuid, p_action text, p_reason_code text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.agreement_review_comments_v1; v_agreement uuid; v_hide boolean;
begin
 -- D12 moderation (owner decision D-DEC-2): HIDE or RESTORE the TEXT of one comment, by the service role only, by an operator who acts on purpose (the owner, in a controlled test). There is no automatic
 -- trigger, no AI, no notification and no author action. Stars, the count, the average and ratingDue are never touched: only the two hide columns of the comment row change.
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_review_id is null or p_client_request_id is null or p_action is null or p_action not in('HIDE','RESTORE')
  or (p_action='HIDE' and (p_reason_code is null or p_reason_code !~ '^[A-Z][A-Z0-9_]{0,63}$'))
  or (p_action='RESTORE' and p_reason_code is not null) then
  raise exception 'REVIEW_COMMENT_MODERATION_INVALID' using errcode='22023';
 end if;
 v_hide:=p_action='HIDE';
 select * into c from private.agreement_review_comments_v1 where review_id=p_review_id for update;
 if not found then raise exception 'REVIEW_COMMENT_NOT_FOUND' using errcode='P0002'; end if;
 -- Idempotent by state: repeating the same action changes and writes nothing. HIDE under another reason needs a RESTORE first (a deterministic conflict: PT409, never the SQLSTATE that PostgREST retries without end).
 if v_hide and c.hidden_at is not null then
  if c.hidden_reason_code=p_reason_code then
   return jsonb_build_object('reviewId',c.review_id,'hidden',true,'reasonCode',c.hidden_reason_code,'changed',false,'authoritative',true);
  end if;
  raise exception 'REVIEW_COMMENT_MODERATION_CONFLICT' using errcode='PT409';
 end if;
 if not v_hide and c.hidden_at is null then
  return jsonb_build_object('reviewId',c.review_id,'hidden',false,'reasonCode',null,'changed',false,'authoritative',true);
 end if;
 perform set_config('uskoci.review_comment_moderation','on',true);
 update private.agreement_review_comments_v1
  set hidden_at=case when v_hide then clock_timestamp() else null end,
      hidden_reason_code=case when v_hide then p_reason_code else null end
  where review_id=c.review_id;
 perform set_config('uskoci.review_comment_moderation','off',true);
 select agreement_id into v_agreement from private.agreement_reviews where id=c.review_id;
 -- Audit: ids and the reason code only, never any text. The actor is the service role (no account), so the actor column stays empty.
 perform private.audit_marketplace(null,case when v_hide then 'AGREEMENT_REVIEW_COMMENT_HIDDEN' else 'AGREEMENT_REVIEW_COMMENT_RESTORED' end,'AGREEMENT',v_agreement,null,
  jsonb_build_object('reviewId',c.review_id,'reasonCode',coalesce(p_reason_code,c.hidden_reason_code),'requestId',p_client_request_id));
 return jsonb_build_object('reviewId',c.review_id,'hidden',v_hide,'reasonCode',case when v_hide then p_reason_code else null end,'changed',true,'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_my_work_stats_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_profile public.app_profiles;
  v_sent bigint;
  c jsonb;
begin
  -- PROFILE-TRUST (2026-10-07): the CALLER's own work funnel "Poslate prijave -> Dogovoreno -> Zavrseno" and reliability (same
  -- definition WORK_TRUST_V1 as the public trust read). No parameter: it can only ever answer for the caller. The number of
  -- applications is never part of any public read. applicationsSent = every application of the caller's worker profile that
  -- left the draft state (submitted, viewed, selected, not selected, withdrawn, expired, stale), any kind.
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if private.closure_account_restricted(v_actor) then raise exception 'ACCOUNT_CLOSING' using errcode = '42501'; end if;
  select p.* into v_profile from public.app_profiles p where p.account_id = v_actor and p.kind = 'WORKER';
  if not found then
    return jsonb_build_object('schema', 'MY_WORK_STATS_V1', 'hasWorkerProfile', false, 'profileId', null, 'profileStatus', null,
      'applicationsSent', 0, 'agreementsMade', 0, 'agreementsCompleted', 0, 'agreementsActive', 0,
      'cancelledByMe', 0, 'cancelledByRequester', 0, 'cancelledSideUnknown', 0,
      'reliabilityPercent', null, 'reliabilityState', 'TOO_FEW', 'reliabilityMinimum', 5, 'memberSince', null,
      'definition', 'WORK_TRUST_V1', 'asOf', statement_timestamp(), 'authoritative', true);
  end if;
  select count(*) into v_sent from public.marketplace_responses r
   where r.worker_account_id = v_actor and r.worker_profile_id = v_profile.id and r.status <> 'DRAFT';
  c := private.work_trust_counts_v1(v_profile.id);
  return jsonb_build_object(
    'schema', 'MY_WORK_STATS_V1',
    'hasWorkerProfile', true,
    'profileId', v_profile.id,
    'profileStatus', v_profile.profile_status,
    'applicationsSent', v_sent,
    'agreementsMade', (c->>'agreed')::bigint,
    'agreementsCompleted', (c->>'completed')::bigint,
    'agreementsActive', (c->>'active')::bigint,
    'cancelledByMe', (c->>'cancelledByWorker')::bigint,
    'cancelledByRequester', (c->>'cancelledByRequester')::bigint,
    'cancelledSideUnknown', (c->>'cancelledSideUnknown')::bigint,
    'reliabilityPercent', (c->>'reliabilityPercent')::integer,
    'reliabilityState', case when c->>'reliabilityPercent' is null then 'TOO_FEW' else 'AVAILABLE' end,
    'reliabilityMinimum', 5,
    'memberSince', to_char(date_trunc('month', v_profile.created_at at time zone 'Europe/Belgrade'), 'YYYY-MM-DD'),
    'definition', 'WORK_TRUST_V1',
    'asOf', statement_timestamp(),
    'authoritative', true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_open_worker_ai(p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); cid uuid; pid uuid; candidate jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023'; end if;
 perform private.closure_assert_open(u);
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-open:'||u::text,0));
 select s.conversation_id into cid from private.worker_ai_sessions s where s.account_id=u and s.open_request_id=p_client_request_id;
 if cid is not null then return private.worker_ai_document(cid); end if;
 select s.conversation_id into cid from private.worker_ai_sessions s join public.ai_conversations c on c.id=s.conversation_id
  where s.account_id=u and c.status='OPEN' order by s.created_at desc limit 1;
 if cid is not null then return private.worker_ai_document(cid); end if;
 select id into pid from public.app_profiles where account_id=u and kind='WORKER' for update;
 candidate:=private.worker_ai_initial(u); pid:=coalesce(pid,extensions.gen_random_uuid());
 insert into public.ai_conversations(account_id,purpose) values(u,'PROFILE') returning id into cid;
 insert into private.worker_ai_sessions(conversation_id,account_id,open_request_id,profile_id,base_hash,candidate)
 values(cid,u,p_client_request_id,pid,private.worker_ai_source_hash(u),candidate);
 return private.worker_ai_document(cid);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_patch_worker_ai(p_conversation_id uuid, p_expected_revision integer, p_patch jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; next_candidate jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 -- Only the account-name synchronization remains a manual draft operation.
 if jsonb_typeof(p_patch) is distinct from 'object' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
 if p_patch-'displayName'<>'{}'::jsonb or jsonb_typeof(p_patch->'displayName') is distinct from 'string'
    or length(btrim(p_patch->>'displayName'))<1 then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
 next_candidate:=private.worker_ai_patch(s.candidate,p_patch,s.profile_id,s.account_id,true);
 if next_candidate<>s.candidate then update private.worker_ai_sessions set candidate=next_candidate,provider_capacity_draft=private.worker_provider_capacity_draft_next_v1(s.provider_capacity_draft,next_candidate->'skills','{"services":[]}'::jsonb,'[]'::jsonb,null),revision=revision+1 where conversation_id=p_conversation_id; end if;
 return private.worker_ai_document(p_conversation_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_account_closure(p_expected_user_id uuid, p_expected_revision integer, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.account_closure_requests; c private.account_closure_commands; h text; facts jsonb; receipt jsonb;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 if p_client_request_id is null or p_expected_revision is null or p_expected_revision<0 or p_expected_revision>=2147483647 then
  raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023'; end if;
 h:=encode(extensions.digest(jsonb_build_object('account',u,'revision',p_expected_revision,'command','PREPARE')::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(private.closure_account_key(u));
 select * into c from private.account_closure_commands where account_id=u and client_request_id=p_client_request_id;
 if found then
  if c.input_hash<>h then raise exception 'REQUEST_ID_REUSED' using errcode='22023'; end if;
  return c.receipt||jsonb_build_object('idempotentReplay',true);
 end if;
 select * into r from private.account_closure_requests where account_id=u;
 if coalesce(r.revision,0)<>p_expected_revision then raise exception 'CLOSURE_REVISION_CONFLICT' using errcode='PT409'; end if;
 -- Never clear an already restricted/failed-execution stage by preparing again.
 if private.closure_account_restricted(u) then raise exception 'ACCOUNT_CLOSING' using errcode='42501'; end if;
 insert into private.account_closure_requests(account_id,state,revision)
 values(u,'REQUESTED',p_expected_revision+1)
 on conflict(account_id) do update set state='REQUESTED',revision=excluded.revision,updated_at=clock_timestamp()
 returning * into r;
 perform private.audit_marketplace(u,'ACCOUNT_CLOSURE_REQUESTED','ACCOUNT',u,r.revision,'{}');
 facts:=private.account_closure_preparation(u);
 update private.account_closure_requests set state=case when jsonb_array_length(facts->'blockers')>0 then 'BLOCKED' else 'NOT_READY' end,
  preparation=facts,prepared_at=(facts->>'observedAt')::timestamptz,updated_at=clock_timestamp() where account_id=u returning * into r;
 receipt:=private.account_closure_document(r)||jsonb_build_object('clientRequestId',p_client_request_id,'idempotentReplay',false);
 insert into private.account_closure_commands(account_id,client_request_id,input_hash,receipt) values(u,p_client_request_id,h,receipt);
 perform private.audit_marketplace(u,'ACCOUNT_CLOSURE_PREPARED','ACCOUNT',u,r.revision,jsonb_build_object('state',r.state));
 return receipt;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_ai_task_review_taxonomy(p_conversation_id uuid, p_response_deadline timestamp with time zone DEFAULT NULL::timestamp with time zone, p_location jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); c public.ai_conversations; n public.needs; profile_id uuid; source jsonb; source_fingerprint text;
 replacement jsonb; origin jsonb; old_location jsonb; location jsonb; review jsonb; facts jsonb:='[]'; item jsonb; k text; val jsonb;
 missing jsonb; policy jsonb; envelope jsonb; v_service text; v_mode text; v_scope text; v_projection jsonb; v_handoff jsonb; rid uuid:=extensions.gen_random_uuid(); expires timestamptz:=clock_timestamp()+interval '15 minutes';
 v_typed boolean;v_mixed boolean;v_slots jsonb;v_capture jsonb;
 geo_keys text[]:=array['need.task_country_code','need.task_geography','need.exact_address','need.access_notes','need.resolved_location'];
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(u);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 select * into c from public.ai_conversations where id=p_conversation_id for update;
 if not found or c.account_id<>u then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 if c.status<>'OPEN' or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2'
 then raise exception 'TASK_REVIEW_NOT_EDITABLE' using errcode='55000'; end if;
 if c.bound_need_id is not null then
  -- Match the canonical edit writer's conversation -> Need lock order.
  select * into n from public.needs where id=c.bound_need_id for update;
  if not found or n.requester_account_id<>u then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
  if n.status not in('DRAFT','PUBLISHED','SELECTION') then raise exception 'NEED_NOT_EDITABLE_PUBLIC_STATE' using errcode='55000'; end if;
  if c.need_edit_base_fingerprint is distinct from private.need_edit_base_marker(n.id) then raise exception 'TASK_REVIEW_STALE' using errcode='PT409'; end if;
 end if;
 if n.id is not null then
  origin:=private.task_replacement_origin(n.id);
  if origin is not null and n.status='DRAFT' then
   replacement:=origin||jsonb_build_object('targetBaseRevision',n.revision);
  elsif n.status in ('PUBLISHED','SELECTION') then
   replacement:=jsonb_build_object('version','TASK_REPLACEMENT_V1','sourceNeedId',n.id,
    'sourceRevision',n.revision,'sourceFingerprint',private.need_edit_base_marker(n.id),
    'targetNeedId',extensions.gen_random_uuid(),'targetBaseRevision',0);
  end if;
  if replacement is not null then
   perform private.assert_task_replacement_source((replacement->>'sourceNeedId')::uuid,
    (replacement->>'sourceRevision')::integer,replacement->>'sourceFingerprint');
  end if;
 end if;
 select id into profile_id from public.app_profiles where account_id=u and kind='REQUESTER' and profile_status='ACTIVE' for share;
 if profile_id is null then raise exception 'REQUESTER_PROFILE_NOT_READY' using errcode='42501'; end if;
 source:=private.ai_task_review_source(c.id);
 source_fingerprint:=encode(extensions.digest(source::text,'sha256'),'hex');
 review:=public.rpc_ai_need_review_v2(c.id);
 -- WI-62: there is no application deadline. The retired argument stays only for installed builds (phase 2 drops it).
 if p_response_deadline is not null then raise exception 'RESPONSE_DEADLINE_RETIRED' using errcode='22023'; end if;
 if jsonb_array_length(review->'facts')>(select count(*) from private.need_fact_registry) then raise exception 'TASK_REVIEW_INPUT_INVALID' using errcode='22023'; end if;
 old_location:=private.need_location_review_document(c.id);
 if p_location is not null and p_location<>'null'::jsonb then
  if jsonb_typeof(p_location)<>'object' or p_location-array['expectedRevision','value']<>'{}'::jsonb
   or not(p_location ?& array['expectedRevision','value']) or p_location->>'expectedRevision' is distinct from old_location->>'revision'
  then raise exception 'LOCATION_VERSION_CONFLICT' using errcode='PT409'; end if;
  location:=private.normalize_need_location(p_location->'value');
 elsif old_location#>>'{value,taskCountryCode}' is not null and old_location#>'{value,geography}'<>'null'::jsonb then
  location:=private.normalize_need_location(old_location->'value');
 end if;
 v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
 v_mixed:=coalesce(location#>'{geography,acceptsRemote}'='true'::jsonb,false);
 if v_mixed and not v_typed then raise exception 'TASK_REVIEW_MIXED_UNAVAILABLE' using errcode='PT409'; end if;
 for item in select x from jsonb_array_elements(review->'facts') x loop
  k:=item->>'key'; perform private.validate_need_v2_fact(k,item->'value');
  if location is not null and k=any(geo_keys) then continue; end if;
  if k='need.handoff' then
    if location#>>'{geography,mode}' is distinct from 'REMOTE' and not v_mixed then continue; end if;
    item:=item||jsonb_build_object('displayValue',private.taxonomy_handoff_display_v1(item->'value'));
  end if;
  facts:=facts||jsonb_build_array(item-array['schemaVersion','valueType','requiredForDraft','material','evidence']);
 end loop;
 if location is not null then
  foreach k in array geo_keys loop
   val:=location->case k when 'need.task_country_code' then 'taskCountryCode' when 'need.task_geography' then 'geography'
    when 'need.exact_address' then 'exactAddress' when 'need.access_notes' then 'accessNotes' else 'resolvedLocation' end;
   if val is null or val='null'::jsonb then continue; end if;
   item:=null;
   if p_location is null or p_location='null'::jsonb then
    select f into item from jsonb_array_elements(review->'facts') f where f->>'key'=k and f->'value'=val;
   end if;
   facts:=facts||jsonb_build_array(jsonb_build_object('id',item->'id','key',k,'value',val,
    'displayValue',case when k='need.resolved_location' then 'Privatne tačke lokacije' when k='need.task_geography'
     then case when val->>'mode'='REMOTE' then 'Rad na daljinu' when v_mixed then 'Na lokaciji ili na daljinu' else coalesce(val#>>'{start,city}',val#>>'{serviceArea,city}',val->>'mode') end
     else val#>>'{}' end,'status',coalesce(item->>'status','NEEDS_CONFIRMATION'),'source',coalesce(item->>'source','EXPLICIT_USER_ANSWER'),
    'privacyClass',case when k in('need.exact_address','need.access_notes','need.resolved_location') then 'PRIVATE' else 'PUBLIC' end));
  end loop;
 end if;
 select coalesce(jsonb_agg(r.fact_key order by r.fact_key),'[]'::jsonb) into missing from private.need_fact_registry r
  where r.required_for_draft and not exists(select 1 from jsonb_array_elements(facts) f where f->>'key'=r.fact_key and f->>'status'<>'UNKNOWN');
 -- Cross-field requirements already enforced by the draft writer, now visible before acceptance.
 if exists(select 1 from jsonb_array_elements(facts) f where f->>'key'='need.price_mode' and f->>'status'<>'UNKNOWN' and f->>'value'='MY_PRICE')
 and not exists(select 1 from jsonb_array_elements(facts) f where f->>'key'='need.price_rsd' and f->>'status'<>'UNKNOWN' and jsonb_typeof(f->'value')='number' and (f->>'value')::numeric>0)
 then missing:=missing||jsonb_build_array('need.price_rsd');end if;
 if exists(select 1 from jsonb_array_elements(facts) f where f->>'key'='need.schedule_kind' and f->>'status'<>'UNKNOWN' and f->>'value'='FIXED_WINDOW') then
  if not exists(select 1 from jsonb_array_elements(facts) f where f->>'key'='need.starts_at' and f->>'status'<>'UNKNOWN' and isfinite((f->>'value')::timestamptz))
  then missing:=missing||jsonb_build_array('need.starts_at');
  elsif exists(select 1 from jsonb_array_elements(facts) e where e->>'key'='need.ends_at' and e->>'status'<>'UNKNOWN'
   and (not isfinite((e->>'value')::timestamptz) or (e->>'value')::timestamptz <=
    (select (s->>'value')::timestamptz from jsonb_array_elements(facts) s where s->>'key'='need.starts_at' and s->>'status'<>'UNKNOWN' limit 1)))
  then missing:=missing||jsonb_build_array('need.ends_at');end if;
 end if;
 if (location#>>'{geography,mode}'='REMOTE' or v_mixed) and not exists(select 1 from jsonb_array_elements(facts) f
  where f->>'key'='need.handoff' and f->>'status'<>'UNKNOWN' and private.taxonomy_handoff_valid_v1(f->'value'))
 then missing:=missing||jsonb_build_array('need.handoff');end if;
 select coalesce(jsonb_agg(x order by x),'[]'::jsonb) into missing from (select distinct value x from jsonb_array_elements(missing)) keys;
 policy:=private.ai_task_review_policy(location->>'taskCountryCode');
 -- Identical refreshes reuse the same immutable review without extending expiry.
 select r.envelope into envelope from private.ai_task_reviews r where r.account_id=u and r.conversation_id=c.id
  and r.source_hash=source_fingerprint and r.policy_binding=policy and r.expires_at>clock_timestamp()
  and r.envelope->'missingRequired'=missing
  and (jsonb_array_length(missing)=0 or r.envelope->'canAccept'='false'::jsonb)
  and ((r.envelope->'replacement')-'targetNeedId') is not distinct from (replacement-'targetNeedId')
  and (not exists(select 1 from jsonb_array_elements(facts) identity_fact
 where identity_fact->>'key'='need.verified_identity_required' and identity_fact->'value'='true'::jsonb) or r.envelope->'canAccept'='false'::jsonb)
  and r.envelope ? 'classificationState'
  and r.envelope->>'classificationState'='READY'
  and (location#>>'{geography,mode}' is distinct from 'REMOTE' or exists(
    select 1 from jsonb_array_elements(r.envelope->'publicProjection') f
    where f->>'key'='need.handoff' and f->>'status'<>'UNKNOWN'
      and private.taxonomy_handoff_valid_v1(f->'value')))
  and r.envelope->>'classificationCatalogFingerprint'=CASE WHEN v_typed THEN private.taxonomy_catalog_snapshot_v2()->>'catalogFingerprint' ELSE private.taxonomy_admission_fingerprint_v1() END
  and r.envelope->'location' is not distinct from coalesce(location,'null'::jsonb)
  and r.envelope->>'responseDeadline' is null
  order by r.created_at desc,r.id limit 1;
 if found then return envelope; end if;
 envelope:=jsonb_build_object('reviewId',rid,'accountId',u,'conversationId',c.id,'schemaVersion','NEED_FACT_V2',
  'draftId',c.bound_need_id,'draftRevision',coalesce(n.revision,0),
  'factsRevision',source_fingerprint,'sourceTurnRevision',coalesce((select max(sequence_no) from public.ai_messages where conversation_id=c.id),0),
  'geographyRevision',old_location->>'revision','expiresAt',expires,'responseDeadline',null,
  'publicProjection',coalesce((select jsonb_agg(f order by f->>'key') from jsonb_array_elements(facts) f where f->>'privacyClass'='PUBLIC'),'[]'::jsonb),
  'ownerPrivateProjection',coalesce((select jsonb_agg(f order by f->>'key') from jsonb_array_elements(facts) f where f->>'privacyClass'='PRIVATE'),'[]'::jsonb),
  'location',location,'missingRequired',missing,'safety',review->>'safety',
  'canAccept',jsonb_array_length(missing)=0 and location is not null and review->>'safety'<>'BLOCK'
   and not exists(select 1 from jsonb_array_elements(facts) identity_fact
 where identity_fact->>'key'='need.verified_identity_required' and identity_fact->'value'='true'::jsonb)
   and not exists(select 1 from private.ai_need_turn_commands where conversation_id=c.id and state='PROCESSING'));
 -- The published Need review owns the exact service text and geography mode.
 -- Gemini hints are revalidated against current source and catalog by the
 -- private projection before they enter the signed owner review.
 select f->>'value' into v_service from jsonb_array_elements(facts) f
   where f->>'key'='need.category' and f->>'status'<>'UNKNOWN'
   order by f->>'id' limit 1;
 v_scope:=location#>>'{geography,mode}';
 v_mode:=case when v_scope='REMOTE' then 'REMOTE'
   when v_scope in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') then 'ON_SITE'
   else null end;
 if v_service is not null and v_mode is not null then
   v_slots:=jsonb_build_array(jsonb_build_object('service',v_service,'mode',v_mode));
   if v_mixed then v_slots:=v_slots||jsonb_build_array(jsonb_build_object('service',v_service,'mode','REMOTE')); end if;
   v_projection:=private.taxonomy_review_candidate_projection_v2('NEED_SERVICE',jsonb_build_array(v_service),v_slots,u,c.id);
 else
   v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION',
     'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
 end if;
 -- The typed owner fact is the only task handoff authority. Hints cannot add a
 -- hidden routing constraint; conflicts stay unresolved before the digest.
 select f->'value' into v_handoff from jsonb_array_elements(facts) f
   where f->>'key'='need.handoff' and f->>'status'<>'UNKNOWN';
 if v_typed and v_projection->>'status'='READY' then
   if (v_mode='REMOTE' or v_mixed) and (v_handoff is null or not private.taxonomy_handoff_valid_v1(v_handoff)) then
     v_projection:=v_projection||jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb);
   elsif exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') x
       where x->>'mode'='REMOTE' and x->'handoff' is distinct from v_handoff) then
     v_projection:=v_projection||jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb);
   else
     v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','NEED_SERVICE','catalogVersion',v_projection->'classificationCatalogVersion',
       'catalogFingerprint',v_projection->'classificationCatalogFingerprint','proposals',
       (select jsonb_agg(x-'handoff') from jsonb_array_elements(v_projection->'classificationCandidates') x));
     perform private.taxonomy_validate_capture_v2(v_capture,'NEED_SERVICE',v_slots);
   end if;
 elsif v_mode='REMOTE' and (v_handoff is null or not private.taxonomy_handoff_valid_v1(v_handoff)) then
   v_projection:=v_projection||jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   envelope:=envelope||jsonb_build_object('canAccept',false,'missingRequired',missing);
 elsif v_projection->>'status'='READY' and v_mode='REMOTE' then
   if v_projection#>'{classificationCandidates,0,handoff}' is not null
      and v_projection#>'{classificationCandidates,0,handoff}' is distinct from v_handoff then
     v_projection:=v_projection||jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
     envelope:=envelope||jsonb_build_object('canAccept',false);
   elsif v_handoff is not null then
     v_projection:=jsonb_set(v_projection,'{classificationCandidates,0,handoff}',v_handoff,true);
   end if;
 end if;
 -- Owner sees service and geography in the *existing* publicProjection + location.
 -- Additive signed keys are computed BEFORE the original digest, never after.
 envelope:=envelope||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint',
   'reviewedServiceModes',v_projection->'reviewedServiceModes');
 if v_typed then
   envelope:=envelope||jsonb_build_object('classificationCatalogSchema','CATALOG_TREE_V2');
   if v_projection->>'status' is distinct from 'READY' then
     envelope:=envelope||jsonb_build_object('canAccept',false,'classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 if replacement is not null then envelope:=envelope||jsonb_build_object('replacement',replacement);end if;
 envelope:=envelope||jsonb_build_object('displayedContentDigest',encode(extensions.digest(jsonb_build_object('envelope',envelope,'policy',policy)::text,'sha256'),'hex'));
 insert into private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,source_hash,policy_binding,envelope,expires_at)
 values(rid,u,c.id,profile_id,source_fingerprint,policy,envelope,expires);
 return envelope;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review(p_conversation_id uuid, p_expected_revision integer, p_activate boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ SELECT public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id,p_expected_revision,p_activate) $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id uuid, p_expected_revision integer, p_activate boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_source text;v_hints jsonb;v_modes jsonb:='[]'::jsonb;v_item jsonb;v_projection jsonb;
 v_context jsonb;v_retained jsonb:='[]'::jsonb;v_plans jsonb:='[]'::jsonb;v_one jsonb;v_saved_item jsonb;v_plan jsonb;
 v_version bigint;v_fingerprint text;
 v_initial jsonb;v_typed boolean;v_capture jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 perform 1 from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p_activate is null or exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if p_activate then
  if length(s.candidate->>'displayName')<2 then missing:=missing||'"Ime"'::jsonb; end if;
  -- City readiness follows the signed service projection below.
  if jsonb_array_length(s.candidate->'skills')<1 then missing:=missing||'"Veštine"'::jsonb; end if;
 end if;
 v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
 -- V2 review admission agrees with the client: unresolved CLARIFY is not consent to Save.
 -- V1 compatibility stays unchanged until the typed cutover.
 if v_typed and s.safety is distinct from 'ALLOW' then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 v_initial:=private.worker_ai_initial(auth.uid());
 if (s.candidate->'location')<> (v_initial->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 -- AI-12: frozen V1 legacy values are read-only, never normalized or edited.
 if exists(select 1 from unnest(array['tools','vehicles','licenses','teamCapacity','availability']) as retired(key)
   where s.candidate->retired.key is distinct from v_initial->retired.key)
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 -- Always construct a fresh owned review and recompute current declarations.
 -- The previous-review SELECT had no consumer; do not evaluate a legacy fingerprint for a discarded row.
 r.id:=extensions.gen_random_uuid(); expires:=clock_timestamp()+interval '15 minutes';
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',r.id,'conversationId',p_conversation_id,'accountId',auth.uid(),
  'profileId',s.profile_id,'revision',s.revision,'profile',s.candidate,'activate',p_activate,'missingRequired',missing,
  'canAccept',jsonb_array_length(missing)=0,'expiresAt',expires);
 -- Use only hints bound to the authenticated worker, this conversation, and
 -- the exact CURRENT candidate/revision/base_hash. They are suggestions only.
 v_source:=encode(extensions.digest(
   convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex');
 if v_typed then
  select h.proposals into v_hints from private.work_taxonomy_gemini_turn_hints_v1 h
   where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid()
    and h.conversation_id=p_conversation_id and h.source_fingerprint=v_source
   order by h.created_at desc,h.id desc limit 1;
 else
 select h.proposals into v_hints from private.work_taxonomy_turn_hints_resolved_v1 h
 where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid()
   and h.conversation_id=p_conversation_id and h.source_fingerprint=v_source
   and h.catalog_version=(select catalog_version from private.work_taxonomy_control where singleton=true)
 order by h.created_at desc,h.id desc limit 1;
 end if;
 if jsonb_typeof(v_hints)='array' then
   for v_item in select value from jsonb_array_elements(v_hints) loop
     if v_item->>'mode' in ('ON_SITE','REMOTE')
       and v_item->>'action' in ('REUSE_EXISTING','REUSE_ALIAS','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH') then
       v_modes:=v_modes||jsonb_build_array(jsonb_build_object(
         'service',v_item->>'service','mode',v_item->>'mode'));
     end if;
   end loop;
 end if;

 -- Reuse only independently bound, unchanged services from this owner's
 -- current profile. Any current hint for a service (including invalid/null
 -- modes or actions) takes precedence and prevents silent old-mode fallback.
 perform 1 from private.work_taxonomy_worker_bindings_v1 binding
   where binding.owner_account_id=auth.uid() and binding.profile_id=s.profile_id for share;
 perform 1 from private.worker_execution_mode_choices choice
   where choice.worker_profile_id=s.profile_id for share;
 perform 1 from private.taxonomy_confirmed_worker_modes_v1 mode
   where mode.worker_account_id=auth.uid() for share;
 perform 1 from private.work_taxonomy_worker_capabilities capability
   where capability.worker_account_id=auth.uid() for share;
 v_context:=private.worker_ai_service_mode_context_v1(auth.uid(),p_conversation_id);
 -- An untouched new session may also reuse the current DRAFT Save witness
 -- validated by context. Any user turn/edit or hint excludes this fallback.
 for v_item in select value from jsonb_array_elements((v_context->'savedServices')||
   case when s.revision=0 and s.candidate=private.worker_ai_initial(auth.uid())
     and not exists(select 1 from private.worker_ai_turns t where t.conversation_id=p_conversation_id)
     and not exists(select 1 from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.account_id=auth.uid() and h.conversation_id=p_conversation_id)
   then v_context->'draftServices' else '[]'::jsonb end) loop
   if not exists(select 1 from jsonb_array_elements(coalesce(v_hints,'[]'::jsonb)) h
     where private.taxonomy_normalize_v1(h->>'service')=private.taxonomy_normalize_v1(v_item->>'service'))
   and not exists(
     -- Absence in the newest turn cannot undo a prior explicit change in this
     -- conversation. A stale proposal may prevent fallback, never grant it.
     select 1 from (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and h.source_fingerprint is distinct from v_source
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service'))
       order by h.created_at desc,h.id desc limit 1) previous
     where exists(select 1 from jsonb_array_elements(previous.proposals) p
       where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service')
       and (p->>'action' is distinct from 'REUSE_EXISTING' or not exists(
         select 1 from jsonb_array_elements(v_context->'savedServices') saved
         where saved->>'service'=v_item->>'service' and saved->>'mode'=p->>'mode'
           and saved->>'categoryId'=p->>'categoryId' and saved->'handoff' is not distinct from p->'handoff')))
     or exists(select 1 from jsonb_array_elements(v_context->'savedServices') saved
       where saved->>'service'=v_item->>'service' and not exists(
         select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service')
           and saved->>'mode'=p->>'mode' and saved->>'categoryId'=p->>'categoryId'
           and saved->'handoff' is not distinct from p->'handoff')))
   then
     v_modes:=v_modes||jsonb_build_array(jsonb_build_object('service',v_item->>'service','mode',v_item->>'mode'));
     v_retained:=v_retained||jsonb_build_array(v_item);
   end if;
 end loop;
 select coalesce(jsonb_agg(m.value ORDER BY skill.ord,m.value->>'mode'),'[]'::jsonb) into v_modes
 from jsonb_array_elements(v_modes) m(value) join jsonb_array_elements(s.candidate->'skills') with ordinality skill(value,ord)
   on skill.value=to_jsonb(m.value->>'service');
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
 if not v_typed and v_projection->>'status' in ('READY','PENDING_CLASSIFICATION') and v_retained<>'[]'::jsonb then
   select catalog_version into v_version from private.work_taxonomy_control where singleton;
   v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
   -- Existing per-service projection validates every new plan. Only a verified
   -- saved semantic ID may fill a missing old synonym, without a new model call.
   for v_item in select value from jsonb_array_elements(v_modes) loop
     v_one:=private.taxonomy_review_candidate_projection_v2('WORKER_CAPABILITY',
       jsonb_build_array(v_item->>'service'),jsonb_build_array(v_item),auth.uid(),p_conversation_id);
     select value into v_saved_item from jsonb_array_elements(v_retained) x(value)
       where value->>'service'=v_item->>'service' and value->>'mode'=v_item->>'mode';
     if v_one->>'status'='READY' then
       v_plan:=v_one#>'{classificationCandidates,0}';
       if v_saved_item is not null and v_plan->>'categoryId' is distinct from v_saved_item->>'categoryId' then
         v_plans:='[]'::jsonb;exit;
       end if;
     elsif v_one->>'status'='PENDING_CLASSIFICATION' and v_saved_item is not null then
       select jsonb_build_object('action','REUSE_EXISTING','service',v_item->>'service','mode',v_item->>'mode',
         'categoryId',c.id,'categoryLabel',c.label,'categoryParentId',c.parent_id,
         'reason','Previously signed and saved service identity','catalogVersion',v_version)
       into v_plan from private.work_taxonomy_categories c where c.id::text=v_saved_item->>'categoryId'
         and c.state='ESTABLISHED' and private.taxonomy_category_path_valid_v1(c.id)
         and private.taxonomy_risk_triage_v1(v_item->>'service')='LOW_RISK_CANDIDATE'
         and private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE';
       if v_plan is null then v_plans:='[]'::jsonb;exit;end if;
     else v_plans:='[]'::jsonb;exit;end if;
     if v_saved_item ? 'handoff' then v_plan:=v_plan||jsonb_build_object('handoff',v_saved_item->'handoff');end if;
     v_plans:=v_plans||jsonb_build_array(v_plan);
   end loop;
   if jsonb_array_length(v_plans)=jsonb_array_length(v_modes) and pg_column_size(v_plans)<=262144
      and v_version=(select catalog_version from private.work_taxonomy_control where singleton)
      and v_fingerprint=private.taxonomy_admission_fingerprint_v1() then
     v_projection:=v_projection||jsonb_build_object('status','READY','classificationCandidates',v_plans,
       'reviewedServiceModes',v_modes,'visibleServices',v_modes,
       'classificationCatalogVersion',v_version,'classificationCatalogFingerprint',v_fingerprint);
   else v_projection:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',s.candidate->'skills','[]'::jsonb);end if;
 end if;
 -- A projected mode is not consent to restore a handoff explicitly changed
 -- earlier in this conversation. A later turn may omit that old service;
 -- only a fresh projected handoff can supersede the last explicit change.
 if v_projection->>'status'='READY' then
   if exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') plan
     join jsonb_array_elements(v_context->'savedServices') saved
       on saved->>'service'=plan->>'service' and saved->>'mode'=plan->>'mode'
         and saved->>'categoryId'=plan->>'categoryId'
     cross join lateral (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
             and p->>'mode'='REMOTE' and p?'handoff')
       order by h.created_at desc,h.id desc limit 1) previous
     where plan->>'mode'='REMOTE' and not(plan?'handoff')
       and exists(select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
           and p->>'mode'='REMOTE' and p?'handoff'
           and p->'handoff' is distinct from saved->'handoff')) then
     v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 if v_typed then
   if v_projection->>'status'='READY' then
     v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
       'catalogVersion',v_projection->'classificationCatalogVersion','catalogFingerprint',v_projection->'classificationCatalogFingerprint',
       'proposals',(select jsonb_agg(x-'handoff') from jsonb_array_elements(v_projection->'classificationCandidates') x));
     perform private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_projection->'reviewedServiceModes');
   end if;
   doc:=doc||jsonb_build_object('classificationCatalogSchema','CATALOG_TREE_V2');
 else
   v_projection:=private.taxonomy_preserve_review_handoff_v1(v_projection,auth.uid(),p_conversation_id);
 end if;
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and (CASE WHEN v_typed THEN doc->>'classificationState'='READY'
      AND jsonb_array_length(doc->'reviewedServiceModes')>0
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')
      ELSE private.worker_remote_review_ready_v1(doc) END) IS NOT TRUE
    and (doc->>'classificationState'='READY'
      and jsonb_array_length(private.validate_worker_areas_v1(
        coalesce(s.candidate->'workAreas','[]'::jsonb)))>0) IS NOT TRUE then
   if jsonb_typeof(doc->'reviewedServiceModes')='array'
      and jsonb_array_length(doc->'reviewedServiceModes')>0
      and not exists(select 1 from jsonb_array_elements(doc->'reviewedServiceModes') m
        where m->>'mode' is distinct from 'REMOTE') then
     missing:=missing||'"Potvrda usluga za rad na daljinu"'::jsonb;
   else missing:=missing||'"Mesto rada"'::jsonb; end if;
 end if;
 doc:=doc||jsonb_build_object('missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
 -- Reserved receipt plans never originate from ordinary intake.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_RESERVED_PLAN' USING ERRCODE='42501'; END IF;
 doc:=private.worker_provider_capacity_review_v1(auth.uid(),p_conversation_id,doc);
 if v_typed and doc->>'classificationState' is distinct from 'READY' then
   doc:=doc||jsonb_build_object('canAccept',false,'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'classificationCatalogVersion',null,'classificationCatalogFingerprint',null,
     'missingRequired',CASE WHEN doc->'missingRequired'?'Način rada' THEN doc->'missingRequired'
       ELSE doc->'missingRequired'||'"Način rada"'::jsonb END);
 end if;
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1');
 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy_confirmed(p_conversation_id uuid, p_expected_revision integer, p_activate boolean, p_selected_modes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_modes jsonb;v_projection jsonb;v_ordinary jsonb;v_context jsonb;
 v_initial jsonb;v_typed boolean;v_capture jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 perform 1 from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p_activate is null or exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if p_activate then
  if length(s.candidate->>'displayName')<2 then missing:=missing||'"Ime"'::jsonb; end if;
  -- City readiness follows the signed service projection below.
  if jsonb_array_length(s.candidate->'skills')<1 then missing:=missing||'"Veštine"'::jsonb; end if;
 end if;
 v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
 -- V2 review admission agrees with the client: unresolved CLARIFY is not consent to Save.
 -- V1 compatibility stays unchanged until the typed cutover.
 if v_typed and s.safety is distinct from 'ALLOW' then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 v_initial:=private.worker_ai_initial(auth.uid());
 if (s.candidate->'location')<> (v_initial->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 -- AI-12: frozen V1 legacy values are read-only, never normalized or edited.
 if exists(select 1 from unnest(array['tools','vehicles','licenses','teamCapacity','availability']) as retired(key)
   where s.candidate->retired.key is distinct from v_initial->retired.key)
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 -- Always construct a fresh owned review and recompute current declarations.
 -- The previous-review SELECT had no consumer; do not evaluate a legacy fingerprint for a discarded row.
 r.id:=extensions.gen_random_uuid(); expires:=clock_timestamp()+interval '15 minutes';
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',r.id,'conversationId',p_conversation_id,'accountId',auth.uid(),
  'profileId',s.profile_id,'revision',s.revision,'profile',s.candidate,'activate',p_activate,'missingRequired',missing,
  'canAccept',jsonb_array_length(missing)=0,'expiresAt',expires);
 -- Reject missing or unbounded selections. Never infer a mode from skills,
 -- location, model hints or the global worker execution-mode default.
 IF jsonb_typeof(p_selected_modes) IS DISTINCT FROM 'array'
 OR jsonb_array_length(p_selected_modes) NOT BETWEEN 1 AND 200
 OR pg_column_size(p_selected_modes)>65536
 THEN RAISE EXCEPTION 'WORKER_EXPLICIT_MODES_INVALID' USING errcode='22023'; END IF;
 v_modes:=p_selected_modes;
 -- Exact/alias reuse or a validated new child. The signed review contains the
 -- proposed parent and full path, which the owner sees before saving.
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
 -- Selecting a mode is not consent to restore a handoff explicitly changed
 -- earlier in this conversation. A later turn may omit that old service;
 -- only a fresh projected handoff can supersede the last explicit change.
 if v_projection->>'status'='READY' then
   v_context:=private.worker_ai_service_mode_context_v1(auth.uid(),p_conversation_id);
   if exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') plan
     join jsonb_array_elements(v_context->'savedServices') saved
       on saved->>'service'=plan->>'service' and saved->>'mode'=plan->>'mode'
         and saved->>'categoryId'=plan->>'categoryId'
     cross join lateral (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
             and p->>'mode'='REMOTE' and p?'handoff')
       order by h.created_at desc,h.id desc limit 1) previous
     where plan->>'mode'='REMOTE' and not(plan?'handoff')
       and exists(select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
           and p->>'mode'='REMOTE' and p?'handoff'
           and p->'handoff' is distinct from saved->'handoff')) then
     v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 -- Reuse the ordinary owner's fresh signed continuity only for the identical
 -- complete selection. A changed mode, stale source/catalog or unresolved plan
 -- must continue through this explicit selection's original result.
 if v_projection->>'status'='PENDING_CLASSIFICATION' then
   v_ordinary:=public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id,p_expected_revision,p_activate);
   if v_ordinary->>'classificationState'='READY' and v_ordinary->'canAccept'='true'::jsonb
      and v_ordinary->'reviewedServiceModes'=p_selected_modes then
     return v_ordinary;
   end if;
 end if;
 if v_typed then
   if v_projection->>'status'='READY' then
     v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
       'catalogVersion',v_projection->'classificationCatalogVersion','catalogFingerprint',v_projection->'classificationCatalogFingerprint',
       'proposals',(select jsonb_agg(x-'handoff') from jsonb_array_elements(v_projection->'classificationCandidates') x));
     perform private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_projection->'reviewedServiceModes');
   end if;
   doc:=doc||jsonb_build_object('classificationCatalogSchema','CATALOG_TREE_V2');
 else
   v_projection:=private.taxonomy_preserve_review_handoff_v1(v_projection,auth.uid(),p_conversation_id);
 end if;
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and (CASE WHEN v_typed THEN doc->>'classificationState'='READY'
      AND jsonb_array_length(doc->'reviewedServiceModes')>0
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')
      ELSE private.worker_remote_review_ready_v1(doc) END) IS NOT TRUE
    and (doc->>'classificationState'='READY' and jsonb_array_length(private.validate_worker_areas_v1(coalesce(s.candidate->'workAreas','[]'::jsonb)))>0) IS NOT TRUE then
   if jsonb_typeof(doc->'reviewedServiceModes')='array'
      and jsonb_array_length(doc->'reviewedServiceModes')>0
      and not exists(select 1 from jsonb_array_elements(doc->'reviewedServiceModes') m
        where m->>'mode' is distinct from 'REMOTE') then
     missing:=missing||'"Potvrda usluga za rad na daljinu"'::jsonb;
   else missing:=missing||'"Mesto rada"'::jsonb; end if;
 end if;
 doc:=doc||jsonb_build_object('missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
 -- Reserved receipt plans never originate from ordinary intake.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_RESERVED_PLAN' USING ERRCODE='42501'; END IF;
 doc:=private.worker_provider_capacity_review_v1(auth.uid(),p_conversation_id,doc);
 if v_typed and doc->>'classificationState' is distinct from 'READY' then
   doc:=doc||jsonb_build_object('canAccept',false,'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'classificationCatalogVersion',null,'classificationCatalogFingerprint',null,
     'missingRequired',CASE WHEN doc->'missingRequired'?'Način rada' THEN doc->'missingRequired'
       ELSE doc->'missingRequired'||'"Način rada"'::jsonb END);
 end if;
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1');
 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_preview_ai_task_review_publication_context(p_review_id uuid, p_displayed_content_digest text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=auth.uid(); probe uuid:=extensions.gen_random_uuid(); doc jsonb; preview jsonb; reason text;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
 IF p_review_id IS NULL OR p_displayed_content_digest IS NULL OR p_displayed_content_digest !~ '^[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'TASK_REVIEW_INPUT_INVALID' USING errcode='22023'; END IF;
 BEGIN
  -- The owner's own acceptance with every check it has (ownership, digest, expiry, staleness,
  -- policy, identity, completeness), under a fresh key that no client ever holds.
  doc:=public.rpc_accept_ai_task_review(p_review_id,p_displayed_content_digest,probe);
  IF doc->>'clientRequestId' IS DISTINCT FROM probe::text THEN
   preview:=jsonb_build_object('kind','ACCEPTED');
  ELSE
   preview:=jsonb_build_object('kind','PREVIEW','context',
    private.need_publication_context((doc->>'needId')::uuid,(doc->>'needRevision')::integer,u));
  END IF;
  -- Always roll the acceptance back: a preview never confirms, saves or binds anything.
  RAISE EXCEPTION 'TASK_REVIEW_PREVIEW_ROLLBACK' USING errcode='P0001';
 EXCEPTION WHEN raise_exception THEN
  GET STACKED DIAGNOSTICS reason=MESSAGE_TEXT;
  IF reason IS DISTINCT FROM 'TASK_REVIEW_PREVIEW_ROLLBACK' OR preview IS NULL THEN RAISE; END IF;
 END;
 RETURN preview||jsonb_build_object('authoritative',false);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_propose_agreement_change(p_agreement_id uuid, p_expected_version integer, p_terms jsonb, p_content_hash text, p_client_request_id text)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception using
    errcode = '42501',
    message = 'LEGACY_RPC_RETIRED',
    hint = 'Use rpc_propose_agreement_change_v2 and rpc_respond_agreement_change.';
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_propose_agreement_change_v2(p_agreement_id uuid, p_expected_version integer, p_patch jsonb, p_reason text, p_client_request_id text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_agreement public.agreements%rowtype;
  v_current public.agreement_versions%rowtype;
  v_existing public.agreement_change_proposals%rowtype;
  v_terms jsonb;
  v_hash text;
  v_id uuid;
  v_start timestamptz; v_end timestamptz;
  v_old_start timestamptz; v_old_end timestamptz;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if jsonb_typeof(p_patch) is distinct from 'object' or p_patch = '{}'::jsonb then
    raise exception 'CHANGE_PATCH_REQUIRED' using errcode='22023';
  end if;
  if p_expected_version is null or p_expected_version < 1 then
    raise exception 'VERSION_REQUIRED' using errcode='22023';
  end if;
  if coalesce(btrim(p_client_request_id),'') = '' then
    raise exception 'CLIENT_REQUEST_ID_REQUIRED' using errcode='22023';
  end if;
  if exists (select 1 from jsonb_object_keys(p_patch) k
    where k not in ('price_rsd','currency','proposed_start_at','proposed_end_at','scope_note')) then
    raise exception 'UNSUPPORTED_CHANGE_FIELD' using errcode='22023';
  end if;

  if char_length(p_client_request_id)>200 or char_length(coalesce(p_reason,''))>4000
    or octet_length(p_patch::text)>65536 then
    raise exception 'CHANGE_INPUT_TOO_LARGE' using errcode='22023';
  end if;
  if (p_patch?'proposed_start_at')<>(p_patch?'proposed_end_at') then
    raise exception 'AGREEMENT_CALENDAR_INTERVAL_INVALID' using errcode='22023';
  end if;
  perform 1 from public.needs where id=(select ag.need_id from public.agreements ag
    where ag.id=p_agreement_id and v_uid in (ag.requester_account_id,ag.worker_account_id)) for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND_OR_FORBIDDEN' using errcode='P0002'; end if;
  select * into v_agreement from public.agreements where id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  if v_uid not in (v_agreement.requester_account_id,v_agreement.worker_account_id) then
    raise exception 'NOT_PARTY' using errcode='42501';
  end if;

  select * into v_existing from public.agreement_change_proposals
   where agreement_id=p_agreement_id and proposed_by_account_id=v_uid and client_request_id=p_client_request_id;
  if found then
    if v_existing.base_version is distinct from p_expected_version then
      raise exception 'CHANGE_REQUEST_ID_REUSED' using errcode='22023';
    end if;
  else
    if v_agreement.status <> 'CONFIRMED' then raise exception 'AGREEMENT_NOT_ACTIVE' using errcode='P0001'; end if;
    if v_agreement.current_version <> p_expected_version then raise exception 'VERSION_CONFLICT' using errcode='P0001'; end if;
  end if;
  -- A replay uses the original immutable base even after another change or
  -- terminal transition. This never writes or reopens the Agreement.
  select * into v_current from public.agreement_versions
   where agreement_id=p_agreement_id and version=p_expected_version;
  if not found then raise exception 'AGREEMENT_VERSION_NOT_FOUND' using errcode='P0002'; end if;
  v_terms := v_current.terms || p_patch;

  -- Match the existing positive int4 price_rsd and non-null text scope owner.
  -- No additional monetary, reason-length or scope-length policy is invented.
  if jsonb_typeof(v_terms->'price_rsd') is distinct from 'number' then
    raise exception 'INVALID_PRICE' using errcode='22023';
  end if;
  if (v_terms->>'price_rsd')::numeric <= 0 or (v_terms->>'price_rsd')::numeric > 2147483647
     or trunc((v_terms->>'price_rsd')::numeric) <> (v_terms->>'price_rsd')::numeric then
    raise exception 'INVALID_PRICE' using errcode='22023';
  end if;
  if (p_patch?'scope_note' and jsonb_typeof(p_patch->'scope_note') is distinct from 'string')
    or (coalesce(v_terms->'scope_note','null'::jsonb)<>'null'::jsonb and jsonb_typeof(v_terms->'scope_note') is distinct from 'string')
    or char_length(v_terms->>'scope_note')>4000 then
    raise exception 'CHANGE_SCOPE_INVALID' using errcode='22023';
  end if;
  if v_terms ? 'currency' and (jsonb_typeof(v_terms->'currency') is distinct from 'string'
     or v_terms->>'currency' is distinct from 'RSD') then
    raise exception 'CHANGE_CURRENCY_INVALID' using errcode='22023';
  end if;
  select starts_at,ends_at into v_start,v_end from private.agreement_calendar_interval(v_terms);

  if v_existing.id is not null then
    select starts_at,ends_at into v_old_start,v_old_end
      from private.agreement_calendar_interval(v_existing.proposed_terms);
    if (v_terms-array['proposed_start_at','proposed_end_at','currency'])
         is distinct from (v_existing.proposed_terms-array['proposed_start_at','proposed_end_at','currency'])
       or coalesce(v_existing.proposed_terms->>'currency','RSD') <> 'RSD'
       or (v_existing.proposed_terms ? 'currency' and jsonb_typeof(v_existing.proposed_terms->'currency') is distinct from 'string')
       or v_start is distinct from v_old_start or v_end is distinct from v_old_end
       or nullif(btrim(p_reason),'') is distinct from v_existing.reason then
      raise exception 'CHANGE_REQUEST_ID_REUSED' using errcode='22023';
    end if;
    return v_existing.id;
  end if;

  -- A new monetary proposal must have a known accepted unit. Old replay
  -- receipts returned above; rejection/withdrawal remains independently valid.
  if coalesce(v_current.terms->>'priceBasis','') not in ('TOTAL','HOURLY') then
    raise exception 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED' using errcode='PT409';
  end if;
  if jsonb_typeof(v_current.terms->'covered_slots') is distinct from 'number'
     or (v_current.terms->>'covered_slots')::numeric not between 1 and 50
     or trunc((v_current.terms->>'covered_slots')::numeric)<>(v_current.terms->>'covered_slots')::numeric then
    raise exception 'CHANGE_TERMS_INVALID' using errcode='22023';
  end if;

  if not exists(select 1 from public.agreement_execution ex where ex.agreement_id=v_agreement.id
    and ex.agreement_version=v_agreement.current_version and ex.state='CONFIRMED' and ex.worker_marked_done_at is null) then
    raise exception 'AGREEMENT_CHANGE_AFTER_WORK_DONE' using errcode='P0001';
  end if;

  if exists(select 1 from public.agreement_change_proposals where agreement_id=v_agreement.id and status='PENDING') then
    raise exception 'AGREEMENT_CHANGE_PENDING' using errcode='P0001';
  end if;
  v_hash := encode(extensions.digest(convert_to(v_terms::text,'UTF8'),'sha256'),'hex');
  insert into public.agreement_change_proposals(
    agreement_id,base_version,proposed_terms,content_hash,reason,client_request_id,proposed_by_account_id
  ) values (
    p_agreement_id,v_agreement.current_version,v_terms,v_hash,nullif(btrim(p_reason),''),p_client_request_id,v_uid
  ) returning id into v_id;
  perform private.emit_event(
    case when v_uid=v_agreement.requester_account_id then v_agreement.worker_account_id else v_agreement.requester_account_id end,
    case when v_uid=v_agreement.requester_account_id then 'WORKER' else 'REQUESTER' end,
    'AGREEMENT_CHANGE_PROPOSED','AGREEMENT',v_agreement.id,v_agreement.current_version,
    'Predložena je izmena Dogovora','Pogledajte predlog i odgovorite u Dogovoru.',
    'agreement_change_proposed:'||v_id::text,'NORMAL',jsonb_build_object('proposal_id',v_id)
  );
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_propose_mutual_cancel_v1(p_agreement_id uuid, p_expected_terms_version integer, p_note text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid := auth.uid();
  v_note text := nullif(btrim(p_note), '');
  a public.agreements%rowtype;
  m private.agreement_mutual_cancellations_v1;
  v_other uuid; v_message uuid;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_agreement_id is null or p_client_request_id is null then raise exception 'INVALID_MUTUAL_CANCEL' using errcode = '22023'; end if;
  if char_length(v_note) > 500 then raise exception 'NOTE_TOO_LONG' using errcode = '22023'; end if;
  -- A repeated key answers with what it made; the same key for another Dogovor is refused.
  select * into m from private.agreement_mutual_cancellations_v1 where proposer_account_id = uid and client_request_id = p_client_request_id;
  if found then
    if m.agreement_id <> p_agreement_id then raise exception 'MUTUAL_CANCEL_KEY_REUSED' using errcode = 'P0001'; end if;
    return private.mutual_cancel_receipt_v1(m, uid);
  end if;
  -- Need, then Agreement (the writers' order); also the terms the person saw.
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  select * into a from public.agreements where id = p_agreement_id for update;
  if not found or uid not in (a.requester_account_id, a.worker_account_id) then raise exception 'NOT_PARTY' using errcode = '42501'; end if;
  if a.status <> 'CONFIRMED' then raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.agreement_execution x where x.agreement_id = a.id and x.state = 'CONFIRMED') then
    raise exception 'MUTUAL_CANCEL_NOT_ALLOWED' using errcode = 'P0001'; end if;
  -- With a blocked pair or a closing account there is nobody to ask: one-sided cancellation is the way.
  if private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
  or private.closure_account_restricted(a.requester_account_id) or private.closure_account_restricted(a.worker_account_id) then
    raise exception 'MUTUAL_CANCEL_UNAVAILABLE' using errcode = 'P0001'; end if;
  perform private.mutual_cancel_settle_v1(a.id);
  if exists (select 1 from private.agreement_mutual_cancellations_v1 where agreement_id = a.id and status = 'PENDING') then
    raise exception 'MUTUAL_CANCEL_PENDING' using errcode = 'P0001'; end if;
  v_other := case when uid = a.requester_account_id then a.worker_account_id else a.requester_account_id end;
  insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, body)
  values (a.id, a.current_version, uid, 'Predlažem sporazumni prekid Dogovora.' || coalesce(' Napomena: ' || v_note, ''))
  returning id into v_message;
  insert into private.agreement_mutual_cancellations_v1(agreement_id, agreement_version, proposer_account_id, responder_account_id,
    client_request_id, message_id, expires_at)
  values (a.id, a.current_version, uid, v_other, p_client_request_id, v_message, statement_timestamp() + interval '48 hours')
  returning * into m;
  perform private.emit_event(v_other, case when v_other = a.worker_account_id then 'WORKER' else 'REQUESTER' end,
    'EXECUTION_STATE_CHANGED', 'AGREEMENT', a.id, a.current_version,
    'Predlog za sporazumni prekid', 'Odgovorite u Dogovoru u roku od 48 sati.',
    'agreement-mutual-cancel:' || m.id::text, 'NORMAL', '{}'::jsonb, m.expires_at);
  return private.mutual_cancel_receipt_v1(m, uid);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_public_work_trust_v1(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_profile public.app_profiles;
  v_self boolean;
  v_mode text;
  v_open boolean;
  c jsonb;
begin
  -- PROFILE-TRUST (2026-10-07): the trust block of ONE worker profile ("Uskocer" face), keyed by the PUBLIC profile id like
  -- public.rpc_get_public_profile (the client holds a profile id on the public profile sheet and on every candidate card, never
  -- another person's account id). The gate stack of rpc_get_public_profile, in the same order and with the same safe failure
  -- (null = nothing here): an ACTIVE WORKER profile only, a closure-restricted viewer or subject, a blocked pair, another world.
  -- completedCount has exactly the exposure of the public profile's completedCount. agreedCount, reliabilityPercent and
  -- memberSince follow the owner's open privacy decision (private.profile_trust_visibility_v1(), default OWN_ONLY): only the
  -- person themself reads them until the row says PUBLIC. agreedCount is gated with them because agreedCount - completedCount
  -- would otherwise show how many Dogovori did not end in completion.
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if p_profile_id is null then raise exception 'PROFILE_ID_REQUIRED' using errcode = '22023'; end if;
  select p.* into v_profile from public.app_profiles p
   where p.id = p_profile_id and p.profile_status = 'ACTIVE' and p.kind = 'WORKER';
  if not found then return null; end if;
  if private.closure_account_restricted(v_actor) or private.closure_account_restricted(v_profile.account_id) then return null; end if;
  if private.safety_pair_blocked(v_actor, v_profile.account_id) then return null; end if;
  if not private.accounts_same_world(v_actor, v_profile.account_id) then return null; end if;
  v_self := v_profile.account_id = v_actor;
  v_mode := private.profile_trust_visibility_v1();
  v_open := v_self or v_mode = 'PUBLIC';
  c := private.work_trust_counts_v1(v_profile.id);
  return jsonb_build_object(
    'schema', 'PUBLIC_WORK_TRUST_V1',
    'profileId', v_profile.id,
    'role', 'WORKER',
    'self', v_self,
    'visibility', v_mode,
    'completedCount', (c->>'completed')::bigint,
    'agreedCount', case when v_open then (c->>'agreed')::bigint end,
    'reliabilityPercent', case when v_open then (c->>'reliabilityPercent')::integer end,
    'reliabilityState', case when not v_open then 'HIDDEN' when c->>'reliabilityPercent' is null then 'TOO_FEW' else 'AVAILABLE' end,
    'reliabilityMinimum', 5,
    'memberSince', case when v_open then to_char(date_trunc('month', v_profile.created_at at time zone 'Europe/Belgrade'), 'YYYY-MM-DD') end,
    'definition', 'WORK_TRUST_V1',
    'authoritative', true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_publish_accepted_ai_task_review(p_review_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.ai_task_reviews; c private.ai_task_review_commands; v_published jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(u);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=u;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 select * into c from private.ai_task_review_commands where review_id=r.id and account_id=u for update;
 if not found or c.client_request_id is distinct from p_client_request_id then raise exception 'TASK_REVIEW_COMMAND_MISMATCH' using errcode='42501'; end if;
 if c.state='PUBLISHED' then return private.ai_task_review_command_document(r.id); end if;
 -- An old ACCEPTED command can be read/replayed, but cannot publish a new
 -- task after the typed catalog becomes authoritative. Already PUBLISHED
 -- commands remain idempotent above; no historical data is removed.
 IF r.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' THEN
  -- The coordinated cutover pauses old writers; avoid taking catalog-before-Need
  -- locks here (the canonical publisher owns its existing Need lock order).
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
  THEN RAISE EXCEPTION 'TASK_REVIEW_STALE' USING ERRCODE='PT409'; END IF;
 END IF;
 if c.state<>'EVALUATED' or c.evaluation#>>'{decision,outcome}' is distinct from 'ALLOW' then raise exception 'PUBLICATION_DECISION_NOT_ALLOW' using errcode='55000'; end if;
 if r.policy_binding is distinct from private.ai_task_review_policy(r.envelope#>>'{location,taskCountryCode}')
 then raise exception 'TASK_REVIEW_POLICY_STALE' using errcode='PT409'; end if;
 IF r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2' AND NOT EXISTS(
  SELECT 1 FROM private.work_taxonomy_need_bindings_v1 b
  JOIN private.work_taxonomy_need_snapshots s ON s.need_id=b.need_id AND s.need_revision=b.need_revision AND s.category_id=b.category_id
  JOIN public.needs n ON n.id=b.need_id AND n.revision=b.need_revision AND n.category_id=b.category_id
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=b.owner_account_id
   AND batch.request_key=b.request_key AND batch.source_review_id=b.source_review_id AND batch.catalog_version=b.catalog_version
  WHERE b.owner_account_id=u AND b.request_key=c.client_request_id AND b.source_review_id=r.id
   AND b.need_id=c.need_id AND b.need_revision=c.need_revision AND n.requester_account_id=u
   AND s.reviewed_by_requester AND s.classification_state='CONFIRMED'
   AND b.result->>'status'='BOUND_NEED_REVISION_V2' AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2'
   AND batch.result->>'status'='COMMITTED_V2'
   AND batch.review_digest=r.envelope->>'displayedContentDigest'
   AND b.result->'executionScopes'=private.taxonomy_need_review_facts_v2(r.envelope)->'scopes'
 ) THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
 v_published:=public.rpc_publish_need_canonical(c.need_id,c.need_revision,(c.evaluation#>>'{decision,decisionSequence}')::bigint,
  null,'v5-publish:'||r.id::text);
 update private.ai_task_review_commands set state='PUBLISHED',published=v_published where review_id=r.id;
 return private.ai_task_review_command_document(r.id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_publish_need_canonical(p_need_id uuid, p_expected_revision integer, p_decision_sequence bigint, p_response_deadline timestamp with time zone DEFAULT NULL::timestamp with time zone, p_client_request_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_request_id text := btrim(coalesce(p_client_request_id, ''));
  v_request_payload jsonb;
  v_request_hash text;
  v_existing private.need_publish_commands%rowtype;
  v_need public.needs%rowtype;
  v_decision private.need_publication_decisions%rowtype;
  v_bundle private.publication_policy_bundles%rowtype;
  v_fp jsonb;
  v_context jsonb;
  v_public_media text[];
  v_rule_count integer;
  v_rule_snapshot jsonb;
  v_result jsonb;
  v_now timestamptz := statement_timestamp();
begin
  if v_actor is null then
    raise exception 'AUTH_REQUIRED' using errcode='28000';
  end if;
  if p_need_id is null or p_expected_revision is null or p_decision_sequence is null then
    raise exception 'PUBLISH_ID_REVISION_DECISION_REQUIRED' using errcode='22004';
  end if;
  if p_expected_revision <= 0 or p_decision_sequence <= 0 then
    raise exception 'PUBLISH_REVISION_DECISION_INVALID' using errcode='22023';
  end if;
  if char_length(v_request_id) < 8 or char_length(v_request_id) > 200 then
    raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';
  end if;

  v_request_payload := jsonb_build_object(
    'needId', p_need_id,
    'expectedRevision', p_expected_revision,
    'decisionSequence', p_decision_sequence,
    'responseDeadline', null
  );
  v_request_hash := encode(
    extensions.digest(convert_to(v_request_payload::text, 'UTF8'), 'sha256'),
    'hex'
  );

  perform pg_advisory_xact_lock(
    hashtextextended(v_actor::text || E'\n' || v_request_id, 0)
  );

  select * into v_existing
    from private.need_publish_commands c
   where c.requester_account_id = v_actor
     and c.client_request_id = v_request_id
   for update;

  if found then
    if v_existing.request_hash <> v_request_hash then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
    end if;
    return v_existing.result || jsonb_build_object('idempotentReplay', true);
  end if;

  -- WI-62: no application deadline; the retired argument is accepted only as null (phase 2 drops it).
  if p_response_deadline is not null then
    raise exception 'RESPONSE_DEADLINE_RETIRED' using errcode='22023';
  end if;

  -- PKG-028b: a fixed-time task whose start has already passed cannot be offered to anyone. Checked before
  -- the publication context, and only on the caller's own task, so nobody learns another person's schedule.
  if exists (select 1 from public.needs n
              where n.id = p_need_id and n.requester_account_id = v_actor
                and n.schedule_kind = 'FIXED_WINDOW' and n.starts_at <= clock_timestamp()) then
    raise exception 'FIXED_WINDOW_START_PASSED' using errcode='22023';
  end if;

  -- A recorded successful command is returned above even after its deadline or
  -- policy expiry; a new command must satisfy the entire current context.
  v_context:=private.need_publication_context(p_need_id,p_expected_revision,v_actor);
  if v_context->>'kind'<>'READY' then raise exception 'PUBLICATION_CONTEXT_NOT_READY' using errcode='P0001',detail=v_context->>'code'; end if;

  select * into v_need
    from public.needs n
   where n.id = p_need_id
   for update;
  if not found then
    raise exception 'NEED_NOT_FOUND' using errcode='P0002';
  end if;
  if v_need.requester_account_id <> v_actor then
    raise exception 'NEED_NOT_OWNED' using errcode='42501';
  end if;
  if v_need.status <> 'DRAFT' then
    raise exception 'NEED_NOT_DRAFT' using errcode='P0001';
  end if;
  if v_need.revision <> p_expected_revision then
    raise exception 'NEED_REVISION_STALE' using errcode='PT409';
  end if;

  v_fp := private.need_publication_fingerprint_snapshot(p_need_id);
  if (v_fp->>'needRevision')::integer <> p_expected_revision then
    raise exception 'NEED_REVISION_STALE' using errcode='PT409';
  end if;
  v_public_media := array(
    select jsonb_array_elements_text(v_fp->'publicMediaRefs')
  );

  select * into v_decision
    from private.need_publication_decisions d
   where d.decision_sequence = p_decision_sequence;
  if not found then
    raise exception 'PUBLICATION_DECISION_NOT_FOUND' using errcode='P0002';
  end if;
  if v_decision.need_id <> p_need_id
     or v_decision.need_revision <> p_expected_revision then
    raise exception 'PUBLICATION_DECISION_SCOPE_MISMATCH' using errcode='P0001';
  end if;
  if v_decision.service_provenance->'evaluationContext' is distinct from v_context->'binding' then
    raise exception 'PUBLICATION_DECISION_CONTEXT_STALE' using errcode='PT409';
  end if;
  if v_decision.canonical_fingerprint <> v_fp->>'canonicalFingerprint'
     or v_decision.private_materiality_marker <> v_fp->>'privateMaterialityMarker'
     or v_decision.public_geography_snapshot is distinct from v_fp->'publicGeography'
     or v_decision.public_media_refs is distinct from v_public_media then
    raise exception 'PUBLICATION_DECISION_FINGERPRINT_STALE' using errcode='P0001';
  end if;

  if exists (
    select 1
      from private.need_publication_decisions newer
     where newer.need_id = p_need_id
       and newer.need_revision = p_expected_revision
       and newer.decision_sequence > v_decision.decision_sequence
  ) then
    raise exception 'PUBLICATION_DECISION_STALE' using errcode='P0001';
  end if;

  -- Any REVIEW or BLOCK for this revision is final, including one recorded
  -- before a later ALLOW; only a new revision can be evaluated again.
  if v_decision.outcome <> 'ALLOW'
     or exists (
       select 1
         from private.need_publication_decisions final
        where final.need_id = p_need_id
          and final.need_revision = p_expected_revision
          and final.outcome in ('REVIEW','BLOCK')
     ) then
    raise exception 'PUBLICATION_DECISION_NOT_ALLOW' using errcode='P0001';
  end if;

  if not private.publication_policy_bundle_ready(
       v_decision.policy_bundle_id,
       v_decision.jurisdiction,
       v_now
     ) then
    raise exception 'POLICY_BUNDLE_NOT_READY' using errcode='P0001';
  end if;

  if private.current_publication_policy_bundle(
       v_decision.policy_id,
       v_decision.jurisdiction,
       v_now
     ) is distinct from v_decision.policy_bundle_id then
    raise exception 'PUBLICATION_POLICY_STALE' using errcode='P0001';
  end if;

  select * into v_bundle
    from private.publication_policy_bundles b
   where b.id = v_decision.policy_bundle_id;
  if not found
     or v_bundle.policy_id <> v_decision.policy_id
     or v_bundle.version <> v_decision.policy_version
     or v_bundle.jurisdiction <> v_decision.jurisdiction then
    raise exception 'PUBLICATION_POLICY_PROVENANCE_MISMATCH' using errcode='P0001';
  end if;

  select count(*)::integer,
         coalesce(
           jsonb_agg(
             jsonb_build_object(
               'ruleId', r.rule_id,
               'provenance', r.rule_provenance
             ) order by r.rule_id
           ),
           '[]'::jsonb
         )
    into v_rule_count, v_rule_snapshot
    from private.publication_policy_rule_refs r
   where r.bundle_id = v_decision.policy_bundle_id
     and r.rule_id = any(v_decision.rule_ids);

  if v_rule_count <> cardinality(v_decision.rule_ids)
     or v_rule_snapshot is distinct from v_decision.rule_provenance_snapshot then
    raise exception 'PUBLICATION_POLICY_RULE_PROVENANCE_STALE' using errcode='P0001';
  end if;

  if not private.publication_policy_bundle_ready(v_decision.policy_bundle_id,v_decision.jurisdiction,clock_timestamp()) then raise exception 'POLICY_BUNDLE_NOT_READY' using errcode='P0001'; end if;

  -- Same transaction: any later failure rolls back source cancellation and deliveries.
  perform private.finalize_task_replacement(p_need_id);
  perform set_config('uskoci.need_lifecycle', 'PUBLISH', true);
  update public.needs n
     set status = 'PUBLISHED',
         published_at = v_now
   where n.id = p_need_id
     and n.status = 'DRAFT'
     and n.revision = p_expected_revision
  returning n.* into v_need;
  perform set_config('uskoci.need_lifecycle', '', true);

  if not found then
    raise exception 'NEED_PUBLISH_CONFLICT' using errcode='PT409';
  end if;

  if not exists (
    select 1 from private.dispatch_schedule s where s.need_id = p_need_id
  ) then
    raise exception 'DISPATCH_SCHEDULE_MISSING' using errcode='P0001';
  end if;

  v_result := jsonb_build_object(
    'needId', v_need.id,
    'status', v_need.status,
    'publishedAt', v_need.published_at,
    'responseDeadline', null,
    'idempotentReplay', false
  );

  insert into private.need_publish_commands(
    requester_account_id,
    client_request_id,
    request_hash,
    need_id,
    expected_revision,
    decision_id,
    decision_sequence,
    canonical_fingerprint,
    policy_bundle_id,
    result
  ) values (
    v_actor,
    v_request_id,
    v_request_hash,
    p_need_id,
    p_expected_revision,
    v_decision.id,
    v_decision.decision_sequence,
    v_decision.canonical_fingerprint,
    v_decision.policy_bundle_id,
    v_result
  );

  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_publish_processor_map(p_map_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_entries jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  p private.processor_map_sets%rowtype;
  item jsonb;
  provider_code_input text;
  legal_role_input text;
  data_categories_input jsonb;
  required_count integer;
  covered_count integer;
begin
  if coalesce(auth.role(),'')<>'service_role' then raise exception 'TRUSTED_SERVER_REQUIRED' using errcode='42501'; end if;
  if char_length(btrim(coalesce(p_map_version,'')))<1 or char_length(btrim(p_map_version))>80 then raise exception 'PROCESSOR_MAP_VERSION_INVALID' using errcode='22023'; end if;
  if char_length(btrim(coalesce(p_counsel_reference,'')))<3 or char_length(btrim(p_counsel_reference))>500 then raise exception 'PROCESSOR_MAP_COUNSEL_REFERENCE_REQUIRED' using errcode='22023'; end if;
  if p_effective_at is null then raise exception 'PROCESSOR_MAP_EFFECTIVE_AT_REQUIRED' using errcode='22023'; end if;
  if p_entries is null or jsonb_typeof(p_entries)<>'array' or jsonb_array_length(p_entries)=0 then raise exception 'PROCESSOR_MAP_ENTRIES_REQUIRED' using errcode='22023'; end if;

  -- One publication at a time: a concurrent publisher observes the committed
  -- active map and receives the explicit refusal instead of a unique violation.
  perform pg_advisory_xact_lock(hashtextextended('uskoci:processor-map-publish',0));
  if exists(select 1 from private.processor_map_sets x where x.retired_at is null) then
    raise exception 'PROCESSOR_MAP_ACTIVE_ALREADY_EXISTS' using errcode='55000';
  end if;

  insert into private.processor_map_sets(map_version,counsel_reference,effective_at)
  values(btrim(p_map_version),btrim(p_counsel_reference),p_effective_at) returning * into p;

  for item in select value from jsonb_array_elements(p_entries) loop
    provider_code_input:=upper(btrim(coalesce(item->>'providerCode','')));
    if not exists(select 1 from private.processor_provider_inventory i where i.code=provider_code_input) then
      raise exception 'PROCESSOR_PROVIDER_UNKNOWN' using errcode='22023', detail=provider_code_input;
    end if;
    if not exists(select 1 from private.processor_provider_inventory i where i.code=provider_code_input and i.active) then
      raise exception 'PROCESSOR_PROVIDER_NOT_CURRENTLY_ACTIVE' using errcode='23514', detail=provider_code_input;
    end if;
    legal_role_input:=upper(btrim(coalesce(item->>'legalRole','')));
    if legal_role_input not in ('PROCESSOR','SUBPROCESSOR','INDEPENDENT_CONTROLLER') then
      raise exception 'PROCESSOR_LEGAL_ROLE_INVALID' using errcode='22023', detail=provider_code_input;
    end if;
    data_categories_input:=item->'dataCategories';
    if data_categories_input is null or jsonb_typeof(data_categories_input)<>'array' or jsonb_array_length(data_categories_input)=0
       or exists(select 1 from jsonb_array_elements(data_categories_input) x where jsonb_typeof(x.value)<>'string' or char_length(btrim(x.value#>>'{}'))<1) then
      raise exception 'PROCESSOR_DATA_CATEGORIES_INVALID' using errcode='22023', detail=provider_code_input;
    end if;
    if jsonb_typeof(item->'crossBorderTransfer') is distinct from 'boolean' then
      raise exception 'PROCESSOR_CROSS_BORDER_FLAG_REQUIRED' using errcode='22023', detail=provider_code_input;
    end if;

    insert into private.processor_map_entries(
      map_id,provider_code,legal_entity_name,legal_role,purpose,data_categories,processing_regions,
      cross_border_transfer,transfer_mechanism,dpa_reference,privacy_notice_url,
      retention_deletion_terms,subprocessor_terms,legal_basis_reference
    ) values(
      p.id,provider_code_input,btrim(coalesce(item->>'legalEntityName','')),legal_role_input,
      btrim(coalesce(item->>'purpose','')),data_categories_input,btrim(coalesce(item->>'processingRegions','')),
      (item->>'crossBorderTransfer')::boolean,btrim(coalesce(item->>'transferMechanism','')),
      btrim(coalesce(item->>'dpaReference','')),btrim(coalesce(item->>'privacyNoticeUrl','')),
      btrim(coalesce(item->>'retentionDeletionTerms','')),btrim(coalesce(item->>'subprocessorTerms','')),
      btrim(coalesce(item->>'legalBasisReference',''))
    );
  end loop;

  select count(*) into required_count from private.processor_provider_inventory i where i.active and i.required_current;
  select count(*) into covered_count
  from private.processor_provider_inventory i
  where i.active and i.required_current
    and exists(select 1 from private.processor_map_entries e where e.map_id=p.id and e.provider_code=i.code);
  if covered_count<>required_count then
    raise exception 'PROCESSOR_MAP_REQUIRED_COVERAGE_MISSING' using errcode='23514';
  end if;

  perform private.audit_marketplace(null,'PROCESSOR_MAP_PUBLISHED','SYSTEM',p.id,null,
    jsonb_build_object('mapVersion',p.map_version,'requiredCurrentProviders',required_count,'coveredCurrentProviders',covered_count));

  return jsonb_build_object('mapId',p.id,'mapVersion',p.map_version,'requiredCurrentProviders',required_count,
    'coveredCurrentProviders',covered_count,'runtimeProviderGateAdmitted',false);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_publish_retention_policy(p_policy_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_rules jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  p private.retention_policy_sets%rowtype;
  item jsonb;
  data_class_code text;
  required_count integer;
  covered_count integer;
begin
  if coalesce(auth.role(),'')<>'service_role' then raise exception 'TRUSTED_SERVER_REQUIRED' using errcode='42501'; end if;
  if char_length(btrim(coalesce(p_policy_version,'')))<1 or char_length(btrim(p_policy_version))>80 then raise exception 'RETENTION_POLICY_VERSION_INVALID' using errcode='22023'; end if;
  if char_length(btrim(coalesce(p_counsel_reference,'')))<3 or char_length(btrim(p_counsel_reference))>500 then raise exception 'RETENTION_COUNSEL_REFERENCE_REQUIRED' using errcode='22023'; end if;
  if p_effective_at is null then raise exception 'RETENTION_EFFECTIVE_AT_REQUIRED' using errcode='22023'; end if;
  if p_rules is null or jsonb_typeof(p_rules)<>'array' or jsonb_array_length(p_rules)=0 then raise exception 'RETENTION_RULES_REQUIRED' using errcode='22023'; end if;

  perform pg_advisory_xact_lock(hashtextextended('uskoci:retention-policy-publish',0));
  if exists(select 1 from private.retention_policy_sets x where x.retired_at is null) then
    raise exception 'RETENTION_ACTIVE_POLICY_ALREADY_EXISTS' using errcode='55000';
  end if;

  insert into private.retention_policy_sets(policy_version,counsel_reference,effective_at)
  values(btrim(p_policy_version),btrim(p_counsel_reference),p_effective_at) returning * into p;

  for item in select value from jsonb_array_elements(p_rules) loop
    data_class_code:=upper(btrim(coalesce(item->>'dataClass','')));
    if not exists(select 1 from private.retention_data_classes d where d.code=data_class_code and d.active) then
      raise exception 'RETENTION_DATA_CLASS_INVALID' using errcode='22023', detail=data_class_code;
    end if;
    insert into private.retention_policy_rules(policy_id,data_class,purpose,retention_period_text,deletion_trigger,exception_rule,legal_basis_reference)
    values(p.id,data_class_code,btrim(coalesce(item->>'purpose','')),btrim(coalesce(item->>'retentionPeriod','')),
      btrim(coalesce(item->>'deletionTrigger','')),btrim(coalesce(item->>'exceptionRule','')),btrim(coalesce(item->>'legalBasis','')));
  end loop;

  select count(*) into required_count from private.retention_data_classes d where d.active and d.required;
  select count(*) into covered_count
  from private.retention_policy_rules r join private.retention_data_classes d on d.code=r.data_class
  where r.policy_id=p.id and d.active and d.required;
  if covered_count<>required_count then
    raise exception 'RETENTION_POLICY_REQUIRED_COVERAGE_MISSING' using errcode='23514';
  end if;

  perform private.audit_marketplace(null,'RETENTION_POLICY_PUBLISHED','SYSTEM',p.id,null,
    jsonb_build_object('policyVersion',p.policy_version,'requiredDataClasses',required_count,'coveredDataClasses',covered_count));

  return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'requiredDataClasses',required_count,
    'coveredDataClasses',covered_count,'executionAdmitted',false);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_account_closure_execution(p_expected_user_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.closure_start_commands_v5;e private.closure_executions_v5;u uuid:=auth.uid();
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_client_request_id is null then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 select * into c from private.closure_start_commands_v5 where account_id=u and client_request_id=p_client_request_id;
 if not found then return jsonb_build_object('accountId',u,'clientRequestId',p_client_request_id,'found',false,'receipt',null,'execution',null,'authoritative',true);end if;
 select * into e from private.closure_executions_v5 where account_id=u and generation=(c.receipt->>'generation')::uuid;
 return jsonb_build_object('accountId',u,'clientRequestId',p_client_request_id,'found',true,'receipt',c.receipt,
 'execution',case when e.state='CLOSED' then e.receipt when e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then private.closure_erasure_progress_v5(e) else jsonb_build_object('accountId',u,'requestId',e.request_id,'generation',e.generation,'state',e.state,'policySha256',e.policy_sha256,'authoritative',true) end,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_account_lineage_service(p_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v private.account_lineage_v5;
begin
  if p_account_id is null then
    raise exception 'ACCOUNT_LINEAGE_INPUT_INVALID' using errcode = '22023';
  end if;
  select * into v from private.account_lineage_v5 where account_id = p_account_id;
  if not found then
    return jsonb_build_object('accountId', p_account_id, 'lineage', 'UNCLASSIFIED',
      'revision', 0, 'nonProduction', false, 'authoritative', true);
  end if;
  return jsonb_build_object('accountId', v.account_id, 'lineage', v.lineage, 'reason', v.reason,
    'sourceRef', v.source_ref, 'revision', v.revision,
    'nonProduction', private.account_is_non_production(v.account_id),
    'admittedAt', v.admitted_at, 'updatedAt', v.updated_at, 'authoritative', true);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_agreement_current_location(p_expected_user_id uuid, p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; e public.agreement_execution; can_use boolean; point jsonb; requested timestamptz;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_expected_user_id is distinct from u then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='42501'; end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id);
 if not found then raise exception 'AGREEMENT_NOT_AVAILABLE' using errcode='42501'; end if;
 select * into e from public.agreement_execution where agreement_id=a.id;
 can_use:=coalesce(a.status='CONFIRMED' and e.agreement_version=a.current_version and e.state in('CONFIRMED','AWAITING_REQUESTER')
   and e.mode in('PHYSICAL','PICKUP_DELIVERY') and private.safety_grant_valid(a.requester_account_id,a.worker_account_id,clock_timestamp()),false);
 if can_use then
  select c.created_at into requested from private.agreement_location_commands c
   where c.agreement_id=a.id and c.agreement_version=a.current_version and c.kind='REQUEST' and c.state='COMMITTED'
   and private.safety_grant_valid(a.requester_account_id,a.worker_account_id,c.created_at) order by c.created_at desc,c.client_request_id desc limit 1;
  select jsonb_build_object('latitude',p.latitude,'longitude',p.longitude,'accuracyMeters',p.accuracy_meters,
   'capturedAt',p.captured_at,'sharedAt',p.shared_at) into point
   from private.agreement_location_points p join private.agreement_location_commands c using(actor_account_id,client_request_id)
   where c.agreement_id=a.id and c.agreement_version=a.current_version and c.state='COMMITTED' and c.kind='SHARE'
   and c.actor_account_id=a.worker_account_id and private.safety_grant_valid(a.requester_account_id,a.worker_account_id,p.shared_at)
   order by p.shared_at desc,p.client_request_id desc limit 1;
 end if;
 return jsonb_build_object('agreementId',a.id,'agreementVersion',a.current_version,'role',case when u=a.worker_account_id then 'WORKER' else 'REQUESTER' end,
  'canShare',can_use and u=a.worker_account_id,'canRequest',can_use and u=a.requester_account_id,
  'requestedAt',requested,'point',point,'authoritative',true);
end; $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_agreement_location_command(p_expected_user_id uuid, p_agreement_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); c private.agreement_location_commands;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_expected_user_id is distinct from u then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='42501'; end if;
 select * into c from private.agreement_location_commands where actor_account_id=u and agreement_id=p_agreement_id and client_request_id=p_client_request_id;
 return jsonb_build_object('found',found,'command',case when found then private.agreement_location_receipt(c) else null end);
end; $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_agreement_message_window_v1(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer DEFAULT 24, p_after_count integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  return private.agreement_messages_v1_view(public.rpc_read_agreement_message_window_v2(p_expected_user_id, p_agreement_id, p_target_message_id, p_before_count, p_after_count),
    'AGREEMENT_MESSAGE_WINDOW_V1');
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_agreement_message_window_v2(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer DEFAULT 24, p_after_count integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := private.support_auth_v5(p_expected_user_id); ag public.agreements;
  target_at timestamptz; page_rows jsonb; photo_rows jsonb; messages jsonb; ids uuid[];
  has_before boolean; has_after boolean; before_cursor jsonb := null; after_cursor jsonb := null;
begin
  ag := private.agreement_voice_context_v1(u, p_agreement_id, null, false);
  if p_before_count is null or p_after_count is null or p_before_count not between 0 and 49 or p_after_count not between 0 and 49
     or p_before_count + p_after_count > 49 then
    raise exception 'CHAT_WINDOW_INVALID' using errcode = '22023';
  end if;
  select m.created_at into target_at from public.agreement_messages m where m.id = p_target_message_id and m.agreement_id = p_agreement_id;
  if not found then raise exception 'CHAT_MESSAGE_NOT_AVAILABLE' using errcode = '42501'; end if;
  with before_rows as materialized (
    select m.* from public.agreement_messages m where m.agreement_id = p_agreement_id and (m.created_at, m.id) < (target_at, p_target_message_id)
    order by m.created_at desc, m.id desc limit p_before_count + 1
  ), after_rows as materialized (
    select m.* from public.agreement_messages m where m.agreement_id = p_agreement_id and (m.created_at, m.id) > (target_at, p_target_message_id)
    order by m.created_at, m.id limit p_after_count + 1
  ), window_rows as (
    (select * from before_rows order by created_at desc, id desc limit p_before_count)
    union all
    (select m.* from public.agreement_messages m where m.id = p_target_message_id and m.agreement_id = p_agreement_id and m.created_at = target_at)
    union all
    (select * from after_rows order by created_at, id limit p_after_count)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'messageId', m.id, 'agreementVersion', m.agreement_version, 'senderAccountId', m.sender_account_id,
      'clientMessageId', m.client_message_id, 'body', m.body, 'createdAt', m.created_at,
      'kind', case when m.voice_asset_id is not null then 'VOICE' when cardinality(m.photo_asset_ids) > 0 then 'PHOTO' else 'TEXT' end,
      'mine', m.sender_account_id = u,
      'voice', (select jsonb_build_object('assetId', a.id, 'durationMs', a.duration_ms, 'byteSize', a.byte_size, 'contentType', 'audio/mp4')
                from private.agreement_voice_uploads_v1 a where a.id = m.voice_asset_id and a.attached_message_id = m.id
                  and a.agreement_id = m.agreement_id and a.agreement_version = m.agreement_version and a.state = 'READY')
    ) order by m.created_at, m.id), '[]'::jsonb),
    array_agg(m.id order by m.created_at, m.id),
    (select count(*) > p_before_count from before_rows), (select count(*) > p_after_count from after_rows)
    into page_rows, ids, has_before, has_after from window_rows m;
  if cardinality(ids) is null or cardinality(ids) > 50 or not p_target_message_id = any(ids) then
    raise exception 'CHAT_MESSAGE_NOT_AVAILABLE' using errcode = '42501';
  end if;
  photo_rows := public.rpc_read_agreement_photo_messages_v5(u, p_agreement_id, ids)->'messages';
  select jsonb_agg(r.value || jsonb_build_object('photos', p.value->'photos') order by r.ord)
    into messages from jsonb_array_elements(page_rows) with ordinality r(value, ord)
    join jsonb_array_elements(photo_rows) p(value) on p.value->>'messageId' = r.value->>'messageId'
      and p.value->>'agreementVersion' = r.value->>'agreementVersion'
      and p.value->'clientMessageId' = r.value->'clientMessageId' and p.value->>'body' = r.value->>'body';
  if messages is null or jsonb_array_length(messages) <> cardinality(ids)
     or exists(select 1 from jsonb_array_elements(messages) x where x->>'kind' = 'VOICE' and jsonb_typeof(x->'voice') <> 'object') then
    raise exception 'CHAT_MESSAGE_PROJECTION_CHANGED' using errcode = '55000';
  end if;
  if has_before then before_cursor := jsonb_build_object('createdAt', page_rows->0->'createdAt', 'messageId', page_rows->0->'messageId'); end if;
  if has_after then after_cursor := jsonb_build_object('createdAt', page_rows->-1->'createdAt', 'messageId', page_rows->-1->'messageId'); end if;
  perform private.support_auth_v5(u);
  return jsonb_build_object('schema', 'AGREEMENT_MESSAGE_WINDOW_V2', 'accountId', u, 'agreementId', p_agreement_id,
    'targetMessageId', p_target_message_id, 'messages', messages, 'beforeCursor', before_cursor, 'afterCursor', after_cursor,
    'asOf', statement_timestamp(), 'authoritative', true);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_agreement_messages_page_v1(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer DEFAULT 50, p_before_created_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  return private.agreement_messages_v1_view(public.rpc_read_agreement_messages_page_v2(p_expected_user_id, p_agreement_id, p_limit, p_before_created_at, p_before_id),
    'AGREEMENT_MESSAGES_PAGE_V1');
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_agreement_messages_page_v2(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer DEFAULT 50, p_before_created_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := private.support_auth_v5(p_expected_user_id); ag public.agreements;
  selected jsonb; page_rows jsonb; photo_rows jsonb; messages jsonb;
  ids uuid[]; older jsonb := null; has_older boolean;
begin
  ag := private.agreement_voice_context_v1(u, p_agreement_id, null, false);
  if p_limit is null or p_limit not between 1 and 50
     or (p_before_created_at is null) <> (p_before_id is null)
     or (p_before_created_at is not null and not isfinite(p_before_created_at)) then
    raise exception 'CHAT_CURSOR_INVALID' using errcode = '22023';
  end if;
  if p_before_id is not null and not exists(select 1 from public.agreement_messages m
      where m.agreement_id = p_agreement_id and m.id = p_before_id and m.created_at = p_before_created_at) then
    raise exception 'CHAT_CURSOR_INVALID' using errcode = '22023';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'messageId', m.id, 'agreementVersion', m.agreement_version, 'senderAccountId', m.sender_account_id,
      'clientMessageId', m.client_message_id, 'body', m.body, 'createdAt', m.created_at,
      'kind', case when m.voice_asset_id is not null then 'VOICE' when cardinality(m.photo_asset_ids) > 0 then 'PHOTO' else 'TEXT' end,
      'mine', m.sender_account_id = u,
      'voice', (select jsonb_build_object('assetId', a.id, 'durationMs', a.duration_ms, 'byteSize', a.byte_size, 'contentType', 'audio/mp4')
                from private.agreement_voice_uploads_v1 a where a.id = m.voice_asset_id and a.attached_message_id = m.id
                  and a.agreement_id = m.agreement_id and a.agreement_version = m.agreement_version and a.state = 'READY')
    ) order by m.created_at desc, m.id desc), '[]'::jsonb)
  into selected from (select x.* from public.agreement_messages x
    where x.agreement_id = p_agreement_id and (p_before_id is null or (x.created_at, x.id) < (p_before_created_at, p_before_id))
    order by x.created_at desc, x.id desc limit p_limit + 1) m;
  has_older := jsonb_array_length(selected) > p_limit;
  select coalesce(jsonb_agg(value order by ord desc), '[]'::jsonb), array_agg((value->>'messageId')::uuid order by ord desc)
    into page_rows, ids from jsonb_array_elements(selected) with ordinality r(value, ord) where ord <= p_limit;
  if cardinality(ids) > 0 then
    photo_rows := public.rpc_read_agreement_photo_messages_v5(u, p_agreement_id, ids)->'messages';
    select jsonb_agg(r.value || jsonb_build_object('photos', p.value->'photos') order by r.ord)
      into messages from jsonb_array_elements(page_rows) with ordinality r(value, ord)
      join jsonb_array_elements(photo_rows) p(value) on p.value->>'messageId' = r.value->>'messageId'
        and p.value->>'agreementVersion' = r.value->>'agreementVersion'
        and p.value->'clientMessageId' = r.value->'clientMessageId' and p.value->>'body' = r.value->>'body';
    if messages is null or jsonb_array_length(messages) <> cardinality(ids)
       or exists(select 1 from jsonb_array_elements(messages) x where x->>'kind' = 'VOICE' and jsonb_typeof(x->'voice') <> 'object') then
      raise exception 'CHAT_MESSAGE_PROJECTION_CHANGED' using errcode = '55000';
    end if;
    if has_older then older := jsonb_build_object('createdAt', page_rows->0->'createdAt', 'messageId', page_rows->0->'messageId'); end if;
  else messages := '[]'::jsonb; end if;
  perform private.support_auth_v5(u);
  return jsonb_build_object('schema', 'AGREEMENT_MESSAGES_PAGE_V2', 'accountId', u, 'agreementId', p_agreement_id,
    'messages', messages, 'olderCursor', older, 'asOf', statement_timestamp(), 'authoritative', true);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_agreement_photo_messages_v5(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);items jsonb;begin
 perform private.agreement_photo_context_v5(u,p_agreement_id,null,false);
 if p_message_ids is null or cardinality(p_message_ids) not between 1 and 50 or array_ndims(p_message_ids)<>1 or array_lower(p_message_ids,1)<>1
 or array_position(p_message_ids,null) is not null or(select count(distinct x) from unnest(p_message_ids)x)<>cardinality(p_message_ids)
 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if(select count(*) from public.agreement_messages where agreement_id=p_agreement_id and id=any(p_message_ids))<>cardinality(p_message_ids)
 then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 if exists(select 1 from public.agreement_messages m cross join lateral unnest(m.photo_asset_ids)x left join private.agreement_photo_uploads_v5 a on a.id=x
  where m.id=any(p_message_ids) and(a.id is null or a.attached_message_id is distinct from m.id or a.agreement_id<>m.agreement_id or a.agreement_version<>m.agreement_version or a.state<>'READY'))
 then raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode='55000';end if;
 select jsonb_agg(jsonb_build_object('messageId',m.id,'agreementVersion',m.agreement_version,'clientMessageId',m.client_message_id,'body',m.body,'assetIds',to_jsonb(m.photo_asset_ids),
 'photos',(select coalesce(jsonb_agg(jsonb_build_object('assetId',a.id,'width',a.width,'height',a.height,'byteSize',a.byte_size,'contentType','image/jpeg') order by ord),'[]')
 from unnest(m.photo_asset_ids) with ordinality x(id,ord) join private.agreement_photo_uploads_v5 a on a.id=x.id)) order by array_position(p_message_ids,m.id)) into items
 from public.agreement_messages m where m.id=any(p_message_ids);
 perform private.support_auth_v5(u);return jsonb_build_object('accountId',u,'agreementId',p_agreement_id,'messages',items,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_ai_task_review(p_review_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r private.ai_task_reviews;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=auth.uid();
 if not found or not exists(select 1 from public.ai_conversations where id=r.conversation_id and account_id=auth.uid())
 then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 return jsonb_build_object('review',r.envelope,'command',private.ai_task_review_command_document(r.id));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_ai_task_review_pre_evaluation_service(p_account_id uuid, p_input_digest text, p_policy_content_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e private.ai_task_review_pre_evaluations;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 IF p_account_id IS NULL OR p_input_digest IS NULL OR p_input_digest !~ '^[a-f0-9]{64}$'
 OR p_policy_content_sha256 IS NULL OR p_policy_content_sha256 !~ '^[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'TASK_REVIEW_INPUT_INVALID' USING errcode='22023'; END IF;
 PERFORM private.closure_assert_open(p_account_id);
 SELECT * INTO e FROM private.ai_task_review_pre_evaluations WHERE account_id=p_account_id AND input_digest=p_input_digest
  AND policy_content_sha256=p_policy_content_sha256 AND state='DECIDED';
 IF NOT FOUND THEN RETURN jsonb_build_object('state','NONE','authoritative',false); END IF;
 RETURN jsonb_build_object('state','DECIDED','outcome',e.outcome,'ruleIds',to_jsonb(e.rule_ids),
  'safeReasonCodes',to_jsonb(e.safe_reason_codes),'modelRef',e.model_ref,'authoritative',false);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_group_command_v5(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();g private.group_conversations_v5;m private.group_messages_v5;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_group_id is null or p_client_request_id is null then raise exception 'GROUP_MESSAGE_INVALID' using errcode='22023';end if;
 select * into g from private.group_conversations_v5 where id=p_group_id;
 if not found or not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select * into m from private.group_messages_v5 where group_id=g.id and sender_account_id=u and client_request_id=p_client_request_id;
 return jsonb_build_object('accountId',u,'groupId',g.id,'clientRequestId',p_client_request_id,'found',found,
  'receipt',case when found then private.group_message_receipt_v5(m,true) end,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_group_context_v5(p_expected_user_id uuid, p_agreement_id uuid, p_management_after_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();a public.agreements;g private.group_conversations_v5;n public.needs;members jsonb;management jsonb;unread integer;active_member boolean;management_next uuid;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id);
 if not found or private.closure_account_restricted(u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select * into g from private.group_conversations_v5 where need_id=a.need_id;
 if not found then return jsonb_build_object('accountId',u,'agreementId',a.id,'needId',a.need_id,'available',false,'group',null,'authoritative',true);end if;
 if not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select * into n from public.needs where id=g.need_id;
 active_member:=g.requester_account_id=u or exists(select 1 from private.group_memberships_v5 where group_id=g.id and account_id=u and ended_sequence is null);
 -- Former members do not learn later admissions or management changes.
 if active_member then
  select coalesce(jsonb_agg(jsonb_build_object('accountId',x.account_id,'profileId',x.profile_id,'displayName',coalesce(nullif(p.display_name,''),'Učesnik'),
   'role',x.role) order by x.role,x.account_id),'[]'::jsonb) into members
  from (select g.requester_account_id account_id,n.requester_profile_id profile_id,'REQUESTER'::text role
   union select m.account_id,m.profile_id,'PARTICIPANT' from private.group_memberships_v5 m where m.group_id=g.id and m.ended_sequence is null) x
   join public.app_profiles p on p.id=x.profile_id where not private.closure_account_restricted(x.account_id)
    -- WI-11 / F-307: a person blocked in either direction is not listed to the reader; the reader always sees self.
    and (x.account_id=u or not private.safety_pair_blocked(u,x.account_id));
 else members:='[]'::jsonb;end if;
 if u=g.requester_account_id then
  select coalesce(jsonb_agg(jsonb_build_object('agreementId',x.id,'accountId',x.worker_account_id,'status',x.status,'executionState',e.state,
   'problemOpened',e.problem_opened_at is not null) order by x.id),'[]'::jsonb) into management
  from (select * from public.agreements where need_id=g.need_id and (p_management_after_id is null or id>p_management_after_id) order by id limit 50) x
   left join public.agreement_execution e on e.agreement_id=x.id;
  select x.id into management_next from public.agreements x where x.need_id=g.need_id and (p_management_after_id is null or x.id>p_management_after_id)
   order by x.id offset 49 limit 1;
  if not exists(select 1 from public.agreements where need_id=g.need_id and id>management_next) then management_next:=null;end if;
 end if;
 select count(*)::integer into unread from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id
  where m.group_id=g.id and v.account_id=u and v.read_at is null;
 return jsonb_build_object('accountId',u,'agreementId',a.id,'needId',a.need_id,'available',true,'authoritative',true,
 'group',jsonb_build_object('groupId',g.id,'title',n.title,'canSend',private.group_can_send_v5(g,u),
 'terminal',n.status in('COMPLETED','CANCELLED','EXPIRED','ARCHIVED'),'role',case when u=g.requester_account_id then 'REQUESTER' else 'PARTICIPANT' end,
 'members',members,'management',management,'managementNextId',management_next,'unreadCount',unread));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_group_messages_v5(p_expected_user_id uuid, p_group_id uuid, p_after_sequence text DEFAULT NULL::text, p_before_sequence text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();g private.group_conversations_v5;after_seq bigint;before_seq bigint;messages jsonb;first_seq bigint;last_seq bigint;next_before text;next_after text;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if (p_after_sequence is not null and p_before_sequence is not null)
 or (p_after_sequence is not null and p_after_sequence!~'^(0|[1-9][0-9]{0,15})$')
 or (p_before_sequence is not null and p_before_sequence!~'^[1-9][0-9]{0,15}$') then raise exception 'GROUP_CURSOR_INVALID' using errcode='22023';end if;
 after_seq:=p_after_sequence::bigint;before_seq:=p_before_sequence::bigint;
 select * into g from private.group_conversations_v5 where id=p_group_id;
 if not found or not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select coalesce(jsonb_agg(jsonb_build_object('messageId',x.id,'sequence',x.sequence::text,'senderAccountId',x.sender_account_id,
  'body',x.body,'createdAt',x.created_at,'mine',x.sender_account_id=u) order by x.sequence),'[]'::jsonb),min(x.sequence),max(x.sequence)
 into messages,first_seq,last_seq from (select m.* from private.group_messages_v5 m
 join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
 where m.group_id=g.id and (after_seq is null or m.sequence>after_seq) and (before_seq is null or m.sequence<before_seq)
 order by case when after_seq is null then -m.sequence else m.sequence end limit 50) x;
 if exists(select 1 from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
  where m.group_id=g.id and m.sequence<first_seq) then next_before:=first_seq::text;end if;
 if exists(select 1 from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
  where m.group_id=g.id and m.sequence>last_seq) then next_after:=last_seq::text;end if;
 return jsonb_build_object('accountId',u,'groupId',g.id,'messages',messages,'nextBeforeSequence',next_before,'nextAfterSequence',next_after,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_latest_ai_task_review(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare rid uuid;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if not exists(select 1 from public.ai_conversations where id=p_conversation_id and account_id=auth.uid())
 then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 -- A committed owner command wins over a newer abandoned/prefetched review.
 select r.id into rid from private.ai_task_reviews r left join private.ai_task_review_commands c on c.review_id=r.id
 where r.account_id=auth.uid() and r.conversation_id=p_conversation_id order by (c.review_id is not null) desc,r.created_at desc,r.id limit 1;
 if rid is null then return null; end if;
 return public.rpc_read_ai_task_review(rid);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_media_asset_service(p_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 select * into a from private.owned_media_assets where id=p_asset_id and state='READY';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 return private.media_asset_document(a);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_media_upload(p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select * into a from private.owned_media_assets where account_id=auth.uid() and client_request_id=p_client_request_id and state<>'CANCELLED';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 return private.media_asset_document(a);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_my_legal_acceptance(p_client_request_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r public.account_legal_acceptance_events;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_client_request_id is null or length(p_client_request_id) not between 16 and 96 or p_client_request_id !~ '^[A-Za-z0-9_-]+$' then
  raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023'; end if;
 select * into r from public.account_legal_acceptance_events where account_id=u and request_id=p_client_request_id;
 return jsonb_build_object('accountId',u,'clientRequestId',p_client_request_id,'found',found,'authoritative',true,
  'receipt',case when r.id is not null then jsonb_build_object('accepted',true,'idempotentReplay',true,'acceptedAt',r.accepted_at,
   'termsVersion',r.terms_version_label,'termsSha256',r.terms_content_sha256,
   'privacyVersion',r.privacy_version_label,'privacySha256',r.privacy_content_sha256) else null end);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_my_safety_report_command(p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.safety_reports;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_client_request_id is null then raise exception 'SAFETY_REPORT_INPUT_INVALID' using errcode='22023'; end if;
 select * into r from private.safety_reports where reporter_account_id=u and client_request_id=p_client_request_id;
 return jsonb_build_object('accountId',u,'clientRequestId',p_client_request_id,'found',found,'authoritative',true,
  'receipt',case when r.id is not null then jsonb_build_object('reportId',r.id,'received',true,'createdAt',r.created_at,
   'clientRequestId',p_client_request_id,'idempotentReplay',true,'authoritative',true) else null end);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_need_media_assets_service(p_need_id uuid, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; result jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 select * into n from public.needs where id=p_need_id;
 if not found or n.revision is distinct from p_expected_revision then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if not private.media_refs_ready(n.requester_account_id,n.public_photo_paths) then raise exception 'PUBLIC_MEDIA_NOT_READY' using errcode='55000'; end if;
 select coalesce(jsonb_agg(private.media_asset_document(a) order by position(a.storage_path in array_to_string(n.public_photo_paths,','))),'[]'::jsonb)
 into result from private.owned_media_assets a where a.storage_path=any(n.public_photo_paths);
 return result;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_own_application_command_state_v1(p_response_id uuid, p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=auth.uid(); result jsonb;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 PERFORM private.closure_assert_open(u);
 SELECT jsonb_build_object('id',r.id,'need_id',r.need_id,'worker_account_id',r.worker_account_id,
  'current_version',r.current_version,'submitted_against_need_revision',r.submitted_against_need_revision,
  'status',r.status,'price_rsd',r.price_rsd,'price_basis',r.price_basis,'covered_slots',r.covered_slots,
  'scope_note',r.scope_note,'proposed_start_at',r.proposed_start_at,'proposed_end_at',r.proposed_end_at,
  'execution_scope',s.execution_scope) INTO result
 FROM public.marketplace_responses r LEFT JOIN private.response_application_snapshots s
  ON s.response_id=r.id AND s.response_version=r.current_version
 WHERE r.id=p_response_id AND r.need_id=p_need_id AND r.worker_account_id=u;
 RETURN result;
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_preselection_qa_command(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();c private.preselection_qa_commands;q private.preselection_qa_questions;answer_text text;payload jsonb;fingerprint text;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_need_id is null or p_client_request_id is null then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 select * into c from private.preselection_qa_commands where actor_account_id=u and request_id=p_client_request_id;
 if found then select * into q from private.preselection_qa_questions where id=(c.result->>'questionId')::uuid and need_id=p_need_id;end if;
 if c.actor_account_id is null or q.id is null then return jsonb_build_object('accountId',u,'needId',p_need_id,'clientRequestId',p_client_request_id,'found',false,'command',null,'authoritative',true);end if;
 if c.command_type='ASK' then
  fingerprint:=encode(extensions.digest(convert_to(q.question_text,'UTF8'),'sha256'),'hex');
  payload:=jsonb_build_object('questionId',q.id,'status','PENDING_ANSWER','needRevision',q.need_revision,'idempotentReplay',true);
 elsif c.command_type='ANSWER' then
  select a.answer_text into answer_text from private.preselection_qa_answer_versions a where a.question_id=q.id and a.answer_version=(c.result->>'answerVersion')::integer and a.answered_by_account_id=u;
  if not found then raise exception 'QA_RECEIPT_UNAVAILABLE' using errcode='55000';end if;
  fingerprint:=encode(extensions.digest(convert_to(answer_text,'UTF8'),'sha256'),'hex');
  payload:=jsonb_build_object('questionId',q.id,'status','ANSWERED_PUBLIC','answerVersion',c.result->'answerVersion','edited',c.result->'edited','idempotentReplay',true);
 elsif c.command_type='DISPOSITION' and c.result->>'status' in('IGNORED','REPORTED') then
  payload:=jsonb_build_object('questionId',q.id,'status',c.result->>'status','idempotentReplay',true);
 else raise exception 'QA_RECEIPT_UNAVAILABLE' using errcode='55000';end if;
 return jsonb_build_object('accountId',u,'needId',p_need_id,'clientRequestId',p_client_request_id,'found',true,'authoritative',true,
 'command',jsonb_build_object('type',c.command_type,'needRevision',q.need_revision,'textSha256',fingerprint,'receipt',payload));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_preselection_qa_context(p_expected_user_id uuid, p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();n public.needs;is_owner boolean;active_worker boolean;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_need_id is null then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 select * into n from public.needs where id=p_need_id;
 if not found then raise exception 'NEED_NOT_FOUND' using errcode='42501';end if;
 is_owner:=n.requester_account_id=u;
 if not is_owner and (n.status not in('PUBLISHED','SELECTION') or private.safety_pair_blocked(u,n.requester_account_id)) then raise exception 'NEED_NOT_FOUND' using errcode='42501';end if;
 perform private.closure_assert_open(u,n.requester_account_id);
 active_worker:=exists(select 1 from public.app_profiles where account_id=u and kind='WORKER' and profile_status='ACTIVE');
 -- Numeric policy V5_QA_LIMITS_1 is present. Every exact content decision
 -- remains required by the canonical command and provider adapter.
 return jsonb_build_object('accountId',u,'needId',n.id,'needRevision',n.revision,'title',n.title,
 'mode',case when is_owner then 'OWNER' else 'PUBLIC' end,'publicRevision',n.status in('PUBLISHED','SELECTION'),
 'activeWorker',active_worker,'canAsk',not is_owner and active_worker and n.status in('PUBLISHED','SELECTION'),'canComposeAnswer',is_owner and n.status in('PUBLISHED','SELECTION'),
 'ratePolicyState','READY','ratePolicyCode',null,'questionMaxChars',500,'answerMaxChars',1000,
 'contentDecision','EXACT_SERVER_DECISION_REQUIRED','authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_profile_avatar(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select * into p from public.app_profiles where id=p_profile_id and account_id=auth.uid();
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 return jsonb_build_object('profileId',p.id,'accountId',auth.uid(),'avatarPath',p.avatar_path,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_qa_classification(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null or auth.uid() is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_need_id is null or p_client_request_id is null then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 return private.qa_ai_status(auth.uid(),p_need_id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_response_submit_result(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  v_request_hash text;
  v_command private.response_submit_commands%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_client_request_id is null or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023';
  end if;
  -- The exact submit command hash, without reading today's task or profile.
  -- This owner-only receipt lookup never attempts the uncertain write again.
  v_request_hash := encode(sha256(convert_to(jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'workerProfileId', p_worker_profile_id,
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(p_scope_note, '')
  )::text, 'UTF8')), 'hex');
  select * into v_command from private.response_submit_commands
    where worker_account_id=u and client_request_id=p_client_request_id;
  if not found then
    return jsonb_build_object('found',false,'authoritative',true,'result',null);
  end if;
  if v_command.request_hash <> v_request_hash then
    raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
  end if;
  return jsonb_build_object('found',true,'authoritative',true,
    'result',v_command.result||jsonb_build_object('idempotentReplay',true));
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_response_submit_result_with_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  v_request_hash text;
  v_command private.response_submit_commands%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_client_request_id is null or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023';
  end if;
  -- The exact submit command hash, without reading today's task or profile.
  -- This owner-only receipt lookup never attempts the uncertain write again.
  v_request_hash := encode(sha256(convert_to((jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'workerProfileId', p_worker_profile_id,
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(p_scope_note, '')
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END || CASE WHEN p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('expectedCapacityRevision',p_expected_capacity_revision) END)::text, 'UTF8')), 'hex');
  select * into v_command from private.response_submit_commands
    where worker_account_id=u and client_request_id=p_client_request_id;
  if not found then
    return jsonb_build_object('found',false,'authoritative',true,'result',null);
  end if;
  if v_command.request_hash <> v_request_hash then
    raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
  end if;
  return jsonb_build_object('found',true,'authoritative',true,
    'result',v_command.result||jsonb_build_object('idempotentReplay',true));
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_response_submit_result_with_scope_v2(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  v_request_hash text;
  v_command private.response_submit_commands%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_client_request_id is null or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023';
  end if;
  -- The exact submit command hash, without reading today's task or profile.
  -- This owner-only receipt lookup never attempts the uncertain write again.
  v_request_hash := encode(sha256(convert_to((jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'workerProfileId', p_worker_profile_id,
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(p_scope_note, '')
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END || CASE WHEN p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('expectedCapacityRevision',p_expected_capacity_revision) END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');
  select * into v_command from private.response_submit_commands
    where worker_account_id=u and client_request_id=p_client_request_id;
  if not found then
    return jsonb_build_object('found',false,'authoritative',true,'result',null);
  end if;
  if v_command.request_hash <> v_request_hash then
    raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
  end if;
  return jsonb_build_object('found',true,'authoritative',true,
    'result',v_command.result||jsonb_build_object('idempotentReplay',true));
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_safety_target(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_actor uuid := auth.uid(); v_profile public.app_profiles; v_block private.account_blocks;
begin
 if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_profile_id is null then raise exception 'SAFETY_TARGET_INPUT_INVALID' using errcode='22023'; end if;
 -- Exactly the visibility of rpc_get_public_profile: anything it hides has no safety target either.
 select p.* into v_profile from public.app_profiles p
  where p.id=p_profile_id and p.profile_status='ACTIVE' and p.kind in ('REQUESTER','WORKER');
 if not found or v_profile.account_id=v_actor then return null; end if;
 if private.closure_account_restricted(v_actor) or private.closure_account_restricted(v_profile.account_id) then return null; end if;
 if private.safety_pair_blocked(v_actor,v_profile.account_id) then return null; end if;
 if not private.accounts_same_world(v_actor,v_profile.account_id) then return null; end if;
 -- The caller's own outgoing choice only. An incoming block is never disclosed; a block in either
 -- direction has already returned null above, so a returned target is never an active block.
 select * into v_block from private.account_blocks
  where blocker_account_id=v_actor and blocked_account_id=v_profile.account_id;
 return jsonb_build_object('profileId',v_profile.id,'accountId',v_actor,'targetAccountId',v_profile.account_id,
  'blocked',coalesce(v_block.active,false),'revision',coalesce(v_block.revision,0),'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_selection_result(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text, p_covered_slots integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  u uuid := auth.uid();
  sid uuid;
  v_command private.selection_commands%rowtype;
  v_agreement public.agreements%rowtype;
  v_request_hash text;
BEGIN
  IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
  -- A still-unexpired JWT from a revoked/foreign session is no current authority.
  -- Use the existing server guard; missing or invalid session_id never falls back.
  BEGIN
    sid := (auth.jwt()->>'session_id')::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
    RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000';
  END;
  IF NOT private.push_session_valid(u,sid) THEN
    RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000';
  END IF;
  -- Same current-account closure authority as the Agreement SELECT policy.
  -- The existing shared lock orders this read with account closure.
  PERFORM private.closure_assert_open(u);
  IF p_need_id IS NULL OR p_response_id IS NULL
     OR p_need_revision IS NULL OR p_need_revision<1
     OR p_response_version IS NULL OR p_response_version<1
     OR p_covered_slots IS NULL OR p_covered_slots NOT BETWEEN 1 AND 50
     OR p_content_hash IS NULL OR p_content_hash !~ '^[a-f0-9]{64}$'
     OR p_client_request_id IS NULL OR char_length(btrim(p_client_request_id)) NOT BETWEEN 8 AND 200 THEN
    RAISE EXCEPTION 'SELECTION_COMMAND_INVALID' USING errcode='22023';
  END IF;

  SELECT * INTO v_command FROM private.selection_commands
    WHERE requester_account_id=u AND client_request_id=p_client_request_id;
  IF NOT FOUND THEN
    -- A snapshot with no committed receipt does not prove a prior request failed.
    -- No selection lock, writer or fallback from today's candidate is invoked.
    RETURN jsonb_build_object('schema','SELECTION_RESULT_V1','authoritative',true,'found',false,'result',null);
  END IF;
  -- Recompute the writer's hash from the caller's exact reviewed intent. Do not
  -- borrow today's task, application version or capacity to fill missing data.
  v_request_hash := encode(sha256(convert_to(jsonb_build_object(
    'requesterAccountId',u,'needId',p_need_id,'needRevision',p_need_revision,
    'responseId',p_response_id,'responseVersion',p_response_version,
    'contentHash',p_content_hash,'coveredSlots',p_covered_slots
  )::text,'UTF8')),'hex');
  IF v_command.request_hash IS DISTINCT FROM v_request_hash
     OR v_command.need_id IS DISTINCT FROM p_need_id
     OR v_command.need_revision IS DISTINCT FROM p_need_revision
     OR v_command.response_id IS DISTINCT FROM p_response_id
     OR v_command.response_version IS DISTINCT FROM p_response_version
     OR v_command.response_content_hash IS DISTINCT FROM p_content_hash
     OR v_command.covered_slots IS DISTINCT FROM p_covered_slots THEN
    RAISE EXCEPTION 'IDEMPOTENCY_KEY_REUSED' USING errcode='22023';
  END IF;
  SELECT * INTO v_agreement FROM public.agreements a
    WHERE a.id=v_command.agreement_id AND a.requester_account_id=u
      AND a.selection_id=v_command.selection_id AND a.need_id=v_command.need_id
      AND a.selected_response_id=v_command.response_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SELECTION_RESULT_UNAVAILABLE' USING errcode='42501';
  END IF;
  -- Blocking/partner closure preserve the caller's own cooperation history.
  -- This minimal receipt grants no messaging, contact, location or media access.
  -- A terminal Agreement is reported honestly, never as a newly active one.
  RETURN jsonb_build_object('schema','SELECTION_RESULT_V1','authoritative',true,'found',true,
    'result',jsonb_build_object(
      'agreementId',v_agreement.id,'agreementStatus',v_agreement.status,
      'needId',v_command.need_id,'needRevision',v_command.need_revision,
      'responseId',v_command.response_id,'responseVersion',v_command.response_version,
      'contentHash',v_command.response_content_hash,'coveredSlots',v_command.covered_slots,
      'clientRequestId',v_command.client_request_id));
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_task(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare result jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  -- RLS remains the authority for the task and all embedded relations.
  -- Composite computed fields receive ONLY an ID, never a whole-row reference.
  select jsonb_build_object(
    'id', n.id,
    'requester_profile_id', n.requester_profile_id,
    'status', n.status,
    'title', n.title,
    'description', n.description,
    'category', n.category,
    'approximate_city', n.approximate_city,
    'approximate_area', n.approximate_area,
    'approximate_lat', n.approximate_lat,
    'approximate_lng', n.approximate_lng,
    'schedule_kind', n.schedule_kind,
    'starts_at', n.starts_at,
    'ends_at', n.ends_at,
    'required_slots', n.required_slots,
    'mode', n.mode,
    'requester_price_rsd', n.requester_price_rsd,
    'required_skills', n.required_skills,
    'required_tools', n.required_tools,
    'required_vehicles', n.required_vehicles,
    'verified_identity_required', n.verified_identity_required,

    'public_photo_paths', n.public_photo_paths,
    'revision', n.revision,
    'published_at', n.published_at,
    'created_at', n.created_at,
    'updated_at', n.updated_at,
    'response_deadline', null,



    'minimum_experience_years', n.minimum_experience_years,
    'execution_location_mode', n.execution_location_mode,
    'required_licenses', n.required_licenses,
    'remaining_search_closed_at', n.remaining_search_closed_at,
    'task_country_code', n.task_country_code,
    'task_timezone', n.task_timezone,
    'price_basis', n.price_basis,
    'covered_slots', public.covered_slots(jsonb_populate_record(null::public.needs, jsonb_build_object('id', n.id))),
    'selectable_application_count', public.selectable_application_count(jsonb_populate_record(null::public.needs, jsonb_build_object('id', n.id))),
    'marketplace_responses', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id) order by r.id), '[]'::jsonb) from public.marketplace_responses r where r.need_id=n.id),
    'need_geography', (select jsonb_build_object('public_topology', g.public_topology) from public.need_geography g where g.need_id=n.id),
    'need_requirement_details', (select jsonb_build_object('critical_conditions', d.critical_conditions) from public.need_requirement_details d where d.need_id=n.id)
  ) into result from public.needs n where n.id=p_need_id;
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_task_photos(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; refs text[]; photos jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=auth.uid();
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 refs:=private.media_task_refs(c.id);
 select coalesce(jsonb_agg(private.media_asset_document(a)||jsonb_build_object('selected',a.storage_path=any(refs) or (a.conversation_id=c.id and a.selected and a.state in('PROCESSING','STAGED'))) order by a.created_at,a.id),'[]'::jsonb)
 into photos from private.owned_media_assets a where a.account_id=auth.uid() and a.scope='TASK'
  and (a.storage_path=any(refs) or (a.conversation_id=c.id and a.selected and a.state in('PROCESSING','STAGED')));
 return jsonb_build_object('conversationId',c.id,'accountId',auth.uid(),'photos',photos,'ready',private.media_refs_ready(auth.uid(),refs)
  and not exists(select 1 from private.owned_media_assets where conversation_id=c.id and selected and state in('PROCESSING','STAGED')),'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if not exists(select 1 from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid())
 then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 return private.worker_ai_document(p_conversation_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai_context_service(p_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare doc jsonb; v_mode jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if not exists(select 1 from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=p_account_id)
 then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 doc:=private.worker_ai_document(p_conversation_id);
 if doc is null or doc->>'status'<>'OPEN' or doc->>'safety' in ('BLOCK','REVIEW') or doc->'stale'='true'::jsonb then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- One service-mode context per read; the capacity context receives exactly the same value.
 v_mode:=private.worker_ai_service_mode_context_v1(p_account_id,p_conversation_id);
 -- Keep owned history intact. Only the exact USER message attached by a new
 -- claim and subsequently cancelled before dispatch is excluded from provider
 -- context. Legacy rows have no fabricated timestamp-based association.
 return jsonb_set(doc-array['review','saved'],'{messages}',coalesce((
  select jsonb_agg(m.value order by m.ordinality) from jsonb_array_elements(doc->'messages') with ordinality m(value,ordinality)
  where not exists(select 1 from private.worker_ai_turns t where t.account_id=p_account_id and t.conversation_id=p_conversation_id
   and t.cancelled_at is not null and t.user_message_id=(m.value->>'id')::uuid)), '[]'::jsonb)) || jsonb_build_object('serviceModeContext',
   v_mode) || jsonb_build_object('providerCapacityContext',private.worker_provider_capacity_context_v1(p_account_id,p_conversation_id,v_mode));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai_taxonomy(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_document jsonb;v_review jsonb;v_saved jsonb;v_review_id uuid;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.worker_ai_sessions
  WHERE conversation_id=p_conversation_id AND account_id=auth.uid())
 THEN RAISE EXCEPTION 'WORKER_AI_DENIED' USING errcode='42501'; END IF;
 v_document:=private.worker_ai_document(p_conversation_id);
 IF v_document IS NULL THEN RAISE EXCEPTION 'WORKER_AI_DENIED' USING errcode='42501'; END IF;
 SELECT r.envelope,r.id INTO v_review,v_review_id
 FROM private.worker_ai_reviews r
 WHERE r.conversation_id=p_conversation_id AND r.account_id=auth.uid()
   AND r.envelope ? 'classificationState'
 ORDER BY EXISTS(SELECT 1 FROM private.worker_ai_saves saved
   WHERE saved.review_id=r.id) DESC,r.created_at DESC,r.id DESC LIMIT 1;
 IF NOT FOUND THEN RETURN v_document; END IF;
 SELECT saved.receipt INTO v_saved FROM private.worker_ai_saves saved
 WHERE saved.review_id=v_review_id AND saved.account_id=auth.uid()
 ORDER BY saved.created_at DESC LIMIT 1;
 RETURN v_document||jsonb_build_object('review',v_review,'saved',v_saved);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai_turn_recovery(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null or p_expected_user_id is distinct from auth.uid() then raise exception 'AUTH_REQUIRED' using errcode='42501';end if;
 if p_conversation_id is null or p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023';end if;
 return private.worker_ai_turn_recovery_v5(auth.uid(),p_conversation_id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_record_need_publication_decision_service(p_need_id uuid, p_expected_revision integer, p_policy_id text, p_jurisdiction text, p_outcome text, p_rule_ids text[], p_decision_source text, p_safe_reason_codes text[] DEFAULT '{}'::text[], p_provider_ref text DEFAULT NULL::text, p_model_ref text DEFAULT NULL::text, p_reviewer_provenance jsonb DEFAULT '{}'::jsonb, p_service_provenance jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_need public.needs%rowtype;
  v_bundle_id uuid;
  v_policy_id text;
  v_policy_version integer;
  v_jurisdiction text;
  v_rule_ids text[];
  v_safe_reason_codes text[];
  v_rule_count integer;
  v_rule_snapshot jsonb;
  v_fp jsonb;
  v_identity_payload jsonb;
  v_identity text;
  v_decision_id uuid;
  v_sequence bigint;
  v_context jsonb;
  v_decision_at timestamptz;
begin
  if p_need_id is null or p_expected_revision is null then
    raise exception 'DECISION_NEED_REVISION_REQUIRED' using errcode='22004';
  end if;
  if coalesce(btrim(p_policy_id), '') = ''
     or coalesce(btrim(p_jurisdiction), '') = '' then
    raise exception 'POLICY_ID_JURISDICTION_REQUIRED' using errcode='22023';
  end if;
  if p_outcome is null or p_outcome not in ('ALLOW','CLARIFY','REVIEW','BLOCK') then
    raise exception 'DECISION_OUTCOME_INVALID' using errcode='22023';
  end if;
  if p_decision_source is distinct from 'PUBLICATION_EVALUATOR_V1' then
    raise exception 'DECISION_SOURCE_REQUIRED' using errcode='22023';
  end if;
  if jsonb_typeof(coalesce(p_reviewer_provenance, 'null'::jsonb)) <> 'object'
     or jsonb_typeof(coalesce(p_service_provenance, 'null'::jsonb)) <> 'object'
     or coalesce(p_service_provenance, '{}'::jsonb) = '{}'::jsonb then
    raise exception 'DECISION_PROVENANCE_INVALID' using errcode='22023';
  end if;

  if p_rule_ids is null or cardinality(p_rule_ids) not between 1 and 64 or array_ndims(p_rule_ids)<>1
     or exists(select 1 from unnest(p_rule_ids) r where r is null or r !~ '^[A-Z][A-Z0-9_-]{0,63}$')
     or (select count(distinct r) from unnest(p_rule_ids) r)<>cardinality(p_rule_ids)
     or p_safe_reason_codes is null or cardinality(p_safe_reason_codes)>64 or coalesce(array_ndims(p_safe_reason_codes),1)<>1
     or exists(select 1 from unnest(p_safe_reason_codes) r where r is null or r !~ '^[A-Z][A-Z0-9_-]{0,63}$')
     or (select count(distinct r) from unnest(p_safe_reason_codes) r)<>cardinality(p_safe_reason_codes)
     or octet_length(p_service_provenance::text)>65536 or octet_length(p_reviewer_provenance::text)>8192 then
    raise exception 'DECISION_OUTPUT_INVALID' using errcode='22023';
  end if;
  v_context:=private.need_publication_context(p_need_id,p_expected_revision,null);
  if v_context->>'kind'<>'READY' then raise exception 'PUBLICATION_CONTEXT_NOT_READY' using errcode='P0001',detail=v_context->>'code'; end if;
  if p_service_provenance is distinct from jsonb_build_object('evaluationContext',v_context->'binding') then
    raise exception 'PUBLICATION_CONTEXT_STALE' using errcode='PT409';
  end if;
  if p_policy_id is distinct from v_context#>>'{binding,policyId}' or p_jurisdiction is distinct from v_context#>>'{binding,jurisdiction}' then
    raise exception 'PUBLICATION_POLICY_STALE' using errcode='PT409';
  end if;
  if exists(select 1 from unnest(p_rule_ids) id where not exists(
       select 1 from jsonb_array_elements(v_context#>'{policy,rules}') r where r->>'ruleId'=id and (r->'outcomes') ? p_outcome))
     or exists(select 1 from unnest(p_safe_reason_codes) code where not exists(
       select 1 from jsonb_array_elements(v_context#>'{policy,rules}') r where r->>'ruleId'=any(p_rule_ids) and (r->'safeReasonCodes') ? code)) then
    raise exception 'DECISION_OUTPUT_NOT_IN_POLICY' using errcode='22023';
  end if;

  select * into v_need
    from public.needs
   where id = p_need_id
   for update;
  if not found then
    raise exception 'NEED_NOT_FOUND' using errcode='P0002';
  end if;
  if v_need.status <> 'DRAFT' then
    raise exception 'NEED_NOT_DRAFT' using errcode='P0001';
  end if;
  if v_need.revision <> p_expected_revision then
    raise exception 'NEED_REVISION_STALE' using errcode='PT409';
  end if;

  if not exists (
    select 1 from public.need_geography g
     where g.need_id = p_need_id
       and jsonb_typeof(g.public_topology) = 'object'
  ) then
    raise exception 'PUBLIC_GEOGRAPHY_NOT_CANONICAL' using errcode='P0001';
  end if;

  if not private.media_refs_ready(v_need.requester_account_id,v_need.public_photo_paths) then
    raise exception 'PUBLIC_MEDIA_REVIEW_AUTHORITY_NOT_READY' using errcode='P0001';
  end if;

  v_bundle_id := private.current_publication_policy_bundle(
    btrim(p_policy_id),
    btrim(p_jurisdiction),
    clock_timestamp()
  );
  if v_bundle_id is null then
    raise exception 'POLICY_BUNDLE_NOT_READY' using errcode='P0001';
  end if;

  select b.policy_id, b.version, b.jurisdiction
    into v_policy_id, v_policy_version, v_jurisdiction
    from private.publication_policy_bundles b
   where b.id = v_bundle_id;

  select coalesce(array_agg(x.rule_id order by x.rule_id), '{}'::text[])
    into v_rule_ids
    from (
      select distinct btrim(rid) as rule_id
        from unnest(coalesce(p_rule_ids, '{}'::text[])) rid
       where btrim(rid) <> ''
    ) x;

  if cardinality(v_rule_ids) = 0 then
    raise exception 'RULE_PROVENANCE_REQUIRED' using errcode='22023';
  end if;

  select count(*)::integer,
         coalesce(
           jsonb_agg(
             jsonb_build_object(
               'ruleId', r.rule_id,
               'provenance', r.rule_provenance
             ) order by r.rule_id
           ),
           '[]'::jsonb
         )
    into v_rule_count, v_rule_snapshot
    from private.publication_policy_rule_refs r
   where r.bundle_id = v_bundle_id
     and r.rule_id = any(v_rule_ids);

  if v_rule_count <> cardinality(v_rule_ids) then
    raise exception 'RULE_PROVENANCE_MISMATCH' using errcode='P0001';
  end if;

  select coalesce(array_agg(x.reason_code order by x.reason_code), '{}'::text[])
    into v_safe_reason_codes
    from (
      select distinct btrim(rc) as reason_code
        from unnest(coalesce(p_safe_reason_codes, '{}'::text[])) rc
       where btrim(rc) <> ''
    ) x;

  v_fp := private.need_publication_fingerprint_snapshot(p_need_id);
  if (v_fp->>'needRevision')::integer <> p_expected_revision then
    raise exception 'NEED_REVISION_STALE' using errcode='PT409';
  end if;

  v_identity_payload := jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_expected_revision,
    'canonicalFingerprint', v_fp->>'canonicalFingerprint',
    'policyBundleId', v_bundle_id,
    'policyId', v_policy_id,
    'policyVersion', v_policy_version,
    'jurisdiction', v_jurisdiction,
    'ruleIds', to_jsonb(v_rule_ids),
    'outcome', p_outcome,
    'safeReasonCodes', to_jsonb(v_safe_reason_codes),
    'decisionSource', btrim(p_decision_source),
    'providerRef', nullif(btrim(coalesce(p_provider_ref,'')),''),
    'modelRef', nullif(btrim(coalesce(p_model_ref,'')),''),
    'reviewerProvenance', p_reviewer_provenance,
    'serviceProvenance', p_service_provenance
  );
  v_identity := encode(
    extensions.digest(convert_to(v_identity_payload::text, 'UTF8'), 'sha256'),
    'hex'
  );

  if not private.publication_policy_bundle_ready(v_bundle_id,v_jurisdiction,clock_timestamp()) then raise exception 'POLICY_BUNDLE_NOT_READY' using errcode='P0001'; end if;

  -- REVIEW and BLOCK are final for this Need revision. Only the exact replay of
  -- that stored decision is returned; another outcome needs a new revision.
  if exists(select 1 from private.need_publication_decisions final
             where final.need_id=p_need_id and final.need_revision=p_expected_revision
               and final.outcome in('REVIEW','BLOCK') and final.decision_identity<>v_identity) then
    raise exception 'PUBLICATION_DECISION_FINAL' using errcode='P0001';
  end if;

  insert into private.need_publication_decisions(
    need_id,
    need_revision,
    fingerprint_schema_version,
    canonical_fingerprint,
    private_materiality_marker,
    public_geography_snapshot,
    public_media_refs,
    policy_bundle_id,
    policy_id,
    policy_version,
    jurisdiction,
    rule_ids,
    rule_provenance_snapshot,
    outcome,
    safe_reason_codes,
    decision_source,
    provider_ref,
    model_ref,
    reviewer_provenance,
    service_provenance,
    decision_identity
  ) values (
    p_need_id,
    p_expected_revision,
    'NEED_PUBLICATION_FINGERPRINT_V1',
    v_fp->>'canonicalFingerprint',
    v_fp->>'privateMaterialityMarker',
    v_fp->'publicGeography',
    array(select jsonb_array_elements_text(v_fp->'publicMediaRefs')),
    v_bundle_id,
    v_policy_id,
    v_policy_version,
    v_jurisdiction,
    v_rule_ids,
    v_rule_snapshot,
    p_outcome,
    v_safe_reason_codes,
    btrim(p_decision_source),
    nullif(btrim(coalesce(p_provider_ref,'')),''),
    nullif(btrim(coalesce(p_model_ref,'')),''),
    p_reviewer_provenance,
    p_service_provenance,
    v_identity
  )
  on conflict (decision_identity) do nothing
  returning id, decision_sequence, created_at into v_decision_id, v_sequence, v_decision_at;

  if v_decision_id is null then
    select d.id, d.decision_sequence, d.created_at
      into v_decision_id, v_sequence, v_decision_at
      from private.need_publication_decisions d
     where d.decision_identity = v_identity;
  end if;

  return jsonb_build_object(
    'decisionId', v_decision_id,
    'decisionSequence', v_sequence,
    'needId', p_need_id,
    'needRevision', p_expected_revision,
    'canonicalFingerprint', v_fp->>'canonicalFingerprint',
    'policyBundleId', v_bundle_id,
    'policyVersion', v_policy_version,
    'jurisdiction', v_jurisdiction,
    'outcome', p_outcome,
    'decisionAt', v_decision_at,
    'ruleIds', to_jsonb(v_rule_ids),
    'safeReasonCodes', to_jsonb(v_safe_reason_codes),
    'publishable', p_outcome='ALLOW',
    'authoritative', true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_record_push_readiness(p_sender_version text, p_observation text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare t timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_sender_version is distinct from 'PRE_V3_PUSH_READINESS_V1' or p_observation is null
 or p_observation not in('PROBE_ENABLED','PROBE_DISABLED','TICK_OK','TICK_DEGRADED','TICK_FAILED') then
  raise exception 'PUSH_READINESS_INPUT_INVALID' using errcode='22023'; end if;
 -- Timestamp AFTER serialization, so concurrent reports cannot move observed_at
 -- backwards or put last_success_at beyond a newer failed/disabled observation.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:push-runtime-readiness',11122));t:=clock_timestamp();
 insert into private.push_runtime_readiness(singleton,sender_version,observation,observed_at,last_success_at)
 values(true,p_sender_version,p_observation,t,case when p_observation='TICK_OK' then t end)
 on conflict(singleton) do update set sender_version=excluded.sender_version,observation=excluded.observation,observed_at=excluded.observed_at,
  last_success_at=case when excluded.observation='TICK_OK' then excluded.observed_at else private.push_runtime_readiness.last_success_at end;
 return jsonb_build_object('recorded',true,'observation',p_observation,'observedAt',t,'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_redact_account_closure_step_service(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;act private.closure_actions_v5;s private.closure_redaction_steps_v5;
 r record;plan jsonb;where_sql text;rel regclass;sets text;cnt integer:=0;more boolean;finished boolean;next_row jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 perform private.closure_erasure_assert_current_v5(e);
 select * into act from private.closure_actions_v5 where id=p_action_id and generation=e.generation and account_id=e.account_id for update;
 if not found or act.kind<>'RELATIONAL_REDACT' or p_attempt_id is null or act.attempt_id is distinct from p_attempt_id or act.state='PENDING' then raise exception 'CLOSURE_ATTEMPT_STALE' using errcode='PT409';end if;
 if exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED') then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
 select * into s from private.closure_redaction_steps_v5 where action_id=act.id and state='PENDING' order by ordinal limit 1 for update;
 if found then
  where_sql:=private.closure_redaction_scope_v5(s.relation_name);rel:=s.relation_name::regclass;
  if where_sql is null then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
  for r in execute format('select t.ctid as row_ctid,to_jsonb(t) as row_json from %s t where (%s) and private.closure_redaction_patch_v5($2,to_jsonb(t),$1,$3) is not null order by t.ctid limit 100 for update of t',rel,where_sql) using e.account_id,s.relation_name,e.generation loop
   plan:=private.closure_redaction_patch_v5(s.relation_name,r.row_json,e.account_id,e.generation);
   if plan is null then continue;end if;
   insert into private.closure_redaction_certificate_v5 values(pg_backend_pid(),txid_current(),e.account_id,e.generation,act.id,rel::oid,plan->>'operation',
    encode(extensions.digest(convert_to(r.row_json::text,'UTF8'),'sha256'),'hex'),plan->'patch');
   if plan->>'operation'='DELETE' then
    execute format('delete from %s where ctid=$1',rel) using r.row_ctid;
   elsif plan->>'operation'='UPDATE' then
    select string_agg(format('%I=(jsonb_populate_record(NULL::%s,$2)).%I',k,rel,k),',' order by k) into sets from jsonb_object_keys(plan->'patch') k;
    execute format('update %s as target set %s where ctid=$1 returning to_jsonb(target)',rel,sets) into next_row using r.row_ctid,plan->'patch';
    if rel='public.needs'::regclass and plan->'patch'@>'{"approximate_lat":null,"approximate_lng":null}'::jsonb and next_row->'approx_geog' is distinct from 'null'::jsonb then raise exception 'ERASURE_GENERATED_LOCATION_NOT_CLEAN';end if;
   else raise exception 'ERASURE_PATCH_INVALID';end if;
   delete from private.closure_redaction_certificate_v5 where backend_pid=pg_backend_pid() and transaction_id=txid_current();cnt:=cnt+1;
  end loop;
  execute format('select exists(select 1 from %s t where (%s) and private.closure_redaction_patch_v5($2,to_jsonb(t),$1,$3) is not null)',rel,where_sql) into more using e.account_id,s.relation_name,e.generation;
  if not more and rel='public.ai_structured_facts'::regclass and exists(select 1 from public.ai_structured_facts f where account_id=e.account_id and not exists(select 1 from private.retention_holds h where h.account_id=e.account_id and h.active and h.conversation_id=f.conversation_id)) then raise exception 'ERASURE_FOREIGN_REFERENCE';end if;
  update private.closure_redaction_steps_v5 set affected_rows=affected_rows+cnt,state=case when more then 'PENDING' else 'VERIFIED' end,verified_at=case when more then null else clock_timestamp() end where action_id=act.id and ordinal=s.ordinal;
 end if;
 finished:=not exists(select 1 from private.closure_redaction_steps_v5 where action_id=act.id and state<>'VERIFIED');
 if finished and act.state<>'VERIFIED' then update private.closure_actions_v5 set state='VERIFIED',verified_at=clock_timestamp(),evidence='RELATIONAL_ORDINARY_CONTENT_ERASED' where id=act.id;end if;
 return jsonb_build_object('accountId',e.account_id,'generation',e.generation,'actionId',act.id,'attemptId',act.attempt_id,'kind','RELATIONAL_REDACT',
  'state',case when finished then 'VERIFIED' else 'DISPATCHED' end,'rowsChanged',cnt,'completedSteps',(select count(*) from private.closure_redaction_steps_v5 where action_id=act.id and state='VERIFIED'),
  'totalSteps',cardinality(private.closure_redaction_relations_v5()),'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_remove_task_photo(p_conversation_id uuid, p_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; a private.owned_media_assets; refs text[];
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 c:=private.media_assert_task_edit(auth.uid(),p_conversation_id); refs:=private.media_task_refs(c.id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=auth.uid() and scope='TASK' for update;
 if not found or (a.conversation_id<>c.id and not(a.storage_path=any(refs))) then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if a.conversation_id=c.id then update private.owned_media_assets set selected=false where id=a.id; end if;
 perform private.media_write_task_refs(c,array_remove(refs,a.storage_path));
 return public.rpc_read_task_photos(c.id);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_renew_data_export_lease(p_receipt_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=p_attempt_id and receipt_id=r.id for update;
 if not found or r.active_export_attempt_id is distinct from a.id or r.status<>'PROCESSING' or r.export_revoked_at is not null or a.lease_until<=v_now or a.artifact_expires_at<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 b:=private.data_export_policy_binding();if b is null or b->>'sha256'<>a.policy_sha256 then raise exception 'EXPORT_POLICY_CHANGED' using errcode='PT409'; end if;
 update private.data_export_artifacts set lease_until=least(v_now+interval '120 seconds',artifact_expires_at) where id=a.id returning * into a;
 return jsonb_build_object('receiptId',r.id,'attemptId',a.id,'leaseExpiresAt',a.lease_until);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_reopen_remaining_search(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_request_id text := btrim(coalesce(p_client_request_id,''));
  v_reason text := left(btrim(coalesce(p_reason,'')),500);
  v_request_hash text;
  v_existing private.remaining_search_close_commands%rowtype;
  v_need public.needs%rowtype;
  v_selected_slots integer := 0;
  v_remaining integer := 0;
  v_at timestamptz;
  v_result jsonb;
begin
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null or p_expected_revision is null or p_expected_revision < 1 then
    raise exception 'NEED_ID_REVISION_REQUIRED' using errcode='22023';
  end if;
  if p_expected_closed_at is null or not isfinite(p_expected_closed_at) then
    raise exception 'SEARCH_CLOSURE_WITNESS_REQUIRED' using errcode='22023';
  end if;
  if char_length(v_request_id) not between 8 and 193 then
    raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';
  end if;

  v_request_hash := encode(
    extensions.digest(convert_to(jsonb_build_object(
      'command','REOPEN_REMAINING_SEARCH_V1',
      'needId',p_need_id,'expectedRevision',p_expected_revision,'reason',v_reason,
      'expectedClosedAtEpoch',extract(epoch from p_expected_closed_at)
    )::text,'UTF8'),'sha256'),'hex'
  );

  perform pg_advisory_xact_lock(hashtextextended(v_actor::text || E'\n' || ('reopen:'||v_request_id), 4410));

  select * into v_existing
  from private.remaining_search_close_commands c
  where c.requester_account_id=v_actor and c.client_request_id='reopen:'||v_request_id
  for update;
  if found then
    if v_existing.request_hash is distinct from v_request_hash
       or v_existing.result->>'command' is distinct from 'REOPEN_REMAINING_SEARCH_V1'
       or v_existing.result->>'needId' is distinct from p_need_id::text
       or v_existing.result->'remainingSearchClosed' is distinct from 'false'::jsonb
       or v_existing.result->'authoritative' is distinct from 'true'::jsonb then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='PT409';
    end if;
    return v_existing.result || jsonb_build_object('idempotentReplay',true);
  end if;

  select * into v_need from public.needs n where n.id=p_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  if v_need.requester_account_id <> v_actor then raise exception 'NEED_NOT_OWNED' using errcode='42501'; end if;
  if v_need.revision <> p_expected_revision then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;
  if v_need.remaining_search_closed_at is distinct from p_expected_closed_at then
    raise exception 'STALE_SEARCH_STATE' using errcode='PT409';
  end if;
  if v_need.remaining_search_closed_at is null then
    raise exception 'REMAINING_SEARCH_ALREADY_OPEN' using errcode='P0001';
  end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then
    raise exception 'NEED_REMAINING_SEARCH_NOT_REOPENABLE' using errcode='P0001';
  end if;

  select coalesce(sum(s.covered_slots),0)::integer into v_selected_slots
  from public.need_selections s
  where s.need_id=v_need.id and s.status='SELECTED';

  v_remaining := greatest(v_need.required_slots-v_selected_slots,0);
  if v_remaining < 1 then raise exception 'NO_REMAINING_SEARCH' using errcode='P0001'; end if;
  -- Sample after the Need lock: a request may have waited across the execution boundary.
  v_at := clock_timestamp();
  if not private.need_search_time_admitted_v1(v_need.id,v_at) then
    raise exception 'REMAINING_SEARCH_REOPEN_WINDOW_CLOSED' using errcode='P0001';
  end if;
  if private.closure_account_restricted(v_actor) then
    raise exception 'ACCOUNT_CLOSING' using errcode='P0001';
  end if;

  perform set_config('uskoci.need_lifecycle','CLOSE_REMAINING_SEARCH',true);
  update public.needs
     set remaining_search_closed_at=null,
         remaining_search_closed_by_account_id=null,
         remaining_search_close_reason=null,
         updated_at=v_at
   where id=v_need.id;
  perform set_config('uskoci.need_lifecycle','',true);

  perform private.enqueue_dispatch(v_need.id,v_at);

  perform private.audit_marketplace(
    v_actor,'REMAINING_SEARCH_REOPENED','NEED',v_need.id,v_need.revision,
    jsonb_build_object(
      'requiredSlots',v_need.required_slots,
      'selectedSlots',v_selected_slots,
      'reopenedRemainingSlots',v_remaining,
      'reasonProvided',v_reason<>''
    )
  );

  v_result := jsonb_build_object(
    'command','REOPEN_REMAINING_SEARCH_V1',
    'observedClosedAt',p_expected_closed_at,
    'needId',v_need.id,
    'revision',v_need.revision,
    'status',v_need.status,
    'requiredSlots',v_need.required_slots,
    'selectedSlots',v_selected_slots,
    'reopenedRemainingSlots',v_remaining,
    'remainingSearchClosed',false,
    'reopenedAt',v_at,
    'idempotentReplay',false,
    'authoritative',true
  );

  insert into private.remaining_search_close_commands(
    requester_account_id,client_request_id,request_hash,need_id,need_revision,result
  ) values(v_actor,'reopen:'||v_request_id,v_request_hash,v_need.id,v_need.revision,v_result);

  return v_result;
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_report_problem(p_agreement_id uuid, p_narrative text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid:=auth.uid();
  v_need_id uuid;
  n public.needs%rowtype;
  a public.agreements%rowtype;
  x public.agreement_execution%rowtype;
  narrative text:=nullif(btrim(p_narrative),'');
  first_report boolean;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if narrative is null then raise exception 'NARRATIVE_REQUIRED' using errcode='22023'; end if;
  if length(narrative)>4000 then raise exception 'NARRATIVE_TOO_LONG' using errcode='22023'; end if;

  select ag.need_id into v_need_id from public.agreements ag where ag.id=p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;

  select * into n from public.needs nd where nd.id=v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;

  select * into a from public.agreements ag where ag.id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  if uid<>a.requester_account_id and uid<>a.worker_account_id then
    raise exception 'NOT_PARTY' using errcode='42501';
  end if;
  if a.status<>'CONFIRMED' then
    raise exception 'AGREEMENT_NOT_REPORTABLE' using errcode='P0001',detail=a.status;
  end if;

  select * into x from public.agreement_execution ex where ex.agreement_id=a.id for update;
  if not found then raise exception 'EXECUTION_NOT_FOUND' using errcode='P0002'; end if;
  if x.state not in ('CONFIRMED','AWAITING_REQUESTER') then
    raise exception 'EXECUTION_NOT_REPORTABLE' using errcode='P0001',detail=x.state;
  end if;

  first_report:=x.problem_opened_at is null;

  update public.agreement_execution ex
     set problem_opened_at=coalesce(ex.problem_opened_at,statement_timestamp()),
         problem_narrative=coalesce(ex.problem_narrative,narrative),
         problem_opened_by=coalesce(ex.problem_opened_by,uid),
         updated_at=statement_timestamp()
   where ex.agreement_id=a.id
  returning ex.* into x;

  if first_report then
    if not private.safety_pair_blocked(a.requester_account_id,a.worker_account_id)
     and not private.closure_account_restricted(a.requester_account_id) and not private.closure_account_restricted(a.worker_account_id) then
    insert into public.agreement_messages(agreement_id,agreement_version,sender_account_id,body)
    values (a.id,a.current_version,uid,'⚠️ Prijavljen problem: '||narrative);
    end if;

    perform private.emit_event(
      case when uid=a.requester_account_id then a.worker_account_id else a.requester_account_id end,
      case when uid=a.requester_account_id then 'WORKER' else 'REQUESTER' end,
      'RECOVERY_OPENED',
      'AGREEMENT',a.id,a.current_version,
      'Prijavljen je problem',
      'Otvorite Dogovor da vidite prijavljeni problem.',
      'problem:'||a.id::text||':'||a.current_version::text,
      'NORMAL',
      jsonb_build_object('reportedByRole',
        case when uid=a.requester_account_id then 'REQUESTER' else 'WORKER' end),
      null
    );
  end if;

  return jsonb_build_object(
    'agreementId',a.id,
    'problemOpenedAt',x.problem_opened_at,
    'problemOpenedBy',x.problem_opened_by,
    'idempotentReplay',not first_report,
    'noAutomaticFaultOrDebt',true,
    'authoritative',true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_report_problem(p_agreement_id uuid, p_narrative text, p_expected_terms_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  return public.rpc_report_problem(p_agreement_id, p_narrative);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_request_data_export(p_client_request_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  v_request_id text:=btrim(coalesce(p_client_request_id,''));
  existing public.data_export_requests%rowtype;
  open_request public.data_export_requests%rowtype;
  created public.data_export_requests%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if char_length(v_request_id)<16 or char_length(v_request_id)>96 or v_request_id !~ '^[A-Za-z0-9_-]+$' then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('uskoci:data-export:'||u::text,0));

  select * into existing from public.data_export_requests d
  where d.account_id=u and d.client_request_id=v_request_id;
  if found then
    return jsonb_build_object(
      'receiptId',existing.id,'clientRequestId',existing.client_request_id,
      'status',existing.status,'requestedAt',existing.requested_at,
      'idempotentReplay',true,'downloadAvailable',false,'serverFulfillmentRequired',true
    );
  end if;

  -- PKG-029d (deep read 6.2): without a delivery policy no export can ever be delivered; say so instead of
  -- accepting a request that nothing would fulfil.
  if private.data_export_policy_binding() is null then
    raise exception 'DATA_EXPORT_POLICY_NOT_READY' using errcode='55000';
  end if;

  select * into open_request from public.data_export_requests d
  where d.account_id=u and d.status in ('REQUESTED','PROCESSING')
  order by d.requested_at desc limit 1;
  if open_request.id is not null then
    raise exception 'DATA_EXPORT_REQUEST_ALREADY_OPEN' using errcode='55000';
  end if;

  insert into public.data_export_requests(account_id,client_request_id)
  values(u,v_request_id)
  returning * into created;

  perform private.audit_marketplace(u,'DATA_EXPORT_REQUESTED','SYSTEM',created.id,null,
    jsonb_build_object('kind',created.request_kind,'source',created.request_source));

  return jsonb_build_object(
    'receiptId',created.id,'clientRequestId',created.client_request_id,
    'status',created.status,'requestedAt',created.requested_at,
    'idempotentReplay',false,'downloadAvailable',false,'serverFulfillmentRequired',true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_resolve_activity_application_v1(p_expected_user_id uuid, p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
 u uuid := private.support_auth_v5(p_expected_user_id);
 v_need uuid;
 v_response uuid;
 v_worker uuid;
 v_type text;
 unavailable jsonb := jsonb_build_object('schema','ACTIVITY_APPLICATION_TARGET_V1',
   'accountId',u,'kind','UNAVAILABLE','authoritative',true);
begin
 select n.id,r.id,r.worker_account_id,e.event_type
 into v_need,v_response,v_worker,v_type
 from public.user_activity_events e
 join public.marketplace_responses r on r.id=e.entity_id
 join public.needs n on n.id=r.need_id
 join public.marketplace_response_versions rv on rv.response_id=r.id and rv.version=e.entity_version
 join public.notification_deliveries d on d.event_id=e.id
   and d.recipient_user_id=u and d.recipient_role='REQUESTER'
   and d.channel='IN_APP' and d.dedupe_key=e.dedupe_key||':in_app'
 where e.id=p_event_id and e.recipient_user_id=u and e.recipient_role='REQUESTER'
   and e.event_type in ('RESPONSE_RECEIVED','RESPONSE_UPDATED')
   and e.entity_type='RESPONSE' and e.entity_version>0
   and e.entity_version=r.current_version
   and rv.need_revision=n.revision
   and ((e.event_type='RESPONSE_RECEIVED' and e.entity_version=1
      and e.dedupe_key='response-received:'||r.id::text||':1')
    or (e.event_type='RESPONSE_UPDATED' and e.entity_version>1
      and e.dedupe_key='response-updated:'||r.id::text||':'||e.entity_version::text))
   and e.payload->>'needId'=n.id::text
   and e.payload->>'responseId'=r.id::text
   and e.payload->>'responseVersion'=e.entity_version::text
   and n.requester_account_id=u and r.worker_account_id<>u
   and n.status in ('PUBLISHED','SELECTION')
   and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
   and r.submitted_against_need_revision=n.revision
   and d.state in ('CREATED','SENT','DELIVERED','READ') and d.suppression_reason is null
   and private.accounts_same_world(u,r.worker_account_id)
   and not private.safety_event_blocked(e)
   and exists (select 1 from private.need_candidate_states_v5(n.id,array[r.id]) c
     where c.response_id=r.id and c.candidate_state='SELECTABLE')
 limit 1;
 if not found then
   perform private.support_auth_v5(u);
   return unavailable;
 end if;
 begin
   perform private.closure_assert_open(u,v_worker);
 exception when sqlstate '42501' then
   perform private.support_auth_v5(u);
   return unavailable;
 end;
 perform private.support_auth_v5(u);
 return jsonb_build_object('schema','ACTIVITY_APPLICATION_TARGET_V1',
   'accountId',u,'kind','APPLICATION','eventId',p_event_id,'eventType',v_type,
   'needId',v_need,'responseId',v_response,'role','REQUESTER','authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_resolve_activity_event(p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  e public.user_activity_events%rowtype;
  a public.agreements%rowtype;
  r public.marketplace_responses%rowtype;
  n public.needs%rowtype;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select * into e from public.user_activity_events where id=p_event_id and recipient_user_id=v_uid
    and exists(select 1 from public.notification_deliveries d where d.event_id=public.user_activity_events.id
      and d.recipient_user_id=v_uid and d.channel='IN_APP' and d.state<>'SUPPRESSED');
  if not found then raise exception 'EVENT_NOT_FOUND' using errcode='P0002'; end if;
  if e.entity_type='AGREEMENT' then
    select * into a from public.agreements where id=e.entity_id
      and v_uid in (requester_account_id,worker_account_id);
    if found then return jsonb_build_object('kind','AGREEMENT','id',a.id,'role',e.recipient_role); end if;
  elsif e.entity_type='RESPONSE' then
    select * into r from public.marketplace_responses where id=e.entity_id;
    if found then
      select * into a from public.agreements where selected_response_id=r.id
        and v_uid in (requester_account_id,worker_account_id) order by created_at desc,id desc limit 1;
      if found then return jsonb_build_object('kind','AGREEMENT','id',a.id,'role',e.recipient_role); end if;
      if r.worker_account_id=v_uid then return jsonb_build_object('kind','APPLICATIONS','id',r.id,'role','WORKER'); end if;
      select id into n.id from public.needs where id=r.need_id and public.is_my_task(id);
      if found then return jsonb_build_object('kind','CANDIDATES','id',n.id,'role','REQUESTER'); end if;
    end if;
  elsif e.entity_type='CLARIFICATION' then
    -- Only the existing safe context ID; current Need RLS is checked again.
    if coalesce(e.payload->>'needId','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then return jsonb_build_object('kind','UNAVAILABLE'); end if;
    select id into n.id from public.needs where id=(e.payload->>'needId')::uuid;
    if found then return jsonb_build_object('kind',case when public.is_my_task(n.id) then 'OWN_NEED' else 'OPPORTUNITY' end,
      'id',n.id,'role',case when public.is_my_task(n.id) then 'REQUESTER' else 'WORKER' end); end if;
  elsif e.entity_type='NEED' then
    select id into n.id from public.needs where id=e.entity_id;
    if found then return jsonb_build_object('kind',case when public.is_my_task(n.id) then 'OWN_NEED' else 'OPPORTUNITY' end,
      'id',n.id,'role',case when public.is_my_task(n.id) then 'REQUESTER' else 'WORKER' end); end if;
  end if;
  return jsonb_build_object('kind','UNAVAILABLE');
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_resolve_activity_message_v1(p_expected_user_id uuid, p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=private.support_auth_v5(p_expected_user_id);
  ag public.agreements; target_message uuid; target_role text;
  unavailable jsonb:=jsonb_build_object('schema','ACTIVITY_MESSAGE_TARGET_V1',
    'accountId',u,'kind','UNAVAILABLE','authoritative',true);
begin
  -- The first lookup reveals nothing. It identifies the two closure locks before
  -- the final authoritative join; foreign/unknown IDs have the same envelope.
  select g.* into ag from public.user_activity_events e
    join public.agreements g on g.id=e.entity_id
    where e.id=p_event_id and e.recipient_user_id=u
      and e.event_type='MESSAGE_RECEIVED' and e.entity_type='AGREEMENT'
      and (u=g.requester_account_id or u=g.worker_account_id);
  if not found then
    perform private.support_auth_v5(u);return unavailable;
  end if;
  if (u is distinct from ag.requester_account_id and u is distinct from ag.worker_account_id)
    or ag.requester_account_id is null or ag.worker_account_id is null
    or ag.requester_account_id=ag.worker_account_id then
    perform private.support_auth_v5(u);return unavailable;
  end if;
  begin
    -- Same ordered shared account locks as canonical writers; a closing caller
    -- OR counterpart makes an event unavailable. No closure state is returned.
    perform private.closure_assert_open(ag.requester_account_id,ag.worker_account_id);
  exception when sqlstate '42501' then
    perform private.support_auth_v5(u);return unavailable;
  end;
  target_role:=case when u=ag.requester_account_id then 'REQUESTER' else 'WORKER' end;
  select m.id into target_message from public.user_activity_events e
    join public.agreements g on g.id=e.entity_id
    join public.agreement_messages m on m.id=case
      when jsonb_typeof(e.payload->'message_id')='string'
        and (e.payload->>'message_id')~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then (e.payload->>'message_id')::uuid else null end
    where e.id=p_event_id and e.recipient_user_id=u and e.recipient_role=target_role
      and e.event_type='MESSAGE_RECEIVED' and e.entity_type='AGREEMENT'
      and g.id=ag.id and g.requester_account_id=ag.requester_account_id
      and g.worker_account_id=ag.worker_account_id
      and m.agreement_id=g.id and m.agreement_version=e.entity_version
      and m.sender_account_id=case when target_role='REQUESTER' then g.worker_account_id else g.requester_account_id end
      and e.dedupe_key='agreement_message:'||m.id::text
      and exists(select 1 from public.notification_deliveries d
        where d.event_id=e.id and d.recipient_user_id=u and d.recipient_role=target_role
          and d.channel='IN_APP' and d.dedupe_key=e.dedupe_key||':in_app'
          -- Delivery expiry stops new delivery, not access to an exact historical
          -- target still shown by Inbox. Canonical ACK changes e.read_at only;
          -- cancellation expires CREATED deliveries whether read or unread.
          -- Queue/retry/failure/suppression never admit a historical target.
          and d.state in('CREATED','SENT','DELIVERED','READ','EXPIRED')
          and d.suppression_reason is null);
  perform private.support_auth_v5(u);
  if target_message is null then return unavailable;end if;
  -- No current-status/version equality: terminal/historical Agreement messages
  -- remain exact targets while their current authorization and delivery permit.
  return jsonb_build_object('schema','ACTIVITY_MESSAGE_TARGET_V1','accountId',u,
    'kind','AGREEMENT_MESSAGE','eventId',p_event_id,'agreementId',ag.id,
    'messageId',target_message,'role',target_role,'authoritative',true);
end
$function$;

INSERT INTO uskoci_lab.replay_progress(stage,source_sha256) VALUES (4,'d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d');

COMMIT;
