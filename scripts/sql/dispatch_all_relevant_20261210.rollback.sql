-- Rollback of dispatch_all_relevant_20261210.sql
begin;
CREATE OR REPLACE FUNCTION private.requeue_open_needs_for_worker_v5(p_account_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_need uuid; v_count integer := 0;
begin
  if p_account_id is null or not exists (
    select 1 from public.app_profiles p
     where p.account_id = p_account_id and p.kind = 'WORKER' and p.profile_status = 'ACTIVE') then
    return 0;
  end if;
  -- Same open set as the marketplace reader, the worker's own world only, never the worker's own tasks.
  -- Queueing is idempotent (enqueue_dispatch keeps the earlier run time), and the tick decides eligibility.
  for v_need in
    select n.id from public.needs n
     where n.status in ('PUBLISHED','SELECTION')
       and n.published_at is not null
       and n.remaining_search_closed_at is null
       and n.requester_account_id <> p_account_id
       and public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,statement_timestamp())
       and private.accounts_same_world(n.requester_account_id, p_account_id)
     order by n.published_at desc, n.id desc
     limit 200
  loop
    perform private.enqueue_dispatch(v_need, statement_timestamp());
    v_count := v_count + 1;
  end loop;
  return v_count;
end
$function$;
CREATE OR REPLACE FUNCTION private.requeue_changed_worker_profiles_v1(p_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
-- MATCH-V1 (owner 2026-10-07): a direct profile write (the manual profile editor UPDATEs public.app_profiles) brings
-- the open tasks back to the queue as the RPC saves do (private.requeue_open_needs_for_worker_v5): the same open set,
-- the worker's own world, never the worker's own tasks, at most 200 per worker. Exactly once per change: an ACTIVE
-- worker profile whose updated_at lies in (watermark, cutoff] is handled; the cutoff trails this tick by 30 seconds so
-- a write still committing is never skipped. A task that was already reconsidered after the change is left as it is. In the
-- LADDER mode a task that sits inside a running wave window (whose next wave sees the worker anyway) is left as it is too, so no
-- wave is pulled forward; in mode ALL (the default, see dispatch_next_wave) there is no wave window to wait for, so a changed
-- profile re-queues the task even right after its wave and the worker is reached at the next tick.
-- The watermark is one row of private.marketplace_config (data, not schema): no trigger and no new table.
-- Bounded: at most 100 profiles per tick, in (updated_at, account_id) order, with a keyset cursor (so profiles that share one
-- updated_at, e.g. one bulk UPDATE, are neither skipped nor repeated); the rest follows on the next ticks. The 30 second
-- cutoff assumes a profile write commits within 30 seconds of its updated_at (that is the transaction start time).
-- Cost when nothing changed: one config row and one pass over app_profiles.
declare
  cfg jsonb; after_at timestamptz; after_acc uuid; cutoff timestamptz; w record; v_need uuid; all_mode boolean:=false;
  profiles integer:=0; queued integer:=0; last_at timestamptz; last_acc uuid;
begin
  if p_at is null or not isfinite(p_at) then return jsonb_build_object('status','SKIPPED','reason','INVALID_TIME'); end if;
  select value into cfg from private.marketplace_config where key='match_v1_profile_requeue' for update skip locked;
  if not found then return jsonb_build_object('status','SKIPPED','reason','NOT_CONFIGURED_OR_BUSY'); end if;
  select (value->>'mode')='ALL' into all_mode from private.marketplace_config where key='match_v1_dispatch';
  all_mode:=coalesce(all_mode,false);
  after_at:=(cfg->>'after')::timestamptz;
  after_acc:=coalesce((cfg->>'afterAccount')::uuid,'00000000-0000-0000-0000-000000000000'::uuid);
  cutoff:=least(p_at,statement_timestamp())-interval '30 seconds';
  if after_at is null or not isfinite(after_at) then
    return jsonb_build_object('status','SKIPPED','reason','WATERMARK_INVALID');
  end if;
  if cutoff<after_at then return jsonb_build_object('status','IDLE','profiles',0,'queued',0); end if;
  for w in
    select p.account_id, p.updated_at as changed_at from public.app_profiles p
     where p.kind='WORKER' and p.profile_status='ACTIVE'
       and (p.updated_at,p.account_id)>(after_at,after_acc) and p.updated_at<=cutoff
     order by p.updated_at, p.account_id
     limit 100
  loop
    profiles:=profiles+1; last_at:=w.changed_at; last_acc:=w.account_id;
    -- The world check (three nested function calls, about 0.15 ms) runs only for the tasks that survive every cheap condition:
    -- the OFFSET 0 fence keeps it out of the scan, so a profile whose open tasks are all queued already costs one pass over the tasks.
    for v_need in
      select c.id from (
        select n.id, n.published_at, n.requester_account_id
          from public.needs n
          left join private.dispatch_schedule s on s.need_id=n.id
         where n.status in ('PUBLISHED','SELECTION')
           and n.published_at is not null
           and n.remaining_search_closed_at is null
           and n.requester_account_id<>w.account_id
           and public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,statement_timestamp())
           and (s.need_id is null or (coalesce(s.updated_at,'-infinity'::timestamptz)<w.changed_at
                and (all_mode or not (coalesce(s.last_status,'')='SENT' and coalesce(s.next_run_at,'-infinity'::timestamptz)>p_at))))
         order by n.published_at desc, n.id desc
         offset 0
      ) c
       where private.accounts_same_world(c.requester_account_id,w.account_id)
       order by c.published_at desc, c.id desc
       limit 200
    loop
      perform private.enqueue_dispatch(v_need,statement_timestamp());
      queued:=queued+1;
    end loop;
  end loop;
  -- A full batch moves the cursor to its last profile (the rest follows on the next tick); a short batch was everything up to the cutoff.
  update private.marketplace_config
     set value=case when profiles>=100
       then jsonb_set(jsonb_set(value,'{after}',to_jsonb(last_at)),'{afterAccount}',to_jsonb(last_acc))
       else jsonb_set(jsonb_set(value,'{after}',to_jsonb(cutoff)),'{afterAccount}',to_jsonb('00000000-0000-0000-0000-000000000000'::uuid)) end,
         updated_at=statement_timestamp()
   where key='match_v1_profile_requeue';
  return jsonb_build_object('status','DONE','profiles',profiles,'queued',queued,'more',profiles>=100);
