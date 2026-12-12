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
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.closure_erasure_program_digest_v5()","sourceMd5":"6f301fd19cd9a48f25c3452402389287","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_source_digest_v5()","sourceMd5":"f585772a08b3deec61963778a13d8faa","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.data_export_policy_binding()","sourceMd5":"d93737aa8c101d9e14aa49486d030f3b","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.retention_ai_source_ready()","sourceMd5":"a0df213c64d7423f32139feecb115576","owner":"postgres","acl":"{postgres=X/postgres}"}]'::jsonb) e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM coalesce(e->>'owner','postgres')
 OR (e?'acl' AND p.proacl::text IS DISTINCT FROM e->>'acl')) THEN
 RAISE EXCEPTION 'FINAL_RUNTIME_PREIMAGE_DRIFT'; END IF;
END $functions$;
DO $functions$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.agreement_voice_storage_guard_v1()","sourceMd5":"09bf5fe5aa0cfa2e5dd58f489de29093","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_blockers_v5(uuid)","sourceMd5":"57a95d1a1161cc533a2acb295b9f3b28","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_erasure_media_protected_v5(uuid,text)","sourceMd5":"5516ec22a1f0ac4532af570d5caff061","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","sourceMd5":"b2971a9cdcb4a0c170d73a217cba95a0","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_relations_v5()","sourceMd5":"5af9b960f7d9b9cb98522c98e1f38995","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_scope_v5(text)","sourceMd5":"f8bb43faca5a441713ceda781716eab9","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.data_export_dataset_catalog()","sourceMd5":"24dc8fc28fae04c3f63b92d96dff758d","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","sourceMd5":"bcceb3ee52af479b869b33c3f97f5ee6","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_can_send_v5(private.group_conversations_v5,uuid)","sourceMd5":"d834f3772d7eb244d3e83eed0efc0a06","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","sourceMd5":"d551f8f2c4c3a9817af538658b5c783f","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_link_guard_v5()","sourceMd5":"37c43f0a802c2899d512cec4df8f4e2a","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_message_guard_v5()","sourceMd5":"52bc4d5689c51234081ec0562d2911ab","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_metadata_v5(private.group_media_uploads_v5)","sourceMd5":"b50ed87be684e30043f3885b26b353de","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_storage_guard_v5()","sourceMd5":"9f56c1752070603b9ed83478cd1e4a4c","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_message_receipt_v5(private.group_messages_v5,boolean)","sourceMd5":"486f06e500d001d9bd6c0b4307e03a9b","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_message_write_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"fb2dd4eaa00e6deb15b7d2dda1deeff8","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.initialize_auth_account_v1(uuid,boolean)","sourceMd5":"6db7362eb6a263db4e00f8499f557036","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"private.notification_preferences_settings(public.notification_preferences)","sourceMd5":"a736e119b71a6ec2706ebc3b11f3438a","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"private.support_capture_media_v5(uuid,integer,jsonb)","sourceMd5":"ad74c4fb596f2dadd5e9df18283e0e7f","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.support_reference_v5(uuid,jsonb)","sourceMd5":"ba8976e5780ce7795ddba42ab6156802","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)","sourceMd5":"fb48916a3ccd49d442c2baab24becdc0","source":"scripts/lab/matching-integral-20261211/definitions.sql"},{"signature":"private.worker_need_geo_area_v1(public.needs,public.app_profiles)","sourceMd5":"20145d224f3a40c0f382bd5be73b1104","source":"scripts/lab/matching-integral-20261211/definitions.sql"},{"signature":"public.handle_uskoci_auth_user_created()","sourceMd5":"4dcfb5da439b1373d7d1d254c601c7d0","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"public.rpc_agreement_mutual_cancel_v1(uuid)","sourceMd5":"755dd344b05473f74dc57e7d97623f21","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_cancel_agreement(uuid,text)","sourceMd5":"99f94adb4071c4801a87a9c280cb44e5","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_complete_google_registration_v1(uuid,boolean)","sourceMd5":"244d0c605a6a965f5ff7d4874bf1d29e","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"public.rpc_get_notification_preferences(uuid,text)","sourceMd5":"6cac04e7314e67de4688419261d51b86","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_get_public_profile(uuid)","sourceMd5":"4ecb52504f75482c2b5777f8dbb0b1ae","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)","sourceMd5":"b2796d12f619abf51f9a04696ba0c9e4","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","sourceMd5":"a6f9d59888bc29c7bee7543b16268227","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)","sourceMd5":"86f2782c588858fbf6ca76610974d967","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_read_group_messages_v5(uuid,uuid,text,text)","sourceMd5":"790dcba68b1971210ac569af16e2a885","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_read_locality_boundaries_service(text[])","sourceMd5":"1a834ea68a4d65d5ea7f780603125fea","source":"scripts/lab/matching-integral-20261211/reference.sql"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"82056cb19968b87ed722fb2d11daa74e","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_send_group_message_v5(uuid,uuid,uuid,text)","sourceMd5":"8b4661d2eefdd45a657dbd629142b66a","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)","sourceMd5":"19266f52bd7d549b2251de0580862e36","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_store_locality_boundary_service(text,text,text,jsonb)","sourceMd5":"6fa59ec85640a2ceb790a8306973554d","source":"scripts/lab/matching-integral-20261211/reference.sql"},{"signature":"public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)","sourceMd5":"8f945d9ea4ddb4d39b99add38656e4ad","source":"scripts/lab/group-media-20261211/forward.sql"}]'::jsonb) e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM coalesce(e->>'owner','postgres')
 OR (e?'acl' AND p.proacl::text IS DISTINCT FROM e->>'acl')) THEN
 RAISE EXCEPTION 'FINAL_RUNTIME_COHORT_NOT_INSTALLED'; END IF;
