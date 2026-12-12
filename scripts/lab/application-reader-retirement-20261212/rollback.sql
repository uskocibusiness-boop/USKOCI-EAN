-- Reinstates the exact preimage only if the obsolete reader is absent.
-- Invoke solely to reverse the SQL-008 LAB retirement; do not use in clean installs.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
DO $preflight$ BEGIN
  IF current_database() <> 'postgres' OR current_user <> 'postgres'
    OR to_regprocedure('public.rpc_list_my_applications()') IS NOT NULL
    OR to_regprocedure('public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)') IS NULL
  THEN RAISE EXCEPTION 'APPLICATION_READER_ROLLBACK_PREFLIGHT_FAILED'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION public.rpc_list_my_applications()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_result jsonb;
begin
  if v_actor is null then
    raise exception using errcode='42501', message='AUTH_REQUIRED';
  end if;

  with own_rows as (
    select
      r.id as application_id,
      r.need_id,
      n.revision as current_need_revision,
      r.submitted_against_need_revision,
      r.current_version,
      r.status as raw_response_status,
      r.price_rsd,
      r.price_basis as application_price_basis,
      snap.pricing_mode as application_price_mode,
      snap.execution_scope,
      r.covered_slots,
      r.scope_note,
      r.submitted_at,
      n.title,
      n.description,
      n.status as raw_need_status,
      n.approximate_city,
      n.approximate_area,
      n.starts_at,
      (
        select a.id
          from public.agreements a
         where a.selected_response_id = r.id
         order by a.created_at desc, a.id desc
         limit 1
      ) as agreement_id
    from public.marketplace_responses r
    join public.needs n on n.id = r.need_id
    left join private.response_application_snapshots snap on snap.response_id=r.id and snap.response_version=r.current_version
    where r.worker_account_id = v_actor
      and r.status <> 'DRAFT'
  ), state_rows as (
    select
      o.*,
      case
        -- PKG-029b (deep read 7.49): an application whose Agreement was cancelled is no longer chosen.
        when (o.agreement_id is not null and not exists (select 1 from public.agreements ag
                where ag.id = o.agreement_id and ag.status = 'CANCELLED'))
             or o.raw_response_status = 'SELECTED'
          then 'SELECTED'
        when o.raw_response_status = 'WITHDRAWN'
          then 'WITHDRAWN'
        when (o.application_price_basis is null and o.raw_response_status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') and o.raw_need_status in ('PUBLISHED','SELECTION'))
             or o.raw_response_status in ('STALE','STALE_REVIEW_REQUIRED')
             or o.submitted_against_need_revision is distinct from o.current_need_revision
          then 'STALE_REVIEW_REQUIRED'
        when o.raw_response_status in ('NOT_SELECTED','EXPIRED')
             or o.raw_need_status not in ('PUBLISHED','SELECTION')
          then 'CLOSED'
        when o.raw_response_status = 'VIEWED'
          then 'VIEWED'
        when o.raw_response_status = 'SHORTLISTED'
          then 'SHORTLISTED'
        when o.raw_response_status in ('SUBMITTED','DELIVERED')
          then 'SUBMITTED'
        else 'CLOSED'
      end as application_state
    from own_rows o
  ), mapped as (
    select st.*, (st.application_state = 'STALE_REVIEW_REQUIRED'
        or (st.application_state = 'SELECTED' and exists (select 1 from public.agreements a
          left join public.agreement_execution ae on ae.agreement_id = a.id
          where a.id = st.agreement_id and a.status in ('CONFIRMED','SUPERSEDED')
            and coalesce(ae.state, a.status) in ('CONFIRMED','AWAITING_REQUESTER')))) as attention_required
    from state_rows st
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'applicationId', m.application_id,
        'needId', m.need_id,
        'needRevision', m.current_need_revision,
        'submittedNeedRevision', m.submitted_against_need_revision,
        'version', m.current_version,
        'state', m.application_state,
        'title', m.title,
        'description', m.description,
        'approximateCity', nullif(btrim(m.approximate_city), ''),
        'approximateArea', nullif(btrim(m.approximate_area), ''),
        'startsAt', m.starts_at,
        'priceRsd', m.price_rsd,
        'applicationPriceBasis', m.application_price_basis,
        'applicationPriceMode', m.application_price_mode,
        'executionScope', m.execution_scope,
        'currency', 'RSD',
        'priceReviewRequired', m.application_price_basis is null and m.application_state='STALE_REVIEW_REQUIRED',
        'coveredSlots', m.covered_slots,
        'scopeNote', coalesce(m.scope_note, ''),
        'agreementId', m.agreement_id,
        'requiresStaleReview', m.application_state = 'STALE_REVIEW_REQUIRED',
        'attentionRequired', m.attention_required,
        'canWithdraw',
          m.application_state in ('SUBMITTED','VIEWED','SHORTLISTED')
          and m.raw_response_status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
          and m.submitted_against_need_revision = m.current_need_revision
          and m.raw_need_status in ('PUBLISHED','SELECTION')
          and m.agreement_id is null,
        'submittedAt', m.submitted_at
      )
      order by
        case
          when m.attention_required then 0
          when m.application_state in ('SUBMITTED','VIEWED','SHORTLISTED') then 1
          else 2
        end,
        m.submitted_at desc nulls last,
        m.application_id
    ),
    '[]'::jsonb
  )
  into v_result
  from mapped m;

  -- CAL01: boolean only, behind the existing owner-scoped reader; no foreign agreement details.
  select coalesce(jsonb_agg(item || jsonb_build_object('calendarConflict',
    private.application_calendar_conflict_v1((item->>'applicationId')::uuid)) order by ord), '[]'::jsonb)
  into v_result from jsonb_array_elements(v_result) with ordinality as entries(item,ord);

  return v_result;
end;
$function$;
REVOKE ALL ON FUNCTION public.rpc_list_my_applications() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_list_my_applications() TO postgres, authenticated, service_role;
DO $postflight$ BEGIN
  IF (SELECT md5(p.prosrc) FROM pg_proc p
      WHERE p.oid='public.rpc_list_my_applications()'::regprocedure)
     IS DISTINCT FROM 'c1c90413bc9ca4ed5cf229baced962de'
  THEN RAISE EXCEPTION 'APPLICATION_READER_ROLLBACK_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
NOTIFY pgrst, 'reload schema';
COMMIT;
