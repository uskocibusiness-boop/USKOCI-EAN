-- Dopuna 10 t.7-12 (owner): every relevant worker of a new publication is reached at once. Waves, ceilings, the response stop,
-- the daily cap, ranking, the REMOTE wave path, the LADDER mode and the re-queue after a profile change are retired.
begin;
do $g$ begin if md5(pg_get_functiondef('private.dispatch_next_wave(uuid)'::regprocedure)) is distinct from '4f8825f75a21213e2821b63c30f5b9c8' then raise exception 'DA_PREIMAGE_CHANGED private.dispatch_next_wave(uuid)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.dispatch_tick(integer,timestamp with time zone)'::regprocedure)) is distinct from '0884bde87ad3ac29dfd1ac5f0abc7a8c' then raise exception 'DA_PREIMAGE_CHANGED private.dispatch_tick(integer,timestamp with time zone)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.enqueue_dispatch(uuid,timestamp with time zone)'::regprocedure)) is distinct from '9b7e2a55fd7fc5a119725eb5e1d60bcc' then raise exception 'DA_PREIMAGE_CHANGED private.enqueue_dispatch(uuid,timestamp with time zone)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.enqueue_on_need_change()'::regprocedure)) is distinct from '540000f63bf446ceda45523bdd8a8e28' then raise exception 'DA_PREIMAGE_CHANGED private.enqueue_on_need_change()'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.taxonomy_signed_binding_requeue_v1()'::regprocedure)) is distinct from 'f38986ce0d444eff968dfb674d252658' then raise exception 'DA_PREIMAGE_CHANGED private.taxonomy_signed_binding_requeue_v1()'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.complete_worker_profile_v1(uuid,uuid,text)'::regprocedure)) is distinct from '4dbada8bbc999df7e0a9e59ce28ebaa8' then raise exception 'DA_PREIMAGE_CHANGED private.complete_worker_profile_v1(uuid,uuid,text)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('public.rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure)) is distinct from '45ddedf5c5d76c0d1b76a872ecd1ce6d' then raise exception 'DA_PREIMAGE_CHANGED public.rpc_save_worker_ai_review(uuid,text,uuid)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('public.rpc_save_worker_location(text,jsonb,boolean)'::regprocedure)) is distinct from 'd9457dcff268db12f8a76bac30fbad69' then raise exception 'DA_PREIMAGE_CHANGED public.rpc_save_worker_location(text,jsonb,boolean)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.dispatch_remote_wave_v1b(uuid,jsonb,jsonb,text,integer,integer,integer,integer,integer,integer,integer,integer)'::regprocedure)) is distinct from '30350fda89df26acc82a812bb42f679a' then raise exception 'DA_PREIMAGE_CHANGED private.dispatch_remote_wave_v1b(uuid,jsonb,jsonb,text,integer,integer,integer,integer,integer,integer,integer,integer)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.remote_wave_candidates_v1b(uuid,integer,integer)'::regprocedure)) is distinct from 'ba8be97c2501143b59ef546dd3876326' then raise exception 'DA_PREIMAGE_CHANGED private.remote_wave_candidates_v1b(uuid,integer,integer)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.candidate_profile_ids_v1b(uuid,integer,integer)'::regprocedure)) is distinct from '040de1a53c564e79aca1d252ba0bc38e' then raise exception 'DA_PREIMAGE_CHANGED private.candidate_profile_ids_v1b(uuid,integer,integer)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.candidate_profile_ids(uuid,integer)'::regprocedure)) is distinct from 'eb93a8121e86eed76b60930177e57ee8' then raise exception 'DA_PREIMAGE_CHANGED private.candidate_profile_ids(uuid,integer)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.worker_notify_room_v1b(uuid,integer)'::regprocedure)) is distinct from '534366ef1e1d725191b7d56348fce36e' then raise exception 'DA_PREIMAGE_CHANGED private.worker_notify_room_v1b(uuid,integer)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.dispatch_config_v1b(jsonb)'::regprocedure)) is distinct from 'b415cc6790805d892a499a03e67251b7' then raise exception 'DA_PREIMAGE_CHANGED private.dispatch_config_v1b(jsonb)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.candidate_budget(boolean,integer,jsonb)'::regprocedure)) is distinct from 'df5b85206e31ff67cfe0a07259fb8c45' then raise exception 'DA_PREIMAGE_CHANGED private.candidate_budget(boolean,integer,jsonb)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.requeue_changed_worker_profiles_v1(timestamp with time zone)'::regprocedure)) is distinct from 'be7e4db35f4e129359cd16070d51ae63' then raise exception 'DA_PREIMAGE_CHANGED private.requeue_changed_worker_profiles_v1(timestamp with time zone)'; end if; end $g$;
do $g$ begin if md5(pg_get_functiondef('private.requeue_open_needs_for_worker_v5(uuid)'::regprocedure)) is distinct from '4f12a15929d902ea8ac031b249c60e96' then raise exception 'DA_PREIMAGE_CHANGED private.requeue_open_needs_for_worker_v5(uuid)'; end if; end $g$;
CREATE OR REPLACE FUNCTION private.dispatch_candidates_v2(nid uuid, p_limit integer)
 RETURNS TABLE(pid uuid, uid uuid, detail jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; cats uuid[]; place_only boolean; lo uuid; c record; d jsonb; got integer := 0;
begin
  -- Dopuna 10 t.7-8 (owner): EVERY relevant worker of a publication, ON_SITE, REMOTE or both, with equal standing: no waves,
  -- no ceiling, no ranking by distance or score, no ON_SITE priority. The order is the stable profile id only, so a technical
  -- chunk is never a business group: the next chunk continues after the last worker this revision reached (keyset).
  -- A worker reached for ANY revision of this task is not reached again (one notification per publication, t.10).
  select * into n from public.needs where id = nid;
  if not found or p_limit is null or p_limit < 1 then return; end if;
  cats := private.need_service_path_categories_v1(n.id);
  -- Place-only task: the 300 km superset of the area rule (t.11 finding) plus every worker with saved areas or no point.
  -- A task with a REMOTE alternative or without a place is not limited by geography at all.
  place_only := n.execution_location_mode in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
    and n.approx_geog is not null and private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') is not true;
  select od.worker_profile_id into lo from public.opportunity_deliveries od
   where od.need_id = n.id and od.need_revision = n.revision order by od.worker_profile_id desc limit 1;
  for c in
    select p.id as pid, p.account_id as uid
      from public.app_profiles p
      left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
     where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
       and (lo is null or p.id > lo)
       and (cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m
            where m.worker_account_id = p.account_id and m.active and m.category_id = any(cats)))
       and (not place_only or pref.approximate_geog is null
            or extensions.ST_DWithin(pref.approximate_geog, n.approx_geog, 300000.0)
            or jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0)
       and not exists(select 1 from public.opportunity_deliveries od
            where od.worker_account_id = p.account_id and od.need_id = n.id)
     order by p.id
  loop
    if private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
      d := private.match_detail(n.id, c.pid);
      if coalesce((d->>'dispatchEligible')::boolean, false) then
        pid := c.pid; uid := c.uid; detail := d; return next;
        got := got + 1;
        exit when got >= p_limit;
      end if;
    end if;
  end loop;
