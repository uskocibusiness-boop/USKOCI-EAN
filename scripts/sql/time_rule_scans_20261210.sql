-- Dopuna 9 t.21: the scans over many tasks (profile requeue on every tick, a worker's requeue, expiry) read the one time
-- rule from the row columns (need_time_open_v1, inlined) instead of one function call and task re-read per row. Same rule:
-- need_search_time_admitted_v1 returns exactly need_time_open_v1 of the task's own columns.
begin;
do $g$ begin if md5(pg_get_functiondef('private.requeue_changed_worker_profiles_v1(timestamp with time zone)'::regprocedure)) is distinct from 'deaec126e21ff52dee8416edc0b16489' then raise exception 'TS_PREIMAGE_CHANGED private.requeue_changed_worker_profiles_v1(timestamp with time zone)'; end if; end $g$;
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
do $g$ begin if md5(pg_get_functiondef('private.requeue_open_needs_for_worker_v5(uuid)'::regprocedure)) is distinct from 'd9b1d8839fc859afecbc3f06af3ce5c0' then raise exception 'TS_PREIMAGE_CHANGED private.requeue_open_needs_for_worker_v5(uuid)'; end if; end $g$;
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
do $g$ begin if md5(pg_get_functiondef('private.expire_lifecycle(timestamp with time zone)'::regprocedure)) is distinct from 'd4f00f5b9a50a6a934308a5bd770fffd' then raise exception 'TS_PREIMAGE_CHANGED private.expire_lifecycle(timestamp with time zone)'; end if; end $g$;
CREATE OR REPLACE FUNCTION private.expire_lifecycle(p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  d integer := 0;
  rr integer := 0;
  av integer := 0;
  ur integer := 0;
  ne integer := 0;
  re integer := 0;
  nd integer := 0;
  dq integer := 0;
  changed integer := 0;
  locked_needs uuid[];
  closed_needs uuid[];
  closed_need uuid;
  sc integer := 0;
  expired_ids uuid[];
  owner_need public.needs%rowtype;
begin
  perform set_config('uskoci.need_lifecycle', 'EXPIRE', true);

  -- Parent fencing also covers expired waves/deliveries on still-open Needs.
  -- Skip busy parents; their unchanged due rows remain eligible for a later tick.
  select coalesce(array_agg(locked.id), '{}'::uuid[]) into locked_needs
  from (
    select n.id from public.needs n
    where (
      n.status in ('PUBLISHED','SELECTION')
      -- Dopuna 7 (owner): one time rule — the task's own time (fixed window, relative day/week or an explicit end);
      -- a flexible task without an end never expires on its own. No separate application deadline.
      and not public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,p_at)
      and not exists (select 1 from public.need_selections s
        where s.need_id = n.id and s.status = 'SELECTED')
    ) or exists (
      select 1 from public.opportunity_deliveries o where o.need_id = n.id
        and o.status in ('READY','SEEN')
        and o.expires_at is not null and o.expires_at <= p_at
    ) or exists (
      select 1 from public.dispatch_rounds r where r.need_id = n.id
        and r.status = 'SENT'
        and r.deadline_at is not null and r.deadline_at <= p_at
    )
    order by n.id
    for update of n skip locked
  ) locked;

  with expired_needs as (
    update public.needs x
       set status = 'EXPIRED', urgent = false
     where x.id = any(locked_needs)
       and x.status in ('PUBLISHED','SELECTION')
       and not public.need_time_open_v1(x.schedule_kind,x.starts_at,x.ends_at,x.published_at,x.task_timezone,p_at)
       and not exists (
         select 1 from public.need_selections s
          where s.need_id = x.id and s.status = 'SELECTED'
    )
    returning x.id, x.revision
  ), expired_responses as (
    update public.marketplace_responses r
       set status = 'EXPIRED', selected_at = null
      from expired_needs i
     where r.need_id = i.id
       and r.status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE')
    returning r.id
  ), expired_notifications as (
    update public.notification_deliveries d
       set state = 'EXPIRED'
      from public.user_activity_events e
     where d.event_id = e.id
       and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE')
       and (
         (e.entity_type = 'NEED' and exists (
           select 1 from expired_needs i where i.id = e.entity_id
         ))
         or (e.entity_type = 'RESPONSE' and exists (
           select 1
             from public.marketplace_responses r
             join expired_needs i on i.id = r.need_id
            where r.id = e.entity_id
         ))
       )
    returning d.id
  ), stopped_rounds as (
    update public.dispatch_rounds r
       set status = 'STOPPED', stop_reason = 'NEED_EXPIRED'
      from expired_needs i
     where r.need_id = i.id and r.status in ('PLANNED','SENT')
    returning r.need_id
  ), expired_opportunities as (
    update public.opportunity_deliveries o set status = 'EXPIRED'
      from expired_needs i
     where o.need_id = i.id and o.status in ('READY','SEEN')
    returning o.need_id
  ), dequeued as (
    delete from private.dispatch_schedule s
     using expired_needs i where s.need_id = i.id
    returning s.need_id
  )
  select
    (select count(*)::integer from expired_needs),
    (select count(*)::integer from expired_responses),
    (select count(*)::integer from expired_notifications),
    (select count(*)::integer from stopped_rounds),
    (select count(*)::integer from expired_opportunities),
    (select count(*)::integer from dequeued),
    (select coalesce(array_agg(id), '{}'::uuid[]) from expired_needs)
  into ne, re, nd, rr, d, dq, expired_ids;

  update public.opportunity_deliveries
     set status = 'EXPIRED'
   where need_id = any(locked_needs)
     and status in ('READY','SEEN')
     and expires_at is not null and expires_at <= p_at;
  get diagnostics changed = row_count;
  d := d + changed;

  update public.dispatch_rounds
     set status = 'EXPIRED'
   where need_id = any(locked_needs)
     and status = 'SENT'
     and deadline_at is not null and deadline_at <= p_at;
  get diagnostics changed = row_count;
  rr := rr + changed;

  av := 0; -- Persistent owner intent has no automatic expiration.

  ur := 0; -- Urgency is retired; historical rows are preserved.

  -- ROOT MASTER t. 50/66 (09.12.2026): a partially filled task whose application window or time has passed has no
  -- remaining search, yet it is neither expired (it has selected people) nor complete (seats remain), so it stayed
  -- open forever. Record it with the existing close mechanism (system close: no account, no reason), end what a manual
  -- close ends, then let the existing completion rule decide against the selected people.
  perform set_config('uskoci.need_lifecycle', 'CLOSE_REMAINING_SEARCH', true);
  select coalesce(array_agg(c.id), '{}'::uuid[]) into closed_needs
  from (
    select n.id from public.needs n
    -- ACTIVE too: a full task whose time passed gets its search closed, so a later cancellation of one Dogovor
    -- reopens the seat only in the counts, never on the map (Dopuna 7 t. 5). Dogovori themselves are untouched.
    where n.status in ('PUBLISHED','SELECTION','ACTIVE') and n.remaining_search_closed_at is null
      and not public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,p_at)
      and exists (select 1 from public.need_selections s where s.need_id = n.id and s.status = 'SELECTED')
    order by n.id
    for update of n skip locked
  ) c;
  update public.needs set remaining_search_closed_at = p_at where id = any(closed_needs);
  update public.marketplace_responses set status = 'EXPIRED', selected_at = null
   where need_id = any(closed_needs)
     and status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE','STALE_REVIEW_REQUIRED');
  update public.dispatch_rounds set status = 'STOPPED', stop_reason = 'REMAINING_SEARCH_CLOSED'
   where need_id = any(closed_needs) and status in ('PLANNED','SENT');
  update public.opportunity_deliveries set status = 'EXPIRED'
   where need_id = any(closed_needs) and status in ('READY','SEEN');
  delete from private.dispatch_schedule where need_id = any(closed_needs);
  sc := cardinality(closed_needs);
  -- Dopuna 7 t. 3: the owner is told once that the search ended (only where seats were still open).
  foreach closed_need in array closed_needs loop
    select * into owner_need from public.needs where id = closed_need;
    if owner_need.status in ('PUBLISHED','SELECTION') and public.fn_need_covered_slots(closed_need) < owner_need.required_slots then
      perform private.emit_event(owner_need.requester_account_id, 'REQUESTER', 'NEED_SEARCH_ENDED', 'NEED', owner_need.id,
        owner_need.revision, 'Potraga je završena',
        'Termin zadatka „' || left(owner_need.title, 120) || '“ je prošao, pa se preostala mesta više ne nude. Postojeći Dogovori ostaju nepromenjeni.',
        'need-search-ended:' || owner_need.id::text);
    end if;
    perform private.sync_need_completion(closed_need);
  end loop;
  perform set_config('uskoci.need_lifecycle', 'EXPIRE', true);
  foreach closed_need in array expired_ids loop
    select * into owner_need from public.needs where id = closed_need;
    perform private.emit_event(owner_need.requester_account_id, 'REQUESTER', 'NEED_SEARCH_ENDED', 'NEED', owner_need.id,
      owner_need.revision, 'Zadatak je istekao',
      'Termin zadatka „' || left(owner_need.title, 120) || '“ je prošao, pa se više ne nudi izvršiocima. Isti posao možete objaviti kao novi zadatak.',
      'need-search-ended:' || owner_need.id::text);
  end loop;

  return jsonb_build_object(
    'needsExpired', ne,
    'responsesExpired', re,
    'notificationsExpired', nd,
    'schedulesDequeued', dq,
    'deliveriesExpired', d,
    'roundsExpired', rr,
    'availabilityExpired', av,
    'urgencyExpired', ur,
    'remainingSearchClosed', sc
  );
end;
$function$;
commit;