END $functions$;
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
 'private.agreement_invalidation_cleanup_v1()','private.agreement_invalidation_surface_v1()','private.agreement_voice_key_v1(uuid)','private.agreement_voice_context_v1(uuid,uuid,integer,boolean)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_message_guard_v1()','private.agreement_voice_link_guard_v1()','private.agreement_voice_asset_guard_v1()','private.agreement_voice_storage_guard_v1()','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)','public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)','private.agreement_voice_surface_v1()','private.ai_location_context_valid(jsonb)','private.ai_location_request_hash(uuid,text,jsonb)','private.ai_location_review_matches(uuid,jsonb)','private.ai_location_turn_document(uuid,uuid,uuid)','private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)','public.rpc_ai_read_need_location_turn_v1(uuid,uuid)','public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)','public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)','private.ai_need_turn_status(uuid,uuid,uuid)','public.rpc_claim_push_transport(text)','public.rpc_begin_push_send(uuid,uuid)','public.rpc_complete_push_transport(uuid,uuid,text,text)','private.push_session_valid(uuid,uuid)','private.push_suppression(public.notification_deliveries)','private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)','public.rpc_claim_push_single_target(uuid)','public.rpc_claim_push_single_target_receipt(uuid)','private.revoke_push_single_target_v1(uuid)','private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','public.rpc_taxonomy_bind_ready_reviews_service(integer)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)',
 'private.group_can_send_v5(private.group_conversations_v5,uuid)',
 'private.group_media_document_v5(private.group_media_uploads_v5)',
 'private.group_media_link_guard_v5()',
 'private.group_media_message_guard_v5()',
 'private.group_media_metadata_v5(private.group_media_uploads_v5)',
 'private.group_media_storage_guard_v5()',
 'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
 'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
 'private.initialize_auth_account_v1(uuid,boolean)',
 'private.notification_preferences_settings(public.notification_preferences)',
 'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
 'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
 'public.handle_uskoci_auth_user_created()',
 'public.rpc_agreement_mutual_cancel_v1(uuid)',
 'public.rpc_cancel_agreement(uuid,text)',
 'public.rpc_complete_google_registration_v1(uuid,boolean)',
 'public.rpc_get_notification_preferences(uuid,text)',
 'public.rpc_get_public_profile(uuid)',
 'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
 'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
 'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
 'public.rpc_read_locality_boundaries_service(text[])',
 'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
 'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
 'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
 'public.rpc_store_locality_boundary_service(text,text,text,jsonb)']) signature
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=168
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
 ,
  'private.agreement_voice_storage_guard_v1()',
  'private.closure_blockers_v5(uuid)',
  'private.closure_erasure_media_protected_v5(uuid,text)',
  'private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)',
  'private.closure_redaction_relations_v5()',
  'private.closure_redaction_scope_v5(text)',
  'private.data_export_dataset_catalog()',
  'private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)',
  'private.group_can_send_v5(private.group_conversations_v5,uuid)',
  'private.group_media_document_v5(private.group_media_uploads_v5)',
  'private.group_media_link_guard_v5()',
  'private.group_media_message_guard_v5()',
  'private.group_media_metadata_v5(private.group_media_uploads_v5)',
  'private.group_media_storage_guard_v5()',
  'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
  'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
  'private.initialize_auth_account_v1(uuid,boolean)',
  'private.notification_preferences_settings(public.notification_preferences)',
  'private.support_capture_media_v5(uuid,integer,jsonb)',
  'private.support_reference_v5(uuid,jsonb)',
  'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
  'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
  'public.handle_uskoci_auth_user_created()',
  'public.rpc_agreement_mutual_cancel_v1(uuid)',
  'public.rpc_cancel_agreement(uuid,text)',
  'public.rpc_complete_google_registration_v1(uuid,boolean)',
  'public.rpc_get_notification_preferences(uuid,text)',
  'public.rpc_get_public_profile(uuid)',
  'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
  'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
  'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
  'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
  'public.rpc_read_locality_boundaries_service(text[])',
  'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
  'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
  'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
  'public.rpc_store_locality_boundary_service(text,text,text,jsonb)',
  'public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)'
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
 -- The catalog has changed through reviewed retirement, pin and group-media
 -- work. Exactly one explicit policy decision is required for every current
 -- key; an obsolete fixed count must not reject a complete current policy.
 if jsonb_typeof(m->'datasets') is distinct from 'array'
 or jsonb_typeof(private.data_export_dataset_catalog()) is distinct from 'array'
 or jsonb_array_length(private.data_export_dataset_catalog())<1
 or jsonb_array_length(m->'datasets')<>jsonb_array_length(private.data_export_dataset_catalog())
 or jsonb_array_length(private.data_export_dataset_catalog())<>(select count(distinct x->>'key') from jsonb_array_elements(private.data_export_dataset_catalog()) x)
 then return null; end if;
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
     if d->>'key' in('mediaMetadata','ownedMediaAssets','ownAgreementPhotos','ownAgreementVoice','ownSupportEvidence','ownGroupMedia') and not('bytesIncluded'=any(fields)) then return null; end if;
   else return null; end if;
 end loop;
 select coalesce(jsonb_agg(to_jsonb(r) order by data_class),'[]'::jsonb) into refs from private.retention_policy_rules r where policy_id=p.id;
 return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'privacyDocumentId',privacy.id,'privacyContentSha256',privacy.content_sha256,'delivery',m,
 'sha256',encode(extensions.digest(convert_to(jsonb_build_object('policy',to_jsonb(p),'rules',refs,'privacy',to_jsonb(privacy),'catalog',private.data_export_dataset_catalog())::text,'UTF8'),'sha256'),'hex'));
