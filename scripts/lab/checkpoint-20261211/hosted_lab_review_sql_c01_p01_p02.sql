BEGIN;

SET LOCAL statement_timeout='30s';

SET LOCAL lock_timeout='5s';

DO $lab$ BEGIN IF current_user <> 'postgres' OR
    current_database() <> 'postgres' OR
    NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') OR
    EXISTS (SELECT 1 FROM auth.users) OR
    EXISTS (SELECT 1 FROM storage.objects) OR
    EXISTS (SELECT 1 FROM cron.job WHERE active) OR
    EXISTS (SELECT 1 FROM net.http_request_queue) OR
    private.closure_binding_v5() IS NOT NULL OR
    private.closure_erasure_binding_v5() IS NOT NULL OR
    private.data_export_policy_binding() IS NOT NULL OR
    private.closure_source_digest_v5() IS DISTINCT FROM 'a0135c6a1683f09fa4ab840010813d69c7773e131480cdd9eb368f7995ea1a75' OR
    private.closure_erasure_program_digest_v5() IS DISTINCT FROM '673509805dcdb42392d729f96ba5be6fffe2e25b2534227cf8846555a3e9db59' OR
    private.closure_schema_digest_v5_139() IS DISTINCT FROM '6ea37972d4590caf1c06b3a3fffd48e9e9dafcb1756ac18f6fd272e9c7b53a2a' OR
    md5((SELECT p.prosrc FROM pg_proc p WHERE p.oid='public.rpc_list_need_candidates(uuid)'::regprocedure)) IS DISTINCT FROM 'de1129b349092b267043ad98c174369e' OR
    md5((SELECT p.prosrc FROM pg_proc p WHERE p.oid='public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid)'::regprocedure)) IS DISTINCT FROM 'bf81b442d060cf12281add487c5b6a18' OR
    md5((SELECT p.prosrc FROM pg_proc p WHERE p.oid='private.push_suppression(public.notification_deliveries)'::regprocedure)) IS DISTINCT FROM '7db451ec7743d79272d764d74737f0bf' OR
    md5((SELECT p.prosrc FROM pg_proc p WHERE p.oid='public.rpc_claim_push_transport(text)'::regprocedure)) IS DISTINCT FROM '60d39927470ef866f7757212ea1ddfe1' THEN RAISE EXCEPTION 'LAB_REVIEW_SQL_WRONG_TARGET_OR_PREIMAGE'; END IF; END $lab$;

DO $preimage$ DECLARE f record; BEGIN
 FOR f IN SELECT * FROM (VALUES
 ('public.rpc_list_need_candidates(uuid)','de1129b349092b267043ad98c174369e'),
 ('public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid)','bf81b442d060cf12281add487c5b6a18')) v(signature,body_md5) LOOP
  IF NOT EXISTS (SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(f.signature) AND md5(p.prosrc)=f.body_md5
   AND p.prosecdef AND p.provolatile='s' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
   AND pg_get_userbyid(p.proowner)='postgres'
   AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}')
  THEN RAISE EXCEPTION 'CANDIDATE_EVIDENCE_PREIMAGE_DRIFT: %',f.signature; END IF;
 END LOOP;
END $preimage$;

