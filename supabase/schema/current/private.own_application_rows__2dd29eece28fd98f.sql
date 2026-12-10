CREATE OR REPLACE FUNCTION private.own_application_rows(p_account uuid)
 RETURNS TABLE(application_id uuid, sort_at timestamp with time zone, need_id uuid, current_need_revision integer, submitted_against_need_revision integer, current_version integer, raw_response_status text, price_rsd integer, covered_slots integer, scope_note text, submitted_at timestamp with time zone, title text, description text, raw_need_status text, approximate_city text, approximate_area text, starts_at timestamp with time zone, ends_at timestamp with time zone, schedule_kind text, execution_location_mode text, task_timezone text, price_mode text, price_basis text, required_slots integer, agreement_id uuid, application_state text, application_rank integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- EX-04 S2 (B10): the ONE builder of "my applications". Every column of rpc_list_my_applications() and of the page, plus the facts of the task that the card needs
  -- (full term, execution mode, price mode and basis, people), the one state function, the one rank. The page and the counts read it, so a count can never differ from the list.
  select r.id, coalesce(r.submitted_at, r.created_at), r.need_id, n.revision, r.submitted_against_need_revision, r.current_version, r.status,
         r.price_rsd, r.covered_slots, r.scope_note, r.submitted_at,
         n.title, n.description, n.status, n.approximate_city, n.approximate_area, n.starts_at, n.ends_at, n.schedule_kind, n.execution_location_mode, n.task_timezone,
         n.mode, n.price_basis, n.required_slots,
         ag.id, st.state,
         case when (st.state = 'STALE_REVIEW_REQUIRED'
        or (st.state = 'SELECTED' and exists (select 1 from public.agreements a
          left join public.agreement_execution ae on ae.agreement_id = a.id
          where a.id = ag.id and a.status in ('CONFIRMED','SUPERSEDED')
            and coalesce(ae.state, a.status) in ('CONFIRMED','AWAITING_REQUESTER')))) then 0 when st.state in ('SUBMITTED','VIEWED','SHORTLISTED') then 1 else 2 end
  from public.marketplace_responses r
  join public.needs n on n.id = r.need_id
  left join lateral (select a.id from public.agreements a where a.selected_response_id = r.id order by a.created_at desc, a.id desc limit 1) ag on true
  cross join lateral (select private.my_application_state(
    case when r.price_basis is null and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
      and n.status in ('PUBLISHED','SELECTION') then 'STALE_REVIEW_REQUIRED' else r.status end,
    r.submitted_against_need_revision, n.revision, n.status,
    ag.id is not null and not exists (select 1 from public.agreements x where x.id = ag.id and x.status = 'CANCELLED')) as state) st
  where r.worker_account_id = p_account and r.status <> 'DRAFT'
$function$
