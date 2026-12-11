-- SOURCE-ONLY CANDIDATE. Compose with the final R10 whole-schema source rebaseline before promotion.
-- Removes unused numeric worker ranking and stops writing new scores; keeps admission,
-- safety, calendar, user push consent, stable-keyset dispatch, and deduplication.
-- This is the single dispatch writer for score retirement and direct notification
-- copy. The earlier copy-only writer targeted the old preimage and inserted score
-- columns; its preimage hash cannot qualify this combined definition.
-- The existing score columns and row values remain for a function-level rollback.
-- A separate, later data-disposition decision is required before DROP COLUMN.
DO $source_only$ BEGIN RAISE EXCEPTION 'MATCH_SCORE_RETIREMENT_SOURCE_ONLY_R10_REBASELINE_REQUIRED'; END $source_only$;
BEGIN;

-- The writer below omits both columns; the current defaults must fill new rows.
-- The captured R10 projection does not include defaults, so fail closed on live
-- catalogue drift before replacing either function.
DO $pre$ BEGIN
  IF (SELECT count(*) FROM pg_catalog.pg_attribute a
      JOIN pg_catalog.pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
      WHERE a.attrelid='public.opportunity_deliveries'::regclass AND NOT a.attisdropped
        AND (a.attname='match_score' AND pg_catalog.format_type(a.atttypid,a.atttypmod)='numeric(6,2)'
          AND a.attnotnull AND pg_catalog.pg_get_expr(d.adbin,d.adrelid)='0'
        OR a.attname='score_components' AND pg_catalog.format_type(a.atttypid,a.atttypmod)='jsonb'
          AND a.attnotnull AND pg_catalog.pg_get_expr(d.adbin,d.adrelid)='''{}''::jsonb')) <> 2
  THEN RAISE EXCEPTION 'MATCH_SCORE_DEFAULT_PREIMAGE_DRIFT'; END IF;
  IF (SELECT pg_catalog.md5(p.prosrc) FROM pg_catalog.pg_proc p
      WHERE p.oid='private.match_detail_without_calendar(uuid,uuid)'::regprocedure
        AND pg_catalog.pg_get_userbyid(p.proowner)='postgres'
        AND p.proacl::text='{postgres=X/postgres}' AND p.prosecdef AND p.provolatile='s'
        AND p.proconfig=ARRAY['search_path=pg_catalog']) IS DISTINCT FROM '702c72a94ba546662829910f628ff7bf'
  THEN RAISE EXCEPTION 'MATCH_SCORE_DETAIL_PREIMAGE_DRIFT'; END IF;
  IF (SELECT pg_catalog.md5(p.prosrc) FROM pg_catalog.pg_proc p
      WHERE p.oid='private.dispatch_next_wave(uuid)'::regprocedure
        AND pg_catalog.pg_get_userbyid(p.proowner)='postgres'
        AND p.proacl::text='{postgres=X/postgres}' AND p.prosecdef AND p.provolatile='v'
        AND p.proconfig=ARRAY['search_path=pg_catalog']) IS DISTINCT FROM 'd8ec398f7ec8008b8b10c61fcaa5b4a6'
  THEN RAISE EXCEPTION 'MATCH_SCORE_DISPATCH_PREIMAGE_DRIFT'; END IF;
END $pre$;

CREATE OR REPLACE FUNCTION private.match_detail_without_calendar(nid uuid, pid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; pref public.worker_match_preferences;
  hard text[] := '{}'; disp text[] := '{}'; reasons text[] := '{}';
  tz text; local_day date; fit jsonb; tier integer;
  svc boolean; sched boolean; dist numeric; radiusok boolean;
  effective_radius numeric; v_match_scope text;
begin
  select * into n from public.needs where id = nid;
  if not found then
    return jsonb_build_object('responseAllowed',false,'dispatchEligible',false,
      'hardBlockers',jsonb_build_array('NEED_NOT_FOUND'));
  end if;
  select * into p from public.app_profiles where id = pid and kind = 'WORKER';
  if not found then
    return jsonb_build_object('responseAllowed',false,'dispatchEligible',false,
      'hardBlockers',jsonb_build_array('WORKER_PROFILE_NOT_FOUND'));
  end if;
  select * into pref from public.worker_match_preferences where worker_profile_id = pid;

  tz := coalesce(nullif(pref.timezone,''), 'Europe/Belgrade');
  local_day := case when n.starts_at is not null then (n.starts_at at time zone tz)::date end;

  fit := private.worker_need_fit_v1(nid,pid,false);
  svc := coalesce((fit->>'service')::boolean,false);
  v_match_scope:=coalesce(fit->>'matchingScope',CASE WHEN n.execution_location_mode='REMOTE' THEN 'REMOTE' ELSE 'ON_SITE' END);
  tier := (fit->>'timeTier')::integer;
  sched := tier is not null;
  effective_radius := (fit->>'effectiveRadiusKm')::numeric;
  dist := (fit->>'distanceKm')::numeric;
  radiusok := coalesce((fit->>'area')::boolean,false);

  if p.profile_status <> 'ACTIVE' then hard := array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;
  if n.requester_account_id = p.account_id then hard := array_append(hard,'OWN_NEED'); end if;
  if coalesce(fit->'hard','[]'::jsonb) ? 'ACCOUNT_BLOCKED'
    then hard := array_append(hard,'ACCOUNT_BLOCKED'); end if;
  -- The same world is a hard boundary for manual applications as well as proactive matching.
  if not private.accounts_same_world(n.requester_account_id,p.account_id)
    then hard := array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not private.identity_admitted(p.account_id)
    then hard := array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  -- V2 exclusions are part of the service path (scope fit).

  if not coalesce(pref.proactive_notifications,true) then disp := array_append(disp,'PROACTIVE_NOTIFICATIONS_PAUSED'); end if;
  if not svc then disp := array_append(disp,'SERVICE_NOT_IN_WORK_PROFILE'); end if;
  if not sched then disp := array_append(disp,'OUTSIDE_AVAILABILITY'); end if;
  if not radiusok then disp := array_append(disp,'OUTSIDE_PREFERRED_RADIUS'); end if;

  if svc then reasons := array_append(reasons,'SERVICE_MATCH'); end if;
  if sched then reasons := array_append(reasons,'SCHEDULE_MATCH'); end if;
  if radiusok then
    reasons := array_append(reasons, case when v_match_scope='REMOTE'
                 then 'REMOTE_LOCATION_NOT_REQUIRED' else 'START_PROXIMITY_MATCH' end);
  end if;

  return jsonb_build_object(
    'workerAccountId', p.account_id,
    'workerProfileId', p.id,
    'responseAllowed', cardinality(hard) = 0,
    'dispatchEligible', cardinality(hard) = 0 and cardinality(disp) = 0
      and coalesce((fit->>'matches')::boolean,false),
    'hardBlockers', to_jsonb(hard),
    'dispatchBlockers', to_jsonb(disp),
    'reasonCodes', to_jsonb(reasons),
    'distanceToStartKm', dist,
    'effectiveRadiusKm', effective_radius,
    'taskLocationMode', n.execution_location_mode,
    'matchingExecutionScopes',coalesce(fit->'matchingExecutionScopes','[]'::jsonb),
    'matchingScope',fit->>'matchingScope',
    'distanceSource', case when dist is null then null else 'GEODESIC' end,
    'routingProvider', null,
    'liveStateDate', local_day,
    'timeTier', tier
  );
end;
$function$;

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
  -- One publication reaches every relevant worker at once, in technical chunks.
  select * into n from public.needs where id = nid for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;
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
        need_revision,dispatch_round_id,reason_codes,status,expires_at)
      values (c.uid,c.pid,n.id,n.revision,roundid,
        array(select jsonb_array_elements_text(d->'reasonCodes')), 'READY', valid_until)
      on conflict do nothing;
    if found then
      inserted := inserted + 1;
      perform private.emit_event(
        p_recipient => c.uid, p_role => 'WORKER',
        p_event_type => 'OPPORTUNITY_AVAILABLE',
        p_entity_type => 'NEED', p_entity_id => n.id, p_entity_version => n.revision,
        p_title => 'Pojavio se novi zadatak za Vas',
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

DO $post$ BEGIN
  IF (SELECT pg_catalog.md5(p.prosrc) FROM pg_catalog.pg_proc p
      WHERE p.oid='private.match_detail_without_calendar(uuid,uuid)'::regprocedure
        AND p.proacl::text='{postgres=X/postgres}' AND p.prosecdef AND p.provolatile='s')
      IS DISTINCT FROM '0a71464a3fcd29b5f0e8480e09268b54'
  THEN RAISE EXCEPTION 'MATCH_SCORE_DETAIL_POSTIMAGE_DRIFT'; END IF;
  IF (SELECT pg_catalog.md5(p.prosrc) FROM pg_catalog.pg_proc p
      WHERE p.oid='private.dispatch_next_wave(uuid)'::regprocedure
        AND p.proacl::text='{postgres=X/postgres}' AND p.prosecdef AND p.provolatile='v')
      IS DISTINCT FROM '51ed7a3a9d3973e0dcd6a7cfcd7e7492'
  THEN RAISE EXCEPTION 'MATCH_SCORE_DISPATCH_POSTIMAGE_DRIFT'; END IF;
END $post$;

COMMIT;
