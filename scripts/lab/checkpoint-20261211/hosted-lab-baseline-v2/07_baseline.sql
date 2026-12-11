-- LAB-only source preimage stage 7/7; source SHA256 d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d

BEGIN;

SET LOCAL statement_timeout = '120s';

SET LOCAL lock_timeout = '5s';

SET LOCAL search_path = pg_catalog;

SET LOCAL check_function_bodies = off;

DO $lab_guard$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT designation FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 6
    OR (6 > 0 AND NOT EXISTS (
      SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage = 6 AND source_sha256 = 'd761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d'
    ))
    OR EXISTS (SELECT 1 FROM uskoci_lab.replay_progress WHERE stage = 7)
  THEN RAISE EXCEPTION 'LAB_REPLAY_WRONG_TARGET_OR_ORDER'; END IF;
  IF EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_REPLAY_EXTERNAL_STATE_CHANGED'; END IF;
END $lab_guard$;

CREATE TRIGGER guard_ai_fact_schema_trg BEFORE INSERT OR UPDATE OF conversation_id, fact_key, fact_value, fact_schema_version, value_type, display_value ON public.ai_structured_facts FOR EACH ROW EXECUTE FUNCTION private.guard_ai_fact_schema();

CREATE TRIGGER guard_ai_fact_write_trg BEFORE UPDATE ON public.ai_structured_facts FOR EACH ROW EXECUTE FUNCTION private.guard_ai_fact_write();

CREATE TRIGGER guard_resolved_location_fact_trg BEFORE INSERT OR UPDATE ON public.ai_structured_facts FOR EACH ROW EXECUTE FUNCTION private.guard_resolved_location_fact();

CREATE TRIGGER guard_retention_ai_facts_trg BEFORE INSERT OR DELETE OR UPDATE ON public.ai_structured_facts FOR EACH ROW EXECUTE FUNCTION private.guard_retention_ai_child();

CREATE TRIGGER invalidate_resolved_location_fact_trg AFTER INSERT OR UPDATE ON public.ai_structured_facts FOR EACH ROW EXECUTE FUNCTION private.invalidate_resolved_location_fact();

CREATE TRIGGER pre_v3_closure_ai_fact BEFORE INSERT OR UPDATE ON public.ai_structured_facts FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('CONVERSATION', 'conversation_id');

CREATE TRIGGER app_accounts_set_updated_at BEFORE UPDATE ON public.app_accounts FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER pre_v3_closure_account BEFORE UPDATE ON public.app_accounts FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'id');

CREATE TRIGGER app_profiles_set_updated_at BEFORE UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER guard_profile_write_trg BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_profile_write();

CREATE TRIGGER guard_worker_equipment_retired_v1 BEFORE INSERT OR UPDATE OF tools, vehicles ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_worker_equipment_retired_v1();

CREATE TRIGGER pre_v3_closure_profile BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'account_id');

CREATE TRIGGER pre_v3_requester_identity BEFORE UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_requester_identity_writer();

CREATE TRIGGER pre_v3_worker_fact_authority BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_worker_fact_authority();

CREATE TRIGGER worker_profile_sync_taxonomy_capabilities_trg AFTER INSERT OR UPDATE OF skills ON public.app_profiles FOR EACH ROW WHEN (new.kind = 'WORKER'::text) EXECUTE FUNCTION private.worker_profile_sync_taxonomy_capabilities_trg_fn();

CREATE TRIGGER z_w02_persistent_availability BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_persistent_availability();

CREATE TRIGGER zz_worker_dispatch_clock_v1 BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_worker_dispatch_clock_v1();

CREATE TRIGGER pre_v3_closure_export_claim BEFORE INSERT OR UPDATE ON public.data_export_requests FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'account_id');

CREATE TRIGGER pre_v3_application_event AFTER INSERT ON public.marketplace_response_versions FOR EACH ROW EXECUTE FUNCTION private.pre_v3_application_event();

CREATE TRIGGER pre_v3_closure_response_version BEFORE INSERT ON public.marketplace_response_versions FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('RESPONSE', 'response_id');

CREATE TRIGGER guard_closed_remaining_search_response_trg BEFORE INSERT OR UPDATE OF status, submitted_against_need_revision, current_version ON public.marketplace_responses FOR EACH ROW EXECUTE FUNCTION private.guard_closed_remaining_search_response();

CREATE TRIGGER marketplace_responses_set_updated_at BEFORE UPDATE ON public.marketplace_responses FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER pre_v3_closure_response BEFORE INSERT OR UPDATE ON public.marketplace_responses FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('APPLICATION');

CREATE TRIGGER pre_v3_safety_response BEFORE INSERT OR UPDATE ON public.marketplace_responses FOR EACH ROW EXECUTE FUNCTION private.safety_guard_interaction_write();

CREATE TRIGGER need_geography_public_topology_sanitize_trg BEFORE INSERT OR UPDATE OF public_topology ON public.need_geography FOR EACH ROW EXECUTE FUNCTION private.sanitize_need_geography_public_topology();

CREATE CONSTRAINT TRIGGER resolved_location_topology_binding_trg AFTER INSERT OR UPDATE ON public.need_geography DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.check_need_resolved_location_binding();

CREATE TRIGGER need_selections_set_updated_at BEFORE UPDATE ON public.need_selections FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER pre_v3_closure_selection BEFORE INSERT ON public.need_selections FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('NEED', 'need_id');

CREATE TRIGGER guard_need_resolved_location_write_trg BEFORE INSERT OR UPDATE ON public.need_sensitive FOR EACH ROW EXECUTE FUNCTION private.guard_need_resolved_location_write();

CREATE TRIGGER need_sensitive_set_updated_at BEFORE UPDATE ON public.need_sensitive FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER pre_v3_closure_location BEFORE INSERT OR UPDATE ON public.need_sensitive FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('NEED', 'need_id');

CREATE CONSTRAINT TRIGGER resolved_location_sensitive_binding_trg AFTER INSERT OR UPDATE ON public.need_sensitive DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.check_need_resolved_location_binding();

CREATE TRIGGER guard_remaining_search_close_fields_trg BEFORE UPDATE OF remaining_search_closed_at, remaining_search_closed_by_account_id, remaining_search_close_reason ON public.needs FOR EACH ROW EXECUTE FUNCTION private.guard_remaining_search_close_fields();

CREATE TRIGGER guard_unavailable_identity_requirement_v5_trg BEFORE INSERT OR UPDATE ON public.needs FOR EACH ROW EXECUTE FUNCTION private.guard_unavailable_identity_requirement_v5();

CREATE TRIGGER needs_after_revision AFTER UPDATE ON public.needs FOR EACH ROW EXECUTE FUNCTION private.after_need_revision();

CREATE TRIGGER needs_enqueue_dispatch AFTER INSERT OR UPDATE OF status, revision ON public.needs FOR EACH ROW EXECUTE FUNCTION private.enqueue_on_need_change();

CREATE TRIGGER needs_guard_urgent BEFORE INSERT OR UPDATE OF urgent ON public.needs FOR EACH ROW EXECUTE FUNCTION private.guard_urgent_need();

CREATE TRIGGER needs_guard_write BEFORE INSERT OR UPDATE ON public.needs FOR EACH ROW EXECUTE FUNCTION private.guard_need_write();

CREATE TRIGGER needs_set_updated_at BEFORE UPDATE ON public.needs FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER needs_sync_taxonomy_category_trg BEFORE INSERT OR UPDATE OF category ON public.needs FOR EACH ROW EXECUTE FUNCTION private.needs_sync_taxonomy_category_trigger_fn();

CREATE TRIGGER pre_v3_closure_need BEFORE INSERT OR UPDATE ON public.needs FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'requester_account_id');

CREATE CONSTRAINT TRIGGER resolved_location_need_binding_trg AFTER INSERT OR UPDATE ON public.needs DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.check_need_resolved_location_binding();

CREATE TRIGGER v5_group_need_lifecycle AFTER UPDATE OF status ON public.needs FOR EACH ROW EXECUTE FUNCTION private.group_need_changed_v5();

CREATE TRIGGER pre_v3_closure_delivery BEFORE INSERT ON public.notification_deliveries FOR EACH ROW EXECUTE FUNCTION private.closure_guard_delivery();

CREATE TRIGGER pre_v3_safety_delivery BEFORE INSERT ON public.notification_deliveries FOR EACH ROW EXECUTE FUNCTION private.safety_guard_delivery();

CREATE TRIGGER trg_wake_push_on_delivery AFTER INSERT ON public.notification_deliveries REFERENCING NEW TABLE AS new_table FOR EACH STATEMENT EXECUTE FUNCTION private.trg_wake_push_worker_on_delivery();

CREATE TRIGGER notification_preferences_guard BEFORE INSERT OR UPDATE ON public.notification_preferences FOR EACH ROW EXECUTE FUNCTION private.notification_preferences_write_guard();

CREATE TRIGGER pre_v3_closure_device BEFORE INSERT OR UPDATE ON public.notification_push_devices FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'user_id');

CREATE TRIGGER guard_closed_remaining_search_delivery_trg BEFORE INSERT OR UPDATE OF status ON public.opportunity_deliveries FOR EACH ROW EXECUTE FUNCTION private.guard_closed_remaining_search_delivery();

CREATE TRIGGER od_updated_at BEFORE UPDATE ON public.opportunity_deliveries FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER pre_v3_closure_availability_rule BEFORE INSERT OR DELETE OR UPDATE ON public.profile_availability_rules FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('PROFILE', 'profile_id');

CREATE TRIGGER profile_rules_set_updated_at BEFORE UPDATE ON public.profile_availability_rules FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER pre_v3_closure_availability_window BEFORE INSERT OR DELETE OR UPDATE ON public.profile_availability_windows FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('PROFILE', 'profile_id');

CREATE TRIGGER profile_windows_set_updated_at BEFORE UPDATE ON public.profile_availability_windows FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER user_activity_events_inbox_signal_v1 AFTER INSERT ON public.user_activity_events FOR EACH ROW EXECUTE FUNCTION private.inbox_signal_v1();

CREATE TRIGGER guard_wmp_write_trg BEFORE INSERT OR UPDATE ON public.worker_match_preferences FOR EACH ROW EXECUTE FUNCTION private.guard_wmp_write();

CREATE TRIGGER pre_v3_closure_worker_preferences BEFORE INSERT OR DELETE OR UPDATE ON public.worker_match_preferences FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('PROFILE', 'worker_profile_id');

CREATE TRIGGER pre_v3_worker_preference_authority BEFORE INSERT OR DELETE OR UPDATE ON public.worker_match_preferences FOR EACH ROW EXECUTE FUNCTION private.guard_worker_preference_authority();

CREATE TRIGGER w02_availability_timezone BEFORE INSERT OR UPDATE ON public.worker_match_preferences FOR EACH ROW EXECUTE FUNCTION private.guard_availability_timezone();

CREATE TRIGGER wmp_updated_at BEFORE UPDATE ON public.worker_match_preferences FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER agreement_photo_storage_guard_v5 BEFORE DELETE OR UPDATE ON storage.objects FOR EACH ROW EXECUTE FUNCTION private.agreement_photo_storage_guard_v5();

CREATE TRIGGER agreement_voice_storage_guard_v1 BEFORE DELETE OR UPDATE ON storage.objects FOR EACH ROW EXECUTE FUNCTION private.agreement_voice_storage_guard_v1();

CREATE TRIGGER media_evidence_storage_v5 BEFORE DELETE OR UPDATE ON storage.objects FOR EACH ROW EXECUTE FUNCTION private.guard_media_evidence_storage_v5();

DO $r01_acl_reset$ DECLARE target record; prior aclitem[]; principal oid; owner_id oid; BEGIN

