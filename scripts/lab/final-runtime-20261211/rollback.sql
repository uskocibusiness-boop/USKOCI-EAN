-- Generated offline by final-runtime-20261211/build.py. LAB only; no legal/source seal activation.
BEGIN;
SET LOCAL search_path=pg_catalog,public;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'FINAL_RUNTIME_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
 OR EXISTS(SELECT 1 FROM private.legal_document_versions WHERE is_active)
 OR EXISTS(SELECT 1 FROM private.retention_policy_sets) OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS TRUE OR private.closure_binding_v5() IS NOT NULL
 OR private.closure_erasure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.retention_execution_binding() IS NOT NULL THEN RAISE EXCEPTION 'FINAL_RUNTIME_REQUIRES_EMPTY_UNBOUND_LAB'; END IF;
END $target$;
DO $functions$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.closure_erasure_program_digest_v5()","sourceMd5":"3c8479b2a830540aafcf9c61b39f03a9","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_source_digest_v5()","sourceMd5":"558409e762545b616c6e5d9b19e66a92","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.data_export_policy_binding()","sourceMd5":"0c84618eab05c6aac35c4fe342a0aa19","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.retention_ai_source_ready()","sourceMd5":"a0df213c64d7423f32139feecb115576","owner":"postgres","acl":"{postgres=X/postgres}"}]'::jsonb) e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM coalesce(e->>'owner','postgres')
 OR (e?'acl' AND p.proacl::text IS DISTINCT FROM e->>'acl')) THEN
 RAISE EXCEPTION 'FINAL_RUNTIME_POSTIMAGE_DRIFT'; END IF;
END $functions$;
DO $digests$ BEGIN
 IF private.closure_source_digest_v5() IS NULL OR private.closure_erasure_program_digest_v5() IS NULL
 THEN RAISE EXCEPTION 'FINAL_RUNTIME_REQUIRED_PRODUCER_NOT_RESOLVED';END IF;