CREATE OR REPLACE FUNCTION public.rpc_list_need_candidates(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_need public.needs;
  v_selected_slots integer := 0;
  v_remaining_slots integer := 0;
  v_result jsonb;
begin
  if v_actor is null then
    raise exception using errcode='42501', message='AUTH_REQUIRED';
  end if;
  if p_need_id is null then
    raise exception using errcode='22023', message='NEED_ID_REQUIRED';
  end if;

  select n.* into v_need
  from public.needs n
  where n.id = p_need_id;

  if not found then
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;
  if v_need.requester_account_id <> v_actor then
    raise exception using errcode='42501', message='NOT_REQUESTER';
  end if;

  select coalesce(sum(s.covered_slots),0)::integer
  into v_selected_slots
  from public.need_selections s
  where s.need_id = p_need_id
    and s.status = 'SELECTED';

  v_remaining_slots := greatest(coalesce(v_need.required_slots,1) - v_selected_slots, 0);

  with candidate_rows as (
    select
      r.id as response_id,
      r.worker_profile_id,
      r.worker_account_id,
      r.status as raw_response_status,
      r.current_version,
      r.submitted_against_need_revision,
      r.submitted_at,
      v.need_revision as version_need_revision,
      v.content_hash,
      v.price_rsd,
      v.price_basis as application_price_basis,
      v.covered_slots,
      v.proposed_start_at,
      v.proposed_end_at,
      v.scope_note,
      snap.pricing_mode as application_price_mode,
      snap.provider_capacity,
      snap.provider_capacity_category_id,
      snap.provider_capacity_revision,
      snap.execution_scope,
      public.rpc_get_public_profile(r.worker_profile_id) as public_profile,
      exists(
        select 1
        from public.agreements a
        where a.selected_response_id = r.id
      ) as has_agreement
    from public.marketplace_responses r
    left join public.marketplace_response_versions v
      on v.response_id = r.id
     and v.version = r.current_version
    left join private.response_application_snapshots snap
      on snap.response_id = r.id
     and snap.response_version = r.current_version
    where r.need_id = p_need_id
      and r.status <> 'DRAFT'
      -- A blocked pair (either direction) is absent from the requester's candidates.
      and not private.safety_pair_blocked(v_actor, r.worker_account_id)
  ), classified as (
    select
      c.*,
      states.candidate_state,
      CASE WHEN states.candidate_state<>'SELECTABLE' THEN false
        WHEN (private.taxonomy_need_mixed_declared_v2(v_need.id) OR (v_need.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(v_need.id,'REMOTE'))) THEN NOT coalesce(c.execution_scope=ANY(
          private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        WHEN c.execution_scope IS NOT NULL THEN c.execution_scope IS DISTINCT FROM (CASE WHEN v_need.execution_location_mode='REMOTE' THEN 'REMOTE'
          WHEN v_need.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
          OR NOT coalesce(c.execution_scope=ANY(private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        ELSE false END AS execution_scope_review_required
    from candidate_rows c
    join private.need_candidate_states_v5(p_need_id) states on states.response_id=c.response_id
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'responseId', c.response_id,
        'workerProfileId', c.worker_profile_id,
        'needRevision', v_need.revision,
        'responseNeedRevision', c.version_need_revision,
        'version', c.current_version,
        'contentHash', c.content_hash,
        'providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,
        'executionScope', c.execution_scope,
        'executionScopeReviewRequired', c.execution_scope_review_required,
        'state', c.candidate_state,
        'canSelect', c.candidate_state = 'SELECTABLE' and not c.execution_scope_review_required and coalesce(c.provider_capacity IN ('PRIVATE','BUSINESS') and c.provider_capacity_revision>0 and c.provider_capacity_category_id=v_need.category_id,false) and coalesce(c.application_price_basis = (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),false),
          'priceReviewRequired', c.application_price_basis is distinct from (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
        'priceRsd', c.price_rsd,
          'applicationPriceBasis', c.application_price_basis,
          'applicationPriceMode', c.application_price_mode,
          'currency', 'RSD',
        'coveredSlots', c.covered_slots,
        'remainingSlots', v_remaining_slots,
        'proposedStartAt', c.proposed_start_at,
        'proposedEndAt', c.proposed_end_at,
        'scopeNote', coalesce(c.scope_note,''),
        'publicProfile', c.public_profile
      )
      order by c.submitted_at asc nulls last, c.response_id
    ),
    '[]'::jsonb
  )
  into v_result
  from classified c;

  -- CAL01: boolean only, behind the existing owner-scoped reader; no foreign agreement details.
  select coalesce(jsonb_agg(item || jsonb_build_object('calendarConflict',
    private.application_calendar_conflict_v1((item->>'responseId')::uuid)) order by ord), '[]'::jsonb)
  into v_result from jsonb_array_elements(v_result) with ordinality as entries(item,ord);
  select coalesce(jsonb_agg(item || case when item->>'calendarConflict'='true' then '{"canSelect":false}'::jsonb else '{}'::jsonb end order by ord),'[]'::jsonb)
  into v_result from jsonb_array_elements(v_result) with ordinality as entries(item,ord);

  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_list_need_candidates_page(p_need_id uuid, p_limit integer DEFAULT 30, p_after_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_need public.needs;
  v_selected_slots integer := 0;
  v_remaining_slots integer := 0;
  v_items jsonb;
  v_has_more boolean;
  v_total bigint;
begin
  if v_actor is null then
    raise exception using errcode='42501', message='AUTH_REQUIRED';
  end if;
  if p_need_id is null then
    raise exception using errcode='22023', message='NEED_ID_REQUIRED';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 100 or (p_after_at is null) <> (p_after_id is null) then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;

  select n.* into v_need
  from public.needs n
  where n.id = p_need_id;

  if not found then
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;
  if v_need.requester_account_id <> v_actor then
    raise exception using errcode='42501', message='NOT_REQUESTER';
  end if;

  select coalesce(sum(s.covered_slots),0)::integer
  into v_selected_slots
  from public.need_selections s
  where s.need_id = p_need_id
    and s.status = 'SELECTED';

  v_remaining_slots := greatest(coalesce(v_need.required_slots,1) - v_selected_slots, 0);

  -- EX-04 S4 (A11). The same candidate document rpc_list_need_candidates returns, in its order (submission, then id), one keyset page at a time. The keys of the whole set are read
  -- with only the blocked-pair check; the state and public profile are computed for the candidates of THIS page only, so the work of a page does not grow with the task's applications.
  with keys as materialized (
    select r.id as response_id, coalesce(r.submitted_at, r.created_at) as sort_at
    from public.marketplace_responses r
    where r.need_id = p_need_id
      and r.status <> 'DRAFT'
      -- A blocked pair (either direction) is absent before paging: keyset cursor and total stay consistent.
      and not private.safety_pair_blocked(v_actor, r.worker_account_id)
  ), page as materialized (
    select k.response_id, k.sort_at
    from keys k
    where p_after_at is null or (k.sort_at, k.response_id) > (p_after_at, p_after_id)
    order by k.sort_at, k.response_id
    limit p_limit + 1
  ), shown as materialized (
    select pg.response_id, pg.sort_at
    from page pg
    order by pg.sort_at, pg.response_id
    limit p_limit
  ), candidate_rows as (
    select
      r.id as response_id,
      sh.sort_at,
      r.worker_profile_id,
      r.worker_account_id,
      r.current_version,
      v.need_revision as version_need_revision,
      v.content_hash,
      v.price_rsd,
      v.price_basis as application_price_basis,
      v.covered_slots,
      v.proposed_start_at,
      v.proposed_end_at,
      v.scope_note,
      snap.pricing_mode as application_price_mode,
      snap.provider_capacity,
      snap.provider_capacity_category_id,
      snap.provider_capacity_revision,
      snap.execution_scope
    from shown sh
    join public.marketplace_responses r on r.id = sh.response_id
    left join public.marketplace_response_versions v
      on v.response_id = r.id
     and v.version = r.current_version
    left join private.response_application_snapshots snap
      on snap.response_id = r.id
     and snap.response_version = r.current_version
  ), classified as (
    select
      c.*,
      states.candidate_state,
      CASE WHEN states.candidate_state<>'SELECTABLE' THEN false
        WHEN (private.taxonomy_need_mixed_declared_v2(v_need.id) OR (v_need.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(v_need.id,'REMOTE'))) THEN NOT coalesce(c.execution_scope=ANY(
          private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        WHEN c.execution_scope IS NOT NULL THEN c.execution_scope IS DISTINCT FROM (CASE WHEN v_need.execution_location_mode='REMOTE' THEN 'REMOTE'
          WHEN v_need.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
          OR NOT coalesce(c.execution_scope=ANY(private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        ELSE false END AS execution_scope_review_required
    from candidate_rows c
    join private.need_candidate_states_v5(p_need_id, (select array_agg(sh.response_id) from shown sh)) states on states.response_id = c.response_id
  )
  select
    (select coalesce(
      jsonb_agg(
        jsonb_build_object(
          'responseId', c.response_id,
          'workerProfileId', c.worker_profile_id,
          'needRevision', v_need.revision,
          'responseNeedRevision', c.version_need_revision,
          'version', c.current_version,
          'contentHash', c.content_hash,
        'providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,
          'executionScope', c.execution_scope,
          'executionScopeReviewRequired', c.execution_scope_review_required,
          'state', c.candidate_state,
          'canSelect', c.candidate_state = 'SELECTABLE' and not c.execution_scope_review_required and coalesce(c.provider_capacity IN ('PRIVATE','BUSINESS') and c.provider_capacity_revision>0 and c.provider_capacity_category_id=v_need.category_id,false) and coalesce(c.application_price_basis = (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),false),
          'priceReviewRequired', c.application_price_basis is distinct from (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
          'priceRsd', c.price_rsd,
          'applicationPriceBasis', c.application_price_basis,
          'applicationPriceMode', c.application_price_mode,
          'currency', 'RSD',
          'coveredSlots', c.covered_slots,
          'remainingSlots', v_remaining_slots,
          'proposedStartAt', c.proposed_start_at,
          'proposedEndAt', c.proposed_end_at,
          'scopeNote', coalesce(c.scope_note,''),
          'publicProfile', public.rpc_get_public_profile(c.worker_profile_id),
          'sortAt', c.sort_at
        )
        order by c.sort_at, c.response_id
      ),
      '[]'::jsonb) from classified c),
    (select count(*) from page) > p_limit,
    -- The total rides with the first page; a later page does not pay for it again.
    case when p_after_at is null then (select count(*) from keys) end
  into v_items, v_has_more, v_total;

  -- CAL01: boolean only, behind the existing owner-scoped reader; no foreign agreement details.
  select coalesce(jsonb_agg(item || jsonb_build_object('calendarConflict',
    private.application_calendar_conflict_v1((item->>'responseId')::uuid)) order by ord), '[]'::jsonb)
  into v_items from jsonb_array_elements(v_items) with ordinality as entries(item,ord);
  select coalesce(jsonb_agg(item || case when item->>'calendarConflict'='true' then '{"canSelect":false}'::jsonb else '{}'::jsonb end order by ord),'[]'::jsonb)
  into v_items from jsonb_array_elements(v_items) with ordinality as entries(item,ord);

  return jsonb_build_object(
    'items', v_items,
    'hasMore', v_has_more,
    'counts', case when p_after_at is null then jsonb_build_object('total', v_total) end,
    'asOf', statement_timestamp());
end
$function$;

DO $postimage$ DECLARE f record; BEGIN
 FOR f IN SELECT * FROM (VALUES
 ('public.rpc_list_need_candidates(uuid)','b52cad31f917bacd60b156c09fb32bf8'),
 ('public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid)','31fda0d5d8a777c65e924ee50cd01ade')) v(signature,body_md5) LOOP
  IF NOT EXISTS (SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(f.signature) AND md5(p.prosrc)=f.body_md5
   AND p.prosecdef AND p.provolatile='s' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
   AND pg_get_userbyid(p.proowner)='postgres'
   AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}')
  THEN RAISE EXCEPTION 'CANDIDATE_EVIDENCE_POSTIMAGE_DRIFT: %',f.signature; END IF;
 END LOOP;
END $postimage$;

DO $preimage$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc p
    WHERE p.oid='private.push_suppression(public.notification_deliveries)'::regprocedure
      AND md5(p.prosrc)='7db451ec7743d79272d764d74737f0bf'
      AND p.prosecdef AND p.provolatile='v'
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND pg_get_userbyid(p.proowner)='postgres'
      AND p.proacl::text='{postgres=X/postgres}')
  THEN RAISE EXCEPTION 'PUSH_BLOCK_RECHECK_PREIMAGE_DRIFT'; END IF;
END $preimage$;

CREATE OR REPLACE FUNCTION private.push_suppression(p_delivery notification_deliveries)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  e public.user_activity_events%rowtype;
begin
  if p_delivery.channel<>'PUSH' or p_delivery.state in ('SUPPRESSED','EXPIRED','READ','DELIVERED','FAILED_FINAL') then
    return 'DELIVERY_CLOSED';
  end if;
  if p_delivery.expires_at<=clock_timestamp() then
    return 'EXPIRED';
  end if;
  select * into e from public.user_activity_events where id=p_delivery.event_id;
  if not found or e.recipient_user_id<>p_delivery.recipient_user_id or e.recipient_role<>p_delivery.recipient_role then
    return 'EVENT_UNAVAILABLE';
  end if;

  -- Recheck blocks under the same pair lock used by account-block writes.
  if private.safety_event_blocked(e) then
    return 'ACCOUNT_BLOCKED';
  end if;

  -- O-30 (owner, 06.12.2026): no push for what the person has already seen in the app. A read event (opened in the list or
  -- its message displayed) is suppressed at first claim and again right before SEND_STARTED.
  if e.read_at is not null then
    return 'ALREADY_SEEN';
  end if;

  -- F20: the event's immutable Need revision is the notification identity.
  -- Recheck before both first claim and SEND_STARTED. A later Need edit must not reinterpret an
  -- older event, and an opportunity status alone cannot prove a manual offer.
  if e.event_type='OPPORTUNITY_AVAILABLE' and e.entity_type='NEED'
     and e.recipient_role='WORKER' and exists (
       select 1 from public.marketplace_responses r
       where r.need_id=e.entity_id
         and r.worker_account_id=e.recipient_user_id
         and r.submitted_against_need_revision=e.entity_version
         and r.response_kind='OFFER'
         and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')) then
    return 'ALREADY_RESPONDED';
  end if;

  -- Match the authoritative rpc_submit_response final-withdrawal rule.
  if e.event_type='OPPORTUNITY_AVAILABLE' and e.entity_type='NEED'
     and e.recipient_role='WORKER' and
     (select r.status from public.marketplace_responses r
          where r.need_id = e.entity_id and r.worker_account_id = e.recipient_user_id and r.status <> 'DRAFT'
          order by r.created_at desc, r.id desc limit 1) = 'WITHDRAWN' then
    return 'ALREADY_RESPONDED';
  end if;

  -- WI-34: the same effective preference as emission and the settings screen (a missing row is push OFF;
  -- equal quiet-hour bounds are no window).
  return private.push_preference_suppression_v1(p_delivery.recipient_user_id, p_delivery.recipient_role, e.event_type, clock_timestamp());
end $function$;

DO $postimage$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc p
    WHERE p.oid='private.push_suppression(public.notification_deliveries)'::regprocedure
      AND md5(p.prosrc)='8404411a7c856627ece2c28f5b3cc350'
      AND p.prosecdef AND p.provolatile='v'
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND pg_get_userbyid(p.proowner)='postgres'
      AND p.proacl::text='{postgres=X/postgres}')
  THEN RAISE EXCEPTION 'PUSH_BLOCK_RECHECK_POSTIMAGE_DRIFT'; END IF;
END $postimage$;

DO $preimage$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc p
    WHERE p.oid='public.rpc_claim_push_transport(text)'::regprocedure
      AND md5(p.prosrc)='60d39927470ef866f7757212ea1ddfe1'
      AND p.prosecdef AND p.provolatile='v'
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND pg_get_userbyid(p.proowner)='postgres'
      AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}')
  THEN RAISE EXCEPTION 'PUSH_WINDOW_PREIMAGE_DRIFT'; END IF;
END $preimage$;

CREATE OR REPLACE FUNCTION public.rpc_claim_push_transport(p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare d public.notification_deliveries%rowtype; a public.notification_push_attempts%rowtype; v_now timestamptz:=clock_timestamp(); why text; dev record; num integer; inspected integer:=0; paused_recipients uuid[]:=array[]::uuid[];
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_kind is null or p_kind not in ('SEND','RECEIPT') then raise exception 'INVALID_PUSH_ACTION' using errcode='22023'; end if;
 -- Cross-isolate dispatch throttle and SKIP LOCKED delivery ownership. No
 -- in-memory limit is mistaken for a project-wide limiter.
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) then return jsonb_build_object('kind','WAIT','retryAfterMs',100); end if;
 if (select count(*) from public.notification_push_attempts where lease_until>v_now)>=6 then return jsonb_build_object('kind','WAIT','retryAfterMs',250); end if;
 if (select count(*) from public.notification_push_attempts where last_claimed_at>v_now-interval '1 second')>=60 then return jsonb_build_object('kind','WAIT','retryAfterMs',1000); end if;
 -- Only the already rate-bounded last second is examined. Limit any one
 -- recipient to four claims/second across devices; receipts count too and
 -- can only defer, never discard, a later send. The global advisory lock
 -- serializes the check plus lease, including other Edge isolates.
 if p_kind='SEND' then
  select coalesce(array_agg(q.recipient_user_id),array[]::uuid[]) into paused_recipients
  from (select d1.recipient_user_id
    from public.notification_push_attempts a1
    join public.notification_deliveries d1 on d1.id=a1.delivery_id
    where a1.last_claimed_at>v_now-interval '1 second'
    group by d1.recipient_user_id having count(*)>=4) q;
 end if;
 for d in select * from public.notification_deliveries x where x.channel='PUSH'
  and (p_kind<>'SEND' or not(x.recipient_user_id=any(paused_recipients))) and not exists(select 1 from public.notification_push_attempts admitted where admitted.delivery_id=x.id and admitted.single_target_admission is not null) and
  ((p_kind='SEND' and x.push_started_at is null and x.state in ('CREATED','QUEUED','FAILED_RETRYABLE') and not exists(select 1 from public.notification_push_attempts z where z.delivery_id=x.id))
   or exists(select 1 from public.notification_push_attempts z where z.delivery_id=x.id and
    ((p_kind='SEND' and z.transport_state in ('PENDING','RETRYABLE','SEND_LEASED','SEND_STARTED')) or (p_kind='RECEIPT' and z.transport_state in ('TICKET_PENDING','RECEIPT_LEASED')))
    and (z.next_attempt_at<=v_now or z.lease_until<=v_now)))
  -- FIFO ordering: historical priority metadata never changes delivery order.
  order by x.created_at,x.id limit 64 for update skip locked loop
  inspected:=inspected+1;
  if d.push_started_at is null and p_kind='SEND' then
   why:=private.push_suppression(d);
   if why is not null then update public.notification_deliveries set state='SUPPRESSED',suppression_reason=why,push_started_at=v_now where id=d.id; continue; end if;
   -- Historical attempts are not reinterpreted or resent by the new transport.
   if exists(select 1 from public.notification_push_attempts where delivery_id=d.id) then continue; end if;
   num:=0;
   for dev in select * from public.notification_push_devices x where x.user_id=d.recipient_user_id and x.active and x.bound_revision=x.revision and private.push_session_valid(x.user_id,x.bound_session_id) and x.platform in ('IOS','ANDROID') order by x.id loop
    num:=num+1;
    insert into public.notification_push_attempts(delivery_id,device_id,attempt_no,outcome,transport_state,device_revision,next_attempt_at)
    values(d.id,dev.id,num,'QUEUED','PENDING',dev.revision,v_now);
   end loop;
   update public.notification_deliveries set push_started_at=v_now,queued_at=v_now,state=case when num=0 then 'SUPPRESSED' else 'QUEUED' end,suppression_reason=case when num=0 then 'NO_ACTIVE_DEVICE' else null end where id=d.id;
  end if;
  -- Losing a worker after begin may have produced a real push. Never resend it.
  update public.notification_push_attempts set transport_state='UNKNOWN',outcome='FATAL',error_code='SEND_OUTCOME_UNKNOWN',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='SEND_STARTED' and lease_until<=v_now;
  update public.notification_push_attempts set transport_state='PENDING',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='SEND_LEASED' and lease_until<=v_now;
  update public.notification_push_attempts set transport_state='TICKET_PENDING',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='RECEIPT_LEASED' and lease_until<=v_now;
  update public.notification_push_attempts set transport_state='UNKNOWN',outcome='FATAL',error_code='RECEIPT_UNAVAILABLE',lease_id=null,lease_until=null where delivery_id=d.id and transport_state='TICKET_PENDING' and ticket_received_at<=v_now-interval '24 hours';
  select * into a from public.notification_push_attempts where delivery_id=d.id and next_attempt_at<=v_now and
   ((p_kind='SEND' and transport_state in ('PENDING','RETRYABLE') and send_count<3) or (p_kind='RECEIPT' and transport_state='TICKET_PENDING')) order by attempt_no limit 1 for update;
  if not found then continue; end if;
  if p_kind='SEND' then
   why:=private.push_suppression(d);
   if why is not null then update public.notification_push_attempts set transport_state='SUPPRESSED',outcome='FATAL',error_code=why where id=a.id; continue; end if;
   select * into dev from public.notification_push_devices x where x.id=a.device_id and x.user_id=d.recipient_user_id and x.active and x.revision=a.device_revision and x.bound_revision=x.revision and private.push_session_valid(x.user_id,x.bound_session_id);
   if not found then update public.notification_push_attempts set transport_state='SUPPRESSED',outcome='FATAL',error_code='DEVICE_CHANGED' where id=a.id; continue; end if;
  end if;
  update public.notification_push_attempts set transport_state=case when p_kind='SEND' then 'SEND_LEASED' else 'RECEIPT_LEASED' end,lease_id=extensions.gen_random_uuid(),lease_until=v_now+interval '90 seconds',next_attempt_at=v_now,last_claimed_at=v_now where id=a.id returning * into a;
  return jsonb_build_object('kind',p_kind,'attemptId',a.id,'leaseId',a.lease_id,'leaseExpiresAt',a.lease_until,'ticketId',a.provider_ticket_id);
 end loop;
 -- A full inspection window is not proof that the remaining queue is empty.
 if inspected=64 then return jsonb_build_object('kind','WAIT','retryAfterMs',100); end if;
 if p_kind='SEND' and cardinality(paused_recipients)>0 then
  return jsonb_build_object('kind','WAIT','retryAfterMs',1000);
 end if;
 return jsonb_build_object('kind','NONE');
end $function$;

DO $postimage$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc p
    WHERE p.oid='public.rpc_claim_push_transport(text)'::regprocedure
      AND md5(p.prosrc)='97eb39ee34189c7ba8b4a8d826bbc35e'
      AND p.prosecdef AND p.provolatile='v'
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND pg_get_userbyid(p.proowner)='postgres'
      AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}')
  THEN RAISE EXCEPTION 'PUSH_WINDOW_POSTIMAGE_DRIFT'; END IF;
END $postimage$;

SELECT private.closure_source_digest_v5() AS source_digest, private.closure_erasure_program_digest_v5() AS erasure_digest, private.closure_schema_digest_v5_139() AS schema_digest;

COMMIT;
