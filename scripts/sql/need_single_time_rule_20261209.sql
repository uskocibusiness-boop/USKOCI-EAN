-- 09.12.2026 — Dopuna 7 t. 2–7 (vlasnik): jedan vremenski sistem zadatka.
-- * need_search_time_admitted_v1 više ne gleda zaseban rok za prijave: potragu zatvara samo vreme zadatka (fiksni termin,
--   danas/sutra/ove nedelje ili izričit kraj); fleksibilan zadatak bez kraja ne ističe sam.
-- * expire_lifecycle koristi to jedno pravilo: zadatak bez izabranih ističe; delimično ili potpuno popunjen dobija zatvorenu
--   preostalu potragu (i ACTIVE, pa kasnije otkazivanje jednog Dogovora ne vraća zastareli zadatak na mapu); Dogovori ostaju
--   netaknuti; vlasnik dobija jedno obaveštenje NEED_SEARCH_ENDED (samo ako su mesta preostala ili je zadatak istekao).
-- * rpc_reopen_remaining_search već odbija ponovno otvaranje posle isteka vremena (REMAINING_SEARCH_REOPEN_WINDOW_CLOSED),
--   a ručno zatvorenu potragu važećeg zadatka i dalje dozvoljava.
-- Edge uskoci-ai-interview (Dopuna 7) više ne predlaže niti pita rok za prijave.
BEGIN;
DO $pre$ BEGIN
 IF md5(pg_get_functiondef('private.need_search_time_admitted_v1(uuid,timestamp with time zone)'::regprocedure)) IS DISTINCT FROM 'e72b25a26bc41c79bdd5b194844c8950'
  OR md5(pg_get_functiondef('private.expire_lifecycle(timestamp with time zone)'::regprocedure)) IS DISTINCT FROM '9072af07dd132fb2c23ebb4687826709'
  OR md5(pg_get_functiondef('private.category_of_event(text)'::regprocedure)) IS DISTINCT FROM 'ef2598041723d925df1f602d7ceeeeb2'
 THEN RAISE EXCEPTION 'TIME_RULE_PREIMAGE_MISMATCH'; END IF;
END $pre$;
DO $cpre$ BEGIN
 IF (SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conname='user_activity_events_event_type_check' AND conrelid='public.user_activity_events'::regclass) IS DISTINCT FROM 'CHECK (((event_type = ANY (ARRAY[''OPPORTUNITY_AVAILABLE''::text, ''RESPONSE_RECEIVED''::text, ''RESPONSE_UPDATED''::text, ''RESPONSE_VIEWED''::text, ''RESPONSE_SHORTLISTED''::text, ''RESPONSE_SELECTED''::text, ''RESPONSE_NOT_SELECTED''::text, ''RESPONSE_STALE''::text, ''RESPONSE_WITHDRAWN''::text, ''RESPONSE_EXPIRED''::text, ''NEED_REVISED''::text, ''NEED_CANCELLED''::text, ''AGREEMENT_VERSION_CHANGED''::text, ''AGREEMENT_CHANGE_PROPOSED''::text, ''AGREEMENT_CHANGE_REJECTED''::text, ''EXECUTION_STATE_CHANGED''::text, ''COMPLETION_REQUIRED''::text, ''MESSAGE_RECEIVED''::text, ''PRIVATE_ACCESS_GRANTED''::text, ''RECOVERY_OPENED''::text, ''REVIEW_RECEIVED''::text, ''CLARIFICATION_CREATED''::text, ''CLARIFICATION_ANSWERED''::text])) OR (event_type = ''AGREEMENT_CANCELLED''::text)))'
 THEN RAISE EXCEPTION 'TIME_RULE_CONSTRAINT_PREIMAGE_MISMATCH'; END IF;
