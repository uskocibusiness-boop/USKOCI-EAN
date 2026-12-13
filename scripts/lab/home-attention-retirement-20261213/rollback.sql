-- Restore the exact LAB preimage after review; not a routine bootstrap.
-- Body md5 before retirement: f3bc12de53c96fb50f011350c6cb9c9d.
begin;
CREATE OR REPLACE FUNCTION public.rpc_home_attention()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
  v_restricted boolean;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  -- Match the restrictive direct-read fence, including its denial for a closed account.
  -- Definer is required for own applications on non-public tasks, just like the existing readers.
  -- Never accept a caller-supplied account, and never grant private-schema access to the client.
  if not public.rpc_storage_account_open() then
    raise exception 'ACCOUNT_NOT_OPEN' using errcode = '42501';
  end if;
  v_restricted := private.closure_account_restricted(v_uid);

  with own_needs as materialized (
    select n.id, n.title, n.status, n.created_at,
      greatest(1, n.required_slots) - greatest(0, least(greatest(1, n.required_slots), public.covered_slots(n))) as remaining,
      -- PKG-035: attention means an application the owner can currently select, not history.
      public.selectable_application_count(n)::bigint as application_count
    from public.needs n where n.requester_account_id = v_uid
      and n.status not in ('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')
  ), own_applications as materialized (
    select r.id, r.need_id, n.title, r.submitted_at,
      private.my_application_state(r.status, r.submitted_against_need_revision, n.revision, n.status,
        exists(select 1 from public.agreements a where a.selected_response_id = r.id and a.status <> 'CANCELLED')) as state
    from public.marketplace_responses r join public.needs n on n.id = r.need_id
    where r.worker_account_id = v_uid and r.status <> 'DRAFT'
  ), flagged_applications as (
    select o.*, state = 'STALE_REVIEW_REQUIRED' as requires_stale_review,
      state in ('STALE_REVIEW_REQUIRED','SELECTED') as attention_required
    from own_applications o
  ), own_agreements as materialized (
    select a.id, a.need_id, n.title, a.created_at, a.requester_account_id,
      coalesce(ae.state, a.status) as state, ae.problem_opened_at is not null as problem_opened
    from public.agreements a
    join public.agreement_versions av on av.agreement_id = a.id and av.version = a.current_version
    join public.needs n on n.id = a.need_id
    join public.app_profiles rp on rp.id = a.requester_profile_id
    join public.app_profiles wp on wp.id = a.worker_profile_id
    left join public.agreement_execution ae on ae.agreement_id = a.id
    where v_uid in (a.requester_account_id, a.worker_account_id)
      and coalesce(ae.state, a.status) in ('CONFIRMED','AWAITING_REQUESTER')
  ), rating_due as materialized (
    -- EX-04 S3 (RC-03): the finished Dogovori that wait for MY rating, by the answer of rpc_get_my_agreement_review(...).eligible, in one bounded pass.
    select a.id from public.agreements a
      join public.agreement_execution ae on ae.agreement_id = a.id and ae.state = 'COMPLETED'
    where v_uid in (a.requester_account_id, a.worker_account_id) and a.status = 'COMPLETED' and not v_restricted
      and statement_timestamp()<private.agreement_review_deadline_v1(a.id)
      and not exists (select 1 from private.agreement_reviews rv where rv.agreement_id = a.id and rv.reviewer_account_id = v_uid)
  ), attention as materialized (
    select 1 as priority, 'AGREEMENT_CONFIRM_COMPLETION'::text as reason,
      a.id as subject_id, a.need_id as task_id, a.id as agreement_id, null::uuid as application_id,
      a.title as task_title, null::bigint as application_count, a.created_at as sort_at
    from own_agreements a where a.state = 'AWAITING_REQUESTER' and a.requester_account_id = v_uid
    union all
    select 2, 'AGREEMENT_OPEN_PROBLEM', a.id, a.need_id, a.id, null::uuid, a.title, null::bigint, a.created_at
    from own_agreements a where a.problem_opened
    union all
    select 3, case when a.state = 'STALE_REVIEW_REQUIRED' or a.requires_stale_review
        then 'APPLICATION_STALE' else 'APPLICATION_ATTENTION' end,
      a.id, a.need_id, null::uuid, a.id, a.title, null::bigint, a.submitted_at
    from flagged_applications a
    where a.state in ('SUBMITTED','VIEWED','SHORTLISTED','STALE_REVIEW_REQUIRED')
      and (a.state = 'STALE_REVIEW_REQUIRED' or a.requires_stale_review or a.attention_required)
    union all
    select 4, 'TASK_APPLICATIONS', n.id, n.id, null::uuid, null::uuid, n.title, n.application_count, n.created_at
    from own_needs n where n.status <> 'DRAFT' and n.remaining > 0 and n.application_count > 0
  ), preview as (
    select * from attention
    order by priority, sort_at desc nulls last,
      case when priority = 3 then subject_id end asc,
      case when priority <> 3 then subject_id end desc
    limit 3
  ), totals as (
    select (select count(*) from attention) as attention_count,
      (select count(*) from own_agreements) as agreement_count,
      (select count(*) from own_needs) as need_count,
      (select count(*) from own_applications where state in
        ('SUBMITTED','VIEWED','SHORTLISTED','STALE_REVIEW_REQUIRED')) as application_count,
      (select count(*) from rating_due) as ratings_due,
      (select case when count(*) = 1 then (array_agg(id))[1] end from rating_due) as rating_due_agreement_id
  )
  select jsonb_build_object(
    'schemaVersion', 1,
    'asOf', statement_timestamp(),
    'items', (select coalesce(jsonb_agg(jsonb_build_object(
      'reason', reason, 'subjectId', subject_id, 'taskId', task_id,
      'agreementId', agreement_id, 'applicationId', application_id,
      'taskTitle', task_title, 'applicationCount', application_count, 'sortAt', sort_at
    ) order by priority, sort_at desc nulls last,
      case when priority = 3 then subject_id end asc,
      case when priority <> 3 then subject_id end desc), '[]'::jsonb) from preview),
    'counts', jsonb_build_object(
      'attention', t.attention_count, 'attentionMore', greatest(0, t.attention_count - 3),
      'activeAgreements', t.agreement_count, 'agreementsMore', greatest(0, t.agreement_count - 2),
      'ownActiveTasks', t.need_count, 'activeApplications', t.application_count,
      'activities', t.need_count + t.application_count,
      'activitiesMore', greatest(0, t.need_count + t.application_count - 5)),
    'ratings', jsonb_build_object('due', t.ratings_due, 'dueAgreementId', t.rating_due_agreement_id)
  ) into v_result from totals t;
  return v_result;
end
$function$;
revoke all on function public.rpc_home_attention() from public;
grant execute on function public.rpc_home_attention() to postgres, authenticated, service_role;
commit;


