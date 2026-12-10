-- 09.12.2026 — ROOT MASTER t. 50/66: delimično popunjen zadatak kome je prošao rok za prijave (ili vreme) više nema
-- preostalu pretragu, ali nije ni istekao (ima izabrane ljude) ni završen (mesta preostaju), pa je zauvek ostajao otvoren
-- (DEV: 5 mesta, 2 popunjena, rok 14.11., svi Dogovori završeni, i dalje SELECTION). expire_lifecycle ga sada zatvara
-- postojećim mehanizmom zatvaranja preostale pretrage (sistemski: bez naloga i razloga), završava ono što i ručno zatvaranje
-- (prijave na čekanju, talasi, isporuke, raspored) i poziva postojeći sync_need_completion. Vlasnik može ponovo otvoriti
-- pretragu novim rokom (rpc_reopen_remaining_search).
BEGIN;
DO $pre$ BEGIN
 IF md5(pg_get_functiondef('private.expire_lifecycle(timestamp with time zone)'::regprocedure)) IS DISTINCT FROM '2dd88c4a8c1b19f078e8809debb68949' THEN RAISE EXCEPTION 'EXPIRE_LIFECYCLE_PREIMAGE_MISMATCH'; END IF;
END $pre$;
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
begin
  perform set_config('uskoci.need_lifecycle', 'EXPIRE', true);

  -- Parent fencing also covers expired waves/deliveries on still-open Needs.
  -- Skip busy parents; their unchanged due rows remain eligible for a later tick.
  select coalesce(array_agg(locked.id), '{}'::uuid[]) into locked_needs
  from (
    select n.id from public.needs n
    where (
      n.status in ('PUBLISHED','SELECTION')
      and (
        (n.response_deadline is not null and n.response_deadline <= p_at)
        -- PKG-028b: a fixed-time task is over once its time has passed, with or without a deadline.
        or (n.schedule_kind = 'FIXED_WINDOW' and coalesce(n.ends_at, n.starts_at) <= p_at)
        -- PKG-029b: "danas", "sutra" and "ove nedelje" end with their day, counted from publication.
        or (n.schedule_kind in ('TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE')
            and private.relative_schedule_end_v5(n.schedule_kind, n.published_at, n.task_timezone) <= p_at)
      )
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
       and (
         (x.response_deadline is not null and x.response_deadline <= p_at)
         or (x.schedule_kind = 'FIXED_WINDOW' and coalesce(x.ends_at, x.starts_at) <= p_at)
         or (x.schedule_kind in ('TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE')
             and private.relative_schedule_end_v5(x.schedule_kind, x.published_at, x.task_timezone) <= p_at)
       )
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
    (select count(*)::integer from dequeued)
  into ne, re, nd, rr, d, dq;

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
    where n.status in ('PUBLISHED','SELECTION') and n.remaining_search_closed_at is null
      and (
        (n.response_deadline is not null and n.response_deadline <= p_at)
        or (n.schedule_kind = 'FIXED_WINDOW' and coalesce(n.ends_at, n.starts_at) <= p_at)
        or (n.schedule_kind in ('TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE')
            and private.relative_schedule_end_v5(n.schedule_kind, n.published_at, n.task_timezone) <= p_at)
      )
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
  foreach closed_need in array closed_needs loop
    perform private.sync_need_completion(closed_need);
  end loop;
  sc := cardinality(closed_needs);
  perform set_config('uskoci.need_lifecycle', 'EXPIRE', true);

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
DO $post$ BEGIN
 IF md5(pg_get_functiondef('private.expire_lifecycle(timestamp with time zone)'::regprocedure)) IS DISTINCT FROM '9072af07dd132fb2c23ebb4687826709' THEN RAISE EXCEPTION 'EXPIRE_LIFECYCLE_POSTIMAGE_MISMATCH'; END IF;
END $post$;
COMMIT;
