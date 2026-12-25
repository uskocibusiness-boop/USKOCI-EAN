-- Only the accepted profile carries the private decision into its next
-- editable draft. No pending suggestion or private flag enters work_view.
-- NULL marks legacy profiles. New publications record true or false.
alter table private.work_profiles add column bio_skipped boolean;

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
  skipped boolean;
begin
  select * into a from private.accounts where id=actor for update;
  select version,bio_skipped into previous_ver,skipped from private.work_profiles where user_id=actor for update;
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
    -- Earlier profiles have no decision column. Only the exact originating
    -- publication can prove that an omission was a deliberate refusal.
    if skipped is null then
      skipped:=exists(select from private.drafts origin where origin.owner_id=actor
        and origin.kind='WORKER' and origin.stage='PUBLISHED' and origin.result_id=actor
        and origin.base_profile_version=previous_ver-1 and origin.facts @> '{"bioSkipped":true}'
        and nullif(origin.facts->>'bio','') is not distinct from f->>'bio');
    end if;
    if skipped then f:=f||'{"bioSkipped":true}'::jsonb; end if;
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
    insert into private.work_profiles(user_id,active,bio,radius_km,excluded,areas_per_offer,bio_skipped)
      values(actor,true,nullif(f->>'bio',''),case when onsite then (f->>'radiusKm')::int end,excluded_ids,assigned,
        f @> '{"bioSkipped":true}'::jsonb)
    on conflict(user_id) do update set active=true,bio=excluded.bio,bio_skipped=excluded.bio_skipped,
      radius_km=excluded.radius_km,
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