END $digests$;
CREATE OR REPLACE FUNCTION private.closure_source_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(private.closure_schema_digest_v5_139()||':'||private.closure_erasure_program_digest_v5()||':'||private.agreement_invalidation_surface_v1()||':'||private.agreement_voice_surface_v1()||':'||string_agg(signature||':'||md5(p.prosrc),E'\n' order by signature),'UTF8'),'sha256'),'hex')
 from unnest(array['private.capture_agreement_media_v5(uuid,integer,boolean)','private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)',
 'private.media_owner_protected_v5(uuid)','private.media_evidence_key_v5(uuid)','private.closure_blockers_v5(uuid)','private.resolve_media_snapshot_v5(uuid,jsonb)',
 'private.support_auth_v5(uuid)','private.support_operator_key_v5()','private.support_command_key_v5(uuid,uuid)',
 'private.support_safe_exit_v5(uuid,uuid)','private.support_operator_revision_v5(uuid)','private.support_immutable_v5()',
 'private.support_case_guard_v5()','private.support_command_document_v5(uuid,uuid)',
 'public.rpc_support_read_command_v5(uuid,uuid)','public.rpc_support_cancel_command_v5(uuid,uuid)',
 'private.support_reference_v5(uuid,jsonb)','private.support_capture_media_v5(uuid,integer,jsonb)',
 'private.support_safety_case_v5(private.safety_reports,boolean)','private.support_safety_capture_v5()','private.support_safety_closure_v5()',
 'private.support_event_document_v5(private.support_events_v5)','private.support_decision_document_v5(private.support_decisions_v5)',
 'private.support_allowed_actions_v5(private.support_cases_v5,uuid,integer)',
 'public.rpc_support_set_operator_service_v5(uuid,boolean,integer,uuid)','public.rpc_support_submit_v5(uuid,uuid,text,uuid,integer,text)',
 'public.rpc_support_capabilities_v5(uuid)','public.rpc_support_inbox_v5(uuid,text,text)',
 'public.rpc_support_detail_v5(uuid,uuid,text)','public.rpc_support_mark_read_v5(uuid,uuid,text)',
 'public.rpc_support_find_context_v5(uuid,text,uuid)','public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)',
 'public.rpc_closure_api_guard()',
 'private.agreement_photo_key_v5(uuid)','private.agreement_photo_context_v5(uuid,uuid,integer,boolean)',
 'private.agreement_photo_document_v5(private.agreement_photo_uploads_v5)','private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5)',
 'private.agreement_photo_message_guard_v5()','private.agreement_photo_link_guard_v5()','private.agreement_photo_asset_guard_v5()','private.agreement_photo_storage_guard_v5()',
 'public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_send_agreement_photo_message_v5(uuid,uuid,integer,text,text,uuid[])','public.rpc_read_agreement_photo_messages_v5(uuid,uuid,uuid[])','private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)','private.closure_redaction_relations_v5()','private.closure_erasure_media_protected_v5(uuid,text)','private.closure_erasure_agreement_protected_v5(uuid)','private.closure_erasure_scope_author_v5(uuid,integer)','private.closure_erasure_exceptions_v5(uuid)','private.closure_redaction_scope_v5(text)','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','private.closure_erasure_lock_v5(uuid)','private.closure_erasure_hard_blockers_v5(uuid)','private.closure_erasure_binding_v5()','private.closure_erasure_assert_current_v5(private.closure_executions_v5)','private.closure_erasure_progress_v5(private.closure_executions_v5)','private.closure_erasure_refresh_steps_v5(private.closure_executions_v5)','private.closure_auth_dispatched_v5(uuid)','private.closure_support_source_fence_v5(uuid,text,uuid)','public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)','public.rpc_review_account_closure_execution(uuid)','public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)','public.rpc_claim_account_closure_action_service(uuid,uuid)','public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)','public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)','public.rpc_finalize_account_closure_service(uuid,uuid)','public.rpc_read_account_closure_execution(uuid,uuid)','public.rpc_list_account_closure_work_service(integer)','public.handle_uskoci_auth_user_updated()','private.closure_assert_current_v5(private.closure_executions_v5)',
 'public.rpc_agreement_invalidation_visible_v1(uuid)','private.agreement_message_invalidate_v1()',
 'private.agreement_invalidation_cleanup_v1()','private.agreement_invalidation_surface_v1()','private.agreement_voice_key_v1(uuid)','private.agreement_voice_context_v1(uuid,uuid,integer,boolean)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_message_guard_v1()','private.agreement_voice_link_guard_v1()','private.agreement_voice_asset_guard_v1()','private.agreement_voice_storage_guard_v1()','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)','public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)','private.agreement_voice_surface_v1()','private.ai_location_context_valid(jsonb)','private.ai_location_request_hash(uuid,text,jsonb)','private.ai_location_review_matches(uuid,jsonb)','private.ai_location_turn_document(uuid,uuid,uuid)','private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)','public.rpc_ai_read_need_location_turn_v1(uuid,uuid)','public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)','public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)','private.ai_need_turn_status(uuid,uuid,uuid)','public.rpc_claim_push_transport(text)','public.rpc_begin_push_send(uuid,uuid)','public.rpc_complete_push_transport(uuid,uuid,text,text)','private.push_session_valid(uuid,uuid)','private.push_suppression(public.notification_deliveries)','private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)','public.rpc_claim_push_single_target(uuid)','public.rpc_claim_push_single_target_receipt(uuid)','private.revoke_push_single_target_v1(uuid)','private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','public.rpc_taxonomy_bind_ready_reviews_service(integer)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)']) signature
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=141
$function$;
CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[
  'private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)',
  'private.taxonomy_validate_capture_v2(jsonb, text, jsonb)',
  'private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)',
  'public.rpc_save_need_location_review(uuid, text, jsonb, boolean)',
  'private.ai_pin_guard_review()',
  'public.rpc_get_ai_confirmed_pin_state(uuid)',
  'public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)',
  'public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)',
  'public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)',
  'private.worker_provider_capacity_bind_review_v1()',
  'private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)',
  'private.worker_provider_capacity_context_v1(uuid,uuid,jsonb)',
  'private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)',
  'private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)',
  'public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)',
  'public.rpc_get_worker_execution_modes(uuid,boolean)',
  'private.application_capacity_declare_v1(uuid,uuid,text)',
  'public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)',
  'public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)',
  'public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)',
  'private.stale_response_capacity_v1(uuid,uuid,integer,uuid)',
  'public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer)',
  'private.data_export_worker_provider_capacities_v1(jsonb)',
  'public.rpc_read_worker_ai_context_service(uuid,uuid)',
  'public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)',
  'public.rpc_patch_worker_ai(uuid,integer,jsonb)',
  'public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)',
  'public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)',
  'public.rpc_save_worker_ai_review(uuid,text,uuid)',
  'public.rpc_prepare_worker_ai_review(uuid,integer,boolean)',
  'public.rpc_complete_worker_profile(uuid)',
  'public.rpc_complete_worker_ai_turn_with_first_plan_service(uuid,uuid,uuid,uuid,jsonb,jsonb)',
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
 or p.oid in(select to_regprocedure(x) from unnest(ARRAY['private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','private.closure_redaction_scope_v5(text)','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','private.closure_redaction_relations_v5()','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','public.rpc_taxonomy_bind_ready_reviews_service(integer)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)']::text[]) x)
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
CREATE OR REPLACE FUNCTION private.data_export_policy_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p private.retention_policy_sets; m jsonb; d jsonb; c jsonb; seen text[]:='{}'; f jsonb; fields text[]; refs jsonb; privacy private.legal_document_versions; v_now timestamptz:=clock_timestamp();
begin
 select * into p from private.retention_policy_sets where retired_at is null and effective_at<=v_now;
 if not found then return null; end if;
 m:=p.export_delivery;
 if jsonb_typeof(m) is distinct from 'object' or m-ARRAY['schemaVersion','projectionVersion','projectionSha256','privacyDocumentId','privacyContentSha256','contentSha256','artifactLifetimeSeconds','snapshotLifetimeSeconds','downloadLifetimeSeconds','cleanupMode','snapshotCleanupMode','datasets']<>'{}'::jsonb
 or not(m ?& ARRAY['schemaVersion','projectionVersion','projectionSha256','privacyDocumentId','privacyContentSha256','contentSha256','artifactLifetimeSeconds','snapshotLifetimeSeconds','downloadLifetimeSeconds','cleanupMode','snapshotCleanupMode','datasets'])
 or m->>'schemaVersion' is distinct from 'USKOCI_EXPORT_DELIVERY_V2' or m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_19'
 or jsonb_typeof(m->'projectionSha256') is distinct from 'string' or coalesce(m->>'projectionSha256','')!~'^[a-f0-9]{64}$'
 or m->>'projectionSha256' is distinct from private.data_export_projection_sha_v5()
 or m->>'cleanupMode' is distinct from 'DELETE_EXPORT_COPY' or m->>'snapshotCleanupMode' is distinct from 'DELETE_TEMP_SNAPSHOT'
 or coalesce(m->>'privacyDocumentId','')!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
 or coalesce(m->>'privacyContentSha256','')!~'^[0-9a-f]{64}$' or coalesce(m->>'contentSha256','')!~'^[0-9a-f]{64}$'
 or m->>'contentSha256' is distinct from encode(extensions.digest(convert_to((m-'contentSha256')::text,'UTF8'),'sha256'),'hex') then return null; end if;
 foreach fields slice 1 in array ARRAY[ARRAY['artifactLifetimeSeconds','604800'],ARRAY['snapshotLifetimeSeconds','604800'],ARRAY['downloadLifetimeSeconds','900']] loop
   if jsonb_typeof(m->fields[1]) is distinct from 'number' or (m->>fields[1])!~'^[1-9][0-9]*$' or (m->>fields[1])::numeric>(fields[2])::numeric then return null; end if;
 end loop;
 if (m->>'downloadLifetimeSeconds')::integer>(m->>'artifactLifetimeSeconds')::integer then return null; end if;
 select * into privacy from private.legal_document_versions where id=(m->>'privacyDocumentId')::uuid and document_kind='PRIVACY' and is_active and retired_at is null and published_at<=v_now and effective_at<=v_now and content_sha256=m->>'privacyContentSha256';
 if not found then return null; end if;
 if exists(select 1 from private.retention_data_classes dc where dc.active and dc.required and (not exists(select 1 from private.retention_policy_rules r where r.policy_id=p.id and r.data_class=dc.code) or not exists(select 1 from jsonb_array_elements(private.data_export_dataset_catalog()) v where v->>'dataClass'=dc.code))) then return null; end if;
 if jsonb_typeof(m->'datasets') is distinct from 'array' or jsonb_array_length(m->'datasets')<>81 then return null; end if;
 for d in select value from jsonb_array_elements(m->'datasets') loop
   if jsonb_typeof(d) is distinct from 'object' or jsonb_typeof(d->'key') is distinct from 'string' or d->>'key'=any(seen) then return null; end if;
   select value into c from jsonb_array_elements(private.data_export_dataset_catalog()) where value->>'key'=d->>'key';
   if not found then return null; end if;seen:=array_append(seen,d->>'key');
   if d->>'mode'='EXCLUDE' then
     if d-ARRAY['key','mode','reasonCode']<>'{}'::jsonb or not(d ?& ARRAY['key','mode','reasonCode']) or jsonb_typeof(d->'reasonCode') is distinct from 'string' or d->>'reasonCode'!~'^[A-Z][A-Z0-9_]{0,63}$' or d->>'key' in('account','ownAgreementPersonalPeriods') then return null; end if;
   elsif d->>'mode'='INCLUDE' then
     if d-ARRAY['key','mode','fields']<>'{}'::jsonb or not(d ?& ARRAY['key','mode','fields']) or jsonb_typeof(d->'fields') is distinct from 'array' then return null; end if;
     if jsonb_array_length(d->'fields')<1 or jsonb_array_length(d->'fields')>64 then return null; end if;fields:='{}';
     for f in select value from jsonb_array_elements(d->'fields') loop
       if jsonb_typeof(f)<>'string' or not((c->'fields') ? (f#>>'{}')) or f#>>'{}'=any(fields) then return null; end if; fields:=array_append(fields,f#>>'{}');
     end loop;
     if d->>'key'='account' and not('id'=any(fields)) then return null; end if;
     if d->>'key'='ownAgreementPersonalPeriods' and not(fields @> ARRAY['agreementId','startsAt','endsAt','updatedAt']::text[]) then return null; end if;
     if d->>'key' in('mediaMetadata','ownedMediaAssets','ownAgreementPhotos','ownAgreementVoice','ownSupportEvidence') and not('bytesIncluded'=any(fields)) then return null; end if;
   else return null; end if;
 end loop;
 select coalesce(jsonb_agg(to_jsonb(r) order by data_class),'[]'::jsonb) into refs from private.retention_policy_rules r where policy_id=p.id;
 return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'privacyDocumentId',privacy.id,'privacyContentSha256',privacy.content_sha256,'delivery',m,
 'sha256',encode(extensions.digest(convert_to(jsonb_build_object('policy',to_jsonb(p),'rules',refs,'privacy',to_jsonb(privacy),'catalog',private.data_export_dataset_catalog())::text,'UTF8'),'sha256'),'hex'));
exception when data_exception then return null;
end $function$;DO $functions$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.closure_erasure_program_digest_v5()","sourceMd5":"6f301fd19cd9a48f25c3452402389287","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_source_digest_v5()","sourceMd5":"f585772a08b3deec61963778a13d8faa","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.data_export_policy_binding()","sourceMd5":"d93737aa8c101d9e14aa49486d030f3b","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.retention_ai_source_ready()","sourceMd5":"a0df213c64d7423f32139feecb115576","owner":"postgres","acl":"{postgres=X/postgres}"}]'::jsonb) e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM coalesce(e->>'owner','postgres')
 OR (e?'acl' AND p.proacl::text IS DISTINCT FROM e->>'acl')) THEN
 RAISE EXCEPTION 'FINAL_RUNTIME_ROLLBACK_DRIFT'; END IF;
END $functions$;
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'FINAL_RUNTIME_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
 OR EXISTS(SELECT 1 FROM private.legal_document_versions WHERE is_active)
 OR EXISTS(SELECT 1 FROM private.retention_policy_sets) OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS TRUE OR private.closure_binding_v5() IS NOT NULL
 OR private.closure_erasure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.retention_execution_binding() IS NOT NULL THEN RAISE EXCEPTION 'FINAL_RUNTIME_REQUIRES_EMPTY_UNBOUND_LAB'; END IF;
END $target$;
COMMIT;