exception when data_exception then return null;
end $function$;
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
 'private.agreement_invalidation_cleanup_v1()','private.agreement_invalidation_surface_v1()','private.agreement_voice_key_v1(uuid)','private.agreement_voice_context_v1(uuid,uuid,integer,boolean)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_message_guard_v1()','private.agreement_voice_link_guard_v1()','private.agreement_voice_asset_guard_v1()','private.agreement_voice_storage_guard_v1()','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)','public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)','private.agreement_voice_surface_v1()','private.ai_location_context_valid(jsonb)','private.ai_location_request_hash(uuid,text,jsonb)','private.ai_location_review_matches(uuid,jsonb)','private.ai_location_turn_document(uuid,uuid,uuid)','private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)','public.rpc_ai_read_need_location_turn_v1(uuid,uuid)','public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)','public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)','private.ai_need_turn_status(uuid,uuid,uuid)','public.rpc_claim_push_transport(text)','public.rpc_begin_push_send(uuid,uuid)','public.rpc_complete_push_transport(uuid,uuid,text,text)','private.push_session_valid(uuid,uuid)','private.push_suppression(public.notification_deliveries)','private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)','public.rpc_claim_push_single_target(uuid)','public.rpc_claim_push_single_target_receipt(uuid)','private.revoke_push_single_target_v1(uuid)','private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','public.rpc_taxonomy_bind_ready_reviews_service(integer)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)',
 'private.group_can_send_v5(private.group_conversations_v5,uuid)',
 'private.group_media_document_v5(private.group_media_uploads_v5)',
 'private.group_media_link_guard_v5()',
 'private.group_media_message_guard_v5()',
 'private.group_media_metadata_v5(private.group_media_uploads_v5)',
 'private.group_media_storage_guard_v5()',
 'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
 'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
 'private.initialize_auth_account_v1(uuid,boolean)',
 'private.notification_preferences_settings(public.notification_preferences)',
 'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
 'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
 'public.handle_uskoci_auth_user_created()',
 'public.rpc_agreement_mutual_cancel_v1(uuid)',
 'public.rpc_cancel_agreement(uuid,text)',
 'public.rpc_complete_google_registration_v1(uuid,boolean)',
 'public.rpc_get_notification_preferences(uuid,text)',
 'public.rpc_get_public_profile(uuid)',
 'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
 'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
 'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
 'public.rpc_read_locality_boundaries_service(text[])',
 'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
 'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
 'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
 'public.rpc_store_locality_boundary_service(text,text,text,jsonb)']) signature
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=168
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
 ,
  'private.agreement_voice_storage_guard_v1()',
  'private.closure_blockers_v5(uuid)',
  'private.closure_erasure_media_protected_v5(uuid,text)',
  'private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)',
  'private.closure_redaction_relations_v5()',
  'private.closure_redaction_scope_v5(text)',
  'private.data_export_dataset_catalog()',
  'private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)',
  'private.group_can_send_v5(private.group_conversations_v5,uuid)',
  'private.group_media_document_v5(private.group_media_uploads_v5)',
  'private.group_media_link_guard_v5()',
  'private.group_media_message_guard_v5()',
  'private.group_media_metadata_v5(private.group_media_uploads_v5)',
  'private.group_media_storage_guard_v5()',
  'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
  'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
  'private.initialize_auth_account_v1(uuid,boolean)',
  'private.notification_preferences_settings(public.notification_preferences)',
  'private.support_capture_media_v5(uuid,integer,jsonb)',
  'private.support_reference_v5(uuid,jsonb)',
  'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
  'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
  'public.handle_uskoci_auth_user_created()',
  'public.rpc_agreement_mutual_cancel_v1(uuid)',
  'public.rpc_cancel_agreement(uuid,text)',
  'public.rpc_complete_google_registration_v1(uuid,boolean)',
  'public.rpc_get_notification_preferences(uuid,text)',
  'public.rpc_get_public_profile(uuid)',
  'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
  'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
  'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
  'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
  'public.rpc_read_locality_boundaries_service(text[])',
  'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
  'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
  'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
  'public.rpc_store_locality_boundary_service(text,text,text,jsonb)',
  'public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)'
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
 -- The catalog has changed through reviewed retirement, pin and group-media
 -- work. Exactly one explicit policy decision is required for every current
 -- key; an obsolete fixed count must not reject a complete current policy.
 if jsonb_typeof(m->'datasets') is distinct from 'array'
 or jsonb_typeof(private.data_export_dataset_catalog()) is distinct from 'array'
 or jsonb_array_length(private.data_export_dataset_catalog())<1
 or jsonb_array_length(m->'datasets')<>jsonb_array_length(private.data_export_dataset_catalog())
 or jsonb_array_length(private.data_export_dataset_catalog())<>(select count(distinct x->>'key') from jsonb_array_elements(private.data_export_dataset_catalog()) x)
 then return null; end if;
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
     if d->>'key' in('mediaMetadata','ownedMediaAssets','ownAgreementPhotos','ownAgreementVoice','ownSupportEvidence','ownGroupMedia') and not('bytesIncluded'=any(fields)) then return null; end if;
   else return null; end if;
 end loop;
 select coalesce(jsonb_agg(to_jsonb(r) order by data_class),'[]'::jsonb) into refs from private.retention_policy_rules r where policy_id=p.id;
 return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'privacyDocumentId',privacy.id,'privacyContentSha256',privacy.content_sha256,'delivery',m,
 'sha256',encode(extensions.digest(convert_to(jsonb_build_object('policy',to_jsonb(p),'rules',refs,'privacy',to_jsonb(privacy),'catalog',private.data_export_dataset_catalog())::text,'UTF8'),'sha256'),'hex'));
exception when data_exception then return null;
end $function$;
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
SAVEPOINT final_fixture;
-- Actual native PostgreSQL roles, session rows, constraints, triggers and current RPCs.
-- Claims and business fixtures are synthetic and rolled back. This is NOT a JWT,
-- binary Storage transfer, external Edge call or physical-device qualification.
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,created_at,raw_app_meta_data,raw_user_meta_data)
 SELECT ('00000000-0000-4000-8000-00000000bb0'||i)::uuid,'group-'||i||'@lab.uskoci.invalid',now(),
  '{"provider":"email","providers":["email"]}'::jsonb,jsonb_build_object('full_name','LAB Group '||i,'adult_self_attested_v1',true) FROM generate_series(1,5)i;
INSERT INTO auth.sessions(id,user_id,created_at,updated_at)
 SELECT ('00000000-0000-4000-8000-00000000bb1'||i)::uuid,('00000000-0000-4000-8000-00000000bb0'||i)::uuid,now(),now() FROM generate_series(1,5)i;
CREATE TEMP TABLE group_media_probe(name text PRIMARY KEY,doc jsonb NOT NULL);
GRANT SELECT,INSERT,UPDATE ON group_media_probe TO authenticated,service_role;
INSERT INTO public.needs(id,requester_account_id,requester_profile_id,status,title,description,category,required_slots,schedule_kind,mode,requester_price_rsd,price_basis,execution_location_mode)
 SELECT '00000000-0000-4000-8000-00000000bb20',account_id,id,'DRAFT','LAB grupni prilozi','Sintetički potvrđeni Dogovori za grupnu probu.','Tehničko crtanje',4,'REMOTE_ANYTIME','MY_PRICE',1000,'TOTAL','REMOTE'
 FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000bb01' AND kind='REQUESTER';
CREATE FUNCTION pg_temp.group_media_add_member(worker uuid,slots integer) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE req uuid:='00000000-0000-4000-8000-00000000bb01';n uuid:='00000000-0000-4000-8000-00000000bb20';
 req_profile uuid;worker_profile uuid;response uuid:=gen_random_uuid();selection uuid:=gen_random_uuid();ag uuid:=gen_random_uuid();p private.connection_policy_versions;terms jsonb;
