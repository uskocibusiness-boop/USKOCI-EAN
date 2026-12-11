-- LAB-only source preimage stage 6/7; source SHA256 d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d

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
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 5
    OR (5 > 0 AND NOT EXISTS (
      SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage = 5 AND source_sha256 = 'd761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d'
    ))
    OR EXISTS (SELECT 1 FROM uskoci_lab.replay_progress WHERE stage = 6)
  THEN RAISE EXCEPTION 'LAB_REPLAY_WRONG_TARGET_OR_ORDER'; END IF;
  IF EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_REPLAY_EXTERNAL_STATE_CHANGED'; END IF;
END $lab_guard$;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "committed_at" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."work_taxonomy_review_outbox_control_v1" ALTER COLUMN "singleton" SET DEFAULT true;

ALTER TABLE "private"."work_taxonomy_review_outbox_control_v1" ALTER COLUMN "enabled" SET DEFAULT false;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "state" SET DEFAULT 'PENDING'::text;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "attempts" SET DEFAULT 0;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "retry_after" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "binding_state" SET DEFAULT 'PENDING'::text;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "binding_attempts" SET DEFAULT 0;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "binding_retry_after" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."work_taxonomy_risk_actions" ALTER COLUMN "policy_version" SET DEFAULT 1;

ALTER TABLE "private"."work_taxonomy_risk_actions" ALTER COLUMN "enabled" SET DEFAULT true;

ALTER TABLE "private"."work_taxonomy_risk_rules" ALTER COLUMN "policy_version" SET DEFAULT 1;

ALTER TABLE "private"."work_taxonomy_risk_rules" ALTER COLUMN "enabled" SET DEFAULT true;

ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "verification" SET DEFAULT 'VERIFIED'::text;

ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "reviewed_at" SET DEFAULT now();

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ALTER COLUMN "bound_at" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ALTER COLUMN "allow_related_offers" SET DEFAULT false;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ALTER COLUMN "excluded" SET DEFAULT false;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "private"."worker_ai_reviews" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "private"."worker_ai_reviews" ALTER COLUMN "created_at" SET DEFAULT clock_timestamp();

ALTER TABLE "private"."worker_ai_saves" ALTER COLUMN "created_at" SET DEFAULT clock_timestamp();

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "revision" SET DEFAULT 0;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "safety" SET DEFAULT 'ALLOW'::text;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "created_at" SET DEFAULT clock_timestamp();

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "provider_capacity_draft" SET DEFAULT '[]'::jsonb;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "turn_id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "attempt_id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "created_at" SET DEFAULT clock_timestamp();

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "provider_dispatched" SET DEFAULT false;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."worker_calendar_serialization" ALTER COLUMN "touched_at" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."worker_execution_mode_choices" ALTER COLUMN "consent_source" SET DEFAULT 'EXPLICIT_PROFILE_REVIEW'::text;

ALTER TABLE "private"."worker_execution_mode_choices" ALTER COLUMN "confirmed_at" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."worker_execution_mode_choices" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."access_grants" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."access_grants" ALTER COLUMN "status" SET DEFAULT 'GRANTED'::text;

ALTER TABLE "public"."access_grants" ALTER COLUMN "granted_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "acceptance_context" SET DEFAULT 'ACCOUNT_TERMS_PRIVACY_ACK'::text;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "accepted_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "status" SET DEFAULT 'PENDING'::text;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "mode" SET DEFAULT 'PHYSICAL'::text;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "state" SET DEFAULT 'CONFIRMED'::text;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "photo_asset_ids" SET DEFAULT '{}'::uuid[];

ALTER TABLE "public"."agreement_versions" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."agreements" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."agreements" ALTER COLUMN "current_version" SET DEFAULT 1;

ALTER TABLE "public"."agreements" ALTER COLUMN "status" SET DEFAULT 'CONFIRMED'::text;

ALTER TABLE "public"."agreements" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."agreements" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "status" SET DEFAULT 'PROPOSED'::text;

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "status" SET DEFAULT 'OPEN'::text;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "fact_schema_version" SET DEFAULT 'LEGACY_TEXT_V1'::text;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "retention_unbound_origin" SET DEFAULT false;

ALTER TABLE "public"."ai_messages" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."ai_messages" ALTER COLUMN "proposed_fact_ids" SET DEFAULT '{}'::uuid[];

ALTER TABLE "public"."ai_messages" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "fact_schema_version" SET DEFAULT 'LEGACY_TEXT_V1'::text;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "value_type" SET DEFAULT 'TEXT'::text;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "full_name" SET DEFAULT ''::text;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "city" SET DEFAULT ''::text;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "phone" SET DEFAULT ''::text;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "active_mode" SET DEFAULT 'requester'::text;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "onboarding_complete" SET DEFAULT false;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."app_accounts" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."app_profiles" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."app_profiles" ALTER COLUMN "display_name" SET DEFAULT ''::text;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "city" SET DEFAULT ''::text;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "headline" SET DEFAULT ''::text;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "bio" SET DEFAULT ''::text;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "account_type" SET DEFAULT 'INDIVIDUAL'::text;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "profile_status" SET DEFAULT 'DRAFT'::text;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "years_experience" SET DEFAULT 0;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "portfolio" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "skills" SET DEFAULT ARRAY[]::text[];

ALTER TABLE "public"."app_profiles" ALTER COLUMN "radius_km" SET DEFAULT 15;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "available_now" SET DEFAULT false;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "team_capacity" SET DEFAULT 1;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "tools" SET DEFAULT ARRAY[]::text[];

ALTER TABLE "public"."app_profiles" ALTER COLUMN "licenses" SET DEFAULT ARRAY[]::text[];

ALTER TABLE "public"."app_profiles" ALTER COLUMN "vehicles" SET DEFAULT ARRAY[]::text[];

ALTER TABLE "public"."app_profiles" ALTER COLUMN "exclusions" SET DEFAULT ARRAY[]::text[];

ALTER TABLE "public"."app_profiles" ALTER COLUMN "minimum_fee_rsd" SET DEFAULT 0;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."app_profiles" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "request_kind" SET DEFAULT 'ACCESS_EXPORT'::text;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "request_source" SET DEFAULT 'IN_APP_AUTHENTICATED'::text;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "status" SET DEFAULT 'REQUESTED'::text;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "requested_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "export_attempt_count" SET DEFAULT 0;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "budget_source" SET DEFAULT 'FIXED'::text;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "status" SET DEFAULT 'SENT'::text;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."gemini_debug_log" ALTER COLUMN "id" SET DEFAULT nextval('public.gemini_debug_log_id_seq'::regclass);

ALTER TABLE "public"."gemini_debug_log" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "scope_note" SET DEFAULT ''::text;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "current_version" SET DEFAULT 1;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "covered_slots" SET DEFAULT 1;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "scope_note" SET DEFAULT ''::text;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "bounded_message" SET DEFAULT ''::text;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."need_geography" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."need_requirement_details" ALTER COLUMN "critical_conditions" SET DEFAULT '{}'::text[];

ALTER TABLE "public"."need_requirement_details" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."need_selections" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."need_selections" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."need_selections" ALTER COLUMN "status" SET DEFAULT 'SELECTED'::text;

ALTER TABLE "public"."need_selections" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."need_sensitive" ALTER COLUMN "exact_address" SET DEFAULT ''::text;

ALTER TABLE "public"."need_sensitive" ALTER COLUMN "access_notes" SET DEFAULT ''::text;

ALTER TABLE "public"."need_sensitive" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."needs" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."needs" ALTER COLUMN "status" SET DEFAULT 'DRAFT'::text;

ALTER TABLE "public"."needs" ALTER COLUMN "approximate_city" SET DEFAULT ''::text;

ALTER TABLE "public"."needs" ALTER COLUMN "approximate_area" SET DEFAULT ''::text;

ALTER TABLE "public"."needs" ALTER COLUMN "schedule_kind" SET DEFAULT 'FLEXIBLE'::text;

ALTER TABLE "public"."needs" ALTER COLUMN "required_slots" SET DEFAULT 1;

ALTER TABLE "public"."needs" ALTER COLUMN "required_skills" SET DEFAULT '{}'::text[];

ALTER TABLE "public"."needs" ALTER COLUMN "required_tools" SET DEFAULT '{}'::text[];

ALTER TABLE "public"."needs" ALTER COLUMN "required_vehicles" SET DEFAULT '{}'::text[];

ALTER TABLE "public"."needs" ALTER COLUMN "verified_identity_required" SET DEFAULT false;

ALTER TABLE "public"."needs" ALTER COLUMN "urgent" SET DEFAULT false;

ALTER TABLE "public"."needs" ALTER COLUMN "public_photo_paths" SET DEFAULT '{}'::text[];

ALTER TABLE "public"."needs" ALTER COLUMN "revision" SET DEFAULT 1;

ALTER TABLE "public"."needs" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."needs" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."needs" ALTER COLUMN "execution_location_mode" SET DEFAULT 'STATIONARY'::text;

ALTER TABLE "public"."needs" ALTER COLUMN "required_licenses" SET DEFAULT '{}'::text[];

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "priority" SET DEFAULT 'NORMAL'::text;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "in_app_enabled" SET DEFAULT true;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "push_enabled" SET DEFAULT false;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "opportunities_enabled" SET DEFAULT true;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "responses_enabled" SET DEFAULT true;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "dogovor_enabled" SET DEFAULT true;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "execution_enabled" SET DEFAULT true;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "recovery_enabled" SET DEFAULT true;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "account_enabled" SET DEFAULT true;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "quiet_hours_enabled" SET DEFAULT false;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "quiet_timezone" SET DEFAULT 'Europe/Belgrade'::text;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "urgent_overrides_quiet_hours" SET DEFAULT false;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "revision" SET DEFAULT 0;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "provider" SET DEFAULT 'EXPO_PUSH'::text;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "send_count" SET DEFAULT 0;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "rejected_ticket_ids" SET DEFAULT '{}'::text[];

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "active" SET DEFAULT true;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "last_seen_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "revision" SET DEFAULT 0;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "match_score" SET DEFAULT 0;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "score_components" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "reason_codes" SET DEFAULT '{}'::text[];

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "status" SET DEFAULT 'READY'::text;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "label" SET DEFAULT ''::text;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "active" SET DEFAULT true;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "label" SET DEFAULT ''::text;

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "availability_state" SET DEFAULT 'AVAILABLE'::text;

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "urgency" SET DEFAULT 'NORMAL'::text;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "payload" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "timezone" SET DEFAULT 'Europe/Belgrade'::text;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "proactive_notifications" SET DEFAULT true;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "same_day_urgent_notifications" SET DEFAULT true;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "buffer_minutes" SET DEFAULT 30;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "created_at" SET DEFAULT statement_timestamp();

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "updated_at" SET DEFAULT statement_timestamp();

ALTER TABLE "private"."account_block_commands" ALTER COLUMN "actor_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_block_commands" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_block_commands" ALTER COLUMN "target_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_block_commands" ALTER COLUMN "input_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_block_commands" ALTER COLUMN "receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_block_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_blocks" ALTER COLUMN "blocker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_blocks" ALTER COLUMN "blocked_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_blocks" ALTER COLUMN "active" SET STORAGE PLAIN;

ALTER TABLE "private"."account_blocks" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "private"."account_blocks" ALTER COLUMN "last_blocked_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_blocks" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_commands" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_commands" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_commands" ALTER COLUMN "input_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_closure_commands" ALTER COLUMN "receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_closure_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_requests" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_requests" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_requests" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_closure_requests" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_requests" ALTER COLUMN "requested_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_requests" ALTER COLUMN "prepared_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_requests" ALTER COLUMN "preparation" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_closure_requests" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_requests" ALTER COLUMN "closed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_closure_requests" ALTER COLUMN "execution_receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_lineage_events_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_lineage_events_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_lineage_events_v5" ALTER COLUMN "from_lineage" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_lineage_events_v5" ALTER COLUMN "to_lineage" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_lineage_events_v5" ALTER COLUMN "reason" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_lineage_events_v5" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_lineage_events_v5" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "private"."account_lineage_events_v5" ALTER COLUMN "recorded_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_lineage_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."account_lineage_v5" ALTER COLUMN "lineage" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_lineage_v5" ALTER COLUMN "reason" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_lineage_v5" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."account_lineage_v5" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "private"."account_lineage_v5" ALTER COLUMN "admitted_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_lineage_v5" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_commands" ALTER COLUMN "actor_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_commands" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_commands" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_commands" ALTER COLUMN "agreement_version" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_commands" ALTER COLUMN "kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_location_commands" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_location_commands" ALTER COLUMN "input_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_location_commands" ALTER COLUMN "semantic_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_location_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_points" ALTER COLUMN "actor_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_points" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_points" ALTER COLUMN "latitude" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_points" ALTER COLUMN "longitude" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_points" ALTER COLUMN "accuracy_meters" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_points" ALTER COLUMN "captured_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_location_points" ALTER COLUMN "shared_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_media_snapshots_v5" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_media_snapshots_v5" ALTER COLUMN "agreement_version" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_media_snapshots_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_media_snapshots_v5" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_media_snapshots_v5" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_media_snapshots_v5" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_media_snapshots_v5" ALTER COLUMN "assets" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_media_snapshots_v5" ALTER COLUMN "content_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_media_snapshots_v5" ALTER COLUMN "captured_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "agreement_version" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "proposer_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "responder_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "message_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ALTER COLUMN "responded_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_personal_periods" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_personal_periods" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_personal_periods" ALTER COLUMN "starts_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_personal_periods" ALTER COLUMN "ends_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_personal_periods" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "agreement_version" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "input_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "input_bytes" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "input_type" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "admitted_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "cancelled_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "sanitized_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "storage_path" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "width" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "height" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "byte_size" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "dispatch_state" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "dispatch_outcome" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_photo_uploads_v5" ALTER COLUMN "attached_message_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_review_comments_v1" ALTER COLUMN "review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_review_comments_v1" ALTER COLUMN "author_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_review_comments_v1" ALTER COLUMN "target_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_review_comments_v1" ALTER COLUMN "comment" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_review_comments_v1" ALTER COLUMN "comment_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_review_comments_v1" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_review_comments_v1" ALTER COLUMN "hidden_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_review_comments_v1" ALTER COLUMN "hidden_reason_code" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_reviews" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_reviews" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_reviews" ALTER COLUMN "reviewer_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_reviews" ALTER COLUMN "target_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_reviews" ALTER COLUMN "rating" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_reviews" ALTER COLUMN "tags" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_reviews" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_reviews" ALTER COLUMN "input_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_reviews" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "agreement_version" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "input_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "input_bytes" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "input_type" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "admitted_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "cancelled_at" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "validated_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "storage_path" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "byte_size" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "duration_ms" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "dispatch_state" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "dispatch_outcome" SET STORAGE EXTENDED;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "attached_message_id" SET STORAGE PLAIN;

ALTER TABLE "private"."agreement_voice_uploads_v1" ALTER COLUMN "failure_reason" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_need_open_commands" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_open_commands" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_open_commands" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_open_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "turn_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "context_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "lease_expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "attempt_times" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "provider_dispatched" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "cancelled_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "prepared_input" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "prepared_input_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "prepared_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_need_turn_commands" ALTER COLUMN "prepared_reservation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "lease_expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "evaluation_binding" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "evaluation" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "evaluation_result_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "published" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "input_digest" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "policy_content_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "lease_expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "outcome" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "rule_ids" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "safe_reason_codes" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "model_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ALTER COLUMN "settled_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_reviews" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_reviews" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_reviews" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_reviews" ALTER COLUMN "requester_profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_reviews" ALTER COLUMN "source_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_reviews" ALTER COLUMN "policy_binding" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_reviews" ALTER COLUMN "envelope" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_task_reviews" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_task_reviews" ALTER COLUMN "expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_accounts_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_accounts_v5" ALTER COLUMN "admitted_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_accounts_v5" ALTER COLUMN "retired_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_budget_v5" ALTER COLUMN "singleton" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_budget_v5" ALTER COLUMN "enabled" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_budget_v5" ALTER COLUMN "ceiling_microusd" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_budget_v5" ALTER COLUMN "reserved_microusd" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_budget_v5" ALTER COLUMN "price_valid_until" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_budget_v5" ALTER COLUMN "reservation_cap_enforced" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "operation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "max_cost_microusd" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "settled_microusd" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "settlement_basis" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "settled_at" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "measured_audio_bytes" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_reservations_v5" ALTER COLUMN "measured_transcript_chars" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_usage_v5" ALTER COLUMN "operation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_usage_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_usage_v5" ALTER COLUMN "model" SET STORAGE EXTENDED;

ALTER TABLE "private"."ai_test_usage_v5" ALTER COLUMN "prompt_tokens" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_usage_v5" ALTER COLUMN "output_tokens" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_usage_v5" ALTER COLUMN "total_tokens" SET STORAGE PLAIN;

ALTER TABLE "private"."ai_test_usage_v5" ALTER COLUMN "recorded_at" SET STORAGE PLAIN;

ALTER TABLE "private"."capacity4_transaction_probe" ALTER COLUMN "phase" SET STORAGE EXTENDED;

ALTER TABLE "private"."capacity4_transaction_probe" ALTER COLUMN "transaction_id" SET STORAGE PLAIN;

ALTER TABLE "private"."capacity4_transaction_probe" ALTER COLUMN "observed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."classification_turn_hints" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."classification_turn_hints" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."classification_turn_hints" ALTER COLUMN "draft_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."classification_turn_hints" ALTER COLUMN "service" SET STORAGE EXTENDED;

ALTER TABLE "private"."classification_turn_hints" ALTER COLUMN "mode" SET STORAGE EXTENDED;

ALTER TABLE "private"."classification_turn_hints" ALTER COLUMN "ambiguity_prompt" SET STORAGE EXTENDED;

ALTER TABLE "private"."classification_turn_hints" ALTER COLUMN "reason" SET STORAGE EXTENDED;

ALTER TABLE "private"."classification_turn_hints" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."classification_turn_hints" ALTER COLUMN "consumed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "generation" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "bucket" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "object_path" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "dispatched_at" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "verified_at" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_actions_v5" ALTER COLUMN "evidence" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_dataset_catalog_v5" ALTER COLUMN "data_class" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_dataset_catalog_v5" ALTER COLUMN "relations" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_erasure_source_v5" ALTER COLUMN "singleton" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_erasure_source_v5" ALTER COLUMN "sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "generation" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "policy_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "policy_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "binding" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "requested_at" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "last_checked_at" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "closed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_executions_v5" ALTER COLUMN "receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_redaction_certificate_v5" ALTER COLUMN "backend_pid" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_certificate_v5" ALTER COLUMN "transaction_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_certificate_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_certificate_v5" ALTER COLUMN "generation" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_certificate_v5" ALTER COLUMN "action_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_certificate_v5" ALTER COLUMN "relation_oid" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_certificate_v5" ALTER COLUMN "operation" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_redaction_certificate_v5" ALTER COLUMN "old_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_redaction_certificate_v5" ALTER COLUMN "patch" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_redaction_steps_v5" ALTER COLUMN "action_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_steps_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_steps_v5" ALTER COLUMN "generation" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_steps_v5" ALTER COLUMN "ordinal" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_steps_v5" ALTER COLUMN "relation_name" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_redaction_steps_v5" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_redaction_steps_v5" ALTER COLUMN "affected_rows" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_redaction_steps_v5" ALTER COLUMN "verified_at" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_scope_sources_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_scope_sources_v5" ALTER COLUMN "generation" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_scope_sources_v5" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_scope_sources_v5" ALTER COLUMN "source_kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_scope_sources_v5" ALTER COLUMN "source_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_scope_sources_v5" ALTER COLUMN "scope_author" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_source_v5" ALTER COLUMN "singleton" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_source_v5" ALTER COLUMN "sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_start_commands_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_start_commands_v5" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."closure_start_commands_v5" ALTER COLUMN "input_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."closure_start_commands_v5" ALTER COLUMN "receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "requester_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "beneficiary_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "policy_key" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "policy_version" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "policy_snapshot" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "activation_reason" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "selection_id" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "response_id" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "response_version" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "response_content_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "worker_profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "units" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "platform_cost_rsd" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_activations" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_policy_versions" ALTER COLUMN "policy_key" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_policy_versions" ALTER COLUMN "version" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_policy_versions" ALTER COLUMN "beneficiary_role" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_policy_versions" ALTER COLUMN "activation_reason" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_policy_versions" ALTER COLUMN "charge_mode" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_policy_versions" ALTER COLUMN "unit_basis" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_policy_versions" ALTER COLUMN "platform_cost_rsd" SET STORAGE PLAIN;

ALTER TABLE "private"."connection_policy_versions" ALTER COLUMN "policy_snapshot" SET STORAGE EXTENDED;

ALTER TABLE "private"."connection_policy_versions" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "receipt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "attempt_number" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "policy_id" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "policy_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "policy_binding" SET STORAGE EXTENDED;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "snapshot_text" SET STORAGE EXTENDED;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "byte_length" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "md5" SET STORAGE EXTENDED;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "object_path" SET STORAGE EXTENDED;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "lease_until" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "artifact_expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "snapshot_expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "verified_at" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "download_grant_id" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "download_grant_expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "cleanup_not_before" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "cleanup_attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "cleanup_lease_until" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "cleanup_next_at" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "cleanup_deleted" SET STORAGE PLAIN;

ALTER TABLE "private"."data_export_artifacts" ALTER COLUMN "deleted_at" SET STORAGE PLAIN;

ALTER TABLE "private"."dispatch_schedule" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."dispatch_schedule" ALTER COLUMN "next_run_at" SET STORAGE PLAIN;

ALTER TABLE "private"."dispatch_schedule" ALTER COLUMN "locked_until" SET STORAGE PLAIN;

ALTER TABLE "private"."dispatch_schedule" ALTER COLUMN "attempts" SET STORAGE PLAIN;

ALTER TABLE "private"."dispatch_schedule" ALTER COLUMN "last_status" SET STORAGE EXTENDED;

ALTER TABLE "private"."dispatch_schedule" ALTER COLUMN "last_reason" SET STORAGE EXTENDED;

ALTER TABLE "private"."dispatch_schedule" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."gemini_debug_log" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."gemini_debug_log" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."gemini_debug_log" ALTER COLUMN "status" SET STORAGE PLAIN;

ALTER TABLE "private"."gemini_debug_log" ALTER COLUMN "detail" SET STORAGE EXTENDED;

ALTER TABLE "private"."geo_privacy_20261121_preimage" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."geo_privacy_20261121_preimage" ALTER COLUMN "public_topology" SET STORAGE EXTENDED;

ALTER TABLE "private"."geo_privacy_20261121_preimage" ALTER COLUMN "resolved_location" SET STORAGE EXTENDED;

ALTER TABLE "private"."geo_privacy_20261121_preimage" ALTER COLUMN "captured_at" SET STORAGE PLAIN;

ALTER TABLE "private"."group_conversations_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_conversations_v5" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_conversations_v5" ALTER COLUMN "requester_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_conversations_v5" ALTER COLUMN "sequence" SET STORAGE PLAIN;

ALTER TABLE "private"."group_conversations_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."group_memberships_v5" ALTER COLUMN "group_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_memberships_v5" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_memberships_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_memberships_v5" ALTER COLUMN "profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_memberships_v5" ALTER COLUMN "joined_sequence" SET STORAGE PLAIN;

ALTER TABLE "private"."group_memberships_v5" ALTER COLUMN "ended_sequence" SET STORAGE PLAIN;

ALTER TABLE "private"."group_memberships_v5" ALTER COLUMN "joined_at" SET STORAGE PLAIN;

ALTER TABLE "private"."group_memberships_v5" ALTER COLUMN "ended_at" SET STORAGE PLAIN;

ALTER TABLE "private"."group_message_visibility_v5" ALTER COLUMN "message_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_message_visibility_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_message_visibility_v5" ALTER COLUMN "read_at" SET STORAGE PLAIN;

ALTER TABLE "private"."group_messages_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_messages_v5" ALTER COLUMN "group_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_messages_v5" ALTER COLUMN "sequence" SET STORAGE PLAIN;

ALTER TABLE "private"."group_messages_v5" ALTER COLUMN "sender_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_messages_v5" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."group_messages_v5" ALTER COLUMN "body" SET STORAGE EXTENDED;

ALTER TABLE "private"."group_messages_v5" ALTER COLUMN "body_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."group_messages_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."legal_document_versions" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."legal_document_versions" ALTER COLUMN "document_kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."legal_document_versions" ALTER COLUMN "version_label" SET STORAGE EXTENDED;

ALTER TABLE "private"."legal_document_versions" ALTER COLUMN "content_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."legal_document_versions" ALTER COLUMN "public_url" SET STORAGE EXTENDED;

ALTER TABLE "private"."legal_document_versions" ALTER COLUMN "published_at" SET STORAGE PLAIN;

ALTER TABLE "private"."legal_document_versions" ALTER COLUMN "effective_at" SET STORAGE PLAIN;

ALTER TABLE "private"."legal_document_versions" ALTER COLUMN "retired_at" SET STORAGE PLAIN;

ALTER TABLE "private"."legal_document_versions" ALTER COLUMN "is_active" SET STORAGE PLAIN;

ALTER TABLE "private"."legal_document_versions" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."location_market_configs" ALTER COLUMN "country_code" SET STORAGE EXTENDED;

ALTER TABLE "private"."location_market_configs" ALTER COLUMN "product_status" SET STORAGE EXTENDED;

ALTER TABLE "private"."location_market_configs" ALTER COLUMN "default_currency_code" SET STORAGE EXTENDED;

ALTER TABLE "private"."location_market_configs" ALTER COLUMN "default_language_tag" SET STORAGE EXTENDED;

ALTER TABLE "private"."location_market_configs" ALTER COLUMN "default_timezone" SET STORAGE EXTENDED;

ALTER TABLE "private"."marketplace_audit_log" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."marketplace_audit_log" ALTER COLUMN "actor_user_id" SET STORAGE PLAIN;

ALTER TABLE "private"."marketplace_audit_log" ALTER COLUMN "event_type" SET STORAGE EXTENDED;

ALTER TABLE "private"."marketplace_audit_log" ALTER COLUMN "entity_type" SET STORAGE EXTENDED;

ALTER TABLE "private"."marketplace_audit_log" ALTER COLUMN "entity_id" SET STORAGE PLAIN;

ALTER TABLE "private"."marketplace_audit_log" ALTER COLUMN "entity_version" SET STORAGE PLAIN;

ALTER TABLE "private"."marketplace_audit_log" ALTER COLUMN "detail" SET STORAGE EXTENDED;

ALTER TABLE "private"."marketplace_audit_log" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."marketplace_config" ALTER COLUMN "key" SET STORAGE EXTENDED;

ALTER TABLE "private"."marketplace_config" ALTER COLUMN "value" SET STORAGE EXTENDED;

ALTER TABLE "private"."marketplace_config" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."media_evidence_gaps_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."media_evidence_gaps_v5" ALTER COLUMN "source_kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."media_evidence_gaps_v5" ALTER COLUMN "source_id" SET STORAGE PLAIN;

ALTER TABLE "private"."media_evidence_gaps_v5" ALTER COLUMN "reason" SET STORAGE EXTENDED;

ALTER TABLE "private"."media_evidence_gaps_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."media_evidence_refs_v5" ALTER COLUMN "asset_id" SET STORAGE PLAIN;

ALTER TABLE "private"."media_evidence_refs_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."media_evidence_refs_v5" ALTER COLUMN "source_kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."media_evidence_refs_v5" ALTER COLUMN "source_id" SET STORAGE PLAIN;

ALTER TABLE "private"."media_evidence_refs_v5" ALTER COLUMN "source_version" SET STORAGE PLAIN;

ALTER TABLE "private"."media_evidence_refs_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."need_draft_save_commands" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_draft_save_commands" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_draft_save_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_draft_save_commands" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_draft_save_commands" ALTER COLUMN "requester_profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_draft_save_commands" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_draft_save_commands" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_draft_save_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."need_edit_commands" ALTER COLUMN "requester_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_edit_commands" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_edit_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_edit_commands" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_edit_commands" ALTER COLUMN "from_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."need_edit_commands" ALTER COLUMN "to_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."need_edit_commands" ALTER COLUMN "revision_event_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_edit_commands" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_edit_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."need_fact_registry" ALTER COLUMN "fact_key" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_fact_registry" ALTER COLUMN "schema_version" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_fact_registry" ALTER COLUMN "value_type" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_fact_registry" ALTER COLUMN "required_for_draft" SET STORAGE PLAIN;

ALTER TABLE "private"."need_fact_registry" ALTER COLUMN "privacy_class" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_fact_registry" ALTER COLUMN "material" SET STORAGE PLAIN;

ALTER TABLE "private"."need_fact_registry" ALTER COLUMN "target_owner" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "decision_sequence" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "fingerprint_schema_version" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "canonical_fingerprint" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "private_materiality_marker" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "public_geography_snapshot" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "public_media_refs" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "policy_bundle_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "policy_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "policy_version" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "jurisdiction" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "rule_ids" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "rule_provenance_snapshot" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "outcome" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "safe_reason_codes" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "decision_source" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "provider_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "model_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "reviewer_provenance" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "service_provenance" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "decision_identity" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publication_decisions" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "requester_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "expected_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "decision_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "decision_sequence" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "canonical_fingerprint" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "policy_bundle_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_publish_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."need_revision_events" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_revision_events" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_revision_events" ALTER COLUMN "from_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."need_revision_events" ALTER COLUMN "to_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."need_revision_events" ALTER COLUMN "from_status" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_revision_events" ALTER COLUMN "previous_material_snapshot" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_revision_events" ALTER COLUMN "new_material_snapshot" SET STORAGE EXTENDED;

ALTER TABLE "private"."need_revision_events" ALTER COLUMN "created_by_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."need_revision_events" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "scope" SET STORAGE EXTENDED;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "input_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "input_bytes" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "input_type" SET STORAGE EXTENDED;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "selected" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "dispatch_state" SET STORAGE EXTENDED;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "dispatch_outcome" SET STORAGE EXTENDED;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "avatar_source_marker" SET STORAGE EXTENDED;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "avatar_apply_receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "sanitized_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "storage_path" SET STORAGE EXTENDED;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "width" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "height" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "byte_size" SET STORAGE PLAIN;

ALTER TABLE "private"."owned_media_assets" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_answer_versions" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_answer_versions" ALTER COLUMN "question_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_answer_versions" ALTER COLUMN "answer_version" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_answer_versions" ALTER COLUMN "answer_text" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_answer_versions" ALTER COLUMN "answer_fingerprint" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_answer_versions" ALTER COLUMN "answered_by_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_answer_versions" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_commands" ALTER COLUMN "actor_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_commands" ALTER COLUMN "request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_commands" ALTER COLUMN "command_type" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_commands" ALTER COLUMN "semantic_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_commands" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ALTER COLUMN "question_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ALTER COLUMN "answer_fingerprint" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ALTER COLUMN "materiality" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ALTER COLUMN "decision_source" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ALTER COLUMN "service_provenance" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ALTER COLUMN "decision_identity" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "subject_kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "question_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "content_fingerprint" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "policy_bundle_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "policy_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "policy_version" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "jurisdiction" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "rule_ids" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "rule_provenance_snapshot" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "outcome" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "safe_reason_codes" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "decision_source" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "service_provenance" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "decision_identity" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_policy_decisions" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "asker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "question_text" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "question_fingerprint" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "answered_at" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "ignored_at" SET STORAGE PLAIN;

ALTER TABLE "private"."preselection_qa_questions" ALTER COLUMN "reported_at" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "map_id" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "provider_code" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "legal_entity_name" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "legal_role" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "purpose" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "data_categories" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "processing_regions" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "cross_border_transfer" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "transfer_mechanism" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "dpa_reference" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "privacy_notice_url" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "retention_deletion_terms" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "subprocessor_terms" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "legal_basis_reference" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_entries" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_map_sets" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_map_sets" ALTER COLUMN "map_version" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_sets" ALTER COLUMN "counsel_reference" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_map_sets" ALTER COLUMN "effective_at" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_map_sets" ALTER COLUMN "retired_at" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_map_sets" ALTER COLUMN "published_at" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_provider_inventory" ALTER COLUMN "code" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_provider_inventory" ALTER COLUMN "display_name" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_provider_inventory" ALTER COLUMN "technical_purpose" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_provider_inventory" ALTER COLUMN "physical_evidence" SET STORAGE EXTENDED;

ALTER TABLE "private"."processor_provider_inventory" ALTER COLUMN "required_current" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_provider_inventory" ALTER COLUMN "active" SET STORAGE PLAIN;

ALTER TABLE "private"."processor_provider_inventory" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."provider_capacity_declarations_v1" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."provider_capacity_declarations_v1" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "private"."provider_capacity_declarations_v1" ALTER COLUMN "capacity" SET STORAGE EXTENDED;

ALTER TABLE "private"."provider_capacity_declarations_v1" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."provider_capacity_declarations_v1" ALTER COLUMN "declared_at" SET STORAGE PLAIN;

ALTER TABLE "private"."provider_capacity_declarations_v1" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."provider_capacity_declarations_v1" ALTER COLUMN "previous_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."provider_capacity_declarations_v1" ALTER COLUMN "declaration_scope" SET STORAGE EXTENDED;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "policy_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "version" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "jurisdiction" SET STORAGE EXTENDED;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "is_reviewed" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "is_complete" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "is_active" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "review_provenance" SET STORAGE EXTENDED;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "reviewed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "effective_from" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "effective_until" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "activated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_bundles" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_rule_refs" ALTER COLUMN "bundle_id" SET STORAGE PLAIN;

ALTER TABLE "private"."publication_policy_rule_refs" ALTER COLUMN "rule_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."publication_policy_rule_refs" ALTER COLUMN "rule_provenance" SET STORAGE EXTENDED;

ALTER TABLE "private"."publication_policy_rule_refs" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."push_runtime_readiness" ALTER COLUMN "singleton" SET STORAGE PLAIN;

ALTER TABLE "private"."push_runtime_readiness" ALTER COLUMN "sender_version" SET STORAGE EXTENDED;

ALTER TABLE "private"."push_runtime_readiness" ALTER COLUMN "observation" SET STORAGE EXTENDED;

ALTER TABLE "private"."push_runtime_readiness" ALTER COLUMN "observed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."push_runtime_readiness" ALTER COLUMN "last_success_at" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "command_type" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "question_id" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "text_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "content_fingerprint" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "source_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "policy_bundle_id" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "policy_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "lease_expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "provider_dispatched" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "outcome" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "materiality" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "rule_ids" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "safe_reason_codes" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "policy_decision_id" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "materiality_decision_id" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "output_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."qa_ai_commands" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."remaining_search_close_commands" ALTER COLUMN "requester_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."remaining_search_close_commands" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."remaining_search_close_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."remaining_search_close_commands" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."remaining_search_close_commands" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."remaining_search_close_commands" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."remaining_search_close_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."requester_identity_commands" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."requester_identity_commands" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."requester_identity_commands" ALTER COLUMN "profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."requester_identity_commands" ALTER COLUMN "input_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."requester_identity_commands" ALTER COLUMN "receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."requester_identity_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "response_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "response_version" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "snapshot_schema" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "worker_profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "worker_team_capacity" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "covered_slots" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "need_required_slots" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "need_selected_slots_before_submit" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "need_remaining_slots_before_submit" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "pricing_mode" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "requester_price_rsd" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "worker_skills" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "worker_tools" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "worker_licenses" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "worker_vehicles" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "provider_capacity" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "provider_capacity_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "provider_capacity_category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_application_snapshots" ALTER COLUMN "execution_scope" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_decline_commands" ALTER COLUMN "requester_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_decline_commands" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_decline_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_decline_commands" ALTER COLUMN "response_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_decline_commands" ALTER COLUMN "response_version" SET STORAGE PLAIN;

ALTER TABLE "private"."response_decline_commands" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_decline_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."response_revision_resolution_commands" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_revision_resolution_commands" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_revision_resolution_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_revision_resolution_commands" ALTER COLUMN "response_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_revision_resolution_commands" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_revision_resolution_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."response_submit_commands" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_submit_commands" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_submit_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_submit_commands" ALTER COLUMN "response_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_submit_commands" ALTER COLUMN "response_version" SET STORAGE PLAIN;

ALTER TABLE "private"."response_submit_commands" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_submit_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."response_withdraw_commands" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_withdraw_commands" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_withdraw_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_withdraw_commands" ALTER COLUMN "response_id" SET STORAGE PLAIN;

ALTER TABLE "private"."response_withdraw_commands" ALTER COLUMN "response_version" SET STORAGE PLAIN;

ALTER TABLE "private"."response_withdraw_commands" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."response_withdraw_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_data_classes" ALTER COLUMN "code" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_data_classes" ALTER COLUMN "description" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_data_classes" ALTER COLUMN "required" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_data_classes" ALTER COLUMN "active" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_data_classes" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_holds" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_holds" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_holds" ALTER COLUMN "hold_key" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_holds" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_holds" ALTER COLUMN "active" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_holds" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_holds" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_holds" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "dataset" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "attempt_number" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "lease_until" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "policy_id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "policy_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "source_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "due_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "next_attempt_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "last_code" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_jobs" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_policy_rules" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_policy_rules" ALTER COLUMN "policy_id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_policy_rules" ALTER COLUMN "data_class" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_policy_rules" ALTER COLUMN "purpose" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_policy_rules" ALTER COLUMN "retention_period_text" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_policy_rules" ALTER COLUMN "deletion_trigger" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_policy_rules" ALTER COLUMN "exception_rule" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_policy_rules" ALTER COLUMN "legal_basis_reference" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_policy_rules" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_policy_sets" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_policy_sets" ALTER COLUMN "policy_version" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_policy_sets" ALTER COLUMN "counsel_reference" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_policy_sets" ALTER COLUMN "effective_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_policy_sets" ALTER COLUMN "retired_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_policy_sets" ALTER COLUMN "published_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_policy_sets" ALTER COLUMN "export_delivery" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_policy_sets" ALTER COLUMN "retention_execution" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_policy_sets" ALTER COLUMN "account_closure_execution" SET STORAGE EXTENDED;

