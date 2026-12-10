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
$function$
