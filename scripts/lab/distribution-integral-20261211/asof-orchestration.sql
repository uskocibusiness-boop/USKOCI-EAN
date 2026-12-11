-- Existing queue/dispatcher continuation. No profile-change writer enqueues
-- old tasks. Original audience work and deliveries run only in background.
CREATE FUNCTION private.stop_dispatch_publication_v1(p_need_id uuid,p_reason text) RETURNS void
 LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ UPDATE private.dispatch_publications_v1 SET stopped_at=coalesce(stopped_at,clock_timestamp()),
 stop_reason=coalesce(stop_reason,p_reason),task_inputs=NULL WHERE need_id=p_need_id
 AND distribution_completed_at IS NULL $fn$;
REVOKE ALL ON FUNCTION private.stop_dispatch_publication_v1(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.dispatch_cheap_candidate_admitted(nid uuid, pid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists (
    select 1
    from public.needs n
    join public.app_profiles p on p.id = pid
    left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
    where n.id = nid
      and p.kind = 'WORKER'
      and p.profile_status = 'ACTIVE'
      and coalesce(pref.proactive_notifications, true) = true
      -- Factual original membership now owns the publication boundary. A later
      -- current recheck cannot veto a worker merely because the RPC's earlier
      -- statement_timestamp preceded activation before the actual witness.
      and exists(select 1 from private.dispatch_publication_members_v1 m
       where m.need_id=n.id and m.worker_account_id=p.account_id and m.worker_profile_id=p.id)
      -- Final withdrawal is account/task scoped, not publication revision scoped.
      and (select r.status from public.marketplace_responses r
          where r.need_id = n.id and r.worker_account_id = p.account_id and r.status <> 'DRAFT'
          order by r.created_at desc, r.id desc limit 1) is distinct from 'WITHDRAWN'
      -- F20: a committed active or accepted offer already expresses interest in this
      -- exact publication. Account identity (not a possibly replaced profile)
      -- owns the suppression; Discovery/manual application stay unchanged.
      and not exists (
        select 1 from public.marketplace_responses r
        where r.need_id = n.id
          and r.worker_account_id = p.account_id
          and r.submitted_against_need_revision = n.revision
          and r.response_kind = 'OFFER'
          and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
      -- MATCH-V1 (owner 2026-10-07): the ONE shared "Odgovara mi" rule: kind of work + area + time and the existing
      -- hard exceptions (own task, other world, identity, exclusions). Tools, vehicles, experience and the
      -- minimum fee are no longer conditions; licenses were retired by WPP01. The rule takes the ROW columns, never
      -- the bare parameters: a parameter-only call is a one-time filter that would run before the status filter above,
      -- for every draft or suspended profile the candidate loop visits.
      and private.worker_need_match_v1(n.id, p.id)
      and not exists (
        select 1 from public.opportunity_deliveries od
        where od.worker_account_id = p.account_id
          and od.need_id = n.id
          and od.need_revision = n.revision)
  );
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
   where exists(select 1 from private.dispatch_publications_v1 p where p.need_id=p_need_id
    and p.distribution_completed_at is null and p.stopped_at is null)
    and not exists (select 1 from public.dispatch_rounds r join public.needs n on n.id = r.need_id and n.revision = r.need_revision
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

  if new.remaining_search_closed_at is not null then
    perform private.stop_dispatch_publication_v1(new.id,'REMAINING_SEARCH_CLOSED');
    delete from private.dispatch_schedule where need_id=new.id;
    return new;
  end if;
  if new.status in ('PUBLISHED','SELECTION') then
    if tg_op = 'INSERT'
       or old.status is distinct from new.status
       or old.revision is distinct from new.revision then
      if tg_op='INSERT' or (old.status='DRAFT' and new.status='PUBLISHED') then
        perform private.capture_dispatch_publication_v1(new.id);
      end if;
      perform private.enqueue_dispatch(new.id, statement_timestamp());
      -- Durable dispatch_schedule is serviced outside the publication transaction.
    end if;
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status and new.status <> 'ACTIVE' then
    -- Dopuna 10 t.8: places filled (ACTIVE) do not cut a running distribution short; leaving the open lifecycle does.
    perform private.stop_dispatch_publication_v1(new.id,'NEED_'||new.status);
    delete from private.dispatch_schedule where need_id = new.id;
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.dispatch_candidates_v2(nid uuid,p_limit integer)
 RETURNS TABLE(pid uuid,uid uuid,detail jsonb) LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE c record;d jsonb;reasons text[];recorded_delivery uuid;owner_id uuid;revision integer;
BEGIN
 IF p_limit IS NULL OR p_limit<1 THEN RETURN; END IF;
 SELECT n.requester_account_id,n.revision INTO owner_id,revision FROM public.needs n WHERE n.id=nid;
 -- This private owner has exactly one caller, dispatch_next_wave, which holds
 -- the Need lock. Checked markers and emitted deliveries share its transaction;
 -- a crash rolls both back. Failed current relevance is checked once, so a later
 -- profile change neither adds recipients nor keeps rescanning earlier rows.
 FOR c IN SELECT m.worker_profile_id pid,m.worker_account_id uid
  FROM private.dispatch_publication_members_v1 m WHERE m.need_id=nid AND m.delivery_checked_at IS NULL
  ORDER BY m.worker_profile_id LIMIT p_limit LOOP
  SELECT od.id INTO recorded_delivery FROM public.opportunity_deliveries od
   WHERE od.need_id=nid AND od.worker_account_id=c.uid ORDER BY od.id LIMIT 1;
  IF FOUND THEN
   UPDATE private.dispatch_publication_members_v1 SET delivery_checked_at=clock_timestamp(),delivery_outcome='DEDUPLICATED',
    delivery_reason_codes='{}',delivery_id=recorded_delivery WHERE need_id=nid AND worker_account_id=c.uid;
   CONTINUE;
  END IF;
  IF NOT EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=c.pid AND p.account_id=c.uid) THEN
   reasons:=ARRAY['WORKER_PROFILE_NOT_FOUND'];
  ELSE
   d:=private.match_detail(nid,c.pid);
   IF private.dispatch_cheap_candidate_admitted(nid,c.pid) AND coalesce((d->>'dispatchEligible')::boolean,false) THEN
    -- dispatch_next_wave records DELIVERED only after insert+emit succeeds.
    pid:=c.pid;uid:=c.uid;detail:=d;RETURN NEXT;CONTINUE;
   END IF;
   reasons:=ARRAY(SELECT DISTINCT r FROM jsonb_array_elements_text(coalesce(d->'hardBlockers','[]'::jsonb)||coalesce(d->'dispatchBlockers','[]'::jsonb)) r ORDER BY r);
   IF private.safety_pair_blocked(owner_id,c.uid) THEN reasons:=array_append(reasons,'ACCOUNT_BLOCKED');END IF;
   -- Existing push_suppression uses this same reason for active offers and
   -- final withdrawals; preserve that vocabulary instead of inventing one.
   IF (SELECT r.status FROM public.marketplace_responses r WHERE r.need_id=nid AND r.worker_account_id=c.uid AND r.status<>'DRAFT'
      ORDER BY r.created_at DESC,r.id DESC LIMIT 1)='WITHDRAWN'
    OR EXISTS(SELECT 1 FROM public.marketplace_responses r WHERE r.need_id=nid AND r.worker_account_id=c.uid
     AND r.submitted_against_need_revision=revision AND r.response_kind='OFFER' AND r.status IN('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
   THEN reasons:=array_append(reasons,'ALREADY_RESPONDED');END IF;
   IF cardinality(reasons)=0 THEN RAISE EXCEPTION 'DISPATCH_REFUSAL_REASON_UNACCOUNTED';END IF;
  END IF;
  UPDATE private.dispatch_publication_members_v1 SET delivery_checked_at=clock_timestamp(),delivery_outcome='CURRENTLY_REFUSED',
   delivery_reason_codes=reasons WHERE need_id=nid AND worker_account_id=c.uid;
 END LOOP;
END $fn$;

CREATE OR REPLACE FUNCTION private.dispatch_next_wave(nid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; sw jsonb; valid_min integer; budget integer; used integer; lim integer;
  roundid uuid := gen_random_uuid(); roundno integer; inserted integer := 0; c record; d jsonb;
  valid_until timestamptz; selected integer; remaining integer; more boolean; scan jsonb; publication private.dispatch_publications_v1; recorded_delivery uuid;
begin
  -- Dopuna 10 t.7-12 (owner): one publication reaches every relevant worker at once. A call sends one technical chunk (at most
  -- workerNotifyPerTransaction recipients: every notified recipient holds shared-lock-table entries until commit); a full chunk
  -- answers SENT and the task is due again at once; a short chunk finishes the publication (DISTRIBUTION_COMPLETE): later
  -- profile changes never re-notify about it (t.10, ZA MENE shows it). No waves, ceiling, response stop, daily cap or ranking.
  select * into n from public.needs where id = nid for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;
  select * into publication from private.dispatch_publications_v1 where need_id=n.id for update;
  if not found then return jsonb_build_object('status','STOPPED','reason','ORIGINAL_PUBLICATION_WITNESS_MISSING','inserted',0);end if;
  if publication.distribution_completed_at is not null or publication.stopped_at is not null then
    return jsonb_build_object('status','COMPLETE','reason','DISTRIBUTION_COMPLETE','inserted',0,'authoritative',true);
  end if;
  -- t.8: filling the places during the distribution does not cut it short (ACTIVE continues); a withdrawn, expired, cancelled
  -- or closed search does.
  if n.status not in ('PUBLISHED','SELECTION','ACTIVE') then
    perform private.stop_dispatch_publication_v1(n.id,'NEED_NOT_OPEN');
    return jsonb_build_object('status','STOPPED','reason','NEED_NOT_OPEN','inserted',0);
  end if;
  if n.remaining_search_closed_at is not null then
    perform private.stop_dispatch_publication_v1(n.id,'REMAINING_SEARCH_CLOSED');
    return jsonb_build_object('status','STOPPED','reason','REMAINING_SEARCH_CLOSED','inserted',0);
  end if;
  if not public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,clock_timestamp()) then
    perform private.stop_dispatch_publication_v1(n.id,'SEARCH_WINDOW_CLOSED');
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
  scan := private.prepare_dispatch_audience_chunk_v1(n.id,lim);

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
      on conflict do nothing returning id into recorded_delivery;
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
      update private.dispatch_publication_members_v1 set delivery_checked_at=clock_timestamp(),delivery_outcome='DELIVERED',
        delivery_reason_codes=array(select jsonb_array_elements_text(coalesce(d->'reasonCodes','[]'::jsonb))),delivery_id=recorded_delivery
        where need_id=n.id and worker_account_id=c.uid;
    else
      select od.id into recorded_delivery from public.opportunity_deliveries od where od.need_id=n.id and od.worker_account_id=c.uid
        order by od.id limit 1;
      if not found then raise exception 'DISPATCH_DELIVERY_CONFLICT_UNEXPLAINED';end if;
      update private.dispatch_publication_members_v1 set delivery_checked_at=clock_timestamp(),delivery_outcome='DEDUPLICATED',
        delivery_reason_codes='{}',delivery_id=recorded_delivery where need_id=n.id and worker_account_id=c.uid;
    end if;
  end loop;
  perform set_config('uskoci.dispatch_notified', (used + inserted)::text, true);
  more := coalesce((scan->>'more')::boolean,false) or exists(
    select 1 from private.dispatch_publication_members_v1 m where m.need_id=n.id and m.delivery_checked_at is null);

  if inserted = 0 then
    update public.dispatch_rounds set status = 'STOPPED', stop_reason =
      case when more then 'NO_CURRENT_RECIPIENTS_IN_TECHNICAL_CHUNK' else 'NO_ELIGIBLE_CANDIDATES' end where id = roundid;
  end if;
  if not more then
    update private.dispatch_publications_v1 set distribution_completed_at=clock_timestamp() where need_id=n.id;
    -- The publication of this revision has reached everybody it was for. A separate STOPPED marker (never SENT, so expiry
    -- and closing never rewrite it) tells enqueue_dispatch that a later re-queue of this revision is not a new publication.
    insert into public.dispatch_rounds(need_id,need_revision,round_no,urgency,batch_size,target_responses,candidate_limit_used,
        budget_source,status,stop_reason,deadline_at)
      values (n.id,n.revision,roundno+1,'NORMAL',1,1,1,'FIXED','STOPPED','DISTRIBUTION_COMPLETE',statement_timestamp());
  end if;
  return jsonb_build_object(
    'status', case when more then 'SENT' else 'COMPLETE' end,
    'reason', case when more then null else 'DISTRIBUTION_COMPLETE' end,
    'round', roundno, 'inserted', inserted, 'chunkLimit', lim,'audienceScan',scan,
    'deadlineAt', case when more then statement_timestamp() else null end,
    'selectedSlots', selected, 'remainingSlots', remaining, 'validUntil', valid_until, 'authoritative', true);
end;
$function$;
-- Closure's guarded early return remains the original owner's first branch.
-- Explict remaining-search closure now also terminates pending factual work.
DROP TRIGGER needs_enqueue_dispatch ON public.needs;
CREATE TRIGGER needs_enqueue_dispatch AFTER INSERT OR UPDATE OF status,revision,remaining_search_closed_at ON public.needs
 FOR EACH ROW EXECUTE FUNCTION private.enqueue_on_need_change();