end;
$function$;
REVOKE ALL ON FUNCTION private.dispatch_candidates_v2(uuid, integer) FROM PUBLIC, anon, authenticated;
CREATE OR REPLACE FUNCTION private.dispatch_next_wave(nid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; sw jsonb; valid_min integer; budget integer; used integer; lim integer;
  roundid uuid := gen_random_uuid(); roundno integer; inserted integer := 0; c record; d jsonb;
  valid_until timestamptz; selected integer; remaining integer; more boolean;
begin
  -- Dopuna 10 t.7-12 (owner): one publication reaches every relevant worker at once. A call sends one technical chunk (at most
  -- workerNotifyPerTransaction recipients: every notified recipient holds shared-lock-table entries until commit); a full chunk
  -- answers SENT and the task is due again at once; a short chunk finishes the publication (DISTRIBUTION_COMPLETE): later
  -- profile changes never re-notify about it (t.10, ZA MENE shows it). No waves, ceiling, response stop, daily cap or ranking.
  select * into n from public.needs where id = nid for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;
  -- t.8: filling the places during the distribution does not cut it short (ACTIVE continues); a withdrawn, expired, cancelled
  -- or closed search does.
  if n.status not in ('PUBLISHED','SELECTION','ACTIVE') then
    return jsonb_build_object('status','STOPPED','reason','NEED_NOT_OPEN','inserted',0);
  end if;
  if n.remaining_search_closed_at is not null then
    return jsonb_build_object('status','STOPPED','reason','REMAINING_SEARCH_CLOSED','inserted',0);
  end if;
  if not public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,clock_timestamp()) then
    return jsonb_build_object('status','STOPPED','reason','SEARCH_WINDOW_CLOSED','inserted',0);
  end if;
  if private.taxonomy_need_scope_admitted_v2(n.id,'ON_SITE') is not true
     and private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') is not true then
    return jsonb_build_object('status','STOPPED','reason','TAXONOMY_PENDING','inserted',0);
  end if;

  select value into sw from private.marketplace_config where key = 'match_v1_dispatch';
  begin
    valid_min := (sw->>'validMinutes')::integer;
    budget := (sw->>'workerNotifyPerTransaction')::integer;
  exception when others then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end;
  if valid_min is null or valid_min < 1 or valid_min > 10080 or budget is null or budget < 50 or budget > 1500 then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end if;
  used := coalesce(nullif(current_setting('uskoci.dispatch_notified', true), '')::integer, 0);
  if budget - used < 1 then
    return jsonb_build_object('status','SENT','inserted',0,'waiting',true,'deferred','TRANSACTION_NOTIFY_BUDGET',
      'deadlineAt',statement_timestamp(),'txNotifyBudget',budget);
  end if;
  lim := budget - used;

  select coalesce(sum(covered_slots),0) into selected from public.need_selections where need_id = nid and status = 'SELECTED';
  remaining := greatest(0, n.required_slots - selected);
  select coalesce(max(round_no),0)+1 into roundno from public.dispatch_rounds where need_id = nid and need_revision = n.revision;
  valid_until := statement_timestamp() + make_interval(mins => valid_min);
  insert into public.dispatch_rounds(id,need_id,need_revision,round_no,urgency,batch_size,
      target_responses,candidate_limit_used,budget_source,status,deadline_at)
    values (roundid,n.id,n.revision,roundno,'NORMAL',lim,1,lim,'FIXED','SENT',valid_until);

  for c in select * from private.dispatch_candidates_v2(n.id, lim) loop
    d := c.detail;
    insert into public.opportunity_deliveries(worker_account_id,worker_profile_id,need_id,
        need_revision,dispatch_round_id,match_score,score_components,reason_codes,status,expires_at)
      values (c.uid,c.pid,n.id,n.revision,roundid,(d->>'score')::numeric,
        coalesce(d->'scoreComponents','{}'::jsonb) || jsonb_build_object(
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
        p_payload => jsonb_build_object('needRevision',n.revision,'reasonCodes',d->'reasonCodes','remainingSlots',remaining),
        p_expires_at => valid_until);
    end if;
  end loop;
  perform set_config('uskoci.dispatch_notified', (used + inserted)::text, true);
  more := inserted >= lim;

  if inserted = 0 then
    update public.dispatch_rounds set status = 'STOPPED', stop_reason = 'NO_ELIGIBLE_CANDIDATES' where id = roundid;
  end if;
  if not more then
    -- The publication of this revision has reached everybody it was for. A separate STOPPED marker (never SENT, so expiry
    -- and closing never rewrite it) tells enqueue_dispatch that a later re-queue of this revision is not a new publication.
    insert into public.dispatch_rounds(need_id,need_revision,round_no,urgency,batch_size,target_responses,candidate_limit_used,
        budget_source,status,stop_reason,deadline_at)
      values (n.id,n.revision,roundno+1,'NORMAL',1,1,1,'FIXED','STOPPED','DISTRIBUTION_COMPLETE',statement_timestamp());
  end if;
  return jsonb_build_object(
    'status', case when more then 'SENT' else 'COMPLETE' end,
    'reason', case when more then null else 'DISTRIBUTION_COMPLETE' end,
    'round', roundno, 'inserted', inserted, 'chunkLimit', lim,
    'deadlineAt', case when more then statement_timestamp() else null end,
    'selectedSlots', selected, 'remainingSlots', remaining, 'validUntil', valid_until, 'authoritative', true);
end;
$function$;
CREATE OR REPLACE FUNCTION private.dispatch_tick(p_batch integer DEFAULT 25, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  claimed uuid[]; r record; candidate record; res jsonb;
  tick_started timestamptz := clock_timestamp(); tick_budget numeric := 40; deferred integer := 0;
  processed integer := 0; sent integer := 0; stopped integer := 0; failed integer := 0;
  reason text; next_at timestamptz;
begin
  if p_batch is null or p_batch < 1 or p_batch > 200 then p_batch := 25; end if;

  -- Dopuna 10 t.10-12: a profile change no longer re-queues earlier publications (ZA MENE shows them; no retroactive push).
  -- Ticks may run back to back (sub-minute cron): one tick at a time, a tick that finds another running ends at once.
  if not pg_try_advisory_xact_lock(hashtextextended('uskoci:dispatch_tick',0)) then
    return jsonb_build_object('status','BUSY','processed',0);
  end if;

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
        -- A full technical chunk: the rest of the same publication is due at once (no business wait).
        next_at := coalesce((res->>'deadlineAt')::timestamptz, p_at);
        update private.dispatch_schedule
           set next_run_at = next_at, locked_until = null, attempts = 0,
               last_status = 'SENT', last_reason = null, updated_at = statement_timestamp()
         where need_id = r.need_id;

      elsif reason in ('DISTRIBUTION_COMPLETE','NEED_NOT_OPEN','REMAINING_SEARCH_CLOSED','SEARCH_WINDOW_CLOSED') then
        stopped := stopped + 1;
        delete from private.dispatch_schedule where need_id = r.need_id;

      else
        -- TAXONOMY_PENDING: the task is not yet bound to its service; it is checked again with a growing pause (up to 6 h).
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
                            'deferred',deferred);
end;
$function$;
CREATE OR REPLACE FUNCTION private.enqueue_dispatch(p_need_id uuid, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Dopuna 10 t.10: a publication is distributed once. When its revision already reached everybody (DISTRIBUTION_COMPLETE),
  -- a later re-queue (a cancelled Dogovor, a reopened search, a status change) is not a new publication and adds nothing.
  insert into private.dispatch_schedule (need_id, next_run_at)
  select p_need_id, p_at
   where not exists (select 1 from public.dispatch_rounds r join public.needs n on n.id = r.need_id and n.revision = r.need_revision
                      where r.need_id = p_need_id and r.stop_reason = 'DISTRIBUTION_COMPLETE')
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
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status and new.status <> 'ACTIVE' then
    -- Dopuna 10 t.8: places filled (ACTIVE) do not cut a running distribution short; leaving the open lifecycle does.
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
  return jsonb_build_object('saved',true,'idempotentReplay',false,'location',private.worker_location_document(p.id));
end;
$function$;
drop trigger taxonomy_signed_worker_bound_requeue_v1 on private.work_taxonomy_worker_bindings_v1;
drop function private.dispatch_remote_wave_v1b(uuid,jsonb,jsonb,text,integer,integer,integer,integer,integer,integer,integer,integer);
drop function private.remote_wave_candidates_v1b(uuid,integer,integer);
drop function private.candidate_profile_ids_v1b(uuid,integer,integer);
drop function private.candidate_profile_ids(uuid,integer);
drop function private.worker_notify_room_v1b(uuid,integer);
drop function private.dispatch_config_v1b(jsonb);
drop function private.candidate_budget(boolean,integer,jsonb);
drop function private.requeue_changed_worker_profiles_v1(timestamp with time zone);
drop function private.requeue_open_needs_for_worker_v5(uuid);
update private.marketplace_config set value = jsonb_build_object('owner','Dopuna 10 2026-12-10: all relevant at once','validMinutes',1440,
  'workerNotifyPerTransaction',1000,'tickBudgetSeconds',40), updated_at = statement_timestamp() where key = 'match_v1_dispatch';
delete from private.marketplace_config where key in ('dispatch_normal','dispatch_urgent','match_v1_profile_requeue');
commit;