BEGIN
 SELECT id INTO STRICT req_profile FROM public.app_profiles WHERE account_id=req AND kind='REQUESTER';
 SELECT id INTO STRICT worker_profile FROM public.app_profiles WHERE account_id=worker AND kind='WORKER';
 SELECT * INTO STRICT p FROM private.connection_policy_versions WHERE policy_key='REQUESTER_SELECTION_V1' ORDER BY version DESC LIMIT 1;
 INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,response_kind,status,submitted_against_need_revision,price_rsd,price_basis,covered_slots)
  VALUES(response,n,worker,worker_profile,'APPLICATION','SELECTED',1,1000,'TOTAL',slots);
 INSERT INTO public.marketplace_response_versions(response_id,version,need_revision,price_rsd,covered_slots,content_hash,price_basis) VALUES(response,1,1,1000,slots,repeat('a',64),'TOTAL');
 INSERT INTO public.need_selections(id,need_id,need_revision,selected_by_account_id,client_request_id,covered_slots,response_id,worker_account_id,worker_profile_id,selection_mode)
  VALUES(selection,n,1,req,'group-media-fixture:'||worker::text,slots,response,worker,worker_profile,'REQUESTER_SELECTS');
 INSERT INTO public.agreements(id,need_id,selection_id,selected_response_id,requester_account_id,requester_profile_id,worker_account_id,worker_profile_id,current_version,status)
  VALUES(ag,n,selection,response,req,req_profile,worker,worker_profile,1,'CONFIRMED');
 terms:=jsonb_build_object('price_rsd',1000,'priceBasis','TOTAL','currency','RSD','covered_slots',slots,'required_slots',4,'executionScope','REMOTE');
 INSERT INTO public.agreement_versions(agreement_id,version,status,terms,content_hash,created_by_account_id) VALUES(ag,1,'CONFIRMED',terms,encode(extensions.digest(terms::text,'sha256'),'hex'),req);
 INSERT INTO public.agreement_execution(agreement_id,agreement_version,mode,state) VALUES(ag,1,'REMOTE','CONFIRMED');
 INSERT INTO private.connection_activations(requester_account_id,beneficiary_account_id,client_request_id,request_hash,policy_key,policy_version,policy_snapshot,activation_reason,need_id,need_revision,selection_id,agreement_id,response_id,response_version,response_content_hash,worker_account_id,worker_profile_id,units,platform_cost_rsd,state)
  VALUES(req,req,'group-media-fixture:'||worker::text,repeat('b',64),p.policy_key,p.version,p.policy_snapshot,'SELECTION',n,1,selection,ag,response,1,repeat('a',64),worker,worker_profile,slots,0,'SATISFIED');
 RETURN ag;
END $f$;
INSERT INTO group_media_probe VALUES('a1',to_jsonb(pg_temp.group_media_add_member('00000000-0000-4000-8000-00000000bb02',2)));
DO $one$ BEGIN IF EXISTS(SELECT 1 FROM private.group_conversations_v5 WHERE need_id='00000000-0000-4000-8000-00000000bb20') THEN RAISE EXCEPTION 'GROUP_ONE_ACCOUNT_MANY_SLOTS_CREATED_GROUP';END IF;END $one$;
INSERT INTO group_media_probe VALUES('a2',to_jsonb(pg_temp.group_media_add_member('00000000-0000-4000-8000-00000000bb03',1)));
INSERT INTO group_media_probe SELECT 'group',to_jsonb(id) FROM private.group_conversations_v5 WHERE need_id='00000000-0000-4000-8000-00000000bb20';
DO $two$ BEGIN IF(SELECT count(*) FROM group_media_probe WHERE name='group')<>1 OR(SELECT count(DISTINCT account_id) FROM private.group_memberships_v5 WHERE group_id=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group') AND ended_sequence IS NULL)<>2 THEN RAISE EXCEPTION 'GROUP_TWO_ACCOUNTS_NOT_CREATED';END IF;END $two$;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $stage$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');a uuid;t jsonb;k uuid;kind text;session_id uuid;
BEGIN
 FOREACH kind IN ARRAY ARRAY['PHOTO','VOICE'] LOOP
  a:=CASE kind WHEN 'PHOTO' THEN '00000000-0000-4000-8000-00000000bb02'::uuid ELSE '00000000-0000-4000-8000-00000000bb03'::uuid END;
  session_id:=CASE kind WHEN 'PHOTO' THEN '00000000-0000-4000-8000-00000000bb12'::uuid ELSE '00000000-0000-4000-8000-00000000bb13'::uuid END;
  k:=gen_random_uuid();
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'CLAIM',jsonb_build_object('kind',kind,'sha256',repeat('a',64),'byteSize',100,'contentType',CASE kind WHEN 'PHOTO' THEN 'image/png' ELSE 'audio/mp4' END));
  IF t->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_MEDIA_CLAIM_NOT_ACQUIRED';END IF;
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'STAGE',jsonb_build_object('attemptId',t->'attemptId','sha256',repeat('b',64),'byteSize',80)||CASE kind WHEN 'PHOTO' THEN '{"width":20,"height":20}'::jsonb ELSE '{"durationMs":2500}'::jsonb END);
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'DISPATCH');
  IF t->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_MEDIA_DISPATCH_NOT_ACQUIRED';END IF;
  -- Metadata-only Storage fixture executes the real immutable namespace guard.
  INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) VALUES(CASE kind WHEN 'PHOTO' THEN 'profile-media' ELSE 'agreement-voice' END,t->>'path',a::text,jsonb_build_object('size',80,'mimetype',CASE kind WHEN 'PHOTO' THEN 'image/jpeg' ELSE 'audio/mp4' END));
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'SETTLE',jsonb_build_object('sha256',repeat('b',64),'outcome','STORED'));
  INSERT INTO group_media_probe VALUES(lower(kind),t->'receipt');
 END LOOP;