END $cpre$;
CREATE OR REPLACE FUNCTION private.need_search_time_admitted_v1(p_need_id uuid, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs%rowtype;
  execution_end timestamptz;
begin
  if p_need_id is null or p_at is null or not isfinite(p_at) then return false; end if;
  select * into n from public.needs where id=p_need_id;
  if not found then return false; end if;
  -- Dopuna 7 (owner): there is no separate application deadline; the task's own time is the only search window.
  if n.starts_at is not null and not isfinite(n.starts_at) then return false; end if;
  if n.ends_at is not null then
    if not isfinite(n.ends_at) or n.ends_at <= p_at then return false; end if;
    if n.starts_at is not null and n.starts_at >= n.ends_at then return false; end if;
  end if;
  if n.schedule_kind='FIXED_WINDOW' then
    execution_end := coalesce(n.ends_at,n.starts_at);
    return execution_end is not null and isfinite(execution_end) and p_at < execution_end;
  elsif n.schedule_kind in ('TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE') then
    -- A specified completion deadline wins over a derived publication-period end.
    execution_end := coalesce(n.ends_at,private.relative_schedule_end_v5(n.schedule_kind,n.published_at,n.task_timezone));
    return execution_end is not null and isfinite(execution_end) and p_at < execution_end;
  elsif n.schedule_kind in ('FLEXIBLE','REMOTE_ANYTIME') then
    -- An explicit generic end is honoured above. A start alone is NOT an invented end.
    return true;
  end if;
  -- Unrecognised time semantics cannot license automatic matching.
  return false;
end
$function$;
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
      and not private.need_search_time_admitted_v1(n.id, p_at)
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
       and not private.need_search_time_admitted_v1(x.id, p_at)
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
      and not private.need_search_time_admitted_v1(n.id, p_at)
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
CREATE OR REPLACE FUNCTION private.category_of_event(p_event_type text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case
    when p_event_type = 'OPPORTUNITY_AVAILABLE' then 'opportunities'
    when p_event_type like 'RESPONSE\_%'
      or p_event_type in ('NEED_REVISED','NEED_CANCELLED','NEED_SEARCH_ENDED','CLARIFICATION_CREATED','CLARIFICATION_ANSWERED') then 'responses'
    when p_event_type like 'AGREEMENT\_%'
      or p_event_type in ('MESSAGE_RECEIVED','PRIVATE_ACCESS_GRANTED','REVIEW_RECEIVED') then 'dogovor'
    when p_event_type in ('EXECUTION_STATE_CHANGED','COMPLETION_REQUIRED') then 'execution'
    when p_event_type = 'RECOVERY_OPENED' then 'recovery'
    else 'account'
  end;
$function$;
ALTER TABLE public.user_activity_events DROP CONSTRAINT user_activity_events_event_type_check, ADD CONSTRAINT user_activity_events_event_type_check CHECK (((event_type = ANY (ARRAY['OPPORTUNITY_AVAILABLE'::text, 'RESPONSE_RECEIVED'::text, 'RESPONSE_UPDATED'::text, 'RESPONSE_VIEWED'::text, 'RESPONSE_SHORTLISTED'::text, 'RESPONSE_SELECTED'::text, 'RESPONSE_NOT_SELECTED'::text, 'RESPONSE_STALE'::text, 'RESPONSE_WITHDRAWN'::text, 'RESPONSE_EXPIRED'::text, 'NEED_REVISED'::text, 'NEED_CANCELLED'::text, 'AGREEMENT_VERSION_CHANGED'::text, 'AGREEMENT_CHANGE_PROPOSED'::text, 'AGREEMENT_CHANGE_REJECTED'::text, 'EXECUTION_STATE_CHANGED'::text, 'COMPLETION_REQUIRED'::text, 'MESSAGE_RECEIVED'::text, 'PRIVATE_ACCESS_GRANTED'::text, 'RECOVERY_OPENED'::text, 'REVIEW_RECEIVED'::text, 'CLARIFICATION_CREATED'::text, 'CLARIFICATION_ANSWERED'::text, 'NEED_SEARCH_ENDED'::text])) OR (event_type = 'AGREEMENT_CANCELLED'::text)));
DO $post$ BEGIN
 IF md5(pg_get_functiondef('private.need_search_time_admitted_v1(uuid,timestamp with time zone)'::regprocedure)) IS DISTINCT FROM '5cfa041717314e65a073530aa19fda77'
  OR md5(pg_get_functiondef('private.expire_lifecycle(timestamp with time zone)'::regprocedure)) IS DISTINCT FROM 'd4f00f5b9a50a6a934308a5bd770fffd'
  OR md5(pg_get_functiondef('private.category_of_event(text)'::regprocedure)) IS DISTINCT FROM '7fd036dc48f42c2bdbd05f0595789bc4'
 THEN RAISE EXCEPTION 'TIME_RULE_POSTIMAGE_MISMATCH'; END IF;
END $post$;
DO $cpost$ BEGIN
 IF (SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conname='user_activity_events_event_type_check' AND conrelid='public.user_activity_events'::regclass) IS DISTINCT FROM 'CHECK (((event_type = ANY (ARRAY[''OPPORTUNITY_AVAILABLE''::text, ''RESPONSE_RECEIVED''::text, ''RESPONSE_UPDATED''::text, ''RESPONSE_VIEWED''::text, ''RESPONSE_SHORTLISTED''::text, ''RESPONSE_SELECTED''::text, ''RESPONSE_NOT_SELECTED''::text, ''RESPONSE_STALE''::text, ''RESPONSE_WITHDRAWN''::text, ''RESPONSE_EXPIRED''::text, ''NEED_REVISED''::text, ''NEED_CANCELLED''::text, ''AGREEMENT_VERSION_CHANGED''::text, ''AGREEMENT_CHANGE_PROPOSED''::text, ''AGREEMENT_CHANGE_REJECTED''::text, ''EXECUTION_STATE_CHANGED''::text, ''COMPLETION_REQUIRED''::text, ''MESSAGE_RECEIVED''::text, ''PRIVATE_ACCESS_GRANTED''::text, ''RECOVERY_OPENED''::text, ''REVIEW_RECEIVED''::text, ''CLARIFICATION_CREATED''::text, ''CLARIFICATION_ANSWERED''::text, ''NEED_SEARCH_ENDED''::text])) OR (event_type = ''AGREEMENT_CANCELLED''::text)))'
 THEN RAISE EXCEPTION 'TIME_RULE_CONSTRAINT_POSTIMAGE_MISMATCH'; END IF;
END $cpost$;
COMMIT;