end;
$function$;
CREATE OR REPLACE FUNCTION private.candidate_budget(p_urgent boolean, p_remaining integer, p_cfg jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  b jsonb := p_cfg->'candidateBudget';
  fixed integer := (p_cfg->>'candidateLimit')::integer;
  base integer; hard_max integer; max_routing integer;
  avg_cov numeric; resp_rate numeric; safety numeric;
  needed integer; expected numeric; raw integer;
begin
  if b is null or jsonb_typeof(b) <> 'object' then
    return jsonb_build_object('limit', fixed, 'source', 'FIXED', 'maxRoutingCallsPerWave', 0);
  end if;

  base := (b->>'baseLimit')::integer;
  hard_max := (b->>'hardMaxLimit')::integer;
  max_routing := coalesce((b->>'maxRoutingCallsPerWave')::integer, 0);
  avg_cov := (b->>'avgCoveragePerResponse')::numeric;
  resp_rate := (b->>'responseRate')::numeric;
  safety := (b->>'safetyFactor')::numeric;

  -- Nevazeca konfiguracija nikad ne sme da otvori budzet. Pad na fiksni donorov limit.
  if base is null or base < 1
     or hard_max is null or hard_max < base or hard_max > 10000
     or avg_cov is null or avg_cov <= 0
     or resp_rate is null or resp_rate <= 0 or resp_rate > 1
     or safety is null or safety <= 0 then
    if coalesce((p_cfg->>'fallbackToFixedWaves')::boolean, false) then
      return jsonb_build_object('limit', fixed, 'source', 'FIXED', 'maxRoutingCallsPerWave', 0);
    end if;
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end if;

  if p_remaining is null or p_remaining <= 0 then
    return jsonb_build_object('limit', base, 'source', 'ADAPTIVE_FLOOR', 'maxRoutingCallsPerWave', max_routing);
  end if;

  needed := ceil(p_remaining::numeric / avg_cov)::integer;
  expected := needed::numeric / resp_rate;
  raw := ceil(expected * safety)::integer;

  if raw <= base then
    return jsonb_build_object('limit', base, 'source', 'ADAPTIVE_FLOOR', 'maxRoutingCallsPerWave', max_routing);
  elsif raw >= hard_max then
    return jsonb_build_object('limit', hard_max, 'source', 'ADAPTIVE_CAPPED', 'maxRoutingCallsPerWave', max_routing);
  end if;
  return jsonb_build_object('limit', raw, 'source', 'ADAPTIVE_COMPUTED', 'maxRoutingCallsPerWave', max_routing);
end;
$function$;
CREATE OR REPLACE FUNCTION private.dispatch_config_v1b(sw jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  k text; knob record; v jsonb; num numeric; flag boolean := false; cap integer; budget integer;
begin
  -- MATCH-V1B (owner 2026-10-07): checks the knobs of the row private.marketplace_config 'match_v1_dispatch' that this package
  -- adds (mode ALL only). A bad value, a missing cap or budget or a misspelt knob of the two new families is the named configuration
  -- error DISPATCH_CONFIG_INVALID, never a setting that silently stays as it was. Returns the checked switch, the cap that is in force
  -- (workerDailyCap 1000 is "off" and comes back as null: no query is made for it) and the notify budget of one transaction. A wave
  -- larger than that budget could never be sent, so it is an error too.
  for k in select jsonb_object_keys(sw) loop
    if (k like 'remote%' and k not in ('remoteWaves','remoteWaveSize','remoteNextWaveSize','remoteWaveMinutes','remoteStopAfterResponses','remoteCeiling'))
       or (k like 'worker%' and k not in ('workerDailyCap','workerNotifyPerTransaction')) then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end if;
  end loop;

  v := sw->'workerDailyCap';
  if v is null or jsonb_typeof(v) <> 'number' then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end if;
  num := (v #>> '{}')::numeric;
  if num <> trunc(num) or num < 1 or num > 1000 then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end if;
  cap := num::integer;

  v := sw->'workerNotifyPerTransaction';
  if v is null or jsonb_typeof(v) <> 'number' then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end if;
  num := (v #>> '{}')::numeric;
  if num <> trunc(num) or num < 50 or num > 1500 then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end if;
  budget := num::integer;

  v := sw->'remoteWaves';
  if v is not null then
    if jsonb_typeof(v) <> 'boolean' then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end if;
    flag := (v #>> '{}')::boolean;
  end if;
  if flag then
    for knob in
      select * from (values ('remoteWaveSize', 1, 1500), ('remoteNextWaveSize', 1, 1500), ('remoteWaveMinutes', 1, 1440),
                            ('remoteStopAfterResponses', 1, 1000), ('remoteCeiling', 1, 10000))
        as t(knob_key, lo, hi)
    loop
      v := sw->knob.knob_key;
      if v is null or jsonb_typeof(v) <> 'number' then
        raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
      end if;
      num := (v #>> '{}')::numeric;
      if num <> trunc(num) or num < knob.lo or num > knob.hi then
        raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
      end if;
    end loop;
    if (sw->>'remoteWaveSize')::integer > budget or (sw->>'remoteNextWaveSize')::integer > budget then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end if;
  end if;
  return jsonb_build_object('remoteWaves', flag, 'workerDailyCap', case when cap >= 1000 then null else cap end, 'notifyBudget', budget);
end;
$function$;
CREATE OR REPLACE FUNCTION private.worker_notify_room_v1b(uid uuid, p_cap integer)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- MATCH-V1B (owner 2026-10-07): may this worker still get a PROACTIVE new-task notification today?
  -- It counts every OPPORTUNITY_AVAILABLE event created in the last 24 hours,
  -- regardless of legacy urgency metadata. A null cap means "no cap".
  -- Index-friendly: one range on an existing recipient index (activity_recipient_idx: recipient_user_id, recipient_role, created_at; the
  -- inbox index activity_inbox_page_idx serves the same range), and the count stops at the cap, so at most p_cap matching rows are read
  -- however long the worker's history is.
  select p_cap is null or (
    select count(*) from (
      select 1
        from public.user_activity_events e
       where e.recipient_user_id = uid
         and e.recipient_role = 'WORKER'
         and e.created_at > statement_timestamp() - interval '24 hours'
         and e.event_type = 'OPPORTUNITY_AVAILABLE'
       limit p_cap
    ) counted
  ) < p_cap;
$function$;
CREATE OR REPLACE FUNCTION private.candidate_profile_ids(nid uuid, p_limit integer)
 RETURNS TABLE(worker_profile_id uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; admitted integer := 0; c record; task_geog extensions.geography; cats uuid[];
begin
  select * into n from public.needs where id = nid;
  if not found or p_limit is null or p_limit < 1 then return; end if;
  -- Load 09.12: only a worker with a confirmed mode on the task's service path can match; the matcher stays the authority.
  cats := private.need_service_path_categories_v1(n.id);

  if n.execution_location_mode in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
     and n.approx_geog is not null
     and NOT private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') then
    task_geog := n.approx_geog;

    for c in
      select pref.worker_profile_id as pid
      from public.worker_match_preferences pref
      where pref.approximate_geog is not null
        and (cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m where m.worker_account_id = pref.worker_account_id and m.active and m.category_id = any(cats)))
        and extensions.ST_DWithin(pref.approximate_geog, task_geog, 300000.0)
      order by pref.approximate_geog OPERATOR(extensions.<->) task_geog, pref.worker_profile_id
    loop
      if private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
        worker_profile_id := c.pid; return next;
        admitted := admitted + 1;
        exit when admitted >= p_limit;
      end if;
    end loop;

    if admitted < p_limit then
      for c in
        select p.id as pid
        from public.app_profiles p
        left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
        where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
          and (cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m where m.worker_account_id = p.account_id and m.active and m.category_id = any(cats)))
          and (
            pref.worker_profile_id is null
            or pref.approximate_geog is null
            or (
              not extensions.ST_DWithin(pref.approximate_geog, task_geog, 300000.0)
              and jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0
            )
          )
        order by p.id
      loop
        if private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
          worker_profile_id := c.pid; return next;
          admitted := admitted + 1;
          exit when admitted >= p_limit;
        end if;
      end loop;
    end if;
    return;
  end if;

  for c in
    select p.id as pid from public.app_profiles p
    where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
      and (cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m where m.worker_account_id = p.account_id and m.active and m.category_id = any(cats)))
    order by case when p.id >= n.id then 0 else 1 end, p.id
  loop
    if private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
      worker_profile_id := c.pid; return next;
      admitted := admitted + 1;
      exit when admitted >= p_limit;
    end if;
  end loop;
end;
$function$;
CREATE OR REPLACE FUNCTION private.candidate_profile_ids_v1b(nid uuid, p_limit integer, p_cap integer)
 RETURNS TABLE(worker_profile_id uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; admitted integer := 0; c record; task_geog extensions.geography; cats uuid[];
begin
  -- MATCH-V1B (owner 2026-10-07): the candidates of private.candidate_profile_ids, minus the workers who already got p_cap
  -- proactive new-task notifications in the last 24 hours. Such a worker is skipped here and does NOT use up a place of p_limit
  -- (the ceiling), so the next worker takes it; he still sees the task on the map, the list and in "Za mene", and a later wave
  -- takes him when his count has room again. A null cap (an urgent task, or the ladder) is exactly the MATCH-V1 function.
  if p_cap is null then
    return query select * from private.candidate_profile_ids(nid, p_limit);
    return;
  end if;
  select * into n from public.needs where id = nid;
  if not found or p_limit is null or p_limit < 1 then return; end if;
  -- Load 09.12: only a worker with a confirmed mode on the task's service path can match; the matcher stays the authority.
  cats := private.need_service_path_categories_v1(n.id);

  if n.execution_location_mode in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
     and n.approx_geog is not null
     and NOT private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') then
    task_geog := n.approx_geog;

    for c in
      select pref.worker_profile_id as pid, pref.worker_account_id as uid
      from public.worker_match_preferences pref
      where pref.approximate_geog is not null
        and (cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m where m.worker_account_id = pref.worker_account_id and m.active and m.category_id = any(cats)))
        and extensions.ST_DWithin(pref.approximate_geog, task_geog, 300000.0)
      order by pref.approximate_geog OPERATOR(extensions.<->) task_geog, pref.worker_profile_id
    loop
      if private.worker_notify_room_v1b(c.uid, p_cap) and private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
        worker_profile_id := c.pid; return next;
        admitted := admitted + 1;
        exit when admitted >= p_limit;
      end if;
    end loop;

    if admitted < p_limit then
      for c in
        select p.id as pid, p.account_id as uid
        from public.app_profiles p
        left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
        where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
          and (cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m where m.worker_account_id = p.account_id and m.active and m.category_id = any(cats)))
          and (
        pref.worker_profile_id is null
        or pref.approximate_geog is null
        or (
          not extensions.ST_DWithin(pref.approximate_geog, task_geog, 300000.0)
          and jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0
        )
      )
        order by p.id
      loop
        if private.worker_notify_room_v1b(c.uid, p_cap) and private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
          worker_profile_id := c.pid; return next;
          admitted := admitted + 1;
          exit when admitted >= p_limit;
        end if;
      end loop;
    end if;
    return;
  end if;

  -- a task without a place: the rotation seeded by the id of the task, so that the same workers are not always first
  for c in
    select p.id as pid, p.account_id as uid from public.app_profiles p
    where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
      and (cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m where m.worker_account_id = p.account_id and m.active and m.category_id = any(cats)))
    order by case when p.id >= n.id then 0 else 1 end, p.id
  loop
    if private.worker_notify_room_v1b(c.uid, p_cap) and private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
      worker_profile_id := c.pid; return next;
      admitted := admitted + 1;
      exit when admitted >= p_limit;
    end if;
  end loop;
end;
$function$;
CREATE OR REPLACE FUNCTION private.remote_wave_candidates_v1b(nid uuid, p_limit integer, p_cap integer)
 RETURNS TABLE(pid uuid, uid uuid, detail jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; found_n integer := 0; lo uuid; first_chunk boolean; got integer; r record; d jsonb; cats uuid[];
  chunk constant integer := 500;
  zero constant uuid := '00000000-0000-0000-0000-000000000000';
begin
  -- MATCH-V1B (owner 2026-10-07): the next workers of the ROTATION of a task without a place, in the order of
  -- private.candidate_profile_ids (the profiles from the id of the task upwards, then the ones below it), but
  --   * a worker who was already notified for this revision of the task is skipped by an index probe, not by a full evaluation, so a
  --     wave costs the same whether 0 or 4,800 workers were notified before it (a worker is never notified twice for one revision);
  --   * a worker whose daily cap is reached is skipped without using up a place (p_cap null: no cap);
  --   * only workers who would really be notified are returned: the prefilter AND the detailed matcher agree (dispatchEligible),
  --     so a worker the detailed matcher refuses (a Dogovor in the window) can never hold up the workers behind him.
  -- The profiles are read in keyset chunks of 500 by profile id: an ordered index range, never a sort of all profiles.
  select * into n from public.needs where id = nid;
  if not found or p_limit is null or p_limit < 1 then return; end if;
  -- Dopuna 9 t.9: only a worker with an active confirmed mode on the task's service path can match (the matcher below stays
  -- the authority); the keyset order by profile id is unchanged, the chunks just skip who could only be refused.
  cats := private.need_service_path_categories_v1(n.id);
  for phase in 1..2 loop
    lo := case when phase = 1 then n.id else zero end;
    first_chunk := true;
    loop
      got := 0;
      for r in
        select p.id as profile_id, p.account_id as account_id
          from public.app_profiles p
         where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
           and p.id >= lo and (first_chunk or p.id > lo)
           and (phase = 1 or p.id < n.id)
           and (cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m
                where m.worker_account_id = p.account_id and m.active and m.category_id = any(cats)))
           and not exists (select 1 from public.opportunity_deliveries od
                            where od.worker_account_id = p.account_id and od.need_id = n.id and od.need_revision = n.revision)
         order by p.id
         limit chunk
      loop
        got := got + 1; lo := r.profile_id; first_chunk := false;
        if (p_cap is null or private.worker_notify_room_v1b(r.account_id, p_cap)) and private.dispatch_cheap_candidate_admitted(n.id, r.profile_id) then
          d := private.match_detail(n.id, r.profile_id);
          if coalesce((d->>'dispatchEligible')::boolean, false) then
            pid := r.profile_id; uid := r.account_id; detail := d;
            return next;
            found_n := found_n + 1;
            if found_n >= p_limit then return; end if;
          end if;
        end if;
      end loop;
      exit when got < chunk;
    end loop;
  end loop;
end;
$function$;
CREATE OR REPLACE FUNCTION private.dispatch_remote_wave_v1b(nid uuid, sw jsonb, cfgb jsonb, urg text, windowm integer, target integer, remaining integer, selected integer, active integer, active_coverage integer, delivered integer, tx_left integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs;
  wave_size integer := (sw->>'remoteWaveSize')::integer;
  next_size integer := (sw->>'remoteNextWaveSize')::integer;
  wave_minutes integer := (sw->>'remoteWaveMinutes')::integer;
  stop_after integer := (sw->>'remoteStopAfterResponses')::integer;
  rem_ceiling integer := (sw->>'remoteCeiling')::integer;
  sw_valid integer := (sw->>'validMinutes')::integer;
  daily_cap integer := (cfgb->>'workerDailyCap')::integer;
  pace_minutes integer; batch integer; roundno integer; roundid uuid := gen_random_uuid();
  lr_no integer; lr_at timestamptz; lr_empty boolean; streak integer := 0; permitted timestamptz;
  deadline timestamptz; valid_until timestamptz; inserted integer := 0; c record; d jsonb;
begin
  -- MATCH-V1B (owner 2026-10-07): one WAVE of a task without a place (remote, or without coordinates).
  -- Called by private.dispatch_next_wave in mode ALL when remoteWaves is on; the task is locked, open and has room, the knobs are checked.
  --   * the first wave notifies at most remoteWaveSize workers, every later wave at most remoteNextWaveSize: always the NEXT workers of the
  --     rotation seeded by the id of the task (the same order as private.candidate_profile_ids), never a worker twice for one revision of
  --     the task (a new revision starts the rotation again);
  --   * the next wave comes remoteWaveMinutes after the previous one, no matter who wakes the task up (a changed profile re-queues it
  --     at once): an early call answers "waiting" with the time it is due;
  --   * waves stop while the task has remoteStopAfterResponses active applications (they go on when applications are withdrawn), and
  --     for good when the task is closed or agreed (the checks of private.dispatch_next_wave before this call);
  --   * at most remoteCeiling workers are notified for one revision of one task: the brake;
  --   * a check that finds nobody new is paced like the tick paces every task that found nobody (5 minutes, growing to 6 hours);
  --   * one transaction (one tick) notifies at most workerNotifyPerTransaction workers in all (every notified recipient holds two locks of
  --     the shared lock table until the transaction ends): a wave that does not fit in what is left of that budget is not started, the
  --     answer is "waiting" and due at once, so the next tick sends it.
  select * into n from public.needs where id = nid;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;

  if delivered >= rem_ceiling then
    return jsonb_build_object('status','STOPPED','reason','DELIVERY_CEILING_REACHED','inserted',0,'mode','ALL','remote',true,
      'ceiling',rem_ceiling,'deliveredBefore',delivered,'activeResponses',active,'activeCoverage',active_coverage,
      'selectedSlots',selected,'remainingSlots',remaining);
  end if;

  if active >= stop_after and active_coverage >= remaining then
    return jsonb_build_object('status','STOPPED','reason','REMOTE_RESPONSE_TARGET_REACHED','inserted',0,'mode','ALL','remote',true,
      'stopAfterResponses',stop_after,'deliveredBefore',delivered,'activeResponses',active,'activeCoverage',active_coverage,
      'selectedSlots',selected,'remainingSlots',remaining);
  end if;

  pace_minutes := wave_minutes;

  select r.round_no, r.created_at, (r.status = 'STOPPED' and r.stop_reason = 'NO_ELIGIBLE_CANDIDATES')
    into lr_no, lr_at, lr_empty
    from public.dispatch_rounds r
   where r.need_id = nid and r.need_revision = n.revision
   order by r.round_no desc
   limit 1;
  roundno := coalesce(lr_no, 0) + 1;

  if lr_no is not null then
    if coalesce(lr_empty, false) then
      select count(*) into streak from public.dispatch_rounds r
       where r.need_id = nid and r.need_revision = n.revision
         and r.status = 'STOPPED' and r.stop_reason = 'NO_ELIGIBLE_CANDIDATES'
         and r.round_no > coalesce((select max(x.round_no) from public.dispatch_rounds x
                                     where x.need_id = nid and x.need_revision = n.revision
                                       and not (x.status = 'STOPPED' and x.stop_reason = 'NO_ELIGIBLE_CANDIDATES')), 0);
      permitted := lr_at + make_interval(mins => least(360, greatest(5, (2 ^ least(streak - 1, 9))::integer)));
    else
      permitted := lr_at + make_interval(mins => pace_minutes);
    end if;
    if statement_timestamp() < permitted then
      return jsonb_build_object('status','SENT','inserted',0,'waiting',true,'mode','ALL','remote',true,
        'deadlineAt',permitted,'deliveredBefore',delivered,'activeResponses',active,'activeCoverage',active_coverage,
        'selectedSlots',selected,'remainingSlots',remaining);
    end if;
  end if;

  batch := least(case when delivered = 0 then wave_size else next_size end, rem_ceiling - delivered);

  -- the lock table: this transaction has already notified its share, so the wave waits for the next tick (nothing is written)
  if tx_left < batch then
    return jsonb_build_object('status','SENT','inserted',0,'waiting',true,'deferred','TRANSACTION_NOTIFY_BUDGET','mode','ALL','remote',true,
      'deadlineAt',statement_timestamp(),'txNotifyBudget',(cfgb->>'notifyBudget')::integer,'txNotifyLeft',tx_left,'deliveredBefore',delivered,
      'activeResponses',active,'activeCoverage',active_coverage,'selectedSlots',selected,'remainingSlots',remaining);
  end if;

  deadline := statement_timestamp() + make_interval(mins => pace_minutes);
  valid_until := statement_timestamp() + make_interval(mins => sw_valid);

  insert into public.dispatch_rounds(id,need_id,need_revision,round_no,urgency,batch_size,
      target_responses,candidate_limit_used,budget_source,status,deadline_at)
    values (roundid,n.id,n.revision,roundno,'NORMAL',batch,target,batch,'FIXED','SENT',deadline);

  for c in
    select s.pid, s.uid, s.detail from private.remote_wave_candidates_v1b(n.id, batch, daily_cap) s
    -- Common match score, then stable profile identity; no availability-now priority.
    order by (s.detail->>'score')::numeric desc, s.pid
  loop
    d := c.detail;
    insert into public.opportunity_deliveries(worker_account_id,worker_profile_id,need_id,
        need_revision,dispatch_round_id,match_score,score_components,reason_codes,status,expires_at)
      values (c.uid,c.pid,n.id,n.revision,roundid,(d->>'score')::numeric,
        coalesce(d->'scoreComponents','{}'::jsonb) || jsonb_build_object(
          'distanceToStartKm', d->'distanceToStartKm',
          'effectiveRadiusKm', d->'effectiveRadiusKm',
          'distanceSource', d->'distanceSource',
          'taskLocationMode', d->'taskLocationMode','matchingExecutionScopes',d->'matchingExecutionScopes'),
        array(select jsonb_array_elements_text(d->'reasonCodes')), 'READY', valid_until)
      on conflict do nothing;

    if found then
      inserted := inserted + 1;
      perform private.emit_event(
        p_recipient => c.uid, p_role => 'WORKER',
        p_event_type => 'OPPORTUNITY_AVAILABLE',
        p_entity_type => 'NEED', p_entity_id => n.id, p_entity_version => n.revision,
        p_title => 'Nova prilika koja može da Vam odgovara',
        p_body => left(n.title,140),
        p_dedupe_key => 'opp:'||n.id::text||':'||n.revision::text||':'||c.uid::text,
        p_urgency => 'NORMAL',
        p_payload => jsonb_build_object('needRevision',n.revision,
                       'reasonCodes',d->'reasonCodes','remainingSlots',remaining),
        p_expires_at => valid_until);
    end if;
  end loop;

  -- what this transaction has notified so far (read by the next task of the same tick); a rolled-back task takes its share back with it
  perform set_config('v1b.notified', (coalesce(nullif(current_setting('v1b.notified', true), '')::integer, 0) + inserted)::text, true);

  -- nobody new: the same record as every other check that found nobody (it does not use up a wave), paced by the back-off below
  if inserted = 0 then
    update public.dispatch_rounds
       set status = 'STOPPED', stop_reason = 'NO_ELIGIBLE_CANDIDATES',
           deadline_at = statement_timestamp() + make_interval(mins => least(360, greatest(5, (2 ^ least(streak, 9))::integer)))
     where id = roundid;
  end if;

  return jsonb_build_object(
    'status', case when inserted > 0 then 'SENT' else 'STOPPED' end,
    'round', roundno, 'urgency', 'NORMAL',
    'inserted', inserted, 'batchSize', batch,
    'deadlineAt', deadline,
    'activeResponses', active, 'activeCoverage', active_coverage,
    'selectedSlots', selected, 'remainingSlots', remaining,
    'candidateLimit', batch, 'budgetSource', 'FIXED',
    'candidateRetrieval', 'REMOTE_ROTATION_WAVES',
    'authoritative', true,
    'mode', 'ALL', 'remote', true, 'waveSize', case when delivered = 0 then wave_size else next_size end, 'ceiling', rem_ceiling,
    'deliveredBefore', delivered, 'deliveredTotal', delivered + inserted,
    'exhausted', inserted < batch, 'validUntil', valid_until, 'workerDailyCap', daily_cap)
    || case when inserted = 0 then jsonb_build_object('reason', 'NO_ELIGIBLE_CANDIDATES') else '{}'::jsonb end;
end;
$function$;
CREATE OR REPLACE FUNCTION private.dispatch_next_wave(nid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs;
  cfg jsonb; sizes jsonb; budget jsonb;
  roundno integer; policy_wave_no integer;
  batch integer; target integer; windowm integer;
  candidate_limit integer; budget_source text;
  active integer; active_coverage integer; selected integer; remaining integer;
  roundid uuid := gen_random_uuid();
  inserted integer := 0;
  c record; d jsonb; deadline timestamptz;
  -- MATCH-V1 (owner 2026-10-07): the switch row private.marketplace_config 'match_v1_dispatch' (see below).
  sw jsonb; all_mode boolean := false; sw_ceiling integer; sw_valid integer; delivered integer := 0; valid_until timestamptz;
  -- MATCH-V1B (owner 2026-10-07): the checked knobs of the new layers, whether this task is sent in waves, the per-worker daily cap.
  cfgb jsonb; remote_on boolean := false; daily_cap integer;
  -- MATCH-V1B: the notify budget of one database transaction (the lock table), what the transaction has used, and whether a wave was cut by it.
  tx_budget integer; tx_used integer := 0; chunked boolean := false;
begin
  select * into n from public.needs where id = nid for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;

  if n.status not in ('PUBLISHED','SELECTION') then
    return jsonb_build_object('status','STOPPED','reason','NEED_NOT_OPEN','inserted',0);
  end if;

  if n.remaining_search_closed_at is not null then
    return jsonb_build_object('status','STOPPED','reason','REMAINING_SEARCH_CLOSED','inserted',0);
  end if;

  if not private.need_search_time_admitted_v1(n.id, clock_timestamp()) then
    return jsonb_build_object('status','STOPPED','reason','SEARCH_WINDOW_CLOSED','inserted',0);
  end if;

  -- A snapshot alone is not a typed binding. Stop before candidate scans,
  -- round creation and notification budget use until the exact current Need
  -- has a canonical admitted scope. Retain the existing V1 gate before cutover.
  if exists(select 1 from private.work_taxonomy_categories root_category
       where root_category.state='ESTABLISHED' and root_category.node_kind='ROOT') then
    if private.taxonomy_need_scope_admitted_v2(n.id,'ON_SITE') is not true
       and private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') is not true then
      return jsonb_build_object('status','STOPPED','reason','TAXONOMY_PENDING','inserted',0);
    end if;
  elsif exists(select 1 from private.taxonomy_match_scope_control_v1 ctl where ctl.singleton and ctl.enabled)
     and not exists(select 1 from private.work_taxonomy_need_snapshots snap
       where snap.need_id=n.id and snap.need_revision=n.revision and snap.category_id=n.category_id
         and snap.reviewed_by_requester and snap.classification_state='CONFIRMED') then
    return jsonb_build_object('status','STOPPED','reason','TAXONOMY_PENDING','inserted',0);
  end if;

  select coalesce(sum(covered_slots),0) into selected
    from public.need_selections where need_id = nid and status = 'SELECTED';
  remaining := greatest(0, n.required_slots - selected);
  if remaining = 0 then
    return jsonb_build_object('status','STOPPED','reason','SLOTS_FILLED','inserted',0,
      'selectedSlots',selected,'remainingSlots',0);
  end if;

  select count(*), coalesce(sum(covered_slots),0) into active, active_coverage
    from public.marketplace_responses
   where need_id = nid and submitted_against_need_revision = n.revision
     and status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED');

    -- retired branch removed
  

  select value into cfg from private.marketplace_config
   where key = 'dispatch_normal';
  if cfg is null then raise exception using errcode='55000', message='DISPATCH_CONFIG_MISSING'; end if;

  sizes := cfg->'waveSizes';
  target := (cfg->>'targetResponses')::integer;
  windowm := (cfg->>'windowMinutes')::integer;
  if jsonb_typeof(sizes) <> 'array' or jsonb_array_length(sizes) = 0
     or target is null or target < 1 or windowm is null or windowm < 1 then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end if;

  -- MATCH-V1 (owner 2026-10-07): HOW does this server dispatch? One switch row decides; turning the ladder on needs no code change.
  --   mode ALL (the default of this package): ONE wave to EVERY worker the shared rule admits, nearest first, in this tick. No group of
  --     5 / 5 / 10 / 20, no waiting window between groups, no stop after N responses (a stop would starve later workers of their
  --     notification). A worker who becomes eligible later (a new or a changed profile) is reached by the next wave of the same task
  --     (the profile re-queue); a worker already notified for this revision is never notified twice. Safety ceiling: at most 'ceiling'
  --     notified workers per task REVISION (default 500). Above it nobody more is notified for that revision: the task stays on the
  --     map and the list for everyone and applying stays open; the wave answers DELIVERY_CEILING_REACHED (the tick records it in
  --     dispatch_schedule.last_reason and keeps its normal back-off check); raising the ceiling continues with the workers not yet
  --     notified, nearest first. Deliveries and their notifications stay valid for 'validMinutes' (default 24 h): the push transport
  --     needs time to reach hundreds of workers and an expired notification would be a worker who never heard of the task.
  --   mode LADDER (or no row): today's waves (dispatch_normal: waveSizes, windowMinutes, targetResponses,
  --     candidate budget). Candidate order is by the common match score; the calendar remains the time-eligibility authority.
  select value into sw from private.marketplace_config where key = 'match_v1_dispatch';
  if sw is not null then
    if jsonb_typeof(sw) <> 'object' or coalesce(sw->>'mode','') not in ('ALL','LADDER') then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end if;
    all_mode := sw->>'mode' = 'ALL';
  end if;
  if all_mode then
    begin
      sw_ceiling := (sw->>'ceiling')::integer;
      sw_valid := (sw->>'validMinutes')::integer;
    exception when others then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end;
    if sw_ceiling is null or sw_ceiling < 1 or sw_ceiling > 10000 or sw_valid is null or sw_valid < 1 or sw_valid > 10080 then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end if;
    -- MATCH-V1B (owner 2026-10-07): three layers on top of mode ALL (the knobs are checked here; a bad one is the named error):
    --   1. a task WITHOUT a place (remote, or without coordinates) is sent in WAVES (private.dispatch_remote_wave_v1b) with its own
    --      ceiling, instead of one wave to everybody;
    --   2. a worker who already got workerDailyCap proactive new-task notifications in the last 24 hours is skipped for this task,
    --      without using up a place of any ceiling;
    --   3. a task WITH a place keeps the one wave and the ceiling of MATCH-V1, but one database transaction (one tick) notifies at most
    --      workerNotifyPerTransaction workers in all (every notified recipient holds two locks of the shared lock table until the end
    --      of the transaction, about 4,800 entries on the whole server): a larger wave is sent in chunks, one per tick.
    -- The ladder (mode LADDER) never reaches this block.
    cfgb := private.dispatch_config_v1b(sw);
    remote_on := (cfgb->>'remoteWaves')::boolean
                 and (private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE')
                  or not coalesce((n.execution_location_mode in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED'))
                                  and n.approx_geog is not null, false));
    daily_cap := (cfgb->>'workerDailyCap')::integer;
    tx_budget := (cfgb->>'notifyBudget')::integer;
    tx_used := coalesce(nullif(current_setting('v1b.notified', true), '')::integer, 0);
    select count(*) into delivered from public.opportunity_deliveries where need_id = nid and need_revision = n.revision;
    if delivered >= sw_ceiling and not remote_on then
      return jsonb_build_object('status','STOPPED','reason','DELIVERY_CEILING_REACHED','inserted',0,'mode','ALL','ceiling',sw_ceiling,
        'deliveredBefore',delivered,'activeResponses',active,'activeCoverage',active_coverage,
        'selectedSlots',selected,'remainingSlots',remaining);
    end if;
  end if;

  -- MATCH-V1B: a task without a place goes to the waves of the remote function (its own ceiling, pace and stop).
  if remote_on then
    return private.dispatch_remote_wave_v1b(nid, sw, cfgb, 'NORMAL', windowm, target, remaining, selected, active, active_coverage, delivered, tx_budget - tx_used);
  end if;

  if not all_mode and active >= target and active_coverage >= remaining then
    return jsonb_build_object('status','STOPPED','reason','RESPONSE_TARGET_AND_COVERAGE_REACHED',
      'inserted',0,'activeResponses',active,'activeCoverage',active_coverage,
      'selectedSlots',selected,'remainingSlots',remaining);
  end if;

  if all_mode then
    -- MATCH-V1: every admitted worker, up to what is left of the ceiling of this task revision ('FIXED' is the allowed budget source).
    candidate_limit := sw_ceiling - delivered;
    budget_source := 'FIXED';
    -- MATCH-V1B: the notify budget of this transaction (the lock table). Nothing left: the wave waits for the next tick, due at once.
    -- More workers than what is left: this wave is a chunk of at most that many; a chunk that comes back full is followed by the next one at the next tick.
    if tx_budget - tx_used < 1 then
      return jsonb_build_object('status','SENT','inserted',0,'waiting',true,'deferred','TRANSACTION_NOTIFY_BUDGET','mode','ALL','ceiling',sw_ceiling,
        'deliveredBefore',delivered,'deadlineAt',statement_timestamp(),'txNotifyBudget',tx_budget,'activeResponses',active,'activeCoverage',active_coverage,
        'selectedSlots',selected,'remainingSlots',remaining);
    end if;
    if candidate_limit > tx_budget - tx_used then
      candidate_limit := tx_budget - tx_used;
      chunked := true;
    end if;
  else
    budget := private.candidate_budget(false, greatest(0, remaining - active_coverage), cfg);
    candidate_limit := (budget->>'limit')::integer;
    budget_source := budget->>'source';
    if candidate_limit is null or candidate_limit < 1 or candidate_limit > 10000 then
      raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
    end if;
  end if;

  select coalesce(max(round_no),0)+1 into roundno
    from public.dispatch_rounds where need_id = nid and need_revision = n.revision;
  select count(*)+1 into policy_wave_no
    from public.dispatch_rounds
   where need_id = nid and need_revision = n.revision and urgency = 'NORMAL'
     -- PKG-027a: a check that found nobody reached nobody, so it does not use up a wave.
     and not (status = 'STOPPED' and stop_reason = 'NO_ELIGIBLE_CANDIDATES');

  if not all_mode and policy_wave_no > jsonb_array_length(sizes) then
    return jsonb_build_object('status','STOPPED','reason','WAVES_EXHAUSTED','inserted',0,
      'activeResponses',active,'activeCoverage',active_coverage,
      'selectedSlots',selected,'remainingSlots',remaining,'candidateLimit',candidate_limit);
  end if;

  batch := case when all_mode then candidate_limit else (sizes->>(policy_wave_no-1))::integer end;


  deadline := statement_timestamp() + make_interval(mins => windowm);
  -- MATCH-V1: 'deadline' is when this wave's window ends (the tick checks the task again then). In mode ALL the deliveries and their
  -- notifications outlive it: they stay valid for 'validMinutes' for every task.
  valid_until := deadline;
  if all_mode then
    valid_until := statement_timestamp() + make_interval(mins => sw_valid);
  end if;

  insert into public.dispatch_rounds(id,need_id,need_revision,round_no,urgency,batch_size,
      target_responses,candidate_limit_used,budget_source,status,deadline_at)
    values (roundid,n.id,n.revision,roundno,'NORMAL',batch,target,candidate_limit,budget_source,'SENT',deadline);

  for c in
    with candidate_base as materialized (
      select p.id as pid, p.account_id as uid, pc.candidate_rank
      from private.candidate_profile_ids_v1b(n.id, candidate_limit, daily_cap)
           with ordinality as pc(worker_profile_id, candidate_rank)
      join public.app_profiles p on p.id = pc.worker_profile_id
      order by pc.candidate_rank
    ), scored as materialized (
      select b.pid, b.uid, private.match_detail(n.id, b.pid) as detail from candidate_base b
    )
    select s.pid, s.uid, s.detail from scored s
    where coalesce((s.detail->>'dispatchEligible')::boolean, false)
    -- Common match score, then stable profile identity; no availability-now priority.
    order by (s.detail->>'score')::numeric desc, s.pid
  loop
    exit when inserted >= batch;
    d := c.detail;
    insert into public.opportunity_deliveries(worker_account_id,worker_profile_id,need_id,
        need_revision,dispatch_round_id,match_score,score_components,reason_codes,status,expires_at)
      values (c.uid,c.pid,n.id,n.revision,roundid,(d->>'score')::numeric,
        coalesce(d->'scoreComponents','{}'::jsonb) || jsonb_build_object(
          'distanceToStartKm', d->'distanceToStartKm',
          'effectiveRadiusKm', d->'effectiveRadiusKm',
          'distanceSource', d->'distanceSource',
          'taskLocationMode', d->'taskLocationMode','matchingExecutionScopes',d->'matchingExecutionScopes'),
        array(select jsonb_array_elements_text(d->'reasonCodes')), 'READY', valid_until)
      on conflict do nothing;

    if found then
      inserted := inserted + 1;
      perform private.emit_event(
        p_recipient => c.uid, p_role => 'WORKER',
        p_event_type => 'OPPORTUNITY_AVAILABLE',
        p_entity_type => 'NEED', p_entity_id => n.id, p_entity_version => n.revision,
        p_title => 'Nova prilika koja može da Vam odgovara',
        p_body => left(n.title,140),
        p_dedupe_key => 'opp:'||n.id::text||':'||n.revision::text||':'||c.uid::text,
        p_urgency => 'NORMAL',
        p_payload => jsonb_build_object('needRevision',n.revision,
                       'reasonCodes',d->'reasonCodes','remainingSlots',remaining),
        p_expires_at => valid_until);
    end if;
  end loop;

  if inserted = 0 then
    update public.dispatch_rounds
       set status = 'STOPPED', stop_reason = 'NO_ELIGIBLE_CANDIDATES'
     where id = roundid;
  end if;

  -- MATCH-V1B: what this transaction has notified so far (read by the next task of the same tick; a rolled-back task takes its share back with it).
  if all_mode then
    perform set_config('v1b.notified', (tx_used + inserted)::text, true);
    if chunked and inserted >= batch then deadline := statement_timestamp(); end if;
  end if;

  return jsonb_build_object(
    'status', case when inserted > 0 then 'SENT' else 'STOPPED' end,
    'round', roundno, 'policyWaveNo', policy_wave_no, 'urgency', 'NORMAL',
    'inserted', inserted, 'batchSize', batch,
    'deadlineAt', deadline,
    'activeResponses', active, 'activeCoverage', active_coverage,
    'selectedSlots', selected, 'remainingSlots', remaining,
    'candidateLimit', candidate_limit, 'budgetSource', budget_source,
    'routingCallsUsed', 0, 'routingProvider', null,
    'candidateRetrieval', 'CLEAN_STREAMING_BOUNDED_GEO_KNN',
    'authoritative', true)
    || case when all_mode then jsonb_build_object('mode','ALL','ceiling',sw_ceiling,'deliveredBefore',delivered,'validUntil',valid_until)
            else '{}'::jsonb end
    || case when inserted = 0 then jsonb_build_object('reason','NO_ELIGIBLE_CANDIDATES') else '{}'::jsonb end
    || case when chunked and inserted >= batch then jsonb_build_object('chunk',true,'txNotifyBudget',tx_budget) else '{}'::jsonb end;
end;
$function$;
CREATE OR REPLACE FUNCTION private.dispatch_tick(p_batch integer DEFAULT 25, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  claimed uuid[]; r record; candidate record; res jsonb; profile_requeue jsonb;
  tick_started timestamptz := clock_timestamp(); tick_budget numeric := 40; deferred integer := 0;
  processed integer := 0; sent integer := 0; stopped integer := 0; failed integer := 0;
  reason text; next_at timestamptz;
begin
  if p_batch is null or p_batch < 1 or p_batch > 200 then p_batch := 25; end if;

  -- MATCH-V1 (owner 2026-10-07): a direct profile write (the manual profile editor) brings the open tasks back
  -- to the queue as the RPC saves do: once per change, before this tick claims anything. A failure here is
  -- reported in the result and never stops the dispatch.
  begin
    profile_requeue := private.requeue_changed_worker_profiles_v1(p_at);
  exception when others then
    profile_requeue := jsonb_build_object('status','ERROR','reason',left(sqlerrm,200));
  end;

  -- MATCH-V1: the time budget of this tick (private.marketplace_config 'match_v1_dispatch', tickBudgetSeconds, default 40 s). One wave
  -- to hundreds of workers takes seconds. After the budget this tick starts no further task: the claimed tasks it did not start are
  -- released and come first on the next tick, so one heavy minute can never run into the statement timeout, roll back and repeat
  -- forever. At least one task is always handled. A bad setting never stops the dispatch (default 40 s).
  begin
    select coalesce((value->>'tickBudgetSeconds')::numeric, 40) into tick_budget
      from private.marketplace_config where key = 'match_v1_dispatch';
  exception when others then
    tick_budget := 40;
  end;
  tick_budget := least(greatest(coalesce(tick_budget, 40), 0.001), 100);

  -- Claim each free Need and queue in a bounded successful-claim batch.
  -- locked_until je zastita od procesa koji padne usred obrade.
  -- Each attempt locks its Need before its queue. A skipped queue rolls back
  -- this small subtransaction, releasing that unsuccessful Need lock. Thus a
  -- queue-only holder cannot starve the next free item or accumulate held Needs.
  claimed := '{}'::uuid[];
  for candidate in
    select s.need_id from private.dispatch_schedule s
    where s.next_run_at <= p_at
      and (s.locked_until is null or s.locked_until < p_at)
    order by s.next_run_at, s.need_id
  loop
    begin
      perform 1 from public.needs n where n.id = candidate.need_id
        for update of n skip locked;
      if not found then continue; end if;
      perform 1 from private.dispatch_schedule s
        where s.need_id = candidate.need_id and s.next_run_at <= p_at
          and (s.locked_until is null or s.locked_until < p_at)
        for update of s skip locked;
      if not found then
        raise exception using errcode = 'UD108', message = 'DISPATCH_QUEUE_SKIPPED';
      end if;
      update private.dispatch_schedule s
        set locked_until = p_at + interval '2 minutes', updated_at = statement_timestamp()
        where s.need_id = candidate.need_id;
      claimed := array_append(claimed, candidate.need_id);
    exception when sqlstate 'UD108' then
      null;
    end;
    exit when cardinality(claimed) >= p_batch;
  end loop;

  for r in select unnest(claimed) as need_id loop
    if processed > 0 and clock_timestamp() - tick_started > make_interval(secs => tick_budget) then
      update private.dispatch_schedule set locked_until = null where need_id = r.need_id;
      deferred := deferred + 1;
      continue;
    end if;
    processed := processed + 1;
    begin
      res := private.dispatch_next_wave(r.need_id);
      reason := coalesce(res->>'reason', res->>'status');

      if (res->>'status') = 'SENT' then
        sent := sent + 1;
        -- Sledeci talas tek kad se prozor ovog zatvori.
        next_at := coalesce((res->>'deadlineAt')::timestamptz, p_at + interval '15 minutes');
        update private.dispatch_schedule
           set next_run_at = next_at, locked_until = null, attempts = 0,
               last_status = 'SENT', last_reason = null, updated_at = statement_timestamp()
         where need_id = r.need_id;

      elsif reason in ('SLOTS_FILLED','NEED_NOT_OPEN','WAVES_EXHAUSTED',
                       'RESPONSE_TARGET_AND_COVERAGE_REACHED','REMAINING_SEARCH_CLOSED',
                       'SEARCH_WINDOW_CLOSED') then
        stopped := stopped + 1;
        delete from private.dispatch_schedule where need_id = r.need_id;

      else
        -- NO_ELIGIBLE_CANDIDATES i slicno: eksponencijalno odlaganje do sest sati, bez odustajanja
        -- (PKG-027a). Promena kod radnika vraca zadatak u red odmah (requeue_open_needs_for_worker_v5).
        stopped := stopped + 1;
        update private.dispatch_schedule
           set attempts = attempts + 1,
               locked_until = null,
               next_run_at = p_at + make_interval(
                 mins => least(360, greatest(5, (2 ^ least(attempts, 9))::integer))),
               last_status = 'STOPPED', last_reason = reason,
               updated_at = statement_timestamp()
         where need_id = r.need_id;
      end if;

    exception when others then
      failed := failed + 1;
      update private.dispatch_schedule
         set attempts = attempts + 1, locked_until = null,
             next_run_at = p_at + interval '10 minutes',
             last_status = 'ERROR', last_reason = left(sqlerrm, 200),
             updated_at = statement_timestamp()
       where need_id = r.need_id;
    end;
  end loop;

  return jsonb_build_object('processed',processed,'sent',sent,'stopped',stopped,
                            'failed',failed,'batch',p_batch,'claimed',cardinality(claimed),
                            'deferred',deferred,'profileRequeue',profile_requeue);
end;
$function$;
CREATE OR REPLACE FUNCTION private.enqueue_dispatch(p_need_id uuid, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  insert into private.dispatch_schedule (need_id, next_run_at)
  values (p_need_id, p_at)
  on conflict (need_id) do update
    set next_run_at = least(private.dispatch_schedule.next_run_at, excluded.next_run_at),
        updated_at = statement_timestamp();
$function$;
CREATE OR REPLACE FUNCTION private.enqueue_on_need_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.status in ('PUBLISHED','SELECTION') then
    if tg_op = 'INSERT'
       or old.status is distinct from new.status
       or old.revision is distinct from new.revision then
      perform private.enqueue_dispatch(new.id, statement_timestamp());
      -- Durable dispatch_schedule is serviced outside the publication transaction.
    end if;
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status then
    delete from private.dispatch_schedule where need_id = new.id;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION private.taxonomy_signed_binding_requeue_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_valid boolean:=false;
BEGIN
  IF TG_OP<>'INSERT'
    OR NEW.result->>'dispatchAuthority'<>'NONE'
    OR NEW.result->>'notificationAuthority'<>'NONE' THEN
    RETURN NEW;
  END IF;
  IF TG_TABLE_NAME='work_taxonomy_need_bindings_v1' THEN
    IF NEW.result->>'status'<>'BOUND_NEED_REVISION' THEN RETURN NEW; END IF;
    -- Recheck CURRENT requester revision and category. The binder holds the
    -- same Need row lock and has just inserted the signed snapshot.
    SELECT EXISTS(
      SELECT 1 FROM public.needs n
      JOIN private.work_taxonomy_need_snapshots snap
        ON snap.need_id=n.id AND snap.need_revision=n.revision
       AND snap.category_id=n.category_id
      WHERE n.id=NEW.need_id AND n.requester_account_id=NEW.owner_account_id
        AND n.revision=NEW.need_revision AND n.category_id=NEW.category_id
        AND n.status IN ('PUBLISHED','SELECTION')
        AND n.remaining_search_closed_at IS NULL
        AND private.need_search_time_admitted_v1(n.id,statement_timestamp())
        AND snap.reviewed_by_requester AND snap.classification_state='CONFIRMED'
    ) INTO v_valid;
    IF v_valid THEN
      -- Requeue, not dispatch. The next scheduler tick still enforces every
      -- signed service/scope, capacity, area, time, budget and duplicate gate.
      PERFORM private.enqueue_dispatch(NEW.need_id,statement_timestamp());
    END IF;
  ELSIF TG_TABLE_NAME='work_taxonomy_worker_bindings_v1' THEN
    IF coalesce(NEW.result->>'status','') NOT IN ('BOUND_WORKER_SERVICES','BOUND_WORKER_SERVICES_V2') THEN RETURN NEW; END IF;
    IF NEW.result->>'status'='BOUND_WORKER_SERVICES_V2' AND NOT EXISTS(
      SELECT 1 FROM private.worker_ai_saves s
      JOIN private.work_taxonomy_review_batches_v1 b
       ON b.owner_account_id=s.account_id AND b.request_key=s.client_request_id
       AND b.source_review_id=s.review_id AND b.purpose='WORKER_CAPABILITY'
      WHERE s.account_id=NEW.owner_account_id AND s.review_id=NEW.source_review_id
       AND s.client_request_id=NEW.request_key AND s.receipt->>'profileId'=NEW.profile_id::text
       AND s.receipt->>'profileStatus'='ACTIVE'
       AND s.receipt->'authoritative'='true'::jsonb AND s.receipt->'saved'='true'::jsonb
       AND b.catalog_version=NEW.catalog_version
       AND b.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND b.result->>'status'='COMMITTED_V2'
    ) THEN RETURN NEW; END IF;
    SELECT EXISTS(
      SELECT 1 FROM public.app_profiles p
      JOIN private.taxonomy_confirmed_worker_modes_v1 m
        ON m.worker_account_id=p.account_id
       AND m.source_review_id=NEW.source_review_id
       AND m.source_request_key=NEW.request_key
       AND m.active
      WHERE p.id=NEW.profile_id AND p.account_id=NEW.owner_account_id
        AND p.kind='WORKER' AND p.profile_status='ACTIVE'
    ) INTO v_valid;
    IF v_valid THEN
      -- Existing bounded/idempotent world-scoped requeue (max 200 Need rows).
      -- Nothing here grants an ability or emits a notification.
      PERFORM private.requeue_open_needs_for_worker_v5(NEW.owner_account_id);
    END IF;
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Queue failures must never undo a verified owner Save/UUID receipt.
  -- Only a sanitized SQLSTATE; no account IDs, addresses, skills or task text.
  RAISE LOG 'TAXONOMY_BOUND_REQUEUE_FAILED:%',SQLSTATE;
  RETURN NEW;
END
$function$;
CREATE OR REPLACE FUNCTION private.complete_worker_profile_v1(p_profile_id uuid, p_review_id uuid, p_displayed_digest text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_review private.worker_ai_reviews;
  v_session private.worker_ai_sessions;
  v_profile public.app_profiles%rowtype;
  v_capture jsonb; v_typed boolean;
  v_previous_token text :=
    coalesce(current_setting('uskoci.profile_mutation', true), '');
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  select *
    into v_profile
    from public.app_profiles
   where id = p_profile_id
   for update;

  if not found then
    raise exception 'PROFILE_NOT_FOUND' using errcode = 'P0002';
  end if;

  if v_profile.account_id <> v_uid or v_profile.kind <> 'WORKER' then
    raise exception 'NOT_WORKER_PROFILE_OWNER' using errcode = '42501';
  end if;

  if v_profile.profile_status = 'ACTIVE' then
    return;
  end if;

  if v_profile.profile_status <> 'DRAFT' then
    raise exception 'PROFILE_NOT_ACTIVATABLE'
      using errcode = 'P0001',
            detail = v_profile.profile_status;
  end if;

  if char_length(btrim(v_profile.display_name)) < 2 then
    raise exception 'DISPLAY_NAME_REQUIRED' using errcode = 'P0001';
  end if;


  v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
  if v_typed OR (char_length(btrim(v_profile.city)) < 2
    and private.worker_remote_only_activation_ready_v1(v_uid,v_profile.skills) IS NOT TRUE) then
    if p_review_id is null or p_displayed_digest is null then
      raise exception 'CITY_REQUIRED' using errcode='P0001';
    end if;
    select * into v_review from private.worker_ai_reviews
     where id=p_review_id and account_id=v_uid;
    if not found or v_review.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then
      raise exception 'WORKER_AI_DENIED' using errcode='42501';
    end if;
    select * into v_session from private.worker_ai_sessions
     where conversation_id=v_review.conversation_id and account_id=v_uid for update;
    -- Save checked the live source hash BEFORE its own writes. Those writes
    -- change the hash: bind to the locked original session, not a new hash.
    if not found or v_session.profile_id is distinct from p_profile_id
      or v_review.revision is distinct from v_session.revision
      or v_review.base_hash is distinct from v_session.base_hash
      or v_review.envelope->'profile' is distinct from v_session.candidate
      or v_review.envelope->>'profileId' is distinct from p_profile_id::text
      or v_review.envelope->>'accountId' is distinct from v_uid::text
      or v_review.envelope->>'reviewId' is distinct from p_review_id::text
      or v_review.envelope->>'conversationId' is distinct from v_session.conversation_id::text
      or v_review.envelope->'revision' is distinct from to_jsonb(v_session.revision)
      or v_review.envelope->'activate' is distinct from 'true'::jsonb
      or v_review.envelope->'canAccept' is distinct from 'true'::jsonb
      or v_review.expires_at<clock_timestamp()
      or v_session.safety in ('BLOCK','REVIEW')
      or v_profile.display_name is distinct from v_session.candidate->>'displayName'
      or to_jsonb(v_profile.skills) is distinct from v_session.candidate->'skills'
      or p_displayed_digest is distinct from encode(extensions.digest(
        ((v_review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',v_review.base_hash))::text,'sha256'),'hex')
      or exists(select 1 from private.worker_ai_turns where conversation_id=v_session.conversation_id and state='PROCESSING')
    then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
    perform 1 from private.work_taxonomy_control where singleton=true for share;
    IF v_typed AND v_review.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' THEN
      RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409';
    END IF;
    IF v_review.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN
      -- The original owned session, digest, revision and expiry checks above
      -- remain mandatory. No city exception from raw model output.
      IF jsonb_typeof(v_review.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
       OR jsonb_typeof(v_review.envelope->'reviewedServiceModes') IS DISTINCT FROM 'array'
       OR jsonb_typeof(v_review.envelope#>'{profile,skills}') IS DISTINCT FROM 'array'
      THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
      IF jsonb_array_length(v_review.envelope->'reviewedServiceModes') NOT BETWEEN 1 AND 200
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m
         WHERE NOT coalesce((v_review.envelope#>'{profile,skills}') ? (m->>'service'),false))
       OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_review.envelope#>'{profile,skills}') s
         WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m WHERE m->>'service'=s))
       OR (EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')
        AND char_length(btrim(coalesce(v_profile.city,'')))<2
        AND jsonb_array_length(private.validate_worker_areas_v1(coalesce(v_review.envelope#>'{profile,workAreas}','[]'::jsonb)))=0)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'classificationCandidates') p
         WHERE p?'handoff' AND (p->>'mode' IS DISTINCT FROM 'REMOTE' OR private.taxonomy_handoff_valid_v1(p->'handoff') IS DISTINCT FROM true))
      THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
      SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
        'catalogVersion',v_review.envelope->'classificationCatalogVersion',
        'catalogFingerprint',v_review.envelope->'classificationCatalogFingerprint',
        'proposals',coalesce(jsonb_agg(plan-'handoff' ORDER BY ord),'[]'::jsonb))
      INTO v_capture FROM jsonb_array_elements(v_review.envelope->'classificationCandidates') WITH ORDINALITY p(plan,ord);
      PERFORM private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_review.envelope->'reviewedServiceModes');
    ELSE
    if private.worker_remote_review_ready_v1(v_review.envelope) IS NOT TRUE
      and (v_review.envelope->>'classificationState'='READY'
        and v_review.envelope->'classificationCatalogVersion'=
          (select to_jsonb(catalog_version) from private.work_taxonomy_control where singleton)
        and v_review.envelope->>'classificationCatalogFingerprint'=private.taxonomy_admission_fingerprint_v1()
        and jsonb_array_length(private.validate_worker_areas_v1(
          coalesce(v_review.envelope#>'{profile,workAreas}','[]'::jsonb)))>0) IS NOT TRUE then
      raise exception 'WORKER_AI_STALE' using errcode='PT409';
    end if;
    END IF;
  end if;


  if cardinality(v_profile.skills) < 1 then
    raise exception 'SKILL_REQUIRED' using errcode = 'P0001';
  end if;

  perform set_config(
    'uskoci.profile_mutation',
    'COMPLETE_WORKER_PROFILE',
    true
  );

  update public.app_profiles
     set profile_status = 'ACTIVE'
   where id = p_profile_id
     and profile_status = 'DRAFT';

  if not found then
    raise exception 'PROFILE_ACTIVATION_RACE' using errcode = 'P0001';
  end if;

  -- V2 binding's existing AFTER INSERT trigger owns the requeue.
  if not v_typed then perform private.requeue_open_needs_for_worker_v5(v_uid); end if;

  perform set_config(
    'uskoci.profile_mutation',
    v_previous_token,
    true
  );
exception
  when others then
    perform set_config(
      'uskoci.profile_mutation',
      v_previous_token,
      true
    );
    raise;
end;
$function$;
CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review(p_review_id uuid, p_displayed_digest text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; cmd private.worker_ai_saves; p public.app_profiles; value jsonb; receipt jsonb; v_checked jsonb; v_batch jsonb; v_binding jsonb;
 v_application public.marketplace_responses; v_task public.needs; v_marker text; v_v2 boolean; v_capture jsonb; v_source jsonb;
 v_initial_profile jsonb; v_existing_slots jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 if p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-save:'||auth.uid()::text||p_client_request_id::text,0));
 select * into r from private.worker_ai_reviews where id=p_review_id and account_id=auth.uid();
 if not found or r.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 v_v2:=r.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2';
 v_source:=r.envelope->'applicationServiceSource';
 IF r.envelope?'applicationServiceSource' THEN
   IF NOT v_v2 OR jsonb_typeof(v_source) IS DISTINCT FROM 'object'
     OR r.envelope->'activate' IS DISTINCT FROM 'false'::jsonb
     OR v_source->>'schema' IS DISTINCT FROM 'APPLICATION_SERVICE_SOURCE_V2'
     OR v_source->>'applicationId' IS DISTINCT FROM p_client_request_id::text
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   IF NOT (v_source ?& array['schema','applicationId','applicationVersion','needId','needRevision','categoryId','service','applicationScope','selectedModes','capacity','previousRevision'])
     OR (SELECT count(*) FROM jsonb_object_keys(v_source))<>11
     OR jsonb_typeof(v_source->'selectedModes') IS DISTINCT FROM 'array'
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 select * into s from private.worker_ai_sessions where conversation_id=r.conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into cmd from private.worker_ai_saves where account_id=auth.uid() and client_request_id=p_client_request_id;
 if found and cmd.review_id<>r.id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
 select * into cmd from private.worker_ai_saves where review_id=r.id;
 if found then
  IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 b WHERE b.owner_account_id=auth.uid() AND b.source_review_id=r.id AND b.request_key=cmd.client_request_id AND b.result->>'status'=(CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END))
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  return cmd.receipt;
 end if;
 perform 1 from public.ai_conversations where id=s.conversation_id and account_id=auth.uid() and purpose='PROFILE' and status='OPEN' for update;
 if not found then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- Lock Need then Response before Profile for the exact receipt version.
 IF v_source IS NOT NULL OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_task FROM public.needs WHERE id=v_application.need_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   v_marker:='APPLICATION_SERVICE:'||v_application.id::text||':'||v_application.current_version::text;
   IF v_source IS NOT NULL THEN
     -- Server-owned origin is checked against locked live facts, not geography
     -- or a reason emitted by the model. No new authorization surface.
     IF v_source->>'applicationId' IS DISTINCT FROM v_application.id::text
       OR v_source->'applicationVersion' IS DISTINCT FROM to_jsonb(v_application.current_version)
       OR v_source->>'needId' IS DISTINCT FROM v_task.id::text
       OR v_source->'needRevision' IS DISTINCT FROM to_jsonb(v_task.revision)
       OR v_source->>'categoryId' IS DISTINCT FROM v_task.category_id::text
       OR v_application.need_id IS DISTINCT FROM v_task.id
       OR v_application.submitted_against_need_revision IS DISTINCT FROM v_task.revision
       OR v_application.response_kind IS DISTINCT FROM 'OFFER'
       OR v_application.status NOT IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
       OR v_application.withdrawn_at IS NOT NULL OR v_application.submitted_at IS NULL
       OR private.accounts_same_world(v_task.requester_account_id,auth.uid()) IS NOT TRUE
       OR NOT EXISTS(SELECT 1 FROM private.response_application_snapshots snap
         WHERE snap.response_id=v_application.id AND snap.response_version=v_application.current_version
           AND snap.worker_profile_id=s.profile_id AND snap.provider_capacity_category_id=v_task.category_id
           AND (snap.execution_scope=v_source->>'applicationScope'
             OR (snap.execution_scope IS NULL
                 AND NOT private.taxonomy_need_mixed_declared_v2(v_task.id)
                 AND private.taxonomy_need_scope_admitted_v2(v_task.id,v_source->>'applicationScope') IS TRUE
                 AND private.taxonomy_need_scope_admitted_v2(v_task.id,CASE v_source->>'applicationScope' WHEN 'ON_SITE' THEN 'REMOTE' ELSE 'ON_SITE' END) IS NOT TRUE)))
       OR coalesce(v_source->>'applicationScope','') NOT IN ('ON_SITE','REMOTE')
       OR private.taxonomy_need_scope_admitted_v2(v_task.id,v_source->>'applicationScope') IS NOT TRUE
       OR EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=s.conversation_id)
     THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   ELSIF v_application.need_id IS DISTINCT FROM v_task.id
     OR v_application.submitted_against_need_revision IS DISTINCT FROM v_task.revision
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') plan
       WHERE plan->>'reason'=v_marker)
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if r.revision<>s.revision or r.base_hash<>private.worker_ai_source_hash(auth.uid()) or r.expires_at<clock_timestamp()
  or r.envelope->'profile'<>s.candidate or r.envelope->'canAccept'<>'true'::jsonb or s.safety in ('BLOCK','REVIEW')
 -- New V2 writes require the same ALLOW state as the visible review. Historical committed replay returned above.
 or (v_v2 and s.safety is distinct from 'ALLOW')
  or exists(select 1 from private.worker_ai_turns where conversation_id=s.conversation_id and state='PROCESSING')
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is not null and (p.id<>s.profile_id or p.profile_status not in ('DRAFT','ACTIVE')) then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 value:=r.envelope->'profile';
 -- Unconditional for both activate values. Serialize against declaration writes
 -- and revalidate the signed owner/revision/catalog before any profile mutation.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||auth.uid()::text,0));
 PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 -- The same typed-root cutover used by Prepare/matching is authoritative for
 -- NEW Save writes as well, even for an old direct-offer receipt. Historical
 -- committed Save replay has already returned above without mutation.
 IF NOT v_v2 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
 IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
 OR r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
 OR r.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR r.envelope->'missingRequired' IS DISTINCT FROM '[]'::jsonb
 OR jsonb_typeof(value->'skills') IS DISTINCT FROM 'array'
 OR jsonb_typeof(r.envelope->'reviewedProviderCapacities') IS DISTINCT FROM 'array'
 OR r.envelope->'classificationCatalogVersion' IS DISTINCT FROM
    (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
 OR (NOT v_v2 AND r.envelope->>'classificationCatalogFingerprint' IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1())
 OR r.envelope->>'accountId' IS DISTINCT FROM auth.uid()::text
 OR r.envelope->>'profileId' IS DISTINCT FROM s.profile_id::text
 OR r.envelope->>'reviewId' IS DISTINCT FROM r.id::text
 OR r.envelope->>'conversationId' IS DISTINCT FROM s.conversation_id::text
 OR r.envelope->'revision' IS DISTINCT FROM to_jsonb(s.revision)
 OR p_displayed_digest IS DISTINCT FROM encode(extensions.digest(
    ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF jsonb_array_length(value->'skills') NOT BETWEEN 1 AND 100
 OR jsonb_array_length(r.envelope->'reviewedProviderCapacities')<>jsonb_array_length(value->'skills')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') x
    WHERE coalesce(x->>'capacity','') NOT IN ('PRIVATE','BUSINESS'))
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF v_v2 THEN
  -- Server-signed business facts are independently checked by the existing
  -- capacity review below. The raw taxonomy proposal carries no Save authority.
  IF jsonb_typeof(r.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
   OR jsonb_typeof(r.envelope->'reviewedServiceModes') IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
    'catalogVersion',r.envelope->'classificationCatalogVersion',
    'catalogFingerprint',r.envelope->'classificationCatalogFingerprint',
    'proposals',coalesce(jsonb_agg(capture_plan.plan-'handoff' ORDER BY capture_plan.ord),'[]'::jsonb))
  INTO v_capture FROM jsonb_array_elements(r.envelope->'classificationCandidates') WITH ORDINALITY capture_plan(plan,ord);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') AS slot(plan)
   WHERE slot.plan?'handoff' AND (slot.plan->>'mode' IS DISTINCT FROM 'REMOTE'
    OR private.taxonomy_handoff_valid_v1(slot.plan->'handoff') IS DISTINCT FROM true))
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  PERFORM private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',r.envelope->'reviewedServiceModes');
 END IF;
 v_checked:=private.worker_provider_capacity_review_v1(auth.uid(),s.conversation_id,r.envelope-'displayedContentDigest');
 IF v_checked->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR v_checked->'reviewedProviderCapacities' IS DISTINCT FROM r.envelope->'reviewedProviderCapacities'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 -- Direct application consent adds exactly one missing service. It is not a
 -- general profile edit. Recheck the locked current profile and durable slots
 -- rather than trusting the producer to preserve unrelated facts.
 IF v_source IS NOT NULL THEN
  v_initial_profile:=private.worker_ai_initial(auth.uid());
  IF p.id IS NULL OR p.profile_status IS DISTINCT FROM 'ACTIVE'
   OR jsonb_typeof(v_initial_profile->'skills') IS DISTINCT FROM 'array'
   OR coalesce((v_initial_profile->'skills') ? (v_source->>'service'),false)
   OR value IS DISTINCT FROM jsonb_set(v_initial_profile,'{skills}',
      (v_initial_profile->'skills')||jsonb_build_array(v_source->>'service'))
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  v_existing_slots:=private.worker_ai_service_mode_context_v1(auth.uid(),s.conversation_id)->'savedServices';
  IF jsonb_typeof(v_existing_slots) IS DISTINCT FROM 'array'
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot
      WHERE old_slot->>'categoryId'=v_source->>'categoryId')
   OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_initial_profile->'skills') old_skill
      WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot WHERE old_slot->>'service'=old_skill))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot WHERE NOT EXISTS(
      SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') new_slot
      WHERE new_slot->>'service'=old_slot->>'service' AND new_slot->>'categoryId'=old_slot->>'categoryId'
       AND new_slot->>'mode'=old_slot->>'mode' AND new_slot->'handoff' IS NOT DISTINCT FROM old_slot->'handoff'))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') new_slot
      WHERE new_slot->>'service' IS DISTINCT FROM v_source->>'service' AND NOT EXISTS(
       SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot
       WHERE new_slot->>'service'=old_slot->>'service' AND new_slot->>'categoryId'=old_slot->>'categoryId'
        AND new_slot->>'mode'=old_slot->>'mode' AND new_slot->'handoff' IS NOT DISTINCT FROM old_slot->'handoff'))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') d
      WHERE d->>'service' IS DISTINCT FROM v_source->>'service'
       AND d->>'capacity' IS DISTINCT FROM private.provider_service_capacity_snapshot_v1(auth.uid(),(d->>'categoryId')::uuid)->>'capacity')
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 END IF;
 -- WPP01: legacy keys stay on the wire, but may not request a retired-field change.
 -- Compare the reviewed values exactly with the locked current profile (or bootstrap
 -- defaults). Never silently discard a change the owner just reviewed.
 if value->'tools' is distinct from coalesce(to_jsonb(p.tools),'[]'::jsonb)
  or value->'vehicles' is distinct from coalesce(to_jsonb(p.vehicles),'[]'::jsonb)
  or value->'licenses' is distinct from coalesce(to_jsonb(p.licenses),'[]'::jsonb)
  or value->'teamCapacity' is distinct from to_jsonb(coalesce(p.team_capacity,1))
  or value->'availability' is distinct from private.worker_ai_initial(auth.uid())->'availability'
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is null then
  insert into public.app_profiles(id,account_id,kind,display_name,bio,skills)
  values(s.profile_id,auth.uid(),'WORKER',value->>'displayName',value->>'bio',
   array(select jsonb_array_elements_text(value->'skills'))) returning * into p;
 else
  update public.app_profiles set display_name=value->>'displayName',bio=value->>'bio',
   skills=array(select jsonb_array_elements_text(value->'skills')) where id=p.id;
 end if;
 if value->'location'<>private.worker_location_document(p.id)-array['profileId','accountId','revision'] then
  perform public.rpc_save_worker_location(private.worker_location_document(p.id)->>'revision',value->'location',true);
 end if;
 -- WPP01: preserve existing deprecated capacity; new profiles use the stored default.
 if (r.envelope->>'activate')::boolean then perform private.complete_worker_profile_v1(p.id,r.id,p_displayed_digest); end if;
 update public.ai_conversations set status='COMPLETED',completed_at=clock_timestamp() where id=s.conversation_id;
 receipt:=jsonb_build_object('reviewId',r.id,'conversationId',s.conversation_id,'accountId',auth.uid(),'profileId',p.id,
  'profileStatus',(select profile_status from public.app_profiles where id=p.id),'saved',true,'authoritative',true);
 insert into private.worker_ai_saves(review_id,account_id,client_request_id,receipt) values(r.id,auth.uid(),p_client_request_id,receipt);
 -- All profile changes, existing catalog admission, canonical binding,
 -- declaration ledger trigger and receipt are ONE transaction. Any failure
 -- rolls back even the preceding profile writes and the outbox receipt.
 IF v_v2 THEN
  v_batch:=private.taxonomy_commit_signed_capture_v2(auth.uid(),p_client_request_id,'WORKER_CAPABILITY',r.id);
 ELSE
  v_batch:=public.rpc_taxonomy_commit_reviewed_batch_service(auth.uid(),p_client_request_id,'WORKER_CAPABILITY',r.id,r.envelope->'classificationCandidates');
 END IF;
 IF v_batch->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
 THEN RAISE EXCEPTION 'WORKER_BATCH_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 v_binding:=private.worker_bind_confirmed_review_v1(auth.uid(),p_client_request_id,r.id,p.id);
 IF v_binding->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END)
 OR v_binding->>'workerProfileId' IS DISTINCT FROM p.id::text
 OR v_binding->'serviceModeCount' IS DISTINCT FROM to_jsonb(jsonb_array_length(r.envelope->'reviewedServiceModes'))
 THEN RAISE EXCEPTION 'WORKER_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- Do not rely solely on a binding receipt or the presence of a trigger.
 -- Every exact reviewed service must now have its confirmed declaration.
 IF EXISTS(
  SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') d
  LEFT JOIN LATERAL (
   SELECT min(i->>'categoryId') AS category_id
   FROM jsonb_array_elements(v_batch->'items') i
   WHERE i->>'service'=d->>'service'
   HAVING count(*) BETWEEN 1 AND 2 AND count(DISTINCT i->>'categoryId')=1
     AND count(i->>'categoryId')=count(*)
  ) b ON true
  WHERE b.category_id IS NULL OR
    private.provider_service_capacity_snapshot_v1(auth.uid(),b.category_id::uuid)->>'capacity'
      IS DISTINCT FROM d->>'capacity'
 ) THEN RAISE EXCEPTION 'WORKER_CAPACITY_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- An existing outbox item can only replay the exact committed binding.
 -- Match requeue occurs after the authoritative mode and capacity writes.
 -- V2 requeue already happened through the signed binding trigger. Do not scan again.
 IF NOT v_v2 AND receipt->>'profileStatus'='ACTIVE' THEN PERFORM private.requeue_open_needs_for_worker_v5(auth.uid()); END IF;
 UPDATE private.worker_ai_sessions SET base_hash=private.worker_ai_source_hash(auth.uid())
 WHERE conversation_id=s.conversation_id AND account_id=auth.uid();
 return receipt;
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_save_worker_location(p_expected_revision text, p_value jsonb, p_confirmed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles; before_doc jsonb; wanted jsonb; v_city text; radius integer; coords jsonb; lat numeric; lng numeric; country text; previous_token text;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_confirmed is distinct from true then raise exception 'LOCATION_CONFIRMATION_REQUIRED' using errcode='22023'; end if;
  if p_expected_revision is null or p_expected_revision !~ '^[0-9a-f]{64}$'
    or jsonb_typeof(p_value) is distinct from 'object' or octet_length(p_value::text)>4096 then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  if p_value-ARRAY['operatingCountryCode','city','radiusKm','approximatePosition']<>'{}'::jsonb or not (p_value ?& ARRAY['operatingCountryCode','city','radiusKm','approximatePosition'])
    or private.location_text_valid(p_value->'city',160) is distinct from true
    or jsonb_typeof(p_value->'radiusKm') is distinct from 'number' then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  if (p_value->>'radiusKm')::numeric not between 1 and 200 or trunc((p_value->>'radiusKm')::numeric)<>(p_value->>'radiusKm')::numeric then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  country:=private.require_location_country(p_value->'operatingCountryCode');
  v_city:=btrim(p_value->>'city');radius:=(p_value->>'radiusKm')::numeric::integer;coords:=p_value->'approximatePosition';
  if coords<>'null'::jsonb then
    if jsonb_typeof(coords) is distinct from 'object' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    if coords-ARRAY['latitude','longitude']<>'{}'::jsonb or jsonb_typeof(coords->'latitude') is distinct from 'number'
      or jsonb_typeof(coords->'longitude') is distinct from 'number' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    lat:=(coords->>'latitude')::numeric;lng:=(coords->>'longitude')::numeric;
    if lat not between -90 and 90 or lng not between -180 and 180 or lat*500<>round(lat*500) or lng*500<>round(lng*500) then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
    end if;
  end if;
  wanted:=jsonb_build_object('operatingCountryCode',country,'city',v_city,'radiusKm',radius,'approximatePosition',coords);
  select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
  if not found then raise exception 'WORKER_PROFILE_REQUIRED' using errcode='55000'; end if;
  if p.profile_status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  before_doc:=private.worker_location_document(p.id);
  if before_doc-ARRAY['revision','accountId','profileId']=wanted then
    return jsonb_build_object('saved',true,'idempotentReplay',true,'location',before_doc);
  end if;
  if before_doc->>'revision'<>p_expected_revision then raise exception 'LOCATION_VERSION_CONFLICT' using errcode='PT409'; end if;
  previous_token:=current_setting('uskoci.profile_mutation',true);
  perform set_config('uskoci.profile_mutation','LOCATION_REVIEW',true);
  update public.app_profiles set operating_country_code=country, city=v_city, radius_km=radius where id=p.id;
  insert into public.worker_match_preferences(worker_profile_id,worker_account_id,approximate_lat,approximate_lng)
    values(p.id,auth.uid(),lat,lng) on conflict(worker_profile_id) do update set approximate_lat=excluded.approximate_lat,approximate_lng=excluded.approximate_lng;
  perform set_config('uskoci.profile_mutation',coalesce(previous_token,''),true);
  perform private.requeue_open_needs_for_worker_v5(p.account_id);
  return jsonb_build_object('saved',true,'idempotentReplay',false,'location',private.worker_location_document(p.id));
end;
$function$;
drop function private.dispatch_candidates_v2(uuid, integer);
create trigger taxonomy_signed_worker_bound_requeue_v1 after insert on private.work_taxonomy_worker_bindings_v1 for each row execute function private.taxonomy_signed_binding_requeue_v1();
revoke all on function private.dispatch_remote_wave_v1b(uuid,jsonb,jsonb,text,integer,integer,integer,integer,integer,integer,integer,integer) from public;
revoke all on function private.remote_wave_candidates_v1b(uuid,integer,integer) from public;
revoke all on function private.candidate_profile_ids_v1b(uuid,integer,integer) from public;
revoke all on function private.candidate_profile_ids(uuid,integer) from public;
revoke all on function private.worker_notify_room_v1b(uuid,integer) from public;
revoke all on function private.dispatch_config_v1b(jsonb) from public;
revoke all on function private.candidate_budget(boolean,integer,jsonb) from public;
revoke all on function private.requeue_changed_worker_profiles_v1(timestamp with time zone) from public;
revoke all on function private.requeue_open_needs_for_worker_v5(uuid) from public;
delete from private.marketplace_config where key in ('match_v1_dispatch','dispatch_normal','dispatch_urgent','match_v1_profile_requeue');
insert into private.marketplace_config(key,value) values ('dispatch_normal','{"waveSizes": [50, 100, 250, 500, 1000, 2000, 3000], "windowMinutes": 10, "candidateLimit": 5000, "candidateBudget": {"_note": "CAPACITY_300K_20261108", "baseLimit": 100, "hardMaxLimit": 5000, "responseRate": 0.25, "safetyFactor": 3, "avgCoveragePerResponse": 1.3, "maxRoutingCallsPerWave": 50}, "targetResponses": 500, "fallbackToFixedWaves": true}'::jsonb),('match_v1_profile_requeue','{"after": "2026-12-10T11:47:30.100173+00:00", "owner": "MATCH-V1 2026-10-07", "afterAccount": "00000000-0000-0000-0000-000000000000"}'::jsonb),('match_v1_dispatch','{"mode": "ALL", "owner": "MATCH-V1 2026-10-07", "ceiling": 10000, "remoteWaves": true, "validMinutes": 1440, "remoteCeiling": 10000, "remoteWaveSize": 300, "workerDailyCap": 1000, "remoteWaveMinutes": 30, "tickBudgetSeconds": 40, "remoteNextWaveSize": 1000, "remoteStopAfterResponses": 500, "workerNotifyPerTransaction": 1000}'::jsonb),('dispatch_urgent','{"waveSizes": [100, 200, 500, 1000, 2000], "windowMinutes": 3, "candidateLimit": 3000, "candidateBudget": {"_note": "CAPACITY_300K_URGENT_20261108", "baseLimit": 100, "hardMaxLimit": 3000, "responseRate": 0.35, "safetyFactor": 3, "avgCoveragePerResponse": 1.3, "maxRoutingCallsPerWave": 50}, "targetResponses": 500, "fallbackToFixedWaves": true}'::jsonb);
-- the watermark moves every minute on a live server: restart it at the moment of the rollback
update private.marketplace_config set value = jsonb_set(value,'{after}',to_jsonb(statement_timestamp())) where key = 'match_v1_profile_requeue';
commit;