END $stage$;
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
SET LOCAL ROLE authenticated;
DO $photo_send$ DECLARE p jsonb:=(SELECT doc FROM group_media_probe WHERE name='photo');r jsonb;BEGIN
 r:=public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'',(p->>'assetId')::uuid);
 IF r->>'sequence'<>'1' OR r->'idempotentReplay' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'GROUP_PHOTO_SEQUENCE_FAILED';END IF;
 IF public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'',(p->>'assetId')::uuid)->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_PHOTO_REPLAY_FAILED';END IF;
 INSERT INTO group_media_probe VALUES('photo_message',r);
 BEGIN PERFORM public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'druga poruka',(p->>'assetId')::uuid);RAISE EXCEPTION 'GROUP_REUSED_KEY_ACCEPTED';EXCEPTION WHEN invalid_parameter_value THEN NULL;END;
END $photo_send$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb03","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb13"}',true);
SET LOCAL ROLE authenticated;
DO $voice_send$ DECLARE p jsonb:=(SELECT doc FROM group_media_probe WHERE name='voice');r jsonb;BEGIN
 r:=public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'',(p->>'assetId')::uuid);
 IF r->>'sequence'<>'2' OR r->'idempotentReplay' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'GROUP_VOICE_SEQUENCE_FAILED';END IF;
 INSERT INTO group_media_probe VALUES('voice_message',r);
END $voice_send$;
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
-- An interrupted Edge operation cannot keep a claimed but unstaged slot forever.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $processing_claim$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');
 a uuid:='00000000-0000-4000-8000-00000000bb01';sess uuid:='00000000-0000-4000-8000-00000000bb11';k uuid;t jsonb;kind text;
BEGIN
 FOREACH kind IN ARRAY ARRAY['PHOTO','VOICE'] LOOP
  k:=gen_random_uuid();
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'CLAIM',jsonb_build_object('kind',kind,'sha256',repeat('a',64),'byteSize',100,'contentType',CASE kind WHEN 'PHOTO' THEN 'image/png' ELSE 'audio/mp4' END));
  IF t#>>'{receipt,state}'<>'PROCESSING' OR t->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_PROCESSING_CLAIM_NOT_ADMITTED';END IF;
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'READ');
  IF t#>>'{receipt,state}'<>'PROCESSING' THEN RAISE EXCEPTION 'GROUP_LIVE_PROCESSING_NOT_READABLE';END IF;
  INSERT INTO group_media_probe VALUES('processing_'||lower(kind),t);
 END LOOP;
END $processing_claim$;
RESET ROLE;
UPDATE private.group_media_uploads_v5 SET admitted_at=clock_timestamp()-interval '61 seconds'
 WHERE id IN(SELECT(doc#>>'{receipt,assetId}')::uuid FROM group_media_probe WHERE name IN('processing_photo','processing_voice'));
SET LOCAL ROLE service_role;
DO $processing_expired$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');
 a uuid:='00000000-0000-4000-8000-00000000bb01';sess uuid:='00000000-0000-4000-8000-00000000bb11';p jsonb;t jsonb;kind text;k uuid;fresh jsonb;
BEGIN
 FOREACH kind IN ARRAY ARRAY['PHOTO','VOICE'] LOOP
  p:=(SELECT doc FROM group_media_probe WHERE name='processing_'||lower(kind));k:=(p#>>'{receipt,clientRequestId}')::uuid;
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'STAGE',jsonb_build_object('attemptId',p->'attemptId','sha256',repeat('b',64),'byteSize',80)
   ||CASE kind WHEN 'PHOTO' THEN '{"width":20,"height":20}'::jsonb ELSE '{"durationMs":2500}'::jsonb END);
  IF t#>>'{receipt,state}'<>'FAILED' OR t->'path'<>'null'::jsonb THEN RAISE EXCEPTION 'GROUP_LATE_STAGE_NOT_FENCED';END IF;
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'READ');
  IF t#>>'{receipt,state}'<>'FAILED' THEN RAISE EXCEPTION 'GROUP_EXPIRED_PROCESSING_NOT_TERMINAL';END IF;
  fresh:=public.rpc_group_media_upload_service_v5(a,sess,g,gen_random_uuid(),'CLAIM',jsonb_build_object('kind',kind,'sha256',repeat('a',64),'byteSize',100,'contentType',CASE kind WHEN 'PHOTO' THEN 'image/png' ELSE 'audio/mp4' END));
  IF fresh->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_PROCESSING_SLOT_NOT_RELEASED';END IF;
 END LOOP;
END $processing_expired$;
RESET ROLE;
-- Lost-response negative control: a finite SQL admission lease fences a late
-- Storage transaction before an absent object becomes a terminal failure.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $unknown_dispatch$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');
 a uuid:='00000000-0000-4000-8000-00000000bb01';sess uuid:='00000000-0000-4000-8000-00000000bb11';k uuid:=gen_random_uuid();t jsonb;
BEGIN
 t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'CLAIM','{"kind":"PHOTO","sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","byteSize":100,"contentType":"image/png"}');
 t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'STAGE',jsonb_build_object('attemptId',t->'attemptId','sha256',repeat('b',64),'width',20,'height',20,'byteSize',80));
 t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'DISPATCH');
 INSERT INTO group_media_probe VALUES('unknown',t);
