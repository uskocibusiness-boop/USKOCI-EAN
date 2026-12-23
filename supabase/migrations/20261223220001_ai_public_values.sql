-- Conversation copy is authored by Gemini and reviewed by the owner.
-- SQL enforces roles, typed fields, ownership, review state, version, place
-- resolution and explicit publication. Private turns and exact points are
-- never used to compose the public copy or reclassify its words.

create or replace function private.publish_job(actor uuid,body jsonb) returns uuid
language plpgsql set search_path = '' as $$
declare
  d private.drafts;
  m private.markets;
  j private.jobs;
  f jsonb;
  svc jsonb;
  sid uuid;
  item uuid;
  price_mode text;
  job_mode text;
  qty integer;
  minutes integer;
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
  begin
    from_at:=(f#>>'{schedule,startsAt}')::timestamptz;
    to_at:=(f#>>'{schedule,endsAt}')::timestamptz;
    minutes:=(f->>'durationMinutes')::int;
  exception when data_exception then
    perform private.fail('NOT_READY');
  end;
  if qty is null or qty not between 1 and 50 or coalesce(price_mode,'') not in ('MY_PRICE','OFFERS')
    or coalesce(time_kind,'') not in ('FLEXIBLE','FIXED_WINDOW') then perform private.fail('NOT_READY'); end if;
  if (time_kind='FIXED_WINDOW' and from_at is null)
    or not isfinite(from_at) or not isfinite(to_at) or to_at<=from_at
    or minutes<=0 or (price_mode='MY_PRICE' and f->>'priceBasis'='HOURLY' and minutes is null)
    or extract(epoch from to_at)-extract(epoch from from_at)<minutes::bigint*60 then
    perform private.fail('NOT_READY');
  end if;
  -- Same cutoff as private.job_cutoff. A quoted duration cannot create
  -- an end time or extend the period for applications.
  cutoff:=case when time_kind='FIXED_WINDOW' then from_at else coalesce(to_at,'infinity'::timestamptz) end;
  if cutoff<=now() then perform private.fail('TIME_EXPIRED'); end if;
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
  sid:=private.resolve_service(svc);
  insert into private.jobs(owner_id,draft_id,market,service_id,mode,handoff,title,description,people,free_slots,currency,
      price_mode,price_minor,basis,zone,time_kind,starts_at,ends_at,duration_minutes,closes_at,public_point,media_ids)
    values(actor,d.id,d.market,sid,job_mode,svc->'handoff',private.clean_line(f->>'title'),btrim(f->>'description'),
      qty,array(select generate_series(1,qty)),m.currency,price_mode,
      case when price_mode='MY_PRICE' then (f#>>'{price,minor}')::bigint end,basis,
      m.zone,time_kind,from_at,to_at,minutes,cutoff,anchor,d.public_photos)
    returning * into j;
  if job_mode='ON_SITE' then
    insert into private.job_points(job_id,position,place_id,exact_point,note)
      select j.id,n,p->>'placeId',private.geo((p->>'latitude')::float8,(p->>'longitude')::float8),p->>'note'
      from jsonb_array_elements(d.points) with ordinality q(p,n);
  end if;
  -- Publication cannot be used to retain a hidden copy of a private photo.
  -- Deleting the history later never removes a published photo.
  foreach item in array d.attachments loop
    if not item=any(d.public_photos) then perform private.retire_media(item); end if;
  end loop;
  update private.drafts set attachments=d.public_photos,stage='PUBLISHED',result_id=j.id,updated_at=now(),version=version+1 where id=d.id;
  insert into private.publication_matches(job_id,user_id,profile_version)
    select j.id,c.user_id,c.profile_version from private.match_recipients(j) c;
  perform private.signal(actor,'tasks',j.id);
  return j.id;
end $$;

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

create or replace function private.map_review_valid(f jsonb,points jsonb,review jsonb,currency text)
returns boolean language plpgsql stable strict set search_path='' as $$
declare
  qty int;
  duration int;
  start_at timestamptz;
  end_at timestamptz;
  plan jsonb:=f#>'{services,0}';
begin
  if jsonb_typeof(review)<>'object' then return false; end if;
  if review-array['title','description']<>'{}' or jsonb_typeof(review->'title') is distinct from 'string'
    or jsonb_typeof(review->'description') is distinct from 'string'
    or char_length(review->>'title')>160 or char_length(review->>'description')>4000
    or char_length(private.clean_line(review->>'title')) not between 2 and 160
    or char_length(private.clean_line(review->>'description')) not between 2 and 4000
    or (f?'scope' and f->>'description'=review->>'description') then return false; end if;
  -- A private preview is not publication. Its owner can still revise it.

  -- A proposed path does not have to be created to preview a task.
  -- Actual service resolution and catalogue writes belong to publication.
  if jsonb_array_length(f->'services') is distinct from 1 or plan->'modes' is distinct from '["ON_SITE"]'::jsonb
    or not exists(select from private.services s where s.id=coalesce(plan->>'id',plan->>'parentId')::uuid)
    or (plan->>'id' is null and not coalesce(jsonb_typeof(plan->'path')='array' and plan#>'{path,0}' is not null,false))
    or jsonb_typeof(f->'people') is distinct from 'number'
    or coalesce(f#>>'{schedule,kind}','') not in ('FLEXIBLE','FIXED_WINDOW')
    or coalesce(f->>'priceMode','') not in ('MY_PRICE','OFFERS') then return false; end if;
  qty:=(f->>'people')::int;
  duration:=(f->>'durationMinutes')::int;
  start_at:=(f#>>'{schedule,startsAt}')::timestamptz;
  end_at:=(f#>>'{schedule,endsAt}')::timestamptz;
  if qty not between 1 and 50 or duration<=0 or not isfinite(start_at) or not isfinite(end_at)
    or end_at<=start_at or end_at-start_at<duration*interval '1 minute'
    or (case when f#>>'{schedule,kind}'='FIXED_WINDOW' then start_at is null or start_at<=now()
            else end_at<=now() end) then return false; end if;
  if f->>'priceMode'='OFFERS' then return true; end if;
  return coalesce(f#>>'{price,currency}'=currency and jsonb_typeof(f#>'{price,minor}')='number'
    and f->>'priceBasis' in ('TOTAL','PER_PERSON','HOURLY')
    and (f->>'priceBasis'<>'HOURLY' or duration is not null)
    and (f#>>'{price,minor}')::bigint between case when f->>'priceBasis'='TOTAL' then qty else 1 end and 99999999999,false);
exception when data_exception then return false;
end $$;

create or replace function gateway.map_followup_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  d private.drafts;
  t private.turns;
  m private.markets;
  bill private.model_usage;
  draft_key uuid:=(args->>'draftId')::uuid;
  rid uuid:=(args->>'requestId')::uuid; -- the original drafts.points receipt
  expected int:=(args->>'version')::int;
  anchor text;
  topic text;
  eligible boolean;
  claim uuid;
  event_state text;
  tokens bigint;
  metered jsonb;
  known jsonb;
  label text;
  reply text;
  review jsonb:=args->'review';
begin
  if actor is null or session_key is null or rid is null or draft_key is null or
    auth.jwt()->>'role' is distinct from 'service_role' or not exists (
      select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>now())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now())
    ) then perform private.fail('SESSION_EXPIRED'); end if;
  if expected is null or expected<1 or step is null or step not in ('map.begin','map.reserve','map.finish','map.fail')
    then perform private.fail('INVALID_INPUT'); end if;
  perform private.check_account(actor);

  -- The same order as an ordinary interview. No lock spans the network.
  -- A delayed completion can settle its own bill, never overwrite newer work.
  select * into d from private.drafts where id=draft_key and owner_id=actor and kind='NEED'
    and market='RS' and stage<>'DELETED' for update;
  if not found or not exists (
    select from private.receipts r where r.user_id=actor and r.request_id=rid and r.operation='drafts.points'
      and r.result->>'id'=draft_key::text and r.result->'version'=to_jsonb(expected)
  ) then return '{"state":"SKIP"}'::jsonb; end if;

  -- One revision from the model, then exactly one complete point save.
  -- A new pin edit, photo update or unrelated turn cannot authorize a reply.
  anchor:=case when step='map.begin'
    then coalesce(d.facts#>>'{mapNext,turnId}',d.facts#>>'{afterMap,turnId}')
    else args->>'turnId' end;
  select * into t from private.turns where owner_id=actor and draft_id=draft_key
    and request_id::text=anchor and version=expected-2 and state='DONE' and provider_reply
    and method='GEMINI' for update;
  if not found then return '{"state":"SKIP"}'::jsonb; end if;
  if t.map_followup is not null and t.map_followup->>'requestId' is distinct from rid::text
    then return '{"state":"SKIP"}'::jsonb; end if;
  event_state:=t.map_followup->>'state';
  if event_state in ('DONE','FAILED') then return jsonb_build_object('state',event_state); end if;
  topic:=d.facts#>>'{mapNext,topic}';
  eligible:=d.version=expected and d.stage='ASK' and d.facts->>'intent'='REQUEST'
    and d.facts->'mapNext'=jsonb_build_object('turnId',t.request_id,'topic',topic)
    and topic in ('details','time','payment','duration','people','service')
    and not (d.facts ?| array['afterMap','partialRoute','mapRequest','locationChange'])
    and t.after_map_reply is null and d.facts#>'{services,0,modes}'='["ON_SITE"]'::jsonb
    and jsonb_array_length(d.points) between 1 and 12
    and jsonb_array_length(d.points)=jsonb_array_length(d.facts->'locations')
    and not exists(select from jsonb_array_elements(d.points) p where p->'confirmed' is distinct from 'true'::jsonb)
    and not exists(select from private.turns n where n.draft_id=d.id and n.owner_id=actor
      and n.version>t.version and n.state in ('STARTED','SENT','DONE'));
  if step in ('map.finish','map.fail') then
    if event_state is distinct from 'PENDING' or t.map_followup->>'claim' is distinct from args->>'claim'
      then return '{"state":"SKIP"}'::jsonb; end if;
    claim:=(t.map_followup->>'claim')::uuid;
    select * into bill from private.model_usage where user_id=actor and request_id=claim for update;
    if not found or bill.metering is not null or bill.charged<>bill.reserved
      then perform private.fail('INVALID_DRAFT'); end if;
    metered:=private.interview_metering(args->'usage');
    tokens:=(metered->>'totalTokenCount')::bigint;
    reply:=args->>'reply';
    event_state:='FAILED';
    if metered is not null and tokens<=bill.reserved then
      update private.model_usage set charged=tokens,metering=metered where user_id=actor and request_id=claim;
      if step='map.finish' and eligible and bill.started_at>clock_timestamp()-interval '90 seconds'
        and exists(select from private.model_limits where singleton and enabled and model=bill.model)
        and jsonb_typeof(args->'reply')='string' and char_length(reply) between 1 and 600
        and private.clean_line(reply)<>'' and reply<>t.answer
        and (review is null or (topic='details' and private.map_review_valid(d.facts,d.points,review,
          (select currency from private.markets where id=d.market and state<>'CLOSED')))) then
        event_state:='DONE';
        -- Keep the existing response format. The active follow-up is displayed
        -- from facts only. Once replaced it stays on the original Gemini turn.
        -- This is still the pin receipt's revision, including on lost replies.
        update private.drafts set
          facts=((case when review is null then facts else (facts-'scope')||review end)-'mapNext')
            ||jsonb_build_object('afterMap',jsonb_build_object('turnId',t.request_id,'topic',topic,'reply',reply)),
          stage=case when review is null then stage else 'READY' end,
          missing=case when review is null then missing else '[]'::jsonb end
          where id=draft_key;
      end if;
    end if;
    update private.turns set map_followup=t.map_followup||jsonb_build_object('state',event_state),
      after_map_reply=case when event_state='DONE' then reply end
      where owner_id=actor and request_id=t.request_id;
    return jsonb_build_object('state',event_state);
  end if;

  if eligible is not true then return '{"state":"SKIP"}'::jsonb; end if;
  if event_state='PENDING' then
    -- A lost acknowledgement is never another grant, even after timeout.
    if exists(select from private.model_usage where user_id=actor
        and request_id=(t.map_followup->>'claim')::uuid and started_at>clock_timestamp()-interval '90 seconds')
      then return '{"state":"PENDING"}'::jsonb; end if;
    update private.turns set map_followup=t.map_followup||jsonb_build_object('state','FAILED')
      where owner_id=actor and request_id=t.request_id;
    return '{"state":"FAILED"}'::jsonb;
  end if;
  if step='map.reserve' then
    if coalesce(args->>'model','')!~'^gemini-[a-z0-9.-]{2,55}$' or jsonb_typeof(args->'reserve') is distinct from 'number'
      or (args->>'reserve')!~'^[1-9][0-9]{0,9}$' then return '{"state":"DENIED"}'::jsonb; end if;
    tokens:=(args->>'reserve')::bigint;
    if not private.can_reserve_model(actor,'interview',args->>'model',tokens)
      then return '{"state":"DENIED"}'::jsonb; end if;
    claim:=gen_random_uuid();
    insert into private.model_usage(user_id,request_id,model,reserved,charged)
      values(actor,claim,args->>'model',tokens,tokens);
    update private.turns set map_followup=jsonb_build_object('requestId',rid,'claim',claim,'state','PENDING')
      where owner_id=actor and request_id=t.request_id;
    return jsonb_build_object('state','RESERVED','claim',claim);
  end if;

  -- No raw transcripts, place names, notes, coordinates, files, private
  -- labels or internal identifiers in the context sent to the model.
  select * into m from private.markets where id=d.market and state<>'CLOSED';
  if not found then return '{"state":"SKIP"}'::jsonb; end if;
  label:=d.facts#>>'{services,0,label}';
  known:=jsonb_strip_nulls(jsonb_build_object(
    'service',case when jsonb_typeof(d.facts#>'{services,0,label}')='string' and char_length(label)<=120 then label end,
    'title',case when jsonb_typeof(d.facts->'title')='string' and char_length(d.facts->>'title')<=160 then d.facts->>'title' end,
    'description',case when jsonb_typeof(d.facts->'description')='string' and char_length(d.facts->>'description')<=4000 then d.facts->>'description' end,
    'people',case when jsonb_typeof(d.facts->'people')='number' then d.facts->'people' end,
    'durationMinutes',case when jsonb_typeof(d.facts->'durationMinutes')='number' then d.facts->'durationMinutes' end,
    'schedule',case when d.facts#>>'{schedule,kind}' in ('FLEXIBLE','FIXED_WINDOW') then jsonb_build_object(
      'kind',d.facts#>>'{schedule,kind}',
      'startsAt',case when d.facts#>>'{schedule,startsAt}' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.+-]+Z?$'
        then d.facts#>>'{schedule,startsAt}' end,
      'endsAt',case when d.facts#>>'{schedule,endsAt}' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.+-]+Z?$'
        then d.facts#>>'{schedule,endsAt}' end) end,
    'priceMode',case when d.facts->>'priceMode' in ('MY_PRICE','OFFERS') then d.facts->>'priceMode' end,
    'priceBasis',case when d.facts->>'priceBasis' in ('TOTAL','PER_PERSON','HOURLY') then d.facts->>'priceBasis' end,
    'price',case when jsonb_typeof(d.facts#>'{price,minor}')='number' and d.facts#>>'{price,currency}'=m.currency
      then jsonb_build_object('minor',d.facts#>'{price,minor}','currency',m.currency) end));
  return jsonb_build_object('state','ACQUIRED','turnId',t.request_id,'topic',topic,'market',m.id,
    'language',(select language from private.accounts where id=actor),
    'timeZone',m.zone,'currency',m.currency,'now',now(),'known',known);
end $$;

create or replace function gateway.confirmed_map_context(actor uuid,session_key uuid,args jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  result jsonb:=gateway.map_followup_step(actor,session_key,'map.begin',args);
  d private.drafts;
  plan jsonb;
  route jsonb;
  areas jsonb;
  history jsonb;
  snapshot jsonb;
  scope text;
  known jsonb;
begin
  -- Receipt, active turn, session, actor, expected revision, complete route
  -- and pending grants are checked under this same lock by map_followup_step.
  if result->>'state' is distinct from 'ACQUIRED' then return result; end if;
  select * into strict d from private.drafts
    where id=(args->>'draftId')::uuid and owner_id=actor and version=(args->>'version')::int
      and kind='NEED' and market='RS' and stage='ASK';

  -- Same ordered public registry names as interview_with_localities. A
  -- district may only come from the verified/public part of a saved point.
  select jsonb_agg(private.confirmed_interview_name(x.pin,p.name) order by x.n),jsonb_agg(case
      when x.pin ?| array['resolutionId','manualTerritoryId']
        and char_length(x.pin->>'area') between 1 and 100
        and private.service_key(x.pin->>'area') is distinct from private.service_key(x.pin->>'privateLabel')
        then x.pin->>'area' end order by x.n)
    into route,areas
    from jsonb_array_elements(d.points) with ordinality x(pin,n)
    join private.places p on p.id=x.pin->>'placeId' and p.market=d.market and x.pin->'confirmed'='true';
  if jsonb_array_length(route) is distinct from jsonb_array_length(d.points) then return '{"state":"SKIP"}'; end if;

  -- No location opt-in on this action. Use the same history contract as
  -- interview.begin(false), including the whole-pair suffix and after-map
  -- answers. Edge still scrubs ordinary messages before model transport.
  select coalesce(jsonb_agg(jsonb_build_array(
    jsonb_build_object('role','user','text',case when q.map_lookup then '' else q.question end),
    case when q.map_lookup then '{"role":"assistant","text":"","privateMap":true}'::jsonb
      else jsonb_build_object('role','assistant','text',concat_ws(E'\n',q.answer,q.after_map_reply)) end
    ) order by q.started_at,q.version),'[]') into history
    from (select t.started_at,t.version,t.question,t.answer,t.after_map_reply,t.map_lookup,
      sum(case when t.map_lookup then 0 else octet_length(t.question)+octet_length(t.answer)
        +coalesce(octet_length(t.after_map_reply),0) end)
        over(order by t.started_at desc,t.version desc rows unbounded preceding) as history_bytes
      from private.turns t where t.owner_id=actor and t.draft_id=d.id and t.state='DONE'
        and t.provider_reply and t.version<=d.version-2) q
    where q.history_bytes<=42000;

  known:=result->'known';
  scope:=d.facts->>'scope';
  if jsonb_typeof(d.facts->'scope')='string' and char_length(scope) between 2 and 4000
    then known:=known||jsonb_build_object('scope',scope); end if;

  -- Only the selected service, never a whole arbitrary facts object. The
  -- server converts its catalogue ID(s) to model references. A new service
  -- keeps its proposed parent and path, not any private provider metadata.
  plan:=d.facts#>'{services,0}';
  plan:=jsonb_build_object('id',plan->'id','label',known->'service','modes',plan->'modes')
    || case when plan->>'id' is null and jsonb_typeof(plan->'path')='array' then
      jsonb_strip_nulls(jsonb_build_object('parentId',plan->'parentId','proposedAt',plan->'proposedAt',
        'path',(select jsonb_agg(jsonb_build_object('kind',p->'kind','label',p->'label') order by n)
          from jsonb_array_elements(plan->'path') with ordinality x(p,n)
          having bool_and(coalesce(p->>'kind' in ('GROUP','SERVICE') and jsonb_typeof(p->'label')='string'
            and char_length(p->>'label') between 1 and 120,false)))))
      else '{}'::jsonb end;

  select case when c.version=(args->>'catalogVersion')::bigint then null else c.snapshot end
    into snapshot from private.catalog_state c where c.singleton;
  return result||jsonb_build_object('role','NEED','text','','known',known,'history',history,
    'catalog',snapshot,'businessEnabled',(select business_enabled from private.markets where id=d.market),
    'facts',(known-'service')||jsonb_build_object('intent','REQUEST','services',jsonb_build_array(plan),'locations',route),
    'confirmedPlaces',jsonb_array_length(route),'confirmedLocalities',route,'canRepeatMapQuestion',false)
    || case when areas @? '$[*] ? (@ != null)' then jsonb_build_object('confirmedAreas',areas) else '{}'::jsonb end;
end $$;