FOR target IN SELECT * FROM (VALUES ('TABLE','"private"."account_block_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."account_blocks"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."account_closure_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."account_closure_requests"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."account_lineage_events_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."account_lineage_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."agreement_location_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."agreement_location_points"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."agreement_media_snapshots_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."agreement_mutual_cancellations_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."agreement_personal_periods"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."agreement_photo_uploads_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."agreement_review_comments_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."agreement_reviews"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."agreement_voice_uploads_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."ai_need_open_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."ai_need_turn_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."ai_task_review_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."ai_task_review_pre_evaluations"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."ai_task_reviews"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."ai_test_accounts_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."ai_test_budget_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."ai_test_reservations_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."ai_test_usage_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."capacity4_transaction_probe"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."classification_turn_hints"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."closure_actions_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."closure_dataset_catalog_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."closure_erasure_source_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."closure_executions_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."closure_redaction_certificate_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."closure_redaction_steps_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."closure_scope_sources_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."closure_source_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."closure_start_commands_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."connection_activations"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."connection_policy_versions"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."data_export_artifacts"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."dispatch_schedule"',NULL,NULL,NULL,NULL),
('TABLE','"private"."gemini_debug_log"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('SEQUENCE','"private"."gemini_debug_log_id_seq"',NULL,NULL,NULL,NULL),
('TABLE','"private"."geo_privacy_20261121_preimage"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."group_conversations_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."group_memberships_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."group_message_visibility_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."group_messages_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."legal_document_versions"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."location_market_configs"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."marketplace_audit_log"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('SEQUENCE','"private"."marketplace_audit_log_id_seq"','{postgres=rwU/postgres}',NULL,NULL,NULL),
('TABLE','"private"."marketplace_config"',NULL,NULL,NULL,NULL),
('TABLE','"private"."media_evidence_gaps_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."media_evidence_refs_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."need_draft_save_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."need_edit_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."need_fact_registry"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."need_publication_decisions"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('SEQUENCE','"private"."need_publication_decisions_decision_sequence_seq"',NULL,NULL,NULL,NULL),
('TABLE','"private"."need_publish_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."need_revision_events"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."owned_media_assets"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."preselection_qa_answer_versions"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."preselection_qa_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."preselection_qa_materiality_decisions"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."preselection_qa_policy_decisions"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."preselection_qa_questions"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."processor_map_entries"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."processor_map_sets"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."processor_provider_inventory"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."provider_capacity_declarations_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."publication_policy_bundles"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."publication_policy_rule_refs"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."push_runtime_readiness"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."qa_ai_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."remaining_search_close_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."requester_identity_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."response_application_snapshots"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."response_decline_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."response_revision_resolution_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."response_submit_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."response_withdraw_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."retention_data_classes"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."retention_holds"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."retention_jobs"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."retention_policy_rules"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."retention_policy_sets"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."retention_scan_cursors"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."rs_district_boundary"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."safety_reports"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."selection_commands"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."support_appeals_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."support_cases_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('SEQUENCE','"private"."support_cases_v5_case_number_seq"','{postgres=rwU/postgres}',NULL,NULL,NULL),
('TABLE','"private"."support_commands_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."support_decisions_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."support_events_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."support_evidence_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."support_grant_commands_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."support_operator_audit_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."support_operator_grants_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."support_read_markers_v5"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."taxonomy_confirmed_worker_modes_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."taxonomy_match_scope_control_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_admissions_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_aliases"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('SEQUENCE','"private"."work_taxonomy_aliases_id_seq"','{postgres=rwU/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_audit"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('SEQUENCE','"private"."work_taxonomy_audit_id_seq"','{postgres=rwU/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_binding_control_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_categories"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_category_modes"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_control"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_gemini_turn_hints_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_legacy_kind_map"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_need_bindings_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_need_skills"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_need_snapshots"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_pending_control_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_pending_reviews_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_related_acceptances"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_relations"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_review_batches_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_review_outbox_control_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_review_outbox_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_risk_actions"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_risk_rules"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('SEQUENCE','"private"."work_taxonomy_risk_rules_id_seq"',NULL,NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_sentence_prefixes"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_service_meanings"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_service_scopes"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_service_verbs"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_standard_coverage"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_turn_hints_resolved_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_worker_bindings_v1"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."work_taxonomy_worker_capabilities"','{postgres=arwdDxtm/postgres,service_role=r/postgres}',NULL,NULL,NULL),
('TABLE','"private"."worker_ai_reviews"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."worker_ai_saves"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."worker_ai_sessions"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."worker_ai_turns"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."worker_calendar_events"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."worker_calendar_serialization"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"private"."worker_execution_mode_choices"','{postgres=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."access_grants"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."account_legal_acceptance_events"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."agreement_change_proposals"','{postgres=arwdDxtm/postgres,authenticated=rDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."agreement_execution"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."agreement_invalidations_v1"','{postgres=arwdDxtm/postgres,authenticated=r/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."agreement_messages"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."agreement_versions"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."agreements"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."ai_action_proposals"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."ai_conversations"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."ai_messages"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('SEQUENCE','"public"."ai_messages_sequence_no_seq"','{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}',NULL,NULL,NULL),
('TABLE','"public"."ai_structured_facts"','{postgres=arwdDxtm/postgres,anon=arDxtm/postgres,authenticated=rDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."app_accounts"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."app_profiles"','{postgres=arwdDxtm/postgres,authenticated=arwDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."data_export_requests"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."dispatch_rounds"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."gemini_debug_log"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('SEQUENCE','"public"."gemini_debug_log_id_seq"','{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}',NULL,NULL,NULL),
('TABLE','"public"."marketplace_response_versions"','{postgres=arwdDxtm/postgres,anon=rDxtm/postgres,authenticated=rDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."marketplace_responses"','{postgres=arwdDxtm/postgres,anon=rDxtm/postgres,authenticated=rDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."need_geography"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."need_requirement_details"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."need_selections"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."need_sensitive"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=rDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."needs"','{postgres=arwdDxtm/postgres,anon=Dxtm/postgres,authenticated=awDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."notification_deliveries"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."notification_preferences"','{postgres=arwdDxtm/postgres,authenticated=r/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."notification_push_attempts"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."notification_push_devices"','{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}',NULL,NULL,NULL),
('TABLE','"public"."opportunity_deliveries"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."profile_availability_rules"','{postgres=arwdDxtm/postgres,authenticated=rDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."profile_availability_windows"','{postgres=arwdDxtm/postgres,authenticated=rDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."user_activity_events"','{postgres=arwdDxtm/postgres,anon=rDxtm/postgres,authenticated=rDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('TABLE','"public"."worker_match_preferences"','{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}',NULL,NULL,NULL),
('FUNCTION','"private"."account_closure_document"(r private.account_closure_requests)','{postgres=X/postgres}','private','account_closure_document','r private.account_closure_requests'),
('FUNCTION','"private"."account_closure_preparation"(a uuid)','{postgres=X/postgres}','private','account_closure_preparation','a uuid'),
('FUNCTION','"private"."account_is_non_production"(p_account_id uuid)','{postgres=X/postgres}','private','account_is_non_production','p_account_id uuid'),
('FUNCTION','"private"."account_lineage"(p_account_id uuid)','{postgres=X/postgres}','private','account_lineage','p_account_id uuid'),
('FUNCTION','"private"."account_lineage_events_append_only"()','{postgres=X/postgres}','private','account_lineage_events_append_only',''),
('FUNCTION','"private"."account_reputation"(account_id uuid)','{postgres=X/postgres}','private','account_reputation','account_id uuid'),
('FUNCTION','"private"."account_visibility_world"(p_account_id uuid)','{postgres=X/postgres}','private','account_visibility_world','p_account_id uuid'),
('FUNCTION','"private"."accounts_same_world"(p_a uuid, p_b uuid)','{postgres=X/postgres}','private','accounts_same_world','p_a uuid, p_b uuid'),
('FUNCTION','"private"."admit_push_opportunity_single_target_v1"(p_admission_id uuid, p_authorization_id uuid, p_recipient_user_id uuid, p_event_id uuid, p_delivery_id uuid, p_device_id uuid, p_device_revision bigint, p_bound_session_id uuid, p_expires_at timestamp with time zone, p_receipt_deadline timestamp with time zone)','{postgres=X/postgres}','private','admit_push_opportunity_single_target_v1','p_admission_id uuid, p_authorization_id uuid, p_recipient_user_id uuid, p_event_id uuid, p_delivery_id uuid, p_device_id uuid, p_device_revision bigint, p_bound_session_id uuid, p_expires_at timestamp with time zone, p_receipt_deadline timestamp with time zone'),
('FUNCTION','"private"."admit_push_single_target_v1"(p_admission_id uuid, p_authorization_id uuid, p_recipient_user_id uuid, p_recipient_role text, p_event_id uuid, p_delivery_id uuid, p_device_id uuid, p_device_revision bigint, p_bound_session_id uuid, p_expires_at timestamp with time zone, p_receipt_deadline timestamp with time zone)','{postgres=X/postgres}','private','admit_push_single_target_v1','p_admission_id uuid, p_authorization_id uuid, p_recipient_user_id uuid, p_recipient_role text, p_event_id uuid, p_delivery_id uuid, p_device_id uuid, p_device_revision bigint, p_bound_session_id uuid, p_expires_at timestamp with time zone, p_receipt_deadline timestamp with time zone'),
('FUNCTION','"private"."after_need_revision"()','{postgres=X/postgres}','private','after_need_revision',''),
('FUNCTION','"private"."agreement_action_state"(p_id uuid, p_actor uuid)','{postgres=X/postgres}','private','agreement_action_state','p_id uuid, p_actor uuid'),
('FUNCTION','"private"."agreement_calendar_interval"(p_terms jsonb)','{postgres=X/postgres}','private','agreement_calendar_interval','p_terms jsonb'),
('FUNCTION','"private"."agreement_cancellation_facts_v1"(p_agreement_id uuid)','{postgres=X/postgres}','private','agreement_cancellation_facts_v1','p_agreement_id uuid'),
('FUNCTION','"private"."agreement_exact_location_applicable_v1"(p_agreement_id uuid)','{postgres=X/postgres}','private','agreement_exact_location_applicable_v1','p_agreement_id uuid'),
('FUNCTION','"private"."agreement_invalidation_cleanup_v1"()','{postgres=X/postgres}','private','agreement_invalidation_cleanup_v1',''),
('FUNCTION','"private"."agreement_invalidation_surface_v1"()','{postgres=X/postgres}','private','agreement_invalidation_surface_v1',''),
('FUNCTION','"private"."agreement_list_instant_v1"(p_value text)','{postgres=X/postgres}','private','agreement_list_instant_v1','p_value text'),
('FUNCTION','"private"."agreement_list_search_v1"(p_value text)','{postgres=X/postgres}','private','agreement_list_search_v1','p_value text'),
('FUNCTION','"private"."agreement_location_receipt"(c private.agreement_location_commands)','{postgres=X/postgres}','private','agreement_location_receipt','c private.agreement_location_commands'),
('FUNCTION','"private"."agreement_message_invalidate_v1"()','{postgres=X/postgres}','private','agreement_message_invalidate_v1',''),
('FUNCTION','"private"."agreement_messages_v1_view"(v jsonb, schema_name text)','{postgres=X/postgres}','private','agreement_messages_v1_view','v jsonb, schema_name text'),
('FUNCTION','"private"."agreement_photo_asset_guard_v5"()','{postgres=X/postgres}','private','agreement_photo_asset_guard_v5',''),
('FUNCTION','"private"."agreement_photo_context_v5"(a uuid, g uuid, v integer, writing boolean)','{postgres=X/postgres}','private','agreement_photo_context_v5','a uuid, g uuid, v integer, writing boolean'),
('FUNCTION','"private"."agreement_photo_document_v5"(a private.agreement_photo_uploads_v5)','{postgres=X/postgres}','private','agreement_photo_document_v5','a private.agreement_photo_uploads_v5'),
('FUNCTION','"private"."agreement_photo_key_v5"(a uuid)','{postgres=X/postgres}','private','agreement_photo_key_v5','a uuid'),
('FUNCTION','"private"."agreement_photo_link_guard_v5"()','{postgres=X/postgres}','private','agreement_photo_link_guard_v5',''),
('FUNCTION','"private"."agreement_photo_message_guard_v5"()','{postgres=X/postgres}','private','agreement_photo_message_guard_v5',''),
('FUNCTION','"private"."agreement_photo_storage_guard_v5"()','{postgres=X/postgres}','private','agreement_photo_storage_guard_v5',''),
('FUNCTION','"private"."agreement_photo_transfer_v5"(a private.agreement_photo_uploads_v5)','{postgres=X/postgres}','private','agreement_photo_transfer_v5','a private.agreement_photo_uploads_v5'),
('FUNCTION','"private"."agreement_review_deadline_v1"(p_agreement_id uuid)','{postgres=X/postgres}','private','agreement_review_deadline_v1','p_agreement_id uuid'),
('FUNCTION','"private"."agreement_review_published_v1"(p_review_id uuid)','{postgres=X/postgres}','private','agreement_review_published_v1','p_review_id uuid'),
('FUNCTION','"private"."agreement_terms_current_v1"(p_agreement_id uuid, p_expected_terms_version integer)','{postgres=X/postgres}','private','agreement_terms_current_v1','p_agreement_id uuid, p_expected_terms_version integer'),
('FUNCTION','"private"."agreement_voice_asset_guard_v1"()','{postgres=X/postgres}','private','agreement_voice_asset_guard_v1',''),
('FUNCTION','"private"."agreement_voice_context_v1"(a uuid, g uuid, v integer, writing boolean)','{postgres=X/postgres}','private','agreement_voice_context_v1','a uuid, g uuid, v integer, writing boolean'),
('FUNCTION','"private"."agreement_voice_document_v1"(a private.agreement_voice_uploads_v1)','{postgres=X/postgres}','private','agreement_voice_document_v1','a private.agreement_voice_uploads_v1'),
('FUNCTION','"private"."agreement_voice_key_v1"(a uuid)','{postgres=X/postgres}','private','agreement_voice_key_v1','a uuid'),
('FUNCTION','"private"."agreement_voice_link_guard_v1"()','{postgres=X/postgres}','private','agreement_voice_link_guard_v1',''),
('FUNCTION','"private"."agreement_voice_message_guard_v1"()','{postgres=X/postgres}','private','agreement_voice_message_guard_v1',''),
('FUNCTION','"private"."agreement_voice_storage_guard_v1"()','{postgres=X/postgres}','private','agreement_voice_storage_guard_v1',''),
('FUNCTION','"private"."agreement_voice_surface_v1"()','{postgres=X/postgres}','private','agreement_voice_surface_v1',''),
('FUNCTION','"private"."agreement_voice_transfer_v1"(a private.agreement_voice_uploads_v1)','{postgres=X/postgres}','private','agreement_voice_transfer_v1','a private.agreement_voice_uploads_v1'),
('FUNCTION','"private"."ai_account_eligible_v1"(p_account_id uuid)','{postgres=X/postgres}','private','ai_account_eligible_v1','p_account_id uuid'),
('FUNCTION','"private"."ai_budget_reconcile_stale_v1"(p_limit integer)','{postgres=X/postgres}','private','ai_budget_reconcile_stale_v1','p_limit integer'),
('FUNCTION','"private"."ai_claim_need_turn_context_v1"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text, p_location_context jsonb)','{postgres=X/postgres}','private','ai_claim_need_turn_context_v1','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text, p_location_context jsonb'),
('FUNCTION','"private"."ai_complete_need_turn_v2_core"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_capture_schedule_continuity boolean)','{postgres=X/postgres}','private','ai_complete_need_turn_v2_core','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_capture_schedule_continuity boolean'),
('FUNCTION','"private"."ai_location_context_valid"(v jsonb)','{postgres=X/postgres}','private','ai_location_context_valid','v jsonb'),
('FUNCTION','"private"."ai_location_request_hash"(cid uuid, body text, ctx jsonb)','{postgres=X/postgres}','private','ai_location_request_hash','cid uuid, body text, ctx jsonb'),
('FUNCTION','"private"."ai_location_review_matches"(cid uuid, ctx jsonb)','{postgres=X/postgres}','private','ai_location_review_matches','cid uuid, ctx jsonb'),
('FUNCTION','"private"."ai_location_turn_document"(aid uuid, cid uuid, rid uuid)','{postgres=X/postgres}','private','ai_location_turn_document','aid uuid, cid uuid, rid uuid'),
('FUNCTION','"private"."ai_need_turn_context"(p_conversation_id uuid)','{postgres=X/postgres}','private','ai_need_turn_context','p_conversation_id uuid'),
('FUNCTION','"private"."ai_need_turn_status"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid)','{postgres=X/postgres}','private','ai_need_turn_status','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid'),
('FUNCTION','"private"."ai_task_review_command_document"(rid uuid)','{postgres=X/postgres}','private','ai_task_review_command_document','rid uuid'),
('FUNCTION','"private"."ai_task_review_immutable"()','{postgres=X/postgres}','private','ai_task_review_immutable',''),
('FUNCTION','"private"."ai_task_review_policy"(country text)','{postgres=X/postgres}','private','ai_task_review_policy','country text'),
('FUNCTION','"private"."ai_task_review_source"(cid uuid)','{postgres=X/postgres}','private','ai_task_review_source','cid uuid'),
('FUNCTION','"private"."ai_task_review_source_before_media"(cid uuid)','{postgres=X/postgres}','private','ai_task_review_source_before_media','cid uuid'),
('FUNCTION','"private"."ai_test_price_microusd"(p_prompt_tokens integer, p_output_tokens integer)','{postgres=X/postgres}','private','ai_test_price_microusd','p_prompt_tokens integer, p_output_tokens integer'),
('FUNCTION','"private"."ai_test_stt_price_microusd"(p_audio_bytes bigint, p_transcript_chars integer)','{postgres=X/postgres}','private','ai_test_stt_price_microusd','p_audio_bytes bigint, p_transcript_chars integer'),
('FUNCTION','"private"."ai_turn_sweep_v5"(p_at timestamp with time zone)','{postgres=X/postgres}','private','ai_turn_sweep_v5','p_at timestamp with time zone'),
('FUNCTION','"private"."application_calendar_conflict_v1"(p_response_id uuid)','{postgres=X/postgres}','private','application_calendar_conflict_v1','p_response_id uuid'),
('FUNCTION','"private"."application_capacity_declare_v1"(a uuid, c uuid, declared text)','{postgres=X/postgres}','private','application_capacity_declare_v1','a uuid, c uuid, declared text'),
('FUNCTION','"private"."application_execution_scopes_v1"(p_need_id uuid, p_worker_account_id uuid, p_match jsonb)','{postgres=X/postgres}','private','application_execution_scopes_v1','p_need_id uuid, p_worker_account_id uuid, p_match jsonb'),
('FUNCTION','"private"."assert_application_execution_scope_v1"(p_need_id uuid, p_worker_account_id uuid, p_mode text, p_mixed boolean, p_scope text, p_match jsonb)','{postgres=X/postgres}','private','assert_application_execution_scope_v1','p_need_id uuid, p_worker_account_id uuid, p_mode text, p_mixed boolean, p_scope text, p_match jsonb'),
('FUNCTION','"private"."assert_application_price_v5"(n public.needs, p_covered_slots integer, p_price_rsd integer)','{postgres=X/postgres}','private','assert_application_price_v5','n public.needs, p_covered_slots integer, p_price_rsd integer'),
('FUNCTION','"private"."assert_task_replacement_source"(p_source uuid, p_revision integer, p_fingerprint text)','{postgres=X/postgres}','private','assert_task_replacement_source','p_source uuid, p_revision integer, p_fingerprint text'),
('FUNCTION','"private"."audit_marketplace"(p_actor uuid, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_detail jsonb)','{postgres=X/postgres}','private','audit_marketplace','p_actor uuid, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_detail jsonb'),
('FUNCTION','"private"."auto_grant_exact_location_on_agreement"()',NULL,'private','auto_grant_exact_location_on_agreement',''),
('FUNCTION','"private"."auto_grant_exact_location_on_execution_v1"()','{postgres=X/postgres}','private','auto_grant_exact_location_on_execution_v1',''),
('FUNCTION','"private"."availability_is_future"(kind text, s timestamp with time zone, e timestamp with time zone, at_now timestamp with time zone)','{postgres=X/postgres}','private','availability_is_future','kind text, s timestamp with time zone, e timestamp with time zone, at_now timestamp with time zone'),
('FUNCTION','"private"."availability_timezone_valid"(value text)','{postgres=X/postgres}','private','availability_timezone_valid','value text'),
('FUNCTION','"private"."cancel_replaced_task"(p_need_id uuid, p_need_revision integer, p_reason text)','{postgres=X/postgres}','private','cancel_replaced_task','p_need_id uuid, p_need_revision integer, p_reason text'),
('PROCEDURE','"private"."capacity4_transaction_probe_v1"()','{postgres=X/postgres}','private','capacity4_transaction_probe_v1',''),
('FUNCTION','"private"."capture_agreement_media_trigger_v5"()','{postgres=X/postgres}','private','capture_agreement_media_trigger_v5',''),
('FUNCTION','"private"."capture_agreement_media_v5"(aid uuid, ver integer, strict_capture boolean)','{postgres=X/postgres}','private','capture_agreement_media_v5','aid uuid, ver integer, strict_capture boolean'),
('FUNCTION','"private"."capture_case_media_trigger_v5"()','{postgres=X/postgres}','private','capture_case_media_trigger_v5',''),
('FUNCTION','"private"."capture_case_media_v5"(kind text, sid uuid, ver bigint, aid uuid, nid uuid, owner_id uuid, conversation uuid)','{postgres=X/postgres}','private','capture_case_media_v5','kind text, sid uuid, ver bigint, aid uuid, nid uuid, owner_id uuid, conversation uuid'),
('FUNCTION','"private"."capture_media_active_hold_v5"()','{postgres=X/postgres}','private','capture_media_active_hold_v5',''),
('FUNCTION','"private"."category_of_event"(p_event_type text)','{postgres=X/postgres}','private','category_of_event','p_event_type text'),
('FUNCTION','"private"."check_need_resolved_location_binding"()','{postgres=X/postgres}','private','check_need_resolved_location_binding',''),
('FUNCTION','"private"."claim_retention_job"(p_account_id uuid)','{postgres=X/postgres}','private','claim_retention_job','p_account_id uuid'),
('FUNCTION','"private"."classification_conversation_revision_v1"(cid uuid)','{postgres=X/postgres}','private','classification_conversation_revision_v1','cid uuid'),
('FUNCTION','"private"."classification_hint_owner_open_v1"(cid uuid)','{postgres=X/postgres}','private','classification_hint_owner_open_v1','cid uuid'),
('FUNCTION','"private"."closure_account_key"(a uuid)','{postgres=X/postgres}','private','closure_account_key','a uuid'),
('FUNCTION','"private"."closure_account_restricted"(a uuid)','{postgres=X/postgres}','private','closure_account_restricted','a uuid'),
('FUNCTION','"private"."closure_action_document_v5"(a private.closure_actions_v5, e private.closure_executions_v5)','{postgres=X/postgres}','private','closure_action_document_v5','a private.closure_actions_v5, e private.closure_executions_v5'),
('FUNCTION','"private"."closure_assert_current_v5"(e private.closure_executions_v5)','{postgres=X/postgres}','private','closure_assert_current_v5','e private.closure_executions_v5'),
('FUNCTION','"private"."closure_assert_open"(a uuid, b uuid)','{postgres=X/postgres}','private','closure_assert_open','a uuid, b uuid'),
('FUNCTION','"private"."closure_auth_dispatched_v5"(a uuid)','{postgres=X/postgres}','private','closure_auth_dispatched_v5','a uuid'),
('FUNCTION','"private"."closure_binding_v5"()','{postgres=X/postgres}','private','closure_binding_v5',''),
('FUNCTION','"private"."closure_blockers_v5"(a uuid)','{postgres=X/postgres}','private','closure_blockers_v5','a uuid'),
('FUNCTION','"private"."closure_erasure_agreement_protected_v5"(g uuid)','{postgres=X/postgres}','private','closure_erasure_agreement_protected_v5','g uuid'),
('FUNCTION','"private"."closure_erasure_assert_current_v5"(e private.closure_executions_v5)','{postgres=X/postgres}','private','closure_erasure_assert_current_v5','e private.closure_executions_v5'),
('FUNCTION','"private"."closure_erasure_binding_v5"()','{postgres=X/postgres}','private','closure_erasure_binding_v5',''),
('FUNCTION','"private"."closure_erasure_exceptions_v5"(a uuid)','{postgres=X/postgres}','private','closure_erasure_exceptions_v5','a uuid'),
('FUNCTION','"private"."closure_erasure_hard_blockers_v5"(a uuid)','{postgres=X/postgres}','private','closure_erasure_hard_blockers_v5','a uuid'),
('FUNCTION','"private"."closure_erasure_lock_v5"(a uuid)','{postgres=X/postgres}','private','closure_erasure_lock_v5','a uuid'),
('FUNCTION','"private"."closure_erasure_media_protected_v5"(a uuid, p text)','{postgres=X/postgres}','private','closure_erasure_media_protected_v5','a uuid, p text'),
('FUNCTION','"private"."closure_erasure_program_digest_v5"()','{postgres=X/postgres}','private','closure_erasure_program_digest_v5',''),
('FUNCTION','"private"."closure_erasure_progress_v5"(e private.closure_executions_v5)','{postgres=X/postgres}','private','closure_erasure_progress_v5','e private.closure_executions_v5'),
('FUNCTION','"private"."closure_erasure_refresh_steps_v5"(e private.closure_executions_v5)','{postgres=X/postgres}','private','closure_erasure_refresh_steps_v5','e private.closure_executions_v5'),
('FUNCTION','"private"."closure_erasure_scope_author_v5"(g uuid, v integer)','{postgres=X/postgres}','private','closure_erasure_scope_author_v5','g uuid, v integer'),
('FUNCTION','"private"."closure_event_restricted"(e public.user_activity_events)','{postgres=X/postgres}','private','closure_event_restricted','e public.user_activity_events'),
('FUNCTION','"private"."closure_guard_delivery"()','{postgres=X/postgres}','private','closure_guard_delivery',''),
('FUNCTION','"private"."closure_guard_owned_write"()','{postgres=X/postgres}','private','closure_guard_owned_write',''),
('FUNCTION','"private"."closure_redaction_allowed_v5"(rel oid, op text, before_row jsonb, after_row jsonb)','{postgres=X/postgres,service_role=X/postgres}','private','closure_redaction_allowed_v5','rel oid, op text, before_row jsonb, after_row jsonb'),
('FUNCTION','"private"."closure_redaction_patch_v5"(r text, t jsonb, a uuid, g uuid)','{postgres=X/postgres}','private','closure_redaction_patch_v5','r text, t jsonb, a uuid, g uuid'),
('FUNCTION','"private"."closure_redaction_relations_v5"()','{postgres=X/postgres}','private','closure_redaction_relations_v5',''),
('FUNCTION','"private"."closure_redaction_scope_v5"(r text)','{postgres=X/postgres}','private','closure_redaction_scope_v5','r text'),
('FUNCTION','"private"."closure_schema_digest_v5_139"()','{postgres=X/postgres}','private','closure_schema_digest_v5_139',''),
('FUNCTION','"private"."closure_source_digest_v5"()','{postgres=X/postgres}','private','closure_source_digest_v5',''),
('FUNCTION','"private"."closure_support_source_fence_v5"(a uuid, k text, i uuid)','{postgres=X/postgres}','private','closure_support_source_fence_v5','a uuid, k text, i uuid'),
('FUNCTION','"private"."closure_taxonomy_export_catalog_v1"()','{postgres=X/postgres}','private','closure_taxonomy_export_catalog_v1',''),
('FUNCTION','"private"."closure_taxonomy_export_rows_v1"(a uuid)','{postgres=X/postgres}','private','closure_taxonomy_export_rows_v1','a uuid'),
('FUNCTION','"private"."closure_taxonomy_held_v1"(r text, t jsonb, a uuid)','{postgres=X/postgres}','private','closure_taxonomy_held_v1','r text, t jsonb, a uuid'),
('FUNCTION','"private"."closure_taxonomy_inventory_v1"()','{postgres=X/postgres}','private','closure_taxonomy_inventory_v1',''),
('FUNCTION','"private"."closure_taxonomy_owner_immutable_v1"()','{postgres=X/postgres}','private','closure_taxonomy_owner_immutable_v1',''),
('FUNCTION','"private"."closure_taxonomy_patch_v1"(r text, t jsonb, a uuid, g uuid)','{postgres=X/postgres}','private','closure_taxonomy_patch_v1','r text, t jsonb, a uuid, g uuid'),
('FUNCTION','"private"."closure_taxonomy_profile_erasing_v1"(a uuid)','{postgres=X/postgres}','private','closure_taxonomy_profile_erasing_v1','a uuid'),
('FUNCTION','"private"."closure_taxonomy_project_v1"(r text, t jsonb, a uuid)','{postgres=X/postgres}','private','closure_taxonomy_project_v1','r text, t jsonb, a uuid'),
('FUNCTION','"private"."closure_taxonomy_reset_sections_v1"()','{postgres=X/postgres}','private','closure_taxonomy_reset_sections_v1',''),
('FUNCTION','"private"."closure_taxonomy_scope_v1"(r text)','{postgres=X/postgres}','private','closure_taxonomy_scope_v1','r text'),
('FUNCTION','"private"."closure_taxonomy_semantic_keys_v1"()','{postgres=X/postgres}','private','closure_taxonomy_semantic_keys_v1',''),
('FUNCTION','"private"."closure_taxonomy_semantic_v1"(v jsonb)','{postgres=X/postgres}','private','closure_taxonomy_semantic_v1','v jsonb'),
('FUNCTION','"private"."closure_taxonomy_try_owner_v1"(a uuid)','{postgres=X/postgres}','private','closure_taxonomy_try_owner_v1','a uuid'),
('FUNCTION','"private"."complete_worker_profile_v1"(p_profile_id uuid, p_review_id uuid, p_displayed_digest text)','{postgres=X/postgres}','private','complete_worker_profile_v1','p_profile_id uuid, p_review_id uuid, p_displayed_digest text'),
('FUNCTION','"private"."current_publication_policy_bundle"(p_policy_id text, p_jurisdiction text, p_at timestamp with time zone)','{postgres=X/postgres}','private','current_publication_policy_bundle','p_policy_id text, p_jurisdiction text, p_at timestamp with time zone'),
('FUNCTION','"private"."data_export_array_v5"(v jsonb, t text)','{postgres=X/postgres}','private','data_export_array_v5','v jsonb, t text'),
('FUNCTION','"private"."data_export_dataset_catalog"()','{postgres=X/postgres}','private','data_export_dataset_catalog',''),
('FUNCTION','"private"."data_export_descriptor"(p_receipt_id uuid, p_account_id uuid)','{postgres=X/postgres}','private','data_export_descriptor','p_receipt_id uuid, p_account_id uuid'),
('FUNCTION','"private"."data_export_lock"(p_receipt_id uuid, p_account_id uuid, p_skip_locked boolean)','{postgres=X/postgres}','private','data_export_lock','p_receipt_id uuid, p_account_id uuid, p_skip_locked boolean'),
('FUNCTION','"private"."data_export_maintenance"(p_batch integer)','{postgres=X/postgres}','private','data_export_maintenance','p_batch integer'),
('FUNCTION','"private"."data_export_policy_binding"()','{postgres=X/postgres}','private','data_export_policy_binding',''),
('FUNCTION','"private"."data_export_projection_sha_v5"()','{postgres=X/postgres}','private','data_export_projection_sha_v5',''),
('FUNCTION','"private"."data_export_scalar_v5"(v jsonb, t text)','{postgres=X/postgres}','private','data_export_scalar_v5','v jsonb, t text'),
('FUNCTION','"private"."data_export_snapshot"(p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone)','{postgres=X/postgres}','private','data_export_snapshot','p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone'),
('FUNCTION','"private"."data_export_task_facts_v5"(v jsonb)','{postgres=X/postgres}','private','data_export_task_facts_v5','v jsonb'),
('FUNCTION','"private"."data_export_worker_areas_v5"(v jsonb)','{postgres=X/postgres}','private','data_export_worker_areas_v5','v jsonb'),
('FUNCTION','"private"."data_export_worker_candidate_v5"(v jsonb)','{postgres=X/postgres}','private','data_export_worker_candidate_v5','v jsonb'),
('FUNCTION','"private"."data_export_worker_provider_capacities_v1"(v jsonb)','{postgres=X/postgres}','private','data_export_worker_provider_capacities_v1','v jsonb'),
('FUNCTION','"private"."dispatch_candidates_v2"(nid uuid, p_limit integer)','{postgres=X/postgres}','private','dispatch_candidates_v2','nid uuid, p_limit integer'),
('FUNCTION','"private"."dispatch_cheap_candidate_admitted"(nid uuid, pid uuid)','{postgres=X/postgres}','private','dispatch_cheap_candidate_admitted','nid uuid, pid uuid'),
('PROCEDURE','"private"."dispatch_drain_v1"(IN p_batch integer, IN p_max_seconds integer)','{postgres=X/postgres}','private','dispatch_drain_v1','IN p_batch integer, IN p_max_seconds integer'),
('FUNCTION','"private"."dispatch_next_wave"(nid uuid)','{postgres=X/postgres}','private','dispatch_next_wave','nid uuid'),
('FUNCTION','"private"."dispatch_tick"(p_batch integer, p_at timestamp with time zone)','{postgres=X/postgres}','private','dispatch_tick','p_batch integer, p_at timestamp with time zone'),
('FUNCTION','"private"."edge_worker_tick_v5"(p_at timestamp with time zone)','{postgres=X/postgres}','private','edge_worker_tick_v5','p_at timestamp with time zone'),
('FUNCTION','"private"."effective_radius_km"(base_radius integer)','{postgres=X/postgres}','private','effective_radius_km','base_radius integer'),
('FUNCTION','"private"."emit_event"(p_recipient uuid, p_role text, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_title text, p_body text, p_dedupe_key text, p_urgency text, p_payload jsonb, p_expires_at timestamp with time zone)','{postgres=X/postgres}','private','emit_event','p_recipient uuid, p_role text, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_title text, p_body text, p_dedupe_key text, p_urgency text, p_payload jsonb, p_expires_at timestamp with time zone'),
('FUNCTION','"private"."enqueue_dispatch"(p_need_id uuid, p_at timestamp with time zone)','{postgres=X/postgres}','private','enqueue_dispatch','p_need_id uuid, p_at timestamp with time zone'),
('FUNCTION','"private"."enqueue_on_need_change"()','{postgres=X/postgres}','private','enqueue_on_need_change',''),
('FUNCTION','"private"."execute_retention_job"(p_job_id uuid, p_attempt_id uuid)','{postgres=X/postgres}','private','execute_retention_job','p_job_id uuid, p_attempt_id uuid'),
('FUNCTION','"private"."expire_lifecycle"(p_at timestamp with time zone)','{postgres=X/postgres}','private','expire_lifecycle','p_at timestamp with time zone'),
('FUNCTION','"private"."finalize_task_replacement"(p_candidate uuid)','{postgres=X/postgres}','private','finalize_task_replacement','p_candidate uuid'),
('FUNCTION','"private"."grant_counterparty_ok"(p_agreement_id uuid, p_granter uuid, p_grantee uuid)','{postgres=X/postgres}','private','grant_counterparty_ok','p_agreement_id uuid, p_granter uuid, p_grantee uuid'),
('FUNCTION','"private"."grant_is_ownable"(p_agreement_id uuid, p_channel text, p_granter uuid)','{postgres=X/postgres}','private','grant_is_ownable','p_agreement_id uuid, p_channel text, p_granter uuid'),
('FUNCTION','"private"."group_agreement_changed_v5"()','{postgres=X/postgres}','private','group_agreement_changed_v5',''),
('FUNCTION','"private"."group_can_send_v5"(g private.group_conversations_v5, u uuid)','{postgres=X/postgres}','private','group_can_send_v5','g private.group_conversations_v5, u uuid'),
('FUNCTION','"private"."group_member_v5"(g private.group_conversations_v5, u uuid)','{postgres=X/postgres}','private','group_member_v5','g private.group_conversations_v5, u uuid'),
('FUNCTION','"private"."group_message_receipt_v5"(m private.group_messages_v5, replayed boolean)','{postgres=X/postgres}','private','group_message_receipt_v5','m private.group_messages_v5, replayed boolean'),
('FUNCTION','"private"."group_need_changed_v5"()','{postgres=X/postgres}','private','group_need_changed_v5',''),
('FUNCTION','"private"."group_sync_agreement_v5"(a public.agreements)','{postgres=X/postgres}','private','group_sync_agreement_v5','a public.agreements'),
('FUNCTION','"private"."guard_ai_fact_schema"()','{postgres=X/postgres}','private','guard_ai_fact_schema',''),
('FUNCTION','"private"."guard_ai_fact_write"()','{postgres=X/postgres}','private','guard_ai_fact_write',''),
('FUNCTION','"private"."guard_ai_proposal_write"()','{postgres=X/postgres}','private','guard_ai_proposal_write',''),
('FUNCTION','"private"."guard_availability_timezone"()','{postgres=X/postgres}','private','guard_availability_timezone',''),
('FUNCTION','"private"."guard_closed_remaining_search_delivery"()','{postgres=X/postgres}','private','guard_closed_remaining_search_delivery',''),
('FUNCTION','"private"."guard_closed_remaining_search_response"()','{postgres=X/postgres}','private','guard_closed_remaining_search_response',''),
('FUNCTION','"private"."guard_media_evidence_asset_v5"()','{postgres=X/postgres}','private','guard_media_evidence_asset_v5',''),
('FUNCTION','"private"."guard_media_evidence_storage_v5"()','{postgres=X/postgres}','private','guard_media_evidence_storage_v5',''),
('FUNCTION','"private"."guard_need_edit_base_marker"()','{postgres=X/postgres}','private','guard_need_edit_base_marker',''),
('FUNCTION','"private"."guard_need_resolved_location_write"()','{postgres=X/postgres}','private','guard_need_resolved_location_write',''),
('FUNCTION','"private"."guard_need_write"()','{postgres=X/postgres}','private','guard_need_write',''),
('FUNCTION','"private"."guard_persistent_availability"()','{postgres=X/postgres}','private','guard_persistent_availability',''),
('FUNCTION','"private"."guard_profile_write"()','{postgres=X/postgres}','private','guard_profile_write',''),
('FUNCTION','"private"."guard_remaining_search_close_fields"()','{postgres=X/postgres}','private','guard_remaining_search_close_fields',''),
('FUNCTION','"private"."guard_requester_identity_writer"()','{postgres=X/postgres}','private','guard_requester_identity_writer',''),
('FUNCTION','"private"."guard_resolved_location_fact"()','{postgres=X/postgres}','private','guard_resolved_location_fact',''),
('FUNCTION','"private"."guard_retention_ai_child"()','{postgres=X/postgres}','private','guard_retention_ai_child',''),
('FUNCTION','"private"."guard_retention_ai_origin"()','{postgres=X/postgres}','private','guard_retention_ai_origin',''),
('FUNCTION','"private"."guard_review_comment_mutation"()','{postgres=X/postgres}','private','guard_review_comment_mutation',''),
('FUNCTION','"private"."guard_review_immutable"()','{postgres=X/postgres}','private','guard_review_immutable',''),
('FUNCTION','"private"."guard_unavailable_identity_requirement_v5"()','{postgres=X/postgres}','private','guard_unavailable_identity_requirement_v5',''),
('FUNCTION','"private"."guard_urgent_need"()','{postgres=X/postgres}','private','guard_urgent_need',''),
('FUNCTION','"private"."guard_wmp_write"()','{postgres=X/postgres}','private','guard_wmp_write',''),
('FUNCTION','"private"."guard_worker_dispatch_clock_v1"()','{postgres=X/postgres}','private','guard_worker_dispatch_clock_v1',''),
('FUNCTION','"private"."guard_worker_equipment_retired_v1"()','{postgres=X/postgres}','private','guard_worker_equipment_retired_v1',''),
('FUNCTION','"private"."guard_worker_fact_authority"()','{postgres=X/postgres}','private','guard_worker_fact_authority',''),
('FUNCTION','"private"."guard_worker_preference_authority"()','{postgres=X/postgres}','private','guard_worker_preference_authority',''),
('FUNCTION','"private"."haversine_km"(lat1 numeric, lng1 numeric, lat2 numeric, lng2 numeric)','{postgres=X/postgres}','private','haversine_km','lat1 numeric, lng1 numeric, lat2 numeric, lng2 numeric'),
('FUNCTION','"private"."home_agreement_facts_v1"()','{postgres=X/postgres}','private','home_agreement_facts_v1',''),
('FUNCTION','"private"."identity_admitted"(p_account uuid)','{postgres=X/postgres}','private','identity_admitted','p_account uuid'),
('FUNCTION','"private"."in_quiet_hours"(p_prefs public.notification_preferences)','{postgres=X/postgres}','private','in_quiet_hours','p_prefs public.notification_preferences'),
('FUNCTION','"private"."inbox_signal_v1"()','{postgres=X/postgres}','private','inbox_signal_v1',''),
('FUNCTION','"private"."invalidate_resolved_location_fact"()','{postgres=X/postgres}','private','invalidate_resolved_location_fact',''),
('FUNCTION','"private"."jsonb_text_array"(p_value jsonb)','{postgres=X/postgres}','private','jsonb_text_array','p_value jsonb'),
('FUNCTION','"private"."location_private_text_valid"(value jsonb, max_length integer)','{postgres=X/postgres}','private','location_private_text_valid','value jsonb, max_length integer'),
('FUNCTION','"private"."location_text_valid"(value jsonb, max_length integer)','{postgres=X/postgres}','private','location_text_valid','value jsonb, max_length integer'),
('FUNCTION','"private"."marketplace_tick"(p_batch integer, p_at timestamp with time zone)','{postgres=X/postgres}','private','marketplace_tick','p_batch integer, p_at timestamp with time zone'),
('FUNCTION','"private"."match_detail"(nid uuid, pid uuid)','{postgres=X/postgres}','private','match_detail','nid uuid, pid uuid'),
('FUNCTION','"private"."match_detail_for_calendar_interval"(nid uuid, pid uuid, s timestamp with time zone, e timestamp with time zone)','{postgres=X/postgres}','private','match_detail_for_calendar_interval','nid uuid, pid uuid, s timestamp with time zone, e timestamp with time zone'),
('FUNCTION','"private"."match_detail_without_calendar"(nid uuid, pid uuid)','{postgres=X/postgres}','private','match_detail_without_calendar','nid uuid, pid uuid'),
('FUNCTION','"private"."materialize_resolved_location"(nid uuid, cid uuid)','{postgres=X/postgres}','private','materialize_resolved_location','nid uuid, cid uuid'),
('FUNCTION','"private"."media_assert_task_edit"(aid uuid, cid uuid)','{postgres=X/postgres}','private','media_assert_task_edit','aid uuid, cid uuid'),
('FUNCTION','"private"."media_asset_document"(a private.owned_media_assets)','{postgres=X/postgres}','private','media_asset_document','a private.owned_media_assets'),
('FUNCTION','"private"."media_evidence_immutable_v5"()','{postgres=X/postgres}','private','media_evidence_immutable_v5',''),
('FUNCTION','"private"."media_evidence_key_v5"(a uuid)','{postgres=X/postgres}','private','media_evidence_key_v5','a uuid'),
('FUNCTION','"private"."media_owner_protected_v5"(a uuid)','{postgres=X/postgres}','private','media_owner_protected_v5','a uuid'),
('FUNCTION','"private"."media_refs_ready"(aid uuid, refs text[])','{postgres=X/postgres}','private','media_refs_ready','aid uuid, refs text[]'),
('FUNCTION','"private"."media_task_refs"(cid uuid)','{postgres=X/postgres}','private','media_task_refs','cid uuid'),
('FUNCTION','"private"."media_write_task_refs"(c public.ai_conversations, refs text[])','{postgres=X/postgres}','private','media_write_task_refs','c public.ai_conversations, refs text[]'),
('FUNCTION','"private"."mutual_cancel_effective_status_v1"(m private.agreement_mutual_cancellations_v1)','{postgres=X/postgres}','private','mutual_cancel_effective_status_v1','m private.agreement_mutual_cancellations_v1'),
('FUNCTION','"private"."mutual_cancel_receipt_v1"(m private.agreement_mutual_cancellations_v1, p_uid uuid)','{postgres=X/postgres}','private','mutual_cancel_receipt_v1','m private.agreement_mutual_cancellations_v1, p_uid uuid'),
('FUNCTION','"private"."mutual_cancel_settle_v1"(p_agreement_id uuid)','{postgres=X/postgres}','private','mutual_cancel_settle_v1','p_agreement_id uuid'),
('FUNCTION','"private"."my_application_state"(p_raw_status text, p_submitted_revision integer, p_current_revision integer, p_need_status text, p_has_agreement boolean)','{postgres=X/postgres}','private','my_application_state','p_raw_status text, p_submitted_revision integer, p_current_revision integer, p_need_status text, p_has_agreement boolean'),
('FUNCTION','"private"."need_candidate_states_v5"(p_need_id uuid)','{postgres=X/postgres}','private','need_candidate_states_v5','p_need_id uuid'),
('FUNCTION','"private"."need_candidate_states_v5"(p_need_id uuid, p_response_ids uuid[])','{postgres=X/postgres}','private','need_candidate_states_v5','p_need_id uuid, p_response_ids uuid[]'),
('FUNCTION','"private"."need_edit_base_marker"(p_need_id uuid)','{postgres=X/postgres}','private','need_edit_base_marker','p_need_id uuid'),
('FUNCTION','"private"."need_full_edit_snapshot"(p_need_id uuid)','{postgres=X/postgres}','private','need_full_edit_snapshot','p_need_id uuid'),
('FUNCTION','"private"."need_location_review_document"(cid uuid)','{postgres=X/postgres}','private','need_location_review_document','cid uuid'),
('FUNCTION','"private"."need_material_snapshot"(p_need_id uuid)','{postgres=X/postgres}','private','need_material_snapshot','p_need_id uuid'),
('FUNCTION','"private"."need_publication_context"(p_need_id uuid, p_expected_revision integer, p_owner uuid)','{postgres=X/postgres}','private','need_publication_context','p_need_id uuid, p_expected_revision integer, p_owner uuid'),
('FUNCTION','"private"."need_publication_fingerprint_snapshot"(p_need_id uuid)','{postgres=X/postgres}','private','need_publication_fingerprint_snapshot','p_need_id uuid'),
('FUNCTION','"private"."need_publication_location_readiness"(p_need_id uuid)','{postgres=X/postgres}','private','need_publication_location_readiness','p_need_id uuid'),
('FUNCTION','"private"."need_search_time_admitted_v1"(p_need_id uuid, p_at timestamp with time zone)','{postgres=X/postgres}','private','need_search_time_admitted_v1','p_need_id uuid, p_at timestamp with time zone'),
('FUNCTION','"private"."need_service_path_categories_v1"(p_need_id uuid)','{postgres=X/postgres}','private','need_service_path_categories_v1','p_need_id uuid'),
('FUNCTION','"private"."need_v2_location_ref_valid"(p_value jsonb)','{postgres=X/postgres}','private','need_v2_location_ref_valid','p_value jsonb'),
('FUNCTION','"private"."needs_sync_taxonomy_category_trigger_fn"()',NULL,'private','needs_sync_taxonomy_category_trigger_fn',''),
('FUNCTION','"private"."normalize_location_point"(value jsonb)','{postgres=X/postgres}','private','normalize_location_point','value jsonb'),
('FUNCTION','"private"."normalize_need_location"(value jsonb)','{postgres=X/postgres}','private','normalize_need_location','value jsonb'),
('FUNCTION','"private"."normalize_resolved_location"(value jsonb, country text, geo jsonb, address text)','{postgres=X/postgres}','private','normalize_resolved_location','value jsonb, country text, geo jsonb, address text'),
('FUNCTION','"private"."normalize_task_geography"(value jsonb)','{postgres=X/postgres}','private','normalize_task_geography','value jsonb'),
('FUNCTION','"private"."notification_copy_v5"(p_text text)','{postgres=X/postgres}','private','notification_copy_v5','p_text text'),
('FUNCTION','"private"."notification_preferences_settings"(p public.notification_preferences)','{postgres=X/postgres}','private','notification_preferences_settings','p public.notification_preferences'),
('FUNCTION','"private"."notification_preferences_write_guard"()','{postgres=X/postgres}','private','notification_preferences_write_guard',''),
('FUNCTION','"private"."own_application_rows"(p_account uuid)','{postgres=X/postgres}','private','own_application_rows','p_account uuid'),
('FUNCTION','"private"."own_task_counts"(a uuid)','{postgres=X/postgres}','private','own_task_counts','a uuid'),
('FUNCTION','"private"."platform_payments_enabled"()','{postgres=X/postgres}','private','platform_payments_enabled',''),
('FUNCTION','"private"."platform_price_add_version"(p_product text, p_expected_latest_version integer, p_amount_minor bigint, p_payer_role text, p_unit_basis text, p_effective_at timestamp with time zone, p_currency text)','{postgres=X/postgres}','private','platform_price_add_version','p_product text, p_expected_latest_version integer, p_amount_minor bigint, p_payer_role text, p_unit_basis text, p_effective_at timestamp with time zone, p_currency text'),
('FUNCTION','"private"."platform_price_canonical"(p_product text, p_version integer, p_amount_minor bigint, p_currency text, p_payer_role text, p_unit_basis text, p_effective_at timestamp with time zone, p_recorded_at timestamp with time zone, p_previous_sha256 text)','{postgres=X/postgres}','private','platform_price_canonical','p_product text, p_version integer, p_amount_minor bigint, p_currency text, p_payer_role text, p_unit_basis text, p_effective_at timestamp with time zone, p_recorded_at timestamp with time zone, p_previous_sha256 text'),
('FUNCTION','"private"."platform_price_list_at"(p_at timestamp with time zone)','{postgres=X/postgres}','private','platform_price_list_at','p_at timestamp with time zone'),
('FUNCTION','"private"."platform_price_versions"()','{postgres=X/postgres}','private','platform_price_versions',''),
('FUNCTION','"private"."pre_v3_application_event"()','{postgres=X/postgres}','private','pre_v3_application_event',''),
('FUNCTION','"private"."profile_trust_visibility_v1"()','{postgres=X/postgres}','private','profile_trust_visibility_v1',''),
('FUNCTION','"private"."provider_capacity_actor_v1"()','{postgres=X/postgres}','private','provider_capacity_actor_v1',''),
('FUNCTION','"private"."provider_capacity_snapshot_v1"(a uuid)','{postgres=X/postgres}','private','provider_capacity_snapshot_v1','a uuid'),
('FUNCTION','"private"."provider_service_capacity_snapshot_v1"(a uuid, cid uuid)','{postgres=X/postgres}','private','provider_service_capacity_snapshot_v1','a uuid, cid uuid'),
('FUNCTION','"private"."provider_service_categories_v1"(a uuid)','{postgres=X/postgres}','private','provider_service_categories_v1','a uuid'),
('FUNCTION','"private"."public_location_point_sanitize"(value jsonb)','{postgres=X/postgres}','private','public_location_point_sanitize','value jsonb'),
('FUNCTION','"private"."public_location_text_sanitize"(value text)','{postgres=X/postgres}','private','public_location_text_sanitize','value text'),
('FUNCTION','"private"."public_topology_sanitize"(value jsonb)','{postgres=X/postgres}','private','public_topology_sanitize','value jsonb'),
('FUNCTION','"private"."publication_policy_bundle_ready"(p_bundle_id uuid, p_jurisdiction text, p_at timestamp with time zone)','{postgres=X/postgres}','private','publication_policy_bundle_ready','p_bundle_id uuid, p_jurisdiction text, p_at timestamp with time zone'),
('FUNCTION','"private"."publication_policy_document"(p_bundle_id uuid)','{postgres=X/postgres}','private','publication_policy_document','p_bundle_id uuid'),
('FUNCTION','"private"."push_preference_suppression_v1"(p_user uuid, p_role text, p_event_type text, p_at timestamp with time zone)','{postgres=X/postgres}','private','push_preference_suppression_v1','p_user uuid, p_role text, p_event_type text, p_at timestamp with time zone'),
('FUNCTION','"private"."push_session_valid"(p_user uuid, p_session uuid)','{postgres=X/postgres}','private','push_session_valid','p_user uuid, p_session uuid'),
('FUNCTION','"private"."push_suppression"(p_delivery public.notification_deliveries)','{postgres=X/postgres}','private','push_suppression','p_delivery public.notification_deliveries'),
('FUNCTION','"private"."qa_ai_assert_actor"(a uuid, nid uuid, rev integer, qid uuid, t text)','{postgres=X/postgres}','private','qa_ai_assert_actor','a uuid, nid uuid, rev integer, qid uuid, t text'),
('FUNCTION','"private"."qa_ai_input_hash"(t text, n uuid, r integer, q uuid, h text)','{postgres=X/postgres}','private','qa_ai_input_hash','t text, n uuid, r integer, q uuid, h text'),
('FUNCTION','"private"."qa_ai_source"(nid uuid, rev integer, qid uuid)','{postgres=X/postgres}','private','qa_ai_source','nid uuid, rev integer, qid uuid'),
('FUNCTION','"private"."qa_ai_status"(a uuid, nid uuid, k uuid)','{postgres=X/postgres}','private','qa_ai_status','a uuid, nid uuid, k uuid'),
('FUNCTION','"private"."r06_prepared_input_owner_v1"(a uuid, c uuid, r uuid, purpose text)','{postgres=X/postgres}','private','r06_prepared_input_owner_v1','a uuid, c uuid, r uuid, purpose text'),
('FUNCTION','"private"."received_reviews_detail_v1"()','{postgres=X/postgres}','private','received_reviews_detail_v1',''),
('FUNCTION','"private"."refresh_worker_calendar_event"(p_agreement_id uuid)','{postgres=X/postgres}','private','refresh_worker_calendar_event','p_agreement_id uuid'),
('FUNCTION','"private"."reject_connection_ledger_mutation"()','{postgres=X/postgres}','private','reject_connection_ledger_mutation',''),
('FUNCTION','"private"."reject_need_publication_decision_mutation"()','{postgres=X/postgres}','private','reject_need_publication_decision_mutation',''),
('FUNCTION','"private"."relative_schedule_end_v5"(p_kind text, p_published_at timestamp with time zone, p_timezone text)','{postgres=X/postgres}','private','relative_schedule_end_v5','p_kind text, p_published_at timestamp with time zone, p_timezone text'),
('FUNCTION','"private"."requester_identity_document"(pid uuid)','{postgres=X/postgres}','private','requester_identity_document','pid uuid'),
('FUNCTION','"private"."require_connection_activation_for_new_agreement"()','{postgres=X/postgres}','private','require_connection_activation_for_new_agreement',''),
('FUNCTION','"private"."require_location_country"(value jsonb)','{postgres=X/postgres}','private','require_location_country','value jsonb'),
('FUNCTION','"private"."resolve_media_snapshot_v5"(owner_id uuid, paths jsonb)','{postgres=X/postgres}','private','resolve_media_snapshot_v5','owner_id uuid, paths jsonb'),
('FUNCTION','"private"."resolved_location_record_valid"(record jsonb, country text, geo jsonb, address text, owner uuid)','{postgres=X/postgres}','private','resolved_location_record_valid','record jsonb, country text, geo jsonb, address text, owner uuid'),
('FUNCTION','"private"."retention_ai_candidate"(p_conversation_id uuid)','{postgres=X/postgres}','private','retention_ai_candidate','p_conversation_id uuid'),
('FUNCTION','"private"."retention_ai_source_ready"()','{postgres=X/postgres}','private','retention_ai_source_ready',''),
('FUNCTION','"private"."retention_execution_binding"()','{postgres=X/postgres}','private','retention_execution_binding',''),
('FUNCTION','"private"."retention_maintenance"(p_batch integer)','{postgres=X/postgres}','private','retention_maintenance','p_batch integer'),
('FUNCTION','"private"."review_comment_input_v1"(p_comment jsonb)','{postgres=X/postgres}','private','review_comment_input_v1','p_comment jsonb'),
('FUNCTION','"private"."review_receipt"(r private.agreement_reviews, replayed boolean)','{postgres=X/postgres}','private','review_receipt','r private.agreement_reviews, replayed boolean'),
('FUNCTION','"private"."review_tag_catalog"()','{postgres=X/postgres}','private','review_tag_catalog',''),
('FUNCTION','"private"."review_tags_valid"(tags text[])','{postgres=X/postgres}','private','review_tags_valid','tags text[]'),
('FUNCTION','"private"."revoke_data_export_receipt"(p_receipt_id uuid, p_account_id uuid)','{postgres=X/postgres}','private','revoke_data_export_receipt','p_receipt_id uuid, p_account_id uuid'),
('FUNCTION','"private"."revoke_push_single_target_v1"(p_admission_id uuid)','{postgres=X/postgres}','private','revoke_push_single_target_v1','p_admission_id uuid'),
('FUNCTION','"private"."rpc_ru4b_record_materiality_decision_service"(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb)','{postgres=X/postgres,service_role=X/postgres}','private','rpc_ru4b_record_materiality_decision_service','p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb'),
('FUNCTION','"private"."rpc_ru4b_record_policy_decision_service"(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb)','{postgres=X/postgres,service_role=X/postgres}','private','rpc_ru4b_record_policy_decision_service','p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb'),
('FUNCTION','"private"."rs_district_at_v1"(lat numeric, lng numeric)',NULL,'private','rs_district_at_v1','lat numeric, lng numeric'),
('FUNCTION','"private"."ru4b_assert_block_authority_ready"(p_worker_account_id uuid, p_requester_account_id uuid)','{postgres=X/postgres}','private','ru4b_assert_block_authority_ready','p_worker_account_id uuid, p_requester_account_id uuid'),
('FUNCTION','"private"."ru4b_assert_numeric_policy_v5"(p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text)','{postgres=X/postgres}','private','ru4b_assert_numeric_policy_v5','p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text'),
('FUNCTION','"private"."ru4b_assert_rate_authority_ready"(p_actor_account_id uuid)','{postgres=X/postgres}','private','ru4b_assert_rate_authority_ready','p_actor_account_id uuid'),
('FUNCTION','"private"."ru4b_content_fingerprint"(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text)','{postgres=X/postgres}','private','ru4b_content_fingerprint','p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text'),
('FUNCTION','"private"."ru4b_exact_materiality"(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text)','{postgres=X/postgres}','private','ru4b_exact_materiality','p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text'),
('FUNCTION','"private"."ru4b_has_exact_policy_allow"(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text)','{postgres=X/postgres}','private','ru4b_has_exact_policy_allow','p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text'),
('FUNCTION','"private"."ru4b_normalized_question_v5"(p_text text)','{postgres=X/postgres}','private','ru4b_normalized_question_v5','p_text text'),
('FUNCTION','"private"."ru4b_public_floor_reason"(p_text text)','{postgres=X/postgres}','private','ru4b_public_floor_reason','p_text text'),
('FUNCTION','"private"."safety_assert_pair"(a uuid, b uuid)','{postgres=X/postgres}','private','safety_assert_pair','a uuid, b uuid'),
('FUNCTION','"private"."safety_event_blocked"(e public.user_activity_events)','{postgres=X/postgres}','private','safety_event_blocked','e public.user_activity_events'),
('FUNCTION','"private"."safety_grant_valid"(a uuid, b uuid, granted timestamp with time zone)','{postgres=X/postgres}','private','safety_grant_valid','a uuid, b uuid, granted timestamp with time zone'),
('FUNCTION','"private"."safety_guard_delivery"()','{postgres=X/postgres}','private','safety_guard_delivery',''),
('FUNCTION','"private"."safety_guard_interaction_write"()','{postgres=X/postgres}','private','safety_guard_interaction_write',''),
('FUNCTION','"private"."safety_pair_blocked"(a uuid, b uuid)','{postgres=X/postgres}','private','safety_pair_blocked','a uuid, b uuid'),
('FUNCTION','"private"."safety_pair_key"(a uuid, b uuid)','{postgres=X/postgres}','private','safety_pair_key','a uuid, b uuid'),
('FUNCTION','"private"."safety_report_context_allowed"(actor uuid, target uuid, nid uuid, aid uuid)','{postgres=X/postgres}','private','safety_report_context_allowed','actor uuid, target uuid, nid uuid, aid uuid'),
('FUNCTION','"private"."sanitize_need_geography_public_topology"()','{postgres=X/postgres}','private','sanitize_need_geography_public_topology',''),
('FUNCTION','"private"."set_updated_at"()','{postgres=X/postgres}','private','set_updated_at',''),
('FUNCTION','"private"."stage_task_replacement"(p_conversation_id uuid, p_requester_profile_id uuid, p_client_request_id text, p_replacement jsonb)','{postgres=X/postgres}','private','stage_task_replacement','p_conversation_id uuid, p_requester_profile_id uuid, p_client_request_id text, p_replacement jsonb'),
('FUNCTION','"private"."stale_response_capacity_v1"(a uuid, r uuid, v integer, c uuid)','{postgres=X/postgres}','private','stale_response_capacity_v1','a uuid, r uuid, v integer, c uuid'),
('FUNCTION','"private"."support_allowed_actions_v5"(c private.support_cases_v5, u uuid, g integer)','{postgres=X/postgres}','private','support_allowed_actions_v5','c private.support_cases_v5, u uuid, g integer'),
('FUNCTION','"private"."support_auth_v5"(expected uuid)','{postgres=X/postgres}','private','support_auth_v5','expected uuid'),
('FUNCTION','"private"."support_capture_media_v5"(cid uuid, ver integer, snapshot jsonb)','{postgres=X/postgres}','private','support_capture_media_v5','cid uuid, ver integer, snapshot jsonb'),
('FUNCTION','"private"."support_case_guard_v5"()','{postgres=X/postgres}','private','support_case_guard_v5',''),
('FUNCTION','"private"."support_command_document_v5"(a uuid, k uuid)','{postgres=X/postgres}','private','support_command_document_v5','a uuid, k uuid'),
('FUNCTION','"private"."support_command_key_v5"(a uuid, k uuid)','{postgres=X/postgres}','private','support_command_key_v5','a uuid, k uuid'),
('FUNCTION','"private"."support_decision_document_v5"(d private.support_decisions_v5)','{postgres=X/postgres}','private','support_decision_document_v5','d private.support_decisions_v5'),
('FUNCTION','"private"."support_event_document_v5"(e private.support_events_v5)','{postgres=X/postgres}','private','support_event_document_v5','e private.support_events_v5'),
('FUNCTION','"private"."support_immutable_v5"()','{postgres=X/postgres}','private','support_immutable_v5',''),
('FUNCTION','"private"."support_operator_key_v5"()','{postgres=X/postgres}','private','support_operator_key_v5',''),
('FUNCTION','"private"."support_operator_revision_v5"(a uuid)','{postgres=X/postgres}','private','support_operator_revision_v5','a uuid'),
('FUNCTION','"private"."support_reference_v5"(a uuid, v jsonb)','{postgres=X/postgres}','private','support_reference_v5','a uuid, v jsonb'),
('FUNCTION','"private"."support_safe_exit_v5"(a uuid, b uuid)','{postgres=X/postgres}','private','support_safe_exit_v5','a uuid, b uuid'),
('FUNCTION','"private"."support_safety_capture_v5"()','{postgres=X/postgres}','private','support_safety_capture_v5',''),
('FUNCTION','"private"."support_safety_case_v5"(r private.safety_reports, p_historical boolean)','{postgres=X/postgres}','private','support_safety_case_v5','r private.safety_reports, p_historical boolean'),
('FUNCTION','"private"."support_safety_closure_v5"()','{postgres=X/postgres}','private','support_safety_closure_v5',''),
('FUNCTION','"private"."sync_need_completion"(p_need_id uuid)','{postgres=X/postgres}','private','sync_need_completion','p_need_id uuid'),
('FUNCTION','"private"."sync_worker_skills_to_taxonomy_capabilities"(p_account_id uuid, p_skills text[])','{postgres=X/postgres}','private','sync_worker_skills_to_taxonomy_capabilities','p_account_id uuid, p_skills text[]'),
('FUNCTION','"private"."task_replacement_material"(p_need uuid)','{postgres=X/postgres}','private','task_replacement_material','p_need uuid'),
('FUNCTION','"private"."task_replacement_origin"(p_need_id uuid)','{postgres=X/postgres}','private','task_replacement_origin','p_need_id uuid'),
('FUNCTION','"private"."taxonomy_admission_fingerprint_v1"()','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_admission_fingerprint_v1',''),
('FUNCTION','"private"."taxonomy_ai_catalog_context_v1"(p_execution_location_mode text, p_limit integer, p_after_key text)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_ai_catalog_context_v1','p_execution_location_mode text, p_limit integer, p_after_key text'),
('FUNCTION','"private"."taxonomy_ai_claim_review_v1"(p_original_task text, p_claim jsonb)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_ai_claim_review_v1','p_original_task text, p_claim jsonb'),
('FUNCTION','"private"."taxonomy_apply_reviewed_capture_v2"(p_capture jsonb, p_purpose text, p_expected jsonb, p_request_key uuid)','{postgres=X/postgres}','private','taxonomy_apply_reviewed_capture_v2','p_capture jsonb, p_purpose text, p_expected jsonb, p_request_key uuid'),
('FUNCTION','"private"."taxonomy_browse_children_v1"(p_scope text, p_parent_id uuid, p_limit integer, p_offset integer)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_browse_children_v1','p_scope text, p_parent_id uuid, p_limit integer, p_offset integer'),
('FUNCTION','"private"."taxonomy_capability_tier_inherited_v1"(p_need_id uuid, p_need_revision integer, p_worker_account_id uuid)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_capability_tier_inherited_v1','p_need_id uuid, p_need_revision integer, p_worker_account_id uuid'),
('FUNCTION','"private"."taxonomy_capability_tier_v1"(p_need_id uuid, p_need_revision integer, p_worker_account_id uuid)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_capability_tier_v1','p_need_id uuid, p_need_revision integer, p_worker_account_id uuid'),
('FUNCTION','"private"."taxonomy_catalog_snapshot_v2"()','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_catalog_snapshot_v2',''),
('FUNCTION','"private"."taxonomy_category_path_valid_v1"(p_category_id uuid)','{postgres=X/postgres}','private','taxonomy_category_path_valid_v1','p_category_id uuid'),
('FUNCTION','"private"."taxonomy_check_standard_coverage_v1"()','{postgres=X/postgres}','private','taxonomy_check_standard_coverage_v1',''),
('FUNCTION','"private"."taxonomy_commit_signed_capture_v2"(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid)','{postgres=X/postgres}','private','taxonomy_commit_signed_capture_v2','p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid'),
('FUNCTION','"private"."taxonomy_execution_scope_v1"(p_location_mode text)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_execution_scope_v1','p_location_mode text'),
('FUNCTION','"private"."taxonomy_existing_ai_category_preview_v1"(p_ai_category text, p_public_description text, p_explicit_required_skills text[])','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_existing_ai_category_preview_v1','p_ai_category text, p_public_description text, p_explicit_required_skills text[]'),
('FUNCTION','"private"."taxonomy_existing_ai_scoped_preview_v1"(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[])','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_existing_ai_scoped_preview_v1','p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[]'),
('FUNCTION','"private"."taxonomy_first_plan_complete_receipt_v1"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_safety text, p_turn jsonb, p_taxonomy_plan jsonb, p_completion_digest text, p_was_completed boolean)','{postgres=X/postgres}','private','taxonomy_first_plan_complete_receipt_v1','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_safety text, p_turn jsonb, p_taxonomy_plan jsonb, p_completion_digest text, p_was_completed boolean'),
('FUNCTION','"private"."taxonomy_first_plan_input_digest_v1"(p_writer text, p_arguments jsonb)','{postgres=X/postgres}','private','taxonomy_first_plan_input_digest_v1','p_writer text, p_arguments jsonb'),
('FUNCTION','"private"."taxonomy_first_plan_lock_v1"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text)','{postgres=X/postgres}','private','taxonomy_first_plan_lock_v1','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text'),
('FUNCTION','"private"."taxonomy_guard_parent_move_v1"()','{postgres=X/postgres}','private','taxonomy_guard_parent_move_v1',''),
('FUNCTION','"private"."taxonomy_handoff_compatible_v1"(need_handoff jsonb, worker_handoff jsonb)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_handoff_compatible_v1','need_handoff jsonb, worker_handoff jsonb'),
('FUNCTION','"private"."taxonomy_handoff_display_v1"(p jsonb)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_handoff_display_v1','p jsonb'),
('FUNCTION','"private"."taxonomy_handoff_fit_v1"(p_need_id uuid, p_worker_account_id uuid)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_handoff_fit_v1','p_need_id uuid, p_worker_account_id uuid'),
('FUNCTION','"private"."taxonomy_handoff_valid_v1"(p_value jsonb)','{postgres=X/postgres}','private','taxonomy_handoff_valid_v1','p_value jsonb'),
('FUNCTION','"private"."taxonomy_lock_bound_catalog_v2"(p_version bigint, p_fingerprint text)','{postgres=X/postgres}','private','taxonomy_lock_bound_catalog_v2','p_version bigint, p_fingerprint text'),
('FUNCTION','"private"."taxonomy_natural_task_preview_v1"(p_task text)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_natural_task_preview_v1','p_task text'),
('FUNCTION','"private"."taxonomy_need_classification_digest_v2"(p_account_id uuid, p_conversation_id uuid)','{postgres=X/postgres}','private','taxonomy_need_classification_digest_v2','p_account_id uuid, p_conversation_id uuid'),
('FUNCTION','"private"."taxonomy_need_mixed_declared_v2"(p_need_id uuid)','{postgres=X/postgres}','private','taxonomy_need_mixed_declared_v2','p_need_id uuid'),
('FUNCTION','"private"."taxonomy_need_review_facts_v2"(p_review jsonb)','{postgres=X/postgres}','private','taxonomy_need_review_facts_v2','p_review jsonb'),
('FUNCTION','"private"."taxonomy_need_scope_admitted_v2"(p_need_id uuid, p_scope text)','{postgres=X/postgres}','private','taxonomy_need_scope_admitted_v2','p_need_id uuid, p_scope text'),
('FUNCTION','"private"."taxonomy_normalize_v1"(p_value text)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_normalize_v1','p_value text'),
('FUNCTION','"private"."taxonomy_pending_saved_event_v1"()','{postgres=X/postgres}','private','taxonomy_pending_saved_event_v1',''),
('FUNCTION','"private"."taxonomy_preserve_review_handoff_v1"(p jsonb, account_id uuid, conversation_id uuid)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_preserve_review_handoff_v1','p jsonb, account_id uuid, conversation_id uuid'),
('FUNCTION','"private"."taxonomy_preview_v1"(p_label text)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_preview_v1','p_label text'),
('FUNCTION','"private"."taxonomy_queue_review_after_save_v1"()','{postgres=X/postgres}','private','taxonomy_queue_review_after_save_v1',''),
('FUNCTION','"private"."taxonomy_reconcile_pending_reviews_v1"(p_limit integer)','{postgres=X/postgres}','private','taxonomy_reconcile_pending_reviews_v1','p_limit integer'),
('FUNCTION','"private"."taxonomy_register_low_risk_v1"(p_label text, p_policy_decision text, p_requester_reviewed boolean)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_register_low_risk_v1','p_label text, p_policy_decision text, p_requester_reviewed boolean'),
('FUNCTION','"private"."taxonomy_requirement_tier_inherited_v1"(p_req uuid, p_worker_account_id uuid)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_requirement_tier_inherited_v1','p_req uuid, p_worker_account_id uuid'),
('FUNCTION','"private"."taxonomy_resolve_turn_catalog_v1"(p_hint_id uuid, p_input_digest text, p_anchors jsonb, p_safety text)','{postgres=X/postgres}','private','taxonomy_resolve_turn_catalog_v1','p_hint_id uuid, p_input_digest text, p_anchors jsonb, p_safety text'),
('FUNCTION','"private"."taxonomy_resolved_turn_proposals_v1"(h private.work_taxonomy_gemini_turn_hints_v1)','{postgres=X/postgres}','private','taxonomy_resolved_turn_proposals_v1','h private.work_taxonomy_gemini_turn_hints_v1'),
('FUNCTION','"private"."taxonomy_review_candidate_projection_v2"(p_purpose text, p_services jsonb, p_service_modes jsonb, p_owner_account_id uuid, p_conversation_id uuid)','{postgres=X/postgres}','private','taxonomy_review_candidate_projection_v2','p_purpose text, p_services jsonb, p_service_modes jsonb, p_owner_account_id uuid, p_conversation_id uuid'),
('FUNCTION','"private"."taxonomy_review_exact_projection_v1"(p_purpose text, p_services jsonb, p_service_modes jsonb)','{postgres=X/postgres}','private','taxonomy_review_exact_projection_v1','p_purpose text, p_services jsonb, p_service_modes jsonb'),
('FUNCTION','"private"."taxonomy_risk_triage_v1"(p_label text)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_risk_triage_v1','p_label text'),
('FUNCTION','"private"."taxonomy_scope_fit_v2"(p_need_id uuid, p_worker_account_id uuid, p_scope text)','{postgres=X/postgres}','private','taxonomy_scope_fit_v2','p_need_id uuid, p_worker_account_id uuid, p_scope text'),
('FUNCTION','"private"."taxonomy_service_ancestors_v2"(p_category_id uuid, p_scope text)','{postgres=X/postgres}','private','taxonomy_service_ancestors_v2','p_category_id uuid, p_scope text'),
('FUNCTION','"private"."taxonomy_service_meaning_ids_v1"(p_label text)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_service_meaning_ids_v1','p_label text'),
('FUNCTION','"private"."taxonomy_service_needs_disambiguation_v1"(p_label text)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_service_needs_disambiguation_v1','p_label text'),
('FUNCTION','"private"."taxonomy_service_path_witness_v2"(p_category_id uuid, p_scope text)','{postgres=X/postgres}','private','taxonomy_service_path_witness_v2','p_category_id uuid, p_scope text'),
('FUNCTION','"private"."taxonomy_signed_binding_requeue_v1"()','{postgres=X/postgres}','private','taxonomy_signed_binding_requeue_v1',''),
('FUNCTION','"private"."taxonomy_turn_category_identity_v1"(p_category uuid)','{postgres=X/postgres}','private','taxonomy_turn_category_identity_v1','p_category uuid'),
('FUNCTION','"private"."taxonomy_validate_capture_v2"(p_capture jsonb, p_purpose text, p_expected jsonb)','{postgres=X/postgres}','private','taxonomy_validate_capture_v2','p_capture jsonb, p_purpose text, p_expected jsonb'),
('FUNCTION','"private"."taxonomy_worker_scoped_capability_preview_v1"(p_execution_location_mode text, p_skill_label text)','{postgres=X/postgres,service_role=X/postgres}','private','taxonomy_worker_scoped_capability_preview_v1','p_execution_location_mode text, p_skill_label text'),
('FUNCTION','"private"."text_has_contact_v1"(t text)',NULL,'private','text_has_contact_v1','t text'),
('FUNCTION','"private"."tg_worker_calendar_agreement_update"()','{postgres=X/postgres}','private','tg_worker_calendar_agreement_update',''),
('FUNCTION','"private"."tg_worker_calendar_version_insert"()','{postgres=X/postgres}','private','tg_worker_calendar_version_insert',''),
('FUNCTION','"private"."trg_wake_push_worker_on_delivery"()','{postgres=X/postgres}','private','trg_wake_push_worker_on_delivery',''),
('FUNCTION','"private"."validate_need_v2_fact"(p_key text, p_value jsonb)','{postgres=X/postgres}','private','validate_need_v2_fact','p_key text, p_value jsonb'),
('FUNCTION','"private"."validate_need_v2_fact_pre_country"(p_key text, p_value jsonb)','{postgres=X/postgres}','private','validate_need_v2_fact_pre_country','p_key text, p_value jsonb'),
('FUNCTION','"private"."validate_need_v2_fact_pre_fastest_retirement"(p_key text, p_value jsonb)','{postgres=X/postgres}','private','validate_need_v2_fact_pre_fastest_retirement','p_key text, p_value jsonb'),
('FUNCTION','"private"."validate_need_v2_fact_pre_location"(p_key text, p_value jsonb)','{postgres=X/postgres}','private','validate_need_v2_fact_pre_location','p_key text, p_value jsonb'),
('FUNCTION','"private"."validate_worker_areas_v1"(areas jsonb)','{postgres=X/postgres}','private','validate_worker_areas_v1','areas jsonb'),
('FUNCTION','"private"."viewer_same_world"(p_account_id uuid)','{postgres=X/postgres,authenticated=X/postgres}','private','viewer_same_world','p_account_id uuid'),
('FUNCTION','"private"."wake_push_worker"()','{postgres=X/postgres}','private','wake_push_worker',''),
('FUNCTION','"private"."work_trust_counts_v1"(p_profile_id uuid)','{postgres=X/postgres}','private','work_trust_counts_v1','p_profile_id uuid'),
('FUNCTION','"private"."worker_ai_area_source_continuity_v1"()','{postgres=X/postgres}','private','worker_ai_area_source_continuity_v1',''),
('FUNCTION','"private"."worker_ai_document"(cid uuid)','{postgres=X/postgres}','private','worker_ai_document','cid uuid'),
('FUNCTION','"private"."worker_ai_initial"(aid uuid)','{postgres=X/postgres}','private','worker_ai_initial','aid uuid'),
('FUNCTION','"private"."worker_ai_patch"(base jsonb, patch jsonb, pid uuid, aid uuid, manual boolean)','{postgres=X/postgres}','private','worker_ai_patch','base jsonb, patch jsonb, pid uuid, aid uuid, manual boolean'),
('FUNCTION','"private"."worker_ai_service_mode_context_v1"(p_account_id uuid, p_conversation_id uuid)','{postgres=X/postgres}','private','worker_ai_service_mode_context_v1','p_account_id uuid, p_conversation_id uuid'),
('FUNCTION','"private"."worker_ai_source"(aid uuid)','{postgres=X/postgres}','private','worker_ai_source','aid uuid'),
('FUNCTION','"private"."worker_ai_source_hash"(aid uuid)','{postgres=X/postgres}','private','worker_ai_source_hash','aid uuid'),
('FUNCTION','"private"."worker_ai_turn_document"(tid uuid)','{postgres=X/postgres}','private','worker_ai_turn_document','tid uuid'),
('FUNCTION','"private"."worker_ai_turn_recovery_v5"(aid uuid, cid uuid, request_id uuid)','{postgres=X/postgres}','private','worker_ai_turn_recovery_v5','aid uuid, cid uuid, request_id uuid'),
('FUNCTION','"private"."worker_area_city_key_v1"(value text)','{postgres=X/postgres}','private','worker_area_city_key_v1','value text'),
('FUNCTION','"private"."worker_area_fit_v1"(areas jsonb, mode text, country text, city text, lat numeric, lng numeric)','{postgres=X/postgres}','private','worker_area_fit_v1','areas jsonb, mode text, country text, city text, lat numeric, lng numeric'),
('FUNCTION','"private"."worker_availability_document"(pid uuid)','{postgres=X/postgres}','private','worker_availability_document','pid uuid'),
('FUNCTION','"private"."worker_bind_confirmed_review_v1"(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_profile_id uuid)','{postgres=X/postgres}','private','worker_bind_confirmed_review_v1','p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_profile_id uuid'),
('FUNCTION','"private"."worker_calendar_conflict"(p_worker_profile_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_exclude_agreement_id uuid)','{postgres=X/postgres}','private','worker_calendar_conflict','p_worker_profile_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_exclude_agreement_id uuid'),
('FUNCTION','"private"."worker_capacity_document"(pid uuid)','{postgres=X/postgres}','private','worker_capacity_document','pid uuid'),
('FUNCTION','"private"."worker_dispatch_time_admitted"(nid uuid, pid uuid)','{postgres=X/postgres}','private','worker_dispatch_time_admitted','nid uuid, pid uuid'),
('FUNCTION','"private"."worker_location_document"(pid uuid)','{postgres=X/postgres}','private','worker_location_document','pid uuid'),
('FUNCTION','"private"."worker_need_fit_v1"(nid uuid, pid uuid, p_first_refusal boolean)','{postgres=X/postgres}','private','worker_need_fit_v1','nid uuid, pid uuid, p_first_refusal boolean'),
('FUNCTION','"private"."worker_need_geo_area_v1"(n public.needs, p public.app_profiles, OUT area boolean, OUT dist numeric, OUT radius numeric)','{postgres=X/postgres}','private','worker_need_geo_area_v1','n public.needs, p public.app_profiles, OUT area boolean, OUT dist numeric, OUT radius numeric'),
('FUNCTION','"private"."worker_need_match_v1"(nid uuid, pid uuid)','{postgres=X/postgres}','private','worker_need_match_v1','nid uuid, pid uuid'),
('FUNCTION','"private"."worker_need_time_tier_v1"(nid uuid, pid uuid)','{postgres=X/postgres}','private','worker_need_time_tier_v1','nid uuid, pid uuid'),
('FUNCTION','"private"."worker_profile_sync_taxonomy_capabilities_trg_fn"()',NULL,'private','worker_profile_sync_taxonomy_capabilities_trg_fn',''),
('FUNCTION','"private"."worker_provider_capacity_bind_review_v1"()','{postgres=X/postgres}','private','worker_provider_capacity_bind_review_v1',''),
('FUNCTION','"private"."worker_provider_capacity_context_v1"(a uuid, c uuid, modes jsonb)','{postgres=X/postgres}','private','worker_provider_capacity_context_v1','a uuid, c uuid, modes jsonb'),
('FUNCTION','"private"."worker_provider_capacity_draft_next_v1"(old_draft jsonb, skills jsonb, ctx jsonb, changes jsonb, body text)','{postgres=X/postgres}','private','worker_provider_capacity_draft_next_v1','old_draft jsonb, skills jsonb, ctx jsonb, changes jsonb, body text'),
('FUNCTION','"private"."worker_provider_capacity_review_v1"(a uuid, c uuid, doc jsonb)','{postgres=X/postgres}','private','worker_provider_capacity_review_v1','a uuid, c uuid, doc jsonb'),
('FUNCTION','"private"."worker_region_districts_v1"(code text)',NULL,'private','worker_region_districts_v1','code text'),
('FUNCTION','"private"."worker_region_label_v1"(code text)',NULL,'private','worker_region_label_v1','code text'),
('FUNCTION','"private"."worker_remote_only_activation_ready_v1"(p_account uuid, p_skills text[])','{postgres=X/postgres}','private','worker_remote_only_activation_ready_v1','p_account uuid, p_skills text[]'),
('FUNCTION','"private"."worker_remote_review_ready_v1"(p_review jsonb)','{postgres=X/postgres}','private','worker_remote_review_ready_v1','p_review jsonb'),
('FUNCTION','"private"."worker_saved_areas_v1"(aid uuid)','{postgres=X/postgres}','private','worker_saved_areas_v1','aid uuid'),
('FUNCTION','"private"."worker_saved_remote_only_v1"(aid uuid)','{postgres=X/postgres}','private','worker_saved_remote_only_v1','aid uuid'),
('FUNCTION','"public"."covered_slots"(n public.needs)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','covered_slots','n public.needs'),
('FUNCTION','"public"."discovery_fold_v1"(value text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','discovery_fold_v1','value text'),
('FUNCTION','"public"."discovery_for_me_categories_v1"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','discovery_for_me_categories_v1',''),
('FUNCTION','"public"."discovery_for_me_state_v1"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','discovery_for_me_state_v1',''),
('FUNCTION','"public"."discovery_for_me_v1"(p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','discovery_for_me_v1','p_need_id uuid'),
('FUNCTION','"public"."discovery_remote_admitted_v1"(p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','discovery_remote_admitted_v1','p_need_id uuid'),
('FUNCTION','"public"."fn_is_party"(p_agreement_id uuid, p_uid uuid)','{postgres=X/postgres,service_role=X/postgres}','public','fn_is_party','p_agreement_id uuid, p_uid uuid'),
('FUNCTION','"public"."fn_need_covered_slots"(p_need_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','fn_need_covered_slots','p_need_id uuid'),
('FUNCTION','"public"."fn_need_urgency"(p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','fn_need_urgency','p_need_id uuid'),
('FUNCTION','"public"."fn_safety_need_grant_valid"(p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','fn_safety_need_grant_valid','p_need_id uuid'),
('FUNCTION','"public"."handle_uskoci_auth_user_created"()','{postgres=X/postgres,supabase_auth_admin=X/postgres,service_role=X/postgres}','public','handle_uskoci_auth_user_created',''),
('FUNCTION','"public"."handle_uskoci_auth_user_updated"()','{postgres=X/postgres,supabase_auth_admin=X/postgres,service_role=X/postgres}','public','handle_uskoci_auth_user_updated',''),
('FUNCTION','"public"."is_my_task"(p_need_id uuid)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','is_my_task','p_need_id uuid'),
('FUNCTION','"public"."metadata_text_array"(value jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','metadata_text_array','value jsonb'),
('FUNCTION','"public"."my_cloud_profile_bundle"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','my_cloud_profile_bundle',''),
('FUNCTION','"public"."need_relative_schedule_end_v1"(p_kind text, p_published timestamp with time zone, p_timezone text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','need_relative_schedule_end_v1','p_kind text, p_published timestamp with time zone, p_timezone text'),
('FUNCTION','"public"."need_time_open_v1"(p_kind text, p_starts timestamp with time zone, p_ends timestamp with time zone, p_published timestamp with time zone, p_timezone text, p_at timestamp with time zone)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','need_time_open_v1','p_kind text, p_starts timestamp with time zone, p_ends timestamp with time zone, p_published timestamp with time zone, p_timezone text, p_at timestamp with time zone'),
('FUNCTION','"public"."p6_discovery_area"(area text, city text, remote boolean)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','p6_discovery_area','area text, city text, remote boolean'),
('FUNCTION','"public"."p6_discovery_civil"(value text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','p6_discovery_civil','value text'),
('FUNCTION','"public"."p6_discovery_days"(kind text, starts timestamp with time zone, ends timestamp with time zone, zone text, anchor_at timestamp with time zone)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','p6_discovery_days','kind text, starts timestamp with time zone, ends timestamp with time zone, zone text, anchor_at timestamp with time zone'),
('FUNCTION','"public"."p6_discovery_key"(value text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','p6_discovery_key','value text'),
('FUNCTION','"public"."p6_discovery_trim"(value text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','p6_discovery_trim','value text'),
('FUNCTION','"public"."p6_discovery_unquote"(value text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','p6_discovery_unquote','value text'),
('FUNCTION','"public"."rls_auto_enable"()','{postgres=X/postgres,service_role=X/postgres}','public','rls_auto_enable',''),
('FUNCTION','"public"."rpc_abandon_worker_ai"(p_conversation_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_abandon_worker_ai','p_conversation_id uuid'),
('FUNCTION','"public"."rpc_accept_ai_task_review"(p_review_id uuid, p_displayed_content_digest text, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_accept_ai_task_review','p_review_id uuid, p_displayed_content_digest text, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_accept_legal_bundle"(p_client_request_id text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_accept_legal_bundle','p_client_request_id text'),
('FUNCTION','"public"."rpc_accept_reviewed_legal_bundle"(p_client_request_id text, p_terms_sha256 text, p_privacy_sha256 text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_accept_reviewed_legal_bundle','p_client_request_id text, p_terms_sha256 text, p_privacy_sha256 text'),
('FUNCTION','"public"."rpc_admit_account_lineage_service"(p_account_id uuid, p_lineage text, p_reason text, p_source_ref text, p_expected_revision integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_admit_account_lineage_service','p_account_id uuid, p_lineage text, p_reason text, p_source_ref text, p_expected_revision integer'),
('FUNCTION','"public"."rpc_agreement_cancellation_v1"(p_agreement_ids uuid[])','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_agreement_cancellation_v1','p_agreement_ids uuid[]'),
('FUNCTION','"public"."rpc_agreement_invalidation_visible_v1"(p_agreement_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_agreement_invalidation_visible_v1','p_agreement_id uuid'),
('FUNCTION','"public"."rpc_agreement_mutual_cancel_v1"(p_agreement_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_agreement_mutual_cancel_v1','p_agreement_id uuid'),
('FUNCTION','"public"."rpc_agreement_photo_read_service_v5"(p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_agreement_photo_read_service_v5','p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid'),
('FUNCTION','"public"."rpc_agreement_photo_upload_service_v5"(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_agreement_photo_upload_service_v5','p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb'),
('FUNCTION','"public"."rpc_agreement_voice_read_service_v1"(p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_agreement_voice_read_service_v1','p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid'),
('FUNCTION','"public"."rpc_agreement_voice_upload_service_v1"(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_agreement_voice_upload_service_v1','p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb'),
('FUNCTION','"public"."rpc_ai_abandon_need_conversation_v2"(p_conversation_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ai_abandon_need_conversation_v2','p_conversation_id uuid'),
('FUNCTION','"public"."rpc_ai_apply_interview_turn_service"(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_apply_interview_turn_service','p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb'),
('FUNCTION','"public"."rpc_ai_apply_interview_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_apply_interview_turn_v2_service','p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb'),
('FUNCTION','"public"."rpc_ai_apply_legacy_need_turn_service"(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_apply_legacy_need_turn_service','p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb'),
('FUNCTION','"public"."rpc_ai_cancel_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ai_cancel_need_turn_v2','p_conversation_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_ai_claim_need_location_turn_v1_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text, p_location_context jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_claim_need_location_turn_v1_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text, p_location_context jsonb'),
('FUNCTION','"public"."rpc_ai_claim_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_claim_need_turn_v2_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text'),
('FUNCTION','"public"."rpc_ai_complete_need_location_turn_v1_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_complete_need_location_turn_v1_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text'),
('FUNCTION','"public"."rpc_ai_complete_need_location_turn_with_first_plan_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text, p_taxonomy_plan jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_complete_need_location_turn_with_first_plan_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text, p_taxonomy_plan jsonb'),
('FUNCTION','"public"."rpc_ai_complete_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_complete_need_turn_v2_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb'),
('FUNCTION','"public"."rpc_ai_complete_need_turn_with_first_plan_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_taxonomy_plan jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_complete_need_turn_with_first_plan_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_taxonomy_plan jsonb'),
('FUNCTION','"public"."rpc_ai_confirm_fact"(p_fact_id uuid)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_ai_confirm_fact','p_fact_id uuid'),
('FUNCTION','"public"."rpc_ai_correct_fact"(p_fact_id uuid, p_value text)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_ai_correct_fact','p_fact_id uuid, p_value text'),
('FUNCTION','"public"."rpc_ai_correct_fact_v2"(p_fact_id uuid, p_value jsonb, p_display_value text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ai_correct_fact_v2','p_fact_id uuid, p_value jsonb, p_display_value text'),
('FUNCTION','"public"."rpc_ai_dispatch_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_dispatch_need_turn_v2_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_ai_dispatch_prepared_input_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input_sha256 text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_dispatch_prepared_input_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input_sha256 text'),
('FUNCTION','"public"."rpc_ai_fail_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_fail_need_turn_v2_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_ai_need_review_v2"(p_conversation_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ai_need_review_v2','p_conversation_id uuid'),
('FUNCTION','"public"."rpc_ai_open_conversation"(p_purpose text)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_ai_open_conversation','p_purpose text'),
('FUNCTION','"public"."rpc_ai_open_need_conversation_owned_v2"(p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ai_open_need_conversation_owned_v2','p_client_request_id uuid'),
('FUNCTION','"public"."rpc_ai_open_need_conversation_v2"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ai_open_need_conversation_v2',''),
('FUNCTION','"public"."rpc_ai_open_need_edit_conversation_v2"(p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ai_open_need_edit_conversation_v2','p_need_id uuid'),
('FUNCTION','"public"."rpc_ai_prepare_input_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_prepare_input_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input jsonb'),
('FUNCTION','"public"."rpc_ai_propose_fact"(p_conversation_id uuid, p_fact_key text, p_fact_value jsonb, p_source text, p_scope text, p_confidence numeric, p_evidence text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_propose_fact','p_conversation_id uuid, p_fact_key text, p_fact_value jsonb, p_source text, p_scope text, p_confidence numeric, p_evidence text'),
('FUNCTION','"public"."rpc_ai_publish_need"(p_conversation_id uuid, p_profile_id uuid)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_ai_publish_need','p_conversation_id uuid, p_profile_id uuid'),
('FUNCTION','"public"."rpc_ai_read_first_plan_completion_service"(p_writer text, p_arguments jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_read_first_plan_completion_service','p_writer text, p_arguments jsonb'),
('FUNCTION','"public"."rpc_ai_read_need_location_turn_v1"(p_conversation_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ai_read_need_location_turn_v1','p_conversation_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_ai_read_need_location_turn_v1_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_read_need_location_turn_v1_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_ai_read_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ai_read_need_turn_v2','p_conversation_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_ai_read_prepared_input_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_purpose text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_read_prepared_input_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_purpose text'),
('FUNCTION','"public"."rpc_ai_recover_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ai_recover_need_turn_v2','p_conversation_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_ai_test_budget_report_service"()','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_test_budget_report_service',''),
('FUNCTION','"public"."rpc_ai_test_budget_reserve_service"(p_account_id uuid, p_operation_id uuid, p_kind text, p_max_cost_microusd bigint)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_test_budget_reserve_service','p_account_id uuid, p_operation_id uuid, p_kind text, p_max_cost_microusd bigint'),
('FUNCTION','"public"."rpc_ai_test_record_usage_service"(p_operation_id uuid, p_model text, p_prompt_tokens integer, p_output_tokens integer, p_total_tokens integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_test_record_usage_service','p_operation_id uuid, p_model text, p_prompt_tokens integer, p_output_tokens integer, p_total_tokens integer'),
('FUNCTION','"public"."rpc_ai_test_release_unused_reservation_service"(p_operation_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_test_release_unused_reservation_service','p_operation_id uuid'),
('FUNCTION','"public"."rpc_ai_test_settle_audio_service"(p_operation_id uuid, p_audio_bytes bigint, p_transcript_chars integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ai_test_settle_audio_service','p_operation_id uuid, p_audio_bytes bigint, p_transcript_chars integer'),
('FUNCTION','"public"."rpc_apply_profile_avatar"(p_asset_id uuid, p_expected_avatar_path text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_apply_profile_avatar','p_asset_id uuid, p_expected_avatar_path text'),
('FUNCTION','"public"."rpc_authorize_data_export_download"(p_receipt_id uuid, p_artifact_generation uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_authorize_data_export_download','p_receipt_id uuid, p_artifact_generation uuid'),
('FUNCTION','"public"."rpc_begin_push_send"(p_attempt_id uuid, p_lease_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_begin_push_send','p_attempt_id uuid, p_lease_id uuid'),
('FUNCTION','"public"."rpc_cancel_agreement"(p_agreement_id uuid, p_reason text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_cancel_agreement','p_agreement_id uuid, p_reason text'),
('FUNCTION','"public"."rpc_cancel_agreement"(p_agreement_id uuid, p_reason text, p_expected_terms_version integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_cancel_agreement','p_agreement_id uuid, p_reason text, p_expected_terms_version integer'),
('FUNCTION','"public"."rpc_cancel_data_export"(p_receipt_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_cancel_data_export','p_receipt_id uuid'),
('FUNCTION','"public"."rpc_cancel_media_upload"(p_conversation_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_cancel_media_upload','p_conversation_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_cancel_need"(p_need_id uuid, p_need_revision integer, p_reason text)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_cancel_need','p_need_id uuid, p_need_revision integer, p_reason text'),
('FUNCTION','"public"."rpc_cancel_qa_classification"(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text_sha256 text, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_cancel_qa_classification','p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text_sha256 text, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_cancel_worker_ai_turn"(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_cancel_worker_ai_turn','p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_check_preselection_qa_limits_service"(p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_check_preselection_qa_limits_service','p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text'),
('FUNCTION','"public"."rpc_claim_account_closure_action_service"(p_account_id uuid, p_generation uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_account_closure_action_service','p_account_id uuid, p_generation uuid'),
('FUNCTION','"public"."rpc_claim_ai_task_review_evaluation_service"(p_account_id uuid, p_review_id uuid, p_need_id uuid, p_need_revision integer, p_binding jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_ai_task_review_evaluation_service','p_account_id uuid, p_review_id uuid, p_need_id uuid, p_need_revision integer, p_binding jsonb'),
('FUNCTION','"public"."rpc_claim_ai_task_review_pre_evaluation_service"(p_account_id uuid, p_review_id uuid, p_input_digest text, p_policy_content_sha256 text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_ai_task_review_pre_evaluation_service','p_account_id uuid, p_review_id uuid, p_input_digest text, p_policy_content_sha256 text'),
('FUNCTION','"public"."rpc_claim_data_export"(p_receipt_id uuid, p_account_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_data_export','p_receipt_id uuid, p_account_id uuid'),
('FUNCTION','"public"."rpc_claim_data_export_cleanup"(p_receipt_id uuid, p_account_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_data_export_cleanup','p_receipt_id uuid, p_account_id uuid'),
('FUNCTION','"public"."rpc_claim_media_upload_service"(p_account_id uuid, p_scope text, p_target_id uuid, p_client_request_id uuid, p_input_sha256 text, p_input_bytes integer, p_input_type text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_media_upload_service','p_account_id uuid, p_scope text, p_target_id uuid, p_client_request_id uuid, p_input_sha256 text, p_input_bytes integer, p_input_type text'),
('FUNCTION','"public"."rpc_claim_push_single_target"(p_admission_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_push_single_target','p_admission_id uuid'),
('FUNCTION','"public"."rpc_claim_push_single_target_receipt"(p_admission_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_push_single_target_receipt','p_admission_id uuid'),
('FUNCTION','"public"."rpc_claim_push_transport"(p_kind text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_push_transport','p_kind text'),
('FUNCTION','"public"."rpc_claim_qa_classification_service"(p_account_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_qa_classification_service','p_account_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_claim_retention_job"(p_account_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_retention_job','p_account_id uuid'),
('FUNCTION','"public"."rpc_claim_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_text text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_claim_worker_ai_turn_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_text text'),
('FUNCTION','"public"."rpc_clear_my_agreement_period"(p_agreement_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_clear_my_agreement_period','p_agreement_id uuid'),
('FUNCTION','"public"."rpc_clear_profile_avatar"(p_profile_id uuid, p_expected_avatar_path text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_clear_profile_avatar','p_profile_id uuid, p_expected_avatar_path text'),
('FUNCTION','"public"."rpc_close_remaining_search"(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_reason text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_close_remaining_search','p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_reason text'),
('FUNCTION','"public"."rpc_closure_api_guard"()','{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_closure_api_guard',''),
('FUNCTION','"public"."rpc_complete_account_closure_action_service"(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid, p_evidence text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_complete_account_closure_action_service','p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid, p_evidence text'),
('FUNCTION','"public"."rpc_complete_ai_task_review_evaluation_service"(p_account_id uuid, p_review_id uuid, p_attempt_id uuid, p_outcome text, p_rule_ids text[], p_safe_reason_codes text[], p_provider_ref text, p_model_ref text, p_not_ready_code text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_complete_ai_task_review_evaluation_service','p_account_id uuid, p_review_id uuid, p_attempt_id uuid, p_outcome text, p_rule_ids text[], p_safe_reason_codes text[], p_provider_ref text, p_model_ref text, p_not_ready_code text'),
('FUNCTION','"public"."rpc_complete_ai_task_review_pre_evaluation_service"(p_account_id uuid, p_input_digest text, p_attempt_id uuid, p_outcome text, p_rule_ids text[], p_safe_reason_codes text[], p_model_ref text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_complete_ai_task_review_pre_evaluation_service','p_account_id uuid, p_input_digest text, p_attempt_id uuid, p_outcome text, p_rule_ids text[], p_safe_reason_codes text[], p_model_ref text'),
('FUNCTION','"public"."rpc_complete_data_export"(p_receipt_id uuid, p_attempt_id uuid, p_byte_length bigint, p_sha256 text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_complete_data_export','p_receipt_id uuid, p_attempt_id uuid, p_byte_length bigint, p_sha256 text'),
('FUNCTION','"public"."rpc_complete_data_export_cleanup"(p_receipt_id uuid, p_artifact_generation uuid, p_cleanup_attempt_id uuid, p_deleted boolean)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_complete_data_export_cleanup','p_receipt_id uuid, p_artifact_generation uuid, p_cleanup_attempt_id uuid, p_deleted boolean'),
('FUNCTION','"public"."rpc_complete_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_complete_media_upload_service','p_account_id uuid, p_asset_id uuid, p_storage_sha256 text'),
('FUNCTION','"public"."rpc_complete_push_transport"(p_attempt_id uuid, p_lease_id uuid, p_result text, p_ticket_id text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_complete_push_transport','p_attempt_id uuid, p_lease_id uuid, p_result text, p_ticket_id text'),
('FUNCTION','"public"."rpc_complete_qa_classification_service"(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_complete_qa_classification_service','p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb'),
('FUNCTION','"public"."rpc_complete_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_complete_worker_ai_turn_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb'),
('FUNCTION','"public"."rpc_complete_worker_ai_turn_with_first_plan_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb, p_taxonomy_plan jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_complete_worker_ai_turn_with_first_plan_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb, p_taxonomy_plan jsonb'),
('FUNCTION','"public"."rpc_complete_worker_profile"(p_profile_id uuid)','{postgres=X/postgres}','public','rpc_complete_worker_profile','p_profile_id uuid'),
('FUNCTION','"public"."rpc_confirm_completion"(p_agreement_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_confirm_completion','p_agreement_id uuid'),
('FUNCTION','"public"."rpc_confirm_completion"(p_agreement_id uuid, p_expected_terms_version integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_confirm_completion','p_agreement_id uuid, p_expected_terms_version integer'),
('FUNCTION','"public"."rpc_confirm_data_export_download"(p_receipt_id uuid, p_download_grant_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_confirm_data_export_download','p_receipt_id uuid, p_download_grant_id uuid'),
('FUNCTION','"public"."rpc_confirm_need_edit"(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_material jsonb)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_confirm_need_edit','p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_material jsonb'),
('FUNCTION','"public"."rpc_confirm_need_edit_from_review"(p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_confirm_need_edit_from_review','p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text'),
('FUNCTION','"public"."rpc_confirm_need_edit_from_review_v2"(p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_confirm_need_edit_from_review_v2','p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text'),
('FUNCTION','"public"."rpc_declare_my_provider_capacity_v1"(p_capacity text, p_expected_revision integer, p_client_request_id uuid)','{postgres=X/postgres}','public','rpc_declare_my_provider_capacity_v1','p_capacity text, p_expected_revision integer, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_declare_my_service_capacity_v1"(p_category_id uuid, p_capacity text, p_expected_revision integer, p_client_request_id uuid)','{postgres=X/postgres}','public','rpc_declare_my_service_capacity_v1','p_category_id uuid, p_capacity text, p_expected_revision integer, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_decline_response"(p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_decline_response','p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text'),
('FUNCTION','"public"."rpc_delete_draft_need"(p_need_id uuid, p_need_revision integer, p_reason text)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_delete_draft_need','p_need_id uuid, p_need_revision integer, p_reason text'),
('FUNCTION','"public"."rpc_discard_profile_avatar"(p_asset_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_discard_profile_avatar','p_asset_id uuid'),
('FUNCTION','"public"."rpc_discovery_v1"(p_request jsonb)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_discovery_v1','p_request jsonb'),
('FUNCTION','"public"."rpc_dispatch_account_closure_action_service"(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_dispatch_account_closure_action_service','p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_dispatch_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_dispatch_media_upload_service','p_account_id uuid, p_asset_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_dispatch_qa_classification_service"(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_dispatch_qa_classification_service','p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_dispatch_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_dispatch_worker_ai_turn_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_execute_retention_job"(p_job_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_execute_retention_job','p_job_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_fail_data_export"(p_receipt_id uuid, p_attempt_id uuid, p_failure_code text, p_retryable boolean)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_fail_data_export','p_receipt_id uuid, p_attempt_id uuid, p_failure_code text, p_retryable boolean'),
('FUNCTION','"public"."rpc_fail_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_fail_media_upload_service','p_account_id uuid, p_asset_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_fail_qa_classification_service"(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_fail_qa_classification_service','p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_fail_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_fail_worker_ai_turn_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_finalize_account_closure_service"(p_account_id uuid, p_generation uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_finalize_account_closure_service','p_account_id uuid, p_generation uuid'),
('FUNCTION','"public"."rpc_get_account_block"(p_target_account_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_account_block','p_target_account_id uuid'),
('FUNCTION','"public"."rpc_get_account_closure"(p_expected_user_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_account_closure','p_expected_user_id uuid'),
('FUNCTION','"public"."rpc_get_account_closure_receipt"(p_expected_user_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_account_closure_receipt','p_expected_user_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_get_account_reputation"(p_account_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_account_reputation','p_account_id uuid'),
('FUNCTION','"public"."rpc_get_agreement_workspace"(p_agreement_id uuid)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_get_agreement_workspace','p_agreement_id uuid'),
('FUNCTION','"public"."rpc_get_application_provider_capacity_v1"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid)','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_get_application_provider_capacity_v1','p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid'),
('FUNCTION','"public"."rpc_get_data_export_status"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_data_export_status',''),
('FUNCTION','"public"."rpc_get_legal_bundle"()','{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_legal_bundle',''),
('FUNCTION','"public"."rpc_get_my_agreement_periods"(p_from timestamp with time zone, p_to timestamp with time zone)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_my_agreement_periods','p_from timestamp with time zone, p_to timestamp with time zone'),
('FUNCTION','"public"."rpc_get_my_agreement_review"(p_agreement_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_my_agreement_review','p_agreement_id uuid'),
('FUNCTION','"public"."rpc_get_my_agreement_review_v2"(p_agreement_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_my_agreement_review_v2','p_agreement_id uuid'),
('FUNCTION','"public"."rpc_get_my_provider_capacity_v1"()','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_get_my_provider_capacity_v1',''),
('FUNCTION','"public"."rpc_get_my_safety_report"(p_report_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_my_safety_report','p_report_id uuid'),
('FUNCTION','"public"."rpc_get_my_task_relations"(p_need_ids uuid[])','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_my_task_relations','p_need_ids uuid[]'),
('FUNCTION','"public"."rpc_get_need_lifecycle_receipt"(p_need_id uuid, p_need_revision integer, p_action text)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_get_need_lifecycle_receipt','p_need_id uuid, p_need_revision integer, p_action text'),
('FUNCTION','"public"."rpc_get_need_location_review"(p_conversation_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_need_location_review','p_conversation_id uuid'),
('FUNCTION','"public"."rpc_get_need_publication_context"(p_need_id uuid, p_expected_revision integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_need_publication_context','p_need_id uuid, p_expected_revision integer'),
('FUNCTION','"public"."rpc_get_need_search_state"(p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_need_search_state','p_need_id uuid'),
('FUNCTION','"public"."rpc_get_notification_preferences"(p_expected_user_id uuid, p_role text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_notification_preferences','p_expected_user_id uuid, p_role text'),
('FUNCTION','"public"."rpc_get_processor_map_status"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_processor_map_status',''),
('FUNCTION','"public"."rpc_get_public_profile"(p_profile_id uuid)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_get_public_profile','p_profile_id uuid'),
('FUNCTION','"public"."rpc_get_public_profiles_batch"(p_expected_user_id uuid, p_profile_ids uuid[])','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_public_profiles_batch','p_expected_user_id uuid, p_profile_ids uuid[]'),
('FUNCTION','"public"."rpc_get_push_device"(p_expo_push_token text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_push_device','p_expo_push_token text'),
('FUNCTION','"public"."rpc_get_push_device_owned"(p_expected_user_id uuid, p_expo_push_token text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_push_device_owned','p_expected_user_id uuid, p_expo_push_token text'),
('FUNCTION','"public"."rpc_get_push_outcome_metrics"(p_window_hours integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_get_push_outcome_metrics','p_window_hours integer'),
('FUNCTION','"public"."rpc_get_push_readiness"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_push_readiness',''),
('FUNCTION','"public"."rpc_get_push_session_device"(p_expected_user_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_push_session_device','p_expected_user_id uuid'),
('FUNCTION','"public"."rpc_get_push_transport_metrics"()','{postgres=X/postgres,service_role=X/postgres}','public','rpc_get_push_transport_metrics',''),
('FUNCTION','"public"."rpc_get_reopen_remaining_search_receipt"(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_reopen_remaining_search_receipt','p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text'),
('FUNCTION','"public"."rpc_get_requester_profile_for_edit"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_requester_profile_for_edit',''),
('FUNCTION','"public"."rpc_get_retention_execution_status"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_retention_execution_status',''),
('FUNCTION','"public"."rpc_get_retention_policy_status"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_retention_policy_status',''),
('FUNCTION','"public"."rpc_get_stale_response_capacity_v1"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer)','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_get_stale_response_capacity_v1','p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer'),
('FUNCTION','"public"."rpc_get_worker_availability"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_worker_availability',''),
('FUNCTION','"public"."rpc_get_worker_calendar"(p_from timestamp with time zone, p_to timestamp with time zone)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_worker_calendar','p_from timestamp with time zone, p_to timestamp with time zone'),
('FUNCTION','"public"."rpc_get_worker_capacity"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_worker_capacity',''),
('FUNCTION','"public"."rpc_get_worker_execution_modes"(p_worker_profile_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_worker_execution_modes','p_worker_profile_id uuid'),
('FUNCTION','"public"."rpc_get_worker_execution_modes"(p_worker_profile_id uuid, p_include_provider_capacity boolean)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_worker_execution_modes','p_worker_profile_id uuid, p_include_provider_capacity boolean'),
('FUNCTION','"public"."rpc_get_worker_location"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_worker_location',''),
('FUNCTION','"public"."rpc_get_worker_profile_for_edit"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_get_worker_profile_for_edit',''),
('FUNCTION','"public"."rpc_home_agreement_prompts_page_v1"(p_limit integer, p_cursor jsonb)','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_home_agreement_prompts_page_v1','p_limit integer, p_cursor jsonb'),
('FUNCTION','"public"."rpc_home_agreements_summary_v1"()','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_home_agreements_summary_v1',''),
('FUNCTION','"public"."rpc_home_attention"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_home_attention',''),
('FUNCTION','"public"."rpc_list_account_closure_work_service"(p_limit integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_list_account_closure_work_service','p_limit integer'),
('FUNCTION','"public"."rpc_list_inbox"(p_role text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_inbox','p_role text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid'),
('FUNCTION','"public"."rpc_list_location_markets"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_location_markets',''),
('FUNCTION','"public"."rpc_list_my_account_blocks"(p_after uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_my_account_blocks','p_after uuid'),
('FUNCTION','"public"."rpc_list_my_agreement_groups_page"(p_view jsonb, p_limit integer, p_cursor jsonb)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_my_agreement_groups_page','p_view jsonb, p_limit integer, p_cursor jsonb'),
('FUNCTION','"public"."rpc_list_my_agreements"()','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_list_my_agreements',''),
('FUNCTION','"public"."rpc_list_my_agreements_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_my_agreements_page','p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid'),
('FUNCTION','"public"."rpc_list_my_applications"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_my_applications',''),
('FUNCTION','"public"."rpc_list_my_applications_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid, p_before_rank integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_my_applications_page','p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid, p_before_rank integer'),
('FUNCTION','"public"."rpc_list_my_conversations_v1"(p_expected_user_id uuid, p_limit integer, p_cursor jsonb)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_my_conversations_v1','p_expected_user_id uuid, p_limit integer, p_cursor jsonb'),
('FUNCTION','"public"."rpc_list_my_needs_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_my_needs_page','p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid'),
('FUNCTION','"public"."rpc_list_my_service_capacity_v1"()','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_list_my_service_capacity_v1',''),
('FUNCTION','"public"."rpc_list_my_tasks"()','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_list_my_tasks',''),
('FUNCTION','"public"."rpc_list_need_candidates"(p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_need_candidates','p_need_id uuid'),
('FUNCTION','"public"."rpc_list_need_candidates_page"(p_need_id uuid, p_limit integer, p_after_at timestamp with time zone, p_after_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_need_candidates_page','p_need_id uuid, p_limit integer, p_after_at timestamp with time zone, p_after_id uuid'),
('FUNCTION','"public"."rpc_list_open_tasks_v3"(p_bbox jsonb, p_filters jsonb, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_open_tasks_v3','p_bbox jsonb, p_filters jsonb, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid'),
('FUNCTION','"public"."rpc_list_owned_ai_history_messages_v1"(p_purpose text, p_conversation_id uuid, p_before_message_id uuid, p_limit integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_owned_ai_history_messages_v1','p_purpose text, p_conversation_id uuid, p_before_message_id uuid, p_limit integer'),
('FUNCTION','"public"."rpc_list_owned_ai_history_v1"(p_purpose text, p_before_created_at timestamp with time zone, p_before_id uuid, p_limit integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_owned_ai_history_v1','p_purpose text, p_before_created_at timestamp with time zone, p_before_id uuid, p_limit integer'),
('FUNCTION','"public"."rpc_list_received_reviews_v1"(p_limit integer, p_after text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_received_reviews_v1','p_limit integer, p_after text'),
('FUNCTION','"public"."rpc_list_review_comments_v1"(p_profile_id uuid, p_limit integer, p_after jsonb)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_list_review_comments_v1','p_profile_id uuid, p_limit integer, p_after jsonb'),
('FUNCTION','"public"."rpc_mark_activity_event_read"(p_event_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_mark_activity_event_read','p_event_id uuid'),
('FUNCTION','"public"."rpc_mark_agreement_messages_read"(p_agreement_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_mark_agreement_messages_read','p_agreement_id uuid'),
('FUNCTION','"public"."rpc_mark_displayed_agreement_messages_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[])','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_mark_displayed_agreement_messages_v1','p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[]'),
('FUNCTION','"public"."rpc_mark_group_messages_read_v5"(p_expected_user_id uuid, p_group_id uuid, p_message_ids uuid[])','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_mark_group_messages_read_v5','p_expected_user_id uuid, p_group_id uuid, p_message_ids uuid[]'),
('FUNCTION','"public"."rpc_mark_inbox_read"(p_through timestamp with time zone, p_role text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_mark_inbox_read','p_through timestamp with time zone, p_role text'),
('FUNCTION','"public"."rpc_mark_response_viewed"(p_response_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_mark_response_viewed','p_response_id uuid'),
('FUNCTION','"public"."rpc_mark_work_done"(p_agreement_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_mark_work_done','p_agreement_id uuid'),
('FUNCTION','"public"."rpc_mark_work_done"(p_agreement_id uuid, p_expected_terms_version integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_mark_work_done','p_agreement_id uuid, p_expected_terms_version integer'),
('FUNCTION','"public"."rpc_moderate_review_comment_service_v1"(p_review_id uuid, p_action text, p_reason_code text, p_client_request_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_moderate_review_comment_service_v1','p_review_id uuid, p_action text, p_reason_code text, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_my_work_stats_v1"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_my_work_stats_v1',''),
('FUNCTION','"public"."rpc_open_worker_ai"(p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_open_worker_ai','p_client_request_id uuid'),
('FUNCTION','"public"."rpc_patch_worker_ai"(p_conversation_id uuid, p_expected_revision integer, p_patch jsonb)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_patch_worker_ai','p_conversation_id uuid, p_expected_revision integer, p_patch jsonb'),
('FUNCTION','"public"."rpc_prepare_account_closure"(p_expected_user_id uuid, p_expected_revision integer, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_prepare_account_closure','p_expected_user_id uuid, p_expected_revision integer, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_prepare_ai_task_review_taxonomy"(p_conversation_id uuid, p_response_deadline timestamp with time zone, p_location jsonb)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_prepare_ai_task_review_taxonomy','p_conversation_id uuid, p_response_deadline timestamp with time zone, p_location jsonb'),
('FUNCTION','"public"."rpc_prepare_worker_ai_review"(p_conversation_id uuid, p_expected_revision integer, p_activate boolean)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_prepare_worker_ai_review','p_conversation_id uuid, p_expected_revision integer, p_activate boolean'),
('FUNCTION','"public"."rpc_prepare_worker_ai_review_taxonomy"(p_conversation_id uuid, p_expected_revision integer, p_activate boolean)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_prepare_worker_ai_review_taxonomy','p_conversation_id uuid, p_expected_revision integer, p_activate boolean'),
('FUNCTION','"public"."rpc_prepare_worker_ai_review_taxonomy_confirmed"(p_conversation_id uuid, p_expected_revision integer, p_activate boolean, p_selected_modes jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_prepare_worker_ai_review_taxonomy_confirmed','p_conversation_id uuid, p_expected_revision integer, p_activate boolean, p_selected_modes jsonb'),
('FUNCTION','"public"."rpc_preview_ai_task_review_publication_context"(p_review_id uuid, p_displayed_content_digest text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_preview_ai_task_review_publication_context','p_review_id uuid, p_displayed_content_digest text'),
('FUNCTION','"public"."rpc_propose_agreement_change"(p_agreement_id uuid, p_expected_version integer, p_terms jsonb, p_content_hash text, p_client_request_id text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_propose_agreement_change','p_agreement_id uuid, p_expected_version integer, p_terms jsonb, p_content_hash text, p_client_request_id text'),
('FUNCTION','"public"."rpc_propose_agreement_change_v2"(p_agreement_id uuid, p_expected_version integer, p_patch jsonb, p_reason text, p_client_request_id text)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_propose_agreement_change_v2','p_agreement_id uuid, p_expected_version integer, p_patch jsonb, p_reason text, p_client_request_id text'),
('FUNCTION','"public"."rpc_propose_mutual_cancel_v1"(p_agreement_id uuid, p_expected_terms_version integer, p_note text, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_propose_mutual_cancel_v1','p_agreement_id uuid, p_expected_terms_version integer, p_note text, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_public_work_trust_v1"(p_profile_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_public_work_trust_v1','p_profile_id uuid'),
('FUNCTION','"public"."rpc_publish_accepted_ai_task_review"(p_review_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_publish_accepted_ai_task_review','p_review_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_publish_need_canonical"(p_need_id uuid, p_expected_revision integer, p_decision_sequence bigint, p_response_deadline timestamp with time zone, p_client_request_id text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_publish_need_canonical','p_need_id uuid, p_expected_revision integer, p_decision_sequence bigint, p_response_deadline timestamp with time zone, p_client_request_id text'),
('FUNCTION','"public"."rpc_publish_processor_map"(p_map_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_entries jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_publish_processor_map','p_map_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_entries jsonb'),
('FUNCTION','"public"."rpc_publish_retention_policy"(p_policy_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_rules jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_publish_retention_policy','p_policy_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_rules jsonb'),
('FUNCTION','"public"."rpc_read_account_closure_execution"(p_expected_user_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_account_closure_execution','p_expected_user_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_read_account_lineage_service"(p_account_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_read_account_lineage_service','p_account_id uuid'),
('FUNCTION','"public"."rpc_read_agreement_current_location"(p_expected_user_id uuid, p_agreement_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_agreement_current_location','p_expected_user_id uuid, p_agreement_id uuid'),
('FUNCTION','"public"."rpc_read_agreement_location_command"(p_expected_user_id uuid, p_agreement_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_agreement_location_command','p_expected_user_id uuid, p_agreement_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_read_agreement_message_window_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer, p_after_count integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_agreement_message_window_v1','p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer, p_after_count integer'),
('FUNCTION','"public"."rpc_read_agreement_message_window_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer, p_after_count integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_agreement_message_window_v2','p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer, p_after_count integer'),
('FUNCTION','"public"."rpc_read_agreement_messages_page_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer, p_before_created_at timestamp with time zone, p_before_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_agreement_messages_page_v1','p_expected_user_id uuid, p_agreement_id uuid, p_limit integer, p_before_created_at timestamp with time zone, p_before_id uuid'),
('FUNCTION','"public"."rpc_read_agreement_messages_page_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer, p_before_created_at timestamp with time zone, p_before_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_agreement_messages_page_v2','p_expected_user_id uuid, p_agreement_id uuid, p_limit integer, p_before_created_at timestamp with time zone, p_before_id uuid'),
('FUNCTION','"public"."rpc_read_agreement_photo_messages_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[])','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_agreement_photo_messages_v5','p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[]'),
('FUNCTION','"public"."rpc_read_ai_task_review"(p_review_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_ai_task_review','p_review_id uuid'),
('FUNCTION','"public"."rpc_read_ai_task_review_pre_evaluation_service"(p_account_id uuid, p_input_digest text, p_policy_content_sha256 text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_read_ai_task_review_pre_evaluation_service','p_account_id uuid, p_input_digest text, p_policy_content_sha256 text'),
('FUNCTION','"public"."rpc_read_group_command_v5"(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_group_command_v5','p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_read_group_context_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_management_after_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_group_context_v5','p_expected_user_id uuid, p_agreement_id uuid, p_management_after_id uuid'),
('FUNCTION','"public"."rpc_read_group_messages_v5"(p_expected_user_id uuid, p_group_id uuid, p_after_sequence text, p_before_sequence text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_group_messages_v5','p_expected_user_id uuid, p_group_id uuid, p_after_sequence text, p_before_sequence text'),
('FUNCTION','"public"."rpc_read_latest_ai_task_review"(p_conversation_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_latest_ai_task_review','p_conversation_id uuid'),
('FUNCTION','"public"."rpc_read_media_asset_service"(p_asset_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_read_media_asset_service','p_asset_id uuid'),
('FUNCTION','"public"."rpc_read_media_upload"(p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_media_upload','p_client_request_id uuid'),
('FUNCTION','"public"."rpc_read_my_legal_acceptance"(p_client_request_id text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_my_legal_acceptance','p_client_request_id text'),
('FUNCTION','"public"."rpc_read_my_safety_report_command"(p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_my_safety_report_command','p_client_request_id uuid'),
('FUNCTION','"public"."rpc_read_need_media_assets_service"(p_need_id uuid, p_expected_revision integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_read_need_media_assets_service','p_need_id uuid, p_expected_revision integer'),
('FUNCTION','"public"."rpc_read_own_application_command_state_v1"(p_response_id uuid, p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_read_own_application_command_state_v1','p_response_id uuid, p_need_id uuid'),
('FUNCTION','"public"."rpc_read_preselection_qa_command"(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_preselection_qa_command','p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_read_preselection_qa_context"(p_expected_user_id uuid, p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_preselection_qa_context','p_expected_user_id uuid, p_need_id uuid'),
('FUNCTION','"public"."rpc_read_profile_avatar"(p_profile_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_profile_avatar','p_profile_id uuid'),
('FUNCTION','"public"."rpc_read_qa_classification"(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_qa_classification','p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_read_response_submit_result"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_response_submit_result','p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text'),
('FUNCTION','"public"."rpc_read_response_submit_result_with_capacity_v1"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer)','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_read_response_submit_result_with_capacity_v1','p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer'),
('FUNCTION','"public"."rpc_read_response_submit_result_with_scope_v2"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_read_response_submit_result_with_scope_v2','p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text'),
('FUNCTION','"public"."rpc_read_safety_target"(p_profile_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_safety_target','p_profile_id uuid'),
('FUNCTION','"public"."rpc_read_selection_result"(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text, p_covered_slots integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_selection_result','p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text, p_covered_slots integer'),
('FUNCTION','"public"."rpc_read_task"(p_need_id uuid)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_read_task','p_need_id uuid'),
('FUNCTION','"public"."rpc_read_task_photos"(p_conversation_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_task_photos','p_conversation_id uuid'),
('FUNCTION','"public"."rpc_read_worker_ai"(p_conversation_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_read_worker_ai','p_conversation_id uuid'),
('FUNCTION','"public"."rpc_read_worker_ai_context_service"(p_account_id uuid, p_conversation_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_read_worker_ai_context_service','p_account_id uuid, p_conversation_id uuid'),
('FUNCTION','"public"."rpc_read_worker_ai_taxonomy"(p_conversation_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_worker_ai_taxonomy','p_conversation_id uuid'),
('FUNCTION','"public"."rpc_read_worker_ai_turn_recovery"(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_read_worker_ai_turn_recovery','p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_record_need_publication_decision_service"(p_need_id uuid, p_expected_revision integer, p_policy_id text, p_jurisdiction text, p_outcome text, p_rule_ids text[], p_decision_source text, p_safe_reason_codes text[], p_provider_ref text, p_model_ref text, p_reviewer_provenance jsonb, p_service_provenance jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_record_need_publication_decision_service','p_need_id uuid, p_expected_revision integer, p_policy_id text, p_jurisdiction text, p_outcome text, p_rule_ids text[], p_decision_source text, p_safe_reason_codes text[], p_provider_ref text, p_model_ref text, p_reviewer_provenance jsonb, p_service_provenance jsonb'),
('FUNCTION','"public"."rpc_record_push_readiness"(p_sender_version text, p_observation text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_record_push_readiness','p_sender_version text, p_observation text'),
('FUNCTION','"public"."rpc_redact_account_closure_step_service"(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_redact_account_closure_step_service','p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_remove_task_photo"(p_conversation_id uuid, p_asset_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_remove_task_photo','p_conversation_id uuid, p_asset_id uuid'),
('FUNCTION','"public"."rpc_renew_data_export_lease"(p_receipt_id uuid, p_attempt_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_renew_data_export_lease','p_receipt_id uuid, p_attempt_id uuid'),
('FUNCTION','"public"."rpc_reopen_remaining_search"(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_reopen_remaining_search','p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text'),
('FUNCTION','"public"."rpc_report_problem"(p_agreement_id uuid, p_narrative text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_report_problem','p_agreement_id uuid, p_narrative text'),
('FUNCTION','"public"."rpc_report_problem"(p_agreement_id uuid, p_narrative text, p_expected_terms_version integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_report_problem','p_agreement_id uuid, p_narrative text, p_expected_terms_version integer'),
('FUNCTION','"public"."rpc_request_data_export"(p_client_request_id text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_request_data_export','p_client_request_id text'),
('FUNCTION','"public"."rpc_resolve_activity_application_v1"(p_expected_user_id uuid, p_event_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_resolve_activity_application_v1','p_expected_user_id uuid, p_event_id uuid'),
('FUNCTION','"public"."rpc_resolve_activity_event"(p_event_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_resolve_activity_event','p_event_id uuid'),
('FUNCTION','"public"."rpc_resolve_activity_message_v1"(p_expected_user_id uuid, p_event_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_resolve_activity_message_v1','p_expected_user_id uuid, p_event_id uuid'),
('FUNCTION','"public"."rpc_resolve_activity_opportunity_v1"(p_expected_user_id uuid, p_event_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_resolve_activity_opportunity_v1','p_expected_user_id uuid, p_event_id uuid'),
('FUNCTION','"public"."rpc_resolve_data_export_download"(p_receipt_id uuid, p_download_grant_id uuid, p_account_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_resolve_data_export_download','p_receipt_id uuid, p_download_grant_id uuid, p_account_id uuid'),
('FUNCTION','"public"."rpc_resolve_stale_response_after_need_edit"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_resolve_stale_response_after_need_edit','p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text'),
('FUNCTION','"public"."rpc_resolve_stale_response_after_need_edit"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_resolve_stale_response_after_need_edit','p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer'),
('FUNCTION','"public"."rpc_resolve_stale_response_with_scope_v2"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_resolve_stale_response_with_scope_v2','p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text'),
('FUNCTION','"public"."rpc_respond_agreement_change"(p_proposal_id uuid, p_accept boolean)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_respond_agreement_change','p_proposal_id uuid, p_accept boolean'),
('FUNCTION','"public"."rpc_respond_mutual_cancel_v1"(p_proposal_id uuid, p_accept boolean)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_respond_mutual_cancel_v1','p_proposal_id uuid, p_accept boolean'),
('FUNCTION','"public"."rpc_retire_push_account"(p_account_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_retire_push_account','p_account_id uuid'),
('FUNCTION','"public"."rpc_reveal_contact"(p_agreement_id uuid, p_channel text)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_reveal_contact','p_agreement_id uuid, p_channel text'),
('FUNCTION','"public"."rpc_review_account_closure_execution"(p_expected_user_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_review_account_closure_execution','p_expected_user_id uuid'),
('FUNCTION','"public"."rpc_revoke_data_export_download"(p_receipt_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_revoke_data_export_download','p_receipt_id uuid'),
('FUNCTION','"public"."rpc_revoke_push_session"(p_expected_user_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_revoke_push_session','p_expected_user_id uuid'),
('FUNCTION','"public"."rpc_rotate_push_device_owned"(p_expected_user_id uuid, p_previous_device_id uuid, p_previous_revision bigint, p_expo_push_token text, p_platform text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_rotate_push_device_owned','p_expected_user_id uuid, p_previous_device_id uuid, p_previous_revision bigint, p_expo_push_token text, p_platform text'),
('FUNCTION','"public"."rpc_ru4b_answer_preselection_question"(p_question_id uuid, p_answer_text text, p_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ru4b_answer_preselection_question','p_question_id uuid, p_answer_text text, p_request_id uuid'),
('FUNCTION','"public"."rpc_ru4b_ask_preselection_question"(p_need_id uuid, p_expected_revision integer, p_question_text text, p_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ru4b_ask_preselection_question','p_need_id uuid, p_expected_revision integer, p_question_text text, p_request_id uuid'),
('FUNCTION','"public"."rpc_ru4b_disposition_preselection_question"(p_question_id uuid, p_action text, p_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ru4b_disposition_preselection_question','p_question_id uuid, p_action text, p_request_id uuid'),
('FUNCTION','"public"."rpc_ru4b_owner_preselection_questions"(p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ru4b_owner_preselection_questions','p_need_id uuid'),
('FUNCTION','"public"."rpc_ru4b_public_preselection_qa"(p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_ru4b_public_preselection_qa','p_need_id uuid'),
('FUNCTION','"public"."rpc_ru4b_record_materiality_decision_service"(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ru4b_record_materiality_decision_service','p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb'),
('FUNCTION','"public"."rpc_ru4b_record_policy_decision_service"(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_ru4b_record_policy_decision_service','p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb'),
('FUNCTION','"public"."rpc_save_need_draft_from_review"(p_conversation_id uuid, p_requester_profile_id uuid, p_client_request_id text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_save_need_draft_from_review','p_conversation_id uuid, p_requester_profile_id uuid, p_client_request_id text'),
('FUNCTION','"public"."rpc_save_need_location_review"(p_conversation_id uuid, p_expected_revision text, p_value jsonb, p_confirmed boolean)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_save_need_location_review','p_conversation_id uuid, p_expected_revision text, p_value jsonb, p_confirmed boolean'),
('FUNCTION','"public"."rpc_save_requester_profile"(p_expected_revision text, p_display_name jsonb, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_save_requester_profile','p_expected_revision text, p_display_name jsonb, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_save_worker_ai_review"(p_review_id uuid, p_displayed_digest text, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_save_worker_ai_review','p_review_id uuid, p_displayed_digest text, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_save_worker_availability"(p_expected_revision text, p_value jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_save_worker_availability','p_expected_revision text, p_value jsonb'),
('FUNCTION','"public"."rpc_save_worker_capacity"(p_expected_revision text, p_team_capacity jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_save_worker_capacity','p_expected_revision text, p_team_capacity jsonb'),
('FUNCTION','"public"."rpc_save_worker_location"(p_expected_revision text, p_value jsonb, p_confirmed boolean)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_save_worker_location','p_expected_revision text, p_value jsonb, p_confirmed boolean'),
('FUNCTION','"public"."rpc_select_response"(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_select_response','p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text'),
('FUNCTION','"public"."rpc_send_agreement_message"(p_agreement_id uuid, p_body text)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_send_agreement_message','p_agreement_id uuid, p_body text'),
('FUNCTION','"public"."rpc_send_agreement_message_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_client_message_id text, p_body text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_send_agreement_message_v2','p_expected_user_id uuid, p_agreement_id uuid, p_client_message_id text, p_body text'),
('FUNCTION','"public"."rpc_send_agreement_photo_message_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_body text, p_asset_ids uuid[])','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_send_agreement_photo_message_v5','p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_body text, p_asset_ids uuid[]'),
('FUNCTION','"public"."rpc_send_agreement_voice_message_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_asset_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_send_agreement_voice_message_v1','p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_asset_id uuid'),
('FUNCTION','"public"."rpc_send_group_message_v5"(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid, p_body text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_send_group_message_v5','p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid, p_body text'),
('FUNCTION','"public"."rpc_set_account_block"(p_target_account_id uuid, p_blocked boolean, p_expected_revision integer, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_set_account_block','p_target_account_id uuid, p_blocked boolean, p_expected_revision integer, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_set_contact_grant"(p_agreement_id uuid, p_channel text, p_granted boolean)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_set_contact_grant','p_agreement_id uuid, p_channel text, p_granted boolean'),
('FUNCTION','"public"."rpc_set_my_agreement_period"(p_agreement_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_set_my_agreement_period','p_agreement_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone'),
('FUNCTION','"public"."rpc_set_notification_preferences"(p_expected_user_id uuid, p_role text, p_settings jsonb, p_expected_revision bigint)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_set_notification_preferences','p_expected_user_id uuid, p_role text, p_settings jsonb, p_expected_revision bigint'),
('FUNCTION','"public"."rpc_set_notification_preferences_pair_v1"(p_expected_user_id uuid, p_requester_settings jsonb, p_requester_revision bigint, p_worker_settings jsonb, p_worker_revision bigint)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_set_notification_preferences_pair_v1','p_expected_user_id uuid, p_requester_settings jsonb, p_requester_revision bigint, p_worker_settings jsonb, p_worker_revision bigint'),
('FUNCTION','"public"."rpc_set_push_device"(p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_set_push_device','p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint'),
('FUNCTION','"public"."rpc_set_push_device_owned"(p_expected_user_id uuid, p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_set_push_device_owned','p_expected_user_id uuid, p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint'),
('FUNCTION','"public"."rpc_set_retention_hold"(p_account_id uuid, p_conversation_id uuid, p_hold_key text, p_active boolean, p_expected_revision bigint)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_set_retention_hold','p_account_id uuid, p_conversation_id uuid, p_hold_key text, p_active boolean, p_expected_revision bigint'),
('FUNCTION','"public"."rpc_set_worker_execution_modes"(p_worker_profile_id uuid, p_modes text[])','{postgres=X/postgres}','public','rpc_set_worker_execution_modes','p_worker_profile_id uuid, p_modes text[]'),
('FUNCTION','"public"."rpc_settle_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text, p_outcome text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_settle_media_upload_service','p_account_id uuid, p_asset_id uuid, p_storage_sha256 text, p_outcome text'),
('FUNCTION','"public"."rpc_stage_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid, p_sha256 text, p_width integer, p_height integer, p_byte_size integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_stage_media_upload_service','p_account_id uuid, p_asset_id uuid, p_attempt_id uuid, p_sha256 text, p_width integer, p_height integer, p_byte_size integer'),
('FUNCTION','"public"."rpc_start_account_closure_execution"(p_expected_user_id uuid, p_request_id uuid, p_expected_revision integer, p_client_request_id uuid, p_policy_sha256 text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_start_account_closure_execution','p_expected_user_id uuid, p_request_id uuid, p_expected_revision integer, p_client_request_id uuid, p_policy_sha256 text'),
('FUNCTION','"public"."rpc_storage_account_open"()','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_storage_account_open',''),
('FUNCTION','"public"."rpc_submit_agreement_review"(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_submit_agreement_review','p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_submit_agreement_review_v2"(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid, p_comment jsonb)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_submit_agreement_review_v2','p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid, p_comment jsonb'),
('FUNCTION','"public"."rpc_submit_classified_preselection_qa"(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_submit_classified_preselection_qa','p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_submit_response"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_submit_response','p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text'),
('FUNCTION','"public"."rpc_submit_response_with_capacity_v1"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer)','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_submit_response_with_capacity_v1','p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer'),
('FUNCTION','"public"."rpc_submit_response_with_scope_v2"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_submit_response_with_scope_v2','p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text'),
('FUNCTION','"public"."rpc_submit_safety_report"(p_target_account_id uuid, p_need_id uuid, p_agreement_id uuid, p_category text, p_reason text, p_narrative text, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_submit_safety_report','p_target_account_id uuid, p_need_id uuid, p_agreement_id uuid, p_category text, p_reason text, p_narrative text, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_support_cancel_command_v5"(p_expected_user_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_support_cancel_command_v5','p_expected_user_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_support_capabilities_v5"(p_expected_user_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_support_capabilities_v5','p_expected_user_id uuid'),
('FUNCTION','"public"."rpc_support_detail_v5"(p_expected_user_id uuid, p_case_id uuid, p_after_sequence text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_support_detail_v5','p_expected_user_id uuid, p_case_id uuid, p_after_sequence text'),
('FUNCTION','"public"."rpc_support_find_context_v5"(p_expected_user_id uuid, p_kind text, p_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_support_find_context_v5','p_expected_user_id uuid, p_kind text, p_id uuid'),
('FUNCTION','"public"."rpc_support_inbox_v5"(p_expected_user_id uuid, p_mode text, p_before_case_number text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_support_inbox_v5','p_expected_user_id uuid, p_mode text, p_before_case_number text'),
('FUNCTION','"public"."rpc_support_mark_read_v5"(p_expected_user_id uuid, p_case_id uuid, p_sequence text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_support_mark_read_v5','p_expected_user_id uuid, p_case_id uuid, p_sequence text'),
('FUNCTION','"public"."rpc_support_media_service_v5"(p_account_id uuid, p_session_id uuid, p_case_id uuid, p_asset_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_support_media_service_v5','p_account_id uuid, p_session_id uuid, p_case_id uuid, p_asset_id uuid'),
('FUNCTION','"public"."rpc_support_read_command_v5"(p_expected_user_id uuid, p_client_request_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_support_read_command_v5','p_expected_user_id uuid, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_support_set_operator_service_v5"(p_account_id uuid, p_active boolean, p_expected_revision integer, p_client_request_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_support_set_operator_service_v5','p_account_id uuid, p_active boolean, p_expected_revision integer, p_client_request_id uuid'),
('FUNCTION','"public"."rpc_support_submit_v5"(p_expected_user_id uuid, p_client_request_id uuid, p_kind text, p_case_id uuid, p_expected_revision integer, p_payload_text text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_support_submit_v5','p_expected_user_id uuid, p_client_request_id uuid, p_kind text, p_case_id uuid, p_expected_revision integer, p_payload_text text'),
('FUNCTION','"public"."rpc_taxonomy_ai_catalog_context_service"(p_execution_location_mode text, p_limit integer, p_after_key text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_ai_catalog_context_service','p_execution_location_mode text, p_limit integer, p_after_key text'),
('FUNCTION','"public"."rpc_taxonomy_ai_scoped_preview_service"(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[])','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_ai_scoped_preview_service','p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[]'),
('FUNCTION','"public"."rpc_taxonomy_approve_admission"(p_admission_id uuid, p_plan_digest text, p_displayed_review_digest text)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_approve_admission','p_admission_id uuid, p_plan_digest text, p_displayed_review_digest text'),
('FUNCTION','"public"."rpc_taxonomy_assign_worker_categories_service"(p_worker_account_id uuid, p_category_ids uuid[])','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_assign_worker_categories_service','p_worker_account_id uuid, p_category_ids uuid[]'),
('FUNCTION','"public"."rpc_taxonomy_assign_worker_skills_service"(p_worker_account_id uuid, p_skill_labels text[])','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_assign_worker_skills_service','p_worker_account_id uuid, p_skill_labels text[]'),
('FUNCTION','"public"."rpc_taxonomy_bind_ready_reviews_service"(p_limit integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_bind_ready_reviews_service','p_limit integer'),
('FUNCTION','"public"."rpc_taxonomy_bind_reviewed_need_service"(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_need_id uuid, p_need_revision integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_bind_reviewed_need_service','p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_need_id uuid, p_need_revision integer'),
('FUNCTION','"public"."rpc_taxonomy_bind_reviewed_worker_service"(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_profile_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_bind_reviewed_worker_service','p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_profile_id uuid'),
('FUNCTION','"public"."rpc_taxonomy_capture_gemini_turn_hints_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_turn_id uuid, p_attempt_id uuid, p_purpose text, p_catalog_version bigint, p_proposals jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_capture_gemini_turn_hints_service','p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_turn_id uuid, p_attempt_id uuid, p_purpose text, p_catalog_version bigint, p_proposals jsonb'),
('FUNCTION','"public"."rpc_taxonomy_claim_reviewed_batches_service"(p_limit integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_claim_reviewed_batches_service','p_limit integer'),
('FUNCTION','"public"."rpc_taxonomy_commit_admission_service"(p_admission_id uuid)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_commit_admission_service','p_admission_id uuid'),
('FUNCTION','"public"."rpc_taxonomy_commit_reviewed_batch_service"(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plans jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_commit_reviewed_batch_service','p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plans jsonb'),
('FUNCTION','"public"."rpc_taxonomy_consume_turn_hint_revision_service"(p_conversation_id uuid, p_draft_revision bigint, p_service text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_consume_turn_hint_revision_service','p_conversation_id uuid, p_draft_revision bigint, p_service text'),
('FUNCTION','"public"."rpc_taxonomy_consume_turn_hint_service"(p_conversation_id uuid, p_service text)','{postgres=X/postgres}','public','rpc_taxonomy_consume_turn_hint_service','p_conversation_id uuid, p_service text'),
('FUNCTION','"public"."rpc_taxonomy_ensure_path_service"(p_path text[], p_execution_location_mode text, p_related_labels text[])','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_ensure_path_service','p_path text[], p_execution_location_mode text, p_related_labels text[]'),
('FUNCTION','"public"."rpc_taxonomy_fetch_snapshot_if_changed_v1"(p_known_content_stamp text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_fetch_snapshot_if_changed_v1','p_known_content_stamp text'),
('FUNCTION','"public"."rpc_taxonomy_fetch_snapshot_v1"(p_generation integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_fetch_snapshot_v1','p_generation integer'),
('FUNCTION','"public"."rpc_taxonomy_finalize_reviewed_batch_service"(p_outbox_id uuid, p_lease_token uuid, p_error_code text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_finalize_reviewed_batch_service','p_outbox_id uuid, p_lease_token uuid, p_error_code text'),
('FUNCTION','"public"."rpc_taxonomy_get_unconsumed_turn_hint_service"(p_conversation_id uuid, p_draft_revision bigint)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_get_unconsumed_turn_hint_service','p_conversation_id uuid, p_draft_revision bigint'),
('FUNCTION','"public"."rpc_taxonomy_prepare_admission_service"(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plan jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_prepare_admission_service','p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plan jsonb'),
('FUNCTION','"public"."rpc_taxonomy_query_catalog_service"(p_query jsonb)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_query_catalog_service','p_query jsonb'),
('FUNCTION','"public"."rpc_taxonomy_reconcile_reviewed_outbox_service"(p_limit integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_reconcile_reviewed_outbox_service','p_limit integer'),
('FUNCTION','"public"."rpc_taxonomy_store_classification_turn_hint_service"(p_conversation_id uuid, p_draft_revision bigint, p_service text, p_mode text, p_ambiguity_prompt text, p_reason text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_store_classification_turn_hint_service','p_conversation_id uuid, p_draft_revision bigint, p_service text, p_mode text, p_ambiguity_prompt text, p_reason text'),
('FUNCTION','"public"."rpc_taxonomy_worker_scoped_preview_service"(p_execution_location_mode text, p_skill_label text)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_taxonomy_worker_scoped_preview_service','p_execution_location_mode text, p_skill_label text'),
('FUNCTION','"public"."rpc_test_create_simulation_need"(p_need_id uuid, p_requester_account_id uuid, p_requester_profile_id uuid, p_title text, p_category text, p_city text, p_area text, p_price_rsd integer)','{postgres=X/postgres,service_role=X/postgres}','public','rpc_test_create_simulation_need','p_need_id uuid, p_requester_account_id uuid, p_requester_profile_id uuid, p_title text, p_category text, p_city text, p_area text, p_price_rsd integer'),
('FUNCTION','"public"."rpc_tick_auto_completion"()','{postgres=X/postgres,service_role=X/postgres}','public','rpc_tick_auto_completion',''),
('FUNCTION','"public"."rpc_withdraw_agreement_change"(p_proposal_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_withdraw_agreement_change','p_proposal_id uuid'),
('FUNCTION','"public"."rpc_withdraw_mutual_cancel_v1"(p_proposal_id uuid)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_withdraw_mutual_cancel_v1','p_proposal_id uuid'),
('FUNCTION','"public"."rpc_withdraw_response"(p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text, p_reason text)','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}','public','rpc_withdraw_response','p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text, p_reason text'),
('FUNCTION','"public"."rpc_worker_service_from_application"(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean)','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_worker_service_from_application','p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean'),
('FUNCTION','"public"."rpc_worker_service_from_application"(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean, p_execution_modes text[], p_provider_capacity text, p_expected_capacity_revision integer, p_expected_category_id uuid, p_expected_service_label text)','{postgres=X/postgres,authenticated=X/postgres}','public','rpc_worker_service_from_application','p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean, p_execution_modes text[], p_provider_capacity text, p_expected_capacity_revision integer, p_expected_category_id uuid, p_expected_service_label text'),
('FUNCTION','"public"."rpc_worker_service_from_application"(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_prepare boolean)','{postgres=X/postgres}','public','rpc_worker_service_from_application','p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_prepare boolean'),
('FUNCTION','"public"."rpc_write_agreement_current_location"(p_expected_user_id uuid, p_agreement_id uuid, p_agreement_version integer, p_client_request_id uuid, p_kind text, p_input_sha256 text, p_point jsonb, p_cancel boolean)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','rpc_write_agreement_current_location','p_expected_user_id uuid, p_agreement_id uuid, p_agreement_version integer, p_client_request_id uuid, p_kind text, p_input_sha256 text, p_point jsonb, p_cancel boolean'),
('FUNCTION','"public"."selectable_application_count"(n public.needs)','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','public','selectable_application_count','n public.needs'),
('FUNCTION','"public"."set_updated_at"()','{postgres=X/postgres,service_role=X/postgres}','public','set_updated_at',''),
('FUNCTION','"rls_private"."need_participant_can_read"(p_need_id uuid)','{postgres=X/postgres,authenticated=X/postgres}','rls_private','need_participant_can_read','p_need_id uuid'),
('FUNCTION','"rls_private"."p6_discovery_test_world_accounts"()','{postgres=X/postgres,authenticated=X/postgres}','rls_private','p6_discovery_test_world_accounts',''),
('FUNCTION','"rls_private"."viewer_block_counterparties"()','{postgres=X/postgres,authenticated=X/postgres}','rls_private','viewer_block_counterparties',''),
('SCHEMA','"private"','{postgres=UC/postgres,service_role=U/postgres}',NULL,NULL,NULL),
('SCHEMA','"public"','{pg_database_owner=UC/pg_database_owner,=U/pg_database_owner,postgres=U/pg_database_owner,anon=U/pg_database_owner,authenticated=U/pg_database_owner,service_role=U/pg_database_owner}',NULL,NULL,NULL),
('SCHEMA','"rls_private"','{postgres=UC/postgres,authenticated=U/postgres}',NULL,NULL,NULL)) v(kind,object_name,expected_acl,object_schema,object_basename,identity_arguments) LOOP

  IF target.kind IN ('FUNCTION','PROCEDURE') THEN SELECT p.proacl,p.proowner INTO STRICT prior,owner_id FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace

    WHERE n.nspname=target.object_schema AND p.proname=target.object_basename AND pg_get_function_identity_arguments(p.oid)=target.identity_arguments;

  ELSIF target.kind='SCHEMA' THEN SELECT nspacl,nspowner INTO prior,owner_id FROM pg_namespace WHERE oid=to_regnamespace(target.object_name);

  ELSE SELECT relacl,relowner INTO prior,owner_id FROM pg_class WHERE oid=to_regclass(target.object_name); END IF;

  IF owner_id IS NULL THEN RAISE EXCEPTION 'R01_ACL_TARGET_MISSING'; END IF;

  IF target.expected_acl IS NULL THEN

    IF prior IS NOT NULL THEN RAISE EXCEPTION 'R01_NULL_ACL_PREDECESSOR_MISMATCH: %',target.object_name; END IF;

  ELSE

    FOR principal IN SELECT DISTINCT grantee FROM aclexplode(coalesce(prior,acldefault(

      CASE target.kind WHEN 'FUNCTION' THEN 'f' WHEN 'PROCEDURE' THEN 'f' WHEN 'SCHEMA' THEN 'n' WHEN 'SEQUENCE' THEN 's' ELSE 'r' END::"char",owner_id))) LOOP

      EXECUTE format('REVOKE ALL PRIVILEGES ON %s %s FROM %s',target.kind,target.object_name,

        CASE WHEN principal=0 THEN 'PUBLIC' ELSE quote_ident(pg_get_userbyid(principal)) END);

    END LOOP;

  END IF; END LOOP; END $r01_acl_reset$;

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."account_block_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."account_blocks" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."account_closure_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."account_closure_requests" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."account_lineage_events_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."account_lineage_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."agreement_location_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."agreement_location_points" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."agreement_media_snapshots_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."agreement_mutual_cancellations_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."agreement_personal_periods" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."agreement_photo_uploads_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."agreement_review_comments_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."agreement_reviews" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."agreement_voice_uploads_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."ai_need_open_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."ai_need_turn_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."ai_task_review_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."ai_task_review_pre_evaluations" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."ai_task_reviews" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."ai_test_accounts_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."ai_test_budget_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."ai_test_reservations_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."ai_test_usage_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."capacity4_transaction_probe" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."classification_turn_hints" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."closure_actions_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."closure_dataset_catalog_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."closure_erasure_source_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."closure_executions_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."closure_redaction_certificate_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."closure_redaction_steps_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."closure_scope_sources_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."closure_source_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."closure_start_commands_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."connection_activations" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."connection_policy_versions" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."data_export_artifacts" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."gemini_debug_log" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."gemini_debug_log" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."geo_privacy_20261121_preimage" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."group_conversations_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."group_memberships_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."group_message_visibility_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."group_messages_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."legal_document_versions" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."location_market_configs" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."marketplace_audit_log" TO "postgres";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "private"."marketplace_audit_log_id_seq" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."media_evidence_gaps_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."media_evidence_refs_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."need_draft_save_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."need_edit_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."need_fact_registry" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."need_publication_decisions" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."need_publish_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."need_revision_events" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."owned_media_assets" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."preselection_qa_answer_versions" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."preselection_qa_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."preselection_qa_materiality_decisions" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."preselection_qa_policy_decisions" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."preselection_qa_questions" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."processor_map_entries" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."processor_map_sets" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."processor_provider_inventory" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."provider_capacity_declarations_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."publication_policy_bundles" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."publication_policy_rule_refs" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."push_runtime_readiness" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."qa_ai_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."remaining_search_close_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."requester_identity_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."response_application_snapshots" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."response_decline_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."response_revision_resolution_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."response_submit_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."response_withdraw_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."retention_data_classes" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."retention_holds" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."retention_jobs" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."retention_policy_rules" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."retention_policy_sets" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."retention_scan_cursors" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."rs_district_boundary" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."safety_reports" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."selection_commands" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."support_appeals_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."support_cases_v5" TO "postgres";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "private"."support_cases_v5_case_number_seq" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."support_commands_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."support_decisions_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."support_events_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."support_evidence_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."support_grant_commands_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."support_operator_audit_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."support_operator_grants_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."support_read_markers_v5" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."taxonomy_confirmed_worker_modes_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."taxonomy_match_scope_control_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_admissions_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_aliases" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_aliases" TO "service_role";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "private"."work_taxonomy_aliases_id_seq" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_audit" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_audit" TO "service_role";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "private"."work_taxonomy_audit_id_seq" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_binding_control_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_categories" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_categories" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_category_modes" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_category_modes" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_control" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_control" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_gemini_turn_hints_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_legacy_kind_map" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_legacy_kind_map" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_need_bindings_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_need_skills" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_need_skills" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_need_snapshots" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_need_snapshots" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_pending_control_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_pending_reviews_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_related_acceptances" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_related_acceptances" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_relations" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_relations" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_review_batches_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_review_outbox_control_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_review_outbox_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_risk_actions" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_risk_actions" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_risk_rules" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_risk_rules" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_sentence_prefixes" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_sentence_prefixes" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_service_meanings" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_service_meanings" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_service_scopes" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_service_scopes" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_service_verbs" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_service_verbs" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_standard_coverage" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_standard_coverage" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_turn_hints_resolved_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_worker_bindings_v1" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."work_taxonomy_worker_capabilities" TO "postgres";

GRANT SELECT ON TABLE "private"."work_taxonomy_worker_capabilities" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."worker_ai_reviews" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."worker_ai_saves" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."worker_ai_sessions" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."worker_ai_turns" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."worker_calendar_events" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."worker_calendar_serialization" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "private"."worker_execution_mode_choices" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."access_grants" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."access_grants" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."access_grants" TO "service_role";

GRANT SELECT ON TABLE "public"."access_grants" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."account_legal_acceptance_events" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."account_legal_acceptance_events" TO "service_role";

GRANT SELECT ON TABLE "public"."account_legal_acceptance_events" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_change_proposals" TO "postgres";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_change_proposals" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_change_proposals" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_execution" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_execution" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_execution" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_execution" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_invalidations_v1" TO "postgres";

GRANT SELECT ON TABLE "public"."agreement_invalidations_v1" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_invalidations_v1" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_messages" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_messages" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_messages" TO "service_role";

GRANT SELECT ON TABLE "public"."agreement_messages" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_versions" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_versions" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_versions" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreement_versions" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreements" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreements" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreements" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."agreements" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."ai_action_proposals" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."ai_action_proposals" TO "service_role";

GRANT SELECT ON TABLE "public"."ai_action_proposals" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."ai_conversations" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."ai_conversations" TO "service_role";

GRANT SELECT ON TABLE "public"."ai_conversations" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."ai_messages" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."ai_messages" TO "service_role";

GRANT SELECT ON TABLE "public"."ai_messages" TO "authenticated";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."ai_messages_sequence_no_seq" TO "postgres";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."ai_messages_sequence_no_seq" TO "anon";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."ai_messages_sequence_no_seq" TO "authenticated";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."ai_messages_sequence_no_seq" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."ai_structured_facts" TO "postgres";

GRANT INSERT, SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."ai_structured_facts" TO "anon";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."ai_structured_facts" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."ai_structured_facts" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."app_accounts" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."app_accounts" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."app_accounts" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."app_accounts" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."app_profiles" TO "postgres";

GRANT INSERT, SELECT, UPDATE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."app_profiles" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."app_profiles" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."data_export_requests" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."data_export_requests" TO "service_role";

GRANT SELECT ON TABLE "public"."data_export_requests" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."dispatch_rounds" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."dispatch_rounds" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."dispatch_rounds" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."dispatch_rounds" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."gemini_debug_log" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."gemini_debug_log" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."gemini_debug_log" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."gemini_debug_log" TO "service_role";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."gemini_debug_log_id_seq" TO "postgres";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."gemini_debug_log_id_seq" TO "anon";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."gemini_debug_log_id_seq" TO "authenticated";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."gemini_debug_log_id_seq" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."marketplace_response_versions" TO "postgres";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."marketplace_response_versions" TO "anon";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."marketplace_response_versions" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."marketplace_response_versions" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."marketplace_responses" TO "postgres";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."marketplace_responses" TO "anon";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."marketplace_responses" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."marketplace_responses" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_geography" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_geography" TO "service_role";

GRANT SELECT ON TABLE "public"."need_geography" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_requirement_details" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_requirement_details" TO "service_role";

GRANT SELECT ON TABLE "public"."need_requirement_details" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_selections" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_selections" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_selections" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_selections" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_sensitive" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_sensitive" TO "anon";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_sensitive" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."need_sensitive" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."needs" TO "postgres";

GRANT TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."needs" TO "anon";

GRANT INSERT, UPDATE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."needs" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."needs" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."notification_deliveries" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."notification_deliveries" TO "service_role";

GRANT SELECT ON TABLE "public"."notification_deliveries" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."notification_preferences" TO "postgres";

GRANT SELECT ON TABLE "public"."notification_preferences" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."notification_preferences" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."notification_push_attempts" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."notification_push_attempts" TO "service_role";

GRANT SELECT ON TABLE "public"."notification_push_attempts" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."notification_push_devices" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."notification_push_devices" TO "service_role";

GRANT SELECT ON TABLE "public"."notification_push_devices" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."opportunity_deliveries" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."opportunity_deliveries" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."opportunity_deliveries" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."opportunity_deliveries" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."profile_availability_rules" TO "postgres";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."profile_availability_rules" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."profile_availability_rules" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."profile_availability_windows" TO "postgres";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."profile_availability_windows" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."profile_availability_windows" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."user_activity_events" TO "postgres";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."user_activity_events" TO "anon";

GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."user_activity_events" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."user_activity_events" TO "service_role";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."worker_match_preferences" TO "postgres";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."worker_match_preferences" TO "anon";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."worker_match_preferences" TO "authenticated";

GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE "public"."worker_match_preferences" TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."account_closure_document"(r private.account_closure_requests) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."account_closure_preparation"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."account_is_non_production"(p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."account_lineage"(p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."account_lineage_events_append_only"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."account_reputation"(account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."account_visibility_world"(p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."accounts_same_world"(p_a uuid, p_b uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."admit_push_opportunity_single_target_v1"(p_admission_id uuid, p_authorization_id uuid, p_recipient_user_id uuid, p_event_id uuid, p_delivery_id uuid, p_device_id uuid, p_device_revision bigint, p_bound_session_id uuid, p_expires_at timestamp with time zone, p_receipt_deadline timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."admit_push_single_target_v1"(p_admission_id uuid, p_authorization_id uuid, p_recipient_user_id uuid, p_recipient_role text, p_event_id uuid, p_delivery_id uuid, p_device_id uuid, p_device_revision bigint, p_bound_session_id uuid, p_expires_at timestamp with time zone, p_receipt_deadline timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."after_need_revision"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_action_state"(p_id uuid, p_actor uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_calendar_interval"(p_terms jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_cancellation_facts_v1"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_exact_location_applicable_v1"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_invalidation_cleanup_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_invalidation_surface_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_list_instant_v1"(p_value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_list_search_v1"(p_value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_location_receipt"(c private.agreement_location_commands) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_message_invalidate_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_messages_v1_view"(v jsonb, schema_name text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_photo_asset_guard_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_photo_context_v5"(a uuid, g uuid, v integer, writing boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_photo_document_v5"(a private.agreement_photo_uploads_v5) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_photo_key_v5"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_photo_link_guard_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_photo_message_guard_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_photo_storage_guard_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_photo_transfer_v5"(a private.agreement_photo_uploads_v5) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_review_deadline_v1"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_review_published_v1"(p_review_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_terms_current_v1"(p_agreement_id uuid, p_expected_terms_version integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_voice_asset_guard_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_voice_context_v1"(a uuid, g uuid, v integer, writing boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_voice_document_v1"(a private.agreement_voice_uploads_v1) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_voice_key_v1"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_voice_link_guard_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_voice_message_guard_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_voice_storage_guard_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_voice_surface_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."agreement_voice_transfer_v1"(a private.agreement_voice_uploads_v1) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_account_eligible_v1"(p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_budget_reconcile_stale_v1"(p_limit integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_claim_need_turn_context_v1"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text, p_location_context jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_complete_need_turn_v2_core"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_capture_schedule_continuity boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_location_context_valid"(v jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_location_request_hash"(cid uuid, body text, ctx jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_location_review_matches"(cid uuid, ctx jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_location_turn_document"(aid uuid, cid uuid, rid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_need_turn_context"(p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_need_turn_status"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_task_review_command_document"(rid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_task_review_immutable"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_task_review_policy"(country text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_task_review_source"(cid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_task_review_source_before_media"(cid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_test_price_microusd"(p_prompt_tokens integer, p_output_tokens integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_test_stt_price_microusd"(p_audio_bytes bigint, p_transcript_chars integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ai_turn_sweep_v5"(p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."application_calendar_conflict_v1"(p_response_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."application_capacity_declare_v1"(a uuid, c uuid, declared text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."application_execution_scopes_v1"(p_need_id uuid, p_worker_account_id uuid, p_match jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."assert_application_execution_scope_v1"(p_need_id uuid, p_worker_account_id uuid, p_mode text, p_mixed boolean, p_scope text, p_match jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."assert_application_price_v5"(n public.needs, p_covered_slots integer, p_price_rsd integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."assert_task_replacement_source"(p_source uuid, p_revision integer, p_fingerprint text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."audit_marketplace"(p_actor uuid, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_detail jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."auto_grant_exact_location_on_execution_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."availability_is_future"(kind text, s timestamp with time zone, e timestamp with time zone, at_now timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."availability_timezone_valid"(value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."cancel_replaced_task"(p_need_id uuid, p_need_revision integer, p_reason text) TO "postgres";

GRANT EXECUTE ON PROCEDURE "private"."capacity4_transaction_probe_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."capture_agreement_media_trigger_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."capture_agreement_media_v5"(aid uuid, ver integer, strict_capture boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."capture_case_media_trigger_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."capture_case_media_v5"(kind text, sid uuid, ver bigint, aid uuid, nid uuid, owner_id uuid, conversation uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."capture_media_active_hold_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."category_of_event"(p_event_type text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."check_need_resolved_location_binding"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."claim_retention_job"(p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."classification_conversation_revision_v1"(cid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."classification_hint_owner_open_v1"(cid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_account_key"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_account_restricted"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_action_document_v5"(a private.closure_actions_v5, e private.closure_executions_v5) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_assert_current_v5"(e private.closure_executions_v5) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_assert_open"(a uuid, b uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_auth_dispatched_v5"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_binding_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_blockers_v5"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_agreement_protected_v5"(g uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_assert_current_v5"(e private.closure_executions_v5) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_binding_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_exceptions_v5"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_hard_blockers_v5"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_lock_v5"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_media_protected_v5"(a uuid, p text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_program_digest_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_progress_v5"(e private.closure_executions_v5) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_refresh_steps_v5"(e private.closure_executions_v5) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_erasure_scope_author_v5"(g uuid, v integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_event_restricted"(e public.user_activity_events) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_guard_delivery"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_guard_owned_write"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_redaction_allowed_v5"(rel oid, op text, before_row jsonb, after_row jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_redaction_allowed_v5"(rel oid, op text, before_row jsonb, after_row jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."closure_redaction_patch_v5"(r text, t jsonb, a uuid, g uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_redaction_relations_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_redaction_scope_v5"(r text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_schema_digest_v5_139"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_source_digest_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_support_source_fence_v5"(a uuid, k text, i uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_export_catalog_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_export_rows_v1"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_held_v1"(r text, t jsonb, a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_inventory_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_owner_immutable_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_patch_v1"(r text, t jsonb, a uuid, g uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_profile_erasing_v1"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_project_v1"(r text, t jsonb, a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_reset_sections_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_scope_v1"(r text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_semantic_keys_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_semantic_v1"(v jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."closure_taxonomy_try_owner_v1"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."complete_worker_profile_v1"(p_profile_id uuid, p_review_id uuid, p_displayed_digest text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."current_publication_policy_bundle"(p_policy_id text, p_jurisdiction text, p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_array_v5"(v jsonb, t text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_dataset_catalog"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_descriptor"(p_receipt_id uuid, p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_lock"(p_receipt_id uuid, p_account_id uuid, p_skip_locked boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_maintenance"(p_batch integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_policy_binding"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_projection_sha_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_scalar_v5"(v jsonb, t text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_snapshot"(p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_task_facts_v5"(v jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_worker_areas_v5"(v jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_worker_candidate_v5"(v jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."data_export_worker_provider_capacities_v1"(v jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."dispatch_candidates_v2"(nid uuid, p_limit integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."dispatch_cheap_candidate_admitted"(nid uuid, pid uuid) TO "postgres";

GRANT EXECUTE ON PROCEDURE "private"."dispatch_drain_v1"(IN p_batch integer, IN p_max_seconds integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."dispatch_next_wave"(nid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."dispatch_tick"(p_batch integer, p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."edge_worker_tick_v5"(p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."effective_radius_km"(base_radius integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."emit_event"(p_recipient uuid, p_role text, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_title text, p_body text, p_dedupe_key text, p_urgency text, p_payload jsonb, p_expires_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."enqueue_dispatch"(p_need_id uuid, p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."enqueue_on_need_change"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."execute_retention_job"(p_job_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."expire_lifecycle"(p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."finalize_task_replacement"(p_candidate uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."grant_counterparty_ok"(p_agreement_id uuid, p_granter uuid, p_grantee uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."grant_is_ownable"(p_agreement_id uuid, p_channel text, p_granter uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."group_agreement_changed_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."group_can_send_v5"(g private.group_conversations_v5, u uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."group_member_v5"(g private.group_conversations_v5, u uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."group_message_receipt_v5"(m private.group_messages_v5, replayed boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."group_need_changed_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."group_sync_agreement_v5"(a public.agreements) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_ai_fact_schema"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_ai_fact_write"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_ai_proposal_write"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_availability_timezone"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_closed_remaining_search_delivery"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_closed_remaining_search_response"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_media_evidence_asset_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_media_evidence_storage_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_need_edit_base_marker"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_need_resolved_location_write"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_need_write"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_persistent_availability"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_profile_write"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_remaining_search_close_fields"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_requester_identity_writer"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_resolved_location_fact"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_retention_ai_child"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_retention_ai_origin"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_review_comment_mutation"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_review_immutable"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_unavailable_identity_requirement_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_urgent_need"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_wmp_write"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_worker_dispatch_clock_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_worker_equipment_retired_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_worker_fact_authority"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."guard_worker_preference_authority"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."haversine_km"(lat1 numeric, lng1 numeric, lat2 numeric, lng2 numeric) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."home_agreement_facts_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."identity_admitted"(p_account uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."in_quiet_hours"(p_prefs public.notification_preferences) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."inbox_signal_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."invalidate_resolved_location_fact"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."jsonb_text_array"(p_value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."location_private_text_valid"(value jsonb, max_length integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."location_text_valid"(value jsonb, max_length integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."marketplace_tick"(p_batch integer, p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."match_detail"(nid uuid, pid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."match_detail_for_calendar_interval"(nid uuid, pid uuid, s timestamp with time zone, e timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."match_detail_without_calendar"(nid uuid, pid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."materialize_resolved_location"(nid uuid, cid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."media_assert_task_edit"(aid uuid, cid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."media_asset_document"(a private.owned_media_assets) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."media_evidence_immutable_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."media_evidence_key_v5"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."media_owner_protected_v5"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."media_refs_ready"(aid uuid, refs text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."media_task_refs"(cid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."media_write_task_refs"(c public.ai_conversations, refs text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."mutual_cancel_effective_status_v1"(m private.agreement_mutual_cancellations_v1) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."mutual_cancel_receipt_v1"(m private.agreement_mutual_cancellations_v1, p_uid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."mutual_cancel_settle_v1"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."my_application_state"(p_raw_status text, p_submitted_revision integer, p_current_revision integer, p_need_status text, p_has_agreement boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_candidate_states_v5"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_candidate_states_v5"(p_need_id uuid, p_response_ids uuid[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_edit_base_marker"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_full_edit_snapshot"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_location_review_document"(cid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_material_snapshot"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_publication_context"(p_need_id uuid, p_expected_revision integer, p_owner uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_publication_fingerprint_snapshot"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_publication_location_readiness"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_search_time_admitted_v1"(p_need_id uuid, p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_service_path_categories_v1"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."need_v2_location_ref_valid"(p_value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."normalize_location_point"(value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."normalize_need_location"(value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."normalize_resolved_location"(value jsonb, country text, geo jsonb, address text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."normalize_task_geography"(value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."notification_copy_v5"(p_text text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."notification_preferences_settings"(p public.notification_preferences) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."notification_preferences_write_guard"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."own_application_rows"(p_account uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."own_task_counts"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."platform_payments_enabled"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."platform_price_add_version"(p_product text, p_expected_latest_version integer, p_amount_minor bigint, p_payer_role text, p_unit_basis text, p_effective_at timestamp with time zone, p_currency text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."platform_price_canonical"(p_product text, p_version integer, p_amount_minor bigint, p_currency text, p_payer_role text, p_unit_basis text, p_effective_at timestamp with time zone, p_recorded_at timestamp with time zone, p_previous_sha256 text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."platform_price_list_at"(p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."platform_price_versions"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."pre_v3_application_event"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."profile_trust_visibility_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."provider_capacity_actor_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."provider_capacity_snapshot_v1"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."provider_service_capacity_snapshot_v1"(a uuid, cid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."provider_service_categories_v1"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."public_location_point_sanitize"(value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."public_location_text_sanitize"(value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."public_topology_sanitize"(value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."publication_policy_bundle_ready"(p_bundle_id uuid, p_jurisdiction text, p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."publication_policy_document"(p_bundle_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."push_preference_suppression_v1"(p_user uuid, p_role text, p_event_type text, p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."push_session_valid"(p_user uuid, p_session uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."push_suppression"(p_delivery public.notification_deliveries) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."qa_ai_assert_actor"(a uuid, nid uuid, rev integer, qid uuid, t text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."qa_ai_input_hash"(t text, n uuid, r integer, q uuid, h text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."qa_ai_source"(nid uuid, rev integer, qid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."qa_ai_status"(a uuid, nid uuid, k uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."r06_prepared_input_owner_v1"(a uuid, c uuid, r uuid, purpose text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."received_reviews_detail_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."refresh_worker_calendar_event"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."reject_connection_ledger_mutation"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."reject_need_publication_decision_mutation"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."relative_schedule_end_v5"(p_kind text, p_published_at timestamp with time zone, p_timezone text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."requester_identity_document"(pid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."require_connection_activation_for_new_agreement"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."require_location_country"(value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."resolve_media_snapshot_v5"(owner_id uuid, paths jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."resolved_location_record_valid"(record jsonb, country text, geo jsonb, address text, owner uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."retention_ai_candidate"(p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."retention_ai_source_ready"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."retention_execution_binding"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."retention_maintenance"(p_batch integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."review_comment_input_v1"(p_comment jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."review_receipt"(r private.agreement_reviews, replayed boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."review_tag_catalog"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."review_tags_valid"(tags text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."revoke_data_export_receipt"(p_receipt_id uuid, p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."revoke_push_single_target_v1"(p_admission_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."rpc_ru4b_record_materiality_decision_service"(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."rpc_ru4b_record_materiality_decision_service"(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."rpc_ru4b_record_policy_decision_service"(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."rpc_ru4b_record_policy_decision_service"(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."ru4b_assert_block_authority_ready"(p_worker_account_id uuid, p_requester_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ru4b_assert_numeric_policy_v5"(p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ru4b_assert_rate_authority_ready"(p_actor_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ru4b_content_fingerprint"(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ru4b_exact_materiality"(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ru4b_has_exact_policy_allow"(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ru4b_normalized_question_v5"(p_text text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."ru4b_public_floor_reason"(p_text text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."safety_assert_pair"(a uuid, b uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."safety_event_blocked"(e public.user_activity_events) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."safety_grant_valid"(a uuid, b uuid, granted timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."safety_guard_delivery"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."safety_guard_interaction_write"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."safety_pair_blocked"(a uuid, b uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."safety_pair_key"(a uuid, b uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."safety_report_context_allowed"(actor uuid, target uuid, nid uuid, aid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."sanitize_need_geography_public_topology"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."set_updated_at"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."stage_task_replacement"(p_conversation_id uuid, p_requester_profile_id uuid, p_client_request_id text, p_replacement jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."stale_response_capacity_v1"(a uuid, r uuid, v integer, c uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_allowed_actions_v5"(c private.support_cases_v5, u uuid, g integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_auth_v5"(expected uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_capture_media_v5"(cid uuid, ver integer, snapshot jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_case_guard_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_command_document_v5"(a uuid, k uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_command_key_v5"(a uuid, k uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_decision_document_v5"(d private.support_decisions_v5) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_event_document_v5"(e private.support_events_v5) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_immutable_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_operator_key_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_operator_revision_v5"(a uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_reference_v5"(a uuid, v jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_safe_exit_v5"(a uuid, b uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_safety_capture_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_safety_case_v5"(r private.safety_reports, p_historical boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."support_safety_closure_v5"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."sync_need_completion"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."sync_worker_skills_to_taxonomy_capabilities"(p_account_id uuid, p_skills text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."task_replacement_material"(p_need uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."task_replacement_origin"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_admission_fingerprint_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_admission_fingerprint_v1"() TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_ai_catalog_context_v1"(p_execution_location_mode text, p_limit integer, p_after_key text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_ai_catalog_context_v1"(p_execution_location_mode text, p_limit integer, p_after_key text) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_ai_claim_review_v1"(p_original_task text, p_claim jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_ai_claim_review_v1"(p_original_task text, p_claim jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_apply_reviewed_capture_v2"(p_capture jsonb, p_purpose text, p_expected jsonb, p_request_key uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_browse_children_v1"(p_scope text, p_parent_id uuid, p_limit integer, p_offset integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_browse_children_v1"(p_scope text, p_parent_id uuid, p_limit integer, p_offset integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_capability_tier_inherited_v1"(p_need_id uuid, p_need_revision integer, p_worker_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_capability_tier_inherited_v1"(p_need_id uuid, p_need_revision integer, p_worker_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_capability_tier_v1"(p_need_id uuid, p_need_revision integer, p_worker_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_capability_tier_v1"(p_need_id uuid, p_need_revision integer, p_worker_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_catalog_snapshot_v2"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_catalog_snapshot_v2"() TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_category_path_valid_v1"(p_category_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_check_standard_coverage_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_commit_signed_capture_v2"(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_execution_scope_v1"(p_location_mode text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_execution_scope_v1"(p_location_mode text) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_existing_ai_category_preview_v1"(p_ai_category text, p_public_description text, p_explicit_required_skills text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_existing_ai_category_preview_v1"(p_ai_category text, p_public_description text, p_explicit_required_skills text[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_existing_ai_scoped_preview_v1"(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_existing_ai_scoped_preview_v1"(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_first_plan_complete_receipt_v1"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_safety text, p_turn jsonb, p_taxonomy_plan jsonb, p_completion_digest text, p_was_completed boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_first_plan_input_digest_v1"(p_writer text, p_arguments jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_first_plan_lock_v1"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_guard_parent_move_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_handoff_compatible_v1"(need_handoff jsonb, worker_handoff jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_handoff_compatible_v1"(need_handoff jsonb, worker_handoff jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_handoff_display_v1"(p jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_handoff_display_v1"(p jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_handoff_fit_v1"(p_need_id uuid, p_worker_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_handoff_fit_v1"(p_need_id uuid, p_worker_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_handoff_valid_v1"(p_value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_lock_bound_catalog_v2"(p_version bigint, p_fingerprint text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_natural_task_preview_v1"(p_task text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_natural_task_preview_v1"(p_task text) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_need_classification_digest_v2"(p_account_id uuid, p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_need_mixed_declared_v2"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_need_review_facts_v2"(p_review jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_need_scope_admitted_v2"(p_need_id uuid, p_scope text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_normalize_v1"(p_value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_normalize_v1"(p_value text) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_pending_saved_event_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_preserve_review_handoff_v1"(p jsonb, account_id uuid, conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_preserve_review_handoff_v1"(p jsonb, account_id uuid, conversation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_preview_v1"(p_label text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_preview_v1"(p_label text) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_queue_review_after_save_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_reconcile_pending_reviews_v1"(p_limit integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_register_low_risk_v1"(p_label text, p_policy_decision text, p_requester_reviewed boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_register_low_risk_v1"(p_label text, p_policy_decision text, p_requester_reviewed boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_requirement_tier_inherited_v1"(p_req uuid, p_worker_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_requirement_tier_inherited_v1"(p_req uuid, p_worker_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_resolve_turn_catalog_v1"(p_hint_id uuid, p_input_digest text, p_anchors jsonb, p_safety text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_resolved_turn_proposals_v1"(h private.work_taxonomy_gemini_turn_hints_v1) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_review_candidate_projection_v2"(p_purpose text, p_services jsonb, p_service_modes jsonb, p_owner_account_id uuid, p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_review_exact_projection_v1"(p_purpose text, p_services jsonb, p_service_modes jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_risk_triage_v1"(p_label text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_risk_triage_v1"(p_label text) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_scope_fit_v2"(p_need_id uuid, p_worker_account_id uuid, p_scope text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_service_ancestors_v2"(p_category_id uuid, p_scope text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_service_meaning_ids_v1"(p_label text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_service_meaning_ids_v1"(p_label text) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_service_needs_disambiguation_v1"(p_label text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_service_needs_disambiguation_v1"(p_label text) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_service_path_witness_v2"(p_category_id uuid, p_scope text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_signed_binding_requeue_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_turn_category_identity_v1"(p_category uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_validate_capture_v2"(p_capture jsonb, p_purpose text, p_expected jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_worker_scoped_capability_preview_v1"(p_execution_location_mode text, p_skill_label text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."taxonomy_worker_scoped_capability_preview_v1"(p_execution_location_mode text, p_skill_label text) TO "service_role";

GRANT EXECUTE ON FUNCTION "private"."tg_worker_calendar_agreement_update"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."tg_worker_calendar_version_insert"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."trg_wake_push_worker_on_delivery"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."validate_need_v2_fact"(p_key text, p_value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."validate_need_v2_fact_pre_country"(p_key text, p_value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."validate_need_v2_fact_pre_fastest_retirement"(p_key text, p_value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."validate_need_v2_fact_pre_location"(p_key text, p_value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."validate_worker_areas_v1"(areas jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."viewer_same_world"(p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."viewer_same_world"(p_account_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "private"."wake_push_worker"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."work_trust_counts_v1"(p_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_ai_area_source_continuity_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_ai_document"(cid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_ai_initial"(aid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_ai_patch"(base jsonb, patch jsonb, pid uuid, aid uuid, manual boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_ai_service_mode_context_v1"(p_account_id uuid, p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_ai_source"(aid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_ai_source_hash"(aid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_ai_turn_document"(tid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_ai_turn_recovery_v5"(aid uuid, cid uuid, request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_area_city_key_v1"(value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_area_fit_v1"(areas jsonb, mode text, country text, city text, lat numeric, lng numeric) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_availability_document"(pid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_bind_confirmed_review_v1"(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_calendar_conflict"(p_worker_profile_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_exclude_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_capacity_document"(pid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_dispatch_time_admitted"(nid uuid, pid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_location_document"(pid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_need_fit_v1"(nid uuid, pid uuid, p_first_refusal boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_need_geo_area_v1"(n public.needs, p public.app_profiles, OUT area boolean, OUT dist numeric, OUT radius numeric) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_need_match_v1"(nid uuid, pid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_need_time_tier_v1"(nid uuid, pid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_provider_capacity_bind_review_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_provider_capacity_context_v1"(a uuid, c uuid, modes jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_provider_capacity_draft_next_v1"(old_draft jsonb, skills jsonb, ctx jsonb, changes jsonb, body text) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_provider_capacity_review_v1"(a uuid, c uuid, doc jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_remote_only_activation_ready_v1"(p_account uuid, p_skills text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_remote_review_ready_v1"(p_review jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_saved_areas_v1"(aid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "private"."worker_saved_remote_only_v1"(aid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."covered_slots"(n public.needs) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."covered_slots"(n public.needs) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."covered_slots"(n public.needs) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."discovery_fold_v1"(value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."discovery_fold_v1"(value text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."discovery_fold_v1"(value text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."discovery_for_me_categories_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."discovery_for_me_categories_v1"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."discovery_for_me_categories_v1"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."discovery_for_me_state_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."discovery_for_me_state_v1"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."discovery_for_me_state_v1"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."discovery_for_me_v1"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."discovery_for_me_v1"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."discovery_for_me_v1"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."discovery_remote_admitted_v1"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."discovery_remote_admitted_v1"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."discovery_remote_admitted_v1"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."fn_is_party"(p_agreement_id uuid, p_uid uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."fn_is_party"(p_agreement_id uuid, p_uid uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."fn_need_covered_slots"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."fn_need_covered_slots"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."fn_need_urgency"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."fn_need_urgency"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."fn_need_urgency"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."fn_safety_need_grant_valid"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."fn_safety_need_grant_valid"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."fn_safety_need_grant_valid"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."handle_uskoci_auth_user_created"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."handle_uskoci_auth_user_created"() TO "supabase_auth_admin";

GRANT EXECUTE ON FUNCTION "public"."handle_uskoci_auth_user_created"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."handle_uskoci_auth_user_updated"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."handle_uskoci_auth_user_updated"() TO "supabase_auth_admin";

GRANT EXECUTE ON FUNCTION "public"."handle_uskoci_auth_user_updated"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."is_my_task"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."is_my_task"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."is_my_task"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."metadata_text_array"(value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."metadata_text_array"(value jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."my_cloud_profile_bundle"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."my_cloud_profile_bundle"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."my_cloud_profile_bundle"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."need_relative_schedule_end_v1"(p_kind text, p_published timestamp with time zone, p_timezone text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."need_relative_schedule_end_v1"(p_kind text, p_published timestamp with time zone, p_timezone text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."need_relative_schedule_end_v1"(p_kind text, p_published timestamp with time zone, p_timezone text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."need_time_open_v1"(p_kind text, p_starts timestamp with time zone, p_ends timestamp with time zone, p_published timestamp with time zone, p_timezone text, p_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."need_time_open_v1"(p_kind text, p_starts timestamp with time zone, p_ends timestamp with time zone, p_published timestamp with time zone, p_timezone text, p_at timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."need_time_open_v1"(p_kind text, p_starts timestamp with time zone, p_ends timestamp with time zone, p_published timestamp with time zone, p_timezone text, p_at timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_area"(area text, city text, remote boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_area"(area text, city text, remote boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_area"(area text, city text, remote boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_civil"(value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_civil"(value text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_civil"(value text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_days"(kind text, starts timestamp with time zone, ends timestamp with time zone, zone text, anchor_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_days"(kind text, starts timestamp with time zone, ends timestamp with time zone, zone text, anchor_at timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_days"(kind text, starts timestamp with time zone, ends timestamp with time zone, zone text, anchor_at timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_key"(value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_key"(value text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_key"(value text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_trim"(value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_trim"(value text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_trim"(value text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_unquote"(value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_unquote"(value text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."p6_discovery_unquote"(value text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rls_auto_enable"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rls_auto_enable"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_abandon_worker_ai"(p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_abandon_worker_ai"(p_conversation_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_abandon_worker_ai"(p_conversation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_accept_ai_task_review"(p_review_id uuid, p_displayed_content_digest text, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_accept_ai_task_review"(p_review_id uuid, p_displayed_content_digest text, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_accept_ai_task_review"(p_review_id uuid, p_displayed_content_digest text, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_accept_legal_bundle"(p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_accept_legal_bundle"(p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_accept_legal_bundle"(p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_accept_reviewed_legal_bundle"(p_client_request_id text, p_terms_sha256 text, p_privacy_sha256 text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_accept_reviewed_legal_bundle"(p_client_request_id text, p_terms_sha256 text, p_privacy_sha256 text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_accept_reviewed_legal_bundle"(p_client_request_id text, p_terms_sha256 text, p_privacy_sha256 text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_admit_account_lineage_service"(p_account_id uuid, p_lineage text, p_reason text, p_source_ref text, p_expected_revision integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_admit_account_lineage_service"(p_account_id uuid, p_lineage text, p_reason text, p_source_ref text, p_expected_revision integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_cancellation_v1"(p_agreement_ids uuid[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_cancellation_v1"(p_agreement_ids uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_cancellation_v1"(p_agreement_ids uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_invalidation_visible_v1"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_invalidation_visible_v1"(p_agreement_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_invalidation_visible_v1"(p_agreement_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_mutual_cancel_v1"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_mutual_cancel_v1"(p_agreement_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_mutual_cancel_v1"(p_agreement_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_photo_read_service_v5"(p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_photo_read_service_v5"(p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_photo_upload_service_v5"(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_photo_upload_service_v5"(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_voice_read_service_v1"(p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_voice_read_service_v1"(p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_voice_upload_service_v1"(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_agreement_voice_upload_service_v1"(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_abandon_need_conversation_v2"(p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_abandon_need_conversation_v2"(p_conversation_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_abandon_need_conversation_v2"(p_conversation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_apply_interview_turn_service"(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_apply_interview_turn_service"(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_apply_interview_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_apply_interview_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_apply_legacy_need_turn_service"(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_apply_legacy_need_turn_service"(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_cancel_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_cancel_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_cancel_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_claim_need_location_turn_v1_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text, p_location_context jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_claim_need_location_turn_v1_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text, p_location_context jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_claim_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_claim_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_complete_need_location_turn_v1_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_complete_need_location_turn_v1_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_complete_need_location_turn_with_first_plan_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text, p_taxonomy_plan jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_complete_need_location_turn_with_first_plan_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text, p_taxonomy_plan jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_complete_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_complete_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_complete_need_turn_with_first_plan_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_taxonomy_plan jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_complete_need_turn_with_first_plan_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_taxonomy_plan jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_confirm_fact"(p_fact_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_confirm_fact"(p_fact_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_confirm_fact"(p_fact_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_correct_fact"(p_fact_id uuid, p_value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_correct_fact"(p_fact_id uuid, p_value text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_correct_fact"(p_fact_id uuid, p_value text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_correct_fact_v2"(p_fact_id uuid, p_value jsonb, p_display_value text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_correct_fact_v2"(p_fact_id uuid, p_value jsonb, p_display_value text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_correct_fact_v2"(p_fact_id uuid, p_value jsonb, p_display_value text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_dispatch_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_dispatch_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_dispatch_prepared_input_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input_sha256 text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_dispatch_prepared_input_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input_sha256 text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_fail_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_fail_need_turn_v2_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_need_review_v2"(p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_need_review_v2"(p_conversation_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_need_review_v2"(p_conversation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_conversation"(p_purpose text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_conversation"(p_purpose text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_conversation"(p_purpose text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_need_conversation_owned_v2"(p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_need_conversation_owned_v2"(p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_need_conversation_owned_v2"(p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_need_conversation_v2"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_need_conversation_v2"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_need_conversation_v2"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_need_edit_conversation_v2"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_need_edit_conversation_v2"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_open_need_edit_conversation_v2"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_prepare_input_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_prepare_input_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_propose_fact"(p_conversation_id uuid, p_fact_key text, p_fact_value jsonb, p_source text, p_scope text, p_confidence numeric, p_evidence text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_propose_fact"(p_conversation_id uuid, p_fact_key text, p_fact_value jsonb, p_source text, p_scope text, p_confidence numeric, p_evidence text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_publish_need"(p_conversation_id uuid, p_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_publish_need"(p_conversation_id uuid, p_profile_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_publish_need"(p_conversation_id uuid, p_profile_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_first_plan_completion_service"(p_writer text, p_arguments jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_first_plan_completion_service"(p_writer text, p_arguments jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_need_location_turn_v1"(p_conversation_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_need_location_turn_v1"(p_conversation_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_need_location_turn_v1"(p_conversation_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_need_location_turn_v1_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_need_location_turn_v1_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_prepared_input_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_purpose text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_read_prepared_input_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_purpose text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_recover_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_recover_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_recover_need_turn_v2"(p_conversation_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_test_budget_report_service"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_test_budget_report_service"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_test_budget_reserve_service"(p_account_id uuid, p_operation_id uuid, p_kind text, p_max_cost_microusd bigint) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_test_budget_reserve_service"(p_account_id uuid, p_operation_id uuid, p_kind text, p_max_cost_microusd bigint) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_test_record_usage_service"(p_operation_id uuid, p_model text, p_prompt_tokens integer, p_output_tokens integer, p_total_tokens integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_test_record_usage_service"(p_operation_id uuid, p_model text, p_prompt_tokens integer, p_output_tokens integer, p_total_tokens integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_test_release_unused_reservation_service"(p_operation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_test_release_unused_reservation_service"(p_operation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_test_settle_audio_service"(p_operation_id uuid, p_audio_bytes bigint, p_transcript_chars integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ai_test_settle_audio_service"(p_operation_id uuid, p_audio_bytes bigint, p_transcript_chars integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_apply_profile_avatar"(p_asset_id uuid, p_expected_avatar_path text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_apply_profile_avatar"(p_asset_id uuid, p_expected_avatar_path text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_apply_profile_avatar"(p_asset_id uuid, p_expected_avatar_path text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_authorize_data_export_download"(p_receipt_id uuid, p_artifact_generation uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_authorize_data_export_download"(p_receipt_id uuid, p_artifact_generation uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_authorize_data_export_download"(p_receipt_id uuid, p_artifact_generation uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_begin_push_send"(p_attempt_id uuid, p_lease_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_begin_push_send"(p_attempt_id uuid, p_lease_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_agreement"(p_agreement_id uuid, p_reason text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_agreement"(p_agreement_id uuid, p_reason text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_agreement"(p_agreement_id uuid, p_reason text, p_expected_terms_version integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_agreement"(p_agreement_id uuid, p_reason text, p_expected_terms_version integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_agreement"(p_agreement_id uuid, p_reason text, p_expected_terms_version integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_data_export"(p_receipt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_data_export"(p_receipt_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_data_export"(p_receipt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_media_upload"(p_conversation_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_media_upload"(p_conversation_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_media_upload"(p_conversation_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_need"(p_need_id uuid, p_need_revision integer, p_reason text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_need"(p_need_id uuid, p_need_revision integer, p_reason text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_need"(p_need_id uuid, p_need_revision integer, p_reason text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_qa_classification"(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text_sha256 text, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_qa_classification"(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text_sha256 text, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_qa_classification"(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text_sha256 text, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_worker_ai_turn"(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_worker_ai_turn"(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_cancel_worker_ai_turn"(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_check_preselection_qa_limits_service"(p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_check_preselection_qa_limits_service"(p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_account_closure_action_service"(p_account_id uuid, p_generation uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_account_closure_action_service"(p_account_id uuid, p_generation uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_ai_task_review_evaluation_service"(p_account_id uuid, p_review_id uuid, p_need_id uuid, p_need_revision integer, p_binding jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_ai_task_review_evaluation_service"(p_account_id uuid, p_review_id uuid, p_need_id uuid, p_need_revision integer, p_binding jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_ai_task_review_pre_evaluation_service"(p_account_id uuid, p_review_id uuid, p_input_digest text, p_policy_content_sha256 text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_ai_task_review_pre_evaluation_service"(p_account_id uuid, p_review_id uuid, p_input_digest text, p_policy_content_sha256 text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_data_export"(p_receipt_id uuid, p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_data_export"(p_receipt_id uuid, p_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_data_export_cleanup"(p_receipt_id uuid, p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_data_export_cleanup"(p_receipt_id uuid, p_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_media_upload_service"(p_account_id uuid, p_scope text, p_target_id uuid, p_client_request_id uuid, p_input_sha256 text, p_input_bytes integer, p_input_type text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_media_upload_service"(p_account_id uuid, p_scope text, p_target_id uuid, p_client_request_id uuid, p_input_sha256 text, p_input_bytes integer, p_input_type text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_push_single_target"(p_admission_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_push_single_target"(p_admission_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_push_single_target_receipt"(p_admission_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_push_single_target_receipt"(p_admission_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_push_transport"(p_kind text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_push_transport"(p_kind text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_qa_classification_service"(p_account_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_qa_classification_service"(p_account_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_retention_job"(p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_retention_job"(p_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_text text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_claim_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_text text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_clear_my_agreement_period"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_clear_my_agreement_period"(p_agreement_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_clear_my_agreement_period"(p_agreement_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_clear_profile_avatar"(p_profile_id uuid, p_expected_avatar_path text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_clear_profile_avatar"(p_profile_id uuid, p_expected_avatar_path text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_clear_profile_avatar"(p_profile_id uuid, p_expected_avatar_path text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_close_remaining_search"(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_reason text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_close_remaining_search"(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_reason text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_close_remaining_search"(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_reason text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_closure_api_guard"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_closure_api_guard"() TO "anon";

GRANT EXECUTE ON FUNCTION "public"."rpc_closure_api_guard"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_closure_api_guard"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_account_closure_action_service"(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid, p_evidence text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_account_closure_action_service"(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid, p_evidence text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_ai_task_review_evaluation_service"(p_account_id uuid, p_review_id uuid, p_attempt_id uuid, p_outcome text, p_rule_ids text[], p_safe_reason_codes text[], p_provider_ref text, p_model_ref text, p_not_ready_code text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_ai_task_review_evaluation_service"(p_account_id uuid, p_review_id uuid, p_attempt_id uuid, p_outcome text, p_rule_ids text[], p_safe_reason_codes text[], p_provider_ref text, p_model_ref text, p_not_ready_code text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_ai_task_review_pre_evaluation_service"(p_account_id uuid, p_input_digest text, p_attempt_id uuid, p_outcome text, p_rule_ids text[], p_safe_reason_codes text[], p_model_ref text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_ai_task_review_pre_evaluation_service"(p_account_id uuid, p_input_digest text, p_attempt_id uuid, p_outcome text, p_rule_ids text[], p_safe_reason_codes text[], p_model_ref text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_data_export"(p_receipt_id uuid, p_attempt_id uuid, p_byte_length bigint, p_sha256 text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_data_export"(p_receipt_id uuid, p_attempt_id uuid, p_byte_length bigint, p_sha256 text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_data_export_cleanup"(p_receipt_id uuid, p_artifact_generation uuid, p_cleanup_attempt_id uuid, p_deleted boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_data_export_cleanup"(p_receipt_id uuid, p_artifact_generation uuid, p_cleanup_attempt_id uuid, p_deleted boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_push_transport"(p_attempt_id uuid, p_lease_id uuid, p_result text, p_ticket_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_push_transport"(p_attempt_id uuid, p_lease_id uuid, p_result text, p_ticket_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_qa_classification_service"(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_qa_classification_service"(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_worker_ai_turn_with_first_plan_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb, p_taxonomy_plan jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_worker_ai_turn_with_first_plan_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb, p_taxonomy_plan jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_complete_worker_profile"(p_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_completion"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_completion"(p_agreement_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_completion"(p_agreement_id uuid, p_expected_terms_version integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_completion"(p_agreement_id uuid, p_expected_terms_version integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_completion"(p_agreement_id uuid, p_expected_terms_version integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_data_export_download"(p_receipt_id uuid, p_download_grant_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_data_export_download"(p_receipt_id uuid, p_download_grant_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_data_export_download"(p_receipt_id uuid, p_download_grant_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_need_edit"(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_material jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_need_edit"(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_material jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_need_edit"(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_material jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_need_edit_from_review"(p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_need_edit_from_review"(p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_need_edit_from_review_v2"(p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_need_edit_from_review_v2"(p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_confirm_need_edit_from_review_v2"(p_need_id uuid, p_expected_revision integer, p_conversation_id uuid, p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_declare_my_provider_capacity_v1"(p_capacity text, p_expected_revision integer, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_declare_my_service_capacity_v1"(p_category_id uuid, p_capacity text, p_expected_revision integer, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_decline_response"(p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_decline_response"(p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_decline_response"(p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_delete_draft_need"(p_need_id uuid, p_need_revision integer, p_reason text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_delete_draft_need"(p_need_id uuid, p_need_revision integer, p_reason text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_delete_draft_need"(p_need_id uuid, p_need_revision integer, p_reason text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_discard_profile_avatar"(p_asset_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_discard_profile_avatar"(p_asset_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_discard_profile_avatar"(p_asset_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_discovery_v1"(p_request jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_discovery_v1"(p_request jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_discovery_v1"(p_request jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_dispatch_account_closure_action_service"(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_dispatch_account_closure_action_service"(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_dispatch_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_dispatch_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_dispatch_qa_classification_service"(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_dispatch_qa_classification_service"(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_dispatch_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_dispatch_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_execute_retention_job"(p_job_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_execute_retention_job"(p_job_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_fail_data_export"(p_receipt_id uuid, p_attempt_id uuid, p_failure_code text, p_retryable boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_fail_data_export"(p_receipt_id uuid, p_attempt_id uuid, p_failure_code text, p_retryable boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_fail_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_fail_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_fail_qa_classification_service"(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_fail_qa_classification_service"(p_account_id uuid, p_need_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_fail_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_fail_worker_ai_turn_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_finalize_account_closure_service"(p_account_id uuid, p_generation uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_finalize_account_closure_service"(p_account_id uuid, p_generation uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_block"(p_target_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_block"(p_target_account_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_block"(p_target_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_closure"(p_expected_user_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_closure"(p_expected_user_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_closure"(p_expected_user_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_closure_receipt"(p_expected_user_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_closure_receipt"(p_expected_user_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_closure_receipt"(p_expected_user_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_reputation"(p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_reputation"(p_account_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_account_reputation"(p_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_agreement_workspace"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_agreement_workspace"(p_agreement_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_agreement_workspace"(p_agreement_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_application_provider_capacity_v1"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_application_provider_capacity_v1"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_data_export_status"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_data_export_status"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_data_export_status"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_legal_bundle"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_legal_bundle"() TO "anon";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_legal_bundle"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_legal_bundle"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_agreement_periods"(p_from timestamp with time zone, p_to timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_agreement_periods"(p_from timestamp with time zone, p_to timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_agreement_periods"(p_from timestamp with time zone, p_to timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_agreement_review"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_agreement_review"(p_agreement_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_agreement_review"(p_agreement_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_agreement_review_v2"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_agreement_review_v2"(p_agreement_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_agreement_review_v2"(p_agreement_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_provider_capacity_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_provider_capacity_v1"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_safety_report"(p_report_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_safety_report"(p_report_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_safety_report"(p_report_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_task_relations"(p_need_ids uuid[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_task_relations"(p_need_ids uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_my_task_relations"(p_need_ids uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_lifecycle_receipt"(p_need_id uuid, p_need_revision integer, p_action text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_lifecycle_receipt"(p_need_id uuid, p_need_revision integer, p_action text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_lifecycle_receipt"(p_need_id uuid, p_need_revision integer, p_action text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_location_review"(p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_location_review"(p_conversation_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_location_review"(p_conversation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_publication_context"(p_need_id uuid, p_expected_revision integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_publication_context"(p_need_id uuid, p_expected_revision integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_publication_context"(p_need_id uuid, p_expected_revision integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_search_state"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_search_state"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_need_search_state"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_notification_preferences"(p_expected_user_id uuid, p_role text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_notification_preferences"(p_expected_user_id uuid, p_role text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_notification_preferences"(p_expected_user_id uuid, p_role text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_processor_map_status"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_processor_map_status"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_processor_map_status"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_public_profile"(p_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_public_profile"(p_profile_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_public_profile"(p_profile_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_public_profiles_batch"(p_expected_user_id uuid, p_profile_ids uuid[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_public_profiles_batch"(p_expected_user_id uuid, p_profile_ids uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_public_profiles_batch"(p_expected_user_id uuid, p_profile_ids uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_device"(p_expo_push_token text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_device"(p_expo_push_token text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_device"(p_expo_push_token text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_device_owned"(p_expected_user_id uuid, p_expo_push_token text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_device_owned"(p_expected_user_id uuid, p_expo_push_token text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_device_owned"(p_expected_user_id uuid, p_expo_push_token text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_outcome_metrics"(p_window_hours integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_outcome_metrics"(p_window_hours integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_readiness"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_readiness"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_readiness"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_session_device"(p_expected_user_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_session_device"(p_expected_user_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_session_device"(p_expected_user_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_transport_metrics"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_push_transport_metrics"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_reopen_remaining_search_receipt"(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_reopen_remaining_search_receipt"(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_reopen_remaining_search_receipt"(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_requester_profile_for_edit"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_requester_profile_for_edit"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_requester_profile_for_edit"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_retention_execution_status"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_retention_execution_status"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_retention_execution_status"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_retention_policy_status"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_retention_policy_status"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_retention_policy_status"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_stale_response_capacity_v1"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_stale_response_capacity_v1"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_availability"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_availability"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_availability"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_calendar"(p_from timestamp with time zone, p_to timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_calendar"(p_from timestamp with time zone, p_to timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_calendar"(p_from timestamp with time zone, p_to timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_capacity"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_capacity"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_capacity"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_execution_modes"(p_worker_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_execution_modes"(p_worker_profile_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_execution_modes"(p_worker_profile_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_execution_modes"(p_worker_profile_id uuid, p_include_provider_capacity boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_execution_modes"(p_worker_profile_id uuid, p_include_provider_capacity boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_execution_modes"(p_worker_profile_id uuid, p_include_provider_capacity boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_location"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_location"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_location"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_profile_for_edit"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_profile_for_edit"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_get_worker_profile_for_edit"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_home_agreement_prompts_page_v1"(p_limit integer, p_cursor jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_home_agreement_prompts_page_v1"(p_limit integer, p_cursor jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_home_agreements_summary_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_home_agreements_summary_v1"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_home_attention"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_home_attention"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_home_attention"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_account_closure_work_service"(p_limit integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_account_closure_work_service"(p_limit integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_inbox"(p_role text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_inbox"(p_role text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_inbox"(p_role text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_location_markets"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_location_markets"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_location_markets"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_account_blocks"(p_after uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_account_blocks"(p_after uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_account_blocks"(p_after uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_agreement_groups_page"(p_view jsonb, p_limit integer, p_cursor jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_agreement_groups_page"(p_view jsonb, p_limit integer, p_cursor jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_agreement_groups_page"(p_view jsonb, p_limit integer, p_cursor jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_agreements"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_agreements"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_agreements"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_agreements_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_agreements_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_agreements_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_applications"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_applications"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_applications"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_applications_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid, p_before_rank integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_applications_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid, p_before_rank integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_applications_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid, p_before_rank integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_conversations_v1"(p_expected_user_id uuid, p_limit integer, p_cursor jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_conversations_v1"(p_expected_user_id uuid, p_limit integer, p_cursor jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_conversations_v1"(p_expected_user_id uuid, p_limit integer, p_cursor jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_needs_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_needs_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_needs_page"(p_scope text, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_service_capacity_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_service_capacity_v1"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_tasks"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_tasks"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_my_tasks"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_need_candidates"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_need_candidates"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_need_candidates"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_need_candidates_page"(p_need_id uuid, p_limit integer, p_after_at timestamp with time zone, p_after_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_need_candidates_page"(p_need_id uuid, p_limit integer, p_after_at timestamp with time zone, p_after_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_need_candidates_page"(p_need_id uuid, p_limit integer, p_after_at timestamp with time zone, p_after_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_open_tasks_v3"(p_bbox jsonb, p_filters jsonb, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_open_tasks_v3"(p_bbox jsonb, p_filters jsonb, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_open_tasks_v3"(p_bbox jsonb, p_filters jsonb, p_limit integer, p_before_at timestamp with time zone, p_before_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_owned_ai_history_messages_v1"(p_purpose text, p_conversation_id uuid, p_before_message_id uuid, p_limit integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_owned_ai_history_messages_v1"(p_purpose text, p_conversation_id uuid, p_before_message_id uuid, p_limit integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_owned_ai_history_messages_v1"(p_purpose text, p_conversation_id uuid, p_before_message_id uuid, p_limit integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_owned_ai_history_v1"(p_purpose text, p_before_created_at timestamp with time zone, p_before_id uuid, p_limit integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_owned_ai_history_v1"(p_purpose text, p_before_created_at timestamp with time zone, p_before_id uuid, p_limit integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_owned_ai_history_v1"(p_purpose text, p_before_created_at timestamp with time zone, p_before_id uuid, p_limit integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_received_reviews_v1"(p_limit integer, p_after text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_received_reviews_v1"(p_limit integer, p_after text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_received_reviews_v1"(p_limit integer, p_after text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_review_comments_v1"(p_profile_id uuid, p_limit integer, p_after jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_review_comments_v1"(p_profile_id uuid, p_limit integer, p_after jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_list_review_comments_v1"(p_profile_id uuid, p_limit integer, p_after jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_activity_event_read"(p_event_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_activity_event_read"(p_event_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_activity_event_read"(p_event_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_agreement_messages_read"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_agreement_messages_read"(p_agreement_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_agreement_messages_read"(p_agreement_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_displayed_agreement_messages_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_displayed_agreement_messages_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_displayed_agreement_messages_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_group_messages_read_v5"(p_expected_user_id uuid, p_group_id uuid, p_message_ids uuid[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_group_messages_read_v5"(p_expected_user_id uuid, p_group_id uuid, p_message_ids uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_group_messages_read_v5"(p_expected_user_id uuid, p_group_id uuid, p_message_ids uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_inbox_read"(p_through timestamp with time zone, p_role text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_inbox_read"(p_through timestamp with time zone, p_role text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_inbox_read"(p_through timestamp with time zone, p_role text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_response_viewed"(p_response_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_response_viewed"(p_response_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_response_viewed"(p_response_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_work_done"(p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_work_done"(p_agreement_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_work_done"(p_agreement_id uuid, p_expected_terms_version integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_work_done"(p_agreement_id uuid, p_expected_terms_version integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_mark_work_done"(p_agreement_id uuid, p_expected_terms_version integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_moderate_review_comment_service_v1"(p_review_id uuid, p_action text, p_reason_code text, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_moderate_review_comment_service_v1"(p_review_id uuid, p_action text, p_reason_code text, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_my_work_stats_v1"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_my_work_stats_v1"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_my_work_stats_v1"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_open_worker_ai"(p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_open_worker_ai"(p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_open_worker_ai"(p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_patch_worker_ai"(p_conversation_id uuid, p_expected_revision integer, p_patch jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_patch_worker_ai"(p_conversation_id uuid, p_expected_revision integer, p_patch jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_patch_worker_ai"(p_conversation_id uuid, p_expected_revision integer, p_patch jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_account_closure"(p_expected_user_id uuid, p_expected_revision integer, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_account_closure"(p_expected_user_id uuid, p_expected_revision integer, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_account_closure"(p_expected_user_id uuid, p_expected_revision integer, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_ai_task_review_taxonomy"(p_conversation_id uuid, p_response_deadline timestamp with time zone, p_location jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_ai_task_review_taxonomy"(p_conversation_id uuid, p_response_deadline timestamp with time zone, p_location jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_ai_task_review_taxonomy"(p_conversation_id uuid, p_response_deadline timestamp with time zone, p_location jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_worker_ai_review"(p_conversation_id uuid, p_expected_revision integer, p_activate boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_worker_ai_review"(p_conversation_id uuid, p_expected_revision integer, p_activate boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_worker_ai_review_taxonomy"(p_conversation_id uuid, p_expected_revision integer, p_activate boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_worker_ai_review_taxonomy"(p_conversation_id uuid, p_expected_revision integer, p_activate boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_worker_ai_review_taxonomy"(p_conversation_id uuid, p_expected_revision integer, p_activate boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_worker_ai_review_taxonomy_confirmed"(p_conversation_id uuid, p_expected_revision integer, p_activate boolean, p_selected_modes jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_prepare_worker_ai_review_taxonomy_confirmed"(p_conversation_id uuid, p_expected_revision integer, p_activate boolean, p_selected_modes jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_preview_ai_task_review_publication_context"(p_review_id uuid, p_displayed_content_digest text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_preview_ai_task_review_publication_context"(p_review_id uuid, p_displayed_content_digest text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_preview_ai_task_review_publication_context"(p_review_id uuid, p_displayed_content_digest text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_propose_agreement_change"(p_agreement_id uuid, p_expected_version integer, p_terms jsonb, p_content_hash text, p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_propose_agreement_change"(p_agreement_id uuid, p_expected_version integer, p_terms jsonb, p_content_hash text, p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_propose_agreement_change_v2"(p_agreement_id uuid, p_expected_version integer, p_patch jsonb, p_reason text, p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_propose_agreement_change_v2"(p_agreement_id uuid, p_expected_version integer, p_patch jsonb, p_reason text, p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_propose_agreement_change_v2"(p_agreement_id uuid, p_expected_version integer, p_patch jsonb, p_reason text, p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_propose_mutual_cancel_v1"(p_agreement_id uuid, p_expected_terms_version integer, p_note text, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_propose_mutual_cancel_v1"(p_agreement_id uuid, p_expected_terms_version integer, p_note text, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_propose_mutual_cancel_v1"(p_agreement_id uuid, p_expected_terms_version integer, p_note text, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_public_work_trust_v1"(p_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_public_work_trust_v1"(p_profile_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_public_work_trust_v1"(p_profile_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_publish_accepted_ai_task_review"(p_review_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_publish_accepted_ai_task_review"(p_review_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_publish_accepted_ai_task_review"(p_review_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_publish_need_canonical"(p_need_id uuid, p_expected_revision integer, p_decision_sequence bigint, p_response_deadline timestamp with time zone, p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_publish_need_canonical"(p_need_id uuid, p_expected_revision integer, p_decision_sequence bigint, p_response_deadline timestamp with time zone, p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_publish_need_canonical"(p_need_id uuid, p_expected_revision integer, p_decision_sequence bigint, p_response_deadline timestamp with time zone, p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_publish_processor_map"(p_map_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_entries jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_publish_processor_map"(p_map_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_entries jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_publish_retention_policy"(p_policy_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_rules jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_publish_retention_policy"(p_policy_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_rules jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_account_closure_execution"(p_expected_user_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_account_closure_execution"(p_expected_user_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_account_closure_execution"(p_expected_user_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_account_lineage_service"(p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_account_lineage_service"(p_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_current_location"(p_expected_user_id uuid, p_agreement_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_current_location"(p_expected_user_id uuid, p_agreement_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_current_location"(p_expected_user_id uuid, p_agreement_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_location_command"(p_expected_user_id uuid, p_agreement_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_location_command"(p_expected_user_id uuid, p_agreement_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_location_command"(p_expected_user_id uuid, p_agreement_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_message_window_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer, p_after_count integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_message_window_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer, p_after_count integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_message_window_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer, p_after_count integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_message_window_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer, p_after_count integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_message_window_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer, p_after_count integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_message_window_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer, p_after_count integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_messages_page_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer, p_before_created_at timestamp with time zone, p_before_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_messages_page_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer, p_before_created_at timestamp with time zone, p_before_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_messages_page_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer, p_before_created_at timestamp with time zone, p_before_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_messages_page_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer, p_before_created_at timestamp with time zone, p_before_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_messages_page_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer, p_before_created_at timestamp with time zone, p_before_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_messages_page_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer, p_before_created_at timestamp with time zone, p_before_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_photo_messages_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_photo_messages_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_agreement_photo_messages_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_ai_task_review"(p_review_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_ai_task_review"(p_review_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_ai_task_review"(p_review_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_ai_task_review_pre_evaluation_service"(p_account_id uuid, p_input_digest text, p_policy_content_sha256 text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_ai_task_review_pre_evaluation_service"(p_account_id uuid, p_input_digest text, p_policy_content_sha256 text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_group_command_v5"(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_group_command_v5"(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_group_command_v5"(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_group_context_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_management_after_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_group_context_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_management_after_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_group_context_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_management_after_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_group_messages_v5"(p_expected_user_id uuid, p_group_id uuid, p_after_sequence text, p_before_sequence text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_group_messages_v5"(p_expected_user_id uuid, p_group_id uuid, p_after_sequence text, p_before_sequence text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_group_messages_v5"(p_expected_user_id uuid, p_group_id uuid, p_after_sequence text, p_before_sequence text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_latest_ai_task_review"(p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_latest_ai_task_review"(p_conversation_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_latest_ai_task_review"(p_conversation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_media_asset_service"(p_asset_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_media_asset_service"(p_asset_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_media_upload"(p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_media_upload"(p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_media_upload"(p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_my_legal_acceptance"(p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_my_legal_acceptance"(p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_my_legal_acceptance"(p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_my_safety_report_command"(p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_my_safety_report_command"(p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_my_safety_report_command"(p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_need_media_assets_service"(p_need_id uuid, p_expected_revision integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_need_media_assets_service"(p_need_id uuid, p_expected_revision integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_own_application_command_state_v1"(p_response_id uuid, p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_own_application_command_state_v1"(p_response_id uuid, p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_preselection_qa_command"(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_preselection_qa_command"(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_preselection_qa_command"(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_preselection_qa_context"(p_expected_user_id uuid, p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_preselection_qa_context"(p_expected_user_id uuid, p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_preselection_qa_context"(p_expected_user_id uuid, p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_profile_avatar"(p_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_profile_avatar"(p_profile_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_profile_avatar"(p_profile_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_qa_classification"(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_qa_classification"(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_qa_classification"(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_response_submit_result"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_response_submit_result"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_response_submit_result"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_response_submit_result_with_capacity_v1"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_response_submit_result_with_capacity_v1"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_response_submit_result_with_scope_v2"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_response_submit_result_with_scope_v2"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_safety_target"(p_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_safety_target"(p_profile_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_safety_target"(p_profile_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_selection_result"(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text, p_covered_slots integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_selection_result"(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text, p_covered_slots integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_selection_result"(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text, p_covered_slots integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_task"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_task"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_task"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_task_photos"(p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_task_photos"(p_conversation_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_task_photos"(p_conversation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_worker_ai"(p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_worker_ai"(p_conversation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_worker_ai_context_service"(p_account_id uuid, p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_worker_ai_context_service"(p_account_id uuid, p_conversation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_worker_ai_taxonomy"(p_conversation_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_worker_ai_taxonomy"(p_conversation_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_worker_ai_taxonomy"(p_conversation_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_worker_ai_turn_recovery"(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_worker_ai_turn_recovery"(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_read_worker_ai_turn_recovery"(p_expected_user_id uuid, p_conversation_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_record_need_publication_decision_service"(p_need_id uuid, p_expected_revision integer, p_policy_id text, p_jurisdiction text, p_outcome text, p_rule_ids text[], p_decision_source text, p_safe_reason_codes text[], p_provider_ref text, p_model_ref text, p_reviewer_provenance jsonb, p_service_provenance jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_record_need_publication_decision_service"(p_need_id uuid, p_expected_revision integer, p_policy_id text, p_jurisdiction text, p_outcome text, p_rule_ids text[], p_decision_source text, p_safe_reason_codes text[], p_provider_ref text, p_model_ref text, p_reviewer_provenance jsonb, p_service_provenance jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_record_push_readiness"(p_sender_version text, p_observation text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_record_push_readiness"(p_sender_version text, p_observation text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_redact_account_closure_step_service"(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_redact_account_closure_step_service"(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_remove_task_photo"(p_conversation_id uuid, p_asset_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_remove_task_photo"(p_conversation_id uuid, p_asset_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_remove_task_photo"(p_conversation_id uuid, p_asset_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_renew_data_export_lease"(p_receipt_id uuid, p_attempt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_renew_data_export_lease"(p_receipt_id uuid, p_attempt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_reopen_remaining_search"(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_reopen_remaining_search"(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_reopen_remaining_search"(p_need_id uuid, p_expected_revision integer, p_expected_closed_at timestamp with time zone, p_client_request_id text, p_reason text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_report_problem"(p_agreement_id uuid, p_narrative text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_report_problem"(p_agreement_id uuid, p_narrative text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_report_problem"(p_agreement_id uuid, p_narrative text, p_expected_terms_version integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_report_problem"(p_agreement_id uuid, p_narrative text, p_expected_terms_version integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_report_problem"(p_agreement_id uuid, p_narrative text, p_expected_terms_version integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_request_data_export"(p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_request_data_export"(p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_request_data_export"(p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_application_v1"(p_expected_user_id uuid, p_event_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_application_v1"(p_expected_user_id uuid, p_event_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_application_v1"(p_expected_user_id uuid, p_event_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_event"(p_event_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_event"(p_event_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_event"(p_event_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_message_v1"(p_expected_user_id uuid, p_event_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_message_v1"(p_expected_user_id uuid, p_event_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_message_v1"(p_expected_user_id uuid, p_event_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_opportunity_v1"(p_expected_user_id uuid, p_event_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_opportunity_v1"(p_expected_user_id uuid, p_event_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_activity_opportunity_v1"(p_expected_user_id uuid, p_event_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_data_export_download"(p_receipt_id uuid, p_download_grant_id uuid, p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_data_export_download"(p_receipt_id uuid, p_download_grant_id uuid, p_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_stale_response_after_need_edit"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_stale_response_after_need_edit"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_stale_response_after_need_edit"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_stale_response_after_need_edit"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_stale_response_after_need_edit"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_stale_response_after_need_edit"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_stale_response_with_scope_v2"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_stale_response_with_scope_v2"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_resolve_stale_response_with_scope_v2"(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_respond_agreement_change"(p_proposal_id uuid, p_accept boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_respond_agreement_change"(p_proposal_id uuid, p_accept boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_respond_agreement_change"(p_proposal_id uuid, p_accept boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_respond_mutual_cancel_v1"(p_proposal_id uuid, p_accept boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_respond_mutual_cancel_v1"(p_proposal_id uuid, p_accept boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_respond_mutual_cancel_v1"(p_proposal_id uuid, p_accept boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_retire_push_account"(p_account_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_retire_push_account"(p_account_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_reveal_contact"(p_agreement_id uuid, p_channel text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_reveal_contact"(p_agreement_id uuid, p_channel text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_reveal_contact"(p_agreement_id uuid, p_channel text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_review_account_closure_execution"(p_expected_user_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_review_account_closure_execution"(p_expected_user_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_review_account_closure_execution"(p_expected_user_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_revoke_data_export_download"(p_receipt_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_revoke_data_export_download"(p_receipt_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_revoke_data_export_download"(p_receipt_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_revoke_push_session"(p_expected_user_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_revoke_push_session"(p_expected_user_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_revoke_push_session"(p_expected_user_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_rotate_push_device_owned"(p_expected_user_id uuid, p_previous_device_id uuid, p_previous_revision bigint, p_expo_push_token text, p_platform text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_rotate_push_device_owned"(p_expected_user_id uuid, p_previous_device_id uuid, p_previous_revision bigint, p_expo_push_token text, p_platform text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_rotate_push_device_owned"(p_expected_user_id uuid, p_previous_device_id uuid, p_previous_revision bigint, p_expo_push_token text, p_platform text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_answer_preselection_question"(p_question_id uuid, p_answer_text text, p_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_answer_preselection_question"(p_question_id uuid, p_answer_text text, p_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_answer_preselection_question"(p_question_id uuid, p_answer_text text, p_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_ask_preselection_question"(p_need_id uuid, p_expected_revision integer, p_question_text text, p_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_ask_preselection_question"(p_need_id uuid, p_expected_revision integer, p_question_text text, p_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_ask_preselection_question"(p_need_id uuid, p_expected_revision integer, p_question_text text, p_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_disposition_preselection_question"(p_question_id uuid, p_action text, p_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_disposition_preselection_question"(p_question_id uuid, p_action text, p_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_disposition_preselection_question"(p_question_id uuid, p_action text, p_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_owner_preselection_questions"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_owner_preselection_questions"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_owner_preselection_questions"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_public_preselection_qa"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_public_preselection_qa"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_public_preselection_qa"(p_need_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_record_materiality_decision_service"(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_record_materiality_decision_service"(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_record_policy_decision_service"(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_ru4b_record_policy_decision_service"(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_need_draft_from_review"(p_conversation_id uuid, p_requester_profile_id uuid, p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_need_draft_from_review"(p_conversation_id uuid, p_requester_profile_id uuid, p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_need_draft_from_review"(p_conversation_id uuid, p_requester_profile_id uuid, p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_need_location_review"(p_conversation_id uuid, p_expected_revision text, p_value jsonb, p_confirmed boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_need_location_review"(p_conversation_id uuid, p_expected_revision text, p_value jsonb, p_confirmed boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_need_location_review"(p_conversation_id uuid, p_expected_revision text, p_value jsonb, p_confirmed boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_requester_profile"(p_expected_revision text, p_display_name jsonb, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_requester_profile"(p_expected_revision text, p_display_name jsonb, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_requester_profile"(p_expected_revision text, p_display_name jsonb, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_worker_ai_review"(p_review_id uuid, p_displayed_digest text, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_worker_ai_review"(p_review_id uuid, p_displayed_digest text, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_worker_ai_review"(p_review_id uuid, p_displayed_digest text, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_worker_availability"(p_expected_revision text, p_value jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_worker_availability"(p_expected_revision text, p_value jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_worker_capacity"(p_expected_revision text, p_team_capacity jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_worker_capacity"(p_expected_revision text, p_team_capacity jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_worker_location"(p_expected_revision text, p_value jsonb, p_confirmed boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_save_worker_location"(p_expected_revision text, p_value jsonb, p_confirmed boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_select_response"(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_select_response"(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_select_response"(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_message"(p_agreement_id uuid, p_body text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_message"(p_agreement_id uuid, p_body text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_message"(p_agreement_id uuid, p_body text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_message_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_client_message_id text, p_body text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_message_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_client_message_id text, p_body text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_message_v2"(p_expected_user_id uuid, p_agreement_id uuid, p_client_message_id text, p_body text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_photo_message_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_body text, p_asset_ids uuid[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_photo_message_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_body text, p_asset_ids uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_photo_message_v5"(p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_body text, p_asset_ids uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_voice_message_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_asset_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_voice_message_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_asset_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_agreement_voice_message_v1"(p_expected_user_id uuid, p_agreement_id uuid, p_expected_version integer, p_client_message_id text, p_asset_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_group_message_v5"(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid, p_body text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_group_message_v5"(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid, p_body text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_send_group_message_v5"(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid, p_body text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_account_block"(p_target_account_id uuid, p_blocked boolean, p_expected_revision integer, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_account_block"(p_target_account_id uuid, p_blocked boolean, p_expected_revision integer, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_account_block"(p_target_account_id uuid, p_blocked boolean, p_expected_revision integer, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_contact_grant"(p_agreement_id uuid, p_channel text, p_granted boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_contact_grant"(p_agreement_id uuid, p_channel text, p_granted boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_contact_grant"(p_agreement_id uuid, p_channel text, p_granted boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_my_agreement_period"(p_agreement_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_my_agreement_period"(p_agreement_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_my_agreement_period"(p_agreement_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_notification_preferences"(p_expected_user_id uuid, p_role text, p_settings jsonb, p_expected_revision bigint) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_notification_preferences"(p_expected_user_id uuid, p_role text, p_settings jsonb, p_expected_revision bigint) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_notification_preferences"(p_expected_user_id uuid, p_role text, p_settings jsonb, p_expected_revision bigint) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_notification_preferences_pair_v1"(p_expected_user_id uuid, p_requester_settings jsonb, p_requester_revision bigint, p_worker_settings jsonb, p_worker_revision bigint) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_notification_preferences_pair_v1"(p_expected_user_id uuid, p_requester_settings jsonb, p_requester_revision bigint, p_worker_settings jsonb, p_worker_revision bigint) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_notification_preferences_pair_v1"(p_expected_user_id uuid, p_requester_settings jsonb, p_requester_revision bigint, p_worker_settings jsonb, p_worker_revision bigint) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_push_device"(p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_push_device"(p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_push_device_owned"(p_expected_user_id uuid, p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_push_device_owned"(p_expected_user_id uuid, p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_push_device_owned"(p_expected_user_id uuid, p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_retention_hold"(p_account_id uuid, p_conversation_id uuid, p_hold_key text, p_active boolean, p_expected_revision bigint) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_retention_hold"(p_account_id uuid, p_conversation_id uuid, p_hold_key text, p_active boolean, p_expected_revision bigint) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_set_worker_execution_modes"(p_worker_profile_id uuid, p_modes text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_settle_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text, p_outcome text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_settle_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text, p_outcome text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_stage_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid, p_sha256 text, p_width integer, p_height integer, p_byte_size integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_stage_media_upload_service"(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid, p_sha256 text, p_width integer, p_height integer, p_byte_size integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_start_account_closure_execution"(p_expected_user_id uuid, p_request_id uuid, p_expected_revision integer, p_client_request_id uuid, p_policy_sha256 text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_start_account_closure_execution"(p_expected_user_id uuid, p_request_id uuid, p_expected_revision integer, p_client_request_id uuid, p_policy_sha256 text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_start_account_closure_execution"(p_expected_user_id uuid, p_request_id uuid, p_expected_revision integer, p_client_request_id uuid, p_policy_sha256 text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_storage_account_open"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_storage_account_open"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_storage_account_open"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_agreement_review"(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_agreement_review"(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_agreement_review"(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_agreement_review_v2"(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid, p_comment jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_agreement_review_v2"(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid, p_comment jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_agreement_review_v2"(p_agreement_id uuid, p_target_account_id uuid, p_rating jsonb, p_tags jsonb, p_client_request_id uuid, p_comment jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_classified_preselection_qa"(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_classified_preselection_qa"(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_classified_preselection_qa"(p_expected_user_id uuid, p_type text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_response"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_response"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_response"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_response_with_capacity_v1"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_response_with_capacity_v1"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_response_with_scope_v2"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_response_with_scope_v2"(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_safety_report"(p_target_account_id uuid, p_need_id uuid, p_agreement_id uuid, p_category text, p_reason text, p_narrative text, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_safety_report"(p_target_account_id uuid, p_need_id uuid, p_agreement_id uuid, p_category text, p_reason text, p_narrative text, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_submit_safety_report"(p_target_account_id uuid, p_need_id uuid, p_agreement_id uuid, p_category text, p_reason text, p_narrative text, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_cancel_command_v5"(p_expected_user_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_cancel_command_v5"(p_expected_user_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_cancel_command_v5"(p_expected_user_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_capabilities_v5"(p_expected_user_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_capabilities_v5"(p_expected_user_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_capabilities_v5"(p_expected_user_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_detail_v5"(p_expected_user_id uuid, p_case_id uuid, p_after_sequence text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_detail_v5"(p_expected_user_id uuid, p_case_id uuid, p_after_sequence text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_detail_v5"(p_expected_user_id uuid, p_case_id uuid, p_after_sequence text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_find_context_v5"(p_expected_user_id uuid, p_kind text, p_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_find_context_v5"(p_expected_user_id uuid, p_kind text, p_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_find_context_v5"(p_expected_user_id uuid, p_kind text, p_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_inbox_v5"(p_expected_user_id uuid, p_mode text, p_before_case_number text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_inbox_v5"(p_expected_user_id uuid, p_mode text, p_before_case_number text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_inbox_v5"(p_expected_user_id uuid, p_mode text, p_before_case_number text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_mark_read_v5"(p_expected_user_id uuid, p_case_id uuid, p_sequence text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_mark_read_v5"(p_expected_user_id uuid, p_case_id uuid, p_sequence text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_mark_read_v5"(p_expected_user_id uuid, p_case_id uuid, p_sequence text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_media_service_v5"(p_account_id uuid, p_session_id uuid, p_case_id uuid, p_asset_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_media_service_v5"(p_account_id uuid, p_session_id uuid, p_case_id uuid, p_asset_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_read_command_v5"(p_expected_user_id uuid, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_read_command_v5"(p_expected_user_id uuid, p_client_request_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_read_command_v5"(p_expected_user_id uuid, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_set_operator_service_v5"(p_account_id uuid, p_active boolean, p_expected_revision integer, p_client_request_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_set_operator_service_v5"(p_account_id uuid, p_active boolean, p_expected_revision integer, p_client_request_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_submit_v5"(p_expected_user_id uuid, p_client_request_id uuid, p_kind text, p_case_id uuid, p_expected_revision integer, p_payload_text text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_submit_v5"(p_expected_user_id uuid, p_client_request_id uuid, p_kind text, p_case_id uuid, p_expected_revision integer, p_payload_text text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_support_submit_v5"(p_expected_user_id uuid, p_client_request_id uuid, p_kind text, p_case_id uuid, p_expected_revision integer, p_payload_text text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_ai_catalog_context_service"(p_execution_location_mode text, p_limit integer, p_after_key text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_ai_catalog_context_service"(p_execution_location_mode text, p_limit integer, p_after_key text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_ai_scoped_preview_service"(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_ai_scoped_preview_service"(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_approve_admission"(p_admission_id uuid, p_plan_digest text, p_displayed_review_digest text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_approve_admission"(p_admission_id uuid, p_plan_digest text, p_displayed_review_digest text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_approve_admission"(p_admission_id uuid, p_plan_digest text, p_displayed_review_digest text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_assign_worker_categories_service"(p_worker_account_id uuid, p_category_ids uuid[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_assign_worker_categories_service"(p_worker_account_id uuid, p_category_ids uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_assign_worker_skills_service"(p_worker_account_id uuid, p_skill_labels text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_assign_worker_skills_service"(p_worker_account_id uuid, p_skill_labels text[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_bind_ready_reviews_service"(p_limit integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_bind_ready_reviews_service"(p_limit integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_bind_reviewed_need_service"(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_need_id uuid, p_need_revision integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_bind_reviewed_need_service"(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_need_id uuid, p_need_revision integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_bind_reviewed_worker_service"(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_profile_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_bind_reviewed_worker_service"(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_profile_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_capture_gemini_turn_hints_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_turn_id uuid, p_attempt_id uuid, p_purpose text, p_catalog_version bigint, p_proposals jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_capture_gemini_turn_hints_service"(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_turn_id uuid, p_attempt_id uuid, p_purpose text, p_catalog_version bigint, p_proposals jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_claim_reviewed_batches_service"(p_limit integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_claim_reviewed_batches_service"(p_limit integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_commit_admission_service"(p_admission_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_commit_admission_service"(p_admission_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_commit_reviewed_batch_service"(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plans jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_commit_reviewed_batch_service"(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plans jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_consume_turn_hint_revision_service"(p_conversation_id uuid, p_draft_revision bigint, p_service text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_consume_turn_hint_revision_service"(p_conversation_id uuid, p_draft_revision bigint, p_service text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_consume_turn_hint_service"(p_conversation_id uuid, p_service text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_ensure_path_service"(p_path text[], p_execution_location_mode text, p_related_labels text[]) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_ensure_path_service"(p_path text[], p_execution_location_mode text, p_related_labels text[]) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_fetch_snapshot_if_changed_v1"(p_known_content_stamp text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_fetch_snapshot_if_changed_v1"(p_known_content_stamp text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_fetch_snapshot_v1"(p_generation integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_fetch_snapshot_v1"(p_generation integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_finalize_reviewed_batch_service"(p_outbox_id uuid, p_lease_token uuid, p_error_code text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_finalize_reviewed_batch_service"(p_outbox_id uuid, p_lease_token uuid, p_error_code text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_get_unconsumed_turn_hint_service"(p_conversation_id uuid, p_draft_revision bigint) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_get_unconsumed_turn_hint_service"(p_conversation_id uuid, p_draft_revision bigint) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_prepare_admission_service"(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plan jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_prepare_admission_service"(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid, p_plan jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_query_catalog_service"(p_query jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_query_catalog_service"(p_query jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_reconcile_reviewed_outbox_service"(p_limit integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_reconcile_reviewed_outbox_service"(p_limit integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_store_classification_turn_hint_service"(p_conversation_id uuid, p_draft_revision bigint, p_service text, p_mode text, p_ambiguity_prompt text, p_reason text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_store_classification_turn_hint_service"(p_conversation_id uuid, p_draft_revision bigint, p_service text, p_mode text, p_ambiguity_prompt text, p_reason text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_worker_scoped_preview_service"(p_execution_location_mode text, p_skill_label text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_taxonomy_worker_scoped_preview_service"(p_execution_location_mode text, p_skill_label text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_test_create_simulation_need"(p_need_id uuid, p_requester_account_id uuid, p_requester_profile_id uuid, p_title text, p_category text, p_city text, p_area text, p_price_rsd integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_test_create_simulation_need"(p_need_id uuid, p_requester_account_id uuid, p_requester_profile_id uuid, p_title text, p_category text, p_city text, p_area text, p_price_rsd integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_tick_auto_completion"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_tick_auto_completion"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_withdraw_agreement_change"(p_proposal_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_withdraw_agreement_change"(p_proposal_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_withdraw_agreement_change"(p_proposal_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_withdraw_mutual_cancel_v1"(p_proposal_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_withdraw_mutual_cancel_v1"(p_proposal_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_withdraw_mutual_cancel_v1"(p_proposal_id uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_withdraw_response"(p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text, p_reason text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_withdraw_response"(p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text, p_reason text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."rpc_withdraw_response"(p_response_id uuid, p_need_revision integer, p_response_version integer, p_client_request_id text, p_reason text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_worker_service_from_application"(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_worker_service_from_application"(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_worker_service_from_application"(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean, p_execution_modes text[], p_provider_capacity text, p_expected_capacity_revision integer, p_expected_category_id uuid, p_expected_service_label text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_worker_service_from_application"(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_expected_application_version integer, p_prepare boolean, p_execution_modes text[], p_provider_capacity text, p_expected_capacity_revision integer, p_expected_category_id uuid, p_expected_service_label text) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_worker_service_from_application"(p_expected_user_id uuid, p_application_id uuid, p_worker_profile_id uuid, p_prepare boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_write_agreement_current_location"(p_expected_user_id uuid, p_agreement_id uuid, p_agreement_version integer, p_client_request_id uuid, p_kind text, p_input_sha256 text, p_point jsonb, p_cancel boolean) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."rpc_write_agreement_current_location"(p_expected_user_id uuid, p_agreement_id uuid, p_agreement_version integer, p_client_request_id uuid, p_kind text, p_input_sha256 text, p_point jsonb, p_cancel boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."rpc_write_agreement_current_location"(p_expected_user_id uuid, p_agreement_id uuid, p_agreement_version integer, p_client_request_id uuid, p_kind text, p_input_sha256 text, p_point jsonb, p_cancel boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."selectable_application_count"(n public.needs) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."selectable_application_count"(n public.needs) TO "authenticated";

GRANT EXECUTE ON FUNCTION "public"."selectable_application_count"(n public.needs) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."set_updated_at"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."set_updated_at"() TO "service_role";

GRANT EXECUTE ON FUNCTION "rls_private"."need_participant_can_read"(p_need_id uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "rls_private"."need_participant_can_read"(p_need_id uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION "rls_private"."p6_discovery_test_world_accounts"() TO "postgres";

GRANT EXECUTE ON FUNCTION "rls_private"."p6_discovery_test_world_accounts"() TO "authenticated";

GRANT EXECUTE ON FUNCTION "rls_private"."viewer_block_counterparties"() TO "postgres";

GRANT EXECUTE ON FUNCTION "rls_private"."viewer_block_counterparties"() TO "authenticated";

GRANT USAGE, CREATE ON SCHEMA "private" TO "postgres";

GRANT USAGE ON SCHEMA "private" TO "service_role";

GRANT USAGE, CREATE ON SCHEMA "public" TO "pg_database_owner";

GRANT USAGE ON SCHEMA "public" TO PUBLIC;

GRANT USAGE ON SCHEMA "public" TO "postgres";

GRANT USAGE ON SCHEMA "public" TO "anon";

GRANT USAGE ON SCHEMA "public" TO "authenticated";

GRANT USAGE ON SCHEMA "public" TO "service_role";

GRANT USAGE, CREATE ON SCHEMA "rls_private" TO "postgres";

GRANT USAGE ON SCHEMA "rls_private" TO "authenticated";

GRANT SELECT ("id") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("requester_account_id") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("requester_profile_id") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("status") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("title") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("description") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("category") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("approximate_city") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("approximate_area") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("approximate_lat") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("approximate_lng") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("schedule_kind") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("starts_at") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("ends_at") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("required_slots") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("mode") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("requester_price_rsd") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("required_skills") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("required_tools") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("required_vehicles") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("verified_identity_required") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("urgent") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("public_photo_paths") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("revision") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("published_at") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("created_at") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("updated_at") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("urgent_activated_at") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("urgent_expires_at") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("urgent_policy_version") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("minimum_experience_years") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("execution_location_mode") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("approx_geog") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("required_licenses") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("remaining_search_closed_at") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("task_country_code") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("task_timezone") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("price_basis") ON TABLE "public"."needs" TO "authenticated";

GRANT SELECT ("category_id") ON TABLE "public"."needs" TO "authenticated";

ALTER ROLE authenticator SET pgrst.db_pre_request = 'public.rpc_closure_api_guard';

CREATE EVENT TRIGGER "ensure_rls" ON ddl_command_end WHEN TAG IN ('CREATE TABLE','CREATE TABLE AS','SELECT INTO') EXECUTE FUNCTION public.rls_auto_enable();

ALTER EVENT TRIGGER "ensure_rls" ENABLE;

SET LOCAL check_function_bodies = on;

NOTIFY pgrst, 'reload schema';

NOTIFY pgrst, 'reload config';

INSERT INTO uskoci_lab.replay_progress(stage,source_sha256) VALUES (7,'d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d');

COMMIT;