ALTER TABLE "private"."retention_scan_cursors" ALTER COLUMN "scope_id" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_scan_cursors" ALTER COLUMN "abandoned_at" SET STORAGE PLAIN;

ALTER TABLE "private"."retention_scan_cursors" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."rs_district_boundary" ALTER COLUMN "code" SET STORAGE EXTENDED;

ALTER TABLE "private"."rs_district_boundary" ALTER COLUMN "name" SET STORAGE EXTENDED;

ALTER TABLE "private"."rs_district_boundary" ALTER COLUMN "geom" SET STORAGE MAIN;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "reporter_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "target_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "category" SET STORAGE EXTENDED;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "reason" SET STORAGE EXTENDED;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "narrative" SET STORAGE EXTENDED;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "input_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."safety_reports" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "requester_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "request_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "response_id" SET STORAGE PLAIN;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "response_version" SET STORAGE PLAIN;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "response_content_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "covered_slots" SET STORAGE PLAIN;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "selection_id" SET STORAGE PLAIN;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."selection_commands" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_appeals_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_appeals_v5" ALTER COLUMN "case_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_appeals_v5" ALTER COLUMN "decision_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_appeals_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_appeals_v5" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_appeals_v5" ALTER COLUMN "decision_result_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_appeals_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "case_number" SET STORAGE PLAIN;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "channel" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "topic" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "title" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "desired_outcome" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "context" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "safety_report_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "sequence" SET STORAGE PLAIN;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "ordinary" SET STORAGE PLAIN;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_cases_v5" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_commands_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_commands_v5" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_commands_v5" ALTER COLUMN "kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_commands_v5" ALTER COLUMN "input_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_commands_v5" ALTER COLUMN "expected_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."support_commands_v5" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_commands_v5" ALTER COLUMN "case_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_commands_v5" ALTER COLUMN "receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_commands_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "case_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "case_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "operator_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "grant_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "outcome" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "reason_code" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "explanation" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "effect" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "evidence_ids" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "prior_decision_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_decisions_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_events_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_events_v5" ALTER COLUMN "case_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_events_v5" ALTER COLUMN "sequence" SET STORAGE PLAIN;

ALTER TABLE "private"."support_events_v5" ALTER COLUMN "actor_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_events_v5" ALTER COLUMN "author_role" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_events_v5" ALTER COLUMN "kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_events_v5" ALTER COLUMN "body" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_events_v5" ALTER COLUMN "decision_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_events_v5" ALTER COLUMN "appeal_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_events_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_evidence_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_evidence_v5" ALTER COLUMN "case_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_evidence_v5" ALTER COLUMN "event_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_evidence_v5" ALTER COLUMN "submitted_by_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_evidence_v5" ALTER COLUMN "source_kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_evidence_v5" ALTER COLUMN "source_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_evidence_v5" ALTER COLUMN "source_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."support_evidence_v5" ALTER COLUMN "snapshot" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_evidence_v5" ALTER COLUMN "snapshot_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_evidence_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_grant_commands_v5" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_grant_commands_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_grant_commands_v5" ALTER COLUMN "input_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_grant_commands_v5" ALTER COLUMN "receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_grant_commands_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_audit_v5" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_audit_v5" ALTER COLUMN "actor_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_audit_v5" ALTER COLUMN "action" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_operator_audit_v5" ALTER COLUMN "case_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_audit_v5" ALTER COLUMN "grant_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_audit_v5" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_grants_v5" ALTER COLUMN "singleton" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_grants_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_grants_v5" ALTER COLUMN "purpose" SET STORAGE EXTENDED;

ALTER TABLE "private"."support_operator_grants_v5" ALTER COLUMN "active" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_grants_v5" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_grants_v5" ALTER COLUMN "granted_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_operator_grants_v5" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."support_read_markers_v5" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_read_markers_v5" ALTER COLUMN "case_id" SET STORAGE PLAIN;

ALTER TABLE "private"."support_read_markers_v5" ALTER COLUMN "sequence" SET STORAGE PLAIN;

ALTER TABLE "private"."support_read_markers_v5" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ALTER COLUMN "execution_scope" SET STORAGE EXTENDED;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ALTER COLUMN "source_review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ALTER COLUMN "source_request_key" SET STORAGE PLAIN;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ALTER COLUMN "confirmed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ALTER COLUMN "active" SET STORAGE PLAIN;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ALTER COLUMN "handoff" SET STORAGE EXTENDED;

ALTER TABLE "private"."taxonomy_match_scope_control_v1" ALTER COLUMN "singleton" SET STORAGE PLAIN;

ALTER TABLE "private"."taxonomy_match_scope_control_v1" ALTER COLUMN "enabled" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "request_key" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "owner_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "purpose" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "source_review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "source_review_digest" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "plan" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "plan_digest" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "catalog_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "catalog_fingerprint" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "approved_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "committed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_admissions_v1" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_aliases" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_aliases" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_aliases" ALTER COLUMN "locale" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_aliases" ALTER COLUMN "label" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_aliases" ALTER COLUMN "normalized_key" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_aliases" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_audit" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_audit" ALTER COLUMN "action" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_audit" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_audit" ALTER COLUMN "normalized_key" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_audit" ALTER COLUMN "catalog_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_audit" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_audit" ALTER COLUMN "at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_binding_control_v1" ALTER COLUMN "singleton" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_binding_control_v1" ALTER COLUMN "enabled" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "canonical_key" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "label" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "parent_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "source" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "catalog_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "superseded_by" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_categories" ALTER COLUMN "node_kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_category_modes" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_category_modes" ALTER COLUMN "execution_scope" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_category_modes" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_category_modes" ALTER COLUMN "mapped_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_control" ALTER COLUMN "singleton" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_control" ALTER COLUMN "auto_registration_enabled" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_control" ALTER COLUMN "max_auto_creates_per_hour" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_control" ALTER COLUMN "catalog_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_control" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "purpose" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "turn_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "source_fingerprint" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "catalog_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "proposals" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "payload_digest" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ALTER COLUMN "catalog_resolution" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "legacy_kind" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "authority" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "family_only" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ALTER COLUMN "mapped_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ALTER COLUMN "owner_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ALTER COLUMN "request_key" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ALTER COLUMN "source_review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ALTER COLUMN "catalog_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ALTER COLUMN "bound_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_skills" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_skills" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_skills" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ALTER COLUMN "catalog_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ALTER COLUMN "reviewed_by_requester" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ALTER COLUMN "source" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ALTER COLUMN "classification_state" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ALTER COLUMN "original_category" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_pending_control_v1" ALTER COLUMN "singleton" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_pending_control_v1" ALTER COLUMN "enabled" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ALTER COLUMN "owner_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ALTER COLUMN "request_key" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ALTER COLUMN "source_review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ALTER COLUMN "purpose" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ALTER COLUMN "classification_state" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ALTER COLUMN "resolution_state" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ALTER COLUMN "saved_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_related_acceptances" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_related_acceptances" ALTER COLUMN "source_category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_related_acceptances" ALTER COLUMN "target_category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_related_acceptances" ALTER COLUMN "explicitly_confirmed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_related_acceptances" ALTER COLUMN "relationship_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_relations" ALTER COLUMN "source_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_relations" ALTER COLUMN "target_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_relations" ALTER COLUMN "relation" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_relations" ALTER COLUMN "verification" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_relations" ALTER COLUMN "evidence_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_relations" ALTER COLUMN "version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_relations" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "owner_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "request_key" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "purpose" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "source_review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "review_digest" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "plans_digest" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "plans" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "catalog_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ALTER COLUMN "committed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_control_v1" ALTER COLUMN "singleton" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_control_v1" ALTER COLUMN "enabled" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "owner_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "request_key" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "source_review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "purpose" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "plans" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "attempts" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "lease_token" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "lease_until" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "retry_after" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "error_code" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "binding_state" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "binding_attempts" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "binding_retry_after" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "binding_error_code" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ALTER COLUMN "binding_result" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_risk_actions" ALTER COLUMN "normalized_action" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_risk_actions" ALTER COLUMN "policy_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_risk_actions" ALTER COLUMN "enabled" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_risk_rules" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_risk_rules" ALTER COLUMN "pattern" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_risk_rules" ALTER COLUMN "decision" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_risk_rules" ALTER COLUMN "policy_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_risk_rules" ALTER COLUMN "enabled" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ALTER COLUMN "normalized_prefix" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ALTER COLUMN "provenance_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_service_meanings" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_service_meanings" ALTER COLUMN "canonical_action" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_service_meanings" ALTER COLUMN "canonical_object" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_service_meanings" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_service_meanings" ALTER COLUMN "verified_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_service_scopes" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_service_scopes" ALTER COLUMN "normalized_scope" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_service_scopes" ALTER COLUMN "scope_role" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_service_scopes" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_service_verbs" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_service_verbs" ALTER COLUMN "normalized_action" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_service_verbs" ALTER COLUMN "source_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "parent_category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "child_category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "verification" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "evidence_ref" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_standard_coverage" ALTER COLUMN "reviewed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ALTER COLUMN "owner_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ALTER COLUMN "request_key" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ALTER COLUMN "source_review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ALTER COLUMN "profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ALTER COLUMN "catalog_version" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ALTER COLUMN "result" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ALTER COLUMN "bound_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ALTER COLUMN "confirmed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ALTER COLUMN "allow_related_offers" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ALTER COLUMN "excluded" SET STORAGE PLAIN;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ALTER COLUMN "origin" SET STORAGE EXTENDED;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_reviews" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_reviews" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_reviews" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_reviews" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_reviews" ALTER COLUMN "base_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_reviews" ALTER COLUMN "envelope" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_reviews" ALTER COLUMN "expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_reviews" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_saves" ALTER COLUMN "review_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_saves" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_saves" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_saves" ALTER COLUMN "receipt" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_saves" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "open_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "base_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "candidate" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "safety" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_sessions" ALTER COLUMN "provider_capacity_draft" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "turn_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "client_request_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "body_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "source_revision" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "attempt_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "lease_expires_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "completion_hash" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "provider_dispatched" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "cancelled_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "user_message_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "prepared_input" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "prepared_input_sha256" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "prepared_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_ai_turns" ALTER COLUMN "prepared_reservation_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "worker_profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "agreement_version" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "starts_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "ends_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "agreement_status" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_events" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_serialization" ALTER COLUMN "worker_profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_calendar_serialization" ALTER COLUMN "touched_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_execution_mode_choices" ALTER COLUMN "worker_profile_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_execution_mode_choices" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_execution_mode_choices" ALTER COLUMN "modes" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_execution_mode_choices" ALTER COLUMN "consent_source" SET STORAGE EXTENDED;

ALTER TABLE "private"."worker_execution_mode_choices" ALTER COLUMN "confirmed_at" SET STORAGE PLAIN;

ALTER TABLE "private"."worker_execution_mode_choices" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."access_grants" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."access_grants" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "public"."access_grants" ALTER COLUMN "channel" SET STORAGE EXTENDED;

ALTER TABLE "public"."access_grants" ALTER COLUMN "granted_by_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."access_grants" ALTER COLUMN "granted_to_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."access_grants" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."access_grants" ALTER COLUMN "granted_at" SET STORAGE PLAIN;

ALTER TABLE "public"."access_grants" ALTER COLUMN "revoked_at" SET STORAGE PLAIN;

ALTER TABLE "public"."access_grants" ALTER COLUMN "expires_at" SET STORAGE PLAIN;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "request_id" SET STORAGE EXTENDED;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "terms_document_id" SET STORAGE PLAIN;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "terms_version_label" SET STORAGE EXTENDED;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "terms_content_sha256" SET STORAGE EXTENDED;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "privacy_document_id" SET STORAGE PLAIN;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "privacy_version_label" SET STORAGE EXTENDED;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "privacy_content_sha256" SET STORAGE EXTENDED;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "acceptance_context" SET STORAGE EXTENDED;

ALTER TABLE "public"."account_legal_acceptance_events" ALTER COLUMN "accepted_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "base_version" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "proposed_terms" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "content_hash" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "reason" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "proposed_by_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "responded_by_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "responded_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_change_proposals" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "agreement_version" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "mode" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "worker_marked_done_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "requester_deadline_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "problem_opened_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "completed_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "problem_narrative" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_execution" ALTER COLUMN "problem_opened_by" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_invalidations_v1" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_invalidations_v1" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "agreement_version" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "sender_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "body" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "read_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "client_message_id" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "photo_asset_ids" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_messages" ALTER COLUMN "voice_asset_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_versions" ALTER COLUMN "agreement_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_versions" ALTER COLUMN "version" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_versions" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_versions" ALTER COLUMN "terms" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_versions" ALTER COLUMN "content_hash" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreement_versions" ALTER COLUMN "supersedes_version" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_versions" ALTER COLUMN "created_by_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreement_versions" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "selection_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "selected_response_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "requester_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "requester_profile_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "worker_profile_id" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "current_version" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."agreements" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."agreements" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "action_kind" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "payload" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "decided_at" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_action_proposals" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "purpose" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "bound_need_id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "completed_at" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "fact_schema_version" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "need_edit_base_fingerprint" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "retention_unbound_origin" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_conversations" ALTER COLUMN "retention_abandoned_at" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_messages" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_messages" ALTER COLUMN "sequence_no" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_messages" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_messages" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_messages" ALTER COLUMN "role" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_messages" ALTER COLUMN "body" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_messages" ALTER COLUMN "safety" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_messages" ALTER COLUMN "proposed_fact_ids" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_messages" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "conversation_id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "subject_need_id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "fact_key" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "fact_value" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "source" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "scope" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "confidence" SET STORAGE MAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "evidence_excerpt" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "confirmed_by_user_id" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "confirmed_at" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "superseded_at" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "superseded_by" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "fact_schema_version" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "value_type" SET STORAGE EXTENDED;

ALTER TABLE "public"."ai_structured_facts" ALTER COLUMN "display_value" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "email" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "full_name" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "city" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "phone" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "active_mode" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "onboarding_complete" SET STORAGE PLAIN;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."app_accounts" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "kind" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "display_name" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "city" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "headline" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "bio" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "avatar_path" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "account_type" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "profile_status" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "years_experience" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "portfolio" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "skills" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "radius_km" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "available_now" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "team_capacity" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "tools" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "licenses" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "vehicles" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "exclusions" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "minimum_fee_rsd" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "rating_requester" SET STORAGE MAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "rating_worker" SET STORAGE MAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "available_now_expires_at" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "operating_country_code" SET STORAGE EXTENDED;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "worker_dispatch_eligible_since" SET STORAGE PLAIN;

ALTER TABLE "public"."app_profiles" ALTER COLUMN "worker_dispatch_clock_source" SET STORAGE EXTENDED;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "request_kind" SET STORAGE EXTENDED;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "request_source" SET STORAGE EXTENDED;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "requested_at" SET STORAGE PLAIN;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "cancelled_at" SET STORAGE PLAIN;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "completed_at" SET STORAGE PLAIN;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "failure_code" SET STORAGE EXTENDED;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "active_export_attempt_id" SET STORAGE PLAIN;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "export_attempt_count" SET STORAGE PLAIN;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "export_next_attempt_at" SET STORAGE PLAIN;

ALTER TABLE "public"."data_export_requests" ALTER COLUMN "export_revoked_at" SET STORAGE PLAIN;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "round_no" SET STORAGE PLAIN;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "urgency" SET STORAGE EXTENDED;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "batch_size" SET STORAGE PLAIN;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "target_responses" SET STORAGE PLAIN;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "candidate_limit_used" SET STORAGE PLAIN;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "budget_source" SET STORAGE EXTENDED;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "stop_reason" SET STORAGE EXTENDED;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "deadline_at" SET STORAGE PLAIN;

ALTER TABLE "public"."dispatch_rounds" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."gemini_debug_log" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."gemini_debug_log" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."gemini_debug_log" ALTER COLUMN "status" SET STORAGE PLAIN;

ALTER TABLE "public"."gemini_debug_log" ALTER COLUMN "detail" SET STORAGE EXTENDED;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "response_id" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "version" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "price_rsd" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "covered_slots" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "proposed_start_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "proposed_end_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "scope_note" SET STORAGE EXTENDED;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "content_hash" SET STORAGE EXTENDED;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_response_versions" ALTER COLUMN "price_basis" SET STORAGE EXTENDED;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "worker_profile_id" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "response_kind" SET STORAGE EXTENDED;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "submitted_against_need_revision" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "current_version" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "covered_slots" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "price_rsd" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "proposed_start_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "proposed_end_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "scope_note" SET STORAGE EXTENDED;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "bounded_message" SET STORAGE EXTENDED;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "submitted_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "viewed_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "selected_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "withdrawn_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."marketplace_responses" ALTER COLUMN "price_basis" SET STORAGE EXTENDED;

ALTER TABLE "public"."need_geography" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "public"."need_geography" ALTER COLUMN "public_topology" SET STORAGE EXTENDED;

ALTER TABLE "public"."need_geography" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."need_requirement_details" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "public"."need_requirement_details" ALTER COLUMN "critical_conditions" SET STORAGE EXTENDED;

ALTER TABLE "public"."need_requirement_details" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."need_requirement_details" ALTER COLUMN "handoff" SET STORAGE EXTENDED;

ALTER TABLE "public"."need_selections" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."need_selections" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "public"."need_selections" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "public"."need_selections" ALTER COLUMN "selected_by_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."need_selections" ALTER COLUMN "client_request_id" SET STORAGE EXTENDED;

ALTER TABLE "public"."need_selections" ALTER COLUMN "covered_slots" SET STORAGE PLAIN;

ALTER TABLE "public"."need_selections" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."need_selections" ALTER COLUMN "response_id" SET STORAGE PLAIN;

ALTER TABLE "public"."need_selections" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."need_selections" ALTER COLUMN "worker_profile_id" SET STORAGE PLAIN;

ALTER TABLE "public"."need_selections" ALTER COLUMN "selection_mode" SET STORAGE EXTENDED;

ALTER TABLE "public"."need_selections" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."need_selections" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."need_sensitive" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "public"."need_sensitive" ALTER COLUMN "exact_address" SET STORAGE EXTENDED;

ALTER TABLE "public"."need_sensitive" ALTER COLUMN "access_notes" SET STORAGE EXTENDED;

ALTER TABLE "public"."need_sensitive" ALTER COLUMN "exact_lat" SET STORAGE MAIN;

ALTER TABLE "public"."need_sensitive" ALTER COLUMN "exact_lng" SET STORAGE MAIN;

ALTER TABLE "public"."need_sensitive" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."need_sensitive" ALTER COLUMN "resolved_location" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "requester_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "requester_profile_id" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "title" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "description" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "category" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "approximate_city" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "approximate_area" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "approximate_lat" SET STORAGE MAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "approximate_lng" SET STORAGE MAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "schedule_kind" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "starts_at" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "ends_at" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "required_slots" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "mode" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "requester_price_rsd" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "required_skills" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "required_tools" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "required_vehicles" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "verified_identity_required" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "urgent" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "public_photo_paths" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "published_at" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "urgent_activated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "urgent_expires_at" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "urgent_policy_version" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "minimum_experience_years" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "execution_location_mode" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "approx_geog" SET STORAGE MAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "required_licenses" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "remaining_search_closed_at" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "remaining_search_closed_by_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."needs" ALTER COLUMN "remaining_search_close_reason" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "task_country_code" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "task_timezone" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "price_basis" SET STORAGE EXTENDED;

ALTER TABLE "public"."needs" ALTER COLUMN "category_id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "event_id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "recipient_user_id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "recipient_role" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "channel" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "priority" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "state" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "suppression_reason" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "title" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "body" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "dedupe_key" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "queued_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "sent_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "delivered_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "read_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "expires_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_deliveries" ALTER COLUMN "push_started_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "user_id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "role_context" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "in_app_enabled" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "push_enabled" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "opportunities_enabled" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "responses_enabled" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "dogovor_enabled" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "execution_enabled" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "recovery_enabled" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "account_enabled" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "quiet_hours_enabled" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "quiet_start" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "quiet_end" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "quiet_timezone" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "urgent_overrides_quiet_hours" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_preferences" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "delivery_id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "device_id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "attempt_no" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "provider" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "provider_ticket_id" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "outcome" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "error_code" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "transport_state" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "device_revision" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "send_count" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "lease_id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "lease_until" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "next_attempt_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "ticket_received_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "receipt_checked_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "last_claimed_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "rejected_ticket_ids" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "single_target_admission" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "single_target_claimed_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_attempts" ALTER COLUMN "single_target_authorization_id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "user_id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "expo_push_token" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "platform" SET STORAGE EXTENDED;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "active" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "last_seen_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "revision" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "bound_session_id" SET STORAGE PLAIN;

ALTER TABLE "public"."notification_push_devices" ALTER COLUMN "bound_revision" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "worker_profile_id" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "need_id" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "need_revision" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "dispatch_round_id" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "match_score" SET STORAGE MAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "score_components" SET STORAGE EXTENDED;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "reason_codes" SET STORAGE EXTENDED;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "status" SET STORAGE EXTENDED;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "expires_at" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "seen_at" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "responded_at" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."opportunity_deliveries" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "profile_id" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "weekdays" SET STORAGE EXTENDED;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "start_time" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "end_time" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "starts_on" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "ends_on" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "label" SET STORAGE EXTENDED;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "active" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_rules" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "profile_id" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "starts_at" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "ends_at" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "label" SET STORAGE EXTENDED;

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "availability_state" SET STORAGE EXTENDED;

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."profile_availability_windows" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "id" SET STORAGE PLAIN;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "recipient_user_id" SET STORAGE PLAIN;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "recipient_role" SET STORAGE EXTENDED;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "event_type" SET STORAGE EXTENDED;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "entity_type" SET STORAGE EXTENDED;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "entity_id" SET STORAGE PLAIN;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "entity_version" SET STORAGE PLAIN;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "urgency" SET STORAGE EXTENDED;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "payload" SET STORAGE EXTENDED;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "dedupe_key" SET STORAGE EXTENDED;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."user_activity_events" ALTER COLUMN "read_at" SET STORAGE PLAIN;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "worker_profile_id" SET STORAGE PLAIN;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "worker_account_id" SET STORAGE PLAIN;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "timezone" SET STORAGE EXTENDED;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "approximate_lat" SET STORAGE MAIN;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "approximate_lng" SET STORAGE MAIN;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "approximate_geog" SET STORAGE MAIN;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "proactive_notifications" SET STORAGE PLAIN;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "same_day_urgent_notifications" SET STORAGE PLAIN;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "buffer_minutes" SET STORAGE PLAIN;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "created_at" SET STORAGE PLAIN;

ALTER TABLE "public"."worker_match_preferences" ALTER COLUMN "updated_at" SET STORAGE PLAIN;

ALTER TABLE "private"."account_block_commands" ADD CONSTRAINT "account_block_commands_pkey" PRIMARY KEY (actor_account_id, client_request_id);

ALTER TABLE "private"."account_blocks" ADD CONSTRAINT "account_blocks_pkey" PRIMARY KEY (blocker_account_id, blocked_account_id);

ALTER TABLE "private"."account_closure_commands" ADD CONSTRAINT "account_closure_commands_pkey" PRIMARY KEY (account_id, client_request_id);

ALTER TABLE "private"."account_closure_requests" ADD CONSTRAINT "account_closure_requests_pkey" PRIMARY KEY (account_id);

ALTER TABLE "private"."account_lineage_events_v5" ADD CONSTRAINT "account_lineage_events_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."account_lineage_v5" ADD CONSTRAINT "account_lineage_v5_pkey" PRIMARY KEY (account_id);

ALTER TABLE "private"."agreement_location_commands" ADD CONSTRAINT "agreement_location_commands_pkey" PRIMARY KEY (actor_account_id, client_request_id);

ALTER TABLE "private"."agreement_location_points" ADD CONSTRAINT "agreement_location_points_pkey" PRIMARY KEY (actor_account_id, client_request_id);

ALTER TABLE "private"."agreement_media_snapshots_v5" ADD CONSTRAINT "agreement_media_snapshots_v5_pkey" PRIMARY KEY (agreement_id, agreement_version);

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ADD CONSTRAINT "agreement_mutual_cancellations_v1_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."agreement_personal_periods" ADD CONSTRAINT "agreement_personal_periods_pkey" PRIMARY KEY (agreement_id, account_id);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."agreement_review_comments_v1" ADD CONSTRAINT "agreement_review_comments_v1_pkey" PRIMARY KEY (review_id);

ALTER TABLE "private"."agreement_reviews" ADD CONSTRAINT "agreement_reviews_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."ai_need_open_commands" ADD CONSTRAINT "ai_need_open_commands_pkey" PRIMARY KEY (account_id, client_request_id);

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "ai_need_turn_commands_pkey" PRIMARY KEY (account_id, client_request_id);

ALTER TABLE "private"."ai_task_review_commands" ADD CONSTRAINT "ai_task_review_commands_pkey" PRIMARY KEY (review_id);

ALTER TABLE "private"."ai_task_review_pre_evaluations" ADD CONSTRAINT "ai_task_review_pre_evaluations_pkey" PRIMARY KEY (account_id, input_digest);

ALTER TABLE "private"."ai_task_reviews" ADD CONSTRAINT "ai_task_reviews_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."ai_test_accounts_v5" ADD CONSTRAINT "ai_test_accounts_v5_pkey" PRIMARY KEY (account_id);

ALTER TABLE "private"."ai_test_budget_v5" ADD CONSTRAINT "ai_test_budget_v5_pkey" PRIMARY KEY (singleton);

ALTER TABLE "private"."ai_test_reservations_v5" ADD CONSTRAINT "ai_test_reservations_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."ai_test_usage_v5" ADD CONSTRAINT "ai_test_usage_v5_pkey" PRIMARY KEY (operation_id);

ALTER TABLE "private"."capacity4_transaction_probe" ADD CONSTRAINT "capacity4_transaction_probe_pkey" PRIMARY KEY (phase);

ALTER TABLE "private"."classification_turn_hints" ADD CONSTRAINT "classification_turn_hints_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."closure_actions_v5" ADD CONSTRAINT "closure_actions_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."closure_dataset_catalog_v5" ADD CONSTRAINT "closure_dataset_catalog_v5_pkey" PRIMARY KEY (data_class);

ALTER TABLE "private"."closure_erasure_source_v5" ADD CONSTRAINT "closure_erasure_source_v5_pkey" PRIMARY KEY (singleton);

ALTER TABLE "private"."closure_executions_v5" ADD CONSTRAINT "closure_executions_v5_pkey" PRIMARY KEY (account_id);

ALTER TABLE "private"."closure_redaction_certificate_v5" ADD CONSTRAINT "closure_redaction_certificate_v5_pkey" PRIMARY KEY (backend_pid, transaction_id);

ALTER TABLE "private"."closure_redaction_steps_v5" ADD CONSTRAINT "closure_redaction_steps_v5_pkey" PRIMARY KEY (action_id, ordinal);

ALTER TABLE "private"."closure_scope_sources_v5" ADD CONSTRAINT "closure_scope_sources_v5_pkey" PRIMARY KEY (generation, source_kind, agreement_id, source_id);

ALTER TABLE "private"."closure_source_v5" ADD CONSTRAINT "closure_source_v5_pkey" PRIMARY KEY (singleton);

ALTER TABLE "private"."closure_start_commands_v5" ADD CONSTRAINT "closure_start_commands_v5_pkey" PRIMARY KEY (account_id, client_request_id);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."connection_policy_versions" ADD CONSTRAINT "connection_policy_versions_pkey" PRIMARY KEY (policy_key, version);

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."dispatch_schedule" ADD CONSTRAINT "dispatch_schedule_pkey" PRIMARY KEY (need_id);

ALTER TABLE "private"."gemini_debug_log" ADD CONSTRAINT "gemini_debug_log_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."geo_privacy_20261121_preimage" ADD CONSTRAINT "geo_privacy_20261121_preimage_pkey" PRIMARY KEY (need_id);

ALTER TABLE "private"."group_conversations_v5" ADD CONSTRAINT "group_conversations_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."group_memberships_v5" ADD CONSTRAINT "group_memberships_v5_pkey" PRIMARY KEY (agreement_id);

ALTER TABLE "private"."group_message_visibility_v5" ADD CONSTRAINT "group_message_visibility_v5_pkey" PRIMARY KEY (message_id, account_id);

ALTER TABLE "private"."group_messages_v5" ADD CONSTRAINT "group_messages_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_versions_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."location_market_configs" ADD CONSTRAINT "location_market_configs_pkey" PRIMARY KEY (country_code);

ALTER TABLE "private"."marketplace_audit_log" ADD CONSTRAINT "marketplace_audit_log_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."marketplace_config" ADD CONSTRAINT "marketplace_config_pkey" PRIMARY KEY (key);

ALTER TABLE "private"."media_evidence_gaps_v5" ADD CONSTRAINT "media_evidence_gaps_v5_pkey" PRIMARY KEY (source_kind, source_id);

ALTER TABLE "private"."media_evidence_refs_v5" ADD CONSTRAINT "media_evidence_refs_v5_pkey" PRIMARY KEY (asset_id, source_kind, source_id, source_version);

ALTER TABLE "private"."need_draft_save_commands" ADD CONSTRAINT "need_draft_save_commands_pkey" PRIMARY KEY (account_id, client_request_id);

ALTER TABLE "private"."need_edit_commands" ADD CONSTRAINT "need_edit_commands_pkey" PRIMARY KEY (requester_account_id, client_request_id);

ALTER TABLE "private"."need_fact_registry" ADD CONSTRAINT "need_fact_registry_pkey" PRIMARY KEY (fact_key);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_pkey" PRIMARY KEY (requester_account_id, client_request_id);

ALTER TABLE "private"."need_revision_events" ADD CONSTRAINT "need_revision_events_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."preselection_qa_answer_versions" ADD CONSTRAINT "preselection_qa_answer_versions_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."preselection_qa_commands" ADD CONSTRAINT "preselection_qa_commands_pkey" PRIMARY KEY (actor_account_id, request_id);

ALTER TABLE "private"."preselection_qa_materiality_decisions" ADD CONSTRAINT "preselection_qa_materiality_decisions_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."preselection_qa_questions" ADD CONSTRAINT "preselection_qa_questions_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_map_entries_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."processor_map_sets" ADD CONSTRAINT "processor_map_sets_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."processor_provider_inventory" ADD CONSTRAINT "processor_provider_inventory_pkey" PRIMARY KEY (code);

ALTER TABLE "private"."provider_capacity_declarations_v1" ADD CONSTRAINT "provider_capacity_declarations_v1_pkey" PRIMARY KEY (account_id, revision);

ALTER TABLE "private"."publication_policy_bundles" ADD CONSTRAINT "publication_policy_bundles_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."publication_policy_rule_refs" ADD CONSTRAINT "publication_policy_rule_refs_pkey" PRIMARY KEY (bundle_id, rule_id);

ALTER TABLE "private"."push_runtime_readiness" ADD CONSTRAINT "push_runtime_readiness_pkey" PRIMARY KEY (singleton);

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."remaining_search_close_commands" ADD CONSTRAINT "remaining_search_close_commands_pkey" PRIMARY KEY (requester_account_id, client_request_id);

ALTER TABLE "private"."requester_identity_commands" ADD CONSTRAINT "requester_identity_commands_pkey" PRIMARY KEY (account_id, client_request_id);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapshots_pkey" PRIMARY KEY (response_id, response_version);

ALTER TABLE "private"."response_decline_commands" ADD CONSTRAINT "response_decline_commands_pkey" PRIMARY KEY (requester_account_id, client_request_id);

ALTER TABLE "private"."response_revision_resolution_commands" ADD CONSTRAINT "response_revision_resolution_commands_pkey" PRIMARY KEY (worker_account_id, client_request_id);

ALTER TABLE "private"."response_submit_commands" ADD CONSTRAINT "response_submit_commands_pkey" PRIMARY KEY (worker_account_id, client_request_id);

ALTER TABLE "private"."response_withdraw_commands" ADD CONSTRAINT "response_withdraw_commands_pkey" PRIMARY KEY (worker_account_id, client_request_id);

ALTER TABLE "private"."retention_data_classes" ADD CONSTRAINT "retention_data_classes_pkey" PRIMARY KEY (code);

ALTER TABLE "private"."retention_holds" ADD CONSTRAINT "retention_holds_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."retention_jobs" ADD CONSTRAINT "retention_jobs_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_policy_rules_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_sets_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."retention_scan_cursors" ADD CONSTRAINT "retention_scan_cursors_pkey" PRIMARY KEY (scope_id);

ALTER TABLE "private"."rs_district_boundary" ADD CONSTRAINT "rs_district_boundary_pkey" PRIMARY KEY (code);

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_pkey" PRIMARY KEY (requester_account_id, client_request_id);

ALTER TABLE "private"."support_appeals_v5" ADD CONSTRAINT "support_appeals_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."support_commands_v5" ADD CONSTRAINT "support_commands_v5_pkey" PRIMARY KEY (account_id, client_request_id);

ALTER TABLE "private"."support_decisions_v5" ADD CONSTRAINT "support_decisions_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."support_events_v5" ADD CONSTRAINT "support_events_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."support_evidence_v5" ADD CONSTRAINT "support_evidence_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."support_grant_commands_v5" ADD CONSTRAINT "support_grant_commands_v5_pkey" PRIMARY KEY (client_request_id);

ALTER TABLE "private"."support_operator_audit_v5" ADD CONSTRAINT "support_operator_audit_v5_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."support_operator_grants_v5" ADD CONSTRAINT "support_operator_grants_v5_pkey" PRIMARY KEY (singleton);

ALTER TABLE "private"."support_read_markers_v5" ADD CONSTRAINT "support_read_markers_v5_pkey" PRIMARY KEY (account_id, case_id);

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ADD CONSTRAINT "taxonomy_confirmed_worker_modes_v1_pkey" PRIMARY KEY (worker_account_id, category_id, execution_scope);

ALTER TABLE "private"."taxonomy_match_scope_control_v1" ADD CONSTRAINT "taxonomy_match_scope_control_v1_pkey" PRIMARY KEY (singleton);

ALTER TABLE "private"."work_taxonomy_admissions_v1" ADD CONSTRAINT "work_taxonomy_admissions_v1_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."work_taxonomy_aliases" ADD CONSTRAINT "work_taxonomy_aliases_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."work_taxonomy_audit" ADD CONSTRAINT "work_taxonomy_audit_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."work_taxonomy_binding_control_v1" ADD CONSTRAINT "work_taxonomy_binding_control_v1_pkey" PRIMARY KEY (singleton);

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."work_taxonomy_category_modes" ADD CONSTRAINT "work_taxonomy_category_modes_pkey" PRIMARY KEY (category_id, execution_scope);

ALTER TABLE "private"."work_taxonomy_control" ADD CONSTRAINT "work_taxonomy_control_pkey" PRIMARY KEY (singleton);

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ADD CONSTRAINT "work_taxonomy_gemini_turn_hints_v1_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ADD CONSTRAINT "work_taxonomy_legacy_kind_map_pkey" PRIMARY KEY (legacy_kind);

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ADD CONSTRAINT "work_taxonomy_need_bindings_v1_pkey" PRIMARY KEY (owner_account_id, request_key);

ALTER TABLE "private"."work_taxonomy_need_skills" ADD CONSTRAINT "work_taxonomy_need_skills_pkey" PRIMARY KEY (need_id, need_revision, category_id);

ALTER TABLE "private"."work_taxonomy_need_snapshots" ADD CONSTRAINT "work_taxonomy_need_snapshots_pkey" PRIMARY KEY (need_id, need_revision);

ALTER TABLE "private"."work_taxonomy_pending_control_v1" ADD CONSTRAINT "work_taxonomy_pending_control_v1_pkey" PRIMARY KEY (singleton);

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ADD CONSTRAINT "work_taxonomy_pending_reviews_v1_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."work_taxonomy_related_acceptances" ADD CONSTRAINT "work_taxonomy_related_acceptances_pkey" PRIMARY KEY (worker_account_id, source_category_id, target_category_id);

ALTER TABLE "private"."work_taxonomy_relations" ADD CONSTRAINT "work_taxonomy_relations_pkey" PRIMARY KEY (source_id, target_id, relation);

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ADD CONSTRAINT "work_taxonomy_review_batches_v1_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."work_taxonomy_review_outbox_control_v1" ADD CONSTRAINT "work_taxonomy_review_outbox_control_v1_pkey" PRIMARY KEY (singleton);

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ADD CONSTRAINT "work_taxonomy_review_outbox_v1_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."work_taxonomy_risk_actions" ADD CONSTRAINT "work_taxonomy_risk_actions_pkey" PRIMARY KEY (normalized_action);

ALTER TABLE "private"."work_taxonomy_risk_rules" ADD CONSTRAINT "work_taxonomy_risk_rules_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ADD CONSTRAINT "work_taxonomy_sentence_prefixes_pkey" PRIMARY KEY (normalized_prefix);

ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_pkey" PRIMARY KEY (category_id);

ALTER TABLE "private"."work_taxonomy_service_scopes" ADD CONSTRAINT "work_taxonomy_service_scopes_pkey" PRIMARY KEY (category_id, normalized_scope);

ALTER TABLE "private"."work_taxonomy_service_verbs" ADD CONSTRAINT "work_taxonomy_service_verbs_pkey" PRIMARY KEY (category_id, normalized_action);

ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_pkey" PRIMARY KEY (child_category_id);

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ADD CONSTRAINT "work_taxonomy_worker_bindings_v1_pkey" PRIMARY KEY (owner_account_id, request_key);

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ADD CONSTRAINT "work_taxonomy_worker_capabilities_pkey" PRIMARY KEY (worker_account_id, category_id);

ALTER TABLE "private"."worker_ai_reviews" ADD CONSTRAINT "worker_ai_reviews_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."worker_ai_saves" ADD CONSTRAINT "worker_ai_saves_pkey" PRIMARY KEY (review_id);

ALTER TABLE "private"."worker_ai_sessions" ADD CONSTRAINT "worker_ai_sessions_pkey" PRIMARY KEY (conversation_id);

ALTER TABLE "private"."worker_ai_turns" ADD CONSTRAINT "worker_ai_turns_pkey" PRIMARY KEY (turn_id);