END $unknown_dispatch$;
RESET ROLE;
UPDATE private.group_media_uploads_v5 SET dispatch_deadline=clock_timestamp()-interval '1 second' WHERE id=(SELECT(doc#>>'{receipt,assetId}')::uuid FROM group_media_probe WHERE name='unknown');
SET LOCAL ROLE service_role;
DO $unknown_settled$ DECLARE t jsonb:=(SELECT doc FROM group_media_probe WHERE name='unknown');r jsonb;
BEGIN
 r:=public.rpc_group_media_upload_service_v5('00000000-0000-4000-8000-00000000bb01','00000000-0000-4000-8000-00000000bb11',(t#>>'{receipt,groupId}')::uuid,(t#>>'{receipt,clientRequestId}')::uuid,'READ');
 IF r#>>'{receipt,state}'<>'FAILED' OR r->>'dispatchOutcome'<>'REJECTED' THEN RAISE EXCEPTION 'GROUP_UNKNOWN_DISPATCH_NOT_SETTLED';END IF;
 BEGIN
  INSERT INTO storage.objects(bucket_id,name,owner_id,metadata)VALUES('profile-media',t->>'path','00000000-0000-4000-8000-00000000bb01','{"size":80,"mimetype":"image/jpeg"}');
  RAISE EXCEPTION 'GROUP_LATE_STORAGE_INSERT_ACCEPTED';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN IF SQLERRM<>'MEDIA_ASSET_IMMUTABLE' THEN RAISE;END IF;END;
END $unknown_settled$;
RESET ROLE;

-- O28 must use the actual membership admission trigger, not a manually inserted grant.
INSERT INTO group_media_probe VALUES('a3',to_jsonb(pg_temp.group_media_add_member('00000000-0000-4000-8000-00000000bb04',1)));
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb04","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb14"}',true);
SET LOCAL ROLE authenticated;
DO $history$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');r jsonb;BEGIN
 r:=public.rpc_read_group_messages_v5(auth.uid(),g);
 IF jsonb_array_length(r->'messages')<>2 OR r#>>'{messages,0,media,kind}'<>'PHOTO' OR r#>>'{messages,1,media,kind}'<>'VOICE' THEN RAISE EXCEPTION 'GROUP_LATE_MEMBER_HISTORY_MISSING';END IF;
 PERFORM public.rpc_cancel_agreement((SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='a3'),'LAB završetak probnog učešća.',1);
END $history$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb03","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.rpc_cancel_agreement((SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='a2'),'LAB završetak probnog učešća.',1);
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $one_remaining$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');r jsonb;BEGIN
 r:=public.rpc_send_group_message_v5(auth.uid(),g,gen_random_uuid(),'Poruka pre poslednjeg izlaska.');INSERT INTO group_media_probe VALUES('last_message',r);
 PERFORM public.rpc_cancel_agreement((SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='a1'),'LAB završetak probnog učešća.',1);
END $one_remaining$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb01","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $zero$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');BEGIN
 BEGIN PERFORM public.rpc_send_group_message_v5(auth.uid(),g,gen_random_uuid(),'Nedozvoljeno nakon poslednjeg izlaska.');RAISE EXCEPTION 'GROUP_ZERO_MEMBERS_SEND_ACCEPTED';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'GROUP_READ_ONLY' THEN RAISE;END IF;END;
END $zero$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $authorization$ DECLARE p jsonb:=(SELECT doc FROM group_media_probe WHERE name='photo');m jsonb:=(SELECT doc FROM group_media_probe WHERE name='photo_message');r jsonb;BEGIN
 r:=public.rpc_group_media_read_service_v5('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000bb14',(p->>'groupId')::uuid,(m->>'messageId')::uuid,(p->>'assetId')::uuid);
 IF r->>'bucket'<>'profile-media' THEN RAISE EXCEPTION 'GROUP_FORMER_MEMBER_HISTORY_DENIED';END IF;
 BEGIN PERFORM public.rpc_group_media_read_service_v5('00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000bb15',(p->>'groupId')::uuid,(m->>'messageId')::uuid,(p->>'assetId')::uuid);RAISE EXCEPTION 'GROUP_FOREIGN_BINARY_READ_ACCEPTED';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 BEGIN PERFORM public.rpc_group_media_read_service_v5('00000000-0000-4000-8000-00000000bb04',gen_random_uuid(),(p->>'groupId')::uuid,(m->>'messageId')::uuid,(p->>'assetId')::uuid);RAISE EXCEPTION 'GROUP_INVALID_SESSION_ACCEPTED';EXCEPTION WHEN invalid_authorization_specification THEN NULL;END;
END $authorization$;
RESET ROLE;
DO $privacy$ DECLARE a uuid:='00000000-0000-4000-8000-00000000bb02';p private.group_media_uploads_v5;projection jsonb;dataset jsonb;patch jsonb;g uuid:=gen_random_uuid();
BEGIN
 IF NOT('private.group_media_uploads_v5'=ANY(private.closure_redaction_relations_v5())) OR private.closure_redaction_scope_v5('private.group_media_uploads_v5')<>'t.account_id=$1' THEN RAISE EXCEPTION 'GROUP_MEDIA_ERASURE_SCOPE_MISSING';END IF;
 IF NOT EXISTS(SELECT 1 FROM private.closure_dataset_catalog_v5 WHERE data_class='MEDIA_OBJECTS' AND 'private.group_media_uploads_v5'=ANY(relations)) THEN RAISE EXCEPTION 'GROUP_MEDIA_DATA_CLASS_MISSING';END IF;
 SELECT value||'{"mode":"INCLUDE"}'::jsonb INTO STRICT dataset FROM jsonb_array_elements(private.data_export_dataset_catalog()) WHERE value->>'key'='ownGroupMedia';
 projection:=private.data_export_snapshot(a,gen_random_uuid(),jsonb_build_object('delivery',jsonb_build_object('datasets',jsonb_build_array(dataset))),clock_timestamp())::jsonb;
 IF projection#>'{datasetCounts,ownGroupMedia}' IS DISTINCT FROM '1'::jsonb OR projection#>>'{datasets,ownGroupMedia,0,kind}'<>'PHOTO' OR projection::text LIKE '%group-photo-v5%' OR projection::text LIKE '%sanitized_sha256%' THEN RAISE EXCEPTION 'GROUP_MEDIA_EXPORT_PROJECTION_FAILED';END IF;
 SELECT * INTO STRICT p FROM private.group_media_uploads_v5 WHERE account_id=a;
 BEGIN PERFORM private.closure_redaction_patch_v5('private.group_media_uploads_v5',to_jsonb(p),a,g);RAISE EXCEPTION 'GROUP_MEDIA_ERASE_BEFORE_STORAGE_CLEAN';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ERASURE_STORAGE_NOT_CLEAN' THEN RAISE;END IF;END;
 patch:=private.closure_redaction_patch_v5('private.group_media_uploads_v5',to_jsonb(p)||'{"storage_path":null}',a,g);
 IF patch->>'operation'<>'DELETE' THEN RAISE EXCEPTION 'GROUP_MEDIA_ERASURE_PATCH_NOT_DELETE';END IF;
 BEGIN PERFORM private.closure_redaction_patch_v5('private.group_media_uploads_v5',to_jsonb(p)||jsonb_build_object('dispatch_state','DISPATCHING','dispatch_deadline',clock_timestamp()+interval '1 minute'),a,g);RAISE EXCEPTION 'GROUP_MEDIA_UNSETTLED_ERASURE_ACCEPTED';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ERASURE_PRODUCER_UNSETTLED' THEN RAISE;END IF;END;
 IF has_function_privilege('authenticated','public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)','EXECUTE') OR has_table_privilege('authenticated','private.group_media_uploads_v5','SELECT') THEN RAISE EXCEPTION 'GROUP_MEDIA_PRIVATE_ACL_LEAK';END IF;
END $privacy$;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT jsonb_build_object('groupMediaNativeProbe','PASS','groupMessages',(SELECT count(*) FROM private.group_messages_v5),
 'uploads',(SELECT count(*) FROM private.group_media_uploads_v5),'activeMembers',(SELECT count(*) FROM private.group_memberships_v5 WHERE ended_sequence IS NULL),
 'boundary','SQL_ROLES_AND_METADATA_ONLY_NO_EDGE_OR_PHYSICAL_DEVICE','transaction','ROLLBACK') AS qualification;

-- SYNTHETIC TRANSACTION-ONLY POLICY. Caller owns BEGIN and final ROLLBACK.
-- These are test values, not approved retention periods or published documents.
-- No acceptance event or durable source/erasure certificate is created.
INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,public_url,published_at,effective_at,is_active,created_at)
VALUES('00000000-0000-4000-8000-00000000fc01','PRIVACY','SYNTHETIC-ROLLBACK-20261211',
 encode(extensions.digest(convert_to('SYNTHETIC ROLLBACK ONLY; NO LEGAL APPROVAL','UTF8'),'sha256'),'hex'),
 'https://qualification.invalid/privacy',statement_timestamp()-interval '1 minute',statement_timestamp()-interval '1 minute',true,statement_timestamp());
INSERT INTO private.retention_data_classes(code,description,required,active,updated_at)
SELECT DISTINCT x->>'dataClass','Synthetic validator fixture; no approved policy',true,true,statement_timestamp()
FROM jsonb_array_elements(private.data_export_dataset_catalog()) x ON CONFLICT(code) DO NOTHING;
INSERT INTO private.retention_policy_sets(id,policy_version,counsel_reference,effective_at,published_at)
VALUES('00000000-0000-4000-8000-00000000fc02','SYNTHETIC-ROLLBACK-20261211','SYNTHETIC_ROLLBACK_NO_LEGAL_APPROVAL',
 statement_timestamp()-interval '1 minute',statement_timestamp()-interval '1 minute');
INSERT INTO private.retention_policy_rules(id,policy_id,data_class,purpose,retention_period_text,deletion_trigger,exception_rule,legal_basis_reference,created_at)
SELECT gen_random_uuid(),'00000000-0000-4000-8000-00000000fc02',code,'Synthetic validator exercise','TEST ONLY; NO APPROVED PERIOD',
 'TEST ONLY','TEST ONLY','SYNTHETIC_NO_LEGAL_APPROVAL',statement_timestamp()
FROM private.retention_data_classes WHERE active AND required;
CREATE TEMP TABLE final_policy_probe(original_delivery jsonb NOT NULL);
INSERT INTO final_policy_probe
SELECT jsonb_build_object('schemaVersion','USKOCI_EXPORT_DELIVERY_V2','projectionVersion','OWN_ACCOUNT_V5_19',
 'projectionSha256',private.data_export_projection_sha_v5(),'privacyDocumentId','00000000-0000-4000-8000-00000000fc01',
 'privacyContentSha256',(SELECT content_sha256 FROM private.legal_document_versions WHERE id='00000000-0000-4000-8000-00000000fc01'),
 'artifactLifetimeSeconds',600,'snapshotLifetimeSeconds',300,'downloadLifetimeSeconds',60,
 'cleanupMode','DELETE_EXPORT_COPY','snapshotCleanupMode','DELETE_TEMP_SNAPSHOT',
 'datasets',(SELECT jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields') ORDER BY x->>'key')
 FROM jsonb_array_elements(private.data_export_dataset_catalog()) x));
UPDATE private.retention_policy_sets SET export_delivery=p.original_delivery||jsonb_build_object('contentSha256',
 encode(extensions.digest(convert_to(p.original_delivery::text,'UTF8'),'sha256'),'hex')) FROM final_policy_probe p
WHERE id='00000000-0000-4000-8000-00000000fc02';

-- VALIDATOR_ASSERTIONS: same native policy fixture is consumed by local tests.
CREATE FUNCTION pg_temp.assert_export_binding(delivery jsonb,expected boolean,label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE payload jsonb:=delivery-'contentSha256';b jsonb;
BEGIN
 UPDATE private.retention_policy_sets SET export_delivery=payload||jsonb_build_object('contentSha256',
  encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex')) WHERE id='00000000-0000-4000-8000-00000000fc02';
 b:=private.data_export_policy_binding();
 IF (b IS NOT NULL) IS DISTINCT FROM expected THEN RAISE EXCEPTION 'FINAL_EXPORT_VALIDATOR: %',label;END IF;
END $f$;
DO $policy_controls$ DECLARE good jsonb:=(SELECT original_delivery FROM final_policy_probe);bad jsonb; n integer;
BEGIN
 n:=jsonb_array_length(good->'datasets');
 IF n<>jsonb_array_length(private.data_export_dataset_catalog()) OR n<1 THEN RAISE EXCEPTION 'FINAL_CATALOG_EMPTY_OR_MISMATCHED';END IF;
 PERFORM pg_temp.assert_export_binding(good,true,'complete current catalog');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{datasets}',(good->'datasets')-0),false,'missing dataset');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{datasets,0}',good#>'{datasets,1}'),false,'duplicate dataset');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{datasets,0,key}','"notInCatalog"'),false,'unknown dataset');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{projectionSha256}',to_jsonb(repeat('0',64))),false,'stale projection');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{privacyContentSha256}',to_jsonb(repeat('0',64))),false,'wrong privacy hash');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{artifactLifetimeSeconds}','604801'),false,'artifact beyond bound');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{downloadLifetimeSeconds}','601'),false,'download outlives artifact');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{cleanupMode}','"KEEP_EXPORT_COPY"'),false,'cleanup contract');
 SELECT jsonb_set(good,'{datasets}',jsonb_agg(CASE WHEN x->>'key'='ownGroupMedia' THEN jsonb_set(x,'{fields}',(x->'fields')-'bytesIncluded') ELSE x END ORDER BY x->>'key'))
 INTO bad FROM jsonb_array_elements(good->'datasets') x;
 PERFORM pg_temp.assert_export_binding(bad,false,'group media bytesIncluded declaration required');
 SELECT jsonb_set(good,'{datasets}',jsonb_agg(CASE WHEN x->>'key'='ownGroupMedia' THEN jsonb_set(x,'{fields}',(x->'fields')||'"storage_path"'::jsonb) ELSE x END ORDER BY x->>'key'))
 INTO bad FROM jsonb_array_elements(good->'datasets') x;
 PERFORM pg_temp.assert_export_binding(bad,false,'private Storage field rejected');
 PERFORM pg_temp.assert_export_binding(good,true,'restore original complete policy');
 UPDATE private.retention_policy_sets SET export_delivery=jsonb_set(export_delivery,'{contentSha256}',to_jsonb(repeat('0',64))) WHERE id='00000000-0000-4000-8000-00000000fc02';
 IF private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'FINAL_POLICY_HASH_DRIFT_ACCEPTED';END IF;
 PERFORM pg_temp.assert_export_binding(good,true,'restore content hash');
 UPDATE private.legal_document_versions SET retired_at=statement_timestamp(),is_active=false WHERE id='00000000-0000-4000-8000-00000000fc01';
 PERFORM pg_temp.assert_export_binding(good,false,'retired document');
 UPDATE private.legal_document_versions SET retired_at=null,is_active=true WHERE id='00000000-0000-4000-8000-00000000fc01';
 PERFORM pg_temp.assert_export_binding(good,true,'restore synthetic document');
END $policy_controls$;
SAVEPOINT missing_rule;
DELETE FROM private.retention_policy_rules WHERE id=(SELECT id FROM private.retention_policy_rules WHERE policy_id='00000000-0000-4000-8000-00000000fc02' ORDER BY data_class LIMIT 1);
SELECT pg_temp.assert_export_binding((SELECT original_delivery FROM final_policy_probe),false,'missing class rule');
ROLLBACK TO SAVEPOINT missing_rule;
SELECT pg_temp.assert_export_binding((SELECT original_delivery FROM final_policy_probe),true,'all class rules restored');

-- Runs after the current group/auth business fixture in the same transaction.
-- policy-probe.sql is inserted by the generator before this block.
DO $projection$ DECLARE b jsonb:=private.data_export_policy_binding();d jsonb;other jsonb;
BEGIN
 IF b IS NULL THEN RAISE EXCEPTION 'FINAL_SYNTHETIC_EXPORT_BINDING_MISSING';END IF;
 d:=private.data_export_snapshot('00000000-0000-4000-8000-00000000bb02',gen_random_uuid(),b,clock_timestamp())::jsonb;
 other:=private.data_export_snapshot('00000000-0000-4000-8000-00000000bb03',gen_random_uuid(),b,clock_timestamp())::jsonb;
 IF d#>'{datasetCounts,ownGroupMedia}' IS DISTINCT FROM '1'::jsonb OR d#>>'{datasets,ownGroupMedia,0,kind}'<>'PHOTO'
 OR other#>'{datasetCounts,ownGroupMedia}' IS DISTINCT FROM '1'::jsonb OR other#>>'{datasets,ownGroupMedia,0,kind}'<>'VOICE'
 OR d#>'{datasets,ownGroupMedia,0,bytesIncluded}' IS DISTINCT FROM 'false'::jsonb
 OR (d#>'{datasets,ownGroupMedia}')::text~'(storage_path|group-photo-v5|group-voice-v5|sanitized_sha256)'
 OR (other#>'{datasets,ownGroupMedia}')::text~'(storage_path|group-photo-v5|group-voice-v5|sanitized_sha256)'
 THEN RAISE EXCEPTION 'FINAL_COMPOSED_GROUP_EXPORT_WRONG_OWNER_OR_PRIVATE_FIELD';END IF;
 -- A valid synthetic export manifest never supplies technical erasure authority.
 IF private.retention_ai_source_ready() IS TRUE OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5) THEN RAISE EXCEPTION 'FINAL_POLICY_FIXTURE_OPENED_ERASURE';END IF;
END $projection$;
CREATE TEMP TABLE final_inventory_probe AS SELECT private.closure_source_digest_v5() source,private.closure_erasure_program_digest_v5() erasure;
DO $non_null$ BEGIN
 IF EXISTS(SELECT 1 FROM final_inventory_probe WHERE source IS NULL OR erasure IS NULL)
 THEN RAISE EXCEPTION 'FINAL_CURRENT_INVENTORY_MUST_RESOLVE';END IF;
END $non_null$;
SAVEPOINT missing_producer;
ALTER FUNCTION private.initialize_auth_account_v1(uuid,boolean) RENAME TO final_probe_retired_initialize_auth;
DO $missing$ BEGIN
 IF private.closure_source_digest_v5() IS NOT NULL OR private.closure_erasure_program_digest_v5() IS NOT NULL THEN RAISE EXCEPTION 'FINAL_MISSING_PRODUCER_NOT_FAIL_CLOSED';END IF;
END $missing$;
ROLLBACK TO SAVEPOINT missing_producer;
SAVEPOINT changed_acl;
GRANT EXECUTE ON FUNCTION private.initialize_auth_account_v1(uuid,boolean) TO authenticated;
DO $acl$ BEGIN
 IF private.closure_source_digest_v5() IS NOT DISTINCT FROM (SELECT source FROM final_inventory_probe)
 OR private.closure_erasure_program_digest_v5() IS NOT DISTINCT FROM (SELECT erasure FROM final_inventory_probe)
 THEN RAISE EXCEPTION 'FINAL_AUTH_ACL_DRIFT_NOT_BOUND';END IF;
END $acl$;
ROLLBACK TO SAVEPOINT changed_acl;
DO $restored$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM (SELECT source FROM final_inventory_probe)
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM (SELECT erasure FROM final_inventory_probe)
 THEN RAISE EXCEPTION 'FINAL_INVENTORY_CONTROL_NOT_RESTORED';END IF;
END $restored$;
SELECT jsonb_build_object('qualification','SYNTHETIC_COMPOSED_EXPORT_AND_INVENTORY_PASS',
 'catalogCount',jsonb_array_length(private.data_export_dataset_catalog()),'source',private.closure_source_digest_v5(),
 'erasure',private.closure_erasure_program_digest_v5(),'retentionReady',private.retention_ai_source_ready(),
 'boundary','TRANSACTION_ROLLBACK_ONLY_NO_LEGAL_ACCEPTANCE_OR_ERASURE_CERTIFICATE') AS result;

ROLLBACK TO SAVEPOINT final_fixture;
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
ROLLBACK;
