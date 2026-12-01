-- Requester-only application snapshot status; never read a live declaration for old offers.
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
      snap.snapshot_schema,
      snap.pricing_mode as application_price_mode,
      snap.worker_team_capacity,
      snap.worker_skills,
      snap.worker_tools,
      snap.worker_licenses,
      snap.provider_capacity,
      snap.provider_capacity_category_id,
      snap.worker_vehicles,
      p.profile_status as current_profile_status,
      p.display_name as current_display_name,
      p.city as current_city,
      p.skills as current_skills,
      p.team_capacity as current_team_capacity,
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
    left join public.app_profiles p
      on p.id = r.worker_profile_id
     and p.kind = 'WORKER'
    where r.need_id = p_need_id
      and r.status <> 'DRAFT'
      -- A blocked pair (either direction) is absent from the requester's candidates.
      and not private.safety_pair_blocked(v_actor, r.worker_account_id)
  ), classified as (
    select
      c.*,
      states.candidate_state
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
        'state', c.candidate_state,
        'canSelect', c.candidate_state = 'SELECTABLE' and coalesce(c.application_price_basis = (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),false),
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
        'publicProfile', c.public_profile,
        'applicationEvidence', case
          when c.snapshot_schema is null then jsonb_build_object(
            'schema','LEGACY_UNPROVEN',
            'teamCapacity',null,
            'skills',null,
            'tools',null,
            'licenses',null,
            'vehicles',null
          )
          else jsonb_build_object(
            'schema',c.snapshot_schema,
            'teamCapacity',c.worker_team_capacity,
            'skills',to_jsonb(c.worker_skills),
            'tools',to_jsonb(c.worker_tools),
            'licenses',to_jsonb(c.worker_licenses),
            'vehicles',to_jsonb(c.worker_vehicles)
          )
        end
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
  -- with only the blocked-pair check; the state, the public profile and the evidence are computed for the candidates of THIS page only, so the work of a page does not grow with the task's applications.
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
      r.current_version,
      v.need_revision as version_need_revision,
      v.content_hash,
      v.price_rsd,
      v.price_basis as application_price_basis,
      v.covered_slots,
      v.proposed_start_at,
      v.proposed_end_at,
      v.scope_note,
      snap.snapshot_schema,
      snap.pricing_mode as application_price_mode,
      snap.worker_team_capacity,
      snap.worker_skills,
      snap.worker_tools,
      snap.worker_licenses,
      snap.provider_capacity,
      snap.provider_capacity_category_id,
      snap.worker_vehicles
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
      states.candidate_state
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
          'state', c.candidate_state,
          'canSelect', c.candidate_state = 'SELECTABLE' and coalesce(c.application_price_basis = (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),false),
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
          'applicationEvidence', case
            when c.snapshot_schema is null then jsonb_build_object(
              'schema','LEGACY_UNPROVEN',
              'teamCapacity',null,
              'skills',null,
              'tools',null,
              'licenses',null,
              'vehicles',null
            )
            else jsonb_build_object(
              'schema',c.snapshot_schema,
              'teamCapacity',c.worker_team_capacity,
              'skills',to_jsonb(c.worker_skills),
              'tools',to_jsonb(c.worker_tools),
              'licenses',to_jsonb(c.worker_licenses),
              'vehicles',to_jsonb(c.worker_vehicles)
            )
          end,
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

CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[
  'private.account_closure_preparation(uuid)',
  'private.provider_capacity_actor_v1()',
  'private.provider_service_categories_v1(uuid)',
  'public.rpc_list_need_candidates(uuid)',
  'public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)',
  'private.provider_service_capacity_snapshot_v1(uuid, uuid)',
  'public.rpc_list_my_service_capacity_v1()',
  'public.rpc_declare_my_service_capacity_v1(uuid, text, integer, uuid)',
  'private.provider_capacity_snapshot_v1(uuid)',
  'public.rpc_submit_response(uuid, integer, uuid, integer, integer, timestamp with time zone, timestamp with time zone, text, text)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid, integer, integer, text, text, integer, integer, timestamp with time zone, timestamp with time zone, text)',
  'public.rpc_get_my_provider_capacity_v1()',
  'public.rpc_declare_my_provider_capacity_v1(text, integer, uuid)',
  'private.ai_account_eligible_v1(uuid)',
  'private.claim_retention_job(uuid)',
  'private.classification_conversation_revision_v1(uuid)',
  'private.classification_hint_owner_open_v1(uuid)',
  'private.closure_account_key(uuid)',
  'private.closure_account_restricted(uuid)',
  'private.closure_assert_open(uuid, uuid)',
  'private.data_export_array_v5(jsonb, text)',
  'private.data_export_scalar_v5(jsonb, text)',
  'private.data_export_task_facts_v5(jsonb)',
  'private.data_export_worker_areas_v5(jsonb)',
  'private.data_export_worker_candidate_v5(jsonb)',
  'private.execute_retention_job(uuid, uuid)',
  'private.public_location_point_sanitize(jsonb)',
  'private.public_location_text_sanitize(text)',
  'private.public_topology_sanitize(jsonb)',
  'private.retention_ai_candidate(uuid)',
  'private.retention_execution_binding()',
  'private.sanitize_need_geography_public_topology()',
  'private.validate_worker_areas_v1(jsonb)',
  'public.rpc_ai_dispatch_prepared_input_service(uuid, uuid, uuid, uuid, text, text)',
  'public.rpc_ai_prepare_input_service(uuid, uuid, uuid, uuid, text, jsonb)',
  'public.rpc_ai_test_budget_reserve_service(uuid, uuid, text, bigint)',
  'public.rpc_claim_ai_task_review_pre_evaluation_service(uuid, uuid, text, text)',
  'public.rpc_clear_my_agreement_period(uuid)',
  'public.rpc_complete_ai_task_review_pre_evaluation_service(uuid, text, uuid, text, text[], text[], text)',
  'public.rpc_decline_response(uuid, integer, integer, text)',
  'public.rpc_get_my_agreement_periods(timestamp with time zone, timestamp with time zone)',
  'public.rpc_prepare_account_closure(uuid, integer, uuid)',
  'public.rpc_read_ai_task_review_pre_evaluation_service(uuid, text, text)',
  'public.rpc_set_my_agreement_period(uuid, timestamp with time zone, timestamp with time zone)',
  'public.rpc_set_retention_hold(uuid, uuid, text, boolean, bigint)',
  'public.rpc_taxonomy_consume_turn_hint_revision_service(uuid, bigint, text)',
  'public.rpc_taxonomy_consume_turn_hint_service(uuid, text)',
  'public.rpc_taxonomy_get_unconsumed_turn_hint_service(uuid, bigint)',
  'public.rpc_taxonomy_store_classification_turn_hint_service(uuid, bigint, text, text, text, text)'
 ]::text[]) signature)
 select encode(extensions.digest(convert_to(jsonb_build_object(
 'functions',(select jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'source',md5(p.prosrc),'owner',p.proowner,'acl',p.proacl::text,'definer',p.prosecdef,'strict',p.proisstrict,'volatility',p.provolatile,'language',p.prolang,'config',p.proconfig,'args',p.proargtypes::text,'result',p.prorettype) order by p.oid::regprocedure::text)
 from pg_proc p where p.oid in(select to_regprocedure(x) from unnest('{"private.capture_agreement_media_v5(uuid,integer,boolean)","private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)",private.media_owner_protected_v5(uuid),private.media_evidence_key_v5(uuid),private.closure_blockers_v5(uuid),"private.resolve_media_snapshot_v5(uuid,jsonb)",private.support_auth_v5(uuid),private.support_operator_key_v5(),"private.support_command_key_v5(uuid,uuid)","private.support_safe_exit_v5(uuid,uuid)",private.support_operator_revision_v5(uuid),private.support_immutable_v5(),private.support_case_guard_v5(),"private.support_command_document_v5(uuid,uuid)","public.rpc_support_read_command_v5(uuid,uuid)","public.rpc_support_cancel_command_v5(uuid,uuid)","private.support_reference_v5(uuid,jsonb)","private.support_capture_media_v5(uuid,integer,jsonb)","private.support_safety_case_v5(private.safety_reports,boolean)",private.support_safety_capture_v5(),private.support_safety_closure_v5(),private.support_event_document_v5(private.support_events_v5),private.support_decision_document_v5(private.support_decisions_v5),"private.support_allowed_actions_v5(private.support_cases_v5,uuid,integer)","public.rpc_support_set_operator_service_v5(uuid,boolean,integer,uuid)","public.rpc_support_submit_v5(uuid,uuid,text,uuid,integer,text)",public.rpc_support_capabilities_v5(uuid),"public.rpc_support_inbox_v5(uuid,text,text)","public.rpc_support_detail_v5(uuid,uuid,text)","public.rpc_support_mark_read_v5(uuid,uuid,text)","public.rpc_support_find_context_v5(uuid,text,uuid)","public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)",public.rpc_closure_api_guard(),private.agreement_photo_key_v5(uuid),"private.agreement_photo_context_v5(uuid,uuid,integer,boolean)",private.agreement_photo_document_v5(private.agreement_photo_uploads_v5),private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5),private.agreement_photo_message_guard_v5(),private.agreement_photo_link_guard_v5(),private.agreement_photo_asset_guard_v5(),private.agreement_photo_storage_guard_v5(),"public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)","public.rpc_agreement_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)","public.rpc_send_agreement_photo_message_v5(uuid,uuid,integer,text,text,uuid[])","public.rpc_read_agreement_photo_messages_v5(uuid,uuid,uuid[])","private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)",private.closure_redaction_relations_v5(),"private.closure_erasure_media_protected_v5(uuid,text)",private.closure_erasure_agreement_protected_v5(uuid),"private.closure_erasure_scope_author_v5(uuid,integer)",private.closure_erasure_exceptions_v5(uuid),private.closure_redaction_scope_v5(text),"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)",private.closure_erasure_lock_v5(uuid),private.closure_erasure_hard_blockers_v5(uuid),private.closure_erasure_binding_v5(),private.closure_erasure_assert_current_v5(private.closure_executions_v5),private.closure_erasure_progress_v5(private.closure_executions_v5),private.closure_erasure_refresh_steps_v5(private.closure_executions_v5),private.closure_auth_dispatched_v5(uuid),"private.closure_support_source_fence_v5(uuid,text,uuid)","public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)",public.rpc_review_account_closure_execution(uuid),"public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)","public.rpc_claim_account_closure_action_service(uuid,uuid)","public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)","public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)","public.rpc_finalize_account_closure_service(uuid,uuid)","public.rpc_read_account_closure_execution(uuid,uuid)",public.rpc_list_account_closure_work_service(integer),public.handle_uskoci_auth_user_updated(),private.closure_assert_current_v5(private.closure_executions_v5),private.closure_source_digest_v5(),private.closure_erasure_program_digest_v5(),private.agreement_voice_key_v1(uuid),"private.agreement_voice_context_v1(uuid,uuid,integer,boolean)",private.agreement_voice_document_v1(private.agreement_voice_uploads_v1),private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1),private.agreement_voice_message_guard_v1(),private.agreement_voice_link_guard_v1(),private.agreement_voice_asset_guard_v1(),private.agreement_voice_storage_guard_v1(),"public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)","public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)","public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)",private.agreement_voice_surface_v1(),private.ai_location_context_valid(jsonb),"private.ai_location_request_hash(uuid,text,jsonb)","private.ai_location_review_matches(uuid,jsonb)","private.ai_location_turn_document(uuid,uuid,uuid)","private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)","public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)","public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)","public.rpc_ai_read_need_location_turn_v1(uuid,uuid)","public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)","public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)","private.ai_need_turn_status(uuid,uuid,uuid)","public.rpc_claim_push_transport(text)","public.rpc_begin_push_send(uuid,uuid)","public.rpc_complete_push_transport(uuid,uuid,text,text)","private.push_session_valid(uuid,uuid)","private.push_suppression(public.notification_deliveries)","private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)","public.rpc_claim_push_single_target(uuid)","public.rpc_claim_push_single_target_receipt(uuid)","private.revoke_push_single_target_v1(uuid)"}'::text[]) x)
 or p.oid in(select to_regprocedure(x) from unnest(ARRAY['private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_snapshot_guard_v1()','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','public.rpc_taxonomy_approve_admission(uuid,text,text)','private.data_export_policy_binding()','private.closure_redaction_scope_v5(text)','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_reconcile_pending_reviews_v1(integer)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','private.closure_redaction_relations_v5()','private.taxonomy_pending_saved_event_v1()','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','public.rpc_taxonomy_bind_ready_reviews_service(integer)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','public.rpc_taxonomy_commit_admission_service(uuid)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)']::text[]) x)
 or p.oid in(select oid from extra_required)
 or p.oid in(select tgfoid from pg_trigger where not tgisinternal and tgrelid in(select unnest(private.closure_redaction_relations_v5())::regclass))),
 'tables',(select jsonb_agg(jsonb_build_array(c.oid::regclass::text,c.relowner,c.relacl::text,c.relrowsecurity,c.relforcerowsecurity) order by c.oid::regclass::text)
 from pg_class c where c.relnamespace in('private'::regnamespace,'public'::regnamespace) and c.relkind in('r','p')),
 'datasetCatalog',(select jsonb_agg(jsonb_build_object('class',data_class,'relations',relations) order by data_class) from private.closure_dataset_catalog_v5),
 'rowPolicies',(select jsonb_agg(jsonb_build_object('table',c.oid::regclass::text,'name',pol.polname,'command',pol.polcmd,'permissive',pol.polpermissive,'roles',pol.polroles,'using',pg_get_expr(pol.polqual,pol.polrelid),'check',pg_get_expr(pol.polwithcheck,pol.polrelid)) order by c.oid::regclass::text,pol.polname) from pg_policy pol join pg_class c on c.oid=pol.polrelid where c.relnamespace in('private'::regnamespace,'public'::regnamespace) or c.oid='storage.objects'::regclass),
 'triggerState',(select jsonb_agg(jsonb_build_array(t.tgrelid::regclass::text,t.tgname,t.tgenabled) order by t.tgrelid::regclass::text,t.tgname)
 from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal
 and (c.relnamespace in('private'::regnamespace,'public'::regnamespace) or t.tgrelid='storage.objects'::regclass))
 )::text,'UTF8'),'sha256'),'hex')
 where not exists(select 1 from extra_required where oid is null)
 $function$;