ALTER TABLE "private"."worker_calendar_events" ADD CONSTRAINT "worker_calendar_events_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."worker_calendar_serialization" ADD CONSTRAINT "worker_calendar_serialization_pkey" PRIMARY KEY (worker_profile_id);

ALTER TABLE "private"."worker_execution_mode_choices" ADD CONSTRAINT "worker_execution_mode_choices_pkey" PRIMARY KEY (worker_profile_id);

ALTER TABLE "public"."access_grants" ADD CONSTRAINT "access_grants_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."account_legal_acceptance_events" ADD CONSTRAINT "account_legal_acceptance_events_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."agreement_change_proposals" ADD CONSTRAINT "agreement_change_proposals_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."agreement_execution" ADD CONSTRAINT "agreement_execution_pkey" PRIMARY KEY (agreement_id);

ALTER TABLE "public"."agreement_invalidations_v1" ADD CONSTRAINT "agreement_invalidations_v1_pkey" PRIMARY KEY (agreement_id);

ALTER TABLE "public"."agreement_messages" ADD CONSTRAINT "agreement_messages_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."agreement_versions" ADD CONSTRAINT "agreement_versions_pkey" PRIMARY KEY (agreement_id, version);

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."ai_action_proposals" ADD CONSTRAINT "ai_action_proposals_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."ai_conversations" ADD CONSTRAINT "ai_conversations_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."ai_messages" ADD CONSTRAINT "ai_messages_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."app_accounts" ADD CONSTRAINT "app_accounts_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_requests_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."dispatch_rounds" ADD CONSTRAINT "dispatch_rounds_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."gemini_debug_log" ADD CONSTRAINT "gemini_debug_log_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."marketplace_response_versions" ADD CONSTRAINT "marketplace_response_versions_pkey" PRIMARY KEY (response_id, version);

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."need_geography" ADD CONSTRAINT "need_geography_pkey" PRIMARY KEY (need_id);

ALTER TABLE "public"."need_requirement_details" ADD CONSTRAINT "need_requirement_details_pkey" PRIMARY KEY (need_id);

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."need_sensitive" ADD CONSTRAINT "need_sensitive_pkey" PRIMARY KEY (need_id);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."notification_deliveries" ADD CONSTRAINT "notification_deliveries_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."notification_preferences" ADD CONSTRAINT "notification_preferences_pkey" PRIMARY KEY (user_id, role_context);

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "notification_push_attempts_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."notification_push_devices" ADD CONSTRAINT "notification_push_devices_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."opportunity_deliveries" ADD CONSTRAINT "opportunity_deliveries_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."profile_availability_rules" ADD CONSTRAINT "profile_availability_rules_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."profile_availability_windows" ADD CONSTRAINT "profile_availability_windows_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."user_activity_events" ADD CONSTRAINT "user_activity_events_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."worker_match_preferences" ADD CONSTRAINT "worker_match_preferences_pkey" PRIMARY KEY (worker_profile_id);

ALTER TABLE "private"."account_closure_requests" ADD CONSTRAINT "account_closure_requests_id_key" UNIQUE (id);

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ADD CONSTRAINT "agreement_mutual_cancellations_v1_request" UNIQUE (proposer_account_id, client_request_id);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_account_id_client_request_id_key" UNIQUE (account_id, client_request_id);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_storage_path_key" UNIQUE (storage_path);

ALTER TABLE "private"."agreement_reviews" ADD CONSTRAINT "agreement_reviews_agreement_id_reviewer_account_id_key" UNIQUE (agreement_id, reviewer_account_id);

ALTER TABLE "private"."agreement_reviews" ADD CONSTRAINT "agreement_reviews_reviewer_account_id_client_request_id_key" UNIQUE (reviewer_account_id, client_request_id);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_account_id_client_request_id_key" UNIQUE (account_id, client_request_id);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_storage_path_key" UNIQUE (storage_path);

ALTER TABLE "private"."ai_need_open_commands" ADD CONSTRAINT "ai_need_open_commands_conversation_id_key" UNIQUE (conversation_id);

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "ai_need_turn_commands_turn_id_key" UNIQUE (turn_id);

ALTER TABLE "private"."ai_task_review_commands" ADD CONSTRAINT "ai_task_review_commands_account_id_client_request_id_key" UNIQUE (account_id, client_request_id);

ALTER TABLE "private"."ai_test_reservations_v5" ADD CONSTRAINT "ai_test_reservations_v5_operation_id_key" UNIQUE (operation_id);

ALTER TABLE "private"."closure_actions_v5" ADD CONSTRAINT "closure_actions_v5_generation_bucket_object_path_key" UNIQUE (generation, bucket, object_path);

ALTER TABLE "private"."closure_executions_v5" ADD CONSTRAINT "closure_executions_v5_generation_key" UNIQUE (generation);

ALTER TABLE "private"."closure_executions_v5" ADD CONSTRAINT "closure_executions_v5_request_id_key" UNIQUE (request_id);

ALTER TABLE "private"."closure_redaction_steps_v5" ADD CONSTRAINT "closure_redaction_steps_v5_action_id_relation_name_key" UNIQUE (action_id, relation_name);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_agreement_key" UNIQUE (agreement_id);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_request_key" UNIQUE (requester_account_id, client_request_id);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_selection_key" UNIQUE (selection_id);

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_object_path_key" UNIQUE (object_path);

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_receipt_id_attempt_number_key" UNIQUE (receipt_id, attempt_number);

ALTER TABLE "private"."group_conversations_v5" ADD CONSTRAINT "group_conversations_v5_need_id_key" UNIQUE (need_id);

ALTER TABLE "private"."group_messages_v5" ADD CONSTRAINT "group_messages_v5_group_id_sequence_key" UNIQUE (group_id, sequence);

ALTER TABLE "private"."group_messages_v5" ADD CONSTRAINT "group_messages_v5_sender_account_id_client_request_id_key" UNIQUE (sender_account_id, client_request_id);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_decision_identity_key" UNIQUE (decision_identity);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_decision_sequence_key" UNIQUE (decision_sequence);

ALTER TABLE "private"."need_revision_events" ADD CONSTRAINT "need_revision_events_need_id_to_revision_key" UNIQUE (need_id, to_revision);

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_account_id_client_request_id_key" UNIQUE (account_id, client_request_id);

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_storage_path_key" UNIQUE (storage_path);

ALTER TABLE "private"."preselection_qa_answer_versions" ADD CONSTRAINT "preselection_qa_answer_versions_question_id_answer_version_key" UNIQUE (question_id, answer_version);

ALTER TABLE "private"."preselection_qa_materiality_decisions" ADD CONSTRAINT "preselection_qa_materiality_decisions_decision_identity_key" UNIQUE (decision_identity);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_decision_identity_key" UNIQUE (decision_identity);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_provider_uq" UNIQUE (map_id, provider_code);

ALTER TABLE "private"."processor_map_sets" ADD CONSTRAINT "processor_map_sets_map_version_key" UNIQUE (map_version);

ALTER TABLE "private"."provider_capacity_declarations_v1" ADD CONSTRAINT "provider_capacity_declarations_account_id_client_request_id_key" UNIQUE (account_id, client_request_id);

ALTER TABLE "private"."publication_policy_bundles" ADD CONSTRAINT "publication_policy_bundles_policy_id_jurisdiction_version_key" UNIQUE (policy_id, jurisdiction, version);

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_account_id_client_request_id_key" UNIQUE (account_id, client_request_id);

ALTER TABLE "private"."retention_holds" ADD CONSTRAINT "retention_holds_account_id_hold_key_key" UNIQUE (account_id, hold_key);

ALTER TABLE "private"."retention_jobs" ADD CONSTRAINT "retention_jobs_conversation_id_key" UNIQUE (conversation_id);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_class_uq" UNIQUE (policy_id, data_class);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_sets_policy_version_key" UNIQUE (policy_version);

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_reporter_account_id_client_request_id_key" UNIQUE (reporter_account_id, client_request_id);

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_agreement_key" UNIQUE (agreement_id);

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_selection_key" UNIQUE (selection_id);

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_case_number_key" UNIQUE (case_number);

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_safety_report_id_key" UNIQUE (safety_report_id);

ALTER TABLE "private"."support_events_v5" ADD CONSTRAINT "support_events_v5_case_id_sequence_key" UNIQUE (case_id, sequence);

ALTER TABLE "private"."support_evidence_v5" ADD CONSTRAINT "support_evidence_v5_event_id_source_kind_source_id_key" UNIQUE (event_id, source_kind, source_id);

ALTER TABLE "private"."work_taxonomy_admissions_v1" ADD CONSTRAINT "work_taxonomy_admissions_v1_owner_account_id_request_key_key" UNIQUE (owner_account_id, request_key);

ALTER TABLE "private"."work_taxonomy_aliases" ADD CONSTRAINT "work_taxonomy_aliases_locale_normalized_key_key" UNIQUE (locale, normalized_key);

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_canonical_key_key" UNIQUE (canonical_key);

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ADD CONSTRAINT "work_taxonomy_gemini_turn_hints__purpose_account_id_turn_id_key" UNIQUE (purpose, account_id, turn_id);

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ADD CONSTRAINT "work_taxonomy_legacy_kind_map_category_id_key" UNIQUE (category_id);

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ADD CONSTRAINT "work_taxonomy_need_bindings_v1_need_id_need_revision_key" UNIQUE (need_id, need_revision);

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ADD CONSTRAINT "work_taxonomy_pending_reviews__owner_account_id_request_key_key" UNIQUE (owner_account_id, request_key);

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ADD CONSTRAINT "work_taxonomy_review_batches_v_owner_account_id_request_key_key" UNIQUE (owner_account_id, request_key);

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ADD CONSTRAINT "work_taxonomy_review_outbox_v1_owner_account_id_request_key_key" UNIQUE (owner_account_id, request_key);

ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meaning_canonical_action_canonical_ob_key" UNIQUE (canonical_action, canonical_object);

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ADD CONSTRAINT "work_taxonomy_worker_bindings_v1_source_review_id_key" UNIQUE (source_review_id);

ALTER TABLE "private"."worker_ai_saves" ADD CONSTRAINT "worker_ai_saves_account_id_client_request_id_key" UNIQUE (account_id, client_request_id);

ALTER TABLE "private"."worker_ai_sessions" ADD CONSTRAINT "worker_ai_sessions_account_id_open_request_id_key" UNIQUE (account_id, open_request_id);

ALTER TABLE "private"."worker_ai_turns" ADD CONSTRAINT "worker_ai_turns_account_id_client_request_id_key" UNIQUE (account_id, client_request_id);

ALTER TABLE "private"."worker_calendar_events" ADD CONSTRAINT "worker_calendar_events_agreement_id_key" UNIQUE (agreement_id);

ALTER TABLE "public"."access_grants" ADD CONSTRAINT "access_grants_agreement_id_channel_granted_by_account_id_gr_key" UNIQUE (agreement_id, channel, granted_by_account_id, granted_to_account_id);

ALTER TABLE "public"."account_legal_acceptance_events" ADD CONSTRAINT "account_legal_acceptance_request_uq" UNIQUE (account_id, request_id);

ALTER TABLE "public"."agreement_change_proposals" ADD CONSTRAINT "agreement_change_proposals_agreement_id_proposed_by_account_key" UNIQUE (agreement_id, proposed_by_account_id, client_request_id);

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_selected_response_id_key" UNIQUE (selected_response_id);

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_selection_id_key" UNIQUE (selection_id);

ALTER TABLE "public"."ai_messages" ADD CONSTRAINT "ai_messages_sequence_no_key" UNIQUE (sequence_no);

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_account_id_kind_key" UNIQUE (account_id, kind);

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_request_replay_uq" UNIQUE (account_id, client_request_id);

ALTER TABLE "public"."dispatch_rounds" ADD CONSTRAINT "dispatch_rounds_need_round_uq" UNIQUE (need_id, need_revision, round_no);

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_need_id_client_request_id_key" UNIQUE (need_id, client_request_id);

ALTER TABLE "public"."notification_deliveries" ADD CONSTRAINT "notification_deliveries_dedupe_key_key" UNIQUE (dedupe_key);

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "notification_push_attempts_delivery_id_attempt_no_key" UNIQUE (delivery_id, attempt_no);

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "push_single_target_authorization_v1" UNIQUE (single_target_authorization_id);

ALTER TABLE "public"."notification_push_devices" ADD CONSTRAINT "notification_push_devices_user_id_expo_push_token_key" UNIQUE (user_id, expo_push_token);

ALTER TABLE "public"."opportunity_deliveries" ADD CONSTRAINT "opportunity_deliveries_once_per_revision_uq" UNIQUE (worker_account_id, need_id, need_revision);

ALTER TABLE "public"."user_activity_events" ADD CONSTRAINT "user_activity_events_dedupe_key_key" UNIQUE (dedupe_key);

ALTER TABLE "private"."account_block_commands" ADD CONSTRAINT "account_block_commands_input_hash_check" CHECK (input_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."account_block_commands" ADD CONSTRAINT "account_block_commands_receipt_check" CHECK (jsonb_typeof(receipt) = 'object'::text);

ALTER TABLE "private"."account_blocks" ADD CONSTRAINT "account_blocks_check" CHECK (blocker_account_id <> blocked_account_id);

ALTER TABLE "private"."account_blocks" ADD CONSTRAINT "account_blocks_check1" CHECK (NOT active OR last_blocked_at IS NOT NULL);

ALTER TABLE "private"."account_blocks" ADD CONSTRAINT "account_blocks_revision_check" CHECK (revision >= 1);

ALTER TABLE "private"."account_closure_commands" ADD CONSTRAINT "account_closure_commands_input_hash_check" CHECK (input_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."account_closure_commands" ADD CONSTRAINT "account_closure_commands_receipt_check" CHECK (jsonb_typeof(receipt) = 'object'::text);

ALTER TABLE "private"."account_closure_requests" ADD CONSTRAINT "account_closure_requests_check" CHECK ((state = 'CLOSED'::text) = (closed_at IS NOT NULL));

ALTER TABLE "private"."account_closure_requests" ADD CONSTRAINT "account_closure_requests_check1" CHECK (state <> 'CLOSED'::text OR execution_receipt IS NOT NULL AND jsonb_typeof(execution_receipt) = 'object'::text);

ALTER TABLE "private"."account_closure_requests" ADD CONSTRAINT "account_closure_requests_preparation_check" CHECK (jsonb_typeof(preparation) = 'object'::text);

ALTER TABLE "private"."account_closure_requests" ADD CONSTRAINT "account_closure_requests_revision_check" CHECK (revision >= 1 AND revision <= 2147483647);

ALTER TABLE "private"."account_closure_requests" ADD CONSTRAINT "account_closure_requests_state_check" CHECK (state = ANY (ARRAY['REQUESTED'::text, 'BLOCKED'::text, 'NOT_READY'::text, 'READY'::text, 'EXECUTING'::text, 'FAILED'::text, 'CLOSED'::text]));

ALTER TABLE "private"."account_lineage_v5" ADD CONSTRAINT "account_lineage_v5_lineage_check" CHECK (lineage = ANY (ARRAY['OWNER_PERSONAL'::text, 'OWNER_BUSINESS'::text, 'DEV_ACCEPTANCE_QA'::text, 'SYNTHETIC_ACCEPTANCE_FIXTURE'::text, 'OPERATOR'::text, 'REAL_USER'::text]));

ALTER TABLE "private"."account_lineage_v5" ADD CONSTRAINT "account_lineage_v5_reason_check" CHECK (length(btrim(reason)) >= 3 AND length(btrim(reason)) <= 500);

ALTER TABLE "private"."account_lineage_v5" ADD CONSTRAINT "account_lineage_v5_revision_check" CHECK (revision >= 1);

ALTER TABLE "private"."account_lineage_v5" ADD CONSTRAINT "account_lineage_v5_source_ref_check" CHECK (length(btrim(source_ref)) >= 3 AND length(btrim(source_ref)) <= 200);

ALTER TABLE "private"."agreement_location_commands" ADD CONSTRAINT "agreement_location_commands_agreement_version_check" CHECK (agreement_version > 0);

ALTER TABLE "private"."agreement_location_commands" ADD CONSTRAINT "agreement_location_commands_check" CHECK ((state = 'COMMITTED'::text) = (semantic_hash IS NOT NULL));

ALTER TABLE "private"."agreement_location_commands" ADD CONSTRAINT "agreement_location_commands_input_hash_check" CHECK (input_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."agreement_location_commands" ADD CONSTRAINT "agreement_location_commands_kind_check" CHECK (kind = ANY (ARRAY['REQUEST'::text, 'SHARE'::text]));

ALTER TABLE "private"."agreement_location_commands" ADD CONSTRAINT "agreement_location_commands_state_check" CHECK (state = ANY (ARRAY['COMMITTED'::text, 'CANCELLED'::text]));

ALTER TABLE "private"."agreement_location_points" ADD CONSTRAINT "agreement_location_points_accuracy_meters_check" CHECK (accuracy_meters >= 0::double precision AND accuracy_meters < 'Infinity'::double precision);

ALTER TABLE "private"."agreement_location_points" ADD CONSTRAINT "agreement_location_points_captured_at_check" CHECK (isfinite(captured_at));

ALTER TABLE "private"."agreement_location_points" ADD CONSTRAINT "agreement_location_points_latitude_check" CHECK (latitude >= '-90'::integer::double precision AND latitude <= 90::double precision);

ALTER TABLE "private"."agreement_location_points" ADD CONSTRAINT "agreement_location_points_longitude_check" CHECK (longitude >= '-180'::integer::double precision AND longitude <= 180::double precision);

ALTER TABLE "private"."agreement_media_snapshots_v5" ADD CONSTRAINT "agreement_media_snapshots_v5_assets_check" CHECK (jsonb_typeof(assets) = 'array'::text);

ALTER TABLE "private"."agreement_media_snapshots_v5" ADD CONSTRAINT "agreement_media_snapshots_v5_content_sha256_check" CHECK (content_sha256 ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."agreement_media_snapshots_v5" ADD CONSTRAINT "agreement_media_snapshots_v5_need_revision_check" CHECK (need_revision > 0);

ALTER TABLE "private"."agreement_media_snapshots_v5" ADD CONSTRAINT "agreement_media_snapshots_v5_state_check" CHECK (state = ANY (ARRAY['RESOLVED'::text, 'UNRESOLVED'::text]));

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ADD CONSTRAINT "agreement_mutual_cancellations_v1_agreement_version_check" CHECK (agreement_version >= 1);

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ADD CONSTRAINT "agreement_mutual_cancellations_v1_parties" CHECK (proposer_account_id <> responder_account_id);

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ADD CONSTRAINT "agreement_mutual_cancellations_v1_settled" CHECK ((status = 'PENDING'::text) = (responded_at IS NULL));

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ADD CONSTRAINT "agreement_mutual_cancellations_v1_status_check" CHECK (status = ANY (ARRAY['PENDING'::text, 'ACCEPTED'::text, 'DECLINED'::text, 'WITHDRAWN'::text, 'EXPIRED'::text, 'SUPERSEDED'::text]));

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ADD CONSTRAINT "agreement_mutual_cancellations_v1_window" CHECK (expires_at = (created_at + '48:00:00'::interval));

ALTER TABLE "private"."agreement_personal_periods" ADD CONSTRAINT "agreement_personal_periods_range" CHECK (ends_at > starts_at AND (ends_at - starts_at) <= '14 days'::interval);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_agreement_version_check" CHECK (agreement_version > 0);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_byte_size_check" CHECK (byte_size >= 1 AND byte_size <= 5242880);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_check" CHECK (input_sha256 IS NULL AND input_bytes IS NULL AND input_type IS NULL AND admitted_at IS NULL AND state = 'CANCELLED'::text OR input_sha256 IS NOT NULL AND input_bytes IS NOT NULL AND input_type IS NOT NULL AND admitted_at IS NOT NULL);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_check1" CHECK (storage_path IS NULL AND sanitized_sha256 IS NULL AND width IS NULL AND height IS NULL AND byte_size IS NULL OR storage_path IS NOT NULL AND storage_path = (((((account_id::text || '/agreement-v5/'::text) || id::text) || '/'::text) || sanitized_sha256) || '.jpg'::text) AND sanitized_sha256 IS NOT NULL AND width IS NOT NULL AND height IS NOT NULL AND byte_size IS NOT NULL);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_check2" CHECK ((dispatch_state = 'SETTLED'::text) = (dispatch_outcome IS NOT NULL));

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_check3" CHECK (dispatch_state = 'NOT_DISPATCHED'::text OR storage_path IS NOT NULL);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_check4" CHECK ((state <> ALL (ARRAY['STAGED'::text, 'READY'::text])) OR storage_path IS NOT NULL);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_check5" CHECK (state <> 'READY'::text OR dispatch_state = 'SETTLED'::text AND dispatch_outcome = 'STORED'::text);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_check6" CHECK ((state = 'CANCELLED'::text) = (cancelled_at IS NOT NULL));

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_check7" CHECK (attached_message_id IS NULL OR state = 'READY'::text);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_dispatch_outcome_check" CHECK (dispatch_outcome = ANY (ARRAY['STORED'::text, 'REJECTED'::text]));

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_dispatch_state_check" CHECK (dispatch_state = ANY (ARRAY['NOT_DISPATCHED'::text, 'DISPATCHING'::text, 'SETTLED'::text]));

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_height_check" CHECK (height >= 1 AND height <= 1600);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_input_bytes_check" CHECK (input_bytes >= 1 AND input_bytes <= 10485760);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_input_sha256_check" CHECK (input_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_input_type_check" CHECK (input_type = ANY (ARRAY['image/jpeg'::text, 'image/png'::text, 'image/webp'::text]));

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_sanitized_sha256_check" CHECK (sanitized_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_state_check" CHECK (state = ANY (ARRAY['PROCESSING'::text, 'STAGED'::text, 'READY'::text, 'FAILED'::text, 'CANCELLED'::text]));

ALTER TABLE "private"."agreement_photo_uploads_v5" ADD CONSTRAINT "agreement_photo_uploads_v5_width_check" CHECK (width >= 1 AND width <= 1600);

ALTER TABLE "private"."agreement_review_comments_v1" ADD CONSTRAINT "agreement_review_comments_v1_hidden_check" CHECK ((hidden_at IS NULL) = (hidden_reason_code IS NULL) AND (hidden_reason_code IS NULL OR hidden_reason_code ~ '^[A-Z][A-Z0-9_]{0,63}$'::text));

ALTER TABLE "private"."agreement_review_comments_v1" ADD CONSTRAINT "agreement_review_comments_v1_parties_check" CHECK (author_account_id <> target_account_id);

ALTER TABLE "private"."agreement_review_comments_v1" ADD CONSTRAINT "agreement_review_comments_v1_sha_check" CHECK (comment_sha256 ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."agreement_review_comments_v1" ADD CONSTRAINT "agreement_review_comments_v1_text_chars_check" CHECK (comment !~ (((((((((((((((((((((((((((((((((((((((((((((((('['::text || chr(1)) || '-'::text) || chr(9)) || chr(11)) || '-'::text) || chr(31)) || chr(127)) || '-'::text) || chr(159)) || chr(1564)) || chr(4447)) || '-'::text) || chr(4448)) || chr(6068)) || '-'::text) || chr(6069)) || chr(6155)) || '-'::text) || chr(6159)) || chr(8203)) || chr(8206)) || '-'::text) || chr(8207)) || chr(8232)) || '-'::text) || chr(8238)) || chr(8288)) || '-'::text) || chr(8303)) || chr(12644)) || chr(65279)) || chr(65440)) || chr(65520)) || '-'::text) || chr(65531)) || chr(78896)) || '-'::text) || chr(78911)) || chr(113824)) || '-'::text) || chr(113827)) || chr(119155)) || '-'::text) || chr(119162)) || chr(917504)) || '-'::text) || chr(921599)) || ']'::text));

ALTER TABLE "private"."agreement_review_comments_v1" ADD CONSTRAINT "agreement_review_comments_v1_text_length_check" CHECK (char_length(comment) >= 1 AND char_length(comment) <= 500 AND octet_length(comment) <= 2000);

ALTER TABLE "private"."agreement_review_comments_v1" ADD CONSTRAINT "agreement_review_comments_v1_text_trim_check" CHECK (comment = btrim(comment, ' 
'::text));

ALTER TABLE "private"."agreement_reviews" ADD CONSTRAINT "agreement_reviews_check" CHECK (reviewer_account_id <> target_account_id);

ALTER TABLE "private"."agreement_reviews" ADD CONSTRAINT "agreement_reviews_input_hash_check" CHECK (input_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."agreement_reviews" ADD CONSTRAINT "agreement_reviews_rating_check" CHECK (rating >= 1 AND rating <= 5);

ALTER TABLE "private"."agreement_reviews" ADD CONSTRAINT "agreement_reviews_tags_check" CHECK (private.review_tags_valid(tags));

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_agreement_version_check" CHECK (agreement_version > 0);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_byte_size_check" CHECK (byte_size >= 1 AND byte_size <= 4194304);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_check" CHECK (input_sha256 IS NULL AND input_bytes IS NULL AND input_type IS NULL AND admitted_at IS NULL AND state = 'CANCELLED'::text OR input_sha256 IS NOT NULL AND input_bytes IS NOT NULL AND input_type IS NOT NULL AND admitted_at IS NOT NULL);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_check1" CHECK (storage_path IS NULL AND validated_sha256 IS NULL AND byte_size IS NULL AND duration_ms IS NULL OR storage_path IS NOT NULL AND storage_path = (((((account_id::text || '/agreement-voice-v1/'::text) || id::text) || '/'::text) || validated_sha256) || '.m4a'::text) AND validated_sha256 IS NOT NULL AND byte_size IS NOT NULL AND duration_ms IS NOT NULL);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_check2" CHECK ((dispatch_state = 'SETTLED'::text) = (dispatch_outcome IS NOT NULL));

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_check3" CHECK (dispatch_state = 'NOT_DISPATCHED'::text OR storage_path IS NOT NULL);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_check4" CHECK ((state <> ALL (ARRAY['STAGED'::text, 'READY'::text])) OR storage_path IS NOT NULL);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_check5" CHECK (state <> 'READY'::text OR dispatch_state = 'SETTLED'::text AND dispatch_outcome = 'STORED'::text);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_check6" CHECK ((state = 'CANCELLED'::text) = (cancelled_at IS NOT NULL));

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_check7" CHECK (attached_message_id IS NULL OR state = 'READY'::text);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_dispatch_outcome_check" CHECK (dispatch_outcome = ANY (ARRAY['STORED'::text, 'REJECTED'::text]));

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_dispatch_state_check" CHECK (dispatch_state = ANY (ARRAY['NOT_DISPATCHED'::text, 'DISPATCHING'::text, 'SETTLED'::text]));

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_duration_ms_check" CHECK (duration_ms >= 300 AND duration_ms <= 300000);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_failure_reason_check" CHECK (failure_reason IS NULL OR state = 'FAILED'::text AND (failure_reason = ANY (ARRAY['VOICE_SIZE_INVALID'::text, 'VOICE_CONTAINER_INVALID'::text, 'VOICE_FORMAT_UNSUPPORTED'::text, 'VOICE_DURATION_INVALID'::text, 'VOICE_PARSER_EXCEPTION'::text])));

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_input_bytes_check" CHECK (input_bytes >= 1 AND input_bytes <= 4194304);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_input_sha256_check" CHECK (input_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_input_type_check" CHECK (input_type = 'audio/mp4'::text);

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_state_check" CHECK (state = ANY (ARRAY['PROCESSING'::text, 'STAGED'::text, 'READY'::text, 'FAILED'::text, 'CANCELLED'::text]));

ALTER TABLE "private"."agreement_voice_uploads_v1" ADD CONSTRAINT "agreement_voice_uploads_v1_validated_sha256_check" CHECK (validated_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "ai_need_turn_cancelled_check" CHECK (cancelled_at IS NULL OR state = 'FAILED'::text AND receipt IS NULL);

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "ai_need_turn_commands_attempt_times_check" CHECK (cardinality(attempt_times) <= 6);

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "ai_need_turn_commands_check" CHECK ((state = 'SUCCEEDED'::text) = (receipt IS NOT NULL));

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "ai_need_turn_commands_check1" CHECK (state <> 'PROCESSING'::text OR attempt_id IS NOT NULL AND lease_expires_at IS NOT NULL AND context_hash IS NOT NULL);

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "ai_need_turn_commands_context_hash_check" CHECK (context_hash IS NULL OR context_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "ai_need_turn_commands_receipt_check" CHECK (receipt IS NULL OR jsonb_typeof(receipt) = 'object'::text AND octet_length(receipt::text) <= 4096);

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "ai_need_turn_commands_request_hash_check" CHECK (request_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "ai_need_turn_commands_state_check" CHECK (state = ANY (ARRAY['PROCESSING'::text, 'SUCCEEDED'::text, 'FAILED'::text]));

ALTER TABLE "private"."ai_need_turn_commands" ADD CONSTRAINT "r06_prepared_input_shape" CHECK ((prepared_at IS NULL) = (prepared_reservation_id IS NULL) AND (prepared_input IS NULL AND prepared_input_sha256 IS NULL OR prepared_input IS NOT NULL AND jsonb_typeof(prepared_input) = 'object'::text AND octet_length(prepared_input::text) <= 524288 AND prepared_input_sha256 IS NOT NULL AND prepared_input_sha256 ~ '^[0-9a-f]{64}$'::text AND prepared_at IS NOT NULL AND prepared_reservation_id IS NOT NULL));

ALTER TABLE "private"."ai_task_review_commands" ADD CONSTRAINT "ai_task_review_commands_check" CHECK ((state = ANY (ARRAY['EVALUATED'::text, 'PUBLISHED'::text])) = (evaluation IS NOT NULL));

ALTER TABLE "private"."ai_task_review_commands" ADD CONSTRAINT "ai_task_review_commands_check1" CHECK ((state = 'PUBLISHED'::text) = (published IS NOT NULL));

ALTER TABLE "private"."ai_task_review_commands" ADD CONSTRAINT "ai_task_review_commands_check2" CHECK (state <> 'EVALUATING'::text OR attempt_id IS NOT NULL AND lease_expires_at IS NOT NULL AND evaluation_binding IS NOT NULL);

ALTER TABLE "private"."ai_task_review_commands" ADD CONSTRAINT "ai_task_review_commands_need_revision_check" CHECK (need_revision > 0);

ALTER TABLE "private"."ai_task_review_commands" ADD CONSTRAINT "ai_task_review_commands_state_check" CHECK (state = ANY (ARRAY['ACCEPTED'::text, 'EVALUATING'::text, 'EVALUATED'::text, 'PUBLISHED'::text]));

ALTER TABLE "private"."ai_task_review_pre_evaluations" ADD CONSTRAINT "ai_task_review_pre_evaluations_check" CHECK ((state = 'DECIDED'::text) = (outcome IS NOT NULL));

ALTER TABLE "private"."ai_task_review_pre_evaluations" ADD CONSTRAINT "ai_task_review_pre_evaluations_check1" CHECK (state <> 'DECIDED'::text OR cardinality(rule_ids) >= 1 AND cardinality(rule_ids) <= 64 AND cardinality(safe_reason_codes) <= 64 AND model_ref ~ '^[a-z0-9][a-z0-9._-]{0,63}$'::text AND settled_at IS NOT NULL);

ALTER TABLE "private"."ai_task_review_pre_evaluations" ADD CONSTRAINT "ai_task_review_pre_evaluations_input_digest_check" CHECK (input_digest ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."ai_task_review_pre_evaluations" ADD CONSTRAINT "ai_task_review_pre_evaluations_outcome_check" CHECK (outcome = ANY (ARRAY['ALLOW'::text, 'CLARIFY'::text, 'REVIEW'::text, 'BLOCK'::text]));

ALTER TABLE "private"."ai_task_review_pre_evaluations" ADD CONSTRAINT "ai_task_review_pre_evaluations_policy_content_sha256_check" CHECK (policy_content_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."ai_task_review_pre_evaluations" ADD CONSTRAINT "ai_task_review_pre_evaluations_state_check" CHECK (state = ANY (ARRAY['EVALUATING'::text, 'DECIDED'::text, 'UNAVAILABLE'::text]));

ALTER TABLE "private"."ai_task_reviews" ADD CONSTRAINT "ai_task_reviews_check" CHECK (expires_at > created_at);

ALTER TABLE "private"."ai_task_reviews" ADD CONSTRAINT "ai_task_reviews_envelope_check" CHECK (jsonb_typeof(envelope) = 'object'::text AND octet_length(envelope::text) <= 131072);

ALTER TABLE "private"."ai_task_reviews" ADD CONSTRAINT "ai_task_reviews_source_hash_check" CHECK (source_hash ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."ai_test_accounts_v5" ADD CONSTRAINT "ai_test_accounts_v5_check" CHECK (retired_at IS NULL OR retired_at >= admitted_at);

ALTER TABLE "private"."ai_test_budget_v5" ADD CONSTRAINT "ai_test_budget_v5_ceiling_microusd_check" CHECK (ceiling_microusd = ANY (ARRAY[5000000::bigint, 100000000::bigint]));

ALTER TABLE "private"."ai_test_budget_v5" ADD CONSTRAINT "ai_test_budget_v5_price_valid_until_check" CHECK (price_valid_until <= '2027-01-01 00:00:00+00'::timestamp with time zone);

ALTER TABLE "private"."ai_test_budget_v5" ADD CONSTRAINT "ai_test_budget_v5_reserved_microusd_check" CHECK (reserved_microusd >= 0);

ALTER TABLE "private"."ai_test_budget_v5" ADD CONSTRAINT "ai_test_budget_v5_singleton_check" CHECK (singleton);

ALTER TABLE "private"."ai_test_reservations_v5" ADD CONSTRAINT "ai_test_reservations_v5_audio_measure_check" CHECK (measured_audio_bytes IS NULL AND measured_transcript_chars IS NULL AND settlement_basis IS DISTINCT FROM 'AUDIO_DURATION_AT_PUBLISHED_RATE'::text OR kind = 'STT'::text AND measured_audio_bytes IS NOT NULL AND measured_audio_bytes > 0 AND measured_transcript_chars IS NOT NULL AND measured_transcript_chars >= 0 AND settlement_basis IS NOT NULL AND (settlement_basis = ANY (ARRAY['AUDIO_DURATION_AT_PUBLISHED_RATE'::text, 'MEASURED'::text])));

ALTER TABLE "private"."ai_test_reservations_v5" ADD CONSTRAINT "ai_test_reservations_v5_check" CHECK (kind = 'LLM'::text AND max_cost_microusd = 250000 OR kind = 'STT'::text AND max_cost_microusd = 200000);

ALTER TABLE "private"."ai_test_reservations_v5" ADD CONSTRAINT "ai_test_reservations_v5_kind_check" CHECK (kind = ANY (ARRAY['LLM'::text, 'STT'::text]));

ALTER TABLE "private"."ai_test_reservations_v5" ADD CONSTRAINT "ai_test_reservations_v5_settlement_check" CHECK (settled_microusd IS NULL AND settlement_basis IS NULL AND settled_at IS NULL OR settled_microusd IS NOT NULL AND settled_microusd >= 0 AND settlement_basis IS NOT NULL AND (settlement_basis = ANY (ARRAY['MEASURED'::text, 'CONSERVATIVE_ESTIMATE_UNMEASURED'::text, 'FAILED_NO_USAGE'::text, 'AUDIO_DURATION_AT_PUBLISHED_RATE'::text])) AND settled_at IS NOT NULL);

ALTER TABLE "private"."ai_test_usage_v5" ADD CONSTRAINT "ai_test_usage_v5_model_check" CHECK (length(btrim(model)) >= 1 AND length(btrim(model)) <= 100);

ALTER TABLE "private"."ai_test_usage_v5" ADD CONSTRAINT "ai_test_usage_v5_output_tokens_check" CHECK (output_tokens >= 0 AND output_tokens <= 10000000);

ALTER TABLE "private"."ai_test_usage_v5" ADD CONSTRAINT "ai_test_usage_v5_prompt_tokens_check" CHECK (prompt_tokens >= 0 AND prompt_tokens <= 10000000);

ALTER TABLE "private"."ai_test_usage_v5" ADD CONSTRAINT "ai_test_usage_v5_total_tokens_check" CHECK (total_tokens >= 0 AND total_tokens <= 20000000);

ALTER TABLE "private"."capacity4_transaction_probe" ADD CONSTRAINT "capacity4_transaction_probe_phase_check" CHECK (phase = ANY (ARRAY['before'::text, 'after'::text]));

ALTER TABLE "private"."classification_turn_hints" ADD CONSTRAINT "classification_turn_hints_ambiguity_prompt_check" CHECK (char_length(ambiguity_prompt) >= 1 AND char_length(ambiguity_prompt) <= 600);

ALTER TABLE "private"."classification_turn_hints" ADD CONSTRAINT "classification_turn_hints_mode_check" CHECK (mode IS NULL OR (mode = ANY (ARRAY['ON_SITE'::text, 'REMOTE'::text])));

ALTER TABLE "private"."classification_turn_hints" ADD CONSTRAINT "classification_turn_hints_reason_check" CHECK (reason IS NULL OR char_length(reason) <= 300);

ALTER TABLE "private"."classification_turn_hints" ADD CONSTRAINT "classification_turn_hints_service_check" CHECK (service IS NULL OR char_length(service) >= 1 AND char_length(service) <= 200);

ALTER TABLE "private"."closure_actions_v5" ADD CONSTRAINT "closure_action_shape146" CHECK (kind = 'STORAGE_DELETE'::text AND (bucket = ANY (ARRAY['profile-media'::text, 'data-export-artifacts'::text, 'agreement-voice'::text])) AND object_path IS NOT NULL OR (kind = ANY (ARRAY['RELATIONAL_REDACT'::text, 'AUTH_IDENTITY_ERASE'::text])) AND bucket IS NULL AND object_path IS NULL);

ALTER TABLE "private"."closure_actions_v5" ADD CONSTRAINT "closure_actions_v5_check1" CHECK ((state = 'PENDING'::text) = (dispatched_at IS NULL));

ALTER TABLE "private"."closure_actions_v5" ADD CONSTRAINT "closure_actions_v5_check2" CHECK ((state = 'VERIFIED'::text) = (verified_at IS NOT NULL AND evidence IS NOT NULL));

ALTER TABLE "private"."closure_actions_v5" ADD CONSTRAINT "closure_actions_v5_state_check" CHECK (state = ANY (ARRAY['PENDING'::text, 'DISPATCHED'::text, 'VERIFIED'::text]));

ALTER TABLE "private"."closure_actions_v5" ADD CONSTRAINT "closure_evidence146" CHECK (evidence = ANY (ARRAY['STORAGE_OBJECT_ABSENT'::text, 'RELATIONAL_ORDINARY_CONTENT_ERASED'::text, 'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED'::text]));

ALTER TABLE "private"."closure_actions_v5" ADD CONSTRAINT "closure_kind146" CHECK (kind = ANY (ARRAY['STORAGE_DELETE'::text, 'RELATIONAL_REDACT'::text, 'AUTH_IDENTITY_ERASE'::text]));

ALTER TABLE "private"."closure_erasure_source_v5" ADD CONSTRAINT "closure_erasure_source_v5_sha256_check" CHECK (sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."closure_erasure_source_v5" ADD CONSTRAINT "closure_erasure_source_v5_singleton_check" CHECK (singleton);

ALTER TABLE "private"."closure_executions_v5" ADD CONSTRAINT "closure_executions_v5_check" CHECK ((state = 'CLOSED'::text) = (closed_at IS NOT NULL AND receipt IS NOT NULL));

ALTER TABLE "private"."closure_executions_v5" ADD CONSTRAINT "closure_executions_v5_policy_sha256_check" CHECK (policy_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."closure_executions_v5" ADD CONSTRAINT "closure_executions_v5_state_check" CHECK (state = ANY (ARRAY['EXECUTING'::text, 'CLOSED'::text]));

ALTER TABLE "private"."closure_executions_v5" ADD CONSTRAINT "closure_policy_identity146" CHECK (policy_id IS NOT NULL AND (binding ->> 'adapterVersion'::text) IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'::text OR policy_id IS NULL AND (binding ->> 'adapterVersion'::text) = 'OWNER_AF_D22_EVENT_ERASURE_V1'::text AND (binding ->> 'provenance'::text) = 'OWNER_AF_D22'::text AND (binding ->> 'trigger'::text) = 'CLOSURE_REQUESTED'::text);

ALTER TABLE "private"."closure_redaction_certificate_v5" ADD CONSTRAINT "closure_redaction_certificate_v5_old_sha256_check" CHECK (old_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."closure_redaction_certificate_v5" ADD CONSTRAINT "closure_redaction_certificate_v5_operation_check" CHECK (operation = ANY (ARRAY['UPDATE'::text, 'DELETE'::text]));

ALTER TABLE "private"."closure_redaction_certificate_v5" ADD CONSTRAINT "closure_redaction_certificate_v5_patch_check" CHECK (jsonb_typeof(patch) = 'object'::text);

ALTER TABLE "private"."closure_redaction_steps_v5" ADD CONSTRAINT "closure_redaction_steps_v5_affected_rows_check" CHECK (affected_rows >= 0);

ALTER TABLE "private"."closure_redaction_steps_v5" ADD CONSTRAINT "closure_redaction_steps_v5_check" CHECK ((state = 'VERIFIED'::text) = (verified_at IS NOT NULL));

ALTER TABLE "private"."closure_redaction_steps_v5" ADD CONSTRAINT "closure_redaction_steps_v5_ordinal_check" CHECK (ordinal > 0);

ALTER TABLE "private"."closure_redaction_steps_v5" ADD CONSTRAINT "closure_redaction_steps_v5_state_check" CHECK (state = ANY (ARRAY['PENDING'::text, 'VERIFIED'::text]));

ALTER TABLE "private"."closure_scope_sources_v5" ADD CONSTRAINT "closure_scope_sources_v5_source_kind_check" CHECK (source_kind = ANY (ARRAY['VERSION'::text, 'PROPOSAL'::text]));

ALTER TABLE "private"."closure_source_v5" ADD CONSTRAINT "closure_source_v5_singleton_check" CHECK (singleton);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_client_request_id" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_need_revision" CHECK (need_revision > 0);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_reason" CHECK (activation_reason = 'SELECTION'::text);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_request_hash" CHECK (request_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_requester_beneficiary" CHECK (beneficiary_account_id = requester_account_id);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_response_hash" CHECK (response_content_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_response_version" CHECK (response_version > 0);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_snapshot_object" CHECK (jsonb_typeof(policy_snapshot) = 'object'::text);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_state" CHECK (state = 'SATISFIED'::text);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_units" CHECK (units >= 1 AND units <= 50);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_zero_platform_cost" CHECK (platform_cost_rsd = 0);

ALTER TABLE "private"."connection_policy_versions" ADD CONSTRAINT "connection_policy_versions_headcount_only" CHECK (unit_basis = 'HEADCOUNT'::text);

ALTER TABLE "private"."connection_policy_versions" ADD CONSTRAINT "connection_policy_versions_policy_key_nonempty" CHECK (btrim(policy_key) <> ''::text);

ALTER TABLE "private"."connection_policy_versions" ADD CONSTRAINT "connection_policy_versions_promotional_free_only" CHECK (charge_mode = 'PROMOTIONAL_FREE'::text);

ALTER TABLE "private"."connection_policy_versions" ADD CONSTRAINT "connection_policy_versions_requester_only" CHECK (beneficiary_role = 'REQUESTER'::text);

ALTER TABLE "private"."connection_policy_versions" ADD CONSTRAINT "connection_policy_versions_selection_only" CHECK (activation_reason = 'SELECTION'::text);

ALTER TABLE "private"."connection_policy_versions" ADD CONSTRAINT "connection_policy_versions_snapshot_identity" CHECK ((policy_snapshot ->> 'schema'::text) = 'CONNECTION_POLICY_V1'::text AND (policy_snapshot ->> 'policyKey'::text) = policy_key AND NULLIF(policy_snapshot ->> 'version'::text, ''::text)::integer = version AND (policy_snapshot ->> 'beneficiaryRole'::text) = beneficiary_role AND (policy_snapshot ->> 'activationReason'::text) = activation_reason AND (policy_snapshot ->> 'chargeMode'::text) = charge_mode AND (policy_snapshot ->> 'unitBasis'::text) = unit_basis AND NULLIF(policy_snapshot ->> 'platformCostRsd'::text, ''::text)::integer = platform_cost_rsd);

ALTER TABLE "private"."connection_policy_versions" ADD CONSTRAINT "connection_policy_versions_snapshot_object" CHECK (jsonb_typeof(policy_snapshot) = 'object'::text);

ALTER TABLE "private"."connection_policy_versions" ADD CONSTRAINT "connection_policy_versions_version_positive" CHECK (version > 0);

ALTER TABLE "private"."connection_policy_versions" ADD CONSTRAINT "connection_policy_versions_zero_cost_only" CHECK (platform_cost_rsd = 0);

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_attempt_number_check" CHECK (attempt_number >= 1 AND attempt_number <= 5);

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_byte_length_check" CHECK (byte_length >= 1 AND byte_length <= 8388608);

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_md5_check" CHECK (md5 ~ '^[0-9a-f]{32}$'::text);

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_policy_binding_check" CHECK (jsonb_typeof(policy_binding) = 'object'::text);

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_policy_sha256_check" CHECK (policy_sha256 ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_sha256_check" CHECK (sha256 ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "export_artifact_grant_pair" CHECK ((download_grant_id IS NULL) = (download_grant_expires_at IS NULL));

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "export_artifact_path_bound" CHECK (object_path = (((((account_id::text || '/'::text) || receipt_id::text) || '/'::text) || id::text) || '.json'::text));

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "export_artifact_snapshot_identity" CHECK (snapshot_text IS NULL OR octet_length(snapshot_text) = byte_length AND md5(snapshot_text) = md5 AND encode(extensions.digest(convert_to(snapshot_text, 'UTF8'::name), 'sha256'::text), 'hex'::text) = sha256);

ALTER TABLE "private"."dispatch_schedule" ADD CONSTRAINT "dispatch_schedule_attempts_check" CHECK (attempts >= 0);

ALTER TABLE "private"."group_conversations_v5" ADD CONSTRAINT "group_conversations_v5_sequence_check" CHECK (sequence >= 0 AND sequence <= '9007199254740990'::bigint);

ALTER TABLE "private"."group_memberships_v5" ADD CONSTRAINT "group_memberships_v5_check" CHECK (ended_sequence >= (joined_sequence - 1));

ALTER TABLE "private"."group_memberships_v5" ADD CONSTRAINT "group_memberships_v5_check1" CHECK ((ended_sequence IS NULL) = (ended_at IS NULL));

ALTER TABLE "private"."group_memberships_v5" ADD CONSTRAINT "group_memberships_v5_joined_sequence_check" CHECK (joined_sequence > 0);

ALTER TABLE "private"."group_messages_v5" ADD CONSTRAINT "group_messages_v5_body_check" CHECK (char_length(body) >= 1 AND char_length(body) <= 2000 AND body = btrim(body));

ALTER TABLE "private"."group_messages_v5" ADD CONSTRAINT "group_messages_v5_body_sha256_check" CHECK (body_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."group_messages_v5" ADD CONSTRAINT "group_messages_v5_sequence_check" CHECK (sequence > 0);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_active_retired_chk" CHECK (NOT is_active OR retired_at IS NULL);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_kind_chk" CHECK (document_kind = ANY (ARRAY['TERMS'::text, 'PRIVACY'::text]));

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_public_url_chk" CHECK (public_url ~ '^https://[^[:space:]]+$'::text);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_sha256_chk" CHECK (content_sha256 ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_time_order_chk" CHECK (effective_at >= published_at);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_version_label_chk" CHECK (char_length(btrim(version_label)) >= 1 AND char_length(btrim(version_label)) <= 64);

ALTER TABLE "private"."location_market_configs" ADD CONSTRAINT "location_market_configs_country_code_check" CHECK (country_code ~ '^[A-Z]{2}$'::text);

ALTER TABLE "private"."location_market_configs" ADD CONSTRAINT "location_market_configs_default_currency_code_check" CHECK (default_currency_code ~ '^[A-Z]{3}$'::text);

ALTER TABLE "private"."location_market_configs" ADD CONSTRAINT "location_market_configs_default_language_tag_check" CHECK (length(default_language_tag) <= 35 AND default_language_tag ~ '^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$'::text);

ALTER TABLE "private"."location_market_configs" ADD CONSTRAINT "location_market_configs_product_status_check" CHECK (product_status = ANY (ARRAY['BUILDING'::text, 'LIVE'::text, 'WAITLIST'::text, 'COMING'::text]));

ALTER TABLE "private"."marketplace_audit_log" ADD CONSTRAINT "marketplace_audit_log_entity_type_check" CHECK ((entity_type = ANY (ARRAY['NEED'::text, 'RESPONSE'::text, 'AGREEMENT'::text, 'SYSTEM'::text])) OR (entity_type = ANY (ARRAY['ACCOUNT'::text, 'SAFETY_REPORT'::text])));

ALTER TABLE "private"."marketplace_audit_log" ADD CONSTRAINT "marketplace_audit_log_entity_version_check" CHECK (entity_version IS NULL OR entity_version >= 1);

ALTER TABLE "private"."marketplace_audit_log" ADD CONSTRAINT "marketplace_audit_log_event_type_check" CHECK (char_length(btrim(event_type)) >= 1 AND char_length(btrim(event_type)) <= 100);

ALTER TABLE "private"."media_evidence_gaps_v5" ADD CONSTRAINT "media_evidence_gaps_v5_reason_check" CHECK (reason = 'HISTORICAL_MEDIA_CONTEXT_UNPROVEN'::text);

ALTER TABLE "private"."media_evidence_gaps_v5" ADD CONSTRAINT "media_evidence_gaps_v5_source_kind_check" CHECK (source_kind = 'SAFETY_REPORT'::text);

ALTER TABLE "private"."media_evidence_refs_v5" ADD CONSTRAINT "media_evidence_refs_v5_source_kind_check" CHECK (source_kind = ANY (ARRAY['AGREEMENT_VERSION'::text, 'AGREEMENT_PROBLEM'::text, 'SAFETY_REPORT'::text, 'RETENTION_HOLD'::text, 'SUPPORT_CASE'::text]));

ALTER TABLE "private"."media_evidence_refs_v5" ADD CONSTRAINT "media_evidence_refs_v5_source_version_check" CHECK (source_version > 0);

ALTER TABLE "private"."need_draft_save_commands" ADD CONSTRAINT "need_draft_save_commands_client_request_id_check" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "private"."need_draft_save_commands" ADD CONSTRAINT "need_draft_save_commands_request_hash_check" CHECK (char_length(request_hash) = 64);

ALTER TABLE "private"."need_edit_commands" ADD CONSTRAINT "need_edit_commands_hash_hex" CHECK (request_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."need_edit_commands" ADD CONSTRAINT "need_edit_commands_request_id_length" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "private"."need_edit_commands" ADD CONSTRAINT "need_edit_commands_result_object" CHECK (jsonb_typeof(result) = 'object'::text);

ALTER TABLE "private"."need_edit_commands" ADD CONSTRAINT "need_edit_commands_revision_step" CHECK (to_revision = (from_revision + 1));

ALTER TABLE "private"."need_fact_registry" ADD CONSTRAINT "need_fact_registry_privacy_class_check" CHECK (privacy_class = ANY (ARRAY['PUBLIC'::text, 'PRIVATE'::text]));

ALTER TABLE "private"."need_fact_registry" ADD CONSTRAINT "need_fact_registry_schema_version_check" CHECK (schema_version = 'NEED_FACT_V2'::text);

ALTER TABLE "private"."need_fact_registry" ADD CONSTRAINT "need_fact_registry_target_owner_check" CHECK (char_length(btrim(target_owner)) >= 1);

ALTER TABLE "private"."need_fact_registry" ADD CONSTRAINT "need_fact_registry_value_type_check" CHECK (value_type = ANY (ARRAY['TEXT'::text, 'INTEGER'::text, 'BOOLEAN'::text, 'TEXT_ARRAY'::text, 'ENUM'::text, 'TIMESTAMPTZ'::text, 'OBJECT'::text]));

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_fingerprint_hex" CHECK (canonical_fingerprint ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_fingerprint_schema_v1" CHECK (fingerprint_schema_version = 'NEED_PUBLICATION_FINGERPRINT_V1'::text);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_geography_object" CHECK (jsonb_typeof(public_geography_snapshot) = 'object'::text);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_identity_hex" CHECK (decision_identity ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_jurisdiction_nonempty" CHECK (btrim(jurisdiction) <> ''::text);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_outcome" CHECK (outcome = ANY (ARRAY['ALLOW'::text, 'CLARIFY'::text, 'REVIEW'::text, 'BLOCK'::text]));

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_policy_id_nonempty" CHECK (btrim(policy_id) <> ''::text);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_policy_version_positive" CHECK (policy_version > 0);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_private_marker_hex" CHECK (private_materiality_marker ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_reviewer_object" CHECK (jsonb_typeof(reviewer_provenance) = 'object'::text);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_revision_positive" CHECK (need_revision > 0);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_rule_provenance_array" CHECK (jsonb_typeof(rule_provenance_snapshot) = 'array'::text);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_rules_required" CHECK (cardinality(rule_ids) > 0);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_service_object" CHECK (jsonb_typeof(service_provenance) = 'object'::text);

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_source_nonempty" CHECK (btrim(decision_source) <> ''::text);

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_fingerprint_hex" CHECK (canonical_fingerprint ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_request_hash_hex" CHECK (request_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_request_id_length" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_result_object" CHECK (jsonb_typeof(result) = 'object'::text);

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_revision_positive" CHECK (expected_revision > 0);

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_sequence_positive" CHECK (decision_sequence > 0);

ALTER TABLE "private"."need_revision_events" ADD CONSTRAINT "need_revision_events_new_object" CHECK (jsonb_typeof(new_material_snapshot) = 'object'::text);

ALTER TABLE "private"."need_revision_events" ADD CONSTRAINT "need_revision_events_previous_object" CHECK (jsonb_typeof(previous_material_snapshot) = 'object'::text);

ALTER TABLE "private"."need_revision_events" ADD CONSTRAINT "need_revision_events_revision_step" CHECK (to_revision = (from_revision + 1));

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_avatar_source_marker_check" CHECK (avatar_source_marker ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_byte_size_check" CHECK (byte_size >= 1 AND byte_size <= 5242880);

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_cancelled_tombstone_check" CHECK ((state = 'CANCELLED'::text) = (input_sha256 IS NULL AND input_bytes IS NULL AND input_type IS NULL) AND (state <> 'CANCELLED'::text OR scope = 'TASK'::text AND NOT selected AND dispatch_state = 'NOT_DISPATCHED'::text AND storage_path IS NULL));

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_check" CHECK ((dispatch_state = 'SETTLED'::text) = (dispatch_outcome IS NOT NULL));

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_check1" CHECK (scope = 'TASK'::text AND conversation_id IS NOT NULL AND profile_id IS NULL OR scope = 'AVATAR'::text AND conversation_id IS NULL AND profile_id IS NOT NULL);

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_check2" CHECK ((state = ANY (ARRAY['STAGED'::text, 'READY'::text])) = (sanitized_sha256 IS NOT NULL AND storage_path IS NOT NULL AND width IS NOT NULL AND height IS NOT NULL AND byte_size IS NOT NULL));

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_dispatch_outcome_check" CHECK (dispatch_outcome = ANY (ARRAY['STORED'::text, 'REJECTED'::text]));

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_dispatch_state_check" CHECK (dispatch_state = ANY (ARRAY['NOT_DISPATCHED'::text, 'DISPATCHING'::text, 'SETTLED'::text]));

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_height_check" CHECK (height >= 1 AND height <= 1600);

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_input_bytes_check" CHECK (input_bytes >= 1 AND input_bytes <= 10485760);

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_input_sha256_check" CHECK (input_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_input_type_check" CHECK (input_type = ANY (ARRAY['image/jpeg'::text, 'image/png'::text, 'image/webp'::text]));

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_sanitized_sha256_check" CHECK (sanitized_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_scope_check" CHECK (scope = ANY (ARRAY['TASK'::text, 'AVATAR'::text]));

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_state_check" CHECK (state = ANY (ARRAY['PROCESSING'::text, 'STAGED'::text, 'READY'::text, 'FAILED'::text, 'CANCELLED'::text]));

ALTER TABLE "private"."owned_media_assets" ADD CONSTRAINT "owned_media_assets_width_check" CHECK (width >= 1 AND width <= 1600);

ALTER TABLE "private"."preselection_qa_answer_versions" ADD CONSTRAINT "preselection_qa_answer_versions_answer_fingerprint_check" CHECK (answer_fingerprint ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."preselection_qa_answer_versions" ADD CONSTRAINT "preselection_qa_answer_versions_answer_text_check" CHECK (btrim(answer_text) <> ''::text);

ALTER TABLE "private"."preselection_qa_answer_versions" ADD CONSTRAINT "preselection_qa_answer_versions_answer_version_check" CHECK (answer_version > 0);

ALTER TABLE "private"."preselection_qa_commands" ADD CONSTRAINT "preselection_qa_commands_result_check" CHECK (jsonb_typeof(result) = 'object'::text);

ALTER TABLE "private"."preselection_qa_commands" ADD CONSTRAINT "preselection_qa_commands_semantic_hash_check" CHECK (semantic_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."preselection_qa_materiality_decisions" ADD CONSTRAINT "preselection_qa_materiality_decisions_answer_fingerprint_check" CHECK (answer_fingerprint ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."preselection_qa_materiality_decisions" ADD CONSTRAINT "preselection_qa_materiality_decisions_decision_identity_check" CHECK (decision_identity ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."preselection_qa_materiality_decisions" ADD CONSTRAINT "preselection_qa_materiality_decisions_decision_source_check" CHECK (btrim(decision_source) <> ''::text);

ALTER TABLE "private"."preselection_qa_materiality_decisions" ADD CONSTRAINT "preselection_qa_materiality_decisions_materiality_check" CHECK (materiality = ANY (ARRAY['NON_MATERIAL'::text, 'MATERIAL'::text]));

ALTER TABLE "private"."preselection_qa_materiality_decisions" ADD CONSTRAINT "preselection_qa_materiality_decisions_need_revision_check" CHECK (need_revision > 0);

ALTER TABLE "private"."preselection_qa_materiality_decisions" ADD CONSTRAINT "preselection_qa_materiality_decisions_service_provenance_check" CHECK (jsonb_typeof(service_provenance) = 'object'::text);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_content_fingerprint_check" CHECK (content_fingerprint ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_decision_identity_check" CHECK (decision_identity ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_decision_source_check" CHECK (btrim(decision_source) <> ''::text);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_jurisdiction_check" CHECK (btrim(jurisdiction) <> ''::text);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_need_revision_check" CHECK (need_revision > 0);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_outcome_check" CHECK (outcome = ANY (ARRAY['ALLOW'::text, 'CLARIFY'::text, 'REVIEW'::text, 'BLOCK'::text]));

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_policy_id_check" CHECK (btrim(policy_id) <> ''::text);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_policy_version_check" CHECK (policy_version > 0);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_rule_ids_check" CHECK (cardinality(rule_ids) > 0);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_rule_provenance_snapshot_check" CHECK (jsonb_typeof(rule_provenance_snapshot) = 'array'::text);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_service_provenance_check" CHECK (jsonb_typeof(service_provenance) = 'object'::text);

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_subject_kind_check" CHECK (subject_kind = ANY (ARRAY['QUESTION'::text, 'ANSWER'::text]));

ALTER TABLE "private"."preselection_qa_questions" ADD CONSTRAINT "preselection_qa_questions_need_revision_check" CHECK (need_revision > 0);

ALTER TABLE "private"."preselection_qa_questions" ADD CONSTRAINT "preselection_qa_questions_question_fingerprint_check" CHECK (question_fingerprint ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."preselection_qa_questions" ADD CONSTRAINT "preselection_qa_questions_question_text_check" CHECK (btrim(question_text) <> ''::text);

ALTER TABLE "private"."preselection_qa_questions" ADD CONSTRAINT "preselection_qa_questions_status_check" CHECK (status = ANY (ARRAY['PENDING_ANSWER'::text, 'ANSWERED_PUBLIC'::text, 'IGNORED'::text, 'REPORTED'::text]));

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_categories_chk" CHECK (jsonb_typeof(data_categories) = 'array'::text AND jsonb_array_length(data_categories) > 0);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_dpa_chk" CHECK (char_length(btrim(dpa_reference)) >= 2 AND char_length(btrim(dpa_reference)) <= 2000);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_legal_basis_chk" CHECK (char_length(btrim(legal_basis_reference)) >= 3 AND char_length(btrim(legal_basis_reference)) <= 2000);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_legal_entity_chk" CHECK (char_length(btrim(legal_entity_name)) >= 2 AND char_length(btrim(legal_entity_name)) <= 300);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_privacy_url_chk" CHECK (privacy_notice_url ~ '^https://[^[:space:]]+$'::text AND char_length(privacy_notice_url) <= 2000);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_purpose_chk" CHECK (char_length(btrim(purpose)) >= 10 AND char_length(btrim(purpose)) <= 2000);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_regions_chk" CHECK (char_length(btrim(processing_regions)) >= 2 AND char_length(btrim(processing_regions)) <= 1000);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_retention_chk" CHECK (char_length(btrim(retention_deletion_terms)) >= 3 AND char_length(btrim(retention_deletion_terms)) <= 2000);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_role_chk" CHECK (legal_role = ANY (ARRAY['PROCESSOR'::text, 'SUBPROCESSOR'::text, 'INDEPENDENT_CONTROLLER'::text]));

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_subprocessor_chk" CHECK (char_length(btrim(subprocessor_terms)) >= 3 AND char_length(btrim(subprocessor_terms)) <= 2000);

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_entry_transfer_chk" CHECK (char_length(btrim(transfer_mechanism)) >= 2 AND char_length(btrim(transfer_mechanism)) <= 2000);

ALTER TABLE "private"."processor_map_sets" ADD CONSTRAINT "processor_map_counsel_chk" CHECK (char_length(btrim(counsel_reference)) >= 3 AND char_length(btrim(counsel_reference)) <= 500);

ALTER TABLE "private"."processor_map_sets" ADD CONSTRAINT "processor_map_dates_chk" CHECK (retired_at IS NULL OR retired_at > effective_at);

ALTER TABLE "private"."processor_map_sets" ADD CONSTRAINT "processor_map_version_chk" CHECK (char_length(btrim(map_version)) >= 1 AND char_length(btrim(map_version)) <= 80);

ALTER TABLE "private"."processor_provider_inventory" ADD CONSTRAINT "processor_provider_code_chk" CHECK (code ~ '^[A-Z][A-Z0-9_]{2,79}$'::text);

ALTER TABLE "private"."processor_provider_inventory" ADD CONSTRAINT "processor_provider_evidence_chk" CHECK (char_length(btrim(physical_evidence)) >= 10 AND char_length(btrim(physical_evidence)) <= 1000);

ALTER TABLE "private"."processor_provider_inventory" ADD CONSTRAINT "processor_provider_name_chk" CHECK (char_length(btrim(display_name)) >= 2 AND char_length(btrim(display_name)) <= 120);

ALTER TABLE "private"."processor_provider_inventory" ADD CONSTRAINT "processor_provider_purpose_chk" CHECK (char_length(btrim(technical_purpose)) >= 10 AND char_length(btrim(technical_purpose)) <= 1000);

ALTER TABLE "private"."processor_provider_inventory" ADD CONSTRAINT "processor_provider_required_active_chk" CHECK (NOT required_current OR active);

ALTER TABLE "private"."provider_capacity_declarations_v1" ADD CONSTRAINT "provider_capacity_declarations_v1_capacity_check" CHECK (capacity = ANY (ARRAY['PRIVATE'::text, 'BUSINESS'::text]));

ALTER TABLE "private"."provider_capacity_declarations_v1" ADD CONSTRAINT "provider_capacity_declarations_v1_declaration_scope_check" CHECK (declaration_scope = ANY (ARRAY['PROFILE'::text, 'APPLICATION'::text]));

ALTER TABLE "private"."provider_capacity_declarations_v1" ADD CONSTRAINT "provider_capacity_declarations_v1_revision_check" CHECK (revision > 0);

ALTER TABLE "private"."provider_capacity_declarations_v1" ADD CONSTRAINT "provider_capacity_predecessor_v1" CHECK (previous_revision IS NULL OR previous_revision >= 0 AND previous_revision < revision);

ALTER TABLE "private"."publication_policy_bundles" ADD CONSTRAINT "publication_policy_bundles_active_gate" CHECK (NOT is_active OR is_reviewed AND is_complete AND reviewed_at IS NOT NULL AND activated_at IS NOT NULL);

ALTER TABLE "private"."publication_policy_bundles" ADD CONSTRAINT "publication_policy_bundles_effective_window" CHECK (effective_until IS NULL OR effective_from IS NULL OR effective_until > effective_from);

ALTER TABLE "private"."publication_policy_bundles" ADD CONSTRAINT "publication_policy_bundles_jurisdiction_nonempty" CHECK (btrim(jurisdiction) <> ''::text);

ALTER TABLE "private"."publication_policy_bundles" ADD CONSTRAINT "publication_policy_bundles_policy_id_nonempty" CHECK (btrim(policy_id) <> ''::text);

ALTER TABLE "private"."publication_policy_bundles" ADD CONSTRAINT "publication_policy_bundles_review_provenance_object" CHECK (jsonb_typeof(review_provenance) = 'object'::text);

ALTER TABLE "private"."publication_policy_bundles" ADD CONSTRAINT "publication_policy_bundles_review_stamp_coherent" CHECK (NOT is_reviewed AND reviewed_at IS NULL OR is_reviewed AND reviewed_at IS NOT NULL);

ALTER TABLE "private"."publication_policy_bundles" ADD CONSTRAINT "publication_policy_bundles_version_positive" CHECK (version > 0);

ALTER TABLE "private"."publication_policy_rule_refs" ADD CONSTRAINT "publication_policy_rule_refs_provenance_object" CHECK (jsonb_typeof(rule_provenance) = 'object'::text);

ALTER TABLE "private"."publication_policy_rule_refs" ADD CONSTRAINT "publication_policy_rule_refs_rule_id_nonempty" CHECK (btrim(rule_id) <> ''::text);

ALTER TABLE "private"."push_runtime_readiness" ADD CONSTRAINT "push_runtime_readiness_check" CHECK (last_success_at IS NULL OR last_success_at <= observed_at);

ALTER TABLE "private"."push_runtime_readiness" ADD CONSTRAINT "push_runtime_readiness_observation_check" CHECK (observation = ANY (ARRAY['PROBE_ENABLED'::text, 'PROBE_DISABLED'::text, 'TICK_OK'::text, 'TICK_DEGRADED'::text, 'TICK_FAILED'::text]));

ALTER TABLE "private"."push_runtime_readiness" ADD CONSTRAINT "push_runtime_readiness_sender_version_check" CHECK (sender_version = 'PRE_V3_PUSH_READINESS_V1'::text);

ALTER TABLE "private"."push_runtime_readiness" ADD CONSTRAINT "push_runtime_readiness_singleton_check" CHECK (singleton);

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_check" CHECK ((command_type = 'ASK'::text) = (question_id IS NULL));

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_check1" CHECK ((state = 'COMMITTED'::text) = (receipt IS NOT NULL));

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_check2" CHECK (state <> 'READY'::text OR outcome = 'ALLOW'::text AND (command_type = 'ASK'::text OR materiality = 'NON_MATERIAL'::text));

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_command_type_check" CHECK (command_type = ANY (ARRAY['ASK'::text, 'ANSWER'::text]));

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_materiality_check" CHECK (materiality = ANY (ARRAY['NON_MATERIAL'::text, 'MATERIAL'::text]));

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_need_revision_check" CHECK (need_revision > 0);

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_outcome_check" CHECK (outcome = ANY (ARRAY['ALLOW'::text, 'CLARIFY'::text, 'REVIEW'::text, 'BLOCK'::text]));

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_request_hash_check" CHECK (request_hash ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_state_check" CHECK (state = ANY (ARRAY['PROCESSING'::text, 'READY'::text, 'REJECTED'::text, 'STALE'::text, 'COMMITTED'::text, 'CANCELLED'::text]));

ALTER TABLE "private"."qa_ai_commands" ADD CONSTRAINT "qa_ai_commands_text_sha256_check" CHECK (text_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."remaining_search_close_commands" ADD CONSTRAINT "remaining_search_close_hash_hex" CHECK (request_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."remaining_search_close_commands" ADD CONSTRAINT "remaining_search_close_request_id_length" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "private"."remaining_search_close_commands" ADD CONSTRAINT "remaining_search_close_result_object" CHECK (jsonb_typeof(result) = 'object'::text);

ALTER TABLE "private"."remaining_search_close_commands" ADD CONSTRAINT "remaining_search_close_revision_positive" CHECK (need_revision >= 1);

ALTER TABLE "private"."requester_identity_commands" ADD CONSTRAINT "requester_identity_commands_input_hash_check" CHECK (input_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."requester_identity_commands" ADD CONSTRAINT "requester_identity_commands_receipt_check" CHECK (jsonb_typeof(receipt) = 'object'::text);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "provider_capacity_category_present_v1" CHECK (provider_capacity_category_id IS NULL OR provider_capacity_revision IS NOT NULL);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_capacity_pair_v1" CHECK (provider_capacity IS NULL AND provider_capacity_revision IS NULL OR provider_capacity IS NOT NULL AND (provider_capacity = ANY (ARRAY['PRIVATE'::text, 'BUSINESS'::text])) AND provider_capacity_revision IS NOT NULL AND provider_capacity_revision > 0);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapsho_need_remaining_slots_before__check" CHECK (need_remaining_slots_before_submit >= 1 AND need_remaining_slots_before_submit <= 50);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapsho_need_selected_slots_before_s_check" CHECK (need_selected_slots_before_submit >= 0 AND need_selected_slots_before_submit <= 50);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapshots_covered_slots_check" CHECK (covered_slots >= 1 AND covered_slots <= 50);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapshots_need_required_slots_check" CHECK (need_required_slots >= 1 AND need_required_slots <= 50);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapshots_pricing_mode_check" CHECK (pricing_mode = ANY (ARRAY['MY_PRICE'::text, 'OFFERS'::text]));

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapshots_requester_price_rsd_check" CHECK (requester_price_rsd IS NULL OR requester_price_rsd > 0);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapshots_response_version_check" CHECK (response_version >= 1);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapshots_snapshot_schema_check" CHECK (snapshot_schema = 'APPLICATION_V1_SELF_DECLARED'::text);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapshots_worker_team_capacity_check" CHECK (worker_team_capacity >= 1 AND worker_team_capacity <= 50);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_execution_scope_chk" CHECK (execution_scope IS NULL OR (execution_scope = ANY (ARRAY['ON_SITE'::text, 'REMOTE'::text])));

ALTER TABLE "private"."response_decline_commands" ADD CONSTRAINT "response_decline_commands_client_request_id_check" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "private"."response_revision_resolution_commands" ADD CONSTRAINT "response_revision_resolution_hash_hex" CHECK (request_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."response_revision_resolution_commands" ADD CONSTRAINT "response_revision_resolution_request_id_length" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "private"."response_revision_resolution_commands" ADD CONSTRAINT "response_revision_resolution_result_object" CHECK (jsonb_typeof(result) = 'object'::text);

ALTER TABLE "private"."response_submit_commands" ADD CONSTRAINT "response_submit_commands_client_request_id_check" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "private"."response_submit_commands" ADD CONSTRAINT "response_submit_commands_request_hash_check" CHECK (char_length(request_hash) = 64);

ALTER TABLE "private"."response_submit_commands" ADD CONSTRAINT "response_submit_commands_response_version_check" CHECK (response_version >= 1);

ALTER TABLE "private"."response_withdraw_commands" ADD CONSTRAINT "response_withdraw_commands_client_request_id_check" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "private"."response_withdraw_commands" ADD CONSTRAINT "response_withdraw_commands_request_hash_check" CHECK (char_length(request_hash) = 64);

ALTER TABLE "private"."response_withdraw_commands" ADD CONSTRAINT "response_withdraw_commands_response_version_check" CHECK (response_version >= 1);

ALTER TABLE "private"."retention_data_classes" ADD CONSTRAINT "retention_data_class_code_chk" CHECK (code ~ '^[A-Z][A-Z0-9_]{2,79}$'::text);

ALTER TABLE "private"."retention_data_classes" ADD CONSTRAINT "retention_data_class_description_chk" CHECK (char_length(btrim(description)) >= 5 AND char_length(btrim(description)) <= 500);

ALTER TABLE "private"."retention_data_classes" ADD CONSTRAINT "retention_data_class_required_active_chk" CHECK (NOT required OR active);

ALTER TABLE "private"."retention_holds" ADD CONSTRAINT "retention_holds_hold_key_check" CHECK (char_length(hold_key) >= 8 AND char_length(hold_key) <= 128);

ALTER TABLE "private"."retention_holds" ADD CONSTRAINT "retention_holds_revision_check" CHECK (revision > 0);

ALTER TABLE "private"."retention_jobs" ADD CONSTRAINT "retention_jobs_attempt_number_check" CHECK (attempt_number >= 1 AND attempt_number <= 5);

ALTER TABLE "private"."retention_jobs" ADD CONSTRAINT "retention_jobs_dataset_check" CHECK (dataset = 'AI_ABANDONED_UNBOUND'::text);

ALTER TABLE "private"."retention_jobs" ADD CONSTRAINT "retention_jobs_last_code_check" CHECK (last_code = ANY (ARRAY['HELD'::text, 'POLICY_CHANGED'::text, 'SOURCE_CHANGED'::text, 'LEASE_EXPIRED'::text, 'EXECUTION_FAILED'::text]));

ALTER TABLE "private"."retention_jobs" ADD CONSTRAINT "retention_jobs_policy_sha256_check" CHECK (policy_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."retention_jobs" ADD CONSTRAINT "retention_jobs_source_sha256_check" CHECK (source_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."retention_jobs" ADD CONSTRAINT "retention_jobs_status_check" CHECK (status = ANY (ARRAY['CLAIMED'::text, 'SUCCEEDED'::text, 'BLOCKED'::text, 'FAILED'::text]));

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_exception_chk" CHECK (char_length(btrim(exception_rule)) >= 3 AND char_length(btrim(exception_rule)) <= 2000);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_legal_basis_chk" CHECK (char_length(btrim(legal_basis_reference)) >= 5 AND char_length(btrim(legal_basis_reference)) <= 1000);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_period_chk" CHECK (char_length(btrim(retention_period_text)) >= 2 AND char_length(btrim(retention_period_text)) <= 500);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_purpose_chk" CHECK (char_length(btrim(purpose)) >= 10 AND char_length(btrim(purpose)) <= 1000);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_trigger_chk" CHECK (char_length(btrim(deletion_trigger)) >= 5 AND char_length(btrim(deletion_trigger)) <= 1000);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_counsel_chk" CHECK (char_length(btrim(counsel_reference)) >= 3 AND char_length(btrim(counsel_reference)) <= 500);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_dates_chk" CHECK (retired_at IS NULL OR retired_at > effective_at);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_sets_account_closure_execution_check" CHECK (account_closure_execution IS NULL OR jsonb_typeof(account_closure_execution) = 'object'::text AND octet_length(account_closure_execution::text) <= 65536);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_sets_export_delivery_check" CHECK (export_delivery IS NULL OR jsonb_typeof(export_delivery) = 'object'::text AND octet_length(export_delivery::text) <= 65536);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_sets_retention_execution_check" CHECK (retention_execution IS NULL OR jsonb_typeof(retention_execution) = 'object'::text AND octet_length(retention_execution::text) <= 16384);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_version_chk" CHECK (char_length(btrim(policy_version)) >= 1 AND char_length(btrim(policy_version)) <= 80);

ALTER TABLE "private"."retention_scan_cursors" ADD CONSTRAINT "retention_scan_cursors_check" CHECK ((abandoned_at IS NULL) = (conversation_id IS NULL));

ALTER TABLE "private"."rs_district_boundary" ADD CONSTRAINT "rs_district_boundary_code_check" CHECK (code ~ '^RS-(0[0-9]|1[0-9]|2[0-4])$'::text);

ALTER TABLE "private"."rs_district_boundary" ADD CONSTRAINT "rs_district_boundary_name_check" CHECK (length(name) >= 2 AND length(name) <= 80);

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_category_check" CHECK (category = ANY (ARRAY['HARASSMENT'::text, 'FRAUD'::text, 'UNSAFE_WORK'::text, 'DISCRIMINATION'::text, 'OTHER'::text]));

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_check" CHECK (reporter_account_id <> target_account_id);

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_input_hash_check" CHECK (input_hash ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_narrative_check" CHECK (length(narrative) <= 2000 AND octet_length(narrative) <= 8000);

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_reason_check" CHECK (length(btrim(reason)) >= 1 AND length(btrim(reason)) <= 200 AND octet_length(reason) <= 800);

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_status_check" CHECK (status = ANY (ARRAY['RECEIVED'::text, 'IN_REVIEW'::text, 'RESOLVED'::text]));

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_client_request_id_check" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_covered_slots_check" CHECK (covered_slots >= 1 AND covered_slots <= 50);

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_need_revision_check" CHECK (need_revision >= 1);

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_request_hash_check" CHECK (char_length(request_hash) = 64);

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_response_content_hash_check" CHECK (char_length(response_content_hash) = 64);

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_response_version_check" CHECK (response_version >= 1);

ALTER TABLE "private"."support_appeals_v5" ADD CONSTRAINT "support_appeals_v5_check" CHECK ((status = 'DECIDED'::text) = (decision_result_id IS NOT NULL));

ALTER TABLE "private"."support_appeals_v5" ADD CONSTRAINT "support_appeals_v5_status_check" CHECK (status = ANY (ARRAY['RECEIVED'::text, 'IN_REVIEW'::text, 'DECIDED'::text]));

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_channel_check" CHECK (channel = ANY (ARRAY['SERVICE'::text, 'TASK'::text, 'SAFETY'::text, 'LEGAL_PRIVACY'::text]));

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_check" CHECK ((channel = 'SAFETY'::text) = (safety_report_id IS NOT NULL));

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_context_check" CHECK (jsonb_typeof(context) = 'object'::text);

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_desired_outcome_check" CHECK (length(desired_outcome) <= 1000 AND octet_length(desired_outcome) <= 4000);

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_revision_check" CHECK (revision >= 1 AND revision <= 2147483646);

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_sequence_check" CHECK (sequence >= 1 AND sequence <= '9007199254740990'::bigint);

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_status_check" CHECK (status = ANY (ARRAY['RECEIVED'::text, 'IN_REVIEW'::text, 'WAITING_FOR_AUTHOR'::text, 'DECIDED'::text, 'CLOSED'::text]));

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_title_check" CHECK (length(btrim(title)) >= 1 AND length(btrim(title)) <= 200 AND octet_length(title) <= 800);

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_topic_check" CHECK (topic = ANY (ARRAY['TECHNICAL'::text, 'COLLABORATION'::text, 'NO_SHOW'::text, 'SERVICE_COMPLAINT'::text, 'CONTENT_NOTICE'::text, 'PRIVACY_RIGHTS'::text, 'PUBLICATION_REVIEW'::text, 'SAFETY_REPORT'::text, 'OTHER'::text]));

ALTER TABLE "private"."support_commands_v5" ADD CONSTRAINT "support_commands_v5_check" CHECK ((state = 'COMMITTED'::text) = (receipt IS NOT NULL AND input_sha256 IS NOT NULL AND kind IS NOT NULL AND case_id IS NOT NULL));

ALTER TABLE "private"."support_commands_v5" ADD CONSTRAINT "support_commands_v5_input_sha256_check" CHECK (input_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."support_commands_v5" ADD CONSTRAINT "support_commands_v5_state_check" CHECK (state = ANY (ARRAY['COMMITTED'::text, 'CANCELLED'::text]));

ALTER TABLE "private"."support_decisions_v5" ADD CONSTRAINT "support_decisions_v5_effect_check" CHECK (effect = 'NONE'::text);

ALTER TABLE "private"."support_decisions_v5" ADD CONSTRAINT "support_decisions_v5_explanation_check" CHECK (length(btrim(explanation)) >= 1 AND length(btrim(explanation)) <= 4000 AND octet_length(explanation) <= 16000);

ALTER TABLE "private"."support_decisions_v5" ADD CONSTRAINT "support_decisions_v5_outcome_check" CHECK (outcome = ANY (ARRAY['ACCEPTED'::text, 'REJECTED'::text]));

ALTER TABLE "private"."support_decisions_v5" ADD CONSTRAINT "support_decisions_v5_reason_code_check" CHECK (reason_code ~ '^[A-Z][A-Z0-9_]{0,63}$'::text);

ALTER TABLE "private"."support_events_v5" ADD CONSTRAINT "support_events_v5_author_role_check" CHECK (author_role = ANY (ARRAY['AUTHOR'::text, 'OPERATOR'::text]));

ALTER TABLE "private"."support_events_v5" ADD CONSTRAINT "support_events_v5_body_check" CHECK (length(btrim(body)) >= 1 AND length(btrim(body)) <= 4000 AND octet_length(body) <= 16000);

ALTER TABLE "private"."support_events_v5" ADD CONSTRAINT "support_events_v5_kind_check" CHECK (kind = ANY (ARRAY['CREATE'::text, 'SAFETY_REPORT'::text, 'AUTHOR_REPLY'::text, 'CLAIM'::text, 'OPERATOR_REPLY'::text, 'REQUEST_INFO'::text, 'DECIDE'::text, 'APPEAL'::text, 'CLAIM_APPEAL'::text, 'DECIDE_APPEAL'::text, 'CLOSE'::text]));

ALTER TABLE "private"."support_evidence_v5" ADD CONSTRAINT "support_evidence_v5_snapshot_sha256_check" CHECK (snapshot_sha256 ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."support_operator_grants_v5" ADD CONSTRAINT "support_operator_grants_v5_purpose_check" CHECK (purpose = 'PRIVATE_TEST_OWNER_SUPPORT'::text);

ALTER TABLE "private"."support_operator_grants_v5" ADD CONSTRAINT "support_operator_grants_v5_revision_check" CHECK (revision > 0);

ALTER TABLE "private"."support_operator_grants_v5" ADD CONSTRAINT "support_operator_grants_v5_singleton_check" CHECK (singleton);

ALTER TABLE "private"."support_read_markers_v5" ADD CONSTRAINT "support_read_markers_v5_sequence_check" CHECK (sequence >= 0);

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ADD CONSTRAINT "taxonomy_confirmed_worker_modes_v1_execution_scope_check" CHECK (execution_scope = ANY (ARRAY['REMOTE'::text, 'ON_SITE'::text]));

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ADD CONSTRAINT "worker_handoff_valid" CHECK (handoff IS NULL OR execution_scope = 'REMOTE'::text AND private.taxonomy_handoff_valid_v1(handoff));

ALTER TABLE "private"."taxonomy_match_scope_control_v1" ADD CONSTRAINT "taxonomy_match_scope_control_v1_singleton_check" CHECK (singleton);

ALTER TABLE "private"."work_taxonomy_admissions_v1" ADD CONSTRAINT "work_taxonomy_admissions_v1_catalog_fingerprint_check" CHECK (char_length(catalog_fingerprint) = 32);

ALTER TABLE "private"."work_taxonomy_admissions_v1" ADD CONSTRAINT "work_taxonomy_admissions_v1_catalog_version_check" CHECK (catalog_version > 0);

ALTER TABLE "private"."work_taxonomy_admissions_v1" ADD CONSTRAINT "work_taxonomy_admissions_v1_check" CHECK (status = 'PENDING'::text AND approved_at IS NULL AND committed_at IS NULL AND result IS NULL OR status = 'APPROVED'::text AND approved_at IS NOT NULL AND committed_at IS NULL AND result IS NULL OR status = 'COMMITTED'::text AND approved_at IS NOT NULL AND committed_at IS NOT NULL AND result IS NOT NULL);

ALTER TABLE "private"."work_taxonomy_admissions_v1" ADD CONSTRAINT "work_taxonomy_admissions_v1_plan_check" CHECK (jsonb_typeof(plan) = 'object'::text);

ALTER TABLE "private"."work_taxonomy_admissions_v1" ADD CONSTRAINT "work_taxonomy_admissions_v1_plan_digest_check" CHECK (char_length(plan_digest) = 64);

ALTER TABLE "private"."work_taxonomy_admissions_v1" ADD CONSTRAINT "work_taxonomy_admissions_v1_purpose_check" CHECK (purpose = ANY (ARRAY['WORKER_CAPABILITY'::text, 'NEED_SERVICE'::text]));

ALTER TABLE "private"."work_taxonomy_admissions_v1" ADD CONSTRAINT "work_taxonomy_admissions_v1_source_review_digest_check" CHECK (char_length(source_review_digest) = 64);

ALTER TABLE "private"."work_taxonomy_admissions_v1" ADD CONSTRAINT "work_taxonomy_admissions_v1_status_check" CHECK (status = ANY (ARRAY['PENDING'::text, 'APPROVED'::text, 'COMMITTED'::text]));

ALTER TABLE "private"."work_taxonomy_aliases" ADD CONSTRAINT "work_taxonomy_aliases_label_check" CHECK (char_length(label) >= 3 AND char_length(label) <= 120);

ALTER TABLE "private"."work_taxonomy_aliases" ADD CONSTRAINT "work_taxonomy_aliases_locale_check" CHECK (locale ~ '^[a-z]{2}(-[A-Z]{2})?$'::text);

ALTER TABLE "private"."work_taxonomy_audit" ADD CONSTRAINT "work_taxonomy_audit_action_check" CHECK (action = ANY (ARRAY['AUTO_CREATED'::text, 'EXISTING_REUSED'::text, 'ALIAS_COLLISION'::text, 'CORRECTED'::text, 'RETIRED'::text, 'MERGED'::text]));

ALTER TABLE "private"."work_taxonomy_binding_control_v1" ADD CONSTRAINT "work_taxonomy_binding_control_v1_singleton_check" CHECK (singleton);

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "taxonomy_node_kind_v2_check" CHECK (node_kind IS NULL OR (node_kind = ANY (ARRAY['ROOT'::text, 'GROUP'::text, 'SERVICE'::text])) AND (node_kind = 'ROOT'::text) = (parent_id IS NULL));

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_canonical_key_check" CHECK (char_length(canonical_key) >= 3 AND char_length(canonical_key) <= 160);

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_catalog_version_check" CHECK (catalog_version > 0);

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_check" CHECK (superseded_by IS NULL OR superseded_by <> id);

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_check1" CHECK (parent_id IS NULL OR parent_id <> id);

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_check2" CHECK (canonical_key = private.taxonomy_normalize_v1(label));

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_label_check" CHECK (char_length(label) >= 3 AND char_length(label) <= 120);

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_source_check" CHECK (source = ANY (ARRAY['SYSTEM'::text, 'AI_REVIEWED'::text, 'OPERATOR'::text]));

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_state_check" CHECK (state = ANY (ARRAY['AUTO_PROVISIONAL'::text, 'ESTABLISHED'::text, 'RETIRED'::text]));

ALTER TABLE "private"."work_taxonomy_category_modes" ADD CONSTRAINT "work_taxonomy_category_modes_execution_scope_check" CHECK (execution_scope = ANY (ARRAY['ON_SITE'::text, 'REMOTE'::text]));

ALTER TABLE "private"."work_taxonomy_category_modes" ADD CONSTRAINT "work_taxonomy_category_modes_source_ref_check" CHECK (char_length(source_ref) >= 3 AND char_length(source_ref) <= 120);

ALTER TABLE "private"."work_taxonomy_control" ADD CONSTRAINT "work_taxonomy_control_catalog_version_check" CHECK (catalog_version > 0);

ALTER TABLE "private"."work_taxonomy_control" ADD CONSTRAINT "work_taxonomy_control_max_auto_creates_per_hour_check" CHECK (max_auto_creates_per_hour >= 1 AND max_auto_creates_per_hour <= 10000);

ALTER TABLE "private"."work_taxonomy_control" ADD CONSTRAINT "work_taxonomy_control_singleton_check" CHECK (singleton);

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ADD CONSTRAINT "work_taxonomy_gemini_turn_hints_v1_catalog_resolution_check" CHECK (catalog_resolution IS NULL OR jsonb_typeof(catalog_resolution) = 'object'::text AND pg_column_size(catalog_resolution) <= 12000 AND ((catalog_resolution ->> 'state'::text) = ANY (ARRAY['RESOLVED'::text, 'DEFERRED'::text])) AND (catalog_resolution ->> 'inputDigest'::text) ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ADD CONSTRAINT "work_taxonomy_gemini_turn_hints_v1_catalog_version_check" CHECK (catalog_version > 0);

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ADD CONSTRAINT "work_taxonomy_gemini_turn_hints_v1_payload_digest_check" CHECK (payload_digest ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ADD CONSTRAINT "work_taxonomy_gemini_turn_hints_v1_proposals_check" CHECK (jsonb_typeof(proposals) = 'array'::text AND jsonb_array_length(proposals) >= 1 AND jsonb_array_length(proposals) <= 200);

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ADD CONSTRAINT "work_taxonomy_gemini_turn_hints_v1_purpose_check" CHECK (purpose = ANY (ARRAY['WORKER_CAPABILITY'::text, 'NEED_SERVICE'::text]));

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ADD CONSTRAINT "work_taxonomy_gemini_turn_hints_v1_source_fingerprint_check" CHECK (source_fingerprint ~ '^[a-f0-9]{64}$'::text);

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ADD CONSTRAINT "work_taxonomy_legacy_kind_map_authority_check" CHECK (authority = 'NONE'::text);

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ADD CONSTRAINT "work_taxonomy_legacy_kind_map_family_only_check" CHECK (family_only = true);

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ADD CONSTRAINT "work_taxonomy_need_bindings_v1_catalog_version_check" CHECK (catalog_version > 0);

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ADD CONSTRAINT "work_taxonomy_need_bindings_v1_need_revision_check" CHECK (need_revision > 0);

ALTER TABLE "private"."work_taxonomy_need_snapshots" ADD CONSTRAINT "work_taxonomy_need_snapshots_catalog_version_check" CHECK (catalog_version > 0);

ALTER TABLE "private"."work_taxonomy_need_snapshots" ADD CONSTRAINT "work_taxonomy_need_snapshots_check" CHECK (classification_state <> 'CONFIRMED'::text OR category_id IS NOT NULL AND reviewed_by_requester);

ALTER TABLE "private"."work_taxonomy_need_snapshots" ADD CONSTRAINT "work_taxonomy_need_snapshots_classification_state_check" CHECK (classification_state = ANY (ARRAY['CONFIRMED'::text, 'NEEDS_CLARIFICATION'::text, 'SAFETY_REVIEW'::text]));

ALTER TABLE "private"."work_taxonomy_need_snapshots" ADD CONSTRAINT "work_taxonomy_need_snapshots_need_revision_check" CHECK (need_revision > 0);

ALTER TABLE "private"."work_taxonomy_need_snapshots" ADD CONSTRAINT "work_taxonomy_need_snapshots_source_check" CHECK (source = ANY (ARRAY['AI_PROPOSED'::text, 'REQUESTER_CORRECTED'::text, 'SYSTEM_MIGRATED'::text, 'OWNER_REVIEWED_BATCH'::text]));

ALTER TABLE "private"."work_taxonomy_pending_control_v1" ADD CONSTRAINT "work_taxonomy_pending_control_v1_singleton_check" CHECK (singleton);

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ADD CONSTRAINT "work_taxonomy_pending_reviews_v1_classification_state_check" CHECK (classification_state = ANY (ARRAY['PENDING_CLASSIFICATION'::text, 'SERVICE_MODE_CONFIRMATION_REQUIRED'::text, 'REVIEW_REQUIRED'::text, 'CATALOG_UNAVAILABLE'::text, 'STALE_CATALOG'::text]));

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ADD CONSTRAINT "work_taxonomy_pending_reviews_v1_purpose_check" CHECK (purpose = ANY (ARRAY['WORKER_CAPABILITY'::text, 'NEED_SERVICE'::text]));

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ADD CONSTRAINT "work_taxonomy_pending_reviews_v1_resolution_state_check" CHECK (resolution_state = ANY (ARRAY['OPEN'::text, 'RESOLVED'::text, 'SUPERSEDED'::text]));

ALTER TABLE "private"."work_taxonomy_related_acceptances" ADD CONSTRAINT "work_taxonomy_related_acceptances_check" CHECK (source_category_id <> target_category_id);

ALTER TABLE "private"."work_taxonomy_related_acceptances" ADD CONSTRAINT "work_taxonomy_related_acceptances_relationship_version_check" CHECK (relationship_version > 0);

ALTER TABLE "private"."work_taxonomy_relations" ADD CONSTRAINT "work_taxonomy_relations_check" CHECK (source_id <> target_id);

ALTER TABLE "private"."work_taxonomy_relations" ADD CONSTRAINT "work_taxonomy_relations_check1" CHECK (verification <> 'VERIFIED'::text OR evidence_ref IS NOT NULL);

ALTER TABLE "private"."work_taxonomy_relations" ADD CONSTRAINT "work_taxonomy_relations_check2" CHECK (relation <> 'CAPABILITY_CONFIRMED'::text OR verification = 'VERIFIED'::text);

ALTER TABLE "private"."work_taxonomy_relations" ADD CONSTRAINT "work_taxonomy_relations_relation_check" CHECK (relation = ANY (ARRAY['EQUIVALENT_VERIFIED'::text, 'RELATED_SUGGESTED'::text, 'CAPABILITY_CONFIRMED'::text, 'INCOMPATIBLE'::text]));

ALTER TABLE "private"."work_taxonomy_relations" ADD CONSTRAINT "work_taxonomy_relations_verification_check" CHECK (verification = ANY (ARRAY['PROPOSED'::text, 'VERIFIED'::text, 'REJECTED'::text]));

ALTER TABLE "private"."work_taxonomy_relations" ADD CONSTRAINT "work_taxonomy_relations_version_check" CHECK (version > 0);

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ADD CONSTRAINT "work_taxonomy_review_batches_v1_plans_check" CHECK (jsonb_typeof(plans) = 'array'::text);

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ADD CONSTRAINT "work_taxonomy_review_batches_v1_plans_digest_check" CHECK (plans_digest ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ADD CONSTRAINT "work_taxonomy_review_batches_v1_purpose_check" CHECK (purpose = ANY (ARRAY['WORKER_CAPABILITY'::text, 'NEED_SERVICE'::text]));

ALTER TABLE "private"."work_taxonomy_review_batches_v1" ADD CONSTRAINT "work_taxonomy_review_batches_v1_review_digest_check" CHECK (review_digest ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."work_taxonomy_review_outbox_control_v1" ADD CONSTRAINT "work_taxonomy_review_outbox_control_v1_singleton_check" CHECK (singleton);

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ADD CONSTRAINT "work_taxonomy_binding_state_v1_check" CHECK (binding_state = ANY (ARRAY['PENDING'::text, 'RETRY'::text, 'BOUND'::text, 'REVIEW_REQUIRED'::text]));

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ADD CONSTRAINT "work_taxonomy_review_outbox_v1_attempts_check" CHECK (attempts >= 0);

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ADD CONSTRAINT "work_taxonomy_review_outbox_v1_check" CHECK (state = 'CLAIMED'::text AND lease_token IS NOT NULL AND lease_until IS NOT NULL OR state <> 'CLAIMED'::text AND lease_token IS NULL AND lease_until IS NULL);

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ADD CONSTRAINT "work_taxonomy_review_outbox_v1_plans_check" CHECK (jsonb_typeof(plans) = 'array'::text);

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ADD CONSTRAINT "work_taxonomy_review_outbox_v1_purpose_check" CHECK (purpose = ANY (ARRAY['WORKER_CAPABILITY'::text, 'NEED_SERVICE'::text]));

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" ADD CONSTRAINT "work_taxonomy_review_outbox_v1_state_check" CHECK (state = ANY (ARRAY['PENDING'::text, 'CLAIMED'::text, 'RETRY'::text, 'COMMITTED'::text, 'REVIEW_REQUIRED'::text]));

ALTER TABLE "private"."work_taxonomy_risk_actions" ADD CONSTRAINT "work_taxonomy_risk_actions_normalized_action_check" CHECK (char_length(normalized_action) >= 3 AND char_length(normalized_action) <= 50);

ALTER TABLE "private"."work_taxonomy_risk_actions" ADD CONSTRAINT "work_taxonomy_risk_actions_policy_version_check" CHECK (policy_version > 0);

ALTER TABLE "private"."work_taxonomy_risk_rules" ADD CONSTRAINT "work_taxonomy_risk_rules_decision_check" CHECK (decision = ANY (ARRAY['BLOCKED'::text, 'REVIEW_REQUIRED'::text]));

ALTER TABLE "private"."work_taxonomy_risk_rules" ADD CONSTRAINT "work_taxonomy_risk_rules_pattern_check" CHECK (char_length(pattern) >= 3 AND char_length(pattern) <= 300);

ALTER TABLE "private"."work_taxonomy_risk_rules" ADD CONSTRAINT "work_taxonomy_risk_rules_policy_version_check" CHECK (policy_version > 0);

ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ADD CONSTRAINT "work_taxonomy_sentence_prefixes_normalized_prefix_check" CHECK (char_length(normalized_prefix) >= 6 AND char_length(normalized_prefix) <= 120);

ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ADD CONSTRAINT "work_taxonomy_sentence_prefixes_normalized_prefix_check1" CHECK (normalized_prefix = private.taxonomy_normalize_v1(normalized_prefix));

ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ADD CONSTRAINT "work_taxonomy_sentence_prefixes_provenance_ref_check" CHECK (char_length(provenance_ref) >= 3 AND char_length(provenance_ref) <= 200);

ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_canonical_action_check" CHECK (canonical_action = private.taxonomy_normalize_v1(canonical_action));

ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_canonical_action_check1" CHECK (char_length(canonical_action) >= 3 AND char_length(canonical_action) <= 80);

ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_canonical_object_check" CHECK (canonical_object = private.taxonomy_normalize_v1(canonical_object));

ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_canonical_object_check1" CHECK (char_length(canonical_object) >= 3 AND char_length(canonical_object) <= 120);

ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_source_ref_check" CHECK (char_length(source_ref) >= 3 AND char_length(source_ref) <= 200);

ALTER TABLE "private"."work_taxonomy_service_scopes" ADD CONSTRAINT "work_taxonomy_service_scopes_normalized_scope_check" CHECK (normalized_scope = private.taxonomy_normalize_v1(normalized_scope));

ALTER TABLE "private"."work_taxonomy_service_scopes" ADD CONSTRAINT "work_taxonomy_service_scopes_normalized_scope_check1" CHECK (char_length(normalized_scope) >= 3 AND char_length(normalized_scope) <= 120);

ALTER TABLE "private"."work_taxonomy_service_scopes" ADD CONSTRAINT "work_taxonomy_service_scopes_scope_role_check" CHECK (scope_role = ANY (ARRAY['PLACE'::text, 'SIZE'::text, 'TARGET'::text]));

ALTER TABLE "private"."work_taxonomy_service_verbs" ADD CONSTRAINT "work_taxonomy_service_verbs_normalized_action_check" CHECK (normalized_action = private.taxonomy_normalize_v1(normalized_action));

ALTER TABLE "private"."work_taxonomy_service_verbs" ADD CONSTRAINT "work_taxonomy_service_verbs_normalized_action_check1" CHECK (normalized_action ~ '^[[:alnum:]]+$'::text);

ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_check" CHECK (parent_category_id <> child_category_id);

ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_evidence_ref_check" CHECK (char_length(btrim(evidence_ref)) >= 8 AND char_length(btrim(evidence_ref)) <= 240);

ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_verification_check" CHECK (verification = 'VERIFIED'::text);

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ADD CONSTRAINT "work_taxonomy_worker_bindings_v1_catalog_version_check" CHECK (catalog_version > 0);

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ADD CONSTRAINT "work_taxonomy_worker_capabilities_origin_check" CHECK (origin = ANY (ARRAY['WORKER_CONFIRMED'::text, 'WORKER_CORRECTED'::text]));

ALTER TABLE "private"."worker_ai_reviews" ADD CONSTRAINT "worker_ai_reviews_envelope_check" CHECK (octet_length(envelope::text) <= 524288);

ALTER TABLE "private"."worker_ai_sessions" ADD CONSTRAINT "worker_ai_sessions_candidate_check" CHECK (octet_length(candidate::text) <= 524288);

ALTER TABLE "private"."worker_ai_sessions" ADD CONSTRAINT "worker_ai_sessions_provider_capacity_draft_check" CHECK (jsonb_typeof(provider_capacity_draft) = 'array'::text AND jsonb_array_length(provider_capacity_draft) <= 100);

ALTER TABLE "private"."worker_ai_sessions" ADD CONSTRAINT "worker_ai_sessions_revision_check" CHECK (revision >= 0);

ALTER TABLE "private"."worker_ai_sessions" ADD CONSTRAINT "worker_ai_sessions_safety_check" CHECK (safety = ANY (ARRAY['ALLOW'::text, 'CLARIFY'::text, 'REVIEW'::text, 'BLOCK'::text]));

ALTER TABLE "private"."worker_ai_turns" ADD CONSTRAINT "r06_prepared_input_shape" CHECK ((prepared_at IS NULL) = (prepared_reservation_id IS NULL) AND (prepared_input IS NULL AND prepared_input_sha256 IS NULL OR prepared_input IS NOT NULL AND jsonb_typeof(prepared_input) = 'object'::text AND octet_length(prepared_input::text) <= 524288 AND prepared_input_sha256 IS NOT NULL AND prepared_input_sha256 ~ '^[0-9a-f]{64}$'::text AND prepared_at IS NOT NULL AND prepared_reservation_id IS NOT NULL));

ALTER TABLE "private"."worker_ai_turns" ADD CONSTRAINT "worker_ai_turn_cancelled_fence" CHECK (cancelled_at IS NULL OR state = 'FAILED'::text AND completion_hash IS NULL);

ALTER TABLE "private"."worker_ai_turns" ADD CONSTRAINT "worker_ai_turns_state_check" CHECK (state = ANY (ARRAY['PROCESSING'::text, 'SUCCEEDED'::text, 'FAILED'::text]));

ALTER TABLE "private"."worker_calendar_events" ADD CONSTRAINT "worker_calendar_event_range_check" CHECK (ends_at > starts_at);

ALTER TABLE "private"."worker_calendar_events" ADD CONSTRAINT "worker_calendar_events_agreement_version_check" CHECK (agreement_version >= 1);

ALTER TABLE "private"."worker_calendar_events" ADD CONSTRAINT "worker_calendar_events_state_check" CHECK (state = ANY (ARRAY['BLOCKING'::text, 'RELEASED'::text]));

ALTER TABLE "private"."worker_calendar_events" ADD CONSTRAINT "worker_calendar_finite_range" CHECK (isfinite(starts_at) AND isfinite(ends_at));

ALTER TABLE "private"."worker_execution_mode_choices" ADD CONSTRAINT "valid_worker_execution_modes" CHECK (modes = ARRAY['ON_SITE'::text] OR modes = ARRAY['REMOTE'::text] OR modes = ARRAY['ON_SITE'::text, 'REMOTE'::text]);

ALTER TABLE "private"."worker_execution_mode_choices" ADD CONSTRAINT "worker_execution_mode_choices_consent_source_check" CHECK (consent_source = 'EXPLICIT_PROFILE_REVIEW'::text);

ALTER TABLE "public"."access_grants" ADD CONSTRAINT "access_grants_channel_check" CHECK (channel = ANY (ARRAY['PHONE'::text, 'EXACT_LOCATION'::text]));

ALTER TABLE "public"."access_grants" ADD CONSTRAINT "access_grants_check" CHECK (granted_by_account_id <> granted_to_account_id);

ALTER TABLE "public"."access_grants" ADD CONSTRAINT "access_grants_check1" CHECK (status <> 'REVOKED'::text OR revoked_at IS NOT NULL);

ALTER TABLE "public"."access_grants" ADD CONSTRAINT "access_grants_status_check" CHECK (status = ANY (ARRAY['GRANTED'::text, 'REVOKED'::text]));

ALTER TABLE "public"."account_legal_acceptance_events" ADD CONSTRAINT "account_legal_acceptance_context_chk" CHECK (acceptance_context = 'ACCOUNT_TERMS_PRIVACY_ACK'::text);

ALTER TABLE "public"."account_legal_acceptance_events" ADD CONSTRAINT "account_legal_acceptance_privacy_sha_chk" CHECK (privacy_content_sha256 ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "public"."account_legal_acceptance_events" ADD CONSTRAINT "account_legal_acceptance_request_chk" CHECK (char_length(request_id) >= 16 AND char_length(request_id) <= 96 AND request_id ~ '^[A-Za-z0-9_-]+$'::text);

ALTER TABLE "public"."account_legal_acceptance_events" ADD CONSTRAINT "account_legal_acceptance_terms_sha_chk" CHECK (terms_content_sha256 ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "public"."agreement_change_proposals" ADD CONSTRAINT "agreement_change_proposals_base_version_check" CHECK (base_version >= 1);

ALTER TABLE "public"."agreement_change_proposals" ADD CONSTRAINT "agreement_change_proposals_client_request_id_check" CHECK (char_length(btrim(client_request_id)) >= 1);

ALTER TABLE "public"."agreement_change_proposals" ADD CONSTRAINT "agreement_change_proposals_content_hash_check" CHECK (char_length(content_hash) >= 16);

ALTER TABLE "public"."agreement_change_proposals" ADD CONSTRAINT "agreement_change_proposals_proposed_terms_check" CHECK (jsonb_typeof(proposed_terms) = 'object'::text);

ALTER TABLE "public"."agreement_change_proposals" ADD CONSTRAINT "agreement_change_proposals_status_check" CHECK (status = ANY (ARRAY['PENDING'::text, 'ACCEPTED'::text, 'REJECTED'::text, 'SUPERSEDED'::text, 'WITHDRAWN'::text]));

ALTER TABLE "public"."agreement_execution" ADD CONSTRAINT "agreement_execution_agreement_version_check" CHECK (agreement_version >= 1);

ALTER TABLE "public"."agreement_execution" ADD CONSTRAINT "agreement_execution_check" CHECK (state <> 'AWAITING_REQUESTER'::text OR requester_deadline_at IS NOT NULL);

ALTER TABLE "public"."agreement_execution" ADD CONSTRAINT "agreement_execution_mode_check" CHECK (mode = ANY (ARRAY['PHYSICAL'::text, 'REMOTE'::text, 'PICKUP_DELIVERY'::text]));

ALTER TABLE "public"."agreement_execution" ADD CONSTRAINT "agreement_execution_state_check" CHECK (state = ANY (ARRAY['CONFIRMED'::text, 'AWAITING_REQUESTER'::text, 'COMPLETED'::text, 'CANCELLED'::text]));

ALTER TABLE "public"."agreement_invalidations_v1" ADD CONSTRAINT "agreement_invalidations_v1_revision_check" CHECK (revision > 0);

ALTER TABLE "public"."agreement_messages" ADD CONSTRAINT "agreement_messages_agreement_version_check" CHECK (agreement_version >= 1);

ALTER TABLE "public"."agreement_messages" ADD CONSTRAINT "agreement_messages_body_media_check" CHECK (char_length(btrim(body)) <= 2000 AND cardinality(photo_asset_ids) >= 0 AND cardinality(photo_asset_ids) <= 6 AND (voice_asset_id IS NULL AND (char_length(btrim(body)) >= 1 OR cardinality(photo_asset_ids) >= 1) OR voice_asset_id IS NOT NULL AND btrim(body) = ''::text AND cardinality(photo_asset_ids) = 0));

ALTER TABLE "public"."agreement_messages" ADD CONSTRAINT "agreement_messages_client_message_id_check" CHECK (client_message_id IS NULL OR client_message_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{7,199}$'::text);

ALTER TABLE "public"."agreement_versions" ADD CONSTRAINT "agreement_versions_check" CHECK (supersedes_version IS NULL OR supersedes_version < version);

ALTER TABLE "public"."agreement_versions" ADD CONSTRAINT "agreement_versions_content_hash_check" CHECK (char_length(content_hash) >= 16);

ALTER TABLE "public"."agreement_versions" ADD CONSTRAINT "agreement_versions_status_check" CHECK (status = ANY (ARRAY['CONFIRMED'::text, 'SUPERSEDED'::text, 'CANCELLED'::text]));

ALTER TABLE "public"."agreement_versions" ADD CONSTRAINT "agreement_versions_version_check" CHECK (version >= 1);

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_current_version_check" CHECK (current_version >= 1);

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_status_check" CHECK (status = ANY (ARRAY['CONFIRMED'::text, 'SUPERSEDED'::text, 'CANCELLED'::text, 'COMPLETED'::text]));

ALTER TABLE "public"."ai_action_proposals" ADD CONSTRAINT "ai_action_proposals_check" CHECK (status = 'PROPOSED'::text OR decided_at IS NOT NULL);

ALTER TABLE "public"."ai_action_proposals" ADD CONSTRAINT "ai_action_proposals_status_check" CHECK (status = ANY (ARRAY['PROPOSED'::text, 'CONFIRMED'::text, 'REJECTED'::text, 'EXECUTED'::text]));

ALTER TABLE "public"."ai_conversations" ADD CONSTRAINT "ai_conversations_fact_schema_version_check" CHECK (fact_schema_version = ANY (ARRAY['LEGACY_TEXT_V1'::text, 'NEED_FACT_V2'::text]));

ALTER TABLE "public"."ai_conversations" ADD CONSTRAINT "ai_conversations_need_edit_base_fingerprint_check" CHECK (need_edit_base_fingerprint IS NULL OR need_edit_base_fingerprint ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "public"."ai_conversations" ADD CONSTRAINT "ai_conversations_purpose_check" CHECK (purpose = ANY (ARRAY['NEED_INTAKE'::text, 'APPLICATION'::text, 'PROFILE'::text]));

ALTER TABLE "public"."ai_conversations" ADD CONSTRAINT "ai_conversations_status_check" CHECK (status = ANY (ARRAY['OPEN'::text, 'COMPLETED'::text, 'ABANDONED'::text]));

ALTER TABLE "public"."ai_messages" ADD CONSTRAINT "ai_messages_body_check" CHECK (char_length(btrim(body)) >= 1 AND char_length(btrim(body)) <= 4000);

ALTER TABLE "public"."ai_messages" ADD CONSTRAINT "ai_messages_role_check" CHECK (role = ANY (ARRAY['USER'::text, 'ASSISTANT'::text]));

ALTER TABLE "public"."ai_messages" ADD CONSTRAINT "ai_messages_safety_check" CHECK (safety IS NULL OR (safety = ANY (ARRAY['ALLOW'::text, 'CLARIFY'::text, 'REVIEW'::text, 'BLOCK'::text])));

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_check" CHECK (status <> 'CONFIRMED'::text OR confirmed_at IS NOT NULL);

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_check1" CHECK (source <> 'AI_INFERENCE'::text OR evidence_excerpt IS NOT NULL);

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_confidence_check" CHECK (confidence IS NULL OR confidence >= 0::numeric AND confidence <= 1::numeric);

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_display_value_check" CHECK (display_value IS NULL OR char_length(btrim(display_value)) >= 1 AND char_length(btrim(display_value)) <= 1000);

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_fact_key_check" CHECK (char_length(btrim(fact_key)) >= 1 AND char_length(btrim(fact_key)) <= 160);

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_fastest_retired_check" CHECK (NOT (fact_schema_version = 'NEED_FACT_V2'::text AND fact_key = 'need.price_mode'::text AND fact_value = '"FASTEST"'::jsonb));

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_schema_version_check" CHECK (fact_schema_version = ANY (ARRAY['LEGACY_TEXT_V1'::text, 'NEED_FACT_V2'::text]));

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_scope_check" CHECK (scope = ANY (ARRAY['STABLE_PROFILE'::text, 'LIVE_OVERRIDE'::text, 'NEED_DRAFT'::text]));

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_source_check" CHECK (source = ANY (ARRAY['EXPLICIT_USER_ANSWER'::text, 'CONFIRMED_PROFILE'::text, 'AI_INFERENCE'::text, 'SYSTEM_DERIVED'::text]));

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_status_check" CHECK (status = ANY (ARRAY['CONFIRMED'::text, 'INFERRED'::text, 'UNKNOWN'::text, 'NEEDS_CONFIRMATION'::text]));

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_value_type_check" CHECK (value_type = ANY (ARRAY['TEXT'::text, 'INTEGER'::text, 'BOOLEAN'::text, 'TEXT_ARRAY'::text, 'ENUM'::text, 'TIMESTAMPTZ'::text, 'OBJECT'::text]));

ALTER TABLE "public"."app_accounts" ADD CONSTRAINT "app_accounts_mode_check" CHECK (active_mode = ANY (ARRAY['requester'::text, 'worker'::text]));

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_account_type_check" CHECK (account_type = ANY (ARRAY['INDIVIDUAL'::text, 'TEAM'::text, 'COMPANY'::text]));

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_capacity_check" CHECK (team_capacity >= 1 AND team_capacity <= 50);

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_kind_check" CHECK (kind = ANY (ARRAY['REQUESTER'::text, 'WORKER'::text]));

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_minimum_fee_check" CHECK (minimum_fee_rsd >= 0 AND minimum_fee_rsd <= 10000000);

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_operating_country_code_check" CHECK (operating_country_code IS NULL OR operating_country_code ~ '^[A-Z]{2}$'::text);

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_radius_check" CHECK (radius_km >= 1 AND radius_km <= 200);

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_status_check" CHECK (profile_status = ANY (ARRAY['DRAFT'::text, 'ACTIVE'::text, 'SUSPENDED'::text, 'CLOSED'::text]));

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_worker_dispatch_clock_check" CHECK (worker_dispatch_eligible_since IS NULL AND worker_dispatch_clock_source IS NULL OR kind = 'WORKER'::text AND worker_dispatch_eligible_since IS NOT NULL AND isfinite(worker_dispatch_eligible_since) AND worker_dispatch_clock_source IS NOT NULL AND (worker_dispatch_clock_source = ANY (ARRAY['FIRST_ACTIVATION'::text, 'ROLLOUT_ACTIVE_OBSERVED'::text])));

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_years_check" CHECK (years_experience >= 0 AND years_experience <= 80);

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_cancelled_state_chk" CHECK ((status = 'CANCELLED'::text) = (cancelled_at IS NOT NULL));

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_completed_state_chk" CHECK ((status = ANY (ARRAY['READY'::text, 'FAILED'::text, 'EXPIRED'::text])) = (completed_at IS NOT NULL));

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_failure_code_chk" CHECK (failure_code IS NULL OR char_length(failure_code) >= 3 AND char_length(failure_code) <= 64);

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_request_id_chk" CHECK (char_length(client_request_id) >= 16 AND char_length(client_request_id) <= 96 AND client_request_id ~ '^[A-Za-z0-9_-]+$'::text);

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_request_kind_chk" CHECK (request_kind = 'ACCESS_EXPORT'::text);

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_request_source_chk" CHECK (request_source = 'IN_APP_AUTHENTICATED'::text);

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_request_status_chk" CHECK (status = ANY (ARRAY['REQUESTED'::text, 'PROCESSING'::text, 'READY'::text, 'FAILED'::text, 'CANCELLED'::text, 'EXPIRED'::text]));

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_requests_export_attempt_count_check" CHECK (export_attempt_count >= 0 AND export_attempt_count <= 5);

ALTER TABLE "public"."dispatch_rounds" ADD CONSTRAINT "dispatch_rounds_batch_size_check" CHECK (batch_size > 0);

ALTER TABLE "public"."dispatch_rounds" ADD CONSTRAINT "dispatch_rounds_budget_source_check" CHECK (budget_source = ANY (ARRAY['FIXED'::text, 'ADAPTIVE_FLOOR'::text, 'ADAPTIVE_COMPUTED'::text, 'ADAPTIVE_CAPPED'::text]));

ALTER TABLE "public"."dispatch_rounds" ADD CONSTRAINT "dispatch_rounds_candidate_limit_used_check" CHECK (candidate_limit_used >= 1 AND candidate_limit_used <= 10000);

ALTER TABLE "public"."dispatch_rounds" ADD CONSTRAINT "dispatch_rounds_round_no_check" CHECK (round_no >= 1);

ALTER TABLE "public"."dispatch_rounds" ADD CONSTRAINT "dispatch_rounds_status_check" CHECK (status = ANY (ARRAY['PLANNED'::text, 'SENT'::text, 'STOPPED'::text, 'EXPIRED'::text]));

ALTER TABLE "public"."dispatch_rounds" ADD CONSTRAINT "dispatch_rounds_target_responses_check" CHECK (target_responses > 0);

ALTER TABLE "public"."dispatch_rounds" ADD CONSTRAINT "dispatch_rounds_urgency_check" CHECK (urgency = ANY (ARRAY['NORMAL'::text, 'URGENT'::text]));

ALTER TABLE "public"."marketplace_response_versions" ADD CONSTRAINT "marketplace_response_versions_content_hash_check" CHECK (char_length(content_hash) >= 16);

ALTER TABLE "public"."marketplace_response_versions" ADD CONSTRAINT "marketplace_response_versions_covered_slots_check" CHECK (covered_slots >= 1 AND covered_slots <= 50);

ALTER TABLE "public"."marketplace_response_versions" ADD CONSTRAINT "marketplace_response_versions_need_revision_check" CHECK (need_revision >= 1);

ALTER TABLE "public"."marketplace_response_versions" ADD CONSTRAINT "marketplace_response_versions_price_basis_check" CHECK (price_basis = ANY (ARRAY['TOTAL'::text, 'HOURLY'::text]));

ALTER TABLE "public"."marketplace_response_versions" ADD CONSTRAINT "marketplace_response_versions_price_rsd_check" CHECK (price_rsd > 0);

ALTER TABLE "public"."marketplace_response_versions" ADD CONSTRAINT "marketplace_response_versions_version_check" CHECK (version >= 1);

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_bounded_message_check" CHECK (char_length(bounded_message) <= 1000);

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_check" CHECK (proposed_start_at IS NULL AND proposed_end_at IS NULL OR proposed_start_at IS NOT NULL AND proposed_end_at IS NOT NULL AND proposed_start_at < proposed_end_at);

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_covered_slots_check" CHECK (covered_slots >= 1 AND covered_slots <= 50);

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_current_version_check" CHECK (current_version >= 1);

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_price_basis_check" CHECK (price_basis = ANY (ARRAY['TOTAL'::text, 'HOURLY'::text]));

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_price_rsd_check" CHECK (price_rsd > 0);

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_response_kind_check" CHECK (response_kind = ANY (ARRAY['APPLICATION'::text, 'OFFER'::text]));

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_status_check" CHECK (status = ANY (ARRAY['DRAFT'::text, 'SUBMITTED'::text, 'DELIVERED'::text, 'VIEWED'::text, 'SHORTLISTED'::text, 'SELECTED'::text, 'NOT_SELECTED'::text, 'WITHDRAWN'::text, 'EXPIRED'::text, 'STALE'::text, 'STALE_REVIEW_REQUIRED'::text]));

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_submitted_against_need_revision_check" CHECK (submitted_against_need_revision >= 1);

ALTER TABLE "public"."need_geography" ADD CONSTRAINT "need_geography_public_topology_check" CHECK (jsonb_typeof(public_topology) = 'object'::text);

ALTER TABLE "public"."need_requirement_details" ADD CONSTRAINT "need_handoff_valid" CHECK (handoff IS NULL OR private.taxonomy_handoff_valid_v1(handoff));

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_client_request_id_check" CHECK (char_length(btrim(client_request_id)) >= 8 AND char_length(btrim(client_request_id)) <= 200);

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_covered_slots_check" CHECK (covered_slots >= 1 AND covered_slots <= 50);

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_need_revision_check" CHECK (need_revision >= 1);

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_selection_mode_check" CHECK (selection_mode = ANY (ARRAY['REQUESTER_SELECTS'::text, 'BIDDING'::text]));

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_status_check" CHECK (status = ANY (ARRAY['SELECTED'::text, 'CANCELLED'::text, 'SUPERSEDED'::text]));

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_category_check" CHECK (char_length(btrim(category)) >= 1 AND char_length(btrim(category)) <= 120);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_check" CHECK (ends_at IS NULL OR starts_at IS NULL OR ends_at > starts_at);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_description_check" CHECK (char_length(btrim(description)) >= 1 AND char_length(btrim(description)) <= 6000);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_execution_location_mode_chk" CHECK (execution_location_mode = ANY (ARRAY['STATIONARY'::text, 'POINT_TO_POINT'::text, 'MULTI_STOP'::text, 'AREA_BASED'::text, 'REMOTE'::text]));

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_minimum_experience_years_check" CHECK (minimum_experience_years IS NULL OR minimum_experience_years >= 0 AND minimum_experience_years <= 60);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_mode_check" CHECK (mode = ANY (ARRAY['MY_PRICE'::text, 'OFFERS'::text]));

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_price_basis_requires_my_price" CHECK (price_basis IS NULL OR (price_basis = ANY (ARRAY['TOTAL'::text, 'PER_PERSON'::text, 'HOURLY'::text])) AND mode = 'MY_PRICE'::text);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_remaining_search_close_reason_length" CHECK (remaining_search_close_reason IS NULL OR char_length(remaining_search_close_reason) <= 500);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_requester_price_rsd_check" CHECK (requester_price_rsd IS NULL OR requester_price_rsd > 0);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_required_slots_check" CHECK (required_slots >= 1 AND required_slots <= 50);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_revision_check" CHECK (revision >= 1);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_schedule_kind_check" CHECK (schedule_kind = ANY (ARRAY['FIXED_WINDOW'::text, 'FLEXIBLE'::text, 'REMOTE_ANYTIME'::text, 'TODAY_FLEXIBLE'::text, 'TOMORROW_FLEXIBLE'::text, 'WEEK_FLEXIBLE'::text]));

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_status_check" CHECK (status = ANY (ARRAY['DRAFT'::text, 'PUBLISHED'::text, 'SELECTION'::text, 'ACTIVE'::text, 'COMPLETED'::text, 'CANCELLED'::text, 'EXPIRED'::text, 'ARCHIVED'::text]));

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_task_country_code_check" CHECK (task_country_code IS NULL OR task_country_code ~ '^[A-Z]{2}$'::text);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_title_check" CHECK (char_length(btrim(title)) >= 1 AND char_length(btrim(title)) <= 140);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_urgent_window_chk" CHECK (NOT urgent OR urgent_activated_at IS NOT NULL AND urgent_expires_at IS NOT NULL AND urgent_expires_at > urgent_activated_at);

ALTER TABLE "public"."notification_deliveries" ADD CONSTRAINT "notification_deliveries_channel_check" CHECK (channel = ANY (ARRAY['IN_APP'::text, 'PUSH'::text]));

ALTER TABLE "public"."notification_deliveries" ADD CONSTRAINT "notification_deliveries_check" CHECK (state <> 'SUPPRESSED'::text OR suppression_reason IS NOT NULL);

ALTER TABLE "public"."notification_deliveries" ADD CONSTRAINT "notification_deliveries_priority_check" CHECK (priority = ANY (ARRAY['NORMAL'::text, 'HIGH'::text]));

ALTER TABLE "public"."notification_deliveries" ADD CONSTRAINT "notification_deliveries_recipient_role_check" CHECK (recipient_role = ANY (ARRAY['REQUESTER'::text, 'WORKER'::text]));

ALTER TABLE "public"."notification_deliveries" ADD CONSTRAINT "notification_deliveries_state_check" CHECK (state = ANY (ARRAY['CREATED'::text, 'QUEUED'::text, 'SENT'::text, 'DELIVERED'::text, 'FAILED_RETRYABLE'::text, 'FAILED_FINAL'::text, 'EXPIRED'::text, 'READ'::text, 'SUPPRESSED'::text]));

ALTER TABLE "public"."notification_preferences" ADD CONSTRAINT "notification_preferences_revision_check" CHECK (revision >= 0);

ALTER TABLE "public"."notification_preferences" ADD CONSTRAINT "notification_preferences_role_context_check" CHECK (role_context = ANY (ARRAY['REQUESTER'::text, 'WORKER'::text]));

ALTER TABLE "public"."notification_preferences" ADD CONSTRAINT "notification_quiet_times_bounds" CHECK ((quiet_start IS NULL OR quiet_start < '24:00:00'::time without time zone) AND (quiet_end IS NULL OR quiet_end < '24:00:00'::time without time zone));

ALTER TABLE "public"."notification_preferences" ADD CONSTRAINT "notification_quiet_times_complete" CHECK (NOT quiet_hours_enabled OR quiet_start IS NOT NULL AND quiet_end IS NOT NULL);

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "notification_push_attempts_attempt_no_check" CHECK (attempt_no >= 1);

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "notification_push_attempts_outcome_check" CHECK (outcome = ANY (ARRAY['QUEUED'::text, 'OK'::text, 'RETRYABLE'::text, 'FATAL'::text]));

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "notification_push_attempts_rejected_ticket_ids_check" CHECK (cardinality(rejected_ticket_ids) <= 2 AND array_position(rejected_ticket_ids, NULL::text) IS NULL);

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "notification_push_attempts_send_count_check" CHECK (send_count >= 0 AND send_count <= 3);

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "notification_push_attempts_transport_state_check" CHECK (transport_state = ANY (ARRAY['PENDING'::text, 'SEND_LEASED'::text, 'SEND_STARTED'::text, 'TICKET_PENDING'::text, 'RECEIPT_LEASED'::text, 'PROVIDER_ACCEPTED'::text, 'RETRYABLE'::text, 'FINAL'::text, 'UNKNOWN'::text, 'SUPPRESSED'::text]));

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "push_single_target_authorization_shape_v1" CHECK (single_target_admission IS NULL AND single_target_authorization_id IS NULL OR single_target_admission IS NOT NULL AND single_target_authorization_id IS NOT NULL AND single_target_authorization_id::text = (single_target_admission ->> 'authorizationId'::text));

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "push_single_target_claim_shape_v1" CHECK (single_target_claimed_at IS NULL OR single_target_admission IS NOT NULL);

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "push_single_target_shape_v1" CHECK (single_target_admission IS NULL OR COALESCE(jsonb_typeof(single_target_admission) = 'object'::text AND single_target_admission ?& ARRAY['schema'::text, 'authorizationId'::text, 'recipientAccountId'::text, 'recipientRole'::text, 'eventId'::text, 'eventType'::text, 'deviceId'::text, 'deviceRevision'::text, 'boundSessionId'::text, 'expiresAt'::text, 'receiptDeadline'::text] AND (single_target_admission - ARRAY['schema'::text, 'authorizationId'::text, 'recipientAccountId'::text, 'recipientRole'::text, 'eventId'::text, 'eventType'::text, 'deviceId'::text, 'deviceRevision'::text, 'boundSessionId'::text, 'expiresAt'::text, 'receiptDeadline'::text]) = '{}'::jsonb AND (single_target_admission ->> 'schema'::text) = 'PUSH_SINGLE_TARGET_V1'::text AND (single_target_admission ->> 'eventType'::text) = 'MESSAGE_RECEIVED'::text AND ((single_target_admission ->> 'recipientRole'::text) = ANY (ARRAY['REQUESTER'::text, 'WORKER'::text])) AND jsonb_typeof(single_target_admission -> 'authorizationId'::text) = 'string'::text AND (single_target_admission ->> 'authorizationId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'recipientAccountId'::text) = 'string'::text AND (single_target_admission ->> 'recipientAccountId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'eventId'::text) = 'string'::text AND (single_target_admission ->> 'eventId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'deviceId'::text) = 'string'::text AND (single_target_admission ->> 'deviceId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'boundSessionId'::text) = 'string'::text AND (single_target_admission ->> 'boundSessionId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'deviceRevision'::text) = 'number'::text AND (single_target_admission ->> 'deviceRevision'::text) ~ '^[0-9]+$'::text AND jsonb_typeof(single_target_admission -> 'expiresAt'::text) = 'string'::text AND isfinite((single_target_admission ->> 'expiresAt'::text)::timestamp with time zone) AND jsonb_typeof(single_target_admission -> 'receiptDeadline'::text) = 'string'::text AND isfinite((single_target_admission ->> 'receiptDeadline'::text)::timestamp with time zone), false));

ALTER TABLE "public"."notification_push_devices" ADD CONSTRAINT "notification_push_devices_platform_check" CHECK (platform = ANY (ARRAY['IOS'::text, 'ANDROID'::text, 'WEB'::text]));

ALTER TABLE "public"."notification_push_devices" ADD CONSTRAINT "notification_push_devices_revision_check" CHECK (revision >= 0);

ALTER TABLE "public"."opportunity_deliveries" ADD CONSTRAINT "opportunity_deliveries_status_check" CHECK (status = ANY (ARRAY['READY'::text, 'SEEN'::text, 'DECLINED'::text, 'RESPONDED'::text, 'EXPIRED'::text]));

ALTER TABLE "public"."profile_availability_rules" ADD CONSTRAINT "profile_availability_rule_dates_check" CHECK (ends_on IS NULL OR ends_on >= starts_on);

ALTER TABLE "public"."profile_availability_rules" ADD CONSTRAINT "profile_availability_rule_time_check" CHECK (end_time > start_time);

ALTER TABLE "public"."profile_availability_rules" ADD CONSTRAINT "profile_availability_rule_weekdays_check" CHECK (cardinality(weekdays) >= 1 AND cardinality(weekdays) <= 7 AND weekdays <@ ARRAY[0::smallint, 1::smallint, 2::smallint, 3::smallint, 4::smallint, 5::smallint, 6::smallint]);

ALTER TABLE "public"."profile_availability_windows" ADD CONSTRAINT "profile_availability_window_range_check" CHECK (ends_at > starts_at);

ALTER TABLE "public"."profile_availability_windows" ADD CONSTRAINT "profile_availability_window_state_check" CHECK (availability_state = ANY (ARRAY['AVAILABLE'::text, 'UNAVAILABLE'::text]));

ALTER TABLE "public"."user_activity_events" ADD CONSTRAINT "user_activity_events_entity_type_check" CHECK (entity_type = ANY (ARRAY['NEED'::text, 'RESPONSE'::text, 'AGREEMENT'::text, 'CLARIFICATION'::text]));

ALTER TABLE "public"."user_activity_events" ADD CONSTRAINT "user_activity_events_event_type_check" CHECK ((event_type = ANY (ARRAY['OPPORTUNITY_AVAILABLE'::text, 'RESPONSE_RECEIVED'::text, 'RESPONSE_UPDATED'::text, 'RESPONSE_VIEWED'::text, 'RESPONSE_SHORTLISTED'::text, 'RESPONSE_SELECTED'::text, 'RESPONSE_NOT_SELECTED'::text, 'RESPONSE_STALE'::text, 'RESPONSE_WITHDRAWN'::text, 'RESPONSE_EXPIRED'::text, 'NEED_REVISED'::text, 'NEED_CANCELLED'::text, 'AGREEMENT_VERSION_CHANGED'::text, 'AGREEMENT_CHANGE_PROPOSED'::text, 'AGREEMENT_CHANGE_REJECTED'::text, 'EXECUTION_STATE_CHANGED'::text, 'COMPLETION_REQUIRED'::text, 'MESSAGE_RECEIVED'::text, 'PRIVATE_ACCESS_GRANTED'::text, 'RECOVERY_OPENED'::text, 'REVIEW_RECEIVED'::text, 'CLARIFICATION_CREATED'::text, 'CLARIFICATION_ANSWERED'::text, 'NEED_SEARCH_ENDED'::text])) OR event_type = 'AGREEMENT_CANCELLED'::text);

ALTER TABLE "public"."user_activity_events" ADD CONSTRAINT "user_activity_events_recipient_role_check" CHECK (recipient_role = ANY (ARRAY['REQUESTER'::text, 'WORKER'::text]));

ALTER TABLE "public"."user_activity_events" ADD CONSTRAINT "user_activity_events_urgency_check" CHECK (urgency = ANY (ARRAY['NORMAL'::text, 'HITNO'::text]));

ALTER TABLE "public"."worker_match_preferences" ADD CONSTRAINT "wmp_lat_chk" CHECK (approximate_lat IS NULL OR approximate_lat >= '-90'::integer::numeric AND approximate_lat <= 90::numeric);

ALTER TABLE "public"."worker_match_preferences" ADD CONSTRAINT "wmp_lng_chk" CHECK (approximate_lng IS NULL OR approximate_lng >= '-180'::integer::numeric AND approximate_lng <= 180::numeric);

ALTER TABLE "public"."worker_match_preferences" ADD CONSTRAINT "worker_match_preferences_buffer_minutes_check" CHECK (buffer_minutes >= 0 AND buffer_minutes <= 180);

ALTER TABLE "private"."account_block_commands" ADD CONSTRAINT "account_block_commands_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."account_block_commands" ADD CONSTRAINT "account_block_commands_target_account_id_fkey" FOREIGN KEY (target_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."account_blocks" ADD CONSTRAINT "account_blocks_blocked_account_id_fkey" FOREIGN KEY (blocked_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."account_blocks" ADD CONSTRAINT "account_blocks_blocker_account_id_fkey" FOREIGN KEY (blocker_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."account_closure_commands" ADD CONSTRAINT "account_closure_commands_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."account_closure_requests" ADD CONSTRAINT "account_closure_requests_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."account_lineage_events_v5" ADD CONSTRAINT "account_lineage_events_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "private"."account_lineage_v5" ADD CONSTRAINT "account_lineage_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "private"."agreement_location_commands" ADD CONSTRAINT "agreement_location_commands_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."agreement_location_commands" ADD CONSTRAINT "agreement_location_commands_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id);

ALTER TABLE "private"."agreement_location_points" ADD CONSTRAINT "agreement_location_points_actor_account_id_client_request__fkey" FOREIGN KEY (actor_account_id, client_request_id) REFERENCES private.agreement_location_commands(actor_account_id, client_request_id);

ALTER TABLE "private"."agreement_media_snapshots_v5" ADD CONSTRAINT "agreement_media_snapshots_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."agreement_media_snapshots_v5" ADD CONSTRAINT "agreement_media_snapshots_v5_agreement_id_agreement_versio_fkey" FOREIGN KEY (agreement_id, agreement_version) REFERENCES public.agreement_versions(agreement_id, version) ON DELETE RESTRICT;

ALTER TABLE "private"."agreement_media_snapshots_v5" ADD CONSTRAINT "agreement_media_snapshots_v5_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id);

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ADD CONSTRAINT "agreement_mutual_cancellations_v1_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE CASCADE;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ADD CONSTRAINT "agreement_mutual_cancellations_v1_message_id_fkey" FOREIGN KEY (message_id) REFERENCES public.agreement_messages(id) ON DELETE SET NULL;

ALTER TABLE "private"."agreement_personal_periods" ADD CONSTRAINT "agreement_personal_periods_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE CASCADE;

ALTER TABLE "private"."agreement_review_comments_v1" ADD CONSTRAINT "agreement_review_comments_v1_author_fkey" FOREIGN KEY (author_account_id) REFERENCES public.app_accounts(id) ON DELETE RESTRICT;

ALTER TABLE "private"."agreement_review_comments_v1" ADD CONSTRAINT "agreement_review_comments_v1_review_fkey" FOREIGN KEY (review_id) REFERENCES private.agreement_reviews(id) ON DELETE RESTRICT;

ALTER TABLE "private"."agreement_review_comments_v1" ADD CONSTRAINT "agreement_review_comments_v1_target_fkey" FOREIGN KEY (target_account_id) REFERENCES public.app_accounts(id) ON DELETE RESTRICT;

ALTER TABLE "private"."agreement_reviews" ADD CONSTRAINT "agreement_reviews_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE RESTRICT;

ALTER TABLE "private"."agreement_reviews" ADD CONSTRAINT "agreement_reviews_reviewer_account_id_fkey" FOREIGN KEY (reviewer_account_id) REFERENCES public.app_accounts(id) ON DELETE RESTRICT;

ALTER TABLE "private"."agreement_reviews" ADD CONSTRAINT "agreement_reviews_target_account_id_fkey" FOREIGN KEY (target_account_id) REFERENCES public.app_accounts(id) ON DELETE RESTRICT;

ALTER TABLE "private"."ai_task_review_commands" ADD CONSTRAINT "ai_task_review_commands_review_id_fkey" FOREIGN KEY (review_id) REFERENCES private.ai_task_reviews(id);

ALTER TABLE "private"."ai_task_review_pre_evaluations" ADD CONSTRAINT "ai_task_review_pre_evaluations_review_id_fkey" FOREIGN KEY (review_id) REFERENCES private.ai_task_reviews(id) ON DELETE CASCADE;

ALTER TABLE "private"."ai_test_usage_v5" ADD CONSTRAINT "ai_test_usage_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "private"."closure_actions_v5" ADD CONSTRAINT "closure_actions_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."closure_actions_v5" ADD CONSTRAINT "closure_actions_v5_generation_fkey" FOREIGN KEY (generation) REFERENCES private.closure_executions_v5(generation);

ALTER TABLE "private"."closure_executions_v5" ADD CONSTRAINT "closure_executions_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."closure_executions_v5" ADD CONSTRAINT "closure_executions_v5_policy_id_fkey" FOREIGN KEY (policy_id) REFERENCES private.retention_policy_sets(id);

ALTER TABLE "private"."closure_executions_v5" ADD CONSTRAINT "closure_executions_v5_request_id_fkey" FOREIGN KEY (request_id) REFERENCES private.account_closure_requests(id);

ALTER TABLE "private"."closure_redaction_steps_v5" ADD CONSTRAINT "closure_redaction_steps_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."closure_redaction_steps_v5" ADD CONSTRAINT "closure_redaction_steps_v5_action_id_fkey" FOREIGN KEY (action_id) REFERENCES private.closure_actions_v5(id);

ALTER TABLE "private"."closure_scope_sources_v5" ADD CONSTRAINT "closure_scope_sources_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."closure_scope_sources_v5" ADD CONSTRAINT "closure_scope_sources_v5_generation_fkey" FOREIGN KEY (generation) REFERENCES private.closure_executions_v5(generation);

ALTER TABLE "private"."closure_start_commands_v5" ADD CONSTRAINT "closure_start_commands_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE RESTRICT;

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_beneficiary_account_id_fkey" FOREIGN KEY (beneficiary_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_policy_fkey" FOREIGN KEY (policy_key, policy_version) REFERENCES private.connection_policy_versions(policy_key, version) ON DELETE RESTRICT;

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_requester_account_id_fkey" FOREIGN KEY (requester_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_response_version_fkey" FOREIGN KEY (response_id, response_version) REFERENCES public.marketplace_response_versions(response_id, version) ON DELETE RESTRICT;

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_selection_id_fkey" FOREIGN KEY (selection_id) REFERENCES public.need_selections(id) ON DELETE RESTRICT;

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_worker_account_id_fkey" FOREIGN KEY (worker_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."connection_activations" ADD CONSTRAINT "connection_activations_worker_profile_id_fkey" FOREIGN KEY (worker_profile_id) REFERENCES public.app_profiles(id) ON DELETE RESTRICT;

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id) ON DELETE RESTRICT;

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_policy_id_fkey" FOREIGN KEY (policy_id) REFERENCES private.retention_policy_sets(id) ON DELETE RESTRICT;

ALTER TABLE "private"."data_export_artifacts" ADD CONSTRAINT "data_export_artifacts_receipt_id_fkey" FOREIGN KEY (receipt_id) REFERENCES public.data_export_requests(id) ON DELETE RESTRICT;

ALTER TABLE "private"."dispatch_schedule" ADD CONSTRAINT "dispatch_schedule_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE CASCADE;

ALTER TABLE "private"."group_conversations_v5" ADD CONSTRAINT "group_conversations_v5_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id);

ALTER TABLE "private"."group_conversations_v5" ADD CONSTRAINT "group_conversations_v5_requester_account_id_fkey" FOREIGN KEY (requester_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."group_memberships_v5" ADD CONSTRAINT "group_memberships_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."group_memberships_v5" ADD CONSTRAINT "group_memberships_v5_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id);

ALTER TABLE "private"."group_memberships_v5" ADD CONSTRAINT "group_memberships_v5_group_id_fkey" FOREIGN KEY (group_id) REFERENCES private.group_conversations_v5(id);

ALTER TABLE "private"."group_memberships_v5" ADD CONSTRAINT "group_memberships_v5_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES public.app_profiles(id);

ALTER TABLE "private"."group_message_visibility_v5" ADD CONSTRAINT "group_message_visibility_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."group_message_visibility_v5" ADD CONSTRAINT "group_message_visibility_v5_message_id_fkey" FOREIGN KEY (message_id) REFERENCES private.group_messages_v5(id) ON DELETE CASCADE;

ALTER TABLE "private"."group_messages_v5" ADD CONSTRAINT "group_messages_v5_group_id_fkey" FOREIGN KEY (group_id) REFERENCES private.group_conversations_v5(id);

ALTER TABLE "private"."group_messages_v5" ADD CONSTRAINT "group_messages_v5_sender_account_id_fkey" FOREIGN KEY (sender_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."media_evidence_gaps_v5" ADD CONSTRAINT "media_evidence_gaps_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."media_evidence_gaps_v5" ADD CONSTRAINT "media_evidence_gaps_v5_source_id_fkey" FOREIGN KEY (source_id) REFERENCES private.safety_reports(id) ON DELETE RESTRICT;

ALTER TABLE "private"."media_evidence_refs_v5" ADD CONSTRAINT "media_evidence_refs_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."need_draft_save_commands" ADD CONSTRAINT "need_draft_save_commands_account_id_fkey" FOREIGN KEY (account_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "private"."need_draft_save_commands" ADD CONSTRAINT "need_draft_save_commands_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES public.ai_conversations(id) ON DELETE CASCADE;

ALTER TABLE "private"."need_draft_save_commands" ADD CONSTRAINT "need_draft_save_commands_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE CASCADE;

ALTER TABLE "private"."need_draft_save_commands" ADD CONSTRAINT "need_draft_save_commands_requester_profile_id_fkey" FOREIGN KEY (requester_profile_id) REFERENCES public.app_profiles(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_edit_commands" ADD CONSTRAINT "need_edit_commands_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_edit_commands" ADD CONSTRAINT "need_edit_commands_requester_account_id_fkey" FOREIGN KEY (requester_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_edit_commands" ADD CONSTRAINT "need_edit_commands_revision_event_id_fkey" FOREIGN KEY (revision_event_id) REFERENCES private.need_revision_events(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_publication_decisions" ADD CONSTRAINT "need_publication_decisions_policy_bundle_id_fkey" FOREIGN KEY (policy_bundle_id) REFERENCES private.publication_policy_bundles(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_decision_id_fkey" FOREIGN KEY (decision_id) REFERENCES private.need_publication_decisions(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_decision_sequence_fkey" FOREIGN KEY (decision_sequence) REFERENCES private.need_publication_decisions(decision_sequence) ON DELETE RESTRICT;

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_policy_bundle_id_fkey" FOREIGN KEY (policy_bundle_id) REFERENCES private.publication_policy_bundles(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_publish_commands" ADD CONSTRAINT "need_publish_commands_requester_account_id_fkey" FOREIGN KEY (requester_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_revision_events" ADD CONSTRAINT "need_revision_events_created_by_account_id_fkey" FOREIGN KEY (created_by_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."need_revision_events" ADD CONSTRAINT "need_revision_events_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."preselection_qa_answer_versions" ADD CONSTRAINT "preselection_qa_answer_versions_question_id_fkey" FOREIGN KEY (question_id) REFERENCES private.preselection_qa_questions(id) ON DELETE RESTRICT;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ADD CONSTRAINT "preselection_qa_materiality_decisions_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."preselection_qa_materiality_decisions" ADD CONSTRAINT "preselection_qa_materiality_decisions_question_id_fkey" FOREIGN KEY (question_id) REFERENCES private.preselection_qa_questions(id) ON DELETE RESTRICT;

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_policy_bundle_id_fkey" FOREIGN KEY (policy_bundle_id) REFERENCES private.publication_policy_bundles(id) ON DELETE RESTRICT;

ALTER TABLE "private"."preselection_qa_policy_decisions" ADD CONSTRAINT "preselection_qa_policy_decisions_question_id_fkey" FOREIGN KEY (question_id) REFERENCES private.preselection_qa_questions(id) ON DELETE RESTRICT;

ALTER TABLE "private"."preselection_qa_questions" ADD CONSTRAINT "preselection_qa_questions_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_map_entries_map_id_fkey" FOREIGN KEY (map_id) REFERENCES private.processor_map_sets(id) ON DELETE RESTRICT;

ALTER TABLE "private"."processor_map_entries" ADD CONSTRAINT "processor_map_entries_provider_code_fkey" FOREIGN KEY (provider_code) REFERENCES private.processor_provider_inventory(code) ON DELETE RESTRICT;

ALTER TABLE "private"."provider_capacity_declarations_v1" ADD CONSTRAINT "provider_capacity_declarations_v1_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."publication_policy_rule_refs" ADD CONSTRAINT "publication_policy_rule_refs_bundle_id_fkey" FOREIGN KEY (bundle_id) REFERENCES private.publication_policy_bundles(id) ON DELETE RESTRICT;

ALTER TABLE "private"."remaining_search_close_commands" ADD CONSTRAINT "remaining_search_close_commands_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."remaining_search_close_commands" ADD CONSTRAINT "remaining_search_close_commands_requester_account_id_fkey" FOREIGN KEY (requester_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."requester_identity_commands" ADD CONSTRAINT "requester_identity_commands_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."requester_identity_commands" ADD CONSTRAINT "requester_identity_commands_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES public.app_profiles(id);

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapshot_response_id_response_version_fkey" FOREIGN KEY (response_id, response_version) REFERENCES public.marketplace_response_versions(response_id, version) ON DELETE CASCADE;

ALTER TABLE "private"."response_application_snapshots" ADD CONSTRAINT "response_application_snapshots_worker_profile_id_fkey" FOREIGN KEY (worker_profile_id) REFERENCES public.app_profiles(id) ON DELETE RESTRICT;

ALTER TABLE "private"."response_revision_resolution_commands" ADD CONSTRAINT "response_revision_resolution_commands_response_id_fkey" FOREIGN KEY (response_id) REFERENCES public.marketplace_responses(id) ON DELETE RESTRICT;

ALTER TABLE "private"."response_revision_resolution_commands" ADD CONSTRAINT "response_revision_resolution_commands_worker_account_id_fkey" FOREIGN KEY (worker_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."response_submit_commands" ADD CONSTRAINT "response_submit_commands_response_id_response_version_fkey" FOREIGN KEY (response_id, response_version) REFERENCES public.marketplace_response_versions(response_id, version) ON DELETE CASCADE;

ALTER TABLE "private"."response_withdraw_commands" ADD CONSTRAINT "response_withdraw_commands_response_id_response_version_fkey" FOREIGN KEY (response_id, response_version) REFERENCES public.marketplace_response_versions(response_id, version) ON DELETE CASCADE;

ALTER TABLE "private"."retention_holds" ADD CONSTRAINT "retention_holds_account_id_fkey" FOREIGN KEY (account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."retention_jobs" ADD CONSTRAINT "retention_jobs_account_id_fkey" FOREIGN KEY (account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."retention_jobs" ADD CONSTRAINT "retention_jobs_policy_id_fkey" FOREIGN KEY (policy_id) REFERENCES private.retention_policy_sets(id) ON DELETE RESTRICT;

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_policy_rules_data_class_fkey" FOREIGN KEY (data_class) REFERENCES private.retention_data_classes(code) ON DELETE RESTRICT;

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_policy_rules_policy_id_fkey" FOREIGN KEY (policy_id) REFERENCES private.retention_policy_sets(id) ON DELETE RESTRICT;

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id);

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id);

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_reporter_account_id_fkey" FOREIGN KEY (reporter_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."safety_reports" ADD CONSTRAINT "safety_reports_target_account_id_fkey" FOREIGN KEY (target_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE RESTRICT;

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_requester_account_id_fkey" FOREIGN KEY (requester_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_response_version_fkey" FOREIGN KEY (response_id, response_version) REFERENCES public.marketplace_response_versions(response_id, version) ON DELETE RESTRICT;

ALTER TABLE "private"."selection_commands" ADD CONSTRAINT "selection_commands_selection_id_fkey" FOREIGN KEY (selection_id) REFERENCES public.need_selections(id) ON DELETE RESTRICT;

ALTER TABLE "private"."support_appeals_v5" ADD CONSTRAINT "support_appeals_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."support_appeals_v5" ADD CONSTRAINT "support_appeals_v5_case_id_fkey" FOREIGN KEY (case_id) REFERENCES private.support_cases_v5(id);

ALTER TABLE "private"."support_appeals_v5" ADD CONSTRAINT "support_appeals_v5_decision_id_fkey" FOREIGN KEY (decision_id) REFERENCES private.support_decisions_v5(id);

ALTER TABLE "private"."support_appeals_v5" ADD CONSTRAINT "support_appeals_v5_decision_result_id_fkey" FOREIGN KEY (decision_result_id) REFERENCES private.support_decisions_v5(id);

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."support_cases_v5" ADD CONSTRAINT "support_cases_v5_safety_report_id_fkey" FOREIGN KEY (safety_report_id) REFERENCES private.safety_reports(id);

ALTER TABLE "private"."support_commands_v5" ADD CONSTRAINT "support_commands_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."support_commands_v5" ADD CONSTRAINT "support_commands_v5_case_id_fkey" FOREIGN KEY (case_id) REFERENCES private.support_cases_v5(id);

ALTER TABLE "private"."support_decisions_v5" ADD CONSTRAINT "support_decisions_v5_case_id_fkey" FOREIGN KEY (case_id) REFERENCES private.support_cases_v5(id);

ALTER TABLE "private"."support_decisions_v5" ADD CONSTRAINT "support_decisions_v5_operator_account_id_fkey" FOREIGN KEY (operator_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."support_decisions_v5" ADD CONSTRAINT "support_decisions_v5_prior_decision_id_fkey" FOREIGN KEY (prior_decision_id) REFERENCES private.support_decisions_v5(id);

ALTER TABLE "private"."support_events_v5" ADD CONSTRAINT "support_events_v5_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."support_events_v5" ADD CONSTRAINT "support_events_v5_case_id_fkey" FOREIGN KEY (case_id) REFERENCES private.support_cases_v5(id);

ALTER TABLE "private"."support_evidence_v5" ADD CONSTRAINT "support_evidence_v5_case_id_fkey" FOREIGN KEY (case_id) REFERENCES private.support_cases_v5(id);

ALTER TABLE "private"."support_evidence_v5" ADD CONSTRAINT "support_evidence_v5_event_id_fkey" FOREIGN KEY (event_id) REFERENCES private.support_events_v5(id);

ALTER TABLE "private"."support_evidence_v5" ADD CONSTRAINT "support_evidence_v5_submitted_by_account_id_fkey" FOREIGN KEY (submitted_by_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."support_grant_commands_v5" ADD CONSTRAINT "support_grant_commands_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."support_operator_audit_v5" ADD CONSTRAINT "support_operator_audit_v5_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."support_operator_grants_v5" ADD CONSTRAINT "support_operator_grants_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."support_read_markers_v5" ADD CONSTRAINT "support_read_markers_v5_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id);

ALTER TABLE "private"."support_read_markers_v5" ADD CONSTRAINT "support_read_markers_v5_case_id_fkey" FOREIGN KEY (case_id) REFERENCES private.support_cases_v5(id);

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ADD CONSTRAINT "taxonomy_confirmed_worker_mod_worker_account_id_category_i_fkey" FOREIGN KEY (worker_account_id, category_id) REFERENCES private.work_taxonomy_worker_capabilities(worker_account_id, category_id) ON DELETE RESTRICT;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ADD CONSTRAINT "taxonomy_confirmed_worker_mode_category_id_execution_scope_fkey" FOREIGN KEY (category_id, execution_scope) REFERENCES private.work_taxonomy_category_modes(category_id, execution_scope) ON DELETE RESTRICT;

ALTER TABLE "private"."work_taxonomy_aliases" ADD CONSTRAINT "work_taxonomy_aliases_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id) ON DELETE RESTRICT;

ALTER TABLE "private"."work_taxonomy_audit" ADD CONSTRAINT "work_taxonomy_audit_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id);

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_parent_id_fkey" FOREIGN KEY (parent_id) REFERENCES private.work_taxonomy_categories(id) ON DELETE RESTRICT;

ALTER TABLE "private"."work_taxonomy_categories" ADD CONSTRAINT "work_taxonomy_categories_superseded_by_fkey" FOREIGN KEY (superseded_by) REFERENCES private.work_taxonomy_categories(id);

ALTER TABLE "private"."work_taxonomy_category_modes" ADD CONSTRAINT "work_taxonomy_category_modes_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id) ON DELETE RESTRICT;

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ADD CONSTRAINT "work_taxonomy_legacy_kind_map_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id) ON DELETE RESTRICT;

ALTER TABLE "private"."work_taxonomy_need_skills" ADD CONSTRAINT "work_taxonomy_need_skills_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id);

ALTER TABLE "private"."work_taxonomy_need_skills" ADD CONSTRAINT "work_taxonomy_need_skills_need_id_need_revision_fkey" FOREIGN KEY (need_id, need_revision) REFERENCES private.work_taxonomy_need_snapshots(need_id, need_revision) ON DELETE RESTRICT;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ADD CONSTRAINT "work_taxonomy_need_snapshots_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id);

ALTER TABLE "private"."work_taxonomy_need_snapshots" ADD CONSTRAINT "work_taxonomy_need_snapshots_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "private"."work_taxonomy_related_acceptances" ADD CONSTRAINT "work_taxonomy_related_accepta_worker_account_id_source_cat_fkey" FOREIGN KEY (worker_account_id, source_category_id) REFERENCES private.work_taxonomy_worker_capabilities(worker_account_id, category_id);

ALTER TABLE "private"."work_taxonomy_related_acceptances" ADD CONSTRAINT "work_taxonomy_related_acceptances_target_category_id_fkey" FOREIGN KEY (target_category_id) REFERENCES private.work_taxonomy_categories(id);

ALTER TABLE "private"."work_taxonomy_relations" ADD CONSTRAINT "work_taxonomy_relations_source_id_fkey" FOREIGN KEY (source_id) REFERENCES private.work_taxonomy_categories(id);

ALTER TABLE "private"."work_taxonomy_relations" ADD CONSTRAINT "work_taxonomy_relations_target_id_fkey" FOREIGN KEY (target_id) REFERENCES private.work_taxonomy_categories(id);

ALTER TABLE "private"."work_taxonomy_service_meanings" ADD CONSTRAINT "work_taxonomy_service_meanings_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id);

ALTER TABLE "private"."work_taxonomy_service_scopes" ADD CONSTRAINT "work_taxonomy_service_scopes_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_service_meanings(category_id);

ALTER TABLE "private"."work_taxonomy_service_verbs" ADD CONSTRAINT "work_taxonomy_service_verbs_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_service_meanings(category_id);

ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_child_category_id_fkey" FOREIGN KEY (child_category_id) REFERENCES private.work_taxonomy_categories(id) ON DELETE RESTRICT;

ALTER TABLE "private"."work_taxonomy_standard_coverage" ADD CONSTRAINT "work_taxonomy_standard_coverage_parent_category_id_fkey" FOREIGN KEY (parent_category_id) REFERENCES private.work_taxonomy_categories(id) ON DELETE RESTRICT;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ADD CONSTRAINT "work_taxonomy_worker_capabilities_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id);

ALTER TABLE "private"."worker_ai_saves" ADD CONSTRAINT "worker_ai_saves_review_id_fkey" FOREIGN KEY (review_id) REFERENCES private.worker_ai_reviews(id);

ALTER TABLE "private"."worker_ai_turns" ADD CONSTRAINT "worker_ai_turns_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES private.worker_ai_sessions(conversation_id);

ALTER TABLE "private"."worker_calendar_events" ADD CONSTRAINT "worker_calendar_events_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE CASCADE;

ALTER TABLE "private"."worker_calendar_events" ADD CONSTRAINT "worker_calendar_events_worker_account_id_fkey" FOREIGN KEY (worker_account_id) REFERENCES public.app_accounts(id) ON DELETE CASCADE;

ALTER TABLE "private"."worker_calendar_events" ADD CONSTRAINT "worker_calendar_events_worker_profile_id_fkey" FOREIGN KEY (worker_profile_id) REFERENCES public.app_profiles(id) ON DELETE CASCADE;

ALTER TABLE "private"."worker_calendar_serialization" ADD CONSTRAINT "worker_calendar_serialization_worker_profile_id_fkey" FOREIGN KEY (worker_profile_id) REFERENCES public.app_profiles(id) ON DELETE CASCADE;

ALTER TABLE "private"."worker_execution_mode_choices" ADD CONSTRAINT "worker_execution_mode_choices_worker_account_id_fkey" FOREIGN KEY (worker_account_id) REFERENCES public.app_accounts(id) ON DELETE CASCADE;

ALTER TABLE "private"."worker_execution_mode_choices" ADD CONSTRAINT "worker_execution_mode_choices_worker_profile_id_fkey" FOREIGN KEY (worker_profile_id) REFERENCES public.app_profiles(id) ON DELETE CASCADE;

ALTER TABLE "public"."access_grants" ADD CONSTRAINT "access_grants_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE CASCADE;

ALTER TABLE "public"."access_grants" ADD CONSTRAINT "access_grants_granted_by_account_id_fkey" FOREIGN KEY (granted_by_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."access_grants" ADD CONSTRAINT "access_grants_granted_to_account_id_fkey" FOREIGN KEY (granted_to_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."account_legal_acceptance_events" ADD CONSTRAINT "account_legal_acceptance_events_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id) ON DELETE RESTRICT;

ALTER TABLE "public"."account_legal_acceptance_events" ADD CONSTRAINT "account_legal_acceptance_events_privacy_document_id_fkey" FOREIGN KEY (privacy_document_id) REFERENCES private.legal_document_versions(id) ON DELETE RESTRICT;

ALTER TABLE "public"."account_legal_acceptance_events" ADD CONSTRAINT "account_legal_acceptance_events_terms_document_id_fkey" FOREIGN KEY (terms_document_id) REFERENCES private.legal_document_versions(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreement_change_proposals" ADD CONSTRAINT "agreement_change_proposals_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE CASCADE;

ALTER TABLE "public"."agreement_change_proposals" ADD CONSTRAINT "agreement_change_proposals_proposed_by_account_id_fkey" FOREIGN KEY (proposed_by_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreement_change_proposals" ADD CONSTRAINT "agreement_change_proposals_responded_by_account_id_fkey" FOREIGN KEY (responded_by_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreement_execution" ADD CONSTRAINT "agreement_execution_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE CASCADE;

ALTER TABLE "public"."agreement_execution" ADD CONSTRAINT "agreement_execution_problem_opened_by_fkey" FOREIGN KEY (problem_opened_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "public"."agreement_invalidations_v1" ADD CONSTRAINT "agreement_invalidations_v1_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE CASCADE;

ALTER TABLE "public"."agreement_messages" ADD CONSTRAINT "agreement_messages_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE CASCADE;

ALTER TABLE "public"."agreement_messages" ADD CONSTRAINT "agreement_messages_sender_account_id_fkey" FOREIGN KEY (sender_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreement_versions" ADD CONSTRAINT "agreement_versions_agreement_id_fkey" FOREIGN KEY (agreement_id) REFERENCES public.agreements(id) ON DELETE CASCADE;

ALTER TABLE "public"."agreement_versions" ADD CONSTRAINT "agreement_versions_created_by_account_id_fkey" FOREIGN KEY (created_by_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_requester_account_id_fkey" FOREIGN KEY (requester_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_requester_profile_id_fkey" FOREIGN KEY (requester_profile_id) REFERENCES public.app_profiles(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_selected_response_id_fkey" FOREIGN KEY (selected_response_id) REFERENCES public.marketplace_responses(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_selection_id_fkey" FOREIGN KEY (selection_id) REFERENCES public.need_selections(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_worker_account_id_fkey" FOREIGN KEY (worker_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agreements" ADD CONSTRAINT "agreements_worker_profile_id_fkey" FOREIGN KEY (worker_profile_id) REFERENCES public.app_profiles(id) ON DELETE RESTRICT;

ALTER TABLE "public"."ai_action_proposals" ADD CONSTRAINT "ai_action_proposals_account_id_fkey" FOREIGN KEY (account_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."ai_action_proposals" ADD CONSTRAINT "ai_action_proposals_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES public.ai_conversations(id) ON DELETE CASCADE;

ALTER TABLE "public"."ai_conversations" ADD CONSTRAINT "ai_conversations_account_id_fkey" FOREIGN KEY (account_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."ai_conversations" ADD CONSTRAINT "ai_conversations_bound_need_id_fkey" FOREIGN KEY (bound_need_id) REFERENCES public.needs(id) ON DELETE SET NULL;

ALTER TABLE "public"."ai_messages" ADD CONSTRAINT "ai_messages_account_id_fkey" FOREIGN KEY (account_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."ai_messages" ADD CONSTRAINT "ai_messages_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES public.ai_conversations(id) ON DELETE CASCADE;

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_account_id_fkey" FOREIGN KEY (account_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_confirmed_by_user_id_fkey" FOREIGN KEY (confirmed_by_user_id) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES public.ai_conversations(id) ON DELETE CASCADE;

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_subject_need_id_fkey" FOREIGN KEY (subject_need_id) REFERENCES public.needs(id) ON DELETE CASCADE;

ALTER TABLE "public"."ai_structured_facts" ADD CONSTRAINT "ai_structured_facts_superseded_by_fkey" FOREIGN KEY (superseded_by) REFERENCES public.ai_structured_facts(id) ON DELETE SET NULL;

ALTER TABLE "public"."app_accounts" ADD CONSTRAINT "app_accounts_id_fkey" FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."app_profiles" ADD CONSTRAINT "app_profiles_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id) ON DELETE CASCADE;

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_requests_account_id_fkey" FOREIGN KEY (account_id) REFERENCES public.app_accounts(id) ON DELETE RESTRICT;

ALTER TABLE "public"."data_export_requests" ADD CONSTRAINT "data_export_requests_active_export_attempt_id_fkey" FOREIGN KEY (active_export_attempt_id) REFERENCES private.data_export_artifacts(id) ON DELETE RESTRICT;

ALTER TABLE "public"."dispatch_rounds" ADD CONSTRAINT "dispatch_rounds_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE CASCADE;

ALTER TABLE "public"."marketplace_response_versions" ADD CONSTRAINT "marketplace_response_versions_response_id_fkey" FOREIGN KEY (response_id) REFERENCES public.marketplace_responses(id) ON DELETE CASCADE;

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE CASCADE;

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_worker_account_id_fkey" FOREIGN KEY (worker_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."marketplace_responses" ADD CONSTRAINT "marketplace_responses_worker_profile_id_fkey" FOREIGN KEY (worker_profile_id) REFERENCES public.app_profiles(id) ON DELETE RESTRICT;

ALTER TABLE "public"."need_geography" ADD CONSTRAINT "need_geography_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE CASCADE;

ALTER TABLE "public"."need_requirement_details" ADD CONSTRAINT "need_requirement_details_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE CASCADE;

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE CASCADE;

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_response_id_fkey" FOREIGN KEY (response_id) REFERENCES public.marketplace_responses(id) ON DELETE RESTRICT;

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_selected_by_account_id_fkey" FOREIGN KEY (selected_by_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_worker_account_id_fkey" FOREIGN KEY (worker_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."need_selections" ADD CONSTRAINT "need_selections_worker_profile_id_fkey" FOREIGN KEY (worker_profile_id) REFERENCES public.app_profiles(id) ON DELETE RESTRICT;

ALTER TABLE "public"."need_sensitive" ADD CONSTRAINT "need_sensitive_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE CASCADE;

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_category_id_fkey" FOREIGN KEY (category_id) REFERENCES private.work_taxonomy_categories(id);

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_remaining_search_closed_by_account_id_fkey" FOREIGN KEY (remaining_search_closed_by_account_id) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_requester_account_id_fkey" FOREIGN KEY (requester_account_id) REFERENCES auth.users(id) ON DELETE RESTRICT;

ALTER TABLE "public"."needs" ADD CONSTRAINT "needs_requester_profile_id_fkey" FOREIGN KEY (requester_profile_id) REFERENCES public.app_profiles(id) ON DELETE RESTRICT;

ALTER TABLE "public"."notification_deliveries" ADD CONSTRAINT "notification_deliveries_event_id_fkey" FOREIGN KEY (event_id) REFERENCES public.user_activity_events(id) ON DELETE CASCADE;

ALTER TABLE "public"."notification_deliveries" ADD CONSTRAINT "notification_deliveries_recipient_user_id_fkey" FOREIGN KEY (recipient_user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."notification_preferences" ADD CONSTRAINT "notification_preferences_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "notification_push_attempts_delivery_id_fkey" FOREIGN KEY (delivery_id) REFERENCES public.notification_deliveries(id) ON DELETE CASCADE;

ALTER TABLE "public"."notification_push_attempts" ADD CONSTRAINT "notification_push_attempts_device_id_fkey" FOREIGN KEY (device_id) REFERENCES public.notification_push_devices(id) ON DELETE SET NULL;

ALTER TABLE "public"."notification_push_devices" ADD CONSTRAINT "notification_push_devices_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."opportunity_deliveries" ADD CONSTRAINT "opportunity_deliveries_dispatch_round_id_fkey" FOREIGN KEY (dispatch_round_id) REFERENCES public.dispatch_rounds(id) ON DELETE SET NULL;

ALTER TABLE "public"."opportunity_deliveries" ADD CONSTRAINT "opportunity_deliveries_need_id_fkey" FOREIGN KEY (need_id) REFERENCES public.needs(id) ON DELETE CASCADE;

ALTER TABLE "public"."opportunity_deliveries" ADD CONSTRAINT "opportunity_deliveries_worker_account_id_fkey" FOREIGN KEY (worker_account_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."opportunity_deliveries" ADD CONSTRAINT "opportunity_deliveries_worker_profile_id_fkey" FOREIGN KEY (worker_profile_id) REFERENCES public.app_profiles(id) ON DELETE CASCADE;

ALTER TABLE "public"."profile_availability_rules" ADD CONSTRAINT "profile_availability_rules_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES public.app_profiles(id) ON DELETE CASCADE;

ALTER TABLE "public"."profile_availability_windows" ADD CONSTRAINT "profile_availability_windows_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES public.app_profiles(id) ON DELETE CASCADE;

ALTER TABLE "public"."user_activity_events" ADD CONSTRAINT "user_activity_events_recipient_user_id_fkey" FOREIGN KEY (recipient_user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."worker_match_preferences" ADD CONSTRAINT "worker_match_preferences_worker_account_id_fkey" FOREIGN KEY (worker_account_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."worker_match_preferences" ADD CONSTRAINT "worker_match_preferences_worker_profile_id_fkey" FOREIGN KEY (worker_profile_id) REFERENCES public.app_profiles(id) ON DELETE CASCADE;

CREATE INDEX account_blocks_blocked_active_idx ON private.account_blocks USING btree (blocked_account_id, blocker_account_id) WHERE active;

CREATE INDEX account_lineage_events_v5_account_idx ON private.account_lineage_events_v5 USING btree (account_id, recorded_at DESC);

CREATE INDEX agreement_location_context_idx ON private.agreement_location_commands USING btree (agreement_id, agreement_version, kind, created_at DESC) WHERE (state = 'COMMITTED'::text);

CREATE INDEX agreement_mutual_cancellations_v1_latest ON private.agreement_mutual_cancellations_v1 USING btree (agreement_id, created_at DESC);

CREATE UNIQUE INDEX agreement_mutual_cancellations_v1_one_open ON private.agreement_mutual_cancellations_v1 USING btree (agreement_id) WHERE (status = 'PENDING'::text);

CREATE INDEX agreement_personal_periods_account_time ON private.agreement_personal_periods USING btree (account_id, starts_at, ends_at);

CREATE INDEX agreement_photo_owner_v5 ON private.agreement_photo_uploads_v5 USING btree (account_id, agreement_id, created_at DESC);

CREATE INDEX agreement_photo_rate_v5 ON private.agreement_photo_uploads_v5 USING btree (account_id, admitted_at) WHERE (admitted_at IS NOT NULL);

CREATE INDEX agreement_review_comments_v1_author_idx ON private.agreement_review_comments_v1 USING btree (author_account_id);

CREATE INDEX agreement_review_comments_v1_target_idx ON private.agreement_review_comments_v1 USING btree (target_account_id, created_at DESC, review_id DESC) WHERE (hidden_at IS NULL);

CREATE INDEX agreement_reviews_target_rating_idx ON private.agreement_reviews USING btree (target_account_id) INCLUDE (rating);

CREATE INDEX agreement_voice_owner_v1 ON private.agreement_voice_uploads_v1 USING btree (account_id, agreement_id, created_at DESC);

CREATE INDEX agreement_voice_rate_v1 ON private.agreement_voice_uploads_v1 USING btree (account_id, admitted_at) WHERE (admitted_at IS NOT NULL);

CREATE INDEX ai_need_turn_commands_conversation_idx ON private.ai_need_turn_commands USING btree (conversation_id, state, lease_expires_at);

CREATE INDEX ai_task_reviews_owned_latest ON private.ai_task_reviews USING btree (account_id, conversation_id, created_at DESC, id);

CREATE INDEX ai_test_usage_v5_account_idx ON private.ai_test_usage_v5 USING btree (account_id, recorded_at DESC);

CREATE INDEX classification_turn_hints_open_idx ON private.classification_turn_hints USING btree (conversation_id, created_at DESC) WHERE (consumed_at IS NULL);

CREATE INDEX classification_turn_hints_revision_open_idx ON private.classification_turn_hints USING btree (conversation_id, draft_revision, created_at DESC) WHERE (consumed_at IS NULL);

CREATE INDEX closure_actions_pending_v5 ON private.closure_actions_v5 USING btree (generation, state, kind, id);

CREATE UNIQUE INDEX closure_one_auth_v5 ON private.closure_actions_v5 USING btree (generation) WHERE (kind = 'AUTH_IDENTITY_ERASE'::text);

CREATE UNIQUE INDEX closure_one_redaction146 ON private.closure_actions_v5 USING btree (generation) WHERE (kind = 'RELATIONAL_REDACT'::text);

CREATE INDEX export_artifact_cleanup_idx ON private.data_export_artifacts USING btree (COALESCE(cleanup_next_at, cleanup_not_before), id);

CREATE INDEX dispatch_schedule_due_idx ON private.dispatch_schedule USING btree (next_run_at, locked_until);

CREATE INDEX group_memberships_account_v5 ON private.group_memberships_v5 USING btree (account_id, group_id);

CREATE INDEX group_memberships_active_v5 ON private.group_memberships_v5 USING btree (group_id, account_id) WHERE (ended_sequence IS NULL);

CREATE INDEX group_visibility_account_v5 ON private.group_message_visibility_v5 USING btree (account_id, message_id);

CREATE INDEX group_visibility_unread_v5 ON private.group_message_visibility_v5 USING btree (account_id, message_id) WHERE (read_at IS NULL);

CREATE UNIQUE INDEX legal_document_kind_version_uq ON private.legal_document_versions USING btree (document_kind, version_label);

CREATE UNIQUE INDEX legal_document_one_active_kind_uq ON private.legal_document_versions USING btree (document_kind) WHERE is_active;

CREATE INDEX marketplace_audit_actor_idx ON private.marketplace_audit_log USING btree (actor_user_id, created_at DESC) WHERE (actor_user_id IS NOT NULL);

CREATE INDEX marketplace_audit_entity_idx ON private.marketplace_audit_log USING btree (entity_type, entity_id, created_at DESC);

CREATE INDEX media_evidence_owner_v5 ON private.media_evidence_refs_v5 USING btree (account_id, asset_id);

CREATE INDEX need_publication_decisions_exact_lookup ON private.need_publication_decisions USING btree (need_id, need_revision, canonical_fingerprint, policy_bundle_id, decision_sequence DESC);

CREATE INDEX need_publish_commands_need_idx ON private.need_publish_commands USING btree (need_id, expected_revision, created_at DESC);

CREATE INDEX need_revision_events_need_idx ON private.need_revision_events USING btree (need_id, to_revision DESC);

CREATE INDEX owned_media_conversation ON private.owned_media_assets USING btree (account_id, conversation_id, created_at, id);

CREATE INDEX owned_media_profile ON private.owned_media_assets USING btree (account_id, profile_id, created_at, id);

CREATE INDEX preselection_qa_materiality_lookup_idx ON private.preselection_qa_materiality_decisions USING btree (question_id, need_id, need_revision, answer_fingerprint, created_at DESC);

CREATE INDEX preselection_qa_policy_lookup_idx ON private.preselection_qa_policy_decisions USING btree (subject_kind, need_id, need_revision, question_id, content_fingerprint, created_at DESC);

CREATE INDEX preselection_qa_duplicate_v5_idx ON private.preselection_qa_questions USING btree (need_id, need_revision, private.ru4b_normalized_question_v5(question_text));

CREATE INDEX preselection_qa_questions_asker_idx ON private.preselection_qa_questions USING btree (asker_account_id, created_at, id);

CREATE INDEX preselection_qa_questions_need_revision_idx ON private.preselection_qa_questions USING btree (need_id, need_revision, created_at, id);

CREATE INDEX processor_map_entries_map_idx ON private.processor_map_entries USING btree (map_id, provider_code);

CREATE UNIQUE INDEX processor_map_one_active_uq ON private.processor_map_sets USING btree ((true)) WHERE (retired_at IS NULL);

CREATE INDEX provider_capacity_service_latest_v1 ON private.provider_capacity_declarations_v1 USING btree (account_id, category_id, revision DESC);

CREATE UNIQUE INDEX publication_policy_bundles_one_active ON private.publication_policy_bundles USING btree (policy_id, jurisdiction) WHERE is_active;

CREATE INDEX qa_ai_commands_need_idx ON private.qa_ai_commands USING btree (need_id, need_revision, state);

CREATE INDEX retention_holds_active_idx ON private.retention_holds USING btree (account_id, conversation_id) WHERE active;

CREATE INDEX retention_jobs_retry_idx ON private.retention_jobs USING btree (next_attempt_at, conversation_id) WHERE (status = ANY (ARRAY['BLOCKED'::text, 'FAILED'::text]));

CREATE INDEX retention_policy_rules_policy_idx ON private.retention_policy_rules USING btree (policy_id, data_class);

CREATE UNIQUE INDEX retention_policy_one_active_uq ON private.retention_policy_sets USING btree ((true)) WHERE (retired_at IS NULL);

CREATE INDEX rs_district_boundary_geom_gist ON private.rs_district_boundary USING gist (geom);

CREATE UNIQUE INDEX support_one_open_appeal_v5 ON private.support_appeals_v5 USING btree (decision_id) WHERE (status <> 'DECIDED'::text);

CREATE INDEX support_cases_inbox_v5 ON private.support_cases_v5 USING btree (channel, case_number DESC);

CREATE INDEX support_cases_owner_v5 ON private.support_cases_v5 USING btree (account_id, case_number DESC);

CREATE INDEX support_events_actor_v5 ON private.support_events_v5 USING btree (actor_account_id, created_at) WHERE (kind = 'AUTHOR_REPLY'::text);

CREATE INDEX taxonomy_worker_mode_by_category_v1 ON private.taxonomy_confirmed_worker_modes_v1 USING btree (category_id, execution_scope, worker_account_id) WHERE active;

CREATE INDEX work_taxonomy_alias_category_idx ON private.work_taxonomy_aliases USING btree (category_id);

CREATE INDEX work_taxonomy_alias_lookup_idx ON private.work_taxonomy_aliases USING btree (normalized_key, category_id);

CREATE INDEX taxonomy_established_parent_v2_idx ON private.work_taxonomy_categories USING btree (parent_id, id) WHERE (state = 'ESTABLISHED'::text);

CREATE UNIQUE INDEX taxonomy_established_root_v2_idx ON private.work_taxonomy_categories USING btree ((1)) WHERE ((state = 'ESTABLISHED'::text) AND (node_kind = 'ROOT'::text));

CREATE INDEX work_taxonomy_category_created_idx ON private.work_taxonomy_categories USING btree (created_at);

CREATE INDEX work_taxonomy_category_parent_idx ON private.work_taxonomy_categories USING btree (parent_id, id) WHERE (state <> 'RETIRED'::text);

CREATE INDEX work_taxonomy_category_modes_scope_idx ON private.work_taxonomy_category_modes USING btree (execution_scope, category_id);

CREATE INDEX work_taxonomy_gemini_hints_conversation_v1 ON private.work_taxonomy_gemini_turn_hints_v1 USING btree (account_id, conversation_id, created_at DESC);

CREATE INDEX work_taxonomy_need_skill_lookup_idx ON private.work_taxonomy_need_skills USING btree (category_id, need_id, need_revision);

CREATE INDEX work_taxonomy_need_by_category_idx ON private.work_taxonomy_need_snapshots USING btree (category_id, need_id) WHERE (classification_state = 'CONFIRMED'::text);

CREATE INDEX work_taxonomy_pending_open_v1 ON private.work_taxonomy_pending_reviews_v1 USING btree (resolution_state, created_at);

CREATE INDEX work_taxonomy_related_target_idx ON private.work_taxonomy_related_acceptances USING btree (target_category_id, worker_account_id);

CREATE INDEX work_taxonomy_relation_target_idx ON private.work_taxonomy_relations USING btree (target_id, relation, verification);

CREATE INDEX work_taxonomy_review_outbox_bind_next_v1 ON private.work_taxonomy_review_outbox_v1 USING btree (state, binding_state, binding_retry_after, created_at);

CREATE INDEX work_taxonomy_review_outbox_next_v1 ON private.work_taxonomy_review_outbox_v1 USING btree (state, retry_after, created_at);

CREATE INDEX work_taxonomy_service_scopes_lookup ON private.work_taxonomy_service_scopes USING btree (category_id, normalized_scope);

CREATE INDEX work_taxonomy_service_verbs_lookup ON private.work_taxonomy_service_verbs USING btree (normalized_action, category_id);

CREATE INDEX work_taxonomy_coverage_parent_idx ON private.work_taxonomy_standard_coverage USING btree (parent_category_id);

CREATE INDEX work_taxonomy_worker_lookup_idx ON private.work_taxonomy_worker_capabilities USING btree (category_id, worker_account_id) WHERE (excluded = false);

CREATE INDEX worker_ai_reviews_latest ON private.worker_ai_reviews USING btree (account_id, conversation_id, created_at DESC);

CREATE INDEX worker_ai_turns_conversation ON private.worker_ai_turns USING btree (conversation_id, created_at DESC);

CREATE INDEX worker_calendar_events_account_time_idx ON private.worker_calendar_events USING btree (worker_account_id, state, starts_at, ends_at);

CREATE INDEX worker_calendar_events_worker_time_idx ON private.worker_calendar_events USING btree (worker_profile_id, state, starts_at, ends_at);

CREATE INDEX worker_execution_mode_choices_account_idx ON private.worker_execution_mode_choices USING btree (worker_account_id);

CREATE INDEX access_grants_lookup_idx ON public.access_grants USING btree (agreement_id, granted_to_account_id, channel) WHERE (status = 'GRANTED'::text);

CREATE INDEX account_legal_acceptance_account_time_idx ON public.account_legal_acceptance_events USING btree (account_id, accepted_at DESC);

CREATE INDEX agreement_change_proposals_agreement_status_idx ON public.agreement_change_proposals USING btree (agreement_id, status, created_at DESC);

CREATE INDEX agreement_execution_due_idx ON public.agreement_execution USING btree (requester_deadline_at) WHERE ((state = 'AWAITING_REQUESTER'::text) AND (problem_opened_at IS NULL));

CREATE INDEX agreement_messages_agreement_idx ON public.agreement_messages USING btree (agreement_id, created_at);

CREATE UNIQUE INDEX agreement_messages_sender_client_id_unique ON public.agreement_messages USING btree (sender_account_id, client_message_id) WHERE (client_message_id IS NOT NULL);

CREATE INDEX agreements_need_worker_participant_idx ON public.agreements USING btree (need_id, worker_account_id) WHERE (status = ANY (ARRAY['CONFIRMED'::text, 'COMPLETED'::text]));

CREATE INDEX agreements_requester_idx ON public.agreements USING btree (requester_account_id, created_at DESC);

CREATE INDEX agreements_worker_idx ON public.agreements USING btree (worker_account_id, created_at DESC);

CREATE INDEX ai_conversations_account_idx ON public.ai_conversations USING btree (account_id, created_at DESC);

CREATE INDEX ai_conversations_history_h1_page ON public.ai_conversations USING btree (account_id, purpose, created_at DESC, id DESC);

CREATE INDEX ai_conversations_retention_due_idx ON public.ai_conversations USING btree (retention_abandoned_at, id) WHERE ((status = 'ABANDONED'::text) AND retention_unbound_origin);

CREATE INDEX ai_messages_conversation_sequence_idx ON public.ai_messages USING btree (conversation_id, sequence_no);

CREATE INDEX idx_ai_messages_account_id ON public.ai_messages USING btree (account_id, created_at DESC);

CREATE UNIQUE INDEX ai_structured_facts_one_live_per_key ON public.ai_structured_facts USING btree (conversation_id, fact_key) WHERE (superseded_at IS NULL);

CREATE INDEX app_profiles_available_idx ON public.app_profiles USING btree (available_now, available_now_expires_at) WHERE ((kind = 'WORKER'::text) AND (profile_status = 'ACTIVE'::text));

CREATE INDEX idx_app_profiles_account_kind ON public.app_profiles USING btree (account_id, kind);

CREATE INDEX data_export_account_requested_idx ON public.data_export_requests USING btree (account_id, requested_at DESC);

CREATE UNIQUE INDEX data_export_one_open_request_uq ON public.data_export_requests USING btree (account_id) WHERE (status = ANY (ARRAY['REQUESTED'::text, 'PROCESSING'::text]));

CREATE INDEX dispatch_rounds_need_idx ON public.dispatch_rounds USING btree (need_id, need_revision, round_no DESC);

CREATE INDEX dispatch_rounds_open_deadline_idx ON public.dispatch_rounds USING btree (deadline_at) WHERE (status = 'SENT'::text);

CREATE INDEX idx_market_resp_worker_profile_id ON public.marketplace_responses USING btree (worker_profile_id);

CREATE INDEX marketplace_responses_need_idx ON public.marketplace_responses USING btree (need_id, status, created_at DESC);

CREATE UNIQUE INDEX marketplace_responses_one_live_per_worker_need ON public.marketplace_responses USING btree (need_id, worker_account_id) WHERE (status = ANY (ARRAY['DRAFT'::text, 'SUBMITTED'::text, 'DELIVERED'::text, 'VIEWED'::text, 'SHORTLISTED'::text, 'SELECTED'::text]));

CREATE INDEX marketplace_responses_worker_idx ON public.marketplace_responses USING btree (worker_account_id, created_at DESC, id DESC) WHERE (status <> 'DRAFT'::text);

CREATE INDEX need_selections_need_status_idx ON public.need_selections USING btree (need_id, status);

CREATE INDEX need_selections_need_worker_selected_idx ON public.need_selections USING btree (need_id, worker_account_id) WHERE (status = 'SELECTED'::text);

CREATE UNIQUE INDEX need_selections_one_live_per_response ON public.need_selections USING btree (response_id) WHERE (status = 'SELECTED'::text);

CREATE INDEX needs_approx_geog_idx ON public.needs USING gist (approx_geog) WHERE (status = 'PUBLISHED'::text);

CREATE INDEX needs_category_id_idx ON public.needs USING btree (category_id) WHERE (status = 'PUBLISHED'::text);

CREATE INDEX needs_open_geog_idx ON public.needs USING gist (approx_geog) WHERE (status = ANY (ARRAY['PUBLISHED'::text, 'SELECTION'::text]));

CREATE INDEX needs_open_idx ON public.needs USING btree (status, published_at DESC) WHERE (status = 'PUBLISHED'::text);

CREATE INDEX needs_open_published_idx ON public.needs USING btree (published_at DESC, id DESC) WHERE (status = ANY (ARRAY['PUBLISHED'::text, 'SELECTION'::text]));

CREATE INDEX needs_requester_idx ON public.needs USING btree (requester_account_id, created_at DESC);

CREATE INDEX needs_urgent_open_idx ON public.needs USING btree (urgent_expires_at) WHERE (urgent AND (status = ANY (ARRAY['PUBLISHED'::text, 'SELECTION'::text])));

CREATE INDEX delivery_inbox_copy_idx ON public.notification_deliveries USING btree (event_id, created_at, id) WHERE (channel = 'IN_APP'::text);

CREATE INDEX notification_queue_idx ON public.notification_deliveries USING btree (state, priority, created_at) WHERE (state = ANY (ARRAY['CREATED'::text, 'QUEUED'::text, 'FAILED_RETRYABLE'::text]));

CREATE INDEX notification_recipient_idx ON public.notification_deliveries USING btree (recipient_user_id, recipient_role, state, created_at DESC);

CREATE INDEX idx_push_attempts_active_queue ON public.notification_push_attempts USING btree (next_attempt_at) WHERE (transport_state = ANY (ARRAY['PENDING'::text, 'RETRYABLE'::text, 'TICKET_PENDING'::text]));

CREATE INDEX idx_push_attempts_device_id ON public.notification_push_attempts USING btree (device_id);

CREATE INDEX notification_transport_claim_rate ON public.notification_push_attempts USING btree (last_claimed_at) WHERE (last_claimed_at IS NOT NULL);

CREATE UNIQUE INDEX notification_transport_device_once ON public.notification_push_attempts USING btree (delivery_id, device_id) WHERE (transport_state IS NOT NULL);

CREATE INDEX notification_transport_leases ON public.notification_push_attempts USING btree (lease_until) WHERE (lease_until IS NOT NULL);

CREATE INDEX notification_transport_ready ON public.notification_push_attempts USING btree (transport_state, next_attempt_at) WHERE (transport_state = ANY (ARRAY['PENDING'::text, 'RETRYABLE'::text, 'TICKET_PENDING'::text, 'SEND_LEASED'::text, 'SEND_STARTED'::text, 'RECEIPT_LEASED'::text]));

CREATE UNIQUE INDEX notification_transport_ticket_once ON public.notification_push_attempts USING btree (provider, provider_ticket_id) WHERE ((transport_state IS NOT NULL) AND (provider_ticket_id IS NOT NULL));

CREATE UNIQUE INDEX push_device_active_token_owner_idx ON public.notification_push_devices USING btree (expo_push_token) WHERE active;

CREATE INDEX push_devices_user_idx ON public.notification_push_devices USING btree (user_id) WHERE active;

CREATE INDEX idx_opp_deliveries_dispatch_round_id ON public.opportunity_deliveries USING btree (dispatch_round_id);

CREATE INDEX idx_opp_deliveries_worker_profile_id ON public.opportunity_deliveries USING btree (worker_profile_id);

CREATE INDEX opportunity_deliveries_expiry_idx ON public.opportunity_deliveries USING btree (expires_at) WHERE (status = ANY (ARRAY['READY'::text, 'SEEN'::text]));

CREATE INDEX opportunity_deliveries_need_idx ON public.opportunity_deliveries USING btree (need_id, need_revision);

CREATE INDEX opportunity_deliveries_worker_inbox_idx ON public.opportunity_deliveries USING btree (worker_account_id, status, created_at DESC);

CREATE INDEX idx_profile_rules_profile_dates ON public.profile_availability_rules USING btree (profile_id, active, starts_on, ends_on);

CREATE INDEX idx_profile_windows_profile_time ON public.profile_availability_windows USING btree (profile_id, starts_at, ends_at);

CREATE INDEX activity_inbox_page_idx ON public.user_activity_events USING btree (recipient_user_id, created_at DESC, id DESC);

CREATE INDEX activity_inbox_unread_idx ON public.user_activity_events USING btree (recipient_user_id, recipient_role) WHERE (read_at IS NULL);

CREATE INDEX activity_recipient_idx ON public.user_activity_events USING btree (recipient_user_id, recipient_role, created_at DESC);

CREATE INDEX worker_match_preferences_geog_idx ON public.worker_match_preferences USING gist (approximate_geog) WHERE (approximate_geog IS NOT NULL);

CREATE POLICY "access_grants_read" ON "public"."access_grants" AS PERMISSIVE FOR SELECT TO "authenticated" USING (granted_by_account_id = (( SELECT auth.uid() AS uid)) OR granted_to_account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."access_grants" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "v5_closed_account_visibility" ON "public"."account_legal_acceptance_events" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "agreement_change_proposals_participant_read" ON "public"."agreement_change_proposals" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.agreements a
  WHERE a.id = agreement_change_proposals.agreement_id AND ((( SELECT auth.uid() AS uid)) = a.requester_account_id OR (( SELECT auth.uid() AS uid)) = a.worker_account_id))));

CREATE POLICY "v5_closed_account_visibility" ON "public"."agreement_change_proposals" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "agreement_execution_read" ON "public"."agreement_execution" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.agreements a
  WHERE a.id = agreement_execution.agreement_id AND (a.requester_account_id = (( SELECT auth.uid() AS uid)) OR a.worker_account_id = (( SELECT auth.uid() AS uid))))));

CREATE POLICY "v5_closed_account_visibility" ON "public"."agreement_execution" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "agreement_invalidations_read_v1" ON "public"."agreement_invalidations_v1" AS PERMISSIVE FOR SELECT TO "authenticated" USING (public.rpc_agreement_invalidation_visible_v1(agreement_id));

CREATE POLICY "agreement_messages_read" ON "public"."agreement_messages" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.agreements a
  WHERE a.id = agreement_messages.agreement_id AND (a.requester_account_id = (( SELECT auth.uid() AS uid)) OR a.worker_account_id = (( SELECT auth.uid() AS uid))))));

CREATE POLICY "v5_closed_account_visibility" ON "public"."agreement_messages" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "agreement_versions_read" ON "public"."agreement_versions" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.agreements a
  WHERE a.id = agreement_versions.agreement_id AND (a.requester_account_id = (( SELECT auth.uid() AS uid)) OR a.worker_account_id = (( SELECT auth.uid() AS uid))))));

CREATE POLICY "v5_closed_account_visibility" ON "public"."agreement_versions" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "agreements_parties_read" ON "public"."agreements" AS PERMISSIVE FOR SELECT TO "authenticated" USING (requester_account_id = (( SELECT auth.uid() AS uid)) OR worker_account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."agreements" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "ai_action_proposals_owner_read" ON "public"."ai_action_proposals" AS PERMISSIVE FOR SELECT TO "authenticated" USING (account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."ai_action_proposals" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "ai_conversations_owner_read" ON "public"."ai_conversations" AS PERMISSIVE FOR SELECT TO "authenticated" USING (account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."ai_conversations" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "ai_messages_own_read" ON "public"."ai_messages" AS PERMISSIVE FOR SELECT TO "authenticated" USING (account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."ai_messages" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "ai_facts_own" ON "public"."ai_structured_facts" AS PERMISSIVE FOR ALL TO "authenticated" USING (account_id = (( SELECT auth.uid() AS uid))) WITH CHECK (account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."ai_structured_facts" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "app_accounts_select_own" ON "public"."app_accounts" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((( SELECT auth.uid() AS uid)) = id);

CREATE POLICY "app_accounts_update_own" ON "public"."app_accounts" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((( SELECT auth.uid() AS uid)) = id) WITH CHECK ((( SELECT auth.uid() AS uid)) = id);

CREATE POLICY "v5_closed_account_visibility" ON "public"."app_accounts" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "app_profiles_insert_own" ON "public"."app_profiles" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((( SELECT auth.uid() AS uid)) = account_id);

CREATE POLICY "app_profiles_select_own" ON "public"."app_profiles" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((( SELECT auth.uid() AS uid)) = account_id);

CREATE POLICY "app_profiles_update_own" ON "public"."app_profiles" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((( SELECT auth.uid() AS uid)) = account_id) WITH CHECK ((( SELECT auth.uid() AS uid)) = account_id);

CREATE POLICY "v5_closed_account_visibility" ON "public"."app_profiles" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "worker_signed_save_insert_only_v1" ON "public"."app_profiles" AS RESTRICTIVE FOR INSERT TO "authenticated" WITH CHECK (kind <> 'WORKER'::text);

CREATE POLICY "worker_signed_save_update_only_v1" ON "public"."app_profiles" AS RESTRICTIVE FOR UPDATE TO "authenticated" USING (kind <> 'WORKER'::text) WITH CHECK (kind <> 'WORKER'::text);

CREATE POLICY "v5_closed_account_visibility" ON "public"."data_export_requests" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "v5_closed_account_visibility" ON "public"."dispatch_rounds" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "response_versions_read" ON "public"."marketplace_response_versions" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.marketplace_responses r
  WHERE r.id = marketplace_response_versions.response_id AND (r.worker_account_id = (( SELECT auth.uid() AS uid)) OR r.status <> 'DRAFT'::text AND (EXISTS ( SELECT 1
           FROM public.needs n
          WHERE n.id = r.need_id AND public.is_my_task(n.id)))))));

CREATE POLICY "v5_closed_account_visibility" ON "public"."marketplace_response_versions" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "responses_requester_read" ON "public"."marketplace_responses" AS PERMISSIVE FOR SELECT TO "authenticated" USING (status <> 'DRAFT'::text AND (EXISTS ( SELECT 1
   FROM public.needs n
  WHERE n.id = marketplace_responses.need_id AND public.is_my_task(n.id))));

CREATE POLICY "responses_worker_read" ON "public"."marketplace_responses" AS PERMISSIVE FOR SELECT TO "authenticated" USING (worker_account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."marketplace_responses" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "need_geography_market_read" ON "public"."need_geography" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.needs n
  WHERE n.id = need_geography.need_id AND (n.status = ANY (ARRAY['PUBLISHED'::text, 'SELECTION'::text])))));

CREATE POLICY "need_geography_owner_read" ON "public"."need_geography" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.needs n
  WHERE n.id = need_geography.need_id AND public.is_my_task(n.id))));

CREATE POLICY "v5_closed_account_visibility" ON "public"."need_geography" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "need_requirement_details_market_read" ON "public"."need_requirement_details" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.needs n
  WHERE n.id = need_requirement_details.need_id AND (n.status = ANY (ARRAY['PUBLISHED'::text, 'SELECTION'::text])))));

CREATE POLICY "need_requirement_details_owner_read" ON "public"."need_requirement_details" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.needs n
  WHERE n.id = need_requirement_details.need_id AND public.is_my_task(n.id))));

CREATE POLICY "v5_closed_account_visibility" ON "public"."need_requirement_details" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "selections_requester" ON "public"."need_selections" AS PERMISSIVE FOR SELECT TO "authenticated" USING (selected_by_account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."need_selections" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "need_sensitive_granted_read" ON "public"."need_sensitive" AS PERMISSIVE FOR SELECT TO "authenticated" USING (public.fn_safety_need_grant_valid(need_id));

CREATE POLICY "need_sensitive_owner" ON "public"."need_sensitive" AS PERMISSIVE FOR ALL TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.needs n
  WHERE n.id = need_sensitive.need_id AND public.is_my_task(n.id)))) WITH CHECK ((EXISTS ( SELECT 1
   FROM public.needs n
  WHERE n.id = need_sensitive.need_id AND public.is_my_task(n.id))));

CREATE POLICY "v5_closed_account_visibility" ON "public"."need_sensitive" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "needs_owner_insert" ON "public"."needs" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (requester_account_id = (( SELECT auth.uid() AS uid)) AND status = 'DRAFT'::text);

CREATE POLICY "needs_owner_select" ON "public"."needs" AS PERMISSIVE FOR SELECT TO "authenticated" USING (requester_account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "needs_owner_update" ON "public"."needs" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (requester_account_id = (( SELECT auth.uid() AS uid)) AND status = 'DRAFT'::text) WITH CHECK (requester_account_id = (( SELECT auth.uid() AS uid)) AND status = 'DRAFT'::text);

CREATE POLICY "needs_participant_read" ON "public"."needs" AS PERMISSIVE FOR SELECT TO "authenticated" USING (rls_private.need_participant_can_read(id));

CREATE POLICY "needs_public_discovery" ON "public"."needs" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((status = ANY (ARRAY['PUBLISHED'::text, 'SELECTION'::text])) AND (( SELECT auth.uid() AS uid)) IS NOT NULL AND (requester_account_id = ANY (COALESCE(( SELECT rls_private.p6_discovery_test_world_accounts() AS p6_discovery_test_world_accounts), ARRAY[]::uuid[]))) = ((( SELECT auth.uid() AS uid)) = ANY (COALESCE(( SELECT rls_private.p6_discovery_test_world_accounts() AS p6_discovery_test_world_accounts), ARRAY[]::uuid[]))) AND NOT (requester_account_id = ANY (COALESCE(( SELECT rls_private.viewer_block_counterparties() AS viewer_block_counterparties), ARRAY[]::uuid[]))));

CREATE POLICY "v5_closed_account_visibility" ON "public"."needs" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (( SELECT public.rpc_storage_account_open() AS rpc_storage_account_open));

CREATE POLICY "notification_deliveries_owner_read" ON "public"."notification_deliveries" AS PERMISSIVE FOR SELECT TO "authenticated" USING (recipient_user_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."notification_deliveries" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "notification_preferences_owner_read" ON "public"."notification_preferences" AS PERMISSIVE FOR SELECT TO "authenticated" USING (user_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."notification_preferences" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "push_attempts_none" ON "public"."notification_push_attempts" AS PERMISSIVE FOR SELECT TO "authenticated" USING (false);

CREATE POLICY "v5_closed_account_visibility" ON "public"."notification_push_attempts" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "push_devices_owner_read" ON "public"."notification_push_devices" AS PERMISSIVE FOR SELECT TO "authenticated" USING (user_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."notification_push_devices" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "od_worker_select" ON "public"."opportunity_deliveries" AS PERMISSIVE FOR SELECT TO "authenticated" USING (worker_account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."opportunity_deliveries" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "profile_rules_delete_own" ON "public"."profile_availability_rules" AS PERMISSIVE FOR DELETE TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = profile_availability_rules.profile_id AND p.account_id = (( SELECT auth.uid() AS uid)))));

CREATE POLICY "profile_rules_insert_own" ON "public"."profile_availability_rules" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = profile_availability_rules.profile_id AND p.account_id = (( SELECT auth.uid() AS uid)) AND p.kind = 'WORKER'::text)));

CREATE POLICY "profile_rules_select_own" ON "public"."profile_availability_rules" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = profile_availability_rules.profile_id AND p.account_id = (( SELECT auth.uid() AS uid)))));

CREATE POLICY "profile_rules_update_own" ON "public"."profile_availability_rules" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = profile_availability_rules.profile_id AND p.account_id = (( SELECT auth.uid() AS uid))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = profile_availability_rules.profile_id AND p.account_id = (( SELECT auth.uid() AS uid)) AND p.kind = 'WORKER'::text)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."profile_availability_rules" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "profile_windows_delete_own" ON "public"."profile_availability_windows" AS PERMISSIVE FOR DELETE TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = profile_availability_windows.profile_id AND p.account_id = (( SELECT auth.uid() AS uid)))));

CREATE POLICY "profile_windows_insert_own" ON "public"."profile_availability_windows" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = profile_availability_windows.profile_id AND p.account_id = (( SELECT auth.uid() AS uid)) AND p.kind = 'WORKER'::text)));

CREATE POLICY "profile_windows_select_own" ON "public"."profile_availability_windows" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = profile_availability_windows.profile_id AND p.account_id = (( SELECT auth.uid() AS uid)))));

CREATE POLICY "profile_windows_update_own" ON "public"."profile_availability_windows" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = profile_availability_windows.profile_id AND p.account_id = (( SELECT auth.uid() AS uid))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = profile_availability_windows.profile_id AND p.account_id = (( SELECT auth.uid() AS uid)) AND p.kind = 'WORKER'::text)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."profile_availability_windows" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "events_own" ON "public"."user_activity_events" AS PERMISSIVE FOR SELECT TO "authenticated" USING (recipient_user_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "v5_closed_account_visibility" ON "public"."user_activity_events" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "v5_closed_account_visibility" ON "public"."worker_match_preferences" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (public.rpc_storage_account_open());

CREATE POLICY "wmp_own_insert" ON "public"."worker_match_preferences" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (worker_account_id = (( SELECT auth.uid() AS uid)) AND (EXISTS ( SELECT 1
   FROM public.app_profiles p
  WHERE p.id = worker_match_preferences.worker_profile_id AND p.account_id = (( SELECT auth.uid() AS uid)) AND p.kind = 'WORKER'::text)));

CREATE POLICY "wmp_own_select" ON "public"."worker_match_preferences" AS PERMISSIVE FOR SELECT TO "authenticated" USING (worker_account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "wmp_own_update" ON "public"."worker_match_preferences" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (worker_account_id = (( SELECT auth.uid() AS uid))) WITH CHECK (worker_account_id = (( SELECT auth.uid() AS uid)));

CREATE POLICY "agreement_photo_no_client_delete_v5" ON "storage"."objects" AS RESTRICTIVE FOR DELETE TO "authenticated" USING (NOT (bucket_id = 'profile-media'::text AND split_part(name, '/'::text, 2) = 'agreement-v5'::text));

CREATE POLICY "agreement_photo_no_client_insert_v5" ON "storage"."objects" AS RESTRICTIVE FOR INSERT TO "authenticated" WITH CHECK (NOT (bucket_id = 'profile-media'::text AND split_part(name, '/'::text, 2) = 'agreement-v5'::text));

CREATE POLICY "agreement_photo_no_client_update_v5" ON "storage"."objects" AS RESTRICTIVE FOR UPDATE TO "authenticated" USING (NOT (bucket_id = 'profile-media'::text AND split_part(name, '/'::text, 2) = 'agreement-v5'::text)) WITH CHECK (NOT (bucket_id = 'profile-media'::text AND split_part(name, '/'::text, 2) = 'agreement-v5'::text));

CREATE POLICY "agreement_voice_no_client_v1" ON "storage"."objects" AS RESTRICTIVE FOR ALL TO "authenticated" USING (bucket_id <> 'agreement-voice'::text) WITH CHECK (bucket_id <> 'agreement-voice'::text);

CREATE POLICY "profile_media_delete_own" ON "storage"."objects" AS PERMISSIVE FOR DELETE TO "authenticated" USING (bucket_id = 'profile-media'::text AND owner_id = ((( SELECT auth.uid() AS uid))::text));

CREATE POLICY "profile_media_insert_own" ON "storage"."objects" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (bucket_id = 'profile-media'::text AND (storage.foldername(name))[1] = ((( SELECT auth.uid() AS uid))::text));

CREATE POLICY "profile_media_select_own" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated" USING (bucket_id = 'profile-media'::text AND (storage.foldername(name))[1] = ((( SELECT auth.uid() AS uid))::text));

CREATE POLICY "profile_media_update_own" ON "storage"."objects" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (bucket_id = 'profile-media'::text AND owner_id = ((( SELECT auth.uid() AS uid))::text)) WITH CHECK (bucket_id = 'profile-media'::text AND (storage.foldername(name))[1] = ((( SELECT auth.uid() AS uid))::text));

CREATE POLICY "v5_closure_storage_fence" ON "storage"."objects" AS RESTRICTIVE FOR ALL TO "authenticated" USING (public.rpc_storage_account_open()) WITH CHECK (public.rpc_storage_account_open());

CREATE POLICY "v5_media_no_client_delete" ON "storage"."objects" AS RESTRICTIVE FOR DELETE TO "authenticated" USING (bucket_id <> 'profile-media'::text OR (storage.foldername(name))[2] IS DISTINCT FROM 'v5'::text);

CREATE POLICY "v5_media_no_client_insert" ON "storage"."objects" AS RESTRICTIVE FOR INSERT TO "authenticated" WITH CHECK (bucket_id <> 'profile-media'::text OR (storage.foldername(name))[2] IS DISTINCT FROM 'v5'::text);

CREATE POLICY "v5_media_no_client_update" ON "storage"."objects" AS RESTRICTIVE FOR UPDATE TO "authenticated" USING (bucket_id <> 'profile-media'::text OR (storage.foldername(name))[2] IS DISTINCT FROM 'v5'::text) WITH CHECK (bucket_id <> 'profile-media'::text OR (storage.foldername(name))[2] IS DISTINCT FROM 'v5'::text);

ALTER TABLE "private"."account_block_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_block_commands" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_blocks" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_blocks" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_closure_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_closure_commands" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_closure_requests" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_closure_requests" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_lineage_events_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_lineage_events_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_lineage_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."account_lineage_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_location_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_location_commands" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_location_points" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_location_points" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_media_snapshots_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_media_snapshots_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_mutual_cancellations_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_personal_periods" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_personal_periods" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_photo_uploads_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_photo_uploads_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_review_comments_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_review_comments_v1" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_reviews" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_reviews" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_voice_uploads_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."agreement_voice_uploads_v1" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_need_open_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_need_open_commands" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_need_turn_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_need_turn_commands" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_task_review_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_task_review_commands" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_task_review_pre_evaluations" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_task_review_pre_evaluations" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_task_reviews" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_task_reviews" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_test_accounts_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_test_accounts_v5" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_test_budget_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_test_budget_v5" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_test_reservations_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_test_reservations_v5" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_test_usage_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."ai_test_usage_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."capacity4_transaction_probe" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."capacity4_transaction_probe" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."classification_turn_hints" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."classification_turn_hints" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_actions_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_actions_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_dataset_catalog_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_dataset_catalog_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_erasure_source_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_erasure_source_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_executions_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_executions_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_redaction_certificate_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_redaction_certificate_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_redaction_steps_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_redaction_steps_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_scope_sources_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_scope_sources_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_source_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_source_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_start_commands_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."closure_start_commands_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."connection_activations" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."connection_activations" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."connection_policy_versions" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."connection_policy_versions" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."data_export_artifacts" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."data_export_artifacts" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."dispatch_schedule" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."dispatch_schedule" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."gemini_debug_log" DISABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."gemini_debug_log" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."geo_privacy_20261121_preimage" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."geo_privacy_20261121_preimage" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."group_conversations_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."group_conversations_v5" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."group_memberships_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."group_memberships_v5" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."group_message_visibility_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."group_message_visibility_v5" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."group_messages_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."group_messages_v5" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."legal_document_versions" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."legal_document_versions" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."location_market_configs" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."location_market_configs" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."marketplace_audit_log" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."marketplace_audit_log" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."marketplace_config" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."marketplace_config" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."media_evidence_gaps_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."media_evidence_gaps_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."media_evidence_refs_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."media_evidence_refs_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_draft_save_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_draft_save_commands" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_edit_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_edit_commands" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_fact_registry" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_fact_registry" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_publication_decisions" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_publication_decisions" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_publish_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_publish_commands" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_revision_events" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."need_revision_events" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."owned_media_assets" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."owned_media_assets" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."preselection_qa_answer_versions" DISABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."preselection_qa_answer_versions" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."preselection_qa_commands" DISABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."preselection_qa_commands" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."preselection_qa_materiality_decisions" DISABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."preselection_qa_materiality_decisions" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."preselection_qa_policy_decisions" DISABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."preselection_qa_policy_decisions" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."preselection_qa_questions" DISABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."preselection_qa_questions" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."processor_map_entries" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."processor_map_entries" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."processor_map_sets" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."processor_map_sets" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."processor_provider_inventory" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."processor_provider_inventory" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."provider_capacity_declarations_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."provider_capacity_declarations_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."publication_policy_bundles" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."publication_policy_bundles" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."publication_policy_rule_refs" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."publication_policy_rule_refs" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."push_runtime_readiness" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."push_runtime_readiness" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."qa_ai_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."qa_ai_commands" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."remaining_search_close_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."remaining_search_close_commands" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."requester_identity_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."requester_identity_commands" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."response_application_snapshots" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."response_application_snapshots" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."response_decline_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."response_decline_commands" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."response_revision_resolution_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."response_revision_resolution_commands" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."response_submit_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."response_submit_commands" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."response_withdraw_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."response_withdraw_commands" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_data_classes" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_data_classes" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_holds" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_holds" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_jobs" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_jobs" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_policy_rules" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_policy_rules" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_policy_sets" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_policy_sets" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_scan_cursors" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."retention_scan_cursors" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."rs_district_boundary" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."rs_district_boundary" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."safety_reports" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."safety_reports" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."selection_commands" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."selection_commands" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_appeals_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_appeals_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_cases_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_cases_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_commands_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_commands_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_decisions_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_decisions_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_events_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_events_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_evidence_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_evidence_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_grant_commands_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_grant_commands_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_operator_audit_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_operator_audit_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_operator_grants_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_operator_grants_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_read_markers_v5" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."support_read_markers_v5" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."taxonomy_confirmed_worker_modes_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."taxonomy_match_scope_control_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."taxonomy_match_scope_control_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_admissions_v1" DISABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_admissions_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_aliases" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_aliases" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_audit" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_audit" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_binding_control_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_binding_control_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_categories" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_categories" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_category_modes" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_category_modes" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_control" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_control" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_gemini_turn_hints_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_legacy_kind_map" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_need_bindings_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_need_skills" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_need_skills" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_need_snapshots" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_need_snapshots" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_pending_control_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_pending_control_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_pending_reviews_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_related_acceptances" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_related_acceptances" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_relations" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_relations" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" DISABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_review_batches_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_review_outbox_control_v1" DISABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_review_outbox_control_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" DISABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_review_outbox_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_risk_actions" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_risk_actions" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_risk_rules" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_risk_rules" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_sentence_prefixes" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_sentence_prefixes" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_service_meanings" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_service_meanings" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_service_scopes" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_service_scopes" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_service_verbs" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_service_verbs" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_standard_coverage" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_standard_coverage" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_worker_bindings_v1" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."work_taxonomy_worker_capabilities" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_ai_reviews" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_ai_reviews" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_ai_saves" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_ai_saves" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_ai_sessions" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_ai_sessions" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_ai_turns" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_ai_turns" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_calendar_events" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_calendar_events" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_calendar_serialization" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_calendar_serialization" FORCE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_execution_mode_choices" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "private"."worker_execution_mode_choices" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."access_grants" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."access_grants" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."account_legal_acceptance_events" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."account_legal_acceptance_events" FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreement_change_proposals" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreement_change_proposals" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreement_execution" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreement_execution" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreement_invalidations_v1" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreement_invalidations_v1" FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreement_messages" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreement_messages" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreement_versions" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreement_versions" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreements" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."agreements" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."ai_action_proposals" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."ai_action_proposals" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."ai_conversations" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."ai_conversations" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."ai_messages" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."ai_messages" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."ai_structured_facts" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."ai_structured_facts" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."app_accounts" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."app_accounts" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."app_profiles" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."app_profiles" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."data_export_requests" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."data_export_requests" FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."dispatch_rounds" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."dispatch_rounds" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."gemini_debug_log" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."gemini_debug_log" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."marketplace_response_versions" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."marketplace_response_versions" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."marketplace_responses" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."marketplace_responses" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."need_geography" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."need_geography" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."need_requirement_details" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."need_requirement_details" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."need_selections" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."need_selections" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."need_sensitive" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."need_sensitive" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."needs" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."needs" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."notification_deliveries" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."notification_deliveries" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."notification_preferences" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."notification_preferences" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."notification_push_attempts" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."notification_push_attempts" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."notification_push_devices" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."notification_push_devices" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."opportunity_deliveries" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."opportunity_deliveries" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."profile_availability_rules" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."profile_availability_rules" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."profile_availability_windows" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."profile_availability_windows" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."user_activity_events" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."user_activity_events" NO FORCE ROW LEVEL SECURITY;

ALTER TABLE "public"."worker_match_preferences" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."worker_match_preferences" NO FORCE ROW LEVEL SECURITY;

CREATE TRIGGER on_uskoci_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_uskoci_auth_user_created();

CREATE TRIGGER on_uskoci_auth_user_updated AFTER UPDATE OF email, phone ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_uskoci_auth_user_updated();

CREATE TRIGGER account_lineage_events_v5_append_only BEFORE DELETE OR UPDATE ON private.account_lineage_events_v5 FOR EACH ROW EXECUTE FUNCTION private.account_lineage_events_append_only();

CREATE TRIGGER agreement_location_command_closure BEFORE INSERT OR UPDATE ON private.agreement_location_commands FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'actor_account_id');

CREATE TRIGGER agreement_location_point_closure BEFORE INSERT OR UPDATE ON private.agreement_location_points FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'actor_account_id');

CREATE TRIGGER media_snapshot_immutable_v5 BEFORE DELETE OR UPDATE ON private.agreement_media_snapshots_v5 FOR EACH ROW EXECUTE FUNCTION private.media_evidence_immutable_v5();

CREATE TRIGGER closure_agreement_personal_period_write BEFORE INSERT OR UPDATE ON private.agreement_personal_periods FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'account_id');

CREATE TRIGGER agreement_photo_asset_guard_v5 BEFORE DELETE OR UPDATE ON private.agreement_photo_uploads_v5 FOR EACH ROW EXECUTE FUNCTION private.agreement_photo_asset_guard_v5();

CREATE TRIGGER agreement_review_comment_closure_guard_v1 BEFORE INSERT ON private.agreement_review_comments_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'author_account_id');

CREATE TRIGGER agreement_review_comment_mutation_guard_v1 BEFORE DELETE OR UPDATE ON private.agreement_review_comments_v1 FOR EACH ROW EXECUTE FUNCTION private.guard_review_comment_mutation();

CREATE TRIGGER pre_v3_closure_review BEFORE INSERT ON private.agreement_reviews FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'reviewer_account_id');

CREATE TRIGGER pre_v3_review_immutable BEFORE DELETE OR UPDATE ON private.agreement_reviews FOR EACH ROW EXECUTE FUNCTION private.guard_review_immutable();

CREATE TRIGGER agreement_voice_asset_guard_v1 BEFORE DELETE OR UPDATE ON private.agreement_voice_uploads_v1 FOR EACH ROW EXECUTE FUNCTION private.agreement_voice_asset_guard_v1();

CREATE TRIGGER pre_v3_closure_ai_command BEFORE INSERT OR UPDATE ON private.ai_need_turn_commands FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'account_id');

CREATE TRIGGER taxonomy_enqueue_need_accepted_v1 AFTER INSERT ON private.ai_task_review_commands FOR EACH ROW EXECUTE FUNCTION private.taxonomy_queue_review_after_save_v1();

CREATE TRIGGER taxonomy_pending_need_save_v1 AFTER INSERT OR UPDATE OF state ON private.ai_task_review_commands FOR EACH ROW EXECUTE FUNCTION private.taxonomy_pending_saved_event_v1();

CREATE TRIGGER ai_task_review_immutable BEFORE UPDATE ON private.ai_task_reviews FOR EACH ROW EXECUTE FUNCTION private.ai_task_review_immutable();

CREATE TRIGGER connection_activations_immutable_trg BEFORE DELETE OR UPDATE ON private.connection_activations FOR EACH ROW EXECUTE FUNCTION private.reject_connection_ledger_mutation();

CREATE TRIGGER connection_policy_versions_immutable_trg BEFORE DELETE OR UPDATE ON private.connection_policy_versions FOR EACH ROW EXECUTE FUNCTION private.reject_connection_ledger_mutation();

CREATE TRIGGER media_evidence_gap_immutable_v5 BEFORE DELETE OR UPDATE ON private.media_evidence_gaps_v5 FOR EACH ROW EXECUTE FUNCTION private.media_evidence_immutable_v5();

CREATE TRIGGER media_evidence_immutable_v5 BEFORE DELETE OR UPDATE ON private.media_evidence_refs_v5 FOR EACH ROW EXECUTE FUNCTION private.media_evidence_immutable_v5();

CREATE TRIGGER need_publication_decisions_immutable BEFORE DELETE OR UPDATE ON private.need_publication_decisions FOR EACH ROW EXECUTE FUNCTION private.reject_need_publication_decision_mutation();

CREATE TRIGGER media_evidence_asset_v5 BEFORE DELETE OR UPDATE ON private.owned_media_assets FOR EACH ROW EXECUTE FUNCTION private.guard_media_evidence_asset_v5();

CREATE TRIGGER media_new_asset_hold_v5 AFTER INSERT ON private.owned_media_assets FOR EACH ROW EXECUTE FUNCTION private.capture_media_active_hold_v5();

CREATE TRIGGER provider_capacity_owned_guard BEFORE INSERT OR UPDATE ON private.provider_capacity_declarations_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'account_id');

CREATE TRIGGER qa_ai_closure_guard BEFORE INSERT OR UPDATE ON private.qa_ai_commands FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'account_id');

CREATE TRIGGER media_hold_evidence_v5 AFTER INSERT OR UPDATE ON private.retention_holds FOR EACH ROW EXECUTE FUNCTION private.capture_case_media_trigger_v5();

CREATE TRIGGER pre_v3_closure_retention_claim BEFORE INSERT OR UPDATE ON private.retention_jobs FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'account_id');

CREATE TRIGGER media_safety_evidence_v5 AFTER INSERT ON private.safety_reports FOR EACH ROW EXECUTE FUNCTION private.capture_case_media_trigger_v5();

CREATE TRIGGER support_safety_capture_v5 AFTER INSERT ON private.safety_reports FOR EACH ROW EXECUTE FUNCTION private.support_safety_capture_v5();

CREATE TRIGGER support_safety_closure_v5 BEFORE INSERT ON private.safety_reports FOR EACH ROW EXECUTE FUNCTION private.support_safety_closure_v5();

CREATE TRIGGER support_case_guard_v5 BEFORE DELETE OR UPDATE ON private.support_cases_v5 FOR EACH ROW EXECUTE FUNCTION private.support_case_guard_v5();

CREATE TRIGGER support_immutable_v5 BEFORE DELETE OR UPDATE ON private.support_commands_v5 FOR EACH ROW EXECUTE FUNCTION private.support_immutable_v5();

CREATE TRIGGER support_immutable_v5 BEFORE DELETE OR UPDATE ON private.support_decisions_v5 FOR EACH ROW EXECUTE FUNCTION private.support_immutable_v5();

CREATE TRIGGER support_immutable_v5 BEFORE DELETE OR UPDATE ON private.support_events_v5 FOR EACH ROW EXECUTE FUNCTION private.support_immutable_v5();

CREATE TRIGGER support_immutable_v5 BEFORE DELETE OR UPDATE ON private.support_evidence_v5 FOR EACH ROW EXECUTE FUNCTION private.support_immutable_v5();

CREATE TRIGGER support_immutable_v5 BEFORE DELETE OR UPDATE ON private.support_grant_commands_v5 FOR EACH ROW EXECUTE FUNCTION private.support_immutable_v5();

CREATE TRIGGER support_immutable_v5 BEFORE DELETE OR UPDATE ON private.support_operator_audit_v5 FOR EACH ROW EXECUTE FUNCTION private.support_immutable_v5();

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.taxonomy_confirmed_worker_modes_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('worker_account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.taxonomy_confirmed_worker_modes_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'worker_account_id');

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_admissions_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('owner_account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_admissions_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'owner_account_id');

CREATE TRIGGER taxonomy_guard_parent_move BEFORE UPDATE OF parent_id ON private.work_taxonomy_categories FOR EACH ROW EXECUTE FUNCTION private.taxonomy_guard_parent_move_v1();

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_gemini_turn_hints_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_gemini_turn_hints_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'account_id');

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_need_bindings_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('owner_account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_need_bindings_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'owner_account_id');

CREATE TRIGGER taxonomy_signed_need_bound_requeue_v1 AFTER INSERT ON private.work_taxonomy_need_bindings_v1 FOR EACH ROW EXECUTE FUNCTION private.taxonomy_signed_binding_requeue_v1();

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_need_skills FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('need_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_need_skills FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('NEED', 'need_id');

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_need_snapshots FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('need_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_need_snapshots FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('NEED', 'need_id');

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_pending_reviews_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('owner_account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_pending_reviews_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'owner_account_id');

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_related_acceptances FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('worker_account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_related_acceptances FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'worker_account_id');

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_review_batches_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('owner_account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_review_batches_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'owner_account_id');

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_review_outbox_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('owner_account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_review_outbox_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'owner_account_id');

CREATE TRIGGER taxonomy_check_standard_coverage BEFORE INSERT OR UPDATE ON private.work_taxonomy_standard_coverage FOR EACH ROW EXECUTE FUNCTION private.taxonomy_check_standard_coverage_v1();

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_worker_bindings_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('owner_account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_worker_bindings_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'owner_account_id');

CREATE TRIGGER worker_provider_capacity_bind_review_v1 BEFORE INSERT ON private.work_taxonomy_worker_bindings_v1 FOR EACH ROW EXECUTE FUNCTION private.worker_provider_capacity_bind_review_v1();

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_worker_capabilities FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('worker_account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_worker_capabilities FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'worker_account_id');

CREATE TRIGGER worker_ai_review_immutable BEFORE UPDATE ON private.worker_ai_reviews FOR EACH ROW EXECUTE FUNCTION private.ai_task_review_immutable();

CREATE TRIGGER taxonomy_enqueue_worker_saved_v1 AFTER INSERT ON private.worker_ai_saves FOR EACH ROW EXECUTE FUNCTION private.taxonomy_queue_review_after_save_v1();

CREATE TRIGGER taxonomy_pending_worker_save_v1 AFTER INSERT ON private.worker_ai_saves FOR EACH ROW EXECUTE FUNCTION private.taxonomy_pending_saved_event_v1();

CREATE TRIGGER worker_ai_area_source_continuity_v1 AFTER INSERT ON private.worker_ai_saves FOR EACH ROW EXECUTE FUNCTION private.worker_ai_area_source_continuity_v1();

CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.worker_execution_mode_choices FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('worker_account_id');

CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.worker_execution_mode_choices FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'worker_account_id');

CREATE TRIGGER pre_v3_closure_grant BEFORE INSERT OR UPDATE ON public.access_grants FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('PAIR', 'granted_by_account_id', 'granted_to_account_id');

CREATE TRIGGER pre_v3_safety_grant BEFORE INSERT OR UPDATE ON public.access_grants FOR EACH ROW EXECUTE FUNCTION private.safety_guard_interaction_write();

CREATE TRIGGER pre_v3_closure_proposal BEFORE INSERT OR UPDATE ON public.agreement_change_proposals FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('AGREEMENT', 'agreement_id');

CREATE TRIGGER pre_v3_safety_proposal BEFORE INSERT OR UPDATE ON public.agreement_change_proposals FOR EACH ROW EXECUTE FUNCTION private.safety_guard_interaction_write();

CREATE TRIGGER agreement_execution_set_updated_at BEFORE UPDATE ON public.agreement_execution FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER media_problem_evidence_v5 AFTER INSERT OR UPDATE OF problem_opened_at ON public.agreement_execution FOR EACH ROW EXECUTE FUNCTION private.capture_case_media_trigger_v5();

CREATE TRIGGER trg_auto_grant_exact_location_on_execution AFTER INSERT ON public.agreement_execution FOR EACH ROW EXECUTE FUNCTION private.auto_grant_exact_location_on_execution_v1();

CREATE CONSTRAINT TRIGGER agreement_photo_link_guard_v5 AFTER INSERT ON public.agreement_messages DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.agreement_photo_link_guard_v5();

CREATE TRIGGER agreement_photo_message_guard_v5 BEFORE INSERT OR UPDATE ON public.agreement_messages FOR EACH ROW EXECUTE FUNCTION private.agreement_photo_message_guard_v5();

CREATE CONSTRAINT TRIGGER agreement_voice_link_guard_v1 AFTER INSERT ON public.agreement_messages DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.agreement_voice_link_guard_v1();

CREATE TRIGGER agreement_voice_message_guard_v1 BEFORE INSERT OR UPDATE ON public.agreement_messages FOR EACH ROW EXECUTE FUNCTION private.agreement_voice_message_guard_v1();

CREATE TRIGGER chat_b3c_invalidation_after_message AFTER INSERT ON public.agreement_messages FOR EACH ROW EXECUTE FUNCTION private.agreement_message_invalidate_v1();

CREATE TRIGGER pre_v3_closure_message BEFORE INSERT ON public.agreement_messages FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('AGREEMENT', 'agreement_id');

CREATE TRIGGER pre_v3_safety_message BEFORE INSERT ON public.agreement_messages FOR EACH ROW EXECUTE FUNCTION private.safety_guard_interaction_write();

CREATE TRIGGER agreement_version_calendar_sync AFTER INSERT ON public.agreement_versions FOR EACH ROW EXECUTE FUNCTION private.tg_worker_calendar_version_insert();

CREATE TRIGGER media_agreement_snapshot_v5 AFTER INSERT ON public.agreement_versions FOR EACH ROW EXECUTE FUNCTION private.capture_agreement_media_trigger_v5();

CREATE TRIGGER pre_v3_closure_terms BEFORE INSERT OR UPDATE ON public.agreement_versions FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('AGREEMENT', 'agreement_id');

CREATE TRIGGER agreement_calendar_sync AFTER UPDATE OF current_version, status ON public.agreements FOR EACH ROW EXECUTE FUNCTION private.tg_worker_calendar_agreement_update();

CREATE CONSTRAINT TRIGGER agreements_require_connection_activation_trg AFTER INSERT ON public.agreements DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.require_connection_activation_for_new_agreement();

CREATE TRIGGER agreements_set_updated_at BEFORE UPDATE ON public.agreements FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER chat_b3c_invalidation_lifecycle AFTER UPDATE OF status, requester_account_id, worker_account_id ON public.agreements FOR EACH ROW EXECUTE FUNCTION private.agreement_invalidation_cleanup_v1();

CREATE TRIGGER pre_v3_closure_agreement BEFORE INSERT OR UPDATE ON public.agreements FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('PAIR', 'requester_account_id', 'worker_account_id');

CREATE TRIGGER pre_v3_safety_agreement BEFORE INSERT ON public.agreements FOR EACH ROW EXECUTE FUNCTION private.safety_guard_interaction_write();

CREATE TRIGGER v5_group_agreement_admission AFTER INSERT OR UPDATE OF status ON public.agreements FOR EACH ROW EXECUTE FUNCTION private.group_agreement_changed_v5();

CREATE TRIGGER guard_ai_proposal_write_trg BEFORE UPDATE ON public.ai_action_proposals FOR EACH ROW EXECUTE FUNCTION private.guard_ai_proposal_write();

CREATE TRIGGER guard_retention_ai_proposals_trg BEFORE INSERT OR DELETE OR UPDATE ON public.ai_action_proposals FOR EACH ROW EXECUTE FUNCTION private.guard_retention_ai_child();

CREATE TRIGGER guard_need_edit_base_marker_trg BEFORE INSERT OR UPDATE ON public.ai_conversations FOR EACH ROW EXECUTE FUNCTION private.guard_need_edit_base_marker();

CREATE TRIGGER guard_retention_ai_origin_trg BEFORE INSERT OR UPDATE ON public.ai_conversations FOR EACH ROW EXECUTE FUNCTION private.guard_retention_ai_origin();

CREATE TRIGGER pre_v3_closure_ai_conversation BEFORE INSERT OR UPDATE ON public.ai_conversations FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'account_id');

CREATE TRIGGER guard_retention_ai_messages_trg BEFORE INSERT OR DELETE OR UPDATE ON public.ai_messages FOR EACH ROW EXECUTE FUNCTION private.guard_retention_ai_child();

CREATE TRIGGER pre_v3_closure_ai_message BEFORE INSERT ON public.ai_messages FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('CONVERSATION', 'conversation_id');

INSERT INTO uskoci_lab.replay_progress(stage,source_sha256) VALUES (6,'d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d');

COMMIT;
