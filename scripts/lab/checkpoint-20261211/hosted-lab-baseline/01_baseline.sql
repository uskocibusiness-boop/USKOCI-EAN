-- LAB-only source preimage stage 1/7; source SHA256 d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d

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
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 0
    OR (0 > 0 AND NOT EXISTS (
      SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage = 0 AND source_sha256 = 'd761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d'
    ))
    OR EXISTS (SELECT 1 FROM uskoci_lab.replay_progress WHERE stage = 1)
  THEN RAISE EXCEPTION 'LAB_REPLAY_WRONG_TARGET_OR_ORDER'; END IF;
  IF EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_REPLAY_EXTERNAL_STATE_CHANGED'; END IF;
  IF EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname IN ('public','private','rls_private')
      AND c.relkind IN ('r','p','v','m','f','S','c')
      AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass
        AND d.objid=c.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  ) OR EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname IN ('public','private','rls_private')
      AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_proc'::regclass
        AND d.objid=p.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  ) THEN RAISE EXCEPTION 'LAB_REPLAY_TARGET_NOT_EMPTY'; END IF;
END $lab_guard$;

CREATE SCHEMA IF NOT EXISTS private AUTHORIZATION postgres;

CREATE SCHEMA IF NOT EXISTS rls_private AUTHORIZATION postgres;

DO $r01_default_reset$ DECLARE target record; principal oid; BEGIN

  IF EXISTS (SELECT 1 FROM pg_default_acl WHERE defaclrole='postgres'::regrole AND defaclnamespace=0) THEN

    RAISE EXCEPTION 'R01_UNEXPECTED_GLOBAL_POSTGRES_DEFAULT_ACL'; END IF;

  FOR target IN SELECT d.defaclobjtype AS kind,n.nspname AS schema,d.defaclacl AS acl

    FROM pg_default_acl d JOIN pg_namespace n ON n.oid=d.defaclnamespace

    WHERE d.defaclrole='postgres'::regrole AND n.nspname IN ('public','private','rls_private') LOOP

    IF target.kind NOT IN ('r','S','f') THEN RAISE EXCEPTION 'R01_UNSUPPORTED_APP_DEFAULT_ACL'; END IF;

    FOR principal IN SELECT DISTINCT grantee FROM aclexplode(target.acl) LOOP

      EXECUTE format('ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA %I REVOKE ALL PRIVILEGES ON %s FROM %s',

        target.schema,CASE target.kind WHEN 'r' THEN 'TABLES' WHEN 'S' THEN 'SEQUENCES' ELSE 'FUNCTIONS' END,

        CASE WHEN principal=0 THEN 'PUBLIC' ELSE quote_ident(pg_get_userbyid(principal)) END);

    END LOOP;

  END LOOP; END $r01_default_reset$;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT SELECT, UPDATE, USAGE ON SEQUENCES TO "postgres";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT SELECT, UPDATE, USAGE ON SEQUENCES TO "anon";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT SELECT, UPDATE, USAGE ON SEQUENCES TO "authenticated";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT SELECT, UPDATE, USAGE ON SEQUENCES TO "service_role";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT EXECUTE ON FUNCTIONS TO "postgres";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT EXECUTE ON FUNCTIONS TO "anon";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT EXECUTE ON FUNCTIONS TO "authenticated";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT EXECUTE ON FUNCTIONS TO "service_role";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLES TO "postgres";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLES TO "anon";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLES TO "authenticated";

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA "public" GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLES TO "service_role";

CREATE OR REPLACE FUNCTION private.taxonomy_normalize_v1(p_value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE PARALLEL SAFE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT btrim(regexp_replace(
   translate(
     replace(replace(replace(replace(replace(replace(lower(btrim(coalesce(p_value,''))),
       'ђ','dj'),'љ','lj'),'њ','nj'),'џ','dz'),'đ','dj'),'ß','ss'),
     'абвгдежзијклмнопрстћуфхцчшčćšž',
     'abvgdezzijklmnoprstcufhccsccsz'
   ),
   '[[:space:]]+', ' ', 'g'
 ))
$function$;

CREATE SEQUENCE "private"."gemini_debug_log_id_seq" AS integer START WITH 1 INCREMENT BY 1 MINVALUE 1 MAXVALUE 2147483647 CACHE 1 NO CYCLE;

CREATE SEQUENCE "public"."gemini_debug_log_id_seq" AS integer START WITH 1 INCREMENT BY 1 MINVALUE 1 MAXVALUE 2147483647 CACHE 1 NO CYCLE;

CREATE TABLE "private"."account_block_commands" (
  "actor_account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "target_account_id" uuid NOT NULL,
  "input_hash" text COLLATE "default" NOT NULL,
  "receipt" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."account_blocks" (
  "blocker_account_id" uuid NOT NULL,
  "blocked_account_id" uuid NOT NULL,
  "active" boolean NOT NULL,
  "revision" integer NOT NULL,
  "last_blocked_at" timestamp with time zone,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."account_closure_commands" (
  "account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "input_hash" text COLLATE "default" NOT NULL,
  "receipt" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."account_closure_requests" (
  "account_id" uuid NOT NULL,
  "id" uuid NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "revision" integer NOT NULL,
  "requested_at" timestamp with time zone NOT NULL,
  "prepared_at" timestamp with time zone,
  "preparation" jsonb NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "closed_at" timestamp with time zone,
  "execution_receipt" jsonb
);

CREATE TABLE "private"."account_lineage_events_v5" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "from_lineage" text COLLATE "default",
  "to_lineage" text COLLATE "default" NOT NULL,
  "reason" text COLLATE "default" NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL,
  "revision" integer NOT NULL,
  "recorded_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."account_lineage_v5" (
  "account_id" uuid NOT NULL,
  "lineage" text COLLATE "default" NOT NULL,
  "reason" text COLLATE "default" NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL,
  "revision" integer NOT NULL,
  "admitted_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."agreement_location_commands" (
  "actor_account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "agreement_version" integer NOT NULL,
  "kind" text COLLATE "default" NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "input_hash" text COLLATE "default" NOT NULL,
  "semantic_hash" text COLLATE "default",
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."agreement_location_points" (
  "actor_account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "latitude" double precision NOT NULL,
  "longitude" double precision NOT NULL,
  "accuracy_meters" double precision NOT NULL,
  "captured_at" timestamp with time zone NOT NULL,
  "shared_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."agreement_media_snapshots_v5" (
  "agreement_id" uuid NOT NULL,
  "agreement_version" integer NOT NULL,
  "account_id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "assets" jsonb NOT NULL,
  "content_sha256" text COLLATE "default" NOT NULL,
  "captured_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."agreement_mutual_cancellations_v1" (
  "id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "agreement_version" integer NOT NULL,
  "proposer_account_id" uuid NOT NULL,
  "responder_account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "message_id" uuid,
  "status" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "expires_at" timestamp with time zone NOT NULL,
  "responded_at" timestamp with time zone
);

CREATE TABLE "private"."agreement_personal_periods" (
  "agreement_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "starts_at" timestamp with time zone NOT NULL,
  "ends_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."agreement_photo_uploads_v5" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "agreement_version" integer NOT NULL,
  "client_request_id" uuid NOT NULL,
  "attempt_id" uuid NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "input_sha256" text COLLATE "default",
  "input_bytes" integer,
  "input_type" text COLLATE "default",
  "admitted_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL,
  "cancelled_at" timestamp with time zone,
  "sanitized_sha256" text COLLATE "default",
  "storage_path" text COLLATE "default",
  "width" integer,
  "height" integer,
  "byte_size" integer,
  "dispatch_state" text COLLATE "default" NOT NULL,
  "dispatch_outcome" text COLLATE "default",
  "attached_message_id" uuid
);

CREATE TABLE "private"."agreement_review_comments_v1" (
  "review_id" uuid NOT NULL,
  "author_account_id" uuid NOT NULL,
  "target_account_id" uuid NOT NULL,
  "comment" text COLLATE "default" NOT NULL,
  "comment_sha256" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "hidden_at" timestamp with time zone,
  "hidden_reason_code" text COLLATE "default"
);

CREATE TABLE "private"."agreement_reviews" (
  "id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "reviewer_account_id" uuid NOT NULL,
  "target_account_id" uuid NOT NULL,
  "rating" integer NOT NULL,
  "tags" text[] COLLATE "default" NOT NULL,
  "client_request_id" uuid NOT NULL,
  "input_hash" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."agreement_voice_uploads_v1" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "agreement_version" integer NOT NULL,
  "client_request_id" uuid NOT NULL,
  "attempt_id" uuid NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "input_sha256" text COLLATE "default",
  "input_bytes" integer,
  "input_type" text COLLATE "default",
  "admitted_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL,
  "cancelled_at" timestamp with time zone,
  "validated_sha256" text COLLATE "default",
  "storage_path" text COLLATE "default",
  "byte_size" integer,
  "duration_ms" integer,
  "dispatch_state" text COLLATE "default" NOT NULL,
  "dispatch_outcome" text COLLATE "default",
  "attached_message_id" uuid,
  "failure_reason" text COLLATE "default"
);

CREATE TABLE "private"."ai_need_open_commands" (
  "account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."ai_need_turn_commands" (
  "account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "turn_id" uuid NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "context_hash" text COLLATE "default",
  "attempt_id" uuid,
  "lease_expires_at" timestamp with time zone,
  "receipt" jsonb,
  "attempt_times" timestamp with time zone[] NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "provider_dispatched" boolean NOT NULL,
  "cancelled_at" timestamp with time zone,
  "prepared_input" jsonb,
  "prepared_input_sha256" text COLLATE "default",
  "prepared_at" timestamp with time zone,
  "prepared_reservation_id" uuid
);

CREATE TABLE "private"."ai_task_review_commands" (
  "review_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "attempt_id" uuid,
  "lease_expires_at" timestamp with time zone,
  "evaluation_binding" jsonb,
  "evaluation" jsonb,
  "evaluation_result_hash" text COLLATE "default",
  "published" jsonb,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."ai_task_review_pre_evaluations" (
  "account_id" uuid NOT NULL,
  "input_digest" text COLLATE "default" NOT NULL,
  "review_id" uuid NOT NULL,
  "policy_content_sha256" text COLLATE "default" NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "attempt_id" uuid NOT NULL,
  "lease_expires_at" timestamp with time zone NOT NULL,
  "outcome" text COLLATE "default",
  "rule_ids" text[] COLLATE "default" NOT NULL,
  "safe_reason_codes" text[] COLLATE "default" NOT NULL,
  "model_ref" text COLLATE "default",
  "created_at" timestamp with time zone NOT NULL,
  "settled_at" timestamp with time zone
);

CREATE TABLE "private"."ai_task_reviews" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "requester_profile_id" uuid NOT NULL,
  "source_hash" text COLLATE "default" NOT NULL,
  "policy_binding" jsonb NOT NULL,
  "envelope" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "expires_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."ai_test_accounts_v5" (
  "account_id" uuid NOT NULL,
  "admitted_at" timestamp with time zone NOT NULL,
  "retired_at" timestamp with time zone
);

CREATE TABLE "private"."ai_test_budget_v5" (
  "singleton" boolean NOT NULL,
  "enabled" boolean NOT NULL,
  "ceiling_microusd" bigint NOT NULL,
  "reserved_microusd" bigint NOT NULL,
  "price_valid_until" timestamp with time zone NOT NULL,
  "reservation_cap_enforced" boolean NOT NULL
);

CREATE TABLE "private"."ai_test_reservations_v5" (
  "id" uuid NOT NULL,
  "operation_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "kind" text COLLATE "default" NOT NULL,
  "max_cost_microusd" bigint NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "settled_microusd" bigint,
  "settlement_basis" text COLLATE "default",
  "settled_at" timestamp with time zone,
  "measured_audio_bytes" bigint,
  "measured_transcript_chars" integer
);

CREATE TABLE "private"."ai_test_usage_v5" (
  "operation_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "model" text COLLATE "default" NOT NULL,
  "prompt_tokens" integer NOT NULL,
  "output_tokens" integer NOT NULL,
  "total_tokens" integer NOT NULL,
  "recorded_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."capacity4_transaction_probe" (
  "phase" text COLLATE "default" NOT NULL,
  "transaction_id" bigint NOT NULL,
  "observed_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."classification_turn_hints" (
  "id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "draft_revision" bigint,
  "service" text COLLATE "default",
  "mode" text COLLATE "default",
  "ambiguity_prompt" text COLLATE "default" NOT NULL,
  "reason" text COLLATE "default",
  "created_at" timestamp with time zone NOT NULL,
  "consumed_at" timestamp with time zone
);

CREATE TABLE "private"."closure_actions_v5" (
  "id" uuid NOT NULL,
  "generation" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "kind" text COLLATE "default" NOT NULL,
  "bucket" text COLLATE "default",
  "object_path" text COLLATE "default",
  "attempt_id" uuid NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "dispatched_at" timestamp with time zone,
  "verified_at" timestamp with time zone,
  "evidence" text COLLATE "default"
);

CREATE TABLE "private"."closure_dataset_catalog_v5" (
  "data_class" text COLLATE "default" NOT NULL,
  "relations" text[] COLLATE "default" NOT NULL
);

CREATE TABLE "private"."closure_erasure_source_v5" (
  "singleton" boolean NOT NULL,
  "sha256" text COLLATE "default" NOT NULL
);

CREATE TABLE "private"."closure_executions_v5" (
  "account_id" uuid NOT NULL,
  "request_id" uuid NOT NULL,
  "generation" uuid NOT NULL,
  "policy_id" uuid,
  "policy_sha256" text COLLATE "default" NOT NULL,
  "binding" jsonb NOT NULL,
  "requested_at" timestamp with time zone NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "last_checked_at" timestamp with time zone,
  "closed_at" timestamp with time zone,
  "receipt" jsonb
);

CREATE TABLE "private"."closure_redaction_certificate_v5" (
  "backend_pid" integer NOT NULL,
  "transaction_id" bigint NOT NULL,
  "account_id" uuid NOT NULL,
  "generation" uuid NOT NULL,
  "action_id" uuid NOT NULL,
  "relation_oid" oid NOT NULL,
  "operation" text COLLATE "default" NOT NULL,
  "old_sha256" text COLLATE "default" NOT NULL,
  "patch" jsonb NOT NULL
);

CREATE TABLE "private"."closure_redaction_steps_v5" (
  "action_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "generation" uuid NOT NULL,
  "ordinal" integer NOT NULL,
  "relation_name" text COLLATE "default" NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "affected_rows" bigint NOT NULL,
  "verified_at" timestamp with time zone
);

CREATE TABLE "private"."closure_scope_sources_v5" (
  "account_id" uuid NOT NULL,
  "generation" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "source_kind" text COLLATE "default" NOT NULL,
  "source_id" text COLLATE "default" NOT NULL,
  "scope_author" uuid
);

CREATE TABLE "private"."closure_source_v5" (
  "singleton" boolean NOT NULL,
  "sha256" text COLLATE "default" NOT NULL
);

CREATE TABLE "private"."closure_start_commands_v5" (
  "account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "input_sha256" text COLLATE "default" NOT NULL,
  "receipt" jsonb NOT NULL
);

CREATE TABLE "private"."connection_activations" (
  "id" uuid NOT NULL,
  "requester_account_id" uuid NOT NULL,
  "beneficiary_account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "policy_key" text COLLATE "default" NOT NULL,
  "policy_version" integer NOT NULL,
  "policy_snapshot" jsonb NOT NULL,
  "activation_reason" text COLLATE "default" NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "selection_id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "response_id" uuid NOT NULL,
  "response_version" integer NOT NULL,
  "response_content_hash" text COLLATE "default" NOT NULL,
  "worker_account_id" uuid NOT NULL,
  "worker_profile_id" uuid NOT NULL,
  "units" integer NOT NULL,
  "platform_cost_rsd" integer NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."connection_policy_versions" (
  "policy_key" text COLLATE "default" NOT NULL,
  "version" integer NOT NULL,
  "beneficiary_role" text COLLATE "default" NOT NULL,
  "activation_reason" text COLLATE "default" NOT NULL,
  "charge_mode" text COLLATE "default" NOT NULL,
  "unit_basis" text COLLATE "default" NOT NULL,
  "platform_cost_rsd" integer NOT NULL,
  "policy_snapshot" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."data_export_artifacts" (
  "id" uuid NOT NULL,
  "receipt_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "attempt_number" integer NOT NULL,
  "policy_id" uuid NOT NULL,
  "policy_sha256" text COLLATE "default" NOT NULL,
  "policy_binding" jsonb NOT NULL,
  "snapshot_text" text COLLATE "default",
  "byte_length" bigint NOT NULL,
  "sha256" text COLLATE "default" NOT NULL,
  "md5" text COLLATE "default" NOT NULL,
  "object_path" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "lease_until" timestamp with time zone NOT NULL,
  "artifact_expires_at" timestamp with time zone NOT NULL,
  "snapshot_expires_at" timestamp with time zone NOT NULL,
  "verified_at" timestamp with time zone,
  "download_grant_id" uuid,
  "download_grant_expires_at" timestamp with time zone,
  "cleanup_not_before" timestamp with time zone NOT NULL,
  "cleanup_attempt_id" uuid,
  "cleanup_lease_until" timestamp with time zone,
  "cleanup_next_at" timestamp with time zone,
  "cleanup_deleted" boolean,
  "deleted_at" timestamp with time zone
);

CREATE TABLE "private"."dispatch_schedule" (
  "need_id" uuid NOT NULL,
  "next_run_at" timestamp with time zone NOT NULL,
  "locked_until" timestamp with time zone,
  "attempts" integer NOT NULL,
  "last_status" text COLLATE "default",
  "last_reason" text COLLATE "default",
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."gemini_debug_log" (
  "id" integer NOT NULL,
  "created_at" timestamp with time zone,
  "status" integer,
  "detail" text COLLATE "default"
);

CREATE TABLE "private"."geo_privacy_20261121_preimage" (
  "need_id" uuid NOT NULL,
  "public_topology" jsonb NOT NULL,
  "resolved_location" jsonb,
  "captured_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."group_conversations_v5" (
  "id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "requester_account_id" uuid NOT NULL,
  "sequence" bigint NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."group_memberships_v5" (
  "group_id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "profile_id" uuid NOT NULL,
  "joined_sequence" bigint NOT NULL,
  "ended_sequence" bigint,
  "joined_at" timestamp with time zone NOT NULL,
  "ended_at" timestamp with time zone
);

CREATE TABLE "private"."group_message_visibility_v5" (
  "message_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "read_at" timestamp with time zone
);

CREATE TABLE "private"."group_messages_v5" (
  "id" uuid NOT NULL,
  "group_id" uuid NOT NULL,
  "sequence" bigint NOT NULL,
  "sender_account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "body" text COLLATE "default" NOT NULL,
  "body_sha256" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."legal_document_versions" (
  "id" uuid NOT NULL,
  "document_kind" text COLLATE "default" NOT NULL,
  "version_label" text COLLATE "default" NOT NULL,
  "content_sha256" text COLLATE "default" NOT NULL,
  "public_url" text COLLATE "default" NOT NULL,
  "published_at" timestamp with time zone NOT NULL,
  "effective_at" timestamp with time zone NOT NULL,
  "retired_at" timestamp with time zone,
  "is_active" boolean NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."location_market_configs" (
  "country_code" text COLLATE "default" NOT NULL,
  "product_status" text COLLATE "default" NOT NULL,
  "default_currency_code" text COLLATE "default" NOT NULL,
  "default_language_tag" text COLLATE "default" NOT NULL,
  "default_timezone" text COLLATE "default" NOT NULL
);

CREATE TABLE "private"."marketplace_audit_log" (
  "id" bigint GENERATED BY DEFAULT AS IDENTITY (SEQUENCE NAME "private"."marketplace_audit_log_id_seq" START WITH 1 INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 CACHE 1 NO CYCLE) NOT NULL,
  "actor_user_id" uuid,
  "event_type" text COLLATE "default" NOT NULL,
  "entity_type" text COLLATE "default" NOT NULL,
  "entity_id" uuid,
  "entity_version" integer,
  "detail" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."marketplace_config" (
  "key" text COLLATE "default" NOT NULL,
  "value" jsonb NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."media_evidence_gaps_v5" (
  "account_id" uuid NOT NULL,
  "source_kind" text COLLATE "default" NOT NULL,
  "source_id" uuid NOT NULL,
  "reason" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."media_evidence_refs_v5" (
  "asset_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "source_kind" text COLLATE "default" NOT NULL,
  "source_id" uuid NOT NULL,
  "source_version" bigint NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."need_draft_save_commands" (
  "account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "conversation_id" uuid NOT NULL,
  "requester_profile_id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "result" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."need_edit_commands" (
  "requester_account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "need_id" uuid NOT NULL,
  "from_revision" integer NOT NULL,
  "to_revision" integer NOT NULL,
  "revision_event_id" uuid NOT NULL,
  "result" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."need_fact_registry" (
  "fact_key" text COLLATE "default" NOT NULL,
  "schema_version" text COLLATE "default" NOT NULL,
  "value_type" text COLLATE "default" NOT NULL,
  "required_for_draft" boolean NOT NULL,
  "privacy_class" text COLLATE "default" NOT NULL,
  "material" boolean NOT NULL,
  "target_owner" text COLLATE "default" NOT NULL
);

CREATE TABLE "private"."need_publication_decisions" (
  "id" uuid NOT NULL,
  "decision_sequence" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME "private"."need_publication_decisions_decision_sequence_seq" START WITH 1 INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 CACHE 1 NO CYCLE) NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "fingerprint_schema_version" text COLLATE "default" NOT NULL,
  "canonical_fingerprint" text COLLATE "default" NOT NULL,
  "private_materiality_marker" text COLLATE "default" NOT NULL,
  "public_geography_snapshot" jsonb NOT NULL,
  "public_media_refs" text[] COLLATE "default" NOT NULL,
  "policy_bundle_id" uuid NOT NULL,
  "policy_id" text COLLATE "default" NOT NULL,
  "policy_version" integer NOT NULL,
  "jurisdiction" text COLLATE "default" NOT NULL,
  "rule_ids" text[] COLLATE "default" NOT NULL,
  "rule_provenance_snapshot" jsonb NOT NULL,
  "outcome" text COLLATE "default" NOT NULL,
  "safe_reason_codes" text[] COLLATE "default" NOT NULL,
  "decision_source" text COLLATE "default" NOT NULL,
  "provider_ref" text COLLATE "default",
  "model_ref" text COLLATE "default",
  "reviewer_provenance" jsonb NOT NULL,
  "service_provenance" jsonb NOT NULL,
  "decision_identity" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."need_publish_commands" (
  "requester_account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "need_id" uuid NOT NULL,
  "expected_revision" integer NOT NULL,
  "decision_id" uuid NOT NULL,
  "decision_sequence" bigint NOT NULL,
  "canonical_fingerprint" text COLLATE "default" NOT NULL,
  "policy_bundle_id" uuid NOT NULL,
  "_r01_dropped_ordinal_10" integer,
  "result" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."need_revision_events" (
  "id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "from_revision" integer NOT NULL,
  "to_revision" integer NOT NULL,
  "from_status" text COLLATE "default" NOT NULL,
  "previous_material_snapshot" jsonb NOT NULL,
  "new_material_snapshot" jsonb NOT NULL,
  "created_by_account_id" uuid NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."owned_media_assets" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "scope" text COLLATE "default" NOT NULL,
  "conversation_id" uuid,
  "profile_id" uuid,
  "client_request_id" uuid NOT NULL,
  "input_sha256" text COLLATE "default",
  "input_bytes" integer,
  "input_type" text COLLATE "default",
  "state" text COLLATE "default" NOT NULL,
  "attempt_id" uuid NOT NULL,
  "selected" boolean NOT NULL,
  "dispatch_state" text COLLATE "default" NOT NULL,
  "dispatch_outcome" text COLLATE "default",
  "avatar_source_marker" text COLLATE "default",
  "avatar_apply_receipt" jsonb,
  "sanitized_sha256" text COLLATE "default",
  "storage_path" text COLLATE "default",
  "width" integer,
  "height" integer,
  "byte_size" integer,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."preselection_qa_answer_versions" (
  "id" uuid NOT NULL,
  "question_id" uuid NOT NULL,
  "answer_version" integer NOT NULL,
  "answer_text" text COLLATE "default" NOT NULL,
  "answer_fingerprint" text COLLATE "default" NOT NULL,
  "answered_by_account_id" uuid NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."preselection_qa_commands" (
  "actor_account_id" uuid NOT NULL,
  "request_id" uuid NOT NULL,
  "command_type" text COLLATE "default" NOT NULL,
  "semantic_hash" text COLLATE "default" NOT NULL,
  "result" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."preselection_qa_materiality_decisions" (
  "id" uuid NOT NULL,
  "question_id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "answer_fingerprint" text COLLATE "default" NOT NULL,
  "materiality" text COLLATE "default" NOT NULL,
  "decision_source" text COLLATE "default" NOT NULL,
  "service_provenance" jsonb NOT NULL,
  "decision_identity" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."preselection_qa_policy_decisions" (
  "id" uuid NOT NULL,
  "subject_kind" text COLLATE "default" NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "question_id" uuid,
  "content_fingerprint" text COLLATE "default" NOT NULL,
  "policy_bundle_id" uuid NOT NULL,
  "policy_id" text COLLATE "default" NOT NULL,
  "policy_version" integer NOT NULL,
  "jurisdiction" text COLLATE "default" NOT NULL,
  "rule_ids" text[] COLLATE "default" NOT NULL,
  "rule_provenance_snapshot" jsonb NOT NULL,
  "outcome" text COLLATE "default" NOT NULL,
  "safe_reason_codes" text[] COLLATE "default" NOT NULL,
  "decision_source" text COLLATE "default" NOT NULL,
  "service_provenance" jsonb NOT NULL,
  "decision_identity" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."preselection_qa_questions" (
  "id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "asker_account_id" uuid NOT NULL,
  "question_text" text COLLATE "default" NOT NULL,
  "question_fingerprint" text COLLATE "default" NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "answered_at" timestamp with time zone,
  "ignored_at" timestamp with time zone,
  "reported_at" timestamp with time zone
);

CREATE TABLE "private"."processor_map_entries" (
  "id" uuid NOT NULL,
  "map_id" uuid NOT NULL,
  "provider_code" text COLLATE "default" NOT NULL,
  "legal_entity_name" text COLLATE "default" NOT NULL,
  "legal_role" text COLLATE "default" NOT NULL,
  "purpose" text COLLATE "default" NOT NULL,
  "data_categories" jsonb NOT NULL,
  "processing_regions" text COLLATE "default" NOT NULL,
  "cross_border_transfer" boolean NOT NULL,
  "transfer_mechanism" text COLLATE "default" NOT NULL,
  "dpa_reference" text COLLATE "default" NOT NULL,
  "privacy_notice_url" text COLLATE "default" NOT NULL,
  "retention_deletion_terms" text COLLATE "default" NOT NULL,
  "subprocessor_terms" text COLLATE "default" NOT NULL,
  "legal_basis_reference" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."processor_map_sets" (
  "id" uuid NOT NULL,
  "map_version" text COLLATE "default" NOT NULL,
  "counsel_reference" text COLLATE "default" NOT NULL,
  "effective_at" timestamp with time zone NOT NULL,
  "retired_at" timestamp with time zone,
  "published_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."processor_provider_inventory" (
  "code" text COLLATE "default" NOT NULL,
  "display_name" text COLLATE "default" NOT NULL,
  "technical_purpose" text COLLATE "default" NOT NULL,
  "physical_evidence" text COLLATE "default" NOT NULL,
  "required_current" boolean NOT NULL,
  "active" boolean NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."provider_capacity_declarations_v1" (
  "account_id" uuid NOT NULL,
  "revision" integer NOT NULL,
  "capacity" text COLLATE "default" NOT NULL,
  "client_request_id" uuid NOT NULL,
  "declared_at" timestamp with time zone NOT NULL,
  "category_id" uuid,
  "previous_revision" integer,
  "declaration_scope" text COLLATE "default" NOT NULL
);

CREATE TABLE "private"."publication_policy_bundles" (
  "id" uuid NOT NULL,
  "policy_id" text COLLATE "default" NOT NULL,
  "version" integer NOT NULL,
  "jurisdiction" text COLLATE "default" NOT NULL,
  "is_reviewed" boolean NOT NULL,
  "is_complete" boolean NOT NULL,
  "is_active" boolean NOT NULL,
  "review_provenance" jsonb NOT NULL,
  "reviewed_at" timestamp with time zone,
  "effective_from" timestamp with time zone,
  "effective_until" timestamp with time zone,
  "activated_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."publication_policy_rule_refs" (
  "bundle_id" uuid NOT NULL,
  "rule_id" text COLLATE "default" NOT NULL,
  "rule_provenance" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."push_runtime_readiness" (
  "singleton" boolean NOT NULL,
  "sender_version" text COLLATE "default" NOT NULL,
  "observation" text COLLATE "default" NOT NULL,
  "observed_at" timestamp with time zone NOT NULL,
  "last_success_at" timestamp with time zone
);

CREATE TABLE "private"."qa_ai_commands" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "command_type" text COLLATE "default" NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "question_id" uuid,
  "text_sha256" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "content_fingerprint" text COLLATE "default",
  "source_hash" text COLLATE "default",
  "policy_bundle_id" uuid,
  "policy_hash" text COLLATE "default",
  "state" text COLLATE "default" NOT NULL,
  "attempt_id" uuid,
  "lease_expires_at" timestamp with time zone,
  "provider_dispatched" boolean NOT NULL,
  "outcome" text COLLATE "default",
  "materiality" text COLLATE "default",
  "rule_ids" text[] COLLATE "default" NOT NULL,
  "safe_reason_codes" text[] COLLATE "default" NOT NULL,
  "policy_decision_id" uuid,
  "materiality_decision_id" uuid,
  "output_hash" text COLLATE "default",
  "receipt" jsonb,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."remaining_search_close_commands" (
  "requester_account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "result" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."requester_identity_commands" (
  "account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "profile_id" uuid NOT NULL,
  "input_hash" text COLLATE "default" NOT NULL,
  "receipt" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."response_application_snapshots" (
  "response_id" uuid NOT NULL,
  "response_version" integer NOT NULL,
  "snapshot_schema" text COLLATE "default" NOT NULL,
  "worker_profile_id" uuid NOT NULL,
  "worker_team_capacity" integer NOT NULL,
  "covered_slots" integer NOT NULL,
  "need_required_slots" integer NOT NULL,
  "need_selected_slots_before_submit" integer NOT NULL,
  "need_remaining_slots_before_submit" integer NOT NULL,
  "pricing_mode" text COLLATE "default" NOT NULL,
  "requester_price_rsd" integer,
  "worker_skills" text[] COLLATE "default" NOT NULL,
  "worker_tools" text[] COLLATE "default" NOT NULL,
  "worker_licenses" text[] COLLATE "default" NOT NULL,
  "worker_vehicles" text[] COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "provider_capacity" text COLLATE "default",
  "provider_capacity_revision" integer,
  "provider_capacity_category_id" uuid,
  "execution_scope" text COLLATE "default"
);

CREATE TABLE "private"."response_decline_commands" (
  "requester_account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "response_id" uuid NOT NULL,
  "response_version" integer NOT NULL,
  "result" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."response_revision_resolution_commands" (
  "worker_account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "response_id" uuid NOT NULL,
  "result" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."response_submit_commands" (
  "worker_account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "response_id" uuid NOT NULL,
  "response_version" integer NOT NULL,
  "result" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."response_withdraw_commands" (
  "worker_account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "response_id" uuid NOT NULL,
  "response_version" integer NOT NULL,
  "result" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."retention_data_classes" (
  "code" text COLLATE "default" NOT NULL,
  "description" text COLLATE "default" NOT NULL,
  "required" boolean NOT NULL,
  "active" boolean NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."retention_holds" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "hold_key" text COLLATE "default" NOT NULL,
  "conversation_id" uuid,
  "active" boolean NOT NULL,
  "revision" bigint NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."retention_jobs" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "dataset" text COLLATE "default" NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "attempt_id" uuid NOT NULL,
  "attempt_number" integer NOT NULL,
  "lease_until" timestamp with time zone NOT NULL,
  "policy_id" uuid NOT NULL,
  "policy_sha256" text COLLATE "default" NOT NULL,
  "source_sha256" text COLLATE "default" NOT NULL,
  "due_at" timestamp with time zone NOT NULL,
  "next_attempt_at" timestamp with time zone,
  "last_code" text COLLATE "default",
  "result" jsonb,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."retention_policy_rules" (
  "id" uuid NOT NULL,
  "policy_id" uuid NOT NULL,
  "data_class" text COLLATE "default" NOT NULL,
  "purpose" text COLLATE "default" NOT NULL,
  "retention_period_text" text COLLATE "default" NOT NULL,
  "deletion_trigger" text COLLATE "default" NOT NULL,
  "exception_rule" text COLLATE "default" NOT NULL,
  "legal_basis_reference" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."retention_policy_sets" (
  "id" uuid NOT NULL,
  "policy_version" text COLLATE "default" NOT NULL,
  "counsel_reference" text COLLATE "default" NOT NULL,
  "effective_at" timestamp with time zone NOT NULL,
  "retired_at" timestamp with time zone,
  "published_at" timestamp with time zone NOT NULL,
  "export_delivery" jsonb,
  "retention_execution" jsonb,
  "account_closure_execution" jsonb
);

CREATE TABLE "private"."retention_scan_cursors" (
  "scope_id" uuid NOT NULL,
  "abandoned_at" timestamp with time zone,
  "conversation_id" uuid
);

CREATE TABLE "private"."rs_district_boundary" (
  "code" text COLLATE "default" NOT NULL,
  "name" text COLLATE "default" NOT NULL,
  "geom" extensions.geometry(MultiPolygon,4326) NOT NULL
);

CREATE TABLE "private"."safety_reports" (
  "id" uuid NOT NULL,
  "reporter_account_id" uuid NOT NULL,
  "target_account_id" uuid NOT NULL,
  "need_id" uuid,
  "agreement_id" uuid,
  "category" text COLLATE "default" NOT NULL,
  "reason" text COLLATE "default" NOT NULL,
  "narrative" text COLLATE "default" NOT NULL,
  "client_request_id" uuid NOT NULL,
  "input_hash" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "status" text COLLATE "default" NOT NULL
);

CREATE TABLE "private"."selection_commands" (
  "requester_account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_hash" text COLLATE "default" NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "response_id" uuid NOT NULL,
  "response_version" integer NOT NULL,
  "response_content_hash" text COLLATE "default" NOT NULL,
  "covered_slots" integer NOT NULL,
  "selection_id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."support_appeals_v5" (
  "id" uuid NOT NULL,
  "case_id" uuid NOT NULL,
  "decision_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "decision_result_id" uuid,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."support_cases_v5" (
  "id" uuid NOT NULL,
  "case_number" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME "private"."support_cases_v5_case_number_seq" START WITH 1 INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 CACHE 1 NO CYCLE) NOT NULL,
  "account_id" uuid NOT NULL,
  "channel" text COLLATE "default" NOT NULL,
  "topic" text COLLATE "default" NOT NULL,
  "title" text COLLATE "default" NOT NULL,
  "desired_outcome" text COLLATE "default",
  "context" jsonb NOT NULL,
  "safety_report_id" uuid,
  "status" text COLLATE "default" NOT NULL,
  "revision" integer NOT NULL,
  "sequence" bigint NOT NULL,
  "ordinary" boolean NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."support_commands_v5" (
  "account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "kind" text COLLATE "default",
  "input_sha256" text COLLATE "default",
  "expected_revision" integer,
  "state" text COLLATE "default" NOT NULL,
  "case_id" uuid,
  "receipt" jsonb,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."support_decisions_v5" (
  "id" uuid NOT NULL,
  "case_id" uuid NOT NULL,
  "case_revision" integer NOT NULL,
  "operator_account_id" uuid NOT NULL,
  "grant_revision" integer NOT NULL,
  "outcome" text COLLATE "default" NOT NULL,
  "reason_code" text COLLATE "default" NOT NULL,
  "explanation" text COLLATE "default" NOT NULL,
  "effect" text COLLATE "default" NOT NULL,
  "evidence_ids" uuid[] NOT NULL,
  "prior_decision_id" uuid,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."support_events_v5" (
  "id" uuid NOT NULL,
  "case_id" uuid NOT NULL,
  "sequence" bigint NOT NULL,
  "actor_account_id" uuid NOT NULL,
  "author_role" text COLLATE "default" NOT NULL,
  "kind" text COLLATE "default" NOT NULL,
  "body" text COLLATE "default",
  "decision_id" uuid,
  "appeal_id" uuid,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."support_evidence_v5" (
  "id" uuid NOT NULL,
  "case_id" uuid NOT NULL,
  "event_id" uuid NOT NULL,
  "submitted_by_account_id" uuid NOT NULL,
  "source_kind" text COLLATE "default" NOT NULL,
  "source_id" uuid NOT NULL,
  "source_revision" integer,
  "snapshot" jsonb NOT NULL,
  "snapshot_sha256" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."support_grant_commands_v5" (
  "client_request_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "input_sha256" text COLLATE "default" NOT NULL,
  "receipt" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."support_operator_audit_v5" (
  "id" uuid NOT NULL,
  "actor_account_id" uuid NOT NULL,
  "action" text COLLATE "default" NOT NULL,
  "case_id" uuid,
  "grant_revision" integer NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."support_operator_grants_v5" (
  "singleton" boolean NOT NULL,
  "account_id" uuid NOT NULL,
  "purpose" text COLLATE "default" NOT NULL,
  "active" boolean NOT NULL,
  "revision" integer NOT NULL,
  "granted_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."support_read_markers_v5" (
  "account_id" uuid NOT NULL,
  "case_id" uuid NOT NULL,
  "sequence" bigint NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."taxonomy_confirmed_worker_modes_v1" (
  "worker_account_id" uuid NOT NULL,
  "category_id" uuid NOT NULL,
  "execution_scope" text COLLATE "default" NOT NULL,
  "source_review_id" uuid NOT NULL,
  "source_request_key" uuid NOT NULL,
  "confirmed_at" timestamp with time zone NOT NULL,
  "active" boolean NOT NULL,
  "handoff" jsonb
);

CREATE TABLE "private"."taxonomy_match_scope_control_v1" (
  "singleton" boolean NOT NULL,
  "enabled" boolean NOT NULL
);

CREATE TABLE "private"."work_taxonomy_admissions_v1" (
  "id" uuid NOT NULL,
  "request_key" uuid NOT NULL,
  "owner_account_id" uuid NOT NULL,
  "purpose" text COLLATE "default" NOT NULL,
  "source_review_id" uuid NOT NULL,
  "source_review_digest" text COLLATE "default" NOT NULL,
  "plan" jsonb NOT NULL,
  "plan_digest" text COLLATE "default" NOT NULL,
  "catalog_version" bigint NOT NULL,
  "catalog_fingerprint" text COLLATE "default" NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "approved_at" timestamp with time zone,
  "committed_at" timestamp with time zone,
  "result" jsonb,
  "expires_at" timestamp with time zone NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_aliases" (
  "id" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME "private"."work_taxonomy_aliases_id_seq" START WITH 1 INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 CACHE 1 NO CYCLE) NOT NULL,
  "category_id" uuid NOT NULL,
  "locale" text COLLATE "default" NOT NULL,
  "label" text COLLATE "default" NOT NULL,
  "normalized_key" text COLLATE "default" GENERATED ALWAYS AS (private.taxonomy_normalize_v1(label)) STORED,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_audit" (
  "id" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME "private"."work_taxonomy_audit_id_seq" START WITH 1 INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 CACHE 1 NO CYCLE) NOT NULL,
  "action" text COLLATE "default" NOT NULL,
  "category_id" uuid,
  "normalized_key" text COLLATE "default" NOT NULL,
  "catalog_version" bigint NOT NULL,
  "source_ref" text COLLATE "default",
  "at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_binding_control_v1" (
  "singleton" boolean NOT NULL,
  "enabled" boolean NOT NULL
);

CREATE TABLE "private"."work_taxonomy_categories" (
  "id" uuid NOT NULL,
  "canonical_key" text COLLATE "default" NOT NULL,
  "label" text COLLATE "default" NOT NULL,
  "parent_id" uuid,
  "state" text COLLATE "default" NOT NULL,
  "source" text COLLATE "default" NOT NULL,
  "catalog_version" bigint NOT NULL,
  "superseded_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "node_kind" text COLLATE "default"
);

CREATE TABLE "private"."work_taxonomy_category_modes" (
  "category_id" uuid NOT NULL,
  "execution_scope" text COLLATE "default" NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL,
  "mapped_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_control" (
  "singleton" boolean NOT NULL,
  "auto_registration_enabled" boolean NOT NULL,
  "max_auto_creates_per_hour" integer NOT NULL,
  "catalog_version" bigint NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_gemini_turn_hints_v1" (
  "id" uuid NOT NULL,
  "purpose" text COLLATE "default" NOT NULL,
  "account_id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "turn_id" uuid NOT NULL,
  "attempt_id" uuid NOT NULL,
  "source_fingerprint" text COLLATE "default" NOT NULL,
  "catalog_version" bigint NOT NULL,
  "proposals" jsonb NOT NULL,
  "payload_digest" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "catalog_resolution" jsonb
);

CREATE TABLE "private"."work_taxonomy_legacy_kind_map" (
  "legacy_kind" text COLLATE "default" NOT NULL,
  "category_id" uuid NOT NULL,
  "authority" text COLLATE "default" NOT NULL,
  "family_only" boolean NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL,
  "mapped_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_need_bindings_v1" (
  "owner_account_id" uuid NOT NULL,
  "request_key" uuid NOT NULL,
  "source_review_id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "category_id" uuid NOT NULL,
  "catalog_version" bigint NOT NULL,
  "result" jsonb NOT NULL,
  "bound_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_need_skills" (
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "category_id" uuid NOT NULL
);

CREATE TABLE "private"."work_taxonomy_need_snapshots" (
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "category_id" uuid,
  "catalog_version" bigint NOT NULL,
  "reviewed_by_requester" boolean NOT NULL,
  "source" text COLLATE "default" NOT NULL,
  "classification_state" text COLLATE "default" NOT NULL,
  "original_category" text COLLATE "default",
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_pending_control_v1" (
  "singleton" boolean NOT NULL,
  "enabled" boolean NOT NULL
);

CREATE TABLE "private"."work_taxonomy_pending_reviews_v1" (
  "id" uuid NOT NULL,
  "owner_account_id" uuid NOT NULL,
  "request_key" uuid NOT NULL,
  "source_review_id" uuid NOT NULL,
  "purpose" text COLLATE "default" NOT NULL,
  "classification_state" text COLLATE "default" NOT NULL,
  "resolution_state" text COLLATE "default" NOT NULL,
  "saved_at" timestamp with time zone NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_related_acceptances" (
  "worker_account_id" uuid NOT NULL,
  "source_category_id" uuid NOT NULL,
  "target_category_id" uuid NOT NULL,
  "explicitly_confirmed_at" timestamp with time zone NOT NULL,
  "relationship_version" bigint NOT NULL
);

CREATE TABLE "private"."work_taxonomy_relations" (
  "source_id" uuid NOT NULL,
  "target_id" uuid NOT NULL,
  "relation" text COLLATE "default" NOT NULL,
  "verification" text COLLATE "default" NOT NULL,
  "evidence_ref" text COLLATE "default",
  "version" bigint NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_review_batches_v1" (
  "id" uuid NOT NULL,
  "owner_account_id" uuid NOT NULL,
  "request_key" uuid NOT NULL,
  "purpose" text COLLATE "default" NOT NULL,
  "source_review_id" uuid NOT NULL,
  "review_digest" text COLLATE "default" NOT NULL,
  "plans_digest" text COLLATE "default" NOT NULL,
  "plans" jsonb NOT NULL,
  "catalog_version" bigint NOT NULL,
  "result" jsonb NOT NULL,
  "committed_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_review_outbox_control_v1" (
  "singleton" boolean NOT NULL,
  "enabled" boolean NOT NULL
);

CREATE TABLE "private"."work_taxonomy_review_outbox_v1" (
  "id" uuid NOT NULL,
  "owner_account_id" uuid NOT NULL,
  "request_key" uuid NOT NULL,
  "source_review_id" uuid NOT NULL,
  "purpose" text COLLATE "default" NOT NULL,
  "plans" jsonb NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "attempts" integer NOT NULL,
  "lease_token" uuid,
  "lease_until" timestamp with time zone,
  "retry_after" timestamp with time zone NOT NULL,
  "error_code" text COLLATE "default",
  "result" jsonb,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "binding_state" text COLLATE "default" NOT NULL,
  "binding_attempts" integer NOT NULL,
  "binding_retry_after" timestamp with time zone NOT NULL,
  "binding_error_code" text COLLATE "default",
  "binding_result" jsonb
);

CREATE TABLE "private"."work_taxonomy_risk_actions" (
  "normalized_action" text COLLATE "default" NOT NULL,
  "policy_version" bigint NOT NULL,
  "enabled" boolean NOT NULL
);

CREATE TABLE "private"."work_taxonomy_risk_rules" (
  "id" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME "private"."work_taxonomy_risk_rules_id_seq" START WITH 1 INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 CACHE 1 NO CYCLE) NOT NULL,
  "pattern" text COLLATE "default" NOT NULL,
  "decision" text COLLATE "default" NOT NULL,
  "policy_version" bigint NOT NULL,
  "enabled" boolean NOT NULL
);

CREATE TABLE "private"."work_taxonomy_sentence_prefixes" (
  "normalized_prefix" text COLLATE "default" NOT NULL,
  "provenance_ref" text COLLATE "default" NOT NULL
);

CREATE TABLE "private"."work_taxonomy_service_meanings" (
  "category_id" uuid NOT NULL,
  "canonical_action" text COLLATE "default" NOT NULL,
  "canonical_object" text COLLATE "default" NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL,
  "verified_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_service_scopes" (
  "category_id" uuid NOT NULL,
  "normalized_scope" text COLLATE "default" NOT NULL,
  "scope_role" text COLLATE "default" NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL
);

CREATE TABLE "private"."work_taxonomy_service_verbs" (
  "category_id" uuid NOT NULL,
  "normalized_action" text COLLATE "default" NOT NULL,
  "source_ref" text COLLATE "default" NOT NULL
);

CREATE TABLE "private"."work_taxonomy_standard_coverage" (
  "parent_category_id" uuid NOT NULL,
  "child_category_id" uuid NOT NULL,
  "verification" text COLLATE "default" NOT NULL,
  "evidence_ref" text COLLATE "default" NOT NULL,
  "reviewed_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_worker_bindings_v1" (
  "owner_account_id" uuid NOT NULL,
  "request_key" uuid NOT NULL,
  "source_review_id" uuid NOT NULL,
  "profile_id" uuid NOT NULL,
  "catalog_version" bigint NOT NULL,
  "result" jsonb NOT NULL,
  "bound_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."work_taxonomy_worker_capabilities" (
  "worker_account_id" uuid NOT NULL,
  "category_id" uuid NOT NULL,
  "confirmed_at" timestamp with time zone NOT NULL,
  "allow_related_offers" boolean NOT NULL,
  "excluded" boolean NOT NULL,
  "origin" text COLLATE "default" NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."worker_ai_reviews" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "revision" integer NOT NULL,
  "base_hash" text COLLATE "default" NOT NULL,
  "envelope" jsonb NOT NULL,
  "expires_at" timestamp with time zone NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."worker_ai_saves" (
  "review_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "receipt" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."worker_ai_sessions" (
  "conversation_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "open_request_id" uuid NOT NULL,
  "profile_id" uuid NOT NULL,
  "base_hash" text COLLATE "default" NOT NULL,
  "candidate" jsonb NOT NULL,
  "revision" integer NOT NULL,
  "safety" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "provider_capacity_draft" jsonb NOT NULL
);

CREATE TABLE "private"."worker_ai_turns" (
  "turn_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "client_request_id" uuid NOT NULL,
  "body_hash" text COLLATE "default" NOT NULL,
  "source_revision" integer NOT NULL,
  "attempt_id" uuid NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "lease_expires_at" timestamp with time zone NOT NULL,
  "completion_hash" text COLLATE "default",
  "created_at" timestamp with time zone NOT NULL,
  "provider_dispatched" boolean NOT NULL,
  "cancelled_at" timestamp with time zone,
  "user_message_id" uuid,
  "prepared_input" jsonb,
  "prepared_input_sha256" text COLLATE "default",
  "prepared_at" timestamp with time zone,
  "prepared_reservation_id" uuid
);

CREATE TABLE "private"."worker_calendar_events" (
  "id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "worker_account_id" uuid NOT NULL,
  "worker_profile_id" uuid NOT NULL,
  "agreement_version" integer NOT NULL,
  "starts_at" timestamp with time zone NOT NULL,
  "ends_at" timestamp with time zone NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "agreement_status" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."worker_calendar_serialization" (
  "worker_profile_id" uuid NOT NULL,
  "touched_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."worker_execution_mode_choices" (
  "worker_profile_id" uuid NOT NULL,
  "worker_account_id" uuid NOT NULL,
  "modes" text[] COLLATE "default" NOT NULL,
  "consent_source" text COLLATE "default" NOT NULL,
  "confirmed_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."access_grants" (
  "id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "channel" text COLLATE "default" NOT NULL,
  "granted_by_account_id" uuid NOT NULL,
  "granted_to_account_id" uuid NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "granted_at" timestamp with time zone NOT NULL,
  "revoked_at" timestamp with time zone,
  "expires_at" timestamp with time zone
);

CREATE TABLE "public"."account_legal_acceptance_events" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "request_id" text COLLATE "default" NOT NULL,
  "terms_document_id" uuid NOT NULL,
  "terms_version_label" text COLLATE "default" NOT NULL,
  "terms_content_sha256" text COLLATE "default" NOT NULL,
  "privacy_document_id" uuid NOT NULL,
  "privacy_version_label" text COLLATE "default" NOT NULL,
  "privacy_content_sha256" text COLLATE "default" NOT NULL,
  "acceptance_context" text COLLATE "default" NOT NULL,
  "accepted_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."agreement_change_proposals" (
  "id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "base_version" integer NOT NULL,
  "proposed_terms" jsonb NOT NULL,
  "content_hash" text COLLATE "default" NOT NULL,
  "reason" text COLLATE "default",
  "client_request_id" text COLLATE "default" NOT NULL,
  "proposed_by_account_id" uuid NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "responded_by_account_id" uuid,
  "responded_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."agreement_execution" (
  "agreement_id" uuid NOT NULL,
  "agreement_version" integer NOT NULL,
  "mode" text COLLATE "default" NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "worker_marked_done_at" timestamp with time zone,
  "requester_deadline_at" timestamp with time zone,
  "problem_opened_at" timestamp with time zone,
  "completed_at" timestamp with time zone,
  "updated_at" timestamp with time zone NOT NULL,
  "problem_narrative" text COLLATE "default",
  "problem_opened_by" uuid
);

CREATE TABLE "public"."agreement_invalidations_v1" (
  "agreement_id" uuid NOT NULL,
  "revision" bigint NOT NULL
);

CREATE TABLE "public"."agreement_messages" (
  "id" uuid NOT NULL,
  "agreement_id" uuid NOT NULL,
  "agreement_version" integer NOT NULL,
  "sender_account_id" uuid NOT NULL,
  "body" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "read_at" timestamp with time zone,
  "client_message_id" text COLLATE "default",
  "photo_asset_ids" uuid[] NOT NULL,
  "voice_asset_id" uuid
);

CREATE TABLE "public"."agreement_versions" (
  "agreement_id" uuid NOT NULL,
  "version" integer NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "terms" jsonb NOT NULL,
  "content_hash" text COLLATE "default" NOT NULL,
  "supersedes_version" integer,
  "created_by_account_id" uuid NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."agreements" (
  "id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "selection_id" uuid NOT NULL,
  "selected_response_id" uuid NOT NULL,
  "requester_account_id" uuid NOT NULL,
  "requester_profile_id" uuid NOT NULL,
  "worker_account_id" uuid NOT NULL,
  "worker_profile_id" uuid NOT NULL,
  "current_version" integer NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."ai_action_proposals" (
  "id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "action_kind" text COLLATE "default" NOT NULL,
  "payload" jsonb NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "decided_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."ai_conversations" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "purpose" text COLLATE "default" NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "bound_need_id" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "completed_at" timestamp with time zone,
  "fact_schema_version" text COLLATE "default" NOT NULL,
  "need_edit_base_fingerprint" text COLLATE "default",
  "retention_unbound_origin" boolean NOT NULL,
  "retention_abandoned_at" timestamp with time zone
);

CREATE TABLE "public"."ai_messages" (
  "id" uuid NOT NULL,
  "sequence_no" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME "public"."ai_messages_sequence_no_seq" START WITH 1 INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 CACHE 1 NO CYCLE) NOT NULL,
  "account_id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "role" text COLLATE "default" NOT NULL,
  "body" text COLLATE "default" NOT NULL,
  "safety" text COLLATE "default",
  "proposed_fact_ids" uuid[] NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."ai_structured_facts" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "subject_need_id" uuid,
  "fact_key" text COLLATE "default" NOT NULL,
  "fact_value" jsonb,
  "status" text COLLATE "default" NOT NULL,
  "source" text COLLATE "default" NOT NULL,
  "scope" text COLLATE "default" NOT NULL,
  "confidence" numeric(5,4),
  "evidence_excerpt" text COLLATE "default",
  "confirmed_by_user_id" uuid,
  "confirmed_at" timestamp with time zone,
  "superseded_at" timestamp with time zone,
  "superseded_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "fact_schema_version" text COLLATE "default" NOT NULL,
  "value_type" text COLLATE "default" NOT NULL,
  "display_value" text COLLATE "default"
);

CREATE TABLE "public"."app_accounts" (
  "id" uuid NOT NULL,
  "email" text COLLATE "default" NOT NULL,
  "full_name" text COLLATE "default" NOT NULL,
  "city" text COLLATE "default" NOT NULL,
  "phone" text COLLATE "default" NOT NULL,
  "active_mode" text COLLATE "default" NOT NULL,
  "onboarding_complete" boolean NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."app_profiles" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "kind" text COLLATE "default" NOT NULL,
  "display_name" text COLLATE "default" NOT NULL,
  "city" text COLLATE "default" NOT NULL,
  "headline" text COLLATE "default" NOT NULL,
  "bio" text COLLATE "default" NOT NULL,
  "avatar_path" text COLLATE "default",
  "account_type" text COLLATE "default" NOT NULL,
  "profile_status" text COLLATE "default" NOT NULL,
  "years_experience" integer NOT NULL,
  "portfolio" jsonb NOT NULL,
  "skills" text[] COLLATE "default" NOT NULL,
  "radius_km" integer NOT NULL,
  "available_now" boolean NOT NULL,
  "team_capacity" integer NOT NULL,
  "tools" text[] COLLATE "default" NOT NULL,
  "licenses" text[] COLLATE "default" NOT NULL,
  "vehicles" text[] COLLATE "default" NOT NULL,
  "exclusions" text[] COLLATE "default" NOT NULL,
  "minimum_fee_rsd" integer NOT NULL,
  "rating_requester" numeric(3,2),
  "rating_worker" numeric(3,2),
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "_r01_dropped_ordinal_26" integer,
  "_r01_dropped_ordinal_27" integer,
  "available_now_expires_at" timestamp with time zone,
  "_r01_dropped_ordinal_29" integer,
  "operating_country_code" text COLLATE "default",
  "worker_dispatch_eligible_since" timestamp with time zone,
  "worker_dispatch_clock_source" text COLLATE "default"
);

CREATE TABLE "public"."data_export_requests" (
  "id" uuid NOT NULL,
  "account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "request_kind" text COLLATE "default" NOT NULL,
  "request_source" text COLLATE "default" NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "requested_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "cancelled_at" timestamp with time zone,
  "completed_at" timestamp with time zone,
  "failure_code" text COLLATE "default",
  "active_export_attempt_id" uuid,
  "export_attempt_count" integer NOT NULL,
  "export_next_attempt_at" timestamp with time zone,
  "export_revoked_at" timestamp with time zone
);

CREATE TABLE "public"."dispatch_rounds" (
  "id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "round_no" integer NOT NULL,
  "urgency" text COLLATE "default" NOT NULL,
  "batch_size" integer NOT NULL,
  "target_responses" integer NOT NULL,
  "candidate_limit_used" integer NOT NULL,
  "budget_source" text COLLATE "default" NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "stop_reason" text COLLATE "default",
  "deadline_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."gemini_debug_log" (
  "id" integer NOT NULL,
  "created_at" timestamp with time zone,
  "status" integer,
  "detail" text COLLATE "default"
);

CREATE TABLE "public"."marketplace_response_versions" (
  "response_id" uuid NOT NULL,
  "version" integer NOT NULL,
  "need_revision" integer NOT NULL,
  "price_rsd" integer NOT NULL,
  "covered_slots" integer NOT NULL,
  "proposed_start_at" timestamp with time zone,
  "proposed_end_at" timestamp with time zone,
  "scope_note" text COLLATE "default" NOT NULL,
  "content_hash" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "price_basis" text COLLATE "default"
);

CREATE TABLE "public"."marketplace_responses" (
  "id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "worker_account_id" uuid NOT NULL,
  "worker_profile_id" uuid NOT NULL,
  "response_kind" text COLLATE "default" NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "submitted_against_need_revision" integer NOT NULL,
  "current_version" integer NOT NULL,
  "covered_slots" integer NOT NULL,
  "price_rsd" integer NOT NULL,
  "proposed_start_at" timestamp with time zone,
  "proposed_end_at" timestamp with time zone,
  "scope_note" text COLLATE "default" NOT NULL,
  "bounded_message" text COLLATE "default" NOT NULL,
  "submitted_at" timestamp with time zone,
  "viewed_at" timestamp with time zone,
  "selected_at" timestamp with time zone,
  "withdrawn_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "price_basis" text COLLATE "default"
);

CREATE TABLE "public"."need_geography" (
  "need_id" uuid NOT NULL,
  "public_topology" jsonb NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."need_requirement_details" (
  "need_id" uuid NOT NULL,
  "critical_conditions" text[] COLLATE "default" NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "handoff" jsonb
);

CREATE TABLE "public"."need_selections" (
  "id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "selected_by_account_id" uuid NOT NULL,
  "client_request_id" text COLLATE "default" NOT NULL,
  "covered_slots" integer NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "response_id" uuid,
  "worker_account_id" uuid,
  "worker_profile_id" uuid,
  "selection_mode" text COLLATE "default",
  "status" text COLLATE "default" NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."need_sensitive" (
  "need_id" uuid NOT NULL,
  "exact_address" text COLLATE "default" NOT NULL,
  "access_notes" text COLLATE "default" NOT NULL,
  "exact_lat" numeric(9,6),
  "exact_lng" numeric(9,6),
  "updated_at" timestamp with time zone NOT NULL,
  "resolved_location" jsonb
);

CREATE TABLE "public"."needs" (
  "id" uuid NOT NULL,
  "requester_account_id" uuid NOT NULL,
  "requester_profile_id" uuid NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "title" text COLLATE "default" NOT NULL,
  "description" text COLLATE "default" NOT NULL,
  "category" text COLLATE "default" NOT NULL,
  "approximate_city" text COLLATE "default" NOT NULL,
  "approximate_area" text COLLATE "default" NOT NULL,
  "approximate_lat" numeric(6,2),
  "approximate_lng" numeric(7,2),
  "schedule_kind" text COLLATE "default" NOT NULL,
  "starts_at" timestamp with time zone,
  "ends_at" timestamp with time zone,
  "required_slots" integer NOT NULL,
  "mode" text COLLATE "default" NOT NULL,
  "requester_price_rsd" integer,
  "required_skills" text[] COLLATE "default" NOT NULL,
  "required_tools" text[] COLLATE "default" NOT NULL,
  "required_vehicles" text[] COLLATE "default" NOT NULL,
  "verified_identity_required" boolean NOT NULL,
  "urgent" boolean NOT NULL,
  "public_photo_paths" text[] COLLATE "default" NOT NULL,
  "revision" integer NOT NULL,
  "published_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "_r01_dropped_ordinal_28" integer,
  "urgent_activated_at" timestamp with time zone,
  "urgent_expires_at" timestamp with time zone,
  "urgent_policy_version" text COLLATE "default",
  "minimum_experience_years" integer,
  "execution_location_mode" text COLLATE "default" NOT NULL,
  "_r01_dropped_ordinal_34" integer,
  "approx_geog" extensions.geography(Point,4326) GENERATED ALWAYS AS (
CASE
    WHEN approximate_lat IS NOT NULL AND approximate_lng IS NOT NULL THEN extensions.st_setsrid(extensions.st_makepoint(approximate_lng::double precision, approximate_lat::double precision), 4326)::extensions.geography
    ELSE NULL::extensions.geography
END) STORED,
  "required_licenses" text[] COLLATE "default" NOT NULL,
  "remaining_search_closed_at" timestamp with time zone,
  "remaining_search_closed_by_account_id" uuid,
  "remaining_search_close_reason" text COLLATE "default",
  "task_country_code" text COLLATE "default",
  "task_timezone" text COLLATE "default",
  "price_basis" text COLLATE "default",
  "category_id" uuid
);

CREATE TABLE "public"."notification_deliveries" (
  "id" uuid NOT NULL,
  "event_id" uuid NOT NULL,
  "recipient_user_id" uuid NOT NULL,
  "recipient_role" text COLLATE "default" NOT NULL,
  "channel" text COLLATE "default" NOT NULL,
  "priority" text COLLATE "default" NOT NULL,
  "state" text COLLATE "default" NOT NULL,
  "suppression_reason" text COLLATE "default",
  "title" text COLLATE "default" NOT NULL,
  "body" text COLLATE "default" NOT NULL,
  "dedupe_key" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "queued_at" timestamp with time zone,
  "sent_at" timestamp with time zone,
  "delivered_at" timestamp with time zone,
  "read_at" timestamp with time zone,
  "expires_at" timestamp with time zone,
  "push_started_at" timestamp with time zone
);

CREATE TABLE "public"."notification_preferences" (
  "user_id" uuid NOT NULL,
  "role_context" text COLLATE "default" NOT NULL,
  "in_app_enabled" boolean NOT NULL,
  "push_enabled" boolean NOT NULL,
  "opportunities_enabled" boolean NOT NULL,
  "responses_enabled" boolean NOT NULL,
  "dogovor_enabled" boolean NOT NULL,
  "execution_enabled" boolean NOT NULL,
  "recovery_enabled" boolean NOT NULL,
  "account_enabled" boolean NOT NULL,
  "quiet_hours_enabled" boolean NOT NULL,
  "quiet_start" time without time zone,
  "quiet_end" time without time zone,
  "quiet_timezone" text COLLATE "default" NOT NULL,
  "urgent_overrides_quiet_hours" boolean NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "revision" bigint NOT NULL
);

CREATE TABLE "public"."notification_push_attempts" (
  "id" uuid NOT NULL,
  "delivery_id" uuid NOT NULL,
  "device_id" uuid,
  "attempt_no" integer NOT NULL,
  "provider" text COLLATE "default" NOT NULL,
  "provider_ticket_id" text COLLATE "default",
  "outcome" text COLLATE "default" NOT NULL,
  "error_code" text COLLATE "default",
  "created_at" timestamp with time zone NOT NULL,
  "transport_state" text COLLATE "default",
  "device_revision" bigint,
  "send_count" integer NOT NULL,
  "lease_id" uuid,
  "lease_until" timestamp with time zone,
  "next_attempt_at" timestamp with time zone,
  "ticket_received_at" timestamp with time zone,
  "receipt_checked_at" timestamp with time zone,
  "last_claimed_at" timestamp with time zone,
  "rejected_ticket_ids" text[] COLLATE "default" NOT NULL,
  "single_target_admission" jsonb,
  "single_target_claimed_at" timestamp with time zone,
  "single_target_authorization_id" uuid
);

CREATE TABLE "public"."notification_push_devices" (
  "id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "expo_push_token" text COLLATE "default" NOT NULL,
  "platform" text COLLATE "default" NOT NULL,
  "active" boolean NOT NULL,
  "last_seen_at" timestamp with time zone NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "revision" bigint NOT NULL,
  "bound_session_id" uuid,
  "bound_revision" bigint
);

CREATE TABLE "public"."opportunity_deliveries" (
  "id" uuid NOT NULL,
  "worker_account_id" uuid NOT NULL,
  "worker_profile_id" uuid NOT NULL,
  "need_id" uuid NOT NULL,
  "need_revision" integer NOT NULL,
  "dispatch_round_id" uuid,
  "match_score" numeric(6,2) NOT NULL,
  "score_components" jsonb NOT NULL,
  "reason_codes" text[] COLLATE "default" NOT NULL,
  "status" text COLLATE "default" NOT NULL,
  "expires_at" timestamp with time zone,
  "seen_at" timestamp with time zone,
  "responded_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."profile_availability_rules" (
  "id" uuid NOT NULL,
  "profile_id" uuid NOT NULL,
  "weekdays" smallint[] NOT NULL,
  "start_time" time without time zone NOT NULL,
  "end_time" time without time zone NOT NULL,
  "starts_on" date NOT NULL,
  "ends_on" date,
  "label" text COLLATE "default" NOT NULL,
  "active" boolean NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."profile_availability_windows" (
  "id" uuid NOT NULL,
  "profile_id" uuid NOT NULL,
  "starts_at" timestamp with time zone NOT NULL,
  "ends_at" timestamp with time zone NOT NULL,
  "label" text COLLATE "default" NOT NULL,
  "availability_state" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "public"."user_activity_events" (
  "id" uuid NOT NULL,
  "recipient_user_id" uuid NOT NULL,
  "recipient_role" text COLLATE "default" NOT NULL,
  "event_type" text COLLATE "default" NOT NULL,
  "entity_type" text COLLATE "default" NOT NULL,
  "entity_id" uuid NOT NULL,
  "entity_version" integer,
  "urgency" text COLLATE "default" NOT NULL,
  "payload" jsonb NOT NULL,
  "dedupe_key" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "read_at" timestamp with time zone
);

CREATE TABLE "public"."worker_match_preferences" (
  "worker_profile_id" uuid NOT NULL,
  "worker_account_id" uuid NOT NULL,
  "timezone" text COLLATE "default" NOT NULL,
  "approximate_lat" numeric(6,2),
  "approximate_lng" numeric(7,2),
  "approximate_geog" extensions.geography(Point,4326) GENERATED ALWAYS AS (
CASE
    WHEN approximate_lat IS NOT NULL AND approximate_lng IS NOT NULL THEN extensions.st_setsrid(extensions.st_makepoint(approximate_lng::double precision, approximate_lat::double precision), 4326)::extensions.geography
    ELSE NULL::extensions.geography
END) STORED,
  "proactive_notifications" boolean NOT NULL,
  "same_day_urgent_notifications" boolean NOT NULL,
  "buffer_minutes" integer NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "private"."need_publish_commands" DROP COLUMN "_r01_dropped_ordinal_10";

ALTER TABLE "public"."app_profiles" DROP COLUMN "_r01_dropped_ordinal_26";

ALTER TABLE "public"."app_profiles" DROP COLUMN "_r01_dropped_ordinal_27";

ALTER TABLE "public"."app_profiles" DROP COLUMN "_r01_dropped_ordinal_29";

ALTER TABLE "public"."needs" DROP COLUMN "_r01_dropped_ordinal_28";

ALTER TABLE "public"."needs" DROP COLUMN "_r01_dropped_ordinal_34";

ALTER SEQUENCE "private"."gemini_debug_log_id_seq" OWNED BY "private"."gemini_debug_log"."id";

ALTER SEQUENCE "public"."gemini_debug_log_id_seq" OWNED BY "public"."gemini_debug_log"."id";

CREATE OR REPLACE FUNCTION private.account_closure_document(r private.account_closure_requests)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select jsonb_build_object('accountId',r.account_id,'requestId',r.id,'state',r.state,'revision',r.revision,
 'requestedAt',r.requested_at,'preparedAt',r.prepared_at,'preparation',r.preparation,
 'restricted',r.state in('READY','EXECUTING','FAILED','CLOSED'),'canExecute',false,'authoritative',true); $function$;

CREATE OR REPLACE FUNCTION private.account_closure_preparation(a uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare blockers jsonb:='[]'; reasons jsonb:='[]'; legal jsonb; retention jsonb;
begin
 -- PKG-034: the certified executor owns hard blockers; preparation only
 -- projects them into the five existing receipt codes for installed clients.
 -- Detailed storage blockers remain available in the execution review.
 select coalesce(jsonb_agg(code order by first_seen),'[]'::jsonb) into blockers
 from (
   select case when c in ('ACTIVE_AGREEMENT','OPEN_TASK','ACTIVE_APPLICATION','PENDING_WORKFLOW','RETENTION_HOLD')
     then c else 'PENDING_WORKFLOW' end as code, min(ord) as first_seen
   from unnest(private.closure_erasure_hard_blockers_v5(a)) with ordinality x(c,ord)
   group by 1
 ) projected;
 legal:=public.rpc_get_legal_bundle();
 retention:=public.rpc_get_retention_policy_status();
 if (legal->>'ready')::boolean is distinct from true then reasons:=reasons||'"LEGAL_POLICY_NOT_READY"'::jsonb; end if;
 if (retention->>'ready')::boolean is distinct from true then reasons:=reasons||'"RETENTION_POLICY_NOT_READY"'::jsonb; end if;
 -- The existing P3 adapter covers AI_ABANDONED_UNBOUND only. Neither a legal
 -- document nor a schedule admits account erasure, auth closure or media cleanup.
 -- A future implementation must bind real approved coverage before removing this
 -- source gate. There is intentionally NO operator flag to bypass missing code.
 reasons:=reasons||'"CLOSURE_EXECUTION_NOT_READY"'::jsonb;
 return jsonb_build_object('observedAt',clock_timestamp(),'blockers',blockers,'notReadyReasons',reasons,
  'legalReady',coalesce((legal->>'ready')::boolean,false),'retentionReady',coalesce((retention->>'ready')::boolean,false),
  'executionReady',false,'authClosureReady',false,'mediaCleanupReady',false);
end;
$function$;

CREATE OR REPLACE FUNCTION private.account_is_non_production(p_account_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select private.account_lineage(p_account_id)
    in ('OWNER_PERSONAL','OWNER_BUSINESS','DEV_ACCEPTANCE_QA','SYNTHETIC_ACCEPTANCE_FIXTURE','OPERATOR');
$function$;

CREATE OR REPLACE FUNCTION private.account_lineage(p_account_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select coalesce((select l.lineage from private.account_lineage_v5 l where l.account_id = p_account_id), 'UNCLASSIFIED');
$function$;

CREATE OR REPLACE FUNCTION private.account_lineage_events_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if tg_op = 'UPDATE'
     and private.closure_redaction_allowed_v5(tg_relid, 'UPDATE', to_jsonb(old), to_jsonb(new)) then
    return new;
  end if;
  raise exception 'ACCOUNT_LINEAGE_HISTORY_IMMUTABLE' using errcode = '55000';
end
$function$;

CREATE OR REPLACE FUNCTION private.account_reputation(account_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',account_id,'reviewCount',count(*),
 'averageRating',case when count(*)=0 then null else round(avg(rating),2) end,
 'state',case when count(*)=0 then 'NO_REVIEWS' else 'RATED' end,'authoritative',true)
 from private.agreement_reviews r where r.target_account_id=account_id
  and private.agreement_review_published_v1(r.id);
$function$;

CREATE OR REPLACE FUNCTION private.account_visibility_world(p_account_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select case when coalesce(private.account_lineage(p_account_id), 'UNCLASSIFIED')
                in ('DEV_ACCEPTANCE_QA','SYNTHETIC_ACCEPTANCE_FIXTURE','OPERATOR',
                    -- PKG-029e, owner decision 2026-09-21 ("dok testiramo"): the owner's own accounts share the
                    -- test world while testing. Take these two out again before real users arrive.
                    'OWNER_PERSONAL','OWNER_BUSINESS') then 'TEST' else 'REAL' end;
$function$;

CREATE OR REPLACE FUNCTION private.accounts_same_world(p_a uuid, p_b uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select private.account_visibility_world(p_a) = private.account_visibility_world(p_b);
$function$;

CREATE OR REPLACE FUNCTION private.admit_push_opportunity_single_target_v1(p_admission_id uuid, p_authorization_id uuid, p_recipient_user_id uuid, p_event_id uuid, p_delivery_id uuid, p_device_id uuid, p_device_revision bigint, p_bound_session_id uuid, p_expires_at timestamp with time zone, p_receipt_deadline timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare
 d public.notification_deliveries%rowtype;
 dev public.notification_push_devices%rowtype;
 a public.notification_push_attempts%rowtype;
 meta jsonb;
 v_now timestamptz:=clock_timestamp();
begin
 if current_user<>'postgres' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_admission_id is null or p_authorization_id is null or p_recipient_user_id is null or p_event_id is null
  or p_delivery_id is null or p_device_id is null or p_device_revision is null or p_device_revision<0
  or p_bound_session_id is null or p_expires_at is null or p_receipt_deadline is null
  or not isfinite(p_expires_at) or not isfinite(p_receipt_deadline)
  or p_expires_at<=v_now or p_expires_at>v_now+interval '24 hours'
  or p_receipt_deadline<=p_expires_at or p_receipt_deadline>p_expires_at+interval '24 hours'
 then raise exception 'INVALID_PUSH_ADMISSION' using errcode='22023'; end if;
 meta:=jsonb_build_object(
  'schema','PUSH_SINGLE_TARGET_V1','authorizationId',p_authorization_id,
  'recipientAccountId',p_recipient_user_id,'recipientRole','WORKER',
  'eventId',p_event_id,'eventType','OPPORTUNITY_AVAILABLE',
  'deviceId',p_device_id,'deviceRevision',p_device_revision,'boundSessionId',p_bound_session_id,
  'expiresAt',p_expires_at,'receiptDeadline',p_receipt_deadline);
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0))
 then return jsonb_build_object('kind','BUSY'); end if;
 select * into d from public.notification_deliveries where id=p_delivery_id for update;
 if not found then raise exception 'PUSH_TARGET_UNAVAILABLE' using errcode='PT409'; end if;
 select * into a from public.notification_push_attempts where id=p_admission_id for update;
 if found then
  if a.delivery_id<>p_delivery_id or a.device_id is distinct from p_device_id
   or a.single_target_admission is distinct from meta
  then raise exception 'PUSH_ADMISSION_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('kind','EXISTING','admissionId',a.id,'state',a.transport_state);
 end if;
 if d.channel<>'PUSH' or d.push_started_at is not null or d.state not in ('CREATED','QUEUED','FAILED_RETRYABLE')
  or d.event_id<>p_event_id or d.recipient_user_id<>p_recipient_user_id or d.recipient_role<>'WORKER'
  or exists(select 1 from public.notification_push_attempts where delivery_id=d.id)
  or not exists(
    select 1 from public.user_activity_events e
    join public.needs n on n.id=e.entity_id
    join public.app_profiles p on p.account_id=p_recipient_user_id and p.kind='WORKER' and p.profile_status='ACTIVE'
    join public.opportunity_deliveries od on od.worker_profile_id=p.id and od.worker_account_id=p_recipient_user_id
      and od.need_id=n.id and od.need_revision=n.revision
    where e.id=p_event_id and e.recipient_user_id=p_recipient_user_id and e.recipient_role='WORKER'
      and e.event_type='OPPORTUNITY_AVAILABLE' and e.entity_type='NEED' and e.entity_version=n.revision
      and e.dedupe_key='opp:'||n.id::text||':'||n.revision::text||':'||p_recipient_user_id::text
      and n.status in('PUBLISHED','SELECTION') and n.requester_account_id is not null
      and n.requester_account_id<>p_recipient_user_id
      and od.status in ('READY','SEEN','RESPONDED')
      and od.expires_at>=p_expires_at
      and private.accounts_same_world(n.requester_account_id,p_recipient_user_id)
      and not private.safety_event_blocked(e)
      and exists(select 1 from public.notification_deliveries inapp
        where inapp.event_id=e.id and inapp.recipient_user_id=p_recipient_user_id
          and inapp.recipient_role='WORKER' and inapp.channel='IN_APP'
          and inapp.dedupe_key=e.dedupe_key||':in_app'
          and inapp.state in ('CREATED','SENT','DELIVERED','READ') and inapp.suppression_reason is null)
   )
 then raise exception 'PUSH_TARGET_UNAVAILABLE' using errcode='PT409'; end if;
 if private.push_suppression(d) is not null
 then raise exception 'PUSH_TARGET_SUPPRESSED' using errcode='PT409'; end if;
 select * into dev from public.notification_push_devices where id=p_device_id;
 if not found or dev.user_id<>p_recipient_user_id or not dev.active or dev.platform not in('ANDROID','IOS')
  or dev.revision<>p_device_revision or dev.bound_revision is distinct from dev.revision
  or dev.bound_session_id is distinct from p_bound_session_id
  or not private.push_session_valid(dev.user_id,dev.bound_session_id)
 then raise exception 'PUSH_DEVICE_CHANGED' using errcode='PT409'; end if;
 insert into public.notification_push_attempts(
 id,delivery_id,device_id,attempt_no,outcome,transport_state,device_revision,next_attempt_at,
 single_target_admission,single_target_authorization_id)
 values(p_admission_id,d.id,dev.id,1,'QUEUED','PENDING',dev.revision,v_now,meta,p_authorization_id);
 return jsonb_build_object('kind','ADMITTED','admissionId',p_admission_id);
end;
$function$;

CREATE OR REPLACE FUNCTION private.admit_push_single_target_v1(p_admission_id uuid, p_authorization_id uuid, p_recipient_user_id uuid, p_recipient_role text, p_event_id uuid, p_delivery_id uuid, p_device_id uuid, p_device_revision bigint, p_bound_session_id uuid, p_expires_at timestamp with time zone, p_receipt_deadline timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare d public.notification_deliveries%rowtype; dev public.notification_push_devices%rowtype;
 a public.notification_push_attempts%rowtype; meta jsonb; why text; v_now timestamptz:=clock_timestamp();
begin
 if current_user<>'postgres' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_admission_id is null or p_authorization_id is null or p_recipient_user_id is null
  or p_recipient_role is null or p_recipient_role not in ('REQUESTER','WORKER')
  or p_event_id is null or p_delivery_id is null or p_device_id is null or p_device_revision is null or p_device_revision<0
  or p_bound_session_id is null or p_expires_at is null or p_receipt_deadline is null
  or not isfinite(p_expires_at) or not isfinite(p_receipt_deadline)
  or p_receipt_deadline<=p_expires_at or p_receipt_deadline>p_expires_at+interval '24 hours'
 then raise exception 'INVALID_PUSH_ADMISSION' using errcode='22023'; end if;
 meta:=jsonb_build_object('schema','PUSH_SINGLE_TARGET_V1','authorizationId',p_authorization_id,
  'recipientAccountId',p_recipient_user_id,'recipientRole',p_recipient_role,'eventId',p_event_id,
  'eventType','MESSAGE_RECEIVED','deviceId',p_device_id,'deviceRevision',p_device_revision,
  'boundSessionId',p_bound_session_id,'expiresAt',p_expires_at,'receiptDeadline',p_receipt_deadline);
 -- Admission and claim share the existing cross-isolate serializer; no provider/token lock is held here.
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) then return jsonb_build_object('kind','BUSY'); end if;
 select * into d from public.notification_deliveries where id=p_delivery_id for update;
 if not found then raise exception 'PUSH_TARGET_UNAVAILABLE' using errcode='PT409'; end if;
 select * into a from public.notification_push_attempts where id=p_admission_id for update;
 if found then
  if a.delivery_id<>p_delivery_id or a.device_id is distinct from p_device_id or a.single_target_admission is distinct from meta
  then raise exception 'PUSH_ADMISSION_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('kind','EXISTING','admissionId',a.id,'state',a.transport_state);
 end if;
 if p_expires_at<=clock_timestamp() or d.channel<>'PUSH' or d.push_started_at is not null
  or d.state not in ('CREATED','QUEUED','FAILED_RETRYABLE')
  or d.event_id<>p_event_id or d.recipient_user_id<>p_recipient_user_id or d.recipient_role<>p_recipient_role
  or exists(select 1 from public.notification_push_attempts where delivery_id=d.id)
  or not exists(select 1 from public.user_activity_events e where e.id=p_event_id
   and e.recipient_user_id=p_recipient_user_id and e.recipient_role=p_recipient_role and e.event_type='MESSAGE_RECEIVED')
 then raise exception 'PUSH_TARGET_UNAVAILABLE' using errcode='PT409'; end if;
 why:=private.push_suppression(d);
 if why is not null then raise exception 'PUSH_TARGET_SUPPRESSED' using errcode='PT409'; end if;
 select * into dev from public.notification_push_devices where id=p_device_id;
 if not found or dev.user_id<>p_recipient_user_id or not dev.active or dev.platform not in ('ANDROID','IOS')
  or dev.revision<>p_device_revision or dev.bound_revision is distinct from dev.revision
  or dev.bound_session_id is distinct from p_bound_session_id or not private.push_session_valid(dev.user_id,dev.bound_session_id)
 then raise exception 'PUSH_DEVICE_CHANGED' using errcode='PT409'; end if;
 insert into public.notification_push_attempts(id,delivery_id,device_id,attempt_no,outcome,transport_state,device_revision,next_attempt_at,single_target_admission,single_target_authorization_id)
 values(p_admission_id,d.id,dev.id,1,'QUEUED','PENDING',dev.revision,v_now,meta,p_authorization_id);
 return jsonb_build_object('kind','ADMITTED','admissionId',p_admission_id);
end $function$;

CREATE OR REPLACE FUNCTION private.after_need_revision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r record;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if new.revision>old.revision then
  for r in with affected as (
   update public.marketplace_responses set status='STALE_REVIEW_REQUIRED'
    where need_id=new.id and submitted_against_need_revision=old.revision
     and status in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
    returning id,worker_account_id,current_version)
   select distinct on(worker_account_id) * from affected order by worker_account_id,id
  loop
   -- Own Application is the safe target even while the revised Need is DRAFT.
   perform private.emit_event(r.worker_account_id,'WORKER','NEED_REVISED','RESPONSE',r.id,new.revision,
    'Zadatak je izmenjen','Pregledajte svoju prijavu pre nastavka.',
    'need-revised:'||new.id::text||':'||new.revision::text||':worker:'||r.worker_account_id::text,
    'NORMAL',jsonb_build_object('needId',new.id,'responseId',r.id,'fromRevision',old.revision,'needRevision',new.revision),null);
  end loop;
  update public.opportunity_deliveries set status='EXPIRED'
   where need_id=new.id and need_revision=old.revision and status in('READY','SEEN');
  update public.dispatch_rounds set status='STOPPED',stop_reason='NEED_REVISED'
   where need_id=new.id and need_revision=old.revision and status in('PLANNED','SENT');
  -- Never dispatch or auto-publish a newly revised DRAFT.
 end if;
 return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_action_state(p_id uuid, p_actor uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('agreementId',a.id,'agreementVersion',a.current_version,'accountId',p_actor,'authoritative',true,
   'canProposeChange',a.status='CONFIRMED' and x.state='CONFIRMED' and x.worker_marked_done_at is null and not coalesce(p.has_pending,false),
   'canRespondChange',a.status='CONFIRMED' and x.state='CONFIRMED' and x.worker_marked_done_at is null and coalesce(p.can_respond,false),
   'canWithdrawChange',a.status='CONFIRMED' and x.state='CONFIRMED' and x.worker_marked_done_at is null and coalesce(p.can_withdraw,false),
   'canMarkWorkDone',p_actor=a.worker_account_id and a.status='CONFIRMED' and x.state='CONFIRMED' and x.worker_marked_done_at is null and not coalesce(p.has_pending,false),
   'canConfirmCompletion',p_actor=a.requester_account_id and a.status='CONFIRMED' and x.state in ('CONFIRMED','AWAITING_REQUESTER') and not coalesce(p.has_pending,false),
   'canCancel',a.status='CONFIRMED' and (x.state='CONFIRMED' or (x.state='AWAITING_REQUESTER' and p_actor=a.worker_account_id)),
   'pendingChanges',coalesce(p.items,'[]'::jsonb))
 from public.agreements a join public.agreement_execution x on x.agreement_id=a.id and x.agreement_version=a.current_version
 left join lateral(select bool_or(true) has_pending, bool_or(c.proposed_by_account_id<>p_actor) can_respond,
   bool_or(c.proposed_by_account_id=p_actor) can_withdraw,
   jsonb_agg(jsonb_build_object('id',c.id,'baseVersion',c.base_version,'proposedByAccountId',c.proposed_by_account_id,
     'createdAt',c.created_at,'proposedTerms',c.proposed_terms,'reason',c.reason) order by c.created_at,c.id) items
   from public.agreement_change_proposals c where c.agreement_id=a.id and c.status='PENDING') p on true
 where a.id=p_id and p_actor in (a.requester_account_id,a.worker_account_id);
$function$;

CREATE OR REPLACE FUNCTION private.agreement_calendar_interval(p_terms jsonb)
 RETURNS TABLE(starts_at timestamp with time zone, ends_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  s text := p_terms->>'proposed_start_at';
  e text := p_terms->>'proposed_end_at';
  pattern text := '^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]([.][0-9]{1,6})?(Z|[+-](0[0-9]|1[0-5]):[0-5][0-9])$';
begin
  if jsonb_typeof(p_terms) is distinct from 'object' then
    raise exception 'AGREEMENT_CALENDAR_INTERVAL_INVALID' using errcode='22023';
  end if;
  if s is null and e is null then
    return query select null::timestamptz,null::timestamptz;
    return;
  end if;
  if s is null or e is null or jsonb_typeof(p_terms->'proposed_start_at') <> 'string'
     or jsonb_typeof(p_terms->'proposed_end_at') <> 'string'
     or length(s)>32 or length(e)>32 or s !~ pattern or e !~ pattern then
    raise exception 'AGREEMENT_CALENDAR_INTERVAL_INVALID' using errcode='22023';
  end if;
  begin
    starts_at := s::timestamptz;
    ends_at := e::timestamptz;
  exception when datetime_field_overflow or invalid_datetime_format or invalid_parameter_value then
    raise exception 'AGREEMENT_CALENDAR_INTERVAL_INVALID' using errcode='22023';
  end;
  if not isfinite(starts_at) or not isfinite(ends_at) or starts_at>=ends_at then
    raise exception 'AGREEMENT_CALENDAR_INTERVAL_INVALID' using errcode='22023';
  end if;
  return next;
end;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_cancellation_facts_v1(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- CANCEL-INFO (2026-10-07). When, by which side and why ONE cancelled Dogovor was cancelled, read from exactly what the only
  -- writer, public.rpc_cancel_agreement(uuid,text) (body pinned by md5 when this package is applied), leaves behind inside ONE
  -- statement, so all three carry the same statement_timestamp():
  --   1. public.agreements: status 'CANCELLED', updated_at stamped by the trigger private.set_updated_at();
  --   2. the event AGREEMENT_CANCELLED with the dedupe key 'agreement-cancelled:<id>', sent to the OTHER party;
  --   3. unless the pair was blocked or a party was under a closure restriction at that moment: the canceller's own message
  --      'Otkazujem Dogovor. Razlog: <reason>' in the Dogovor's conversation. The current writer retains up to 4,000 characters
  --      in one message or a bounded two/three-part sequence of ordinary author-owned messages.
  -- No other function sets a Dogovor CANCELLED (catalog scan of canonical DEV, 2026-10-07), so there is no SYSTEM side today: a
  -- future system path must record its side and this helper must learn it. A closure deletes the events of a closing RECIPIENT and
  -- replaces the text of a closing SENDER's messages; the side then comes from what is left and is null when nothing is left
  -- (never guessed). Returns null for a Dogovor that does not exist or is not cancelled.
  select jsonb_build_object(
    'agreementId', a.id,
    'cancelledAt', coalesce(e.created_at, a.updated_at),
    'cancelledBy', case
      when e.recipient_user_id = a.worker_account_id then 'REQUESTER'
      when e.recipient_user_id = a.requester_account_id then 'WORKER'
      when m.sender_account_id = a.requester_account_id then 'REQUESTER'
      when m.sender_account_id = a.worker_account_id then 'WORKER' end,
    'sideSource', case
      when e.recipient_user_id in (a.worker_account_id, a.requester_account_id) then 'EVENT'
      when m.sender_account_id in (a.requester_account_id, a.worker_account_id) then 'MESSAGE' end,
    'cancelledByAccountId', case
      when e.recipient_user_id = a.worker_account_id then a.requester_account_id
      when e.recipient_user_id = a.requester_account_id then a.worker_account_id
      when m.sender_account_id in (a.requester_account_id, a.worker_account_id) then m.sender_account_id end,
    'reason', case when left(m.body, 27) = 'Otkazujem Dogovor. Razlog: ' then coalesce(parts.reason, nullif(substr(m.body, 28), '')) end,
    'reasonState', case
      when m.sender_account_id is null then 'NOT_KEPT'
      when left(m.body, 27) = 'Otkazujem Dogovor. Razlog: ' then 'KEPT'
      else 'REMOVED' end)
  from (select x.id, x.updated_at, x.requester_account_id, x.worker_account_id
          from public.agreements x where x.id = p_agreement_id and x.status = 'CANCELLED') a
  left join lateral (
    select ev.created_at, ev.recipient_user_id from public.user_activity_events ev
     where ev.dedupe_key = 'agreement-cancelled:' || a.id::text and ev.event_type = 'AGREEMENT_CANCELLED'
       and ev.entity_type = 'AGREEMENT' and ev.entity_id = a.id) e on true
  left join lateral (
    select msg.id, msg.agreement_version, msg.sender_account_id, msg.body from public.agreement_messages msg
     where msg.agreement_id = a.id and msg.created_at = coalesce(e.created_at, a.updated_at)
       and msg.sender_account_id in (a.requester_account_id, a.worker_account_id)
     order by (left(msg.body, 27) = 'Otkazujem Dogovor. Razlog: ') desc, msg.id
     limit 1) m on true
  -- R08: the writer stores a reason longer than 1,973 characters as two or
  -- three ordinary sender-owned messages. Reconstruct only a complete writer
  -- sequence, never adjacent conversation text or another version/author.
  -- Incomplete, removed, or unrecognized legacy content retains the previous
  -- visibly numbered first-part fallback; no missing text is invented.
  left join lateral (
    select string_agg(piece.content, '' order by part.i) as reason
      from (select substring(m.body from '^Otkazujem Dogovor[.] Razlog: \[1/([23])\] ')::integer as total) header
      cross join lateral generate_series(1, header.total) part(i)
      join public.agreement_messages chunk
        on chunk.id = (left(m.id::text, 35) || part.i::text)::uuid
       and chunk.agreement_id = a.id
       and chunk.agreement_version = m.agreement_version
       and chunk.created_at = coalesce(e.created_at, a.updated_at)
       and chunk.sender_account_id = m.sender_account_id
      cross join lateral (select case when part.i = 1
        then 'Otkazujem Dogovor. Razlog: ' || format('[%s/%s] ', part.i, header.total)
        else format('Razlog otkazivanja [%s/%s]: ', part.i, header.total) end as text) prefix
      cross join lateral (select substr(chunk.body, char_length(prefix.text) + 1) as content) piece
     where right(m.id::text, 1) = '1'
       and left(chunk.body, char_length(prefix.text)) = prefix.text
       and char_length(piece.content) between 1 and 1967
       and (part.i = header.total or char_length(piece.content) = 1967)
     group by header.total
    having count(*) = header.total
       and sum(char_length(piece.content)) between 1974 and 4000
  ) parts on true;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_exact_location_applicable_v1(p_agreement_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT EXISTS(SELECT 1 FROM public.agreements a JOIN public.needs n ON n.id=a.need_id
  LEFT JOIN public.agreement_versions first_version ON first_version.agreement_id=a.id AND first_version.version=1
  LEFT JOIN public.agreement_versions current_version ON current_version.agreement_id=a.id AND current_version.version=a.current_version
  WHERE a.id=p_agreement_id AND n.execution_location_mode IS DISTINCT FROM 'REMOTE'
   AND coalesce((SELECT e.mode='PHYSICAL' FROM public.agreement_execution e WHERE e.agreement_id=a.id),
       n.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED'),false)
   AND NOT EXISTS(SELECT 1 FROM public.agreement_execution e WHERE e.agreement_id=a.id AND e.mode='REMOTE')
   AND CASE WHEN (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE')) OR first_version.terms ? 'executionScope' OR current_version.terms ? 'executionScope'
      THEN first_version.terms->>'executionScope'='ON_SITE' AND current_version.terms->>'executionScope'='ON_SITE'
       AND EXISTS(SELECT 1 FROM public.agreement_execution e WHERE e.agreement_id=a.id AND e.agreement_version=a.current_version AND e.mode='PHYSICAL')
      ELSE true END);
$function$;

CREATE OR REPLACE FUNCTION private.agreement_invalidation_cleanup_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if new.status not in('CONFIRMED','SUPERSEDED')
    or new.requester_account_id is distinct from old.requester_account_id
    or new.worker_account_id is distinct from old.worker_account_id then
    delete from public.agreement_invalidations_v1 where agreement_id=new.id;
  end if;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.agreement_invalidation_surface_v1()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
select encode(extensions.digest(convert_to(jsonb_build_object(
 'functions',(select jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'metadata',to_jsonb(p)) order by p.oid::regprocedure::text)
   from pg_proc p where p.oid in(select to_regprocedure(signature) from unnest(array[
     'public.rpc_agreement_invalidation_visible_v1(uuid)',
     'private.agreement_message_invalidate_v1()',
     'private.agreement_invalidation_cleanup_v1()',
     'private.agreement_invalidation_surface_v1()']::text[]) signature)
   having count(*)=4),
 'policies',(select jsonb_agg(to_jsonb(p) order by policyname) from pg_policies p
   where schemaname='public' and tablename='agreement_invalidations_v1'),
 'publications',(select jsonb_agg(to_jsonb(p) order by pubname) from pg_publication_tables p
   where schemaname='public' and tablename in('agreement_invalidations_v1','agreement_messages')),
 'publicationFlags',(select jsonb_build_array(puballtables,pubinsert,pubupdate,pubdelete,pubtruncate)
   from pg_publication where pubname='supabase_realtime')
 )::text,'UTF8'),'sha256'),'hex')
$function$;

CREATE OR REPLACE FUNCTION private.agreement_list_instant_v1(p_value text)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  IF length(p_value)>32 OR p_value !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](\.[0-9]{1,6})?(Z|[+-](0[0-9]|1[0-5]):[0-5][0-9])$' THEN
    RETURN NULL;
  END IF;
  RETURN p_value::timestamptz;
EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL;
END;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_list_search_v1(p_value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  SELECT btrim(regexp_replace(replace(regexp_replace(lower(normalize(
    translate(replace(replace(replace(lower(coalesce(p_value,'')),'љ','lj'),'њ','nj'),'џ','dž'),
      'абвгдђежзијклмнопрстћуфхцчш','abvgdđežzijklmnoprstćufhcčš'), NFKD)),
    U&'[\0300-\036f]','','g'),'đ','d'),'[^a-z0-9]+',' ','g'));
$function$;

CREATE OR REPLACE FUNCTION private.agreement_location_receipt(c private.agreement_location_commands)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('agreementId',c.agreement_id,'agreementVersion',c.agreement_version,
 'clientRequestId',c.client_request_id,'kind',c.kind,'state',c.state,'inputSha256',c.input_hash,'recordedAt',c.created_at,'authoritative',true);
$function$;

CREATE OR REPLACE FUNCTION private.agreement_message_invalidate_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare ag public.agreements;
begin
  -- No NEW row field except its Agreement ID enters the projection or any log.
  -- Serialize with lifecycle cleanup: a message cannot recreate the cache from a
  -- pre-terminal snapshot after the closing transaction deleted it.
  select * into ag from public.agreements where id=new.agreement_id for share;
  if not found or ag.status not in('CONFIRMED','SUPERSEDED')
    or private.closure_account_restricted(ag.requester_account_id)
    or private.closure_account_restricted(ag.worker_account_id) then return new; end if;
  insert into public.agreement_invalidations_v1 as cache(agreement_id,revision) values(ag.id,1)
  on conflict(agreement_id) do update set revision=cache.revision+1;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.agreement_messages_v1_view(v jsonb, schema_name text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select (v - 'messages') || jsonb_build_object('schema', schema_name, 'messages', (
    select coalesce(jsonb_agg(case when m->>'kind' = 'VOICE'
        then (m - 'voice') || jsonb_build_object('kind', 'TEXT', 'body', 'Glasovna poruka. Ažuriraj aplikaciju da je poslušaš.')
        else m - 'voice' end order by o), '[]'::jsonb)
    from jsonb_array_elements(v->'messages') with ordinality t(m, o)));$function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_asset_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 perform pg_advisory_xact_lock(private.media_evidence_key_v5(old.account_id));
 if tg_op='DELETE' then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if(new.id,new.account_id,new.agreement_id,new.agreement_version,new.client_request_id,new.attempt_id,new.input_sha256,new.input_bytes,new.input_type,new.admitted_at,new.created_at)
 is distinct from(old.id,old.account_id,old.agreement_id,old.agreement_version,old.client_request_id,old.attempt_id,old.input_sha256,old.input_bytes,old.input_type,old.admitted_at,old.created_at)
 or(old.storage_path is not null and(new.storage_path,new.sanitized_sha256,new.width,new.height,new.byte_size) is distinct from(old.storage_path,old.sanitized_sha256,old.width,old.height,old.byte_size))
 or(old.attached_message_id is not null and(new.attached_message_id,new.state) is distinct from(old.attached_message_id,old.state))
 or(old.cancelled_at is not null and(new.cancelled_at,new.state) is distinct from(old.cancelled_at,old.state))
 or(old.dispatch_state='SETTLED' and(new.dispatch_state,new.dispatch_outcome) is distinct from(old.dispatch_state,old.dispatch_outcome))
 or(old.dispatch_state='DISPATCHING' and new.dispatch_state='NOT_DISPATCHED')
 or(old.state='FAILED' and new.state not in('FAILED','CANCELLED'))
 or(old.state='READY' and new.state not in('READY','CANCELLED'))
 or(old.state='STAGED' and new.state='PROCESSING')
 then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if new.attached_message_id is not null and not exists(select 1 from public.agreement_messages m where m.id=new.attached_message_id
  and m.sender_account_id=new.account_id and m.agreement_id=new.agreement_id and m.agreement_version=new.agreement_version and new.id=any(m.photo_asset_ids))
 then raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode='55000';end if;
 return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_context_v5(a uuid, g uuid, v integer, writing boolean)
 RETURNS public.agreements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare ag public.agreements;begin
 select * into ag from public.agreements where id=g;
 if not found or a is null or (a is distinct from ag.requester_account_id and a is distinct from ag.worker_account_id) then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 if writing then
  perform private.closure_assert_open(ag.requester_account_id,ag.worker_account_id);
  perform pg_advisory_xact_lock(private.agreement_photo_key_v5(a));
  select * into ag from public.agreements where id=g for share;
  perform private.safety_assert_pair(ag.requester_account_id,ag.worker_account_id);
  if ag.status not in('CONFIRMED','SUPERSEDED') then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
  if v is null or v<>ag.current_version then raise exception 'MEDIA_VERSION_CONFLICT' using errcode='PT409';end if;
  if not exists(select 1 from public.agreement_versions where agreement_id=g and version=v and status in('CONFIRMED','SUPERSEDED')) then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
 end if;return ag;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_document_v5(a private.agreement_photo_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',a.account_id,'agreementId',a.agreement_id,'agreementVersion',a.agreement_version,'clientRequestId',a.client_request_id,
 'assetId',a.id,'state',a.state,'attachedMessageId',a.attached_message_id,'photo',case when a.state='READY' then jsonb_build_object('assetId',a.id,'width',a.width,'height',a.height,'byteSize',a.byte_size,'contentType','image/jpeg') else null end,'authoritative',true);$function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_key_v5(a uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
 select hashtextextended('uskoci:agreement-photo:'||a::text,144);$function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_link_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if exists(select 1 from unnest(new.photo_asset_ids)x left join private.agreement_photo_uploads_v5 a on a.id=x
  where a.id is null or a.attached_message_id is distinct from new.id or a.account_id<>new.sender_account_id or a.agreement_id<>new.agreement_id
  or a.agreement_version<>new.agreement_version or a.state<>'READY') then raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode='55000';end if;
 return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_message_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare x uuid;a private.agreement_photo_uploads_v5;begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_op='UPDATE' then
  if old.photo_asset_ids is distinct from new.photo_asset_ids or(cardinality(old.photo_asset_ids)>0 and
   (new.id,new.agreement_id,new.agreement_version,new.sender_account_id,new.client_message_id,new.body) is distinct from
   (old.id,old.agreement_id,old.agreement_version,old.sender_account_id,old.client_message_id,old.body)) then raise exception 'MEDIA_MESSAGE_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 if cardinality(new.photo_asset_ids)=0 then return new;end if;
 if cardinality(new.photo_asset_ids)>6 or array_ndims(new.photo_asset_ids)<>1 or array_lower(new.photo_asset_ids,1)<>1
 or array_position(new.photo_asset_ids,null) is not null or(select count(distinct u) from unnest(new.photo_asset_ids)u)<>cardinality(new.photo_asset_ids)
 or auth.uid() is distinct from new.sender_account_id or new.client_message_id is null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 perform private.agreement_photo_context_v5(new.sender_account_id,new.agreement_id,new.agreement_version,true);
 foreach x in array new.photo_asset_ids loop
  select * into a from private.agreement_photo_uploads_v5 where id=x for update;
  if not found or a.account_id<>new.sender_account_id or a.agreement_id<>new.agreement_id or a.agreement_version<>new.agreement_version
  or a.state<>'READY' or a.attached_message_id is not null then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
 end loop;return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_storage_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_photo_uploads_v5;e private.closure_executions_v5;begin
 if old.bucket_id<>'profile-media' or split_part(old.name,'/',2)<>'agreement-v5' then return case when tg_op='DELETE' then old else new end;end if;
 select * into a from private.agreement_photo_uploads_v5 where storage_path=old.name;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if tg_op='UPDATE' then
  if(to_jsonb(new)-array['last_accessed_at']) is distinct from(to_jsonb(old)-array['last_accessed_at']) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 -- History is not deleted while the account is open. At closure the existing
 -- reviewed policy/generation and a dispatched exact object action are required.
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE' and c.state='DISPATCHED' and c.bucket=old.bucket_id and c.object_path=old.name;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if (e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1'
  and private.closure_erasure_media_protected_v5(a.account_id,old.name))
  or (e.binding->>'adapterVersion' is distinct from 'OWNER_AF_D22_EVENT_ERASURE_V1'
   and (exists(select 1 from private.media_evidence_refs_v5 where asset_id=a.id)
    or exists(select 1 from private.retention_holds where account_id=a.account_id and active)))
 then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_transfer_v5(a private.agreement_photo_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('receipt',private.agreement_photo_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,'sha256',a.sanitized_sha256,
 'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome);$function$;

CREATE OR REPLACE FUNCTION private.agreement_review_deadline_v1(p_agreement_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Fourteen elapsed days from authoritative current-version completion.
 -- No Agreement/update/message date is a substitute for missing completion.
 select x.completed_at+interval '336 hours'
 from public.agreements a
 join public.agreement_execution x on x.agreement_id=a.id and x.agreement_version=a.current_version
 where a.id=p_agreement_id and a.status='COMPLETED' and x.state='COMPLETED'
  and x.completed_at is not null and isfinite(x.completed_at)
  and x.completed_at<=statement_timestamp();
$function$;

CREATE OR REPLACE FUNCTION private.agreement_review_published_v1(p_review_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Review stars are immutable, DELETE is forbidden, and account closure keeps
 -- their rows. A later comment hide/redaction cannot undo bilateral publication.
 -- Account/profile closure, world and block gates remain in the existing readers.
 select coalesce((
  select deadline.at_time is not null and (
    statement_timestamp()>=deadline.at_time or exists(
      select 1 from private.agreement_reviews counterpart
       where counterpart.agreement_id=r.agreement_id
        and counterpart.reviewer_account_id=r.target_account_id
        and counterpart.target_account_id=r.reviewer_account_id))
  from private.agreement_reviews r
  join public.agreements a on a.id=r.agreement_id
  cross join lateral(select private.agreement_review_deadline_v1(a.id) as at_time) deadline
  where r.id=p_review_id
   and r.reviewer_account_id in(a.requester_account_id,a.worker_account_id)
   and r.target_account_id=case when r.reviewer_account_id=a.requester_account_id
     then a.worker_account_id else a.requester_account_id end
 ),false);
$function$;

CREATE OR REPLACE FUNCTION private.agreement_terms_current_v1(p_agreement_id uuid, p_expected_terms_version integer)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid:=auth.uid();
  v_need_id uuid;
  a public.agreements%rowtype;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_expected_terms_version is null or p_expected_terms_version < 1 then
    raise exception 'EXPECTED_TERMS_VERSION_REQUIRED' using errcode='22023';
  end if;
  select ag.need_id into v_need_id from public.agreements ag where ag.id=p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  -- The writers' own lock order: Need first, then the Agreement. The writer re-locks the same rows in this transaction.
  perform 1 from public.needs nd where nd.id=v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  select * into a from public.agreements ag where ag.id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  -- A non-party learns nothing about the version; the writer gives its own refusal.
  if uid<>a.requester_account_id and uid<>a.worker_account_id then return; end if;
  -- A settled Dogovor: the writer's exact replay (or its own refusal) answers, whatever version was shown.
  if a.status in ('CANCELLED','COMPLETED') then return; end if;
  if a.current_version<>p_expected_terms_version then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode='P0001', detail=a.current_version::text;
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_asset_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  -- The account-closure erasure certificate (one locked row, one fixed patch, inside the service-owned SQL transaction) is the only way past this guard.
  if auth.role() = 'service_role' then
    if tg_op in ('UPDATE', 'DELETE') and private.closure_redaction_allowed_v5(tg_relid, tg_op, to_jsonb(old), case when tg_op = 'UPDATE' then to_jsonb(new) else null end) then
      if tg_op = 'DELETE' then return old; end if;
      return new;
    end if;
  end if;
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(old.account_id));
  if tg_op = 'DELETE' then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000'; end if;
  if (new.id, new.account_id, new.agreement_id, new.agreement_version, new.client_request_id, new.attempt_id, new.input_sha256, new.input_bytes, new.input_type, new.admitted_at, new.created_at)
     is distinct from (old.id, old.account_id, old.agreement_id, old.agreement_version, old.client_request_id, old.attempt_id, old.input_sha256, old.input_bytes, old.input_type, old.admitted_at, old.created_at)
     or (old.storage_path is not null and (new.storage_path, new.validated_sha256, new.byte_size, new.duration_ms) is distinct from (old.storage_path, old.validated_sha256, old.byte_size, old.duration_ms))
     or (old.attached_message_id is not null and (new.attached_message_id, new.state) is distinct from (old.attached_message_id, old.state))
     or (old.cancelled_at is not null and (new.cancelled_at, new.state) is distinct from (old.cancelled_at, old.state))
     or (old.dispatch_state = 'SETTLED' and (new.dispatch_state, new.dispatch_outcome) is distinct from (old.dispatch_state, old.dispatch_outcome))
     or (old.dispatch_state = 'DISPATCHING' and new.dispatch_state = 'NOT_DISPATCHED')
     or (old.state = 'FAILED' and new.state not in ('FAILED','CANCELLED'))
     or (old.state = 'READY' and new.state not in ('READY','CANCELLED'))
     or (old.state = 'STAGED' and new.state = 'PROCESSING') then
    raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000';
  end if;
  if new.attached_message_id is not null and not exists(select 1 from public.agreement_messages m where m.id = new.attached_message_id
      and m.sender_account_id = new.account_id and m.agreement_id = new.agreement_id and m.agreement_version = new.agreement_version and m.voice_asset_id = new.id) then
    raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode = '55000';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_context_v1(a uuid, g uuid, v integer, writing boolean)
 RETURNS public.agreements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare ag public.agreements;
begin
  select * into ag from public.agreements where id = g;
  if not found or (a is distinct from ag.requester_account_id and a is distinct from ag.worker_account_id) then
    raise exception 'MEDIA_NOT_FOUND' using errcode = '42501';
  end if;
  if writing then
    perform private.closure_assert_open(ag.requester_account_id, ag.worker_account_id);
    perform pg_advisory_xact_lock(private.agreement_voice_key_v1(a));
    select * into ag from public.agreements where id = g for share;
    perform private.safety_assert_pair(ag.requester_account_id, ag.worker_account_id);
    if ag.status not in ('CONFIRMED','SUPERSEDED') then raise exception 'MEDIA_NOT_EDITABLE' using errcode = '42501'; end if;
    if v is null or v <> ag.current_version then raise exception 'MEDIA_VERSION_CONFLICT' using errcode = 'PT409'; end if;
    if not exists(select 1 from public.agreement_versions where agreement_id = g and version = v and status in ('CONFIRMED','SUPERSEDED')) then
      raise exception 'MEDIA_NOT_EDITABLE' using errcode = '42501';
    end if;
  end if;
  return ag;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_document_v1(a private.agreement_voice_uploads_v1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object('accountId', a.account_id, 'agreementId', a.agreement_id, 'agreementVersion', a.agreement_version, 'clientRequestId', a.client_request_id,
    'assetId', a.id, 'state', a.state, 'attachedMessageId', a.attached_message_id,
    'voice', case when a.state = 'READY' then jsonb_build_object('assetId', a.id, 'durationMs', a.duration_ms, 'byteSize', a.byte_size, 'contentType', 'audio/mp4') else null end,
    'authoritative', true);$function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_key_v1(a uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
  select hashtextextended('uskoci:agreement-voice:' || a::text, 1);$function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_link_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if new.voice_asset_id is not null and not exists(select 1 from private.agreement_voice_uploads_v1 a
      where a.id = new.voice_asset_id and a.attached_message_id = new.id and a.account_id = new.sender_account_id
        and a.agreement_id = new.agreement_id and a.agreement_version = new.agreement_version and a.state = 'READY') then
    raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode = '55000';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_message_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1;
begin
  -- The account-closure erasure certificate (one locked row, one fixed patch, inside the service-owned SQL transaction) is the only way past this guard.
  if auth.role() = 'service_role' then
    if tg_op in ('UPDATE', 'DELETE') and private.closure_redaction_allowed_v5(tg_relid, tg_op, to_jsonb(old), case when tg_op = 'UPDATE' then to_jsonb(new) else null end) then
      if tg_op = 'DELETE' then return old; end if;
      return new;
    end if;
  end if;
  if tg_op = 'UPDATE' then
    if old.voice_asset_id is distinct from new.voice_asset_id
       or (old.voice_asset_id is not null and (new.id, new.agreement_id, new.agreement_version, new.sender_account_id, new.client_message_id, new.body, new.photo_asset_ids)
           is distinct from (old.id, old.agreement_id, old.agreement_version, old.sender_account_id, old.client_message_id, old.body, old.photo_asset_ids)) then
      raise exception 'MEDIA_MESSAGE_IMMUTABLE' using errcode = '55000';
    end if;
    return new;
  end if;
  if new.voice_asset_id is null then return new; end if;
  if auth.uid() is distinct from new.sender_account_id or new.client_message_id is null or btrim(new.body) <> '' or cardinality(new.photo_asset_ids) <> 0 then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
  end if;
  perform private.agreement_voice_context_v1(new.sender_account_id, new.agreement_id, new.agreement_version, true);
  select * into a from private.agreement_voice_uploads_v1 where id = new.voice_asset_id for update;
  if not found or a.account_id <> new.sender_account_id or a.agreement_id <> new.agreement_id or a.agreement_version <> new.agreement_version
     or a.state <> 'READY' or a.attached_message_id is not null then
    raise exception 'MEDIA_NOT_EDITABLE' using errcode = '42501';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_storage_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1; e private.closure_executions_v5;
begin
  if old.bucket_id <> 'agreement-voice' then return case when tg_op = 'DELETE' then old else new end; end if;
  select * into a from private.agreement_voice_uploads_v1 where storage_path = old.name;
  if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000'; end if;
  if tg_op = 'UPDATE' then
    if (to_jsonb(new) - array['last_accessed_at']) is distinct from (to_jsonb(old) - array['last_accessed_at']) then
      raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000';
    end if;
    return new;
  end if;
  perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
  select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation = x.generation and c.account_id = x.account_id
    where x.account_id = a.account_id and x.state = 'EXECUTING' and c.kind = 'STORAGE_DELETE' and c.state = 'DISPATCHED' and c.bucket = old.bucket_id and c.object_path = old.name;
  if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000'; end if;
  perform private.closure_assert_current_v5(e);
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
  -- Only an account-wide hold refuses (it is also a hard closure blocker); a hold scoped to one AI conversation never protects a voice object.
  if exists(select 1 from private.retention_holds where account_id = a.account_id and active and conversation_id is null) then
    raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode = '55000';
  end if;
  return old;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_surface_v1()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
select encode(extensions.digest(convert_to(jsonb_build_object(
 'bucket',(select jsonb_build_object('id',b.id,'name',b.name,'public',b.public,'fileSizeLimit',b.file_size_limit,'allowedMimeTypes',b.allowed_mime_types)
   from storage.buckets b where b.id='agreement-voice'),
 'policies',(select coalesce(jsonb_agg(jsonb_build_object('name',p.policyname,'permissive',p.permissive,'roles',p.roles,'cmd',p.cmd,'qual',p.qual,'withCheck',p.with_check)
   order by p.policyname),'[]'::jsonb) from pg_policies p where p.schemaname='storage' and p.tablename='objects'
   and (p.permissive='RESTRICTIVE' or coalesce(p.qual,'')||coalesce(p.with_check,'') like '%agreement-voice%')),
 'rowSecurity',(select jsonb_build_array(c.relrowsecurity,c.relforcerowsecurity) from pg_class c where c.oid='storage.objects'::regclass)
 )::text,'UTF8'),'sha256'),'hex')
$function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_transfer_v1(a private.agreement_voice_uploads_v1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object('receipt', private.agreement_voice_document_v1(a), 'attemptId', a.attempt_id, 'path', a.storage_path, 'sha256', a.validated_sha256,
    'byteSize', a.byte_size, 'durationMs', a.duration_ms, 'dispatchState', a.dispatch_state, 'dispatchOutcome', a.dispatch_outcome);$function$;

CREATE OR REPLACE FUNCTION private.ai_account_eligible_v1(p_account_id uuid)
 RETURNS boolean
 LANGUAGE sql
 SET search_path TO 'pg_catalog'
AS $function$
  SELECT p_account_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM auth.users u
      JOIN public.app_accounts a ON a.id=u.id
      WHERE u.id=p_account_id AND u.confirmed_at IS NOT NULL
        AND u.is_anonymous IS FALSE AND u.deleted_at IS NULL
        AND (u.banned_until IS NULL OR u.banned_until<=clock_timestamp())
    )
    AND NOT private.closure_account_restricted(p_account_id);
$function$;

CREATE OR REPLACE FUNCTION private.ai_budget_reconcile_stale_v1(p_limit integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  candidate record;
  reservation private.ai_test_reservations_v5%rowtype;
  processed integer := 0;
  estimated_microusd bigint := 0;
BEGIN
  IF p_limit IS NULL OR p_limit < 1 OR p_limit > 100 THEN
    RAISE EXCEPTION 'AI_BUDGET_SWEEP_LIMIT_INVALID' USING ERRCODE = '22023';
  END IF;

  FOR candidate IN
    SELECT stale.operation_id
      FROM private.ai_test_reservations_v5 AS stale
     WHERE stale.settled_microusd IS NULL
       AND stale.created_at < statement_timestamp() - interval '24 hours'
       AND NOT EXISTS (SELECT 1 FROM private.ai_test_usage_v5 AS usage
                        WHERE usage.operation_id = stale.operation_id)
     ORDER BY stale.created_at, stale.operation_id
     LIMIT p_limit
  LOOP
    -- Same lock order as the existing reserve/record/release RPCs.
    PERFORM 1 FROM private.ai_test_budget_v5 WHERE singleton FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'AI_TEST_BUDGET_NOT_READY' USING ERRCODE = '55000';
    END IF;
    SELECT * INTO reservation
      FROM private.ai_test_reservations_v5
     WHERE operation_id = candidate.operation_id
     FOR UPDATE;
    IF NOT FOUND OR reservation.settled_microusd IS NOT NULL THEN
      CONTINUE;
    END IF;
    -- A usage row belongs to the measured path; never overwrite it.
    IF EXISTS (SELECT 1 FROM private.ai_test_usage_v5
                WHERE operation_id = candidate.operation_id) THEN
      CONTINUE;
    END IF;
    UPDATE private.ai_test_reservations_v5
       SET settled_microusd = reservation.max_cost_microusd,
           settlement_basis = 'CONSERVATIVE_ESTIMATE_UNMEASURED',
           settled_at = statement_timestamp()
     WHERE operation_id = candidate.operation_id
       AND settled_microusd IS NULL;
    IF FOUND THEN
      processed := processed + 1;
      estimated_microusd := estimated_microusd + reservation.max_cost_microusd;
    END IF;
  END LOOP;

  RETURN jsonb_build_object('estimatedCount', processed,
                            'estimatedMicrousd', estimated_microusd,
                            'releasedMicrousd', 0);
END
$function$;

CREATE OR REPLACE FUNCTION private.ai_claim_need_turn_context_v1(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_user_message text, p_location_context jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;t private.ai_need_turn_commands;request_hash_value text;ctx jsonb;now_at timestamptz;attempt uuid;turn jsonb;
begin
 if p_account_id is null or p_conversation_id is null or p_client_request_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22023';end if;
 if p_user_message is null or char_length(btrim(p_user_message)) not between 1 and 4000 then raise exception 'USER_MESSAGE_INVALID' using errcode='22023';end if;
 if p_location_context is not null and not private.ai_location_context_valid(p_location_context) then raise exception 'LOCATION_CONTEXT_INVALID' using errcode='PT409';end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 now_at:=clock_timestamp();
 request_hash_value:=private.ai_location_request_hash(c.id,p_user_message,p_location_context);
 select * into t from private.ai_need_turn_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if found and t.conversation_id<>c.id then raise exception 'AI_REQUEST_ID_REUSED' using errcode=case when p_location_context is null then '22023' else 'PT409' end;end if;
 if t.cancelled_at is not null then
  if t.request_hash<>repeat('0',64) and t.request_hash<>request_hash_value then raise exception 'AI_REQUEST_ID_REUSED' using errcode=case when p_location_context is null then '22023' else 'PT409' end;end if;
  return jsonb_build_object('turn',private.ai_need_turn_status(p_account_id,c.id,p_client_request_id),'claim',null);
 end if;
 if found and (t.conversation_id<>c.id or t.request_hash<>request_hash_value) then raise exception 'AI_REQUEST_ID_REUSED' using errcode=case when p_location_context is null then '22023' else 'PT409' end;end if;
 turn:=private.ai_need_turn_status(p_account_id,c.id,p_client_request_id);
 if not (turn->>'retryAllowed')::boolean then
  if t.turn_id is null then
   insert into private.ai_need_turn_commands(account_id,client_request_id,conversation_id,request_hash,state)
   values(p_account_id,p_client_request_id,c.id,request_hash_value,'FAILED');
   turn:=private.ai_need_turn_status(p_account_id,c.id,p_client_request_id);
  end if;
  return jsonb_build_object('turn',turn,'claim',null);
 end if;
 if (select count(*) from private.ai_need_turn_commands x cross join lateral unnest(x.attempt_times) a(started)
  where x.account_id=p_account_id and a.started>now_at-interval '1 minute')>=6
 then raise exception 'AI_RATE_LIMITED' using errcode='P0001';end if;
 if p_location_context is not null and not private.ai_location_review_matches(c.id,p_location_context) then raise exception 'LOCATION_VERSION_CONFLICT' using errcode='PT409';end if;
 ctx:=private.ai_need_turn_context(c.id);attempt:=gen_random_uuid();
 if t.turn_id is null then
  insert into private.ai_need_turn_commands(account_id,client_request_id,conversation_id,request_hash,state,context_hash,attempt_id,lease_expires_at,attempt_times)
  values(p_account_id,p_client_request_id,c.id,request_hash_value,'PROCESSING',ctx->>'sha256',attempt,now_at+interval '90 seconds',array[now_at]);
 else
  update private.ai_need_turn_commands set state='PROCESSING',context_hash=ctx->>'sha256',attempt_id=attempt,
   lease_expires_at=now_at+interval '90 seconds',updated_at=now_at,
   attempt_times=array(select x from unnest(attempt_times) x where x>now_at-interval '1 minute')||array[now_at]
  where account_id=p_account_id and client_request_id=p_client_request_id;
 end if;
 return jsonb_build_object('turn',private.ai_need_turn_status(p_account_id,c.id,p_client_request_id),
  'claim',jsonb_build_object('attemptId',attempt,'leaseExpiresAt',now_at+interval '90 seconds','context',ctx->'context'));
end $function$;

CREATE OR REPLACE FUNCTION private.ai_complete_need_turn_v2_core(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_capture_schedule_continuity boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;t private.ai_need_turn_commands;raw jsonb;receipt_value jsonb;hash_value text;now_at timestamptz;
 continuity_source jsonb;continuity_prior jsonb;continuity_after jsonb;
 continuity_hint private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
begin
 if p_capture_schedule_continuity is null then raise exception 'R06_CONTINUITY_MODE_REQUIRED' using errcode='22023';end if;
 if p_account_id is null or p_conversation_id is null or p_client_request_id is null or p_attempt_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22023';end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 select * into t from private.ai_need_turn_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 hash_value:=encode(extensions.digest(convert_to(jsonb_build_object('conversationId',c.id,'text',btrim(p_user_message))::text,'UTF8'),'sha256'),'hex');
 if not found or t.conversation_id<>c.id or t.request_hash<>hash_value then raise exception 'AI_REQUEST_ID_REUSED' using errcode='22023';end if;
 if t.state='SUCCEEDED' then return private.ai_need_turn_status(p_account_id,c.id,p_client_request_id);end if;
 if t.state<>'PROCESSING' or t.attempt_id<>p_attempt_id or not t.provider_dispatched or t.cancelled_at is not null then return private.ai_need_turn_status(p_account_id,c.id,p_client_request_id);end if;
 now_at:=clock_timestamp();
 if c.status<>'OPEN' or t.lease_expires_at<=now_at or t.context_hash is distinct from (private.ai_need_turn_context(c.id)->>'sha256') then
  update private.ai_need_turn_commands set state='FAILED',updated_at=now_at where account_id=p_account_id and client_request_id=p_client_request_id;
  return private.ai_need_turn_status(p_account_id,c.id,p_client_request_id);
 end if;

 -- Carry only a successful existing classification across a scheduling-only turn.
 -- This is a fresh non-authoritative capture, never mutation of an old receipt.
 IF p_capture_schedule_continuity AND p_safety IN ('ALLOW','CLARIFY') AND jsonb_typeof(p_proposals)='array'
    AND jsonb_array_length(p_proposals)>0 AND NOT EXISTS(
      SELECT 1 FROM jsonb_array_elements(p_proposals) p
      WHERE p->>'key' IS NULL OR p->>'key' NOT IN
        ('need.starts_at','need.ends_at','need.schedule_kind')) THEN
   BEGIN
     continuity_source:=private.ai_task_review_source(c.id);
   EXCEPTION WHEN SQLSTATE '55000' THEN
     -- Media not ready: preserve the existing completion; do not reuse a hint.
     continuity_source:=NULL;
   END;
   IF continuity_source IS NOT NULL THEN
     -- The new claim is part of the complete source. Reconstruct the exact
     -- previous capture source by removing only this owned incoming turn.
     continuity_prior:=jsonb_set(continuity_source,'{turns}',coalesce((
       SELECT jsonb_agg(x ORDER BY x->>'id')
       FROM jsonb_array_elements(continuity_source->'turns') x
       WHERE x->>'id' IS DISTINCT FROM t.turn_id::text),'[]'::jsonb));
     SELECT h.* INTO continuity_hint FROM private.work_taxonomy_gemini_turn_hints_v1 h
     WHERE h.purpose='NEED_SERVICE' AND h.account_id=p_account_id AND h.conversation_id=c.id
       AND h.source_fingerprint=encode(extensions.digest(continuity_prior::text,'sha256'),'hex')
       AND h.catalog_version=(SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton)
     ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
   END IF;
 END IF;

 -- Existing V2 writer owns proposal validation, supersession, provenance and messages.
 raw:=public.rpc_ai_apply_interview_turn_v2_service(p_account_id,c.id,p_user_message,p_assistant_message,p_safety,p_proposals);
 receipt_value:=jsonb_build_object('userMessageId',raw->'userMessageId','assistantMessageId',raw->'assistantMessageId',
  'proposedCount',raw->'proposedCount','safety',raw->'safety','schemaVersion',raw->'schemaVersion','authoritative',raw->'authoritative');
 if raw->>'conversationId' is distinct from c.id::text or raw->>'schemaVersion' is distinct from 'NEED_FACT_V2'
  or raw->'authoritative' is distinct from 'true'::jsonb or raw->>'userMessageId' is null or raw->>'assistantMessageId' is null
  or (raw->>'proposedCount')::integer not between 0 and 22
 then raise exception 'AI_TURN_RECEIPT_INVALID' using errcode='P0001';end if;
 update private.ai_need_turn_commands set state='SUCCEEDED',receipt=receipt_value,updated_at=clock_timestamp()
 where account_id=p_account_id and client_request_id=p_client_request_id;

 IF continuity_hint.id IS NOT NULL AND raw->>'safety' IN ('ALLOW','CLARIFY') THEN
   continuity_after:=private.ai_task_review_source(c.id);
   -- Recheck all non-scheduling fact rows and media/Need/conversation state.
   -- No name, category, mode, handoff, description or ownership relaxation.
   IF (continuity_after-'facts'-'messages'-'turns')=(continuity_source-'facts'-'messages'-'turns')
     AND coalesce((SELECT jsonb_agg(x ORDER BY x->>'fact_key',x->>'id')
       FROM jsonb_array_elements(continuity_after->'facts') x
       WHERE x->>'fact_key' NOT IN ('need.starts_at','need.ends_at','need.schedule_kind')),'[]'::jsonb)
       =coalesce((SELECT jsonb_agg(x ORDER BY x->>'fact_key',x->>'id')
       FROM jsonb_array_elements(continuity_source->'facts') x
       WHERE x->>'fact_key' NOT IN ('need.starts_at','need.ends_at','need.schedule_kind')),'[]'::jsonb)
     AND continuity_hint.catalog_version=(SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton) THEN
     PERFORM public.rpc_taxonomy_capture_gemini_turn_hints_service(p_account_id,c.id,p_client_request_id,
       t.turn_id,p_attempt_id,'NEED_SERVICE',continuity_hint.catalog_version,continuity_hint.proposals);
   END IF;
 END IF;

 return private.ai_need_turn_status(p_account_id,c.id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION private.ai_location_context_valid(v jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare p jsonb;a jsonb;
begin
 if v is null or jsonb_typeof(v)<>'object' or octet_length(v::text)>40000
 or (select count(*) from jsonb_object_keys(v))<>9
 or not(v ?& array['version','promptToken','reviewRevision','slot','phase','question','query','proposal','alternatives'])
 or v->'version'<>'1'::jsonb
 or jsonb_typeof(v->'promptToken')<>'string' or v->>'promptToken'!~*'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or jsonb_typeof(v->'reviewRevision')<>'string' or v->>'reviewRevision'!~'^[0-9a-f]{64}$'
 or jsonb_typeof(v->'slot')<>'string' or v->>'slot'!~'^(start|end|serviceArea|waypoints/([0-9]|1[0-9]))$'
 or jsonb_typeof(v->'phase') is distinct from 'string' or coalesce(v->>'phase','') not in('PROPOSAL','AMBIGUOUS','UNRESOLVED')
 or jsonb_typeof(v->'question')<>'string' or char_length(btrim(v->>'question')) not between 1 and 300
 or jsonb_typeof(v->'query')<>'string' or char_length(v->>'query')>1000
 or jsonb_typeof(v->'alternatives')<>'array' or jsonb_array_length(v->'alternatives')>20 then return false;end if;
 p:=v->'proposal';
 if (v->>'phase'='PROPOSAL') is distinct from (p<>'null'::jsonb) then return false;end if;
 if p<>'null'::jsonb and (jsonb_typeof(p)<>'object' or (select count(*) from jsonb_object_keys(p))<>2
 or not(p ?& array['id','label']) or jsonb_typeof(p->'id')<>'string'
 or p->>'id'!~*'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or jsonb_typeof(p->'label')<>'string' or char_length(btrim(p->>'label')) not between 1 and 1000) then return false;end if;
 if v->>'phase'='AMBIGUOUS' and jsonb_array_length(v->'alternatives')<2
 or v->>'phase'='UNRESOLVED' and jsonb_array_length(v->'alternatives')<>0 then return false;end if;
 for a in select value from jsonb_array_elements(v->'alternatives') loop
  if jsonb_typeof(a)<>'object' or (select count(*) from jsonb_object_keys(a))<>2 or not(a ?& array['id','label'])
  or jsonb_typeof(a->'id')<>'string' or char_length(btrim(a->>'id')) not between 1 and 160
  or jsonb_typeof(a->'label')<>'string' or char_length(btrim(a->>'label')) not between 1 and 1000 then return false;end if;
 end loop;
 return (select count(*)=count(distinct value->>'id') from jsonb_array_elements(v->'alternatives'));
exception when others then return false;
end $function$;

CREATE OR REPLACE FUNCTION private.ai_location_request_hash(cid uuid, body text, ctx jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(case when ctx is null
 then jsonb_build_object('conversationId',cid,'text',btrim(body))
 else jsonb_build_object('conversationId',cid,'text',btrim(body),'mode','locationReply','locationContext',ctx) end::text,'UTF8'),'sha256'),'hex');
$function$;

CREATE OR REPLACE FUNCTION private.ai_location_review_matches(cid uuid, ctx jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r jsonb;geo jsonb;s text;
begin
 r:=private.need_location_review_document(cid);geo:=r#>'{value,geography}';s:=ctx->>'slot';
 if r->>'revision' is distinct from ctx->>'reviewRevision' or r->'editable' is distinct from 'true'::jsonb then return false;end if;
 if s like 'waypoints/%' then
  return coalesce(jsonb_typeof(geo->'waypoints')='array' and (split_part(s,'/',2))::integer<jsonb_array_length(geo->'waypoints'),false);
 end if;
 return coalesce(geo ? s and geo->s<>'null'::jsonb,false);
end $function$;

CREATE OR REPLACE FUNCTION private.ai_location_turn_document(aid uuid, cid uuid, rid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare normal jsonb;binding jsonb;
begin
 normal:=private.ai_need_turn_status(aid,cid,rid);
 select receipt->'location' into binding from private.ai_need_turn_commands
 where account_id=aid and conversation_id=cid and client_request_id=rid and state='SUCCEEDED';
 return jsonb_build_object('turn',normal,'location',binding);
end $function$;

CREATE OR REPLACE FUNCTION private.ai_need_turn_context(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;history jsonb;facts jsonb;provider_facts jsonb;binding jsonb;material jsonb;
 slots jsonb:='[]'::jsonb;review_prepared boolean:=false;classification jsonb;
begin
 select * into c from public.ai_conversations where id=p_conversation_id;
 if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 select coalesce(jsonb_agg(to_jsonb(m) order by m.sequence_no),'[]'::jsonb) into history from
  (select id,role,body,safety,sequence_no from public.ai_messages where conversation_id=c.id order by sequence_no desc limit 40) m;
 select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'fact_key',f.fact_key,'fact_value',f.fact_value,
  'value_type',f.value_type,'display_value',f.display_value,'fact_schema_version',f.fact_schema_version,
  'status',f.status,'source',f.source,'created_at',f.created_at) order by f.created_at,f.id),'[]'::jsonb)
 into facts from public.ai_structured_facts f where f.conversation_id=c.id and f.superseded_at is null;
 if jsonb_array_length(facts)>64 then raise exception 'AI_CONTEXT_TOO_LARGE' using errcode='22001';end if;
 binding:=jsonb_build_object('conversationId',c.id,'accountId',c.account_id,'status',c.status,
  'boundNeedId',c.bound_need_id,'schema',c.fact_schema_version,'editBase',c.need_edit_base_fingerprint);
 material:=jsonb_build_object('binding',binding,'history',history,'facts',facts);
 if octet_length(material::text)>524288 then raise exception 'AI_CONTEXT_TOO_LARGE' using errcode='22001';end if;
 -- The full material hash fences manual edits, but the private witness never
 -- leaves SQL. Only the current AI-proposable registry reaches the provider.
 select coalesce(jsonb_agg(f.value-'id' order by f.ordinality),'[]'::jsonb) into provider_facts
 from jsonb_array_elements(facts) with ordinality f(value,ordinality)
 join private.need_fact_registry r on r.fact_key=f.value->>'fact_key'
 where f.value->>'fact_key' not in('need.resolved_location','need.public_photo_paths','need.verified_identity_required');
 -- AI-7: which points the person confirmed for the CURRENT place (slot names only), and whether the prepared review still matches.
 with cur as (select f.value->>'fact_key' k,f.value->'fact_value' v from jsonb_array_elements(facts) f(value) where f.value->>'status'<>'UNKNOWN'),
  rl as (select v from cur where k='need.resolved_location' and jsonb_typeof(v)='object' and jsonb_typeof(v->'points')='array')
 select coalesce(jsonb_agg(distinct p->>'slot') filter (where jsonb_typeof(p->'slot')='string'),'[]'::jsonb) into slots
 from rl cross join lateral jsonb_array_elements(rl.v->'points') p
 where rl.v#>'{binding,geography}' is not distinct from (select v from cur where k='need.task_geography' limit 1)
  and rl.v#>'{binding,taskCountryCode}' is not distinct from (select v from cur where k='need.task_country_code' limit 1)
  and coalesce(rl.v#>'{binding,exactAddress}','null'::jsonb) is not distinct from coalesce((select v from cur where k='need.exact_address' limit 1),'null'::jsonb);
 if exists(select 1 from private.ai_task_reviews r where r.conversation_id=c.id and r.expires_at>clock_timestamp()) then
  begin
   review_prepared:=exists(select 1 from private.ai_task_reviews r where r.conversation_id=c.id and r.expires_at>clock_timestamp()
    and r.source_hash=encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex'));
  exception when others then review_prepared:=false;
  end;
 end if;
 -- ROOT MASTER 09.12.2026: Gemini continues from the last accepted decision of THIS conversation (its own
 -- completed-turn hint table; no second memory). current=false: service, mode or handoff changed since then.
 select jsonb_build_object('current',coalesce(h.catalog_resolution->>'classificationInputDigest'
   =private.taxonomy_need_classification_digest_v2(c.account_id,c.id),false),
  'decisions',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('mode',d->>'mode','action',d->>'action',
    'categoryId',nullif(d->>'categoryId',''),'categoryLabel',k.label,'parentId',nullif(d->>'parentId',''),'parentLabel',pk.label,
    'path',case when jsonb_typeof(d->'path')='array' then d->'path' end)) order by x.o),'[]'::jsonb)
   from jsonb_array_elements(h.proposals) with ordinality x(d,o)
   left join private.work_taxonomy_categories k on k.id::text=d->>'categoryId'
   left join private.work_taxonomy_categories pk on pk.id::text=d->>'parentId'))
 into classification
 from private.work_taxonomy_gemini_turn_hints_v1 h
 where h.purpose='NEED_SERVICE' and h.account_id=c.account_id and h.conversation_id=c.id
  and h.catalog_resolution->>'state'='RESOLVED' and jsonb_typeof(h.proposals)='array'
  and jsonb_array_length(h.proposals) between 1 and 2
 order by h.created_at desc,h.id desc limit 1;
 return jsonb_build_object('sha256',encode(extensions.digest(convert_to(material::text,'UTF8'),'sha256'),'hex'),
  'context',jsonb_build_object('schemaVersion','NEED_FACT_V2',
  'history',(select coalesce(jsonb_agg(h.value-'id'-'safety' order by h.position),'[]'::jsonb) from jsonb_array_elements(history) with ordinality h(value,position)),
  'activeFacts',provider_facts,
  'placeState',jsonb_build_object('confirmedSlots',slots,'reviewPrepared',review_prepared),
  'classification',classification));
end $function$;

CREATE OR REPLACE FUNCTION private.ai_need_turn_status(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;t private.ai_need_turn_commands;ready boolean;state_value text;
begin
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for share;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2'
 then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 if p_client_request_id is null then raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';end if;
 select * into t from private.ai_need_turn_commands where account_id=p_account_id and client_request_id=p_client_request_id;
 if found and t.conversation_id<>c.id then raise exception 'AI_REQUEST_ID_REUSED' using errcode='22023';end if;
 ready:=c.status='OPEN' and not exists(select 1 from private.ai_need_turn_commands x where x.conversation_id=c.id
  and x.client_request_id<>p_client_request_id and x.state='PROCESSING' and (x.lease_expires_at is null or x.lease_expires_at > clock_timestamp()));
 state_value:=case when t.turn_id is null then 'ABSENT' else t.state end;
 return jsonb_build_object('conversationId',c.id,'clientRequestId',p_client_request_id,'state',state_value,'turnId',t.turn_id,
  'retryAllowed',ready and (state_value='ABSENT' or (state_value='FAILED' and not t.provider_dispatched and t.cancelled_at is null and t.prepared_at is null)),
  'receipt',t.receipt-'location');
end $function$;

CREATE OR REPLACE FUNCTION private.ai_task_review_command_document(rid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('reviewId',c.review_id,'clientRequestId',c.client_request_id,'needId',c.need_id,
  'needRevision',c.need_revision,'state',case when c.state='EVALUATING' and c.lease_expires_at<statement_timestamp()
   then 'UNKNOWN_OUTCOME' else c.state end,'evaluation',c.evaluation,'published',c.published,'authoritative',true)
 from private.ai_task_review_commands c where c.review_id=rid;
$function$;

CREATE OR REPLACE FUNCTION private.ai_task_review_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;
 raise exception 'TASK_REVIEW_IMMUTABLE' using errcode='55000'; end $function$;

CREATE OR REPLACE FUNCTION private.ai_task_review_policy(country text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b private.publication_policy_bundles; refs jsonb; policy jsonb; market jsonb;
begin
 select to_jsonb(m) into market from private.location_market_configs m where m.country_code=country;
 select * into b from private.publication_policy_bundles where id=private.current_publication_policy_bundle('RS_PUBLICATION_POLICY_MINIMUM',country,statement_timestamp());
 if b.id is not null then
  policy:=private.publication_policy_document(b.id);
  select coalesce(jsonb_agg(to_jsonb(r) order by r.rule_id),'[]'::jsonb) into refs from private.publication_policy_rule_refs r where bundle_id=b.id;
 end if;
 return jsonb_build_object('country',country,'market',market,'bundleId',b.id,'version',b.version,
  'contentSha256',case when b.id is null or policy is null then null else
    encode(extensions.digest(convert_to(jsonb_build_object('bundle',to_jsonb(b),'ruleRefs',refs,'policy',policy)::text,'UTF8'),'sha256'),'hex') end);
end $function$;

CREATE OR REPLACE FUNCTION private.ai_task_review_source(cid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare d jsonb; aid uuid; refs text[];
begin
 d:=private.ai_task_review_source_before_media(cid); aid:=(d#>>'{conversation,accountId}')::uuid; refs:=private.media_task_refs(cid);
 if not private.media_refs_ready(aid,refs) or exists(select 1 from private.owned_media_assets where conversation_id=cid and selected and state in('PROCESSING','STAGED'))
 then raise exception 'PUBLIC_MEDIA_NOT_READY' using errcode='55000'; end if;
 return d||jsonb_build_object('media',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'ref',a.storage_path,'sha256',a.sanitized_sha256,
  'width',a.width,'height',a.height,'bytes',a.byte_size) order by a.storage_path) from private.owned_media_assets a where a.storage_path=any(refs)),'[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION private.ai_task_review_source_before_media(cid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('conversation',jsonb_build_object('id',c.id,'accountId',c.account_id,
  'purpose',c.purpose,'status',c.status,'boundNeedId',c.bound_need_id,'schemaVersion',c.fact_schema_version,'editBase',c.need_edit_base_fingerprint),
  'need',case when c.bound_need_id is null then null else (select jsonb_build_object('id',n.id,'revision',n.revision,'status',n.status,
    'marker',private.need_edit_base_marker(n.id)) from public.needs n where n.id=c.bound_need_id) end,
  'facts',coalesce((select jsonb_agg(to_jsonb(f) order by f.fact_key,f.id) from public.ai_structured_facts f
   where f.conversation_id=c.id and f.superseded_at is null),'[]'::jsonb),
  'messages',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'sequence',m.sequence_no,'safety',m.safety)
   order by m.sequence_no) from public.ai_messages m where m.conversation_id=c.id),'[]'::jsonb),
  'turns',coalesce((select jsonb_agg(jsonb_build_object('id',t.turn_id,'state',t.state,'attempt',t.attempt_id)
   order by t.turn_id) from private.ai_need_turn_commands t where t.conversation_id=c.id),'[]'::jsonb))
 from public.ai_conversations c where c.id=cid;
$function$;

CREATE OR REPLACE FUNCTION private.ai_test_price_microusd(p_prompt_tokens integer, p_output_tokens integer)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select ceil(coalesce(p_prompt_tokens,0) * 0.75 + coalesce(p_output_tokens,0) * 3.75)::bigint;
$function$;

CREATE OR REPLACE FUNCTION private.ai_test_stt_price_microusd(p_audio_bytes bigint, p_transcript_chars integer)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select ceil(
    -- input: seconds x 25 tokens x 3.50 microUSD per token
    (greatest(p_audio_bytes, 0)::numeric / 32000.0) * 25 * 3.50
    -- output: conservative token bound x 21.00 microUSD per token
    + greatest(ceil((greatest(p_audio_bytes, 0)::numeric / 32000.0) / 60.0 * 175), ceil(greatest(p_transcript_chars, 0)::numeric / 2.0)) * 21.00
  )::bigint;
$function$;

CREATE OR REPLACE FUNCTION private.ai_turn_sweep_v5(p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  -- Maintenance callers can supply an earlier observation time, never a future
  -- authority to fail a live Need, Worker or preselection request.
  v_cutoff timestamptz := least(coalesce(p_at, statement_timestamp()), clock_timestamp()) - interval '10 minutes';
  v_need integer := 0; v_worker integer := 0; v_qa integer := 0; v_review integer := 0; v_errors jsonb := '[]'::jsonb;
begin
  -- A future caller-supplied p_at cannot expire recoverable input. A terminal
  -- request with no canonical copy retains its exact text, not the obsolete
  -- provider prompt, catalog, history and runtime snapshot. No retention
  -- duration, account policy, money, command identity or lease changes here.
  declare
    input_relation text;copy_predicate text;minimize_predicate text;eligible_predicate text;
    candidate record;locked_input record;retained_input jsonb;
    input_cutoff timestamptz:=least(coalesce(p_at,statement_timestamp()),clock_timestamp());
  begin
    foreach input_relation in array array['private.ai_need_turn_commands','private.worker_ai_turns'] loop
      copy_predicate:=case when input_relation='private.ai_need_turn_commands' then
        $copy$t.state='SUCCEEDED' and t.receipt->'authoritative'='true'::jsonb
          and exists(select 1 from public.ai_messages m where m.id=case
           when (t.receipt->>'userMessageId')~*'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
           then (t.receipt->>'userMessageId')::uuid else null end
           and m.account_id=t.account_id and m.conversation_id=t.conversation_id and m.role='USER'
           and m.body=t.prepared_input#>>'{input,userText}')$copy$
        else $copy$exists(select 1 from public.ai_messages m where m.id=t.user_message_id
           and m.account_id=t.account_id and m.conversation_id=t.conversation_id and m.role='USER'
           and m.body=t.prepared_input#>>'{input,userText}')$copy$ end;
      -- Only the exact original format and its valid digest are eligible for
      -- minimization. Unknown/corrupt formats remain for explicit diagnosis.
      -- Already minimized rows never consume another bounded cleanup slot.
      minimize_predicate:=$minimize$(t.state<>'PROCESSING' or t.cancelled_at is not null or t.lease_expires_at<=$3)
        and t.prepared_input->>'schemaVersion'='R06_PREPARED_TEXT_V1'
        and jsonb_typeof(t.prepared_input#>'{input,userText}')='string'
        and encode(extensions.digest(t.prepared_input::text,'sha256'),'hex')=t.prepared_input_sha256$minimize$;
      eligible_predicate:=format(
        't.prepared_input is not null and (((t.provider_dispatched or t.state<>''PROCESSING''
         or t.cancelled_at is not null or t.lease_expires_at<=$3) and (%s)) or (%s))',copy_predicate,minimize_predicate);
      for candidate in execute format(
        'select t.account_id,t.conversation_id,t.client_request_id from %s t
         where %s and not private.closure_account_restricted(t.account_id)
          and not exists(select 1 from private.retention_holds h where h.account_id=t.account_id and h.active
            and (h.conversation_id is null or h.conversation_id=t.conversation_id))
         order by (%s) desc nulls last,t.prepared_at,t.turn_id limit 100',input_relation,eligible_predicate,copy_predicate)
         using null::uuid,null::uuid,input_cutoff loop
        -- Preserve the established nonblocking closure -> retention -> row
        -- lock order. Recheck all predicates after acquiring the locks.
        if not pg_try_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id)) then continue;end if;
        if private.closure_account_restricted(candidate.account_id) then continue;end if;
        if not pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||candidate.account_id::text,0)) then continue;end if;
        if exists(select 1 from private.retention_holds h where h.account_id=candidate.account_id and h.active
          and (h.conversation_id is null or h.conversation_id=candidate.conversation_id)) then continue;end if;
        execute format('select t.prepared_input,t.prepared_input_sha256,(%s) as canonical_copy
          from %s t where t.account_id=$1 and t.client_request_id=$2 and %s for update skip locked',
          copy_predicate,input_relation,eligible_predicate)
          into locked_input using candidate.account_id,candidate.client_request_id,input_cutoff;
        if locked_input.prepared_input is null then continue;end if;
        if locked_input.canonical_copy is true then
          execute format('update %s set prepared_input=null,prepared_input_sha256=null
            where account_id=$1 and client_request_id=$2',input_relation)
            using candidate.account_id,candidate.client_request_id;
        else
          -- The original digest remains an audit reference, not a replacement
          -- provider permission. Read/prepare/dispatch still reject this state;
          -- the retained format has no attempt or source context to replay.
          retained_input:=jsonb_build_object('schemaVersion','R06_RETAINED_TEXT_V1',
            'input',jsonb_build_object('userText',locked_input.prepared_input#>>'{input,userText}'),
            'originalInputSha256',locked_input.prepared_input_sha256);
          execute format('update %s set prepared_input=$3,prepared_input_sha256=$4
            where account_id=$1 and client_request_id=$2',input_relation)
            using candidate.account_id,candidate.client_request_id,retained_input,
              encode(extensions.digest(retained_input::text,'sha256'),'hex');
        end if;
      end loop;
    end loop;
  exception when others then
    -- Roll back this bounded phase on error, preserve the original sweep and
    -- expose no user content in its diagnostic.
    v_errors:=v_errors||jsonb_build_array(jsonb_build_object('turns','PREPARED_INPUT','sqlstate',sqlstate));
  end;
  -- A turn whose lease ended ten minutes ago will never be completed by the worker that claimed it.
  -- Expiry is still not proof that the provider did not run, so the request itself is never retried:
  -- it stays failed, and only a NEW request from the person can continue the conversation. What changes
  -- is that it stops blocking that conversation and the account's closure forever.
  -- Bound each existing expiry phase and skip busy command rows. A late worker
  -- holding one expired row must not hold the maintenance transaction behind it.
  begin
    with expired as (
      select c.account_id,c.client_request_id from private.ai_need_turn_commands c
       where c.state='PROCESSING' and c.lease_expires_at<v_cutoff
       order by c.lease_expires_at,c.turn_id limit 100 for update skip locked
    )
    update private.ai_need_turn_commands c set state='FAILED',updated_at=clock_timestamp()
     from expired e where c.account_id=e.account_id and c.client_request_id=e.client_request_id
       and c.state='PROCESSING' and c.lease_expires_at<v_cutoff;
    get diagnostics v_need = row_count;
  exception when others then
    v_errors := v_errors || jsonb_build_array(jsonb_build_object('turns', 'NEED_INTAKE', 'sqlstate', sqlstate));
  end;
  begin
    with expired as (
      select c.turn_id from private.worker_ai_turns c
       where c.state='PROCESSING' and c.lease_expires_at<v_cutoff
       order by c.lease_expires_at,c.turn_id limit 100 for update skip locked
    )
    update private.worker_ai_turns c set state='FAILED'
     from expired e where c.turn_id=e.turn_id and c.state='PROCESSING' and c.lease_expires_at<v_cutoff;
    get diagnostics v_worker = row_count;
  exception when others then
    v_errors := v_errors || jsonb_build_array(jsonb_build_object('turns', 'WORKER_PROFILE', 'sqlstate', sqlstate));
  end;
  begin
    -- CANCELLED is the existing "this send will never publish anything" state the app already explains.
    with expired as (
      select c.id from private.qa_ai_commands c
       where c.state='PROCESSING' and c.lease_expires_at<v_cutoff
         and not private.closure_account_restricted(c.account_id)
       order by c.lease_expires_at,c.id limit 100 for update skip locked
    )
    update private.qa_ai_commands c set state='CANCELLED',updated_at=clock_timestamp()
     from expired e where c.id=e.id and c.state='PROCESSING' and c.lease_expires_at<v_cutoff
       and not private.closure_account_restricted(c.account_id);
    get diagnostics v_qa = row_count;
  exception when others then
    v_errors := v_errors || jsonb_build_array(jsonb_build_object('turns', 'PRESELECTION_QA', 'sqlstate', sqlstate));
  end;
  -- PKG-037: a publication claim cannot complete after its 60-second lease.
  -- End expired attempts without a decision, another paid request or any refund.
  -- Lock only a bounded batch; an in-flight completion wins or is fenced by state.
  begin
    with expired as (
      select c.review_id from private.ai_task_review_commands c
       where c.state = 'EVALUATING'
         and c.lease_expires_at <= least(coalesce(p_at, statement_timestamp()), clock_timestamp())
       order by c.lease_expires_at, c.review_id limit 100 for update skip locked
    )
    update private.ai_task_review_commands c set state = 'EVALUATED',
      evaluation = jsonb_build_object('kind','NOT_READY','needId',c.need_id,
        'needRevision',c.need_revision,'authoritativeDecision',false,'code','EVALUATOR_UNAVAILABLE'),
      evaluation_result_hash = encode(extensions.digest(jsonb_build_object(
        'outcome',null,'rules','[]'::jsonb,'reasons','[]'::jsonb,'provider',null,'model',null,
        'notReady','EVALUATOR_UNAVAILABLE')::text,'sha256'),'hex')
     where c.review_id in (select review_id from expired) and c.state = 'EVALUATING';
    get diagnostics v_review = row_count;
  exception when others then
    v_errors := v_errors || jsonb_build_array(jsonb_build_object('turns','PUBLICATION_REVIEW','sqlstate',sqlstate));
  end;
  return jsonb_build_object('needTurnsFailed', v_need, 'workerTurnsFailed', v_worker,
    'qaCommandsCancelled', v_qa, 'reviewEvaluationsStopped', v_review, 'graceMinutes', 10, 'errors', v_errors);
end
$function$;

CREATE OR REPLACE FUNCTION private.application_calendar_conflict_v1(p_response_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r record; s timestamptz; e timestamptz;
begin
 select a.worker_profile_id,a.status,a.submitted_against_need_revision,v.need_revision,v.proposed_start_at,v.proposed_end_at,
 n.revision,n.status as need_status,n.schedule_kind,n.starts_at,n.ends_at
 into r from public.marketplace_responses a
 join public.needs n on n.id=a.need_id
 join public.marketplace_response_versions v on v.response_id=a.id and v.version=a.current_version
 where a.id=p_response_id;
 if not found or r.status not in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
 or r.need_status not in ('PUBLISHED','SELECTION')
 or r.submitted_against_need_revision is distinct from r.revision or r.need_revision is distinct from r.revision then return false; end if;
 s:=coalesce(r.proposed_start_at,case when r.schedule_kind='FIXED_WINDOW' then r.starts_at end);
 e:=coalesce(r.proposed_end_at,case when r.schedule_kind='FIXED_WINDOW' then r.ends_at end);
 -- Match the selection writer's point probe for legacy start-only tasks; never invent a duration.
 if r.schedule_kind='FIXED_WINDOW' and r.ends_at is null and r.proposed_start_at is null and r.proposed_end_at is null
 and s is not null and isfinite(s) then e:=s+interval '1 microsecond'; end if;
 if (r.proposed_start_at is null)<>(r.proposed_end_at is null)
 or s is null or e is null or not isfinite(s) or not isfinite(e) or s>=e or e<=statement_timestamp() then return false; end if;
 return private.worker_calendar_conflict(r.worker_profile_id,s,e,null);
end;
$function$;

CREATE OR REPLACE FUNCTION private.application_capacity_declare_v1(a uuid, c uuid, declared text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE d private.provider_capacity_declarations_v1; result jsonb;
BEGIN
 IF c IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF declared IS NULL OR declared NOT IN ('PRIVATE','BUSINESS') THEN
   RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_REQUIRED' USING ERRCODE='22023';
 END IF;
 SELECT * INTO d FROM private.provider_capacity_declarations_v1
 WHERE account_id=a AND category_id=c ORDER BY revision DESC LIMIT 1;
 IF d.capacity IS NOT DISTINCT FROM declared AND d.declaration_scope='APPLICATION' THEN
   RETURN jsonb_build_object('capacity',d.capacity,'revision',d.revision,'categoryId',d.category_id);
 END IF;
 WITH ins AS (
   INSERT INTO private.provider_capacity_declarations_v1(account_id,category_id,capacity,revision,previous_revision,client_request_id,declaration_scope)
   VALUES(a,c,declared,(SELECT coalesce(max(revision),0)+1 FROM private.provider_capacity_declarations_v1 WHERE account_id=a),
     coalesce(d.revision,0),gen_random_uuid(),'APPLICATION')
   RETURNING capacity,revision,category_id
 ) SELECT jsonb_build_object('capacity',capacity,'revision',revision,'categoryId',category_id) INTO result FROM ins;
 RETURN result;
END $function$;

CREATE OR REPLACE FUNCTION private.application_execution_scopes_v1(p_need_id uuid, p_worker_account_id uuid, p_match jsonb)
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT CASE WHEN coalesce((p_match->>'responseAllowed')::boolean,false) THEN
   ARRAY(SELECT s.scope FROM unnest(ARRAY['ON_SITE','REMOTE']::text[]) WITH ORDINALITY s(scope,ord)
     WHERE private.taxonomy_need_scope_admitted_v2(p_need_id,s.scope)
     ORDER BY s.ord)
 ELSE ARRAY[]::text[] END;
$function$;

CREATE OR REPLACE FUNCTION private.assert_application_execution_scope_v1(p_need_id uuid, p_worker_account_id uuid, p_mode text, p_mixed boolean, p_scope text, p_match jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF p_mixed IS TRUE OR private.taxonomy_need_mixed_declared_v2(p_need_id) THEN
  IF p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE')
   OR NOT coalesce(p_scope=ANY(private.application_execution_scopes_v1(p_need_id,p_worker_account_id,p_match)),false)
  THEN RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_REQUIRED' USING errcode='22023'; END IF;
 ELSIF p_scope IS NOT NULL AND (p_scope IS DISTINCT FROM (CASE WHEN p_mode='REMOTE' THEN 'REMOTE'
  WHEN p_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
  OR NOT coalesce(p_scope=ANY(private.application_execution_scopes_v1(p_need_id,p_worker_account_id,p_match)),false)) THEN
  -- An explicitly scoped receipt remains bound to the current typed admission,
  -- even when a former mixed task no longer admits its REMOTE alternative.
  RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_INVALID' USING errcode='22023';
 END IF;
END $function$;

CREATE OR REPLACE FUNCTION private.assert_application_price_v5(n public.needs, p_covered_slots integer, p_price_rsd integer)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if p_price_rsd is null or p_price_rsd <= 0 then
    raise exception using errcode='22023', message='INVALID_PRICE';
  end if;

  if n.mode = 'MY_PRICE' then
    if n.requester_price_rsd is null or n.requester_price_rsd <= 0 then
      raise exception using errcode='P0001', message='FIXED_PRICE_NOT_READY';
    end if;

    if n.price_basis is null then
      if p_price_rsd <> n.requester_price_rsd then
        raise exception using errcode='22023', message='FIXED_PRICE_MISMATCH';
      end if;
    elsif n.price_basis = 'PER_PERSON' then
      if p_price_rsd <> n.requester_price_rsd::bigint * p_covered_slots then
        raise exception using
          errcode='22023',
          message='FIXED_PRICE_MISMATCH',
          detail=format('basis=PER_PERSON,perPerson=%s,covered=%s,expected=%s,sent=%s',
                        n.requester_price_rsd, p_covered_slots,
                        n.requester_price_rsd::bigint * p_covered_slots, p_price_rsd);
      end if;
    elsif n.price_basis = 'TOTAL' then
      if p_price_rsd::numeric is distinct from
         round(n.requester_price_rsd::numeric * p_covered_slots / n.required_slots) then
        raise exception using errcode='22023', message='FIXED_PRICE_MISMATCH',
          detail=format('basis=TOTAL,total=%s,required=%s,covered=%s,sent=%s',
            n.requester_price_rsd,n.required_slots,p_covered_slots,p_price_rsd);
      end if;
    elsif n.price_basis = 'HOURLY' then
      -- R07b: an hourly amount is one person's rate for one hour.
      -- Headcount and duration remain independent accepted facts.
      if p_price_rsd <> n.requester_price_rsd then
        raise exception using errcode='22023', message='FIXED_PRICE_MISMATCH';
      end if;
    else
      raise exception using errcode='22023', message='UNKNOWN_PRICE_BASIS';
    end if;
  end if;

end;
$function$;

CREATE OR REPLACE FUNCTION private.assert_task_replacement_source(p_source uuid, p_revision integer, p_fingerprint text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 select * into n from public.needs where id=p_source for update;
 if not found or n.requester_account_id is distinct from auth.uid() then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501';end if;
 perform private.closure_assert_open(auth.uid());
 if exists(select 1 from public.agreements where need_id=n.id)
 or exists(select 1 from public.need_selections where need_id=n.id)
 or exists(select 1 from public.marketplace_responses where need_id=n.id and status='SELECTED')
 then raise exception 'NEED_EDIT_LOCKED_AFTER_FIRST_DOGOVOR' using errcode='P0001';end if;
 if n.status not in ('PUBLISHED','SELECTION') or n.revision is distinct from p_revision
 or private.need_edit_base_marker(n.id) is distinct from p_fingerprint
 then raise exception 'REPLACEMENT_SOURCE_STALE' using errcode='PT409';end if;
end $function$;

CREATE OR REPLACE FUNCTION private.audit_marketplace(p_actor uuid, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer DEFAULT NULL::integer, p_detail jsonb DEFAULT '{}'::jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  insert into private.marketplace_audit_log (
    actor_user_id, event_type, entity_type, entity_id, entity_version, detail
  ) values (
    p_actor, p_event_type, p_entity_type, p_entity_id, p_entity_version,
    coalesce(p_detail, '{}'::jsonb)
  );
$function$;

CREATE OR REPLACE FUNCTION private.auto_grant_exact_location_on_agreement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
begin
  if new.status in ('CONFIRMED', 'AWAITING_REQUESTER') then
    insert into public.access_grants (
      agreement_id,
      channel,
      granted_by_account_id,
      granted_to_account_id,
      status,
      granted_at,
      revoked_at,
      expires_at
    )
    select
      new.id,
      'EXACT_LOCATION',
      new.requester_account_id,
      new.worker_account_id,
      'GRANTED',
      statement_timestamp(),
      null,
      null
    from public.needs n
    join public.need_sensitive ns on ns.need_id = n.id
    where n.id = new.need_id
      and not (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE'))
      and n.execution_location_mode is distinct from 'REMOTE'
      and (ns.exact_address is not null or ns.resolved_location is not null or ns.exact_lat is not null)
    on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id)
    do nothing;
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.auto_grant_exact_location_on_execution_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_need_id uuid;
  v_location jsonb;
begin
  if new.mode = 'REMOTE' or new.state <> 'CONFIRMED' then return new; end if;
  select a.need_id into v_need_id from public.agreements a
   where a.id = new.agreement_id and a.status = 'CONFIRMED';
  if not found then return new; end if;
  v_location := private.need_publication_location_readiness(v_need_id);
  -- A REMOTE task cannot silently become a physical Dogovor with no exact place.
  if v_location->>'mode' = 'REMOTE'
     or (v_location->>'complete')::boolean is distinct from true then
    raise exception 'LOCATION_INCOMPLETE' using errcode = '22023';
  end if;
  insert into public.access_grants (agreement_id, channel, granted_by_account_id, granted_to_account_id,
    status, granted_at, revoked_at, expires_at)
  select a.id, 'EXACT_LOCATION', a.requester_account_id, a.worker_account_id, 'GRANTED', statement_timestamp(), null, null
    from public.agreements a where a.id = new.agreement_id and a.status = 'CONFIRMED'
  on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id) do nothing;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.availability_is_future(kind text, s timestamp with time zone, e timestamp with time zone, at_now timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select coalesce(isfinite(s) and isfinite(e) and s<e and e>at_now
    and (s>at_now or kind in ('TOMORROW_FLEXIBLE','WEEK_FLEXIBLE')),false);
$function$;

CREATE OR REPLACE FUNCTION private.availability_timezone_valid(value text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  -- ZONE-PERF (2026-10-07). The zone catalog pg_timezone_names reads every zone file of the server (1,196 zones, about 52 ms in CI and
  -- 70-110 ms on canonical DEV per call, warm or cold) and this helper runs for every worker x task pair of the matcher, for every
  -- relative deadline and for every availability save. The two names below are the product's own zones and are known to be in the
  -- catalog (the candidate refuses to apply otherwise); they need no scan. Every other value is judged by exactly the expression
  -- used before, so what is accepted and what is refused is unchanged.
  select case
    when value is null or length(value)>100 then false
    when value in ('Europe/Belgrade','UTC') then true
    else (value='UTC' or position('/' in value)>0)
      and value not like 'posix/%' and value not like 'right/%'
      and exists(select 1 from pg_catalog.pg_timezone_names z where z.name=value)
  end;
$function$;

CREATE OR REPLACE FUNCTION private.cancel_replaced_task(p_need_id uuid, p_need_revision integer, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  n public.needs;
  affected_responses integer := 0;
  w record;
begin
  if u is null then raise exception using errcode='42501', message='AUTH_REQUIRED'; end if;

  -- Same lock as selection, dispatch and submission. Whichever transaction owns
  -- this row determines the canonical outcome of a race.
  select * into n from public.needs where id = p_need_id for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;
  if n.requester_account_id <> u then
    raise exception using errcode='42501', message='FORBIDDEN';
  end if;

  if n.status = 'CANCELLED' then
    return jsonb_build_object(
      'needId', n.id,
      'status', n.status,
      'revision', n.revision,
      'affectedResponses', 0,
      'idempotentReplay', true,
      'authoritative', true
    );
  end if;

  if n.revision is distinct from p_need_revision then
    raise exception using errcode='P0001', message='STALE_REVIEW_REQUIRED';
  end if;

  -- Once a seat is selected, cancellation belongs to the Agreement lifecycle.
  -- Historical CANCELLED Agreements do not keep the remaining Need hostage.
  if exists (
       select 1 from public.need_selections s
        where s.need_id = n.id and s.status = 'SELECTED'
     )
     or exists (
       select 1 from public.agreements a
        where a.need_id = n.id
          and a.status in ('CONFIRMED','SUPERSEDED','COMPLETED')
     )
     or exists (
       select 1 from public.marketplace_responses r
        where r.need_id = n.id and r.status = 'SELECTED'
     ) then
    raise exception using errcode='P0001',
      message='NEED_CANCELLATION_REQUIRES_AGREEMENT_FLOW';
  end if;

  if n.status not in ('DRAFT','PUBLISHED','SELECTION') then
    raise exception using errcode='22023', message='NEED_NOT_CANCELLABLE';
  end if;

  -- Stop every pending side effect before emitting the terminal event.
  update public.notification_deliveries d
     set state = 'EXPIRED'
    from public.user_activity_events e
   where d.event_id = e.id
     and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE')
     and (
       (e.entity_type = 'NEED' and e.entity_id = n.id)
       or (e.entity_type = 'RESPONSE' and exists (
         select 1 from public.marketplace_responses r
          where r.id = e.entity_id and r.need_id = n.id
       ))
       or (e.entity_type = 'AGREEMENT' and exists (
         select 1 from public.agreements a
          where a.id = e.entity_id and a.need_id = n.id
       ))
     );

  update public.dispatch_rounds
     set status = 'STOPPED', stop_reason = 'NEED_CANCELLED'
   where need_id = n.id and status in ('PLANNED','SENT');

  update public.opportunity_deliveries
     set status = 'EXPIRED'
   where need_id = n.id and status in ('READY','SEEN');

  delete from private.dispatch_schedule where need_id = n.id;

  update public.access_grants g
     set status = 'REVOKED',
         revoked_at = coalesce(g.revoked_at, statement_timestamp())
   where g.status = 'GRANTED'
     and exists (
       select 1 from public.agreements a
        where a.id = g.agreement_id and a.need_id = n.id
     );

  perform set_config('uskoci.need_lifecycle', 'CANCEL_NEED', true);
  update public.needs
     set status = 'CANCELLED', urgent = false
   where id = n.id;

  -- Versions are never deleted or rewritten. Only the live Response outcome
  -- changes, and each affected worker receives an independently deduped event.
  for w in
    update public.marketplace_responses r
       set status = 'EXPIRED', selected_at = null
     where r.need_id = n.id
       and r.status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE')
     returning r.id, r.worker_account_id, r.current_version
  loop
    affected_responses := affected_responses + 1;
    perform private.emit_event(
      w.worker_account_id,
      'WORKER',
      'NEED_CANCELLED',
      'NEED',
      n.id,
      n.revision,
      'Zadatak je izmenjen',
      'Objavljena je nova verzija zadatka. Prethodna prijava je zatvorena i nije preneta na nove uslove.',
      'need-cancelled:' || n.id::text || ':' || n.revision::text || ':worker:' || w.worker_account_id::text,
      'NORMAL',
      jsonb_build_object(
        'reason', 'REQUESTER_CANCELLED',
        'reasonProvided', char_length(btrim(coalesce(p_reason, ''))) > 0
      ),
      null
    );
  end loop;

  perform private.audit_marketplace(
    u,
    'NEED_CANCELLED',
    'NEED',
    n.id,
    n.revision,
    jsonb_build_object('reason', left(btrim(coalesce(p_reason, '')), 500))
  );

  return jsonb_build_object(
    'needId', n.id,
    'status', 'CANCELLED',
    'revision', n.revision,
    'affectedResponses', affected_responses,
    'idempotentReplay', false,
    'authoritative', true
  );
end;
$function$;

CREATE OR REPLACE PROCEDURE private.capacity4_transaction_probe_v1()
 LANGUAGE plpgsql
AS $procedure$
declare first_transaction bigint;
begin
 if exists(select 1 from private.capacity4_transaction_probe where phase='after')then return;end if;
 first_transaction:=pg_catalog.txid_current();
 insert into private.capacity4_transaction_probe(phase,transaction_id)values('before',first_transaction)
 on conflict(phase)do update set transaction_id=excluded.transaction_id,observed_at=pg_catalog.clock_timestamp();
 commit;
 if pg_catalog.txid_current()=first_transaction then raise exception 'CAPACITY4_PROBE_TRANSACTION_NOT_CHANGED';end if;
 insert into private.capacity4_transaction_probe(phase,transaction_id)values('after',pg_catalog.txid_current());
 commit;
end $procedure$;

CREATE OR REPLACE FUNCTION private.capture_agreement_media_trigger_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;
 perform private.capture_agreement_media_v5(new.agreement_id,new.version,true);return new;end $function$;

CREATE OR REPLACE FUNCTION private.capture_agreement_media_v5(aid uuid, ver integer, strict_capture boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.agreements;n public.needs;s public.need_selections;previous private.agreement_media_snapshots_v5;
 paths jsonb;assets jsonb:='[]';resolution jsonb;resolved boolean:=true;doc jsonb;
begin
 if exists(select 1 from private.agreement_media_snapshots_v5 where agreement_id=aid and agreement_version=ver) then return;end if;
 select * into a from public.agreements where id=aid;
 select * into n from public.needs where id=a.need_id;
 select * into s from public.need_selections where id=a.selection_id;
 if a.id is null or n.id is null or s.need_id is distinct from n.id or not exists(select 1 from public.agreement_versions where agreement_id=aid and version=ver)
 then raise exception 'MEDIA_EVIDENCE_CONTEXT_INVALID' using errcode='55000';end if;
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.requester_account_id));
 if ver>1 then
  select * into previous from private.agreement_media_snapshots_v5 where agreement_id=aid and agreement_version<ver order by agreement_version desc limit 1;
  resolved:=previous.agreement_id is not null and previous.state='RESOLVED';assets:=coalesce(previous.assets,'[]');
 else
  if n.revision=s.need_revision then paths:=to_jsonb(n.public_photo_paths);
  else
   select previous_material_snapshot->'publicPhotoPaths' into paths from private.need_revision_events where need_id=n.id and from_revision=s.need_revision;
   if paths is null then select new_material_snapshot->'publicPhotoPaths' into paths from private.need_revision_events where need_id=n.id and to_revision=s.need_revision;end if;
  end if;
  resolution:=private.resolve_media_snapshot_v5(a.requester_account_id,paths);resolved:=(resolution->>'resolved')::boolean;assets:=resolution->'assets';
 end if;
 if strict_capture and not resolved then raise exception 'MEDIA_EVIDENCE_SOURCE_NOT_READY' using errcode='55000';end if;
 doc:=jsonb_build_object('agreementId',aid,'version',ver,'needId',n.id,'needRevision',s.need_revision,'state',case when resolved then 'RESOLVED' else 'UNRESOLVED' end,'assets',assets);
 insert into private.agreement_media_snapshots_v5(agreement_id,agreement_version,account_id,need_id,need_revision,state,assets,content_sha256)
 values(aid,ver,a.requester_account_id,n.id,s.need_revision,doc->>'state',assets,encode(extensions.digest(convert_to(doc::text,'UTF8'),'sha256'),'hex'));
 insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version)
 select (x->>'assetId')::uuid,a.requester_account_id,'AGREEMENT_VERSION',aid,ver from jsonb_array_elements(assets) x on conflict do nothing;
end $function$;

CREATE OR REPLACE FUNCTION private.capture_case_media_trigger_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_table_name='safety_reports' then perform private.capture_case_media_v5('SAFETY_REPORT',new.id,1,new.agreement_id,new.need_id,null);
 elsif tg_table_name='agreement_execution' then
  if new.problem_opened_at is not null and (tg_op='INSERT' or old.problem_opened_at is null) then perform private.capture_case_media_v5('AGREEMENT_PROBLEM',new.agreement_id,new.agreement_version,new.agreement_id,null,null);end if;
 elsif tg_table_name='retention_holds' then
  if new.active then perform private.capture_case_media_v5('RETENTION_HOLD',new.id,new.revision,null,null,new.account_id,new.conversation_id);end if;
 end if;return new;
end $function$;

CREATE OR REPLACE FUNCTION private.capture_case_media_v5(kind text, sid uuid, ver bigint, aid uuid, nid uuid, owner_id uuid, conversation uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare own uuid;n public.needs;
begin
 if kind='RETENTION_HOLD' then
  select h.account_id into own from private.retention_holds h where h.id=sid and h.account_id=owner_id and h.revision=ver and h.active and h.conversation_id is not distinct from conversation;
 elsif kind='SAFETY_REPORT' then
  if not exists(select 1 from private.safety_reports r where r.id=sid and r.agreement_id is not distinct from aid and r.need_id is not distinct from nid) then raise exception 'MEDIA_EVIDENCE_CONTEXT_INVALID';end if;
  if aid is not null then select a.requester_account_id,a.need_id into own,nid from public.agreements a where a.id=aid;
  elsif nid is not null then select requester_account_id into own from public.needs where id=nid;end if;
 elsif kind='AGREEMENT_PROBLEM' then
  select a.requester_account_id,a.need_id into own,nid from public.agreements a join public.agreement_execution e on e.agreement_id=a.id
  where a.id=aid and sid=aid and e.agreement_version=ver and e.problem_opened_at is not null;
 else raise exception 'MEDIA_EVIDENCE_CONTEXT_INVALID';end if;
 if own is null then return;end if;
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(own));
 if kind='RETENTION_HOLD' then
  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version)
  select m.id,own,kind,sid,ver from private.owned_media_assets m where m.account_id=own and (conversation is null or m.conversation_id=conversation) on conflict do nothing;
 elsif aid is not null then
  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version)
  select distinct r.asset_id,own,kind,sid,ver from private.media_evidence_refs_v5 r where r.account_id=own and r.source_kind='AGREEMENT_VERSION' and r.source_id=aid on conflict do nothing;
 else
  select * into n from public.needs where id=nid;
  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version)
  select m.id,own,kind,sid,ver from private.owned_media_assets m where m.account_id=own and m.scope='TASK' and m.storage_path=any(n.public_photo_paths) on conflict do nothing;
 end if;
end $function$;

CREATE OR REPLACE FUNCTION private.capture_media_active_hold_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 perform pg_advisory_xact_lock(private.media_evidence_key_v5(new.account_id));
 insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version)
 select new.id,new.account_id,'RETENTION_HOLD',h.id,h.revision from private.retention_holds h where h.account_id=new.account_id and h.active and (h.conversation_id is null or h.conversation_id=new.conversation_id) on conflict do nothing;
 return new;
end $function$;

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

CREATE OR REPLACE FUNCTION private.check_need_resolved_location_binding()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare nid uuid; n public.needs; s public.need_sensitive; geo jsonb; point jsonb; anchor jsonb;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if tg_table_name='needs' then nid:=new.id; else nid:=new.need_id; end if;
  select * into n from public.needs where id=nid;
  if not found then return null; end if;
  select * into s from public.need_sensitive where need_id=nid;
  if not found or s.resolved_location is null then return null; end if;
  select public_topology into geo from public.need_geography where need_id=nid;
  if private.resolved_location_record_valid(s.resolved_location,n.task_country_code,geo,s.exact_address,n.requester_account_id) is distinct from true then
    raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  select p into point from jsonb_array_elements(s.resolved_location#>'{value,points}') p where p->>'slot'='start';
  if s.exact_lat is distinct from (point->>'latitudeE6')::numeric/1000000 or s.exact_lng is distinct from (point->>'longitudeE6')::numeric/1000000 then
    raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  select p into anchor from jsonb_array_elements(s.resolved_location#>'{value,points}') p
    where p->>'slot'=case when geo->>'mode'='AREA_BASED' and geo ? 'serviceArea' then 'serviceArea' else 'start' end;
  -- GEO-200M: public point on the 0.002-degree grid; points materialized before 2026-11-21 keep the coarser 0.01-degree point.
  if not ((n.approximate_lat is not distinct from round(round((anchor->>'latitudeE6')::numeric/2000)/500,3)
      and n.approximate_lng is not distinct from round(round((anchor->>'longitudeE6')::numeric/2000)/500,3))
    or (n.approximate_lat is not distinct from round((anchor->>'latitudeE6')::numeric/1000000,2)
      and n.approximate_lng is not distinct from round((anchor->>'longitudeE6')::numeric/1000000,2))) then
    raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  return null;
end;
$function$;

CREATE OR REPLACE FUNCTION private.claim_retention_job(p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;candidate record;c public.ai_conversations;v jsonb;j private.retention_jobs;now_at timestamptz;due timestamptz;token uuid;
 scan private.retention_scan_cursors;scope uuid:=coalesce(p_account_id,'00000000-0000-0000-0000-000000000000'::uuid);
begin
 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 b:=private.retention_execution_binding();if b is null then return jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');end if;
 if not coalesce(private.retention_ai_source_ready(),false) then return jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');end if;
 if p_account_id is not null then
  if not pg_try_advisory_xact_lock_shared(private.closure_account_key(p_account_id)) then return jsonb_build_object('kind','NONE');end if;
  if private.closure_account_restricted(p_account_id) then return jsonb_build_object('kind','NONE');end if;
 end if;
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:retention-scan:'||scope::text,0)) then return jsonb_build_object('kind','NONE');end if;
 insert into private.retention_scan_cursors(scope_id) values(scope) on conflict do nothing;
 select * into scan from private.retention_scan_cursors where scope_id=scope for update;
 now_at:=clock_timestamp();
 if scan.abandoned_at is not null and not exists(select 1 from public.ai_conversations c0 where c0.status='ABANDONED' and c0.retention_unbound_origin
  and not private.closure_account_restricted(c0.account_id) and c0.retention_abandoned_at is not null and (p_account_id is null or c0.account_id=p_account_id)
  and (c0.retention_abandoned_at,c0.id)>(scan.abandoned_at,scan.conversation_id)
  and c0.retention_abandoned_at<=now_at-make_interval(secs=>(b->>'retentionSeconds')::integer)) then
  scan.abandoned_at:=null;scan.conversation_id:=null;
 end if;
 for candidate in select c0.id,c0.account_id,c0.retention_abandoned_at from public.ai_conversations c0 where c0.status='ABANDONED' and c0.retention_unbound_origin and c0.retention_abandoned_at is not null
 and not private.closure_account_restricted(c0.account_id) and (p_account_id is null or c0.account_id=p_account_id) and c0.retention_abandoned_at<=now_at-make_interval(secs=>(b->>'retentionSeconds')::integer)
 and (scan.abandoned_at is null or (c0.retention_abandoned_at,c0.id)>(scan.abandoned_at,scan.conversation_id))
 order by c0.retention_abandoned_at,c0.id limit 100 loop
   -- Closure always precedes retention and parent locks. Busy/restricted accounts
   -- are skipped; no new CLAIMED row can deadlock its closure guard.
   if not pg_try_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id)) then continue;end if;
   if private.closure_account_restricted(candidate.account_id) then continue;end if;
   update private.retention_scan_cursors set abandoned_at=candidate.retention_abandoned_at,conversation_id=candidate.id where scope_id=scope;
   if not pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||candidate.account_id::text,0)) then continue;end if;
   select * into c from public.ai_conversations where id=candidate.id for update skip locked;if not found then continue;end if;
   now_at:=clock_timestamp();v:=private.retention_ai_candidate(c.id);if v is null then continue;end if;
   due:=(v->>'abandonedAt')::timestamptz+make_interval(secs=>(b->>'retentionSeconds')::integer);if due>now_at then continue;end if;
   if exists(select 1 from private.retention_holds where account_id=c.account_id and active and (conversation_id is null or conversation_id=c.id)) then continue;end if;
   select * into j from private.retention_jobs where conversation_id=c.id for update;
   if found and (j.status='SUCCEEDED' or j.attempt_number>=5 or (j.status='CLAIMED' and j.lease_until>now_at) or j.next_attempt_at>now_at) then continue;end if;
   token:=gen_random_uuid();
   insert into private.retention_jobs(account_id,conversation_id,status,attempt_id,attempt_number,lease_until,policy_id,policy_sha256,source_sha256,due_at)
   values(c.account_id,c.id,'CLAIMED',token,1,now_at+interval '120 seconds',(b->>'policyId')::uuid,b->>'sha256',v->>'sha256',due)
   on conflict(conversation_id) do update set status='CLAIMED',attempt_id=excluded.attempt_id,attempt_number=retention_jobs.attempt_number+1,
    lease_until=excluded.lease_until,policy_id=excluded.policy_id,policy_sha256=excluded.policy_sha256,source_sha256=excluded.source_sha256,due_at=excluded.due_at,
    next_attempt_at=null,last_code=null,result=null,updated_at=now_at returning * into j;
   perform private.audit_marketplace(null,'RETENTION_JOB_CLAIMED','SYSTEM',j.id,null,jsonb_build_object('attempt',j.attempt_number,'policyId',j.policy_id,'dataset',j.dataset));
   return jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,'dataset',j.dataset,'policyVersion',b->>'policyVersion');
 end loop;
 return jsonb_build_object('kind','NONE');
end $function$;

CREATE OR REPLACE FUNCTION private.classification_conversation_revision_v1(cid uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select case c.purpose
  when 'PROFILE' then (select s.revision::bigint from private.worker_ai_sessions s
    where s.conversation_id=c.id and s.account_id=c.account_id)
  when 'NEED_INTAKE' then (select coalesce(max(m.sequence_no),0)::bigint from public.ai_messages m
    where m.conversation_id=c.id and m.account_id=c.account_id)
  else null end
 from public.ai_conversations c
 where c.id=cid and c.status='OPEN' and c.purpose in('PROFILE','NEED_INTAKE');
$function$;

CREATE OR REPLACE FUNCTION private.classification_hint_owner_open_v1(cid uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE a uuid;
BEGIN
 SELECT account_id INTO a FROM public.ai_conversations WHERE id=cid;
 IF a IS NULL THEN RETURN false;END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(a));
 RETURN NOT private.closure_account_restricted(a) AND EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=cid AND account_id=a AND status='OPEN');
END;
$function$;

CREATE OR REPLACE FUNCTION private.closure_account_key(a uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$ select hashtextextended('uskoci:account-closure:'||a::text,10121); $function$;

CREATE OR REPLACE FUNCTION private.closure_account_restricted(a uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select exists(select 1 from private.account_closure_requests r where r.account_id=a
 and r.state in('READY','EXECUTING','FAILED','CLOSED')); $function$;

CREATE OR REPLACE FUNCTION private.closure_action_document_v5(a private.closure_actions_v5, e private.closure_executions_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',a.account_id,'requestId',e.request_id,'generation',a.generation,'actionId',a.id,'attemptId',a.attempt_id,'kind',a.kind,'state',a.state,'bucket',a.bucket,'objectPath',a.object_path,'policySha256',e.policy_sha256);
$function$;

CREATE OR REPLACE FUNCTION private.closure_assert_current_v5(e private.closure_executions_v5)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;
begin
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then perform private.closure_erasure_assert_current_v5(e);return;end if;
 if e.account_id is null or e.state<>'EXECUTING' then raise exception 'CLOSURE_GENERATION_STALE' using errcode='PT409';end if;
 perform 1 from private.retention_policy_sets where retired_at is null for share;
 perform 1 from private.retention_policy_rules order by id for share;
 perform 1 from private.legal_document_versions where is_active order by id for share;
 b:=private.closure_binding_v5();if b is null or b->>'sha256' is distinct from e.policy_sha256 then raise exception 'CLOSURE_POLICY_CHANGED' using errcode='55000';end if;
 if cardinality(private.closure_blockers_v5(e.account_id))>0 then raise exception 'CLOSURE_BLOCKED' using errcode='55000';end if;
 if exists(select 1 from jsonb_array_elements(e.binding#>'{execution,datasets}') d where e.requested_at+make_interval(secs=>(d->>'retentionSeconds')::integer)<=clock_timestamp()) then raise exception 'CLOSURE_RETAINED_RULE_DUE' using errcode='55000';end if;
end $function$;

CREATE OR REPLACE FUNCTION private.closure_assert_open(a uuid, b uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid;
begin
 if a is null then raise exception 'CLOSURE_CONTEXT_INVALID' using errcode='42501'; end if;
 for u in select distinct x from unnest(array[a,b]) x where x is not null order by x loop
  perform pg_advisory_xact_lock_shared(private.closure_account_key(u));
  if private.closure_account_restricted(u) then raise exception 'ACCOUNT_CLOSING' using errcode='42501'; end if;
 end loop;
end;
$function$;

CREATE OR REPLACE FUNCTION private.closure_auth_dispatched_v5(a uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
 where e.account_id=a and ac.account_id=a and ac.kind='AUTH_IDENTITY_ERASE' and ac.state in('DISPATCHED','VERIFIED'))
 or exists(select 1 from private.account_closure_requests where account_id=a and state='CLOSED');
$function$;

CREATE OR REPLACE FUNCTION private.closure_binding_v5()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p private.retention_policy_sets;m jsonb;d jsonb;rules jsonb;privacy private.legal_document_versions;terms private.legal_document_versions; classes text[];seen text[]:='{}';binding jsonb;
begin
 select * into p from private.retention_policy_sets where retired_at is null and effective_at<=statement_timestamp();
 if not found or p.account_closure_execution is null then return null;end if;m:=p.account_closure_execution;
 if m-ARRAY['schemaVersion','adapterVersion','sourceSha256','privacyDocumentId','privacyContentSha256','authAction','mediaAction','datasets','contentSha256']<>'{}'
 or not(m?&ARRAY['schemaVersion','adapterVersion','sourceSha256','privacyDocumentId','privacyContentSha256','authAction','mediaAction','datasets','contentSha256'])
 or m->'schemaVersion' is distinct from '1'::jsonb or m->>'adapterVersion' is distinct from 'V5_RETAINED_SUBJECT_CLOSURE_V1'
 or m->>'authAction' is distinct from 'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED' or m->>'mediaAction' is distinct from 'DELETE_OWNED_OBJECTS'
 or m->>'sourceSha256' is distinct from (select sha256 from private.closure_source_v5 where singleton)
 or m->>'sourceSha256' is distinct from private.closure_source_digest_v5()
 or jsonb_typeof(m->'datasets') is distinct from 'array'
 or coalesce(m->>'privacyDocumentId','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 or coalesce(m->>'privacyContentSha256','')!~'^[a-f0-9]{64}$'
 or m->>'contentSha256' is distinct from encode(extensions.digest(convert_to((m-'contentSha256')::text,'UTF8'),'sha256'),'hex') then return null;end if;
 select array_agg(code order by code) into classes from private.retention_data_classes where active and required;
 if classes is distinct from (select array_agg(data_class order by data_class) from private.closure_dataset_catalog_v5) then return null;end if;
 if exists(select 1 from private.closure_dataset_catalog_v5 c,unnest(c.relations) r where to_regclass(r) is null) then return null;end if;
 for d in select value from jsonb_array_elements(m->'datasets') loop
  if jsonb_typeof(d) is distinct from 'object' or d-ARRAY['dataClass','action','retentionSeconds','trigger','ruleSha256']<>'{}'
  or not(d?&ARRAY['dataClass','action','retentionSeconds','trigger','ruleSha256']) or not(coalesce(d->>'dataClass','')=any(classes))
  or (d->>'dataClass')=any(seen) or d->>'action' is distinct from 'RETAIN_RESTRICTED' or d->>'trigger' is distinct from 'CLOSURE_REQUESTED'
  or jsonb_typeof(d->'retentionSeconds') is distinct from 'number' or coalesce(d->>'retentionSeconds','')!~'^[1-9][0-9]{0,9}$'
  then return null;end if;
  if (d->>'retentionSeconds')::numeric>2147483647 then return null;end if;
  if d->>'ruleSha256' is distinct from (select encode(extensions.digest(convert_to(to_jsonb(r)::text,'UTF8'),'sha256'),'hex') from private.retention_policy_rules r where policy_id=p.id and data_class=d->>'dataClass') then return null;end if;
  seen:=array_append(seen,d->>'dataClass');
 end loop;
 if cardinality(seen)<>cardinality(classes) then return null;end if;
 select * into privacy from private.legal_document_versions where id=(m->>'privacyDocumentId')::uuid and document_kind='PRIVACY' and is_active
 and published_at<=statement_timestamp() and effective_at<=statement_timestamp() and content_sha256=m->>'privacyContentSha256';
 if not found then return null;end if;
 select * into terms from private.legal_document_versions where document_kind='TERMS' and is_active and published_at<=statement_timestamp() and effective_at<=statement_timestamp();
 if not found then return null;end if;
 select jsonb_agg(to_jsonb(r) order by data_class) into rules from private.retention_policy_rules r where policy_id=p.id;
 binding:=jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'counselReference',p.counsel_reference,'execution',m,'rules',rules,
 'privacy',jsonb_build_object('id',privacy.id,'sha256',privacy.content_sha256),'terms',jsonb_build_object('id',terms.id,'sha256',terms.content_sha256));
 return binding||jsonb_build_object('sha256',encode(extensions.digest(convert_to(binding::text,'UTF8'),'sha256'),'hex'));
end $function$;

CREATE OR REPLACE FUNCTION private.closure_blockers_v5(a uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare codes text[]:='{}';
begin
 if exists(select 1 from private.retention_holds where account_id=a and active) then codes:=array_append(codes,'RETENTION_HOLD');end if;
 if exists(select 1 from public.agreements where (requester_account_id=a or worker_account_id=a) and status not in('COMPLETED','CANCELLED')) then codes:=array_append(codes,'ACTIVE_AGREEMENT');end if;
 if exists(select 1 from public.needs where requester_account_id=a and status in('PUBLISHED','SELECTION','ACTIVE')) then codes:=array_append(codes,'OPEN_TASK');end if;
 if exists(select 1 from public.marketplace_responses where worker_account_id=a and status in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')) then codes:=array_append(codes,'ACTIVE_APPLICATION');end if;
 if exists(select 1 from private.ai_need_turn_commands where account_id=a and state='PROCESSING')
 or exists(select 1 from private.worker_ai_turns where account_id=a and state='PROCESSING')
 or exists(select 1 from private.ai_task_review_pre_evaluations where account_id=a and state='EVALUATING' and lease_expires_at>statement_timestamp())
 or exists(select 1 from private.qa_ai_commands where account_id=a and state='PROCESSING')
 or exists(select 1 from private.retention_jobs where account_id=a and status='CLAIMED')
 or exists(select 1 from public.data_export_requests where account_id=a and status='PROCESSING') then codes:=array_append(codes,'PENDING_WORKFLOW');end if;
 if exists(select 1 from private.owned_media_assets where account_id=a and dispatch_state='DISPATCHING')
 -- WI-12 / F-329: an unverified export artifact is settled once its producer lease is over, no cleanup is in flight and
 -- cleanup confirmed the object deleted. Before, such an artifact blocked closure forever. A late upload of that exact path
 -- still lands in data-export-artifacts under the owner prefix and is removed by the closure storage inventory.
 or exists(select 1 from private.data_export_artifacts where account_id=a and verified_at is null
  and not (deleted_at is not null and cleanup_deleted is true and cleanup_lease_until is null and lease_until<=statement_timestamp()))
  then codes:=array_append(codes,'STORAGE_PRODUCER_UNSETTLED');end if;
 -- A foreign bucket or a legacy object without an authoritative owner-prefix
 -- cannot become an arbitrary service-role deletion target.
 if exists(select 1 from storage.objects where (owner_id=a::text or split_part(name,'/',1)=a::text)
 and (bucket_id not in('profile-media','data-export-artifacts','agreement-voice') or split_part(name,'/',1)<>a::text or name~'(^|/)[.][.](/|$)' or strpos(name,chr(92))>0)) then codes:=array_append(codes,'STORAGE_INVENTORY_UNSUPPORTED');end if;
 if private.media_owner_protected_v5(a) then codes:=array_append(codes,'MEDIA_EVIDENCE_POLICY_NOT_READY');end if;
 if exists(select 1 from private.support_cases_v5 where account_id=a) then codes:=array_append(codes,'SUPPORT_RETENTION_POLICY_NOT_READY');end if;
 if exists(select 1 from private.agreement_photo_uploads_v5 where account_id=a and dispatch_state='DISPATCHING')
 or exists(select 1 from private.agreement_voice_uploads_v1 where account_id=a and dispatch_state='DISPATCHING') then codes:=array_append(codes,'MEDIA_UPLOAD_PENDING');end if;
 return codes;
end $function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_agreement_protected_v5(g uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select exists(select 1 from public.agreement_execution where agreement_id=g and problem_opened_at is not null)
 or exists(select 1 from private.safety_reports where agreement_id=g)
 or exists(select 1 from private.support_cases_v5 where context->>'kind'='AGREEMENT' and context->>'id'=g::text)
 or exists(select 1 from private.support_evidence_v5 where source_kind='AGREEMENT' and source_id=g);
$function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_assert_current_v5(e private.closure_executions_v5)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;begin
 if e.account_id is null or e.state<>'EXECUTING' or e.binding->>'adapterVersion' is distinct from 'OWNER_AF_D22_EVENT_ERASURE_V1' then raise exception 'CLOSURE_GENERATION_STALE' using errcode='PT409';end if;
 b:=private.closure_erasure_binding_v5();
 if b is null or b->>'sha256' is distinct from e.policy_sha256 or b is distinct from e.binding then raise exception 'CLOSURE_POLICY_CHANGED' using errcode='55000';end if;
 if cardinality(private.closure_erasure_hard_blockers_v5(e.account_id))>0 then raise exception 'CLOSURE_BLOCKED' using errcode='55000';end if;
end $function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_binding_v5()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s text;b jsonb;begin
 select sha256 into s from private.closure_erasure_source_v5 where singleton;
 if s is null or s is distinct from private.closure_source_digest_v5() or private.retention_ai_source_ready() is distinct from true then return null;end if;
 b:=jsonb_build_object('adapterVersion','OWNER_AF_D22_EVENT_ERASURE_V1','provenance','OWNER_AF_D22','trigger','CLOSURE_REQUESTED',
  'sourceSha256',s,'authAction','AUTH_IDENTITY_ERASED_SUBJECT_RETAINED','mediaAction','DELETE_UNPROTECTED_OWNED_OBJECTS',
  'relationalAction','ERASE_ORDINARY_PERSONAL_CONTENT','exceptionAction','SCOPED_REVIEW_REQUIRED','legalPolicyAttested',false);
 return b||jsonb_build_object('sha256',encode(extensions.digest(convert_to(b::text,'UTF8'),'sha256'),'hex'));
end $function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_exceptions_v5(a uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare reasons text[]:='{}';
begin
 if exists(select 1 from private.support_cases_v5 where account_id=a)
 or exists(select 1 from private.support_events_v5 where actor_account_id=a and body is not null)
 or exists(select 1 from private.support_decisions_v5 where operator_account_id=a)
 or exists(with refs as (
  select context->>'kind' kind,(context->>'id')::uuid id from private.support_cases_v5 where context?'id'
  union all select source_kind,source_id from private.support_evidence_v5)
  select 1 from refs r where
   (r.kind='TASK' and exists(select 1 from public.needs where id=r.id and requester_account_id=a))
   or(r.kind='AGREEMENT_MESSAGE' and exists(select 1 from public.agreement_messages where id=r.id and sender_account_id=a))
   or(r.kind='GROUP_MESSAGE' and exists(select 1 from private.group_messages_v5 where id=r.id and sender_account_id=a))
   or(r.kind='TASK_REVIEW' and exists(select 1 from private.ai_task_reviews where id=r.id and account_id=a)))
 or exists(select 1 from private.retention_holds where account_id=a and active and conversation_id is not null)
 or exists(select 1 from private.safety_reports where reporter_account_id=a or target_account_id=a)
 or exists(select 1 from public.agreements g where a in(g.requester_account_id,g.worker_account_id)
  and private.closure_erasure_agreement_protected_v5(g.id))
 then reasons:=array_append(reasons,'SCOPED_EVIDENCE_REVIEW_REQUIRED');end if;
 if private.media_owner_protected_v5(a) then reasons:=array_append(reasons,'MEDIA_EVIDENCE_REVIEW_REQUIRED');end if;
 if exists(select 1 from private.closure_scope_sources_v5 ss where account_id=a and scope_author is null and
  (case when source_kind='VERSION' then (select v.terms->>'scope_note' from public.agreement_versions v where v.agreement_id=ss.agreement_id and v.version::text=ss.source_id)
   else (select p.proposed_terms->>'scope_note' from public.agreement_change_proposals p where p.id::text=ss.source_id) end) is distinct from '') then reasons:=array_append(reasons,'HISTORY_ATTRIBUTION_REVIEW_REQUIRED');end if;
 if exists(select 1 from private.qa_ai_commands own join private.qa_ai_commands peer
  on (peer.policy_decision_id=own.policy_decision_id or peer.materiality_decision_id=own.materiality_decision_id)
  where (own.account_id=a or own.need_id in(select id from public.needs where requester_account_id=a)) and peer.account_id<>a
  and not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
   where e.account_id=peer.account_id and ac.kind='RELATIONAL_REDACT' and ac.state='VERIFIED')) then reasons:=array_append(reasons,'SHARED_DECISION_REVIEW_REQUIRED');end if;
 return reasons;
end $function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_hard_blockers_v5(a uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select coalesce(array_agg(c order by ord),'{}') from unnest(private.closure_blockers_v5(a)) with ordinality x(c,ord)
 where c not in('MEDIA_EVIDENCE_POLICY_NOT_READY','SUPPORT_RETENTION_POLICY_NOT_READY')
 and (c<>'RETENTION_HOLD' or exists(select 1 from private.retention_holds where account_id=a and active and conversation_id is null));
$function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_lock_v5(a uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if a is null then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 -- Support acquires this global private-test barrier before any involved owner,
 -- quota, source row or media lock. Never invert operator and closure locks.
 perform pg_advisory_xact_lock(private.support_operator_key_v5());
 perform pg_advisory_xact_lock(private.closure_account_key(a));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||a::text,0));
end $function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_media_protected_v5(a uuid, p text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select exists(select 1 from private.retention_holds h where account_id=a and active and (conversation_id is null or exists(
  select 1 from private.owned_media_assets m where m.account_id=a and m.storage_path=p and m.conversation_id=h.conversation_id)))
 or exists(select 1 from private.media_evidence_gaps_v5 where account_id=a)
 or exists(select 1 from private.agreement_media_snapshots_v5 where account_id=a and state='UNRESOLVED')
 or exists(select 1 from private.media_evidence_refs_v5 r where r.account_id=a and r.asset_id in(
  select id from private.owned_media_assets where account_id=a and storage_path=p
  union all select id from private.agreement_photo_uploads_v5 where account_id=a and storage_path=p));
$function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[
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
 or p.oid in(select to_regprocedure(x) from unnest(ARRAY['private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','public.rpc_taxonomy_approve_admission(uuid,text,text)','private.data_export_policy_binding()','private.closure_redaction_scope_v5(text)','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_reconcile_pending_reviews_v1(integer)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','private.closure_redaction_relations_v5()','private.taxonomy_pending_saved_event_v1()','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','public.rpc_taxonomy_bind_ready_reviews_service(integer)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','public.rpc_taxonomy_commit_admission_service(uuid)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)']::text[]) x)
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

CREATE OR REPLACE FUNCTION private.closure_erasure_progress_v5(e private.closure_executions_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',e.account_id,'requestId',e.request_id,'generation',e.generation,'state',e.state,'policySha256',e.policy_sha256,
 'adapterVersion','OWNER_AF_D22_EVENT_ERASURE_V1','ordinaryContentErased',exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='RELATIONAL_REDACT' and state='VERIFIED'),
 'completedSteps',(select count(*) from private.closure_redaction_steps_v5 where generation=e.generation and state='VERIFIED'),
 'totalSteps',cardinality(private.closure_redaction_relations_v5()),'exceptions',to_jsonb(private.closure_erasure_exceptions_v5(e.account_id)),'authoritative',true);
$function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_refresh_steps_v5(e private.closure_executions_v5)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.closure_redaction_steps_v5;remaining boolean;begin
 -- A peer may finish erasing a shared decision, or an explicitly scoped hold
 -- may be resolved separately. Recheck compiled predicates before the Auth
 -- boundary; a previously deferred row never becomes silently "already done".
 for s in select * from private.closure_redaction_steps_v5 where generation=e.generation and state='VERIFIED' order by ordinal loop
  execute format('select exists(select 1 from %s t where (%s) and private.closure_redaction_patch_v5($2,to_jsonb(t),$1,$3) is not null)',s.relation_name::regclass,private.closure_redaction_scope_v5(s.relation_name)) into remaining using e.account_id,s.relation_name,e.generation;
  if remaining then
   update private.closure_redaction_steps_v5 set state='PENDING',verified_at=null where action_id=s.action_id and ordinal=s.ordinal;
   update private.closure_actions_v5 set state='DISPATCHED',verified_at=null,evidence=null where id=s.action_id and state='VERIFIED';
  end if;
 end loop;
end $function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_scope_author_v5(g uuid, v integer)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare cur public.agreement_versions;prior public.agreement_versions;owner_id uuid;seen integer:=0;begin
 -- An unchanged merged scope_note inherits its field author. A price-only
 -- proposal does not transfer authorship of the other participant's scope.
 loop
  select ss.scope_author into owner_id from private.closure_scope_sources_v5 ss join private.closure_executions_v5 ce on ce.generation=ss.generation
   where ss.agreement_id=g and ss.source_kind='VERSION' and ss.source_id=v::text and ss.scope_author is not null order by ce.requested_at,ss.generation limit 1;
  if found then return owner_id;end if;
  select * into cur from public.agreement_versions where agreement_id=g and version=v;
  if not found or jsonb_typeof(cur.terms->'scope_note') is distinct from 'string' then return null;end if;
  if cur.terms->>'scope_note'='' then return null;end if;
  if v=1 then select worker_account_id into owner_id from public.agreements where id=g;return owner_id;end if;
  if cur.supersedes_version is null or cur.supersedes_version>=v then return null;end if;
  select * into prior from public.agreement_versions where agreement_id=g and version=cur.supersedes_version;
  if not found then return null;end if;
  if cur.terms->'scope_note' is distinct from prior.terms->'scope_note' then
   select case when count(*)=1 then (array_agg(p.proposed_by_account_id))[1] else null end into owner_id
   from public.agreement_change_proposals p where p.agreement_id=g and p.base_version=cur.supersedes_version and p.content_hash=cur.content_hash and p.status='ACCEPTED';
   return owner_id;
  end if;
  v:=cur.supersedes_version;seen:=seen+1;if seen>10000 then return null;end if;
 end loop;
end $function$;

CREATE OR REPLACE FUNCTION private.closure_event_restricted(e public.user_activity_events)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare peer uuid; a public.agreements;
begin
 perform pg_advisory_xact_lock_shared(private.closure_account_key(e.recipient_user_id));
 if private.closure_account_restricted(e.recipient_user_id) then return true; end if;
 if e.event_type in('AGREEMENT_CANCELLED','NEED_CANCELLED','EXECUTION_STATE_CHANGED','COMPLETION_REQUIRED','RECOVERY_OPENED') then return false; end if;
 if e.entity_type='AGREEMENT' then
  select * into a from public.agreements where id=e.entity_id;
  peer:=case when e.recipient_user_id=a.requester_account_id then a.worker_account_id when e.recipient_user_id=a.worker_account_id then a.requester_account_id end;
 elsif e.entity_type='RESPONSE' then
  select case when e.recipient_user_id=r.worker_account_id then n.requester_account_id when e.recipient_user_id=n.requester_account_id then r.worker_account_id end into peer
  from public.marketplace_responses r join public.needs n on n.id=r.need_id where r.id=e.entity_id;
 elsif e.entity_type='NEED' then select requester_account_id into peer from public.needs where id=e.entity_id;
 elsif e.entity_type='CLARIFICATION' then
  select case when e.recipient_user_id=n.requester_account_id then q.asker_account_id else n.requester_account_id end into peer
  from private.preselection_qa_questions q join public.needs n on n.id=q.need_id where q.id=e.entity_id;
 end if;
 if peer is null then return false; end if;
 perform pg_advisory_xact_lock_shared(private.closure_account_key(peer));
 return private.closure_account_restricted(peer);
end;
$function$;

CREATE OR REPLACE FUNCTION private.closure_guard_delivery()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e public.user_activity_events;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 select * into e from public.user_activity_events where id=new.event_id;
 if found and private.closure_event_restricted(e) then new.state:='SUPPRESSED';new.suppression_reason:='ACCOUNT_CLOSING';end if;
 return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.closure_guard_owned_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r jsonb; prior jsonb; a uuid; b uuid;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 r:=case when tg_op='DELETE' then to_jsonb(old) else to_jsonb(new) end;
 prior:=case when tg_op='INSERT' then '{}'::jsonb else to_jsonb(old) end;
 if tg_table_name='needs' and tg_op='UPDATE' and (r->>'status') is distinct from (prior->>'status') and (r->>'status') in('CANCELLED','COMPLETED','EXPIRED','ARCHIVED') then return new; end if;
 if tg_table_name='marketplace_responses' and tg_op='UPDATE' and (r->>'status') is distinct from (prior->>'status') and (r->>'status') in('WITHDRAWN','EXPIRED','NOT_SELECTED','STALE') then return new; end if;
 if tg_table_name='agreements' and tg_op='UPDATE' and (r->>'status') is distinct from (prior->>'status') and (r->>'status') in('CANCELLED','COMPLETED') then return new; end if;
 if tg_table_name='agreement_versions' and tg_op='UPDATE' and (r->>'status')='CANCELLED' then return new; end if;
 if tg_table_name='agreement_change_proposals' and tg_op='UPDATE' and (r->>'status') not in('PENDING','ACCEPTED') then return new; end if;
 if tg_table_name='access_grants' and tg_op='UPDATE' and (r->>'status')='REVOKED' then return new; end if;
 if tg_table_name='notification_push_devices' and tg_op='UPDATE' and (r->>'active')::boolean is false
  and (r->>'user_id')=(prior->>'user_id') and (r->>'expo_push_token')=(prior->>'expo_push_token') and (r->>'platform')=(prior->>'platform') then return new; end if;
 if tg_table_name='ai_need_turn_commands' and tg_op='UPDATE' and (prior->>'state')='PROCESSING' and (r->>'state') in('SUCCEEDED','FAILED') then return new; end if;
 -- Export remains a separate request/read/cancel capability; only a new
 -- processing claim is fenced. Existing attempts can settle without new work.
 if tg_table_name='data_export_requests' and (r->>'status')<>'PROCESSING' then
  if tg_op='DELETE' then return old; end if; return new;
 end if;
 if tg_table_name='retention_jobs' and (r->>'status')<>'CLAIMED' then return new; end if;
 if tg_argv[0]='ACCOUNT' then a:=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='PROFILE' then select account_id into a from public.app_profiles where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='NEED' then select requester_account_id into a from public.needs where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='CONVERSATION' then select account_id into a from public.ai_conversations where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='PAIR' then a:=(r->>tg_argv[1])::uuid;b:=(r->>tg_argv[2])::uuid;
 elsif tg_argv[0]='AGREEMENT' then select requester_account_id,worker_account_id into a,b from public.agreements where id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='RESPONSE' then select n.requester_account_id,m.worker_account_id into a,b from public.marketplace_responses m join public.needs n on n.id=m.need_id where m.id=(r->>tg_argv[1])::uuid;
 elsif tg_argv[0]='APPLICATION' then select requester_account_id into a from public.needs where id=(r->>'need_id')::uuid;b:=(r->>'worker_account_id')::uuid;
 else raise exception 'CLOSURE_CONTEXT_INVALID' using errcode='42501'; end if;
 perform private.closure_assert_open(a,b);
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_allowed_v5(rel oid, op text, before_row jsonb, after_row jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.closure_redaction_certificate_v5;keys text[];
begin
 if auth.role() is distinct from 'service_role' or rel is null or op is null or op not in('UPDATE','DELETE') or before_row is null then return false;end if;
 select * into c from private.closure_redaction_certificate_v5 where backend_pid=pg_backend_pid() and transaction_id=txid_current();
 if not found or c.relation_oid<>rel or c.operation<>op
 or c.old_sha256 is distinct from encode(extensions.digest(convert_to(before_row::text,'UTF8'),'sha256'),'hex')
 or not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 a on a.generation=e.generation and a.account_id=e.account_id
  where e.account_id=c.account_id and e.generation=c.generation and e.state='EXECUTING'
   and e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1'
   and a.id=c.action_id and a.kind='RELATIONAL_REDACT' and a.state='DISPATCHED') then return false;end if;
 if op='DELETE' then return after_row is null and c.patch='{}'::jsonb;end if;
 select coalesce(array_agg(k),'{}') into keys from jsonb_object_keys(c.patch) k;
 -- This one generated column is derived from the two erased coordinates. Its
 -- BEFORE value is not materialized yet; executor verifies final NULL afterward.
 if rel='public.needs'::regclass and c.patch@>'{"approximate_lat":null,"approximate_lng":null}'::jsonb then keys:=keys||array['approx_geog'];end if;
 return after_row is not null and after_row@>c.patch
  and (after_row-keys-array['updated_at']) is not distinct from (before_row-keys-array['updated_at']);
end $function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_patch_v5(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p jsonb:='{}';k text;h text;ag public.agreements;terms jsonb;
begin
 if r is null or t is null or a is null or g is null or not(r=any(private.closure_redaction_relations_v5()))
 then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 if r=ANY(ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_pending_reviews_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_patch_v1(r,t,a,g);end if;
 if r='private.geo_privacy_20261121_preimage' then
  if not exists(select 1 from public.needs n where n.id=(t->>'need_id')::uuid and n.requester_account_id=a) then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or exists(select 1 from public.ai_conversations c where c.id=h.conversation_id and c.account_id=a and c.bound_need_id=(t->>'need_id')::uuid))) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.retention_scan_cursors' then
  if t->>'scope_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  if t->>'scope_id'='00000000-0000-0000-0000-000000000000' and exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a) then
   return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('abandoned_at',null,'conversation_id',null));end if;
  return null;
 end if;
 if r='private.ai_task_review_pre_evaluations' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null;end if;
  if exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=v.conversation_id) where v.id=(t->>'review_id')::uuid and v.account_id=a) then return null;end if;
  if t->>'state'='EVALUATING' and (t->>'lease_expires_at')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.response_decline_commands' then
  if t->>'requester_account_id' IS DISTINCT FROM a::text then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.classification_turn_hints' then
  if not exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a)
   or exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.provider_capacity_declarations_v1' then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and h.conversation_id is null) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.agreement_personal_periods' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null; end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.agreement_invalidations_v1' then
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
 h:=encode(extensions.digest(convert_to('AF-D22:ERASED:'||r||':'||coalesce(t->>'id',t->>'client_request_id',t->>'conversation_id',t->>'review_id',t->>'account_id','subject'),'UTF8'),'sha256'),'hex');
 -- Support command receipts are metadata only. A related scoped case keeps its
 -- exact recovery/hash contract until that exception is resolved; no narrative
 -- is copied into the redaction ledger. Cancelled opaque tombstones stay usable.
 if r in('private.support_commands_v5','private.support_grant_commands_v5') then return null;end if;
 if r in('public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.worker_ai_sessions','private.ai_task_reviews','private.worker_ai_reviews','private.need_draft_save_commands')
 and exists(select 1 from private.retention_holds where account_id=a and active and conversation_id=
  case when r='public.ai_conversations' then (t->>'id')::uuid else (t->>'conversation_id')::uuid end) then return null;end if;
 if r='private.ai_task_review_commands' and exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='private.worker_ai_saves' and exists(select 1 from private.worker_ai_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='public.ai_structured_facts' then
  if t->'superseded_by'<>'null'::jsonb then return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('superseded_by',null));end if;
  if exists(select 1 from public.ai_structured_facts where superseded_by=(t->>'id')::uuid) then return null;end if;
 end if;
 if r in('public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'public.need_sensitive','public.need_geography','public.need_requirement_details',
  'private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries',
  'public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries',
  'private.dispatch_schedule','public.access_grants','public.profile_availability_rules','public.profile_availability_windows',
  'public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization',
  'private.support_read_markers_v5','private.group_message_visibility_v5','private.agreement_review_comments_v1') then
  if r='private.data_export_artifacts' and exists(select 1 from storage.objects where bucket_id='data-export-artifacts' and name=t->>'object_path')
  then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.agreement_voice_uploads_v1' then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from storage.objects where bucket_id='agreement-voice' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.owned_media_assets','private.agreement_photo_uploads_v5') then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
  if exists(select 1 from storage.objects where bucket_id='profile-media' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.app_accounts' then p:=jsonb_build_object('email','','phone','','full_name','','city','');
 elsif r='public.app_profiles' then p:=jsonb_build_object('display_name','','city','','headline','','bio','','avatar_path',null,
  'portfolio','[]'::jsonb,'skills','[]'::jsonb,'tools','[]'::jsonb,'licenses','[]'::jsonb,'vehicles','[]'::jsonb,'exclusions','[]'::jsonb,
  'years_experience',0,'radius_km',1,'available_now',false,'available_now_expires_at',null,'team_capacity',1,
  'minimum_fee_rsd',0,'rating_requester',null,'rating_worker',null,'operating_country_code',null,'profile_status','CLOSED',
  'worker_dispatch_eligible_since',null,'worker_dispatch_clock_source',null);
 elsif r='public.needs' then p:=jsonb_build_object('title','Obrisan zadatak','description','Sadržaj uklonjen pri zatvaranju naloga.','category','OBRISANO',
  'approximate_city','','approximate_area','','approximate_lat',null,'approximate_lng',null,
  'starts_at',null,'ends_at',null,'required_skills','[]'::jsonb,'required_tools','[]'::jsonb,'required_vehicles','[]'::jsonb,'required_licenses','[]'::jsonb,
  'public_photo_paths','[]'::jsonb,'requester_price_rsd',null,'urgent',false,
  'urgent_activated_at',null,'urgent_expires_at',null,'urgent_policy_version',null,'remaining_search_close_reason',null);
 elsif r in('private.ai_task_reviews','private.worker_ai_reviews') then p:=jsonb_build_object('envelope',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'),'provider_capacity_draft','[]'::jsonb);
 elsif r='private.ai_task_review_commands' then
  foreach k in array array['evaluation_binding','evaluation','published'] loop
   if t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 elsif r='private.need_revision_events' then p:=jsonb_build_object('previous_material_snapshot',jsonb_build_object('erasedBy','AF-D22'),'new_material_snapshot',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='public.data_export_requests' then p:=jsonb_build_object('active_export_attempt_id',null,
  'export_revoked_at',coalesce(nullif(t->'export_revoked_at','null'::jsonb),to_jsonb((select requested_at from private.closure_executions_v5 where generation=g and account_id=a))));
 elsif r='private.need_publication_decisions' then p:=jsonb_build_object('public_geography_snapshot',jsonb_build_object('erasedBy','AF-D22'),'public_media_refs','[]'::jsonb,'reviewer_provenance','{}'::jsonb,'service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.preselection_qa_questions' then p:=jsonb_build_object('question_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r='private.preselection_qa_answer_versions' then p:=jsonb_build_object('answer_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r in('private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions') then
  if exists(select 1 from private.qa_ai_commands q where q.account_id<>a and
   (case when r='private.preselection_qa_policy_decisions' then q.policy_decision_id else q.materiality_decision_id end)=(t->>'id')::uuid
   and not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
    where e.account_id=q.account_id and ac.kind='RELATIONAL_REDACT' and ac.state='VERIFIED')) then return null;end if;
  p:=jsonb_build_object('service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.response_application_snapshots' then
  p:=jsonb_build_object('worker_skills','[]'::jsonb,'worker_tools','[]'::jsonb,'worker_licenses','[]'::jsonb,'worker_vehicles','[]'::jsonb);
  if not exists(select 1 from public.agreements x where x.selected_response_id=(t->>'response_id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then
    p:=p||jsonb_build_object('provider_capacity',null,'provider_capacity_revision',null,'provider_capacity_category_id',null);
  end if;
 elsif r in('public.marketplace_responses','public.marketplace_response_versions') then
  if exists(select 1 from public.agreements x where x.selected_response_id=coalesce(t->>'response_id',t->>'id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then return null;end if;
  p:=jsonb_build_object('scope_note','');if t?'bounded_message' then p:=p||jsonb_build_object('bounded_message','');end if;
 elsif r='public.agreement_messages' then
  -- A selected Support copy survives in its immutable scoped snapshot. The
  -- original ordinary chat row does not need the same plaintext forever.
  p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','photo_asset_ids','[]'::jsonb,'voice_asset_id',null);
 elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r in('public.agreement_versions','public.agreement_change_proposals') then
  if private.closure_erasure_agreement_protected_v5((t->>'agreement_id')::uuid) then return null;end if;
  k:=case when r='public.agreement_versions' then 'terms' else 'proposed_terms' end;
  if exists(select 1 from private.closure_scope_sources_v5 where account_id=a and generation=g and agreement_id=(t->>'agreement_id')::uuid
   and source_kind=case when r='public.agreement_versions' then 'VERSION' else 'PROPOSAL' end
   and source_id=case when r='public.agreement_versions' then t->>'version' else t->>'id' end and scope_author=a) then
   terms:=(t->k)||jsonb_build_object('scope_note','');p:=jsonb_build_object(k,terms);
  end if;
  if r='public.agreement_change_proposals' and t->>'proposed_by_account_id'=a::text then p:=p||jsonb_build_object('reason','Sadržaj uklonjen pri zatvaranju naloga.');end if;
  if p='{}'::jsonb then return null;end if;
 elsif r='public.agreement_execution' then
  -- The source problem itself is an unresolved evidence exception.
  if t->'problem_opened_at'<>'null'::jsonb then return null;end if;
  p:=jsonb_build_object('problem_narrative',null);
 elsif r='private.agreement_location_points' then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 elsif r='public.user_activity_events' then
  if t->>'recipient_user_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  p:=jsonb_build_object('payload',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.marketplace_audit_log' then p:=jsonb_build_object('detail',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.retention_holds' then
  if t->'active'='true'::jsonb then return null;end if;
  p:=jsonb_build_object('hold_key','AF-D22:'||(t->>'id'));
 elsif r='private.ai_test_accounts_v5' then
  if t->'retired_at'='null'::jsonb then p:=jsonb_build_object('retired_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 elsif r='private.support_operator_grants_v5' then
  if t->'active'='true'::jsonb then p:=jsonb_build_object('active',false,'revision',(t->>'revision')::integer+1,'updated_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 end if;
 -- Content-derived request hashes are no longer original-content proofs after
 -- erasure. Policy/document/source-program digests and charged units are kept.
 foreach k in array array['request_hash','input_hash','input_sha256','text_sha256','semantic_hash','content_fingerprint',
  'question_fingerprint','answer_fingerprint','context_hash','body_hash','body_sha256','completion_hash','source_hash','base_hash',
  'canonical_fingerprint','private_materiality_marker','content_hash','evaluation_result_hash','need_edit_base_fingerprint'] loop
  if t?k and jsonb_typeof(t->k)='string' then p:=p||jsonb_build_object(k,h);end if;
 end loop;
 -- These JSON command results are private source copies, not immutable legal
 -- terms. Keep identity/state columns for anti-replay, never old narrative JSON.
 if r in('private.requester_identity_commands','private.worker_ai_saves','private.need_draft_save_commands',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.qa_ai_commands',
  'private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands',
  'private.account_block_commands','private.retention_jobs','private.support_commands_v5','private.support_grant_commands_v5') then
  foreach k in array array['receipt','result'] loop
   if t?k and t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 end if;
 if r in('private.ai_need_turn_commands','private.worker_ai_turns') and t?'prepared_input' then
  p:=p||jsonb_build_object('prepared_input',null,'prepared_input_sha256',null);
 end if;
 -- An operator's note about a person is not audit metadata the subject must live with. The
 -- lineage class, its revision and its timestamps stay; the free text becomes a fixed code.
 if r in('private.account_lineage_v5','private.account_lineage_events_v5') then
  p:=p||jsonb_build_object('reason','CLOSURE_ERASED_OPERATOR_NOTE','source_ref','CLOSURE_ERASED_SOURCE_REF');
 end if;
 if r='public.needs' then p:=p||jsonb_build_object('category_id',null);end if;
 if p='{}'::jsonb or t@>p then return null;end if;
 return jsonb_build_object('operation','UPDATE','patch',p);
end $function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_relations_v5()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ SELECT ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_pending_reviews_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1','private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews','private.worker_ai_sessions','public.ai_action_proposals','public.ai_structured_facts','public.ai_messages','private.geo_privacy_20261121_preimage','private.retention_scan_cursors','private.classification_turn_hints','private.ai_task_review_pre_evaluations','private.response_decline_commands','private.ai_need_turn_commands','private.worker_ai_turns','public.ai_conversations','private.need_draft_save_commands','private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands','private.qa_ai_commands','private.need_publication_decisions','private.need_revision_events','private.preselection_qa_answer_versions','private.preselection_qa_questions','private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions','private.response_application_snapshots','public.marketplace_response_versions','public.marketplace_responses','public.agreement_invalidations_v1','public.agreement_messages','private.group_messages_v5','public.agreement_versions','public.agreement_change_proposals','public.agreement_execution','private.agreement_location_points','private.agreement_location_commands','public.need_sensitive','public.need_geography','public.need_requirement_details','public.needs','public.data_export_requests','private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries','public.user_activity_events','public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries','private.dispatch_schedule','public.dispatch_rounds','public.access_grants','public.profile_availability_rules','public.profile_availability_windows','public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization','private.support_read_markers_v5','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.account_block_commands','private.marketplace_audit_log','private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5','private.account_lineage_events_v5','private.account_lineage_v5','private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','public.app_profiles','public.app_accounts','private.agreement_review_comments_v1','private.agreement_personal_periods','private.provider_capacity_declarations_v1']::text[]; $function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_scope_v5(r text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if r=ANY(ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_pending_reviews_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_scope_v1(r);end if;
 if not(r=any(private.closure_redaction_relations_v5())) then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 return case
 when r='public.agreement_invalidations_v1' then
  't.agreement_id in(select id from public.agreements where requester_account_id=$1 or worker_account_id=$1)'
 when r='private.geo_privacy_20261121_preimage' then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.retention_scan_cursors' then '(t.scope_id=$1 or (t.scope_id=''00000000-0000-0000-0000-000000000000''::uuid and t.conversation_id in(select id from public.ai_conversations where account_id=$1)))'
 when r='private.ai_task_review_pre_evaluations' then 't.account_id=$1'
 when r='private.response_decline_commands' then 't.requester_account_id=$1'
 when r='private.classification_turn_hints' then 't.conversation_id in(select id from public.ai_conversations where account_id=$1)'
 when r='private.provider_capacity_declarations_v1' then 't.account_id=$1'
 when r='private.agreement_personal_periods' then 't.account_id=$1'
 when r='public.app_accounts' then 't.id=$1'
 when r in('public.app_profiles','public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews',
  'private.worker_ai_sessions','private.ai_need_turn_commands','private.worker_ai_turns','private.need_draft_save_commands','private.qa_ai_commands',
  'private.data_export_artifacts','public.data_export_requests','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1',
  'private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5',
  'private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','private.support_read_markers_v5','private.account_lineage_v5','private.account_lineage_events_v5') then 't.account_id=$1'
 when r='private.agreement_review_comments_v1' then 't.author_account_id=$1' when r in('private.need_edit_commands','private.need_publish_commands','private.remaining_search_close_commands') then 't.requester_account_id=$1'
 when r in('private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands',
  'public.marketplace_responses','public.worker_match_preferences','private.worker_calendar_events','public.opportunity_deliveries') then 't.worker_account_id=$1'
 when r in('public.profile_availability_rules','public.profile_availability_windows') then 't.profile_id in(select id from public.app_profiles where account_id=$1)'
 when r='private.worker_calendar_serialization' then 't.worker_profile_id in(select id from public.app_profiles where account_id=$1)'
 when r in('public.need_sensitive','public.need_geography','public.need_requirement_details','private.need_revision_events','private.need_publication_decisions',
  'private.dispatch_schedule','public.dispatch_rounds') then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='public.needs' then 't.requester_account_id=$1'
 when r in('private.response_application_snapshots','public.marketplace_response_versions') then 't.response_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 when r='private.preselection_qa_questions' then 't.asker_account_id=$1'
 when r='private.preselection_qa_answer_versions' then 't.answered_by_account_id=$1'
 when r='private.preselection_qa_policy_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select policy_decision_id from private.qa_ai_commands where account_id=$1))'
 when r='private.preselection_qa_materiality_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select materiality_decision_id from private.qa_ai_commands where account_id=$1))'
 when r in('private.preselection_qa_commands','private.account_block_commands','private.agreement_location_commands','private.agreement_location_points') then 't.actor_account_id=$1'
 when r in('public.agreement_messages','private.group_messages_v5') then 't.sender_account_id=$1'
 when r='public.agreement_change_proposals' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_versions' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_execution' then 't.problem_opened_by=$1'
 when r='public.access_grants' then '$1 in(t.granted_by_account_id,t.granted_to_account_id)'
 when r in('public.notification_preferences','public.notification_push_devices') then 't.user_id=$1'
 when r='public.notification_push_attempts' then 't.delivery_id in(select id from public.notification_deliveries where recipient_user_id=$1) or t.device_id in(select id from public.notification_push_devices where user_id=$1)'
 when r='public.notification_deliveries' then 't.recipient_user_id=$1'
 when r='public.user_activity_events' then 't.recipient_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.marketplace_audit_log' then 't.actor_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1) or t.entity_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 else null end;
end $function$;

CREATE OR REPLACE FUNCTION private.closure_schema_digest_v5_139()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(coalesce(jsonb_agg(jsonb_build_object('table',c.oid::regclass::text,
 'columns',(select jsonb_agg(jsonb_build_array(a.attname,format_type(a.atttypid,a.atttypmod),a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid=c.oid and a.attnum>0 and not a.attisdropped),
 'constraints',(select jsonb_agg(pg_get_constraintdef(x.oid) order by x.conname) from pg_constraint x where x.conrelid=c.oid),
 'triggers',(select jsonb_agg(jsonb_build_array(t.tgname,pg_get_triggerdef(t.oid),md5(p.prosrc)) order by t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid where t.tgrelid=c.oid and not t.tgisinternal)) order by c.oid::regclass::text),'[]')::text,'UTF8'),'sha256'),'hex')
 from pg_class c join pg_namespace n on n.oid=c.relnamespace where (n.nspname in('public','private') or c.oid='storage.objects'::regclass) and c.relkind in('r','p');
$function$;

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
 'private.agreement_invalidation_cleanup_v1()','private.agreement_invalidation_surface_v1()','private.agreement_voice_key_v1(uuid)','private.agreement_voice_context_v1(uuid,uuid,integer,boolean)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_message_guard_v1()','private.agreement_voice_link_guard_v1()','private.agreement_voice_asset_guard_v1()','private.agreement_voice_storage_guard_v1()','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)','public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)','private.agreement_voice_surface_v1()','private.ai_location_context_valid(jsonb)','private.ai_location_request_hash(uuid,text,jsonb)','private.ai_location_review_matches(uuid,jsonb)','private.ai_location_turn_document(uuid,uuid,uuid)','private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)','public.rpc_ai_read_need_location_turn_v1(uuid,uuid)','public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)','public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)','private.ai_need_turn_status(uuid,uuid,uuid)','public.rpc_claim_push_transport(text)','public.rpc_begin_push_send(uuid,uuid)','public.rpc_complete_push_transport(uuid,uuid,text,text)','private.push_session_valid(uuid,uuid)','private.push_suppression(public.notification_deliveries)','private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)','public.rpc_claim_push_single_target(uuid)','public.rpc_claim_push_single_target_receipt(uuid)','private.revoke_push_single_target_v1(uuid)','private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','public.rpc_taxonomy_approve_admission(uuid,text,text)','private.data_export_policy_binding()','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_reconcile_pending_reviews_v1(integer)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','private.taxonomy_pending_saved_event_v1()','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)','public.rpc_taxonomy_bind_ready_reviews_service(integer)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','public.rpc_taxonomy_commit_admission_service(uuid)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)']) signature
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=147
$function$;

CREATE OR REPLACE FUNCTION private.closure_support_source_fence_v5(a uuid, k text, i uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare own uuid;peer uuid;n public.needs;m public.agreement_messages;gm private.group_messages_v5;g public.agreements;begin
 perform pg_advisory_xact_lock(private.support_operator_key_v5());
 -- Authenticate visibility before resolving another owner's barrier. The
 -- original reference routine repeats its visibility/revision checks afterward.
 if k='TASK' then
  select * into n from public.needs where id=i;
  if not found or not(n.requester_account_id=a or n.status in('PUBLISHED','SELECTION') or rls_private.need_participant_can_read(n.id)) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  own:=n.requester_account_id;
 elsif k='AGREEMENT' then
  select * into g from public.agreements where id=i;
  if not found or a not in(g.requester_account_id,g.worker_account_id) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  own:=g.requester_account_id;peer:=g.worker_account_id;
 elsif k='AGREEMENT_MESSAGE' then
  select * into m from public.agreement_messages where id=i;select * into g from public.agreements where id=m.agreement_id;
  if g.id is null or a not in(g.requester_account_id,g.worker_account_id) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;own:=m.sender_account_id;
 elsif k='GROUP_MESSAGE' then
  select * into gm from private.group_messages_v5 where id=i;
  if not found or not exists(select 1 from private.group_message_visibility_v5 where message_id=i and account_id=a)
  or not exists(select 1 from private.group_conversations_v5 gr where gr.id=gm.group_id and private.group_member_v5(gr,a)) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;own:=gm.sender_account_id;
 elsif k='TASK_REVIEW' then
  if not exists(select 1 from private.ai_task_reviews where id=i and account_id=a) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;own:=a;
 elsif k<>'SAFETY_REPORT' then raise exception 'SUPPORT_REFERENCE_INVALID' using errcode='22023';end if;
 -- A source already closing cannot be copied anew. Existing stored snapshots,
 -- their owned reads and freeform rights submissions do not call this fence.
 if own is not null then perform private.closure_assert_open(own,peer);end if;
end $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_export_catalog_v1()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_agg(jsonb_build_object('key',x->>'key','fields',x->'fields','dataClass',x->>'dataClass',
 'ownershipFilter',private.closure_taxonomy_scope_v1(x->>'relation')) ORDER BY x->>'key')
 FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x;
$function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_export_rows_v1(a uuid)
 RETURNS TABLE(key text, value jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;r record;
BEGIN
 IF a IS NULL THEN RAISE EXCEPTION 'F01_EXPORT_OWNER_REQUIRED';END IF;
 FOR c IN SELECT x FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x LOOP
  FOR r IN EXECUTE format('select to_jsonb(t) value from %s t where (%s)',(c->>'relation')::regclass,private.closure_taxonomy_scope_v1(c->>'relation')) USING a LOOP
   key:=c->>'key';value:=private.closure_taxonomy_project_v1(c->>'relation',r.value,a);RETURN NEXT;
  END LOOP;
 END LOOP;
END $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_held_v1(r text, t jsonb, a uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE cid uuid;rid uuid;
BEGIN
 IF r='private.work_taxonomy_gemini_turn_hints_v1' THEN cid:=(t->>'conversation_id')::uuid;
 ELSIF t?'source_review_id' THEN
  rid:=(t->>'source_review_id')::uuid;
  SELECT conversation_id INTO cid FROM (
   SELECT conversation_id FROM private.worker_ai_reviews WHERE id=rid AND account_id=a
   UNION SELECT conversation_id FROM private.ai_task_reviews WHERE id=rid AND account_id=a) s;
 ELSIF r IN('private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots') THEN
  RETURN EXISTS(SELECT 1 FROM private.work_taxonomy_need_bindings_v1 b
   JOIN private.ai_task_reviews v ON v.id=b.source_review_id AND v.account_id=a
   JOIN private.retention_holds h ON h.account_id=a AND h.conversation_id=v.conversation_id AND h.active
   WHERE b.owner_account_id=a AND b.need_id=(t->>'need_id')::uuid AND b.need_revision=(t->>'need_revision')::integer);
 ELSIF r IN('private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices') THEN
  RETURN EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
   JOIN private.worker_ai_reviews v ON v.id=m.source_review_id AND v.account_id=a
   JOIN private.retention_holds h ON h.account_id=a AND h.conversation_id=v.conversation_id AND h.active
   WHERE m.worker_account_id=a AND (r='private.worker_execution_mode_choices' OR m.category_id=(t->>'category_id')::uuid));
 END IF;
 RETURN cid IS NOT NULL AND EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.account_id=a AND h.active AND h.conversation_id=cid);
END $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_inventory_v1()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ SELECT '[{"relation": "private.work_taxonomy_review_outbox_v1", "dataClass": "COMMAND_LEDGERS", "key": "taxonomyQueue", "ownerColumn": "owner_account_id", "fields": ["id", "request_key", "source_review_id", "purpose", "plans", "state", "binding_state", "error_code", "binding_error_code", "result", "binding_result", "created_at", "updated_at"], "mode": "ACCOUNT"}, {"relation": "private.work_taxonomy_pending_reviews_v1", "dataClass": "COMMAND_LEDGERS", "key": "taxonomyPendingReviews", "ownerColumn": "owner_account_id", "fields": ["id", "request_key", "source_review_id", "purpose", "classification_state", "resolution_state", "saved_at", "created_at"], "mode": "ACCOUNT"}, {"relation": "private.work_taxonomy_gemini_turn_hints_v1", "dataClass": "AI_VOLATILE", "key": "taxonomyTurnProposals", "ownerColumn": "account_id", "fields": ["id", "purpose", "conversation_id", "client_request_id", "turn_id", "proposals", "catalog_version", "catalog_resolution", "created_at"], "mode": "ACCOUNT"}, {"relation": "private.work_taxonomy_admissions_v1", "dataClass": "COMMAND_LEDGERS", "key": "taxonomyAdmissions", "ownerColumn": "owner_account_id", "fields": ["id", "request_key", "purpose", "source_review_id", "plan", "status", "result", "approved_at", "committed_at", "created_at"], "mode": "ACCOUNT"}, {"relation": "private.work_taxonomy_review_batches_v1", "dataClass": "COMMAND_LEDGERS", "key": "taxonomyReviewedBatches", "ownerColumn": "owner_account_id", "fields": ["id", "request_key", "purpose", "source_review_id", "plans", "catalog_version", "result", "committed_at"], "mode": "ACCOUNT"}, {"relation": "private.work_taxonomy_related_acceptances", "dataClass": "PROFILE_DATA", "key": "taxonomyRelatedConsent", "ownerColumn": "worker_account_id", "fields": ["source_category_id", "target_category_id", "explicitly_confirmed_at", "relationship_version"], "mode": "ACCOUNT"}, {"relation": "private.taxonomy_confirmed_worker_modes_v1", "dataClass": "PROFILE_DATA", "key": "taxonomyServiceModes", "ownerColumn": "worker_account_id", "fields": ["category_id", "execution_scope", "source_review_id", "source_request_key", "confirmed_at", "active", "handoff"], "mode": "ACCOUNT"}, {"relation": "private.work_taxonomy_worker_capabilities", "dataClass": "PROFILE_DATA", "key": "taxonomyCapabilities", "ownerColumn": "worker_account_id", "fields": ["category_id", "confirmed_at", "allow_related_offers", "excluded", "origin", "updated_at"], "mode": "ACCOUNT"}, {"relation": "private.worker_execution_mode_choices", "dataClass": "PROFILE_DATA", "key": "workerModeConsent", "ownerColumn": "worker_account_id", "fields": ["worker_profile_id", "modes", "consent_source", "confirmed_at", "updated_at"], "mode": "ACCOUNT"}, {"relation": "private.work_taxonomy_need_skills", "dataClass": "NEED_PUBLIC", "key": "taxonomyTaskSkills", "ownerColumn": "need_id", "fields": ["need_id", "need_revision", "category_id"], "mode": "NEED"}, {"relation": "private.work_taxonomy_need_snapshots", "dataClass": "NEED_PUBLIC", "key": "taxonomyTaskSnapshots", "ownerColumn": "need_id", "fields": ["need_id", "need_revision", "category_id", "catalog_version", "reviewed_by_requester", "source", "classification_state", "original_category", "created_at"], "mode": "NEED"}, {"relation": "private.work_taxonomy_need_bindings_v1", "dataClass": "COMMAND_LEDGERS", "key": "taxonomyTaskBindings", "ownerColumn": "owner_account_id", "fields": ["request_key", "source_review_id", "need_id", "need_revision", "category_id", "catalog_version", "result", "bound_at"], "mode": "ACCOUNT"}, {"relation": "private.work_taxonomy_worker_bindings_v1", "dataClass": "COMMAND_LEDGERS", "key": "taxonomyWorkerBindings", "ownerColumn": "owner_account_id", "fields": ["request_key", "source_review_id", "profile_id", "catalog_version", "result", "bound_at"], "mode": "ACCOUNT"}]'::jsonb; $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_owner_immutable_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 -- The existing owner guard checks the resulting owner. A second narrow guard
 -- prevents moving a historical copy away from its original closing account.
 IF (to_jsonb(OLD)->TG_ARGV[0]) IS DISTINCT FROM (to_jsonb(NEW)->TG_ARGV[0])
 THEN RAISE EXCEPTION 'F01_OWNER_IMMUTABLE';END IF;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_patch_v1(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE p jsonb;h text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x WHERE x->>'relation'=r)
 OR t IS NULL OR a IS NULL OR g IS NULL THEN RAISE EXCEPTION 'F01_PATCH_CONTEXT_INVALID';END IF;
 IF private.closure_taxonomy_held_v1(r,t,a) THEN RETURN NULL;END IF;
 h:=encode(extensions.digest(convert_to('AF-D22:F01:'||r||':'||coalesce(t->>'id',t->>'request_key',a::text),'UTF8'),'sha256'),'hex');
 IF r='private.work_taxonomy_review_outbox_v1' THEN
  -- A retained replay tombstone has no plans, result copy, or usable lease.
  p:=jsonb_build_object('plans','[]'::jsonb,'state','REVIEW_REQUIRED','binding_state','REVIEW_REQUIRED',
   'lease_token',null,'lease_until',null,'error_code','CLOSURE_ERASED','binding_error_code','CLOSURE_ERASED',
   'result',jsonb_build_object('erasedBy','AF-D22'),'binding_result',jsonb_build_object('erasedBy','AF-D22'));
 ELSIF r='private.work_taxonomy_review_batches_v1' THEN
  p:=jsonb_build_object('plans','[]'::jsonb,'review_digest',h,'plans_digest',h,'result',jsonb_build_object('erasedBy','AF-D22'));
 ELSIF r='private.work_taxonomy_admissions_v1' THEN
  p:=jsonb_build_object('plan','{}'::jsonb,'source_review_digest',h,'plan_digest',h);
  IF t->'result'<>'null'::jsonb THEN p:=p||jsonb_build_object('result',jsonb_build_object('erasedBy','AF-D22'));END IF;
 ELSIF r='private.work_taxonomy_pending_reviews_v1' THEN
  p:=jsonb_build_object('resolution_state','SUPERSEDED','classification_state','REVIEW_REQUIRED');
 ELSE RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 END IF;
 IF t@>p THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('operation','UPDATE','patch',p);
END $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_profile_erasing_v1(a uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT auth.role()='service_role' AND EXISTS(
 SELECT 1 FROM private.closure_redaction_certificate_v5 c
 JOIN private.closure_executions_v5 e ON e.account_id=c.account_id AND e.generation=c.generation
 JOIN private.closure_actions_v5 ac ON ac.id=c.action_id AND ac.generation=e.generation
 WHERE c.backend_pid=pg_backend_pid() AND c.transaction_id=txid_current() AND c.account_id=a
 AND c.relation_oid='public.app_profiles'::regclass AND c.operation='UPDATE'
 AND c.patch@>'{"skills":[]}'::jsonb AND e.state='EXECUTING'
 AND ac.kind='RELATIONAL_REDACT' AND ac.state='DISPATCHED');
$function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_project_v1(r text, t jsonb, a uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;p jsonb:='{}';k text;semantic_key text;v jsonb;s jsonb;entry jsonb;rowvalue jsonb;projected jsonb;sections jsonb:='{}';owner text;
BEGIN
 SELECT x INTO c FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x WHERE x->>'relation'=r;
 IF c IS NULL THEN RAISE EXCEPTION 'F01_EXPORT_RELATION_INVALID';END IF;
 FOR k IN SELECT jsonb_array_elements_text(c->'fields') LOOP
  v:=t->k;
  IF k IN('proposals','plan','plans','result','binding_result','catalog_resolution') THEN v:=private.closure_taxonomy_semantic_v1(v);
  ELSIF k='portfolio' THEN v:=private.data_export_array_v5(v,'string');
  ELSIF k='payload' THEN
   FOR s IN SELECT jsonb_build_object('key',key,'fields',value) FROM jsonb_each(private.closure_taxonomy_reset_sections_v1()) LOOP
    entry:=v->(s->>'key');projected:='[]';
    FOR rowvalue IN SELECT value FROM jsonb_array_elements(CASE WHEN jsonb_typeof(entry)='array' THEN entry WHEN jsonb_typeof(entry)='object' THEN jsonb_build_array(entry) ELSE '[]' END) LOOP
     owner:=coalesce(rowvalue->>'account_id',rowvalue->>'owner_account_id',rowvalue->>'worker_account_id');
     -- Snapshot arrays can contain foreign source copies; never trust only the outer owner.
     IF owner IS NOT NULL AND owner<>a::text THEN CONTINUE;END IF;
     SELECT coalesce(jsonb_object_agg(field,rowvalue->field),'{}') INTO entry FROM jsonb_array_elements_text(s->'fields') field;
     IF entry?'portfolio' THEN entry:=jsonb_set(entry,'{portfolio}',private.data_export_array_v5(entry->'portfolio','string'));END IF;
     IF entry?'candidate' THEN entry:=jsonb_set(entry,'{candidate}',private.data_export_worker_candidate_v5(entry->'candidate'));END IF;
     IF entry?'envelope' THEN entry:=jsonb_set(entry,'{envelope}',jsonb_build_object('profile',private.data_export_worker_candidate_v5(entry#>'{envelope,profile}')));END IF;
     FOR semantic_key IN SELECT unnest(ARRAY['proposals','plan','plans','result','binding_result','catalog_resolution']) LOOP
      IF entry?semantic_key THEN entry:=jsonb_set(entry,ARRAY[semantic_key],private.closure_taxonomy_semantic_v1(entry->semantic_key));END IF;
     END LOOP;
     projected:=projected||jsonb_build_array(entry);
    END LOOP;
    sections:=sections||jsonb_build_object(s->>'key',projected);
   END LOOP;
   v:=sections;
  END IF;
  p:=p||jsonb_build_object(k,v);
 END LOOP;
 RETURN p;
END $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_reset_sections_v1()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ SELECT '{"worker_profile":["id","kind","display_name","city","headline","bio","avatar_path","account_type","profile_status","years_experience","portfolio","skills","tools","vehicles","licenses","exclusions","radius_km","operating_country_code","available_now","available_now_expires_at","team_capacity","minimum_fee_rsd","rating_requester","rating_worker","created_at","updated_at"],"worker_messages":["id","conversation_id","role","body","created_at"],"worker_conversations":["id","purpose","status","created_at","completed_at"],"worker_sessions":["conversation_id","profile_id","revision","candidate","created_at"],"worker_reviews":["id","conversation_id","revision","envelope","created_at"],"worker_turns":["id","conversation_id","state","created_at","cancelled_at"],"worker_saves":["review_id","created_at"],"worker_hints":["id","purpose","conversation_id","client_request_id","turn_id","proposals","catalog_version","catalog_resolution","created_at"],"capabilities":["category_id","confirmed_at","allow_related_offers","excluded","origin","updated_at"],"confirmed_modes":["category_id","execution_scope","source_review_id","source_request_key","confirmed_at","active","handoff"],"bindings":["request_key","source_review_id","profile_id","catalog_version","result","bound_at"],"worker_modes":["worker_profile_id","modes","consent_source","confirmed_at","updated_at"],"availability_rules":["id","profile_id","active","weekdays","start_time","end_time","starts_on","ends_on","label"],"availability_windows":["id","profile_id","starts_at","ends_at","state","label"],"worker_preferences":["profile_id","worker_profile_id","available_now","available_until","radius_km"]}'::jsonb; $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_scope_v1(r text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;
BEGIN
 SELECT x INTO c FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x WHERE x->>'relation'=r;
 IF c IS NULL THEN RAISE EXCEPTION 'F01_RELATION_NOT_ADMITTED'; END IF;
 IF c->>'mode'='NEED' THEN
  RETURN format('t.%I in(select id from public.needs where requester_account_id=$1)',c->>'ownerColumn');
 END IF;
 RETURN format('t.%I=$1',c->>'ownerColumn');
END $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_semantic_keys_v1()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ SELECT ARRAY['action','service','mode','reason','parentId','parentCategoryId','existingCategoryId','childLabel','categoryId','categoryIds','catalogVersion','status','profileId','needId','needRevision','services','items','path','rootLabel','label','canonicalKey','executionScope','sourceCategoryId','targetCategoryId','confirmed','active','verification','confidence','classificationState','proposedPath','sourceCanonicalLabel','targetCanonicalLabel','meaning','canonicalAction','canonicalObject','newRoot','handoff','required','shippingCountries','localExchange','city','countryCode']::text[]; $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_semantic_v1(v jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE answer jsonb;k text;x jsonb;
BEGIN
 IF jsonb_typeof(v)='array' THEN
  SELECT coalesce(jsonb_agg(private.closure_taxonomy_semantic_v1(value) ORDER BY ord),'[]'::jsonb) INTO answer
  FROM jsonb_array_elements(v) WITH ORDINALITY e(value,ord);RETURN answer;
 ELSIF jsonb_typeof(v)='object' THEN
  SELECT coalesce(jsonb_object_agg(key,private.closure_taxonomy_semantic_v1(value)),'{}'::jsonb) INTO answer
  FROM jsonb_each(v) WHERE key=ANY(private.closure_taxonomy_semantic_keys_v1());RETURN answer;
 END IF;
 RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_try_owner_v1(a uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF a IS NULL OR NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(a)) THEN RETURN false;END IF;
 RETURN NOT private.closure_account_restricted(a);
END $function$;

CREATE OR REPLACE FUNCTION private.complete_worker_profile_v1(p_profile_id uuid, p_review_id uuid, p_displayed_digest text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_review private.worker_ai_reviews;
  v_session private.worker_ai_sessions;
  v_profile public.app_profiles%rowtype;
  v_capture jsonb; v_typed boolean;
  v_previous_token text :=
    coalesce(current_setting('uskoci.profile_mutation', true), '');
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  select *
    into v_profile
    from public.app_profiles
   where id = p_profile_id
   for update;

  if not found then
    raise exception 'PROFILE_NOT_FOUND' using errcode = 'P0002';
  end if;

  if v_profile.account_id <> v_uid or v_profile.kind <> 'WORKER' then
    raise exception 'NOT_WORKER_PROFILE_OWNER' using errcode = '42501';
  end if;

  if v_profile.profile_status = 'ACTIVE' then
    return;
  end if;

  if v_profile.profile_status <> 'DRAFT' then
    raise exception 'PROFILE_NOT_ACTIVATABLE'
      using errcode = 'P0001',
            detail = v_profile.profile_status;
  end if;

  if char_length(btrim(v_profile.display_name)) < 2 then
    raise exception 'DISPLAY_NAME_REQUIRED' using errcode = 'P0001';
  end if;


  v_typed:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT');
  if v_typed OR (char_length(btrim(v_profile.city)) < 2
    and private.worker_remote_only_activation_ready_v1(v_uid,v_profile.skills) IS NOT TRUE) then
    if p_review_id is null or p_displayed_digest is null then
      raise exception 'CITY_REQUIRED' using errcode='P0001';
    end if;
    select * into v_review from private.worker_ai_reviews
     where id=p_review_id and account_id=v_uid;
    if not found or v_review.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then
      raise exception 'WORKER_AI_DENIED' using errcode='42501';
    end if;
    select * into v_session from private.worker_ai_sessions
     where conversation_id=v_review.conversation_id and account_id=v_uid for update;
    -- Save checked the live source hash BEFORE its own writes. Those writes
    -- change the hash: bind to the locked original session, not a new hash.
    if not found or v_session.profile_id is distinct from p_profile_id
      or v_review.revision is distinct from v_session.revision
      or v_review.base_hash is distinct from v_session.base_hash
      or v_review.envelope->'profile' is distinct from v_session.candidate
      or v_review.envelope->>'profileId' is distinct from p_profile_id::text
      or v_review.envelope->>'accountId' is distinct from v_uid::text
      or v_review.envelope->>'reviewId' is distinct from p_review_id::text
      or v_review.envelope->>'conversationId' is distinct from v_session.conversation_id::text
      or v_review.envelope->'revision' is distinct from to_jsonb(v_session.revision)
      or v_review.envelope->'activate' is distinct from 'true'::jsonb
      or v_review.envelope->'canAccept' is distinct from 'true'::jsonb
      or v_review.expires_at<clock_timestamp()
      or v_session.safety in ('BLOCK','REVIEW')
      or v_profile.display_name is distinct from v_session.candidate->>'displayName'
      or to_jsonb(v_profile.skills) is distinct from v_session.candidate->'skills'
      or p_displayed_digest is distinct from encode(extensions.digest(
        ((v_review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',v_review.base_hash))::text,'sha256'),'hex')
      or exists(select 1 from private.worker_ai_turns where conversation_id=v_session.conversation_id and state='PROCESSING')
    then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
    perform 1 from private.work_taxonomy_control where singleton=true for share;
    IF v_typed AND v_review.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' THEN
      RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409';
    END IF;
    IF v_review.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN
      -- The original owned session, digest, revision and expiry checks above
      -- remain mandatory. No city exception from raw model output.
      IF jsonb_typeof(v_review.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
       OR jsonb_typeof(v_review.envelope->'reviewedServiceModes') IS DISTINCT FROM 'array'
       OR jsonb_typeof(v_review.envelope#>'{profile,skills}') IS DISTINCT FROM 'array'
      THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
      IF jsonb_array_length(v_review.envelope->'reviewedServiceModes') NOT BETWEEN 1 AND 200
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m
         WHERE NOT coalesce((v_review.envelope#>'{profile,skills}') ? (m->>'service'),false))
       OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_review.envelope#>'{profile,skills}') s
         WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m WHERE m->>'service'=s))
       OR (EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')
        AND char_length(btrim(coalesce(v_profile.city,'')))<2
        AND jsonb_array_length(private.validate_worker_areas_v1(coalesce(v_review.envelope#>'{profile,workAreas}','[]'::jsonb)))=0)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_review.envelope->'classificationCandidates') p
         WHERE p?'handoff' AND (p->>'mode' IS DISTINCT FROM 'REMOTE' OR private.taxonomy_handoff_valid_v1(p->'handoff') IS DISTINCT FROM true))
      THEN RAISE EXCEPTION 'WORKER_AI_STALE' USING ERRCODE='PT409'; END IF;
      SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
        'catalogVersion',v_review.envelope->'classificationCatalogVersion',
        'catalogFingerprint',v_review.envelope->'classificationCatalogFingerprint',
        'proposals',coalesce(jsonb_agg(plan-'handoff' ORDER BY ord),'[]'::jsonb))
      INTO v_capture FROM jsonb_array_elements(v_review.envelope->'classificationCandidates') WITH ORDINALITY p(plan,ord);
      PERFORM private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_review.envelope->'reviewedServiceModes');
    ELSE
    if private.worker_remote_review_ready_v1(v_review.envelope) IS NOT TRUE
      and (v_review.envelope->>'classificationState'='READY'
        and v_review.envelope->'classificationCatalogVersion'=
          (select to_jsonb(catalog_version) from private.work_taxonomy_control where singleton)
        and v_review.envelope->>'classificationCatalogFingerprint'=private.taxonomy_admission_fingerprint_v1()
        and jsonb_array_length(private.validate_worker_areas_v1(
          coalesce(v_review.envelope#>'{profile,workAreas}','[]'::jsonb)))>0) IS NOT TRUE then
      raise exception 'WORKER_AI_STALE' using errcode='PT409';
    end if;
    END IF;
  end if;


  if cardinality(v_profile.skills) < 1 then
    raise exception 'SKILL_REQUIRED' using errcode = 'P0001';
  end if;

  perform set_config(
    'uskoci.profile_mutation',
    'COMPLETE_WORKER_PROFILE',
    true
  );

  update public.app_profiles
     set profile_status = 'ACTIVE'
   where id = p_profile_id
     and profile_status = 'DRAFT';

  if not found then
    raise exception 'PROFILE_ACTIVATION_RACE' using errcode = 'P0001';
  end if;


  perform set_config(
    'uskoci.profile_mutation',
    v_previous_token,
    true
  );
exception
  when others then
    perform set_config(
      'uskoci.profile_mutation',
      v_previous_token,
      true
    );
    raise;
end;
$function$;

CREATE OR REPLACE FUNCTION private.current_publication_policy_bundle(p_policy_id text, p_jurisdiction text, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select b.id
  from private.publication_policy_bundles b
  where b.policy_id = p_policy_id
    and b.jurisdiction = p_jurisdiction
    and private.publication_policy_bundle_ready(b.id, p_jurisdiction, p_at)
  order by b.version desc
  limit 1;
$function$;

CREATE OR REPLACE FUNCTION private.data_export_array_v5(v jsonb, t text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select coalesce(jsonb_agg(x order by ordinal),'[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(v)='array' then v else '[]'::jsonb end) with ordinality a(x,ordinal) where jsonb_typeof(x)=t and t in('string','number','boolean') $function$;

CREATE OR REPLACE FUNCTION private.data_export_dataset_catalog()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select '[{"key": "account", "fields": ["activeMode", "city", "createdAt", "email", "fullName", "id", "phone"], "dataClass": "ACCOUNT_IDENTITY", "ownershipFilter": "t.id=REQUEST_ACCOUNT"}, {"key": "profiles", "fields": ["bio", "city", "displayName", "headline", "id", "kind", "operatingCountryCode", "skills", "status", "dispatchEligibleSince", "dispatchClockSource"], "dataClass": "PROFILE_DATA", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "availabilityWindows", "fields": ["endsAt", "id", "label", "profileId", "startsAt", "state"], "dataClass": "PROFILE_DATA", "ownershipFilter": "p.account_id=REQUEST_ACCOUNT"}, {"key": "availabilityRules", "fields": ["active", "endTime", "endsOn", "id", "label", "profileId", "startTime", "startsOn", "weekdays"], "dataClass": "PROFILE_DATA", "ownershipFilter": "p.account_id=REQUEST_ACCOUNT"}, {"key": "calendar", "fields": ["agreementId", "endsAt", "startsAt", "state"], "dataClass": "PROFILE_DATA", "ownershipFilter": "t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "needs", "fields": ["countryCode", "description", "endsAt", "executionMode", "id", "requiredSlots", "revision", "startsAt", "status", "timezone", "title"], "dataClass": "NEED_PUBLIC", "ownershipFilter": "t.requester_account_id=REQUEST_ACCOUNT"}, {"key": "needPrivate", "fields": ["accessNotes", "exactAddress", "latitude", "longitude", "needId", "resolvedPoints"], "dataClass": "NEED_SENSITIVE", "ownershipFilter": "n.requester_account_id=REQUEST_ACCOUNT"}, {"key": "responses", "fields": ["coveredSlots", "createdAt", "id", "kind", "message", "needId", "needRevision", "priceRsd", "scopeNote", "status"], "dataClass": "RESPONSES_SELECTION", "ownershipFilter": "t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownQuestions", "fields": ["createdAt", "id", "needId", "question", "status"], "dataClass": "PRESELECTION_QA", "ownershipFilter": "t.asker_account_id=REQUEST_ACCOUNT"}, {"key": "ownAnswers", "fields": ["answer", "createdAt", "id", "questionId", "version"], "dataClass": "PRESELECTION_QA", "ownershipFilter": "t.answered_by_account_id=REQUEST_ACCOUNT"}, {"key": "agreements", "fields": ["createdAt", "currentVersion", "id", "needId", "status"], "dataClass": "AGREEMENT_CORE", "ownershipFilter": "t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementMessages", "fields": ["agreementId", "body", "createdAt", "id", "agreementVersion", "assetIds", "voiceAssetId"], "dataClass": "AGREEMENT_MESSAGES", "ownershipFilter": "t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"}, {"key": "consent", "fields": ["acceptedAt", "id", "privacySha256", "privacyVersion", "termsSha256", "termsVersion"], "dataClass": "LEGAL_CONSENT", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "notifications", "fields": ["body", "channel", "createdAt", "id", "readAt", "role", "state", "title"], "dataClass": "NOTIFICATION_DELIVERY", "ownershipFilter": "t.recipient_user_id=REQUEST_ACCOUNT"}, {"key": "aiMessages", "fields": ["content", "conversationId", "createdAt", "id", "role"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "mediaMetadata", "fields": ["bytesIncluded", "createdAt", "name"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.bucket_id=''profile-media'' and split_part(t.name,''/'',1)=REQUEST_ACCOUNT::text"}, {"key": "exportRequests", "fields": ["completedAt", "id", "kind", "requestedAt", "status"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAudit", "fields": ["createdAt", "entityId", "entityType", "eventType", "id"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.actor_user_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementReviews", "fields": ["agreementId", "createdAt", "id", "rating", "tags", "comment"], "dataClass": "AGREEMENT_REVIEWS", "ownershipFilter": "t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"}, {"key": "ownSafetyReports", "fields": ["agreementId", "category", "createdAt", "id", "narrative", "needId", "reason", "status"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.reporter_account_id=REQUEST_ACCOUNT"}, {"key": "ownBlocks", "fields": ["active", "revision", "targetAccountId", "updatedAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.blocker_account_id=REQUEST_ACCOUNT"}, {"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety", "providerCapacities"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision", "providerCapacities"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiReviews", "fields": ["conversationId", "createdAt", "draftId", "draftRevision", "id", "privateFacts", "publicFacts", "responseDeadline"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiFacts", "fields": ["conversationId", "facts", "id"], "dataClass": "AI_VOLATILE", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiTurns", "fields": ["cancelledAt", "conversationId", "createdAt", "id", "preparedAt", "preparedInput", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiSaves", "fields": ["createdAt", "reviewId"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "taskReviewCommands", "fields": ["createdAt", "needId", "needRevision", "reviewId", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiTurns", "fields": ["cancelledAt", "conversationId", "createdAt", "id", "preparedAt", "preparedInput", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "qaClassifications", "fields": ["createdAt", "id", "materiality", "needId", "needRevision", "outcome", "questionId", "state", "type"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "qaCommands", "fields": ["createdAt", "questionId", "status", "type"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT"}, {"key": "ownedMediaAssets", "fields": ["byteSize", "bytesIncluded", "conversationId", "createdAt", "height", "id", "profileId", "scope", "selected", "state", "width"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "testAdmission", "fields": ["admittedAt", "retiredAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}, {"key": "closureRequests", "fields": ["closedAt", "id", "preparedAt", "requestedAt", "revision", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "closureExecution", "fields": ["closedAt", "requestId", "requestedAt", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "closureActions", "fields": ["dispatchedAt", "evidence", "kind", "state", "verifiedAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMessages", "fields": ["id", "groupId", "body", "createdAt"], "dataClass": "AGREEMENT_MESSAGES", "ownershipFilter": "t.sender_account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMemberships", "fields": ["groupId", "agreementId", "joinedAt", "endedAt"], "dataClass": "AGREEMENT_CORE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownLocationSnapshots", "fields": ["agreementId", "agreementVersion", "latitude", "longitude", "accuracyMeters", "capturedAt", "sharedAt"], "dataClass": "NEED_SENSITIVE", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownLocationCommands", "fields": ["agreementId", "agreementVersion", "kind", "state", "createdAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}, {"key": "ownAcceptedTaskMedia", "fields": ["agreementId", "agreementVersion", "needId", "needRevision", "state", "assets", "capturedAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportCases", "fields": ["id", "caseNumber", "channel", "topic", "title", "desiredOutcome", "context", "status", "revision", "createdAt", "updatedAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportEvents", "fields": ["id", "caseId", "sequence", "kind", "authorRole", "body", "decisionId", "appealId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportDecisions", "fields": ["id", "caseId", "caseRevision", "outcome", "reasonCode", "explanation", "effect", "evidenceIds", "priorDecisionId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportAppeals", "fields": ["id", "caseId", "decisionId", "status", "decisionResultId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportEvidence", "fields": ["id", "caseId", "eventId", "reference", "createdAt", "bytesIncluded"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportCommands", "fields": ["kind", "state", "caseId", "createdAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportReadMarkers", "fields": ["caseId", "sequence", "updatedAt"], "dataClass": "NOTIFICATION_DELIVERY", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementPhotos", "fields": ["id", "agreementId", "agreementVersion", "messageId", "state", "width", "height", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownErasureSteps", "fields": ["generation", "ordinal", "state", "rowsChanged", "verifiedAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementVoice", "fields": ["id", "agreementId", "agreementVersion", "messageId", "state", "durationMs", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}]'::jsonb || private.closure_taxonomy_export_catalog_v1() || '[{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]'::jsonb || '[{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"}]'::jsonb || '[{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb $function$;

CREATE OR REPLACE FUNCTION private.data_export_descriptor(p_receipt_id uuid, p_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb;
begin
 select * into r from public.data_export_requests where id=p_receipt_id and account_id=p_account_id;
 if not found or r.status<>'READY' or r.export_revoked_at is not null then return null; end if;
 select * into a from private.data_export_artifacts where id=r.active_export_attempt_id and receipt_id=r.id and account_id=r.account_id;
 if not found or a.verified_at is null or a.deleted_at is not null or a.artifact_expires_at<=clock_timestamp() then return null; end if;
 b:=private.data_export_policy_binding();if b is null or b->>'sha256'<>a.policy_sha256 then return null; end if;
 return jsonb_build_object('artifactAvailable',true,'artifactExpiresAt',a.artifact_expires_at,'byteLength',a.byte_length,'sha256',a.sha256,'md5',a.md5,'artifactGeneration',a.id);
end $function$;

CREATE OR REPLACE FUNCTION private.data_export_lock(p_receipt_id uuid, p_account_id uuid DEFAULT NULL::uuid, p_skip_locked boolean DEFAULT false)
 RETURNS public.data_export_requests
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; u uuid;
begin
 if p_receipt_id is null then raise exception 'INVALID_RECEIPT_ID' using errcode='22023'; end if;
 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 select account_id into u from public.data_export_requests where id=p_receipt_id and (p_account_id is null or account_id=p_account_id);
 if not found then
   if p_skip_locked then return null; end if;
   raise exception 'DATA_EXPORT_REQUEST_NOT_FOUND' using errcode='P0002';
 end if;
 -- WI-12 / F-358: one lock order for export and account closure. The closure fence (shared) comes before the export
 -- lock and the request row, as in every closure-fenced writer; closure takes it exclusively before touching these rows.
 -- Before this, a claim held the row and then met the fence in the closure trigger, the reverse of closure redaction.
 if p_skip_locked then
   if not pg_try_advisory_xact_lock_shared(private.closure_account_key(u)) then return null; end if;
   if not pg_try_advisory_xact_lock(hashtextextended('uskoci:data-export:'||u::text,0)) then return null; end if;
   select * into r from public.data_export_requests where id=p_receipt_id and account_id=u for update skip locked;
   if not found then return null; end if;
 else
   perform pg_advisory_xact_lock_shared(private.closure_account_key(u));
   perform pg_advisory_xact_lock(hashtextextended('uskoci:data-export:'||u::text,0));
   select * into r from public.data_export_requests where id=p_receipt_id and account_id=u for update;
 end if;
 if not found or not exists(select 1 from public.app_accounts where id=u) then raise exception 'DATA_EXPORT_REQUEST_NOT_FOUND' using errcode='P0002'; end if;
 return r;
end $function$;

CREATE OR REPLACE FUNCTION private.data_export_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare candidate record; r public.data_export_requests; v_now timestamptz; purged integer:=0; expired integer:=0; n integer;
begin
 for candidate in select d.id,d.account_id from public.data_export_requests d where exists(select 1 from private.data_export_artifacts a where a.receipt_id=d.id and ((a.snapshot_text is not null and a.snapshot_expires_at<=clock_timestamp()) or (a.id=d.active_export_attempt_id and d.status='READY' and a.artifact_expires_at<=clock_timestamp()))) order by d.id limit greatest(1,least(coalesce(p_batch,25),100)) loop
   if not pg_try_advisory_xact_lock(hashtextextended('uskoci:data-export:'||candidate.account_id::text,0)) then continue; end if;
   select * into r from public.data_export_requests where id=candidate.id for update skip locked;if not found then continue;end if;v_now:=clock_timestamp();
   update private.data_export_artifacts set snapshot_text=null where receipt_id=r.id and snapshot_text is not null and snapshot_expires_at<=v_now and (lease_until<=v_now or verified_at is not null);
   get diagnostics n=row_count;purged:=purged+n;
   if r.status='READY' and exists(select 1 from private.data_export_artifacts where id=r.active_export_attempt_id and artifact_expires_at<=v_now) then
     update public.data_export_requests set status='EXPIRED',updated_at=v_now where id=r.id;
     update private.data_export_artifacts set download_grant_id=null,download_grant_expires_at=null where id=r.active_export_attempt_id;
     perform private.audit_marketplace(r.account_id,'DATA_EXPORT_EXPIRED','SYSTEM',r.id,null,'{}'::jsonb);expired:=expired+1;
   end if;
 end loop;
 return jsonb_build_object('expiredRequests',expired,'temporarySnapshotsPurged',purged,'storageWorkerRequired',true,'storageDeletionPerformed',false);
end $function$;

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
end $function$;

CREATE OR REPLACE FUNCTION private.data_export_projection_sha_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select encode(extensions.digest(convert_to(string_agg(signature||':'||md5(replace(p.prosrc,E'\r\n',E'\n')),E'\n' order by signature),'UTF8'),'sha256'),'hex') from unnest(array['private.data_export_dataset_catalog()','private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)','private.data_export_scalar_v5(jsonb,text)','private.data_export_array_v5(jsonb,text)','private.data_export_worker_candidate_v5(jsonb)','private.data_export_worker_provider_capacities_v1(jsonb)','private.data_export_worker_areas_v5(jsonb)','private.validate_worker_areas_v1(jsonb)','private.data_export_task_facts_v5(jsonb)','private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()']) signature join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=17 $function$;

CREATE OR REPLACE FUNCTION private.data_export_scalar_v5(v jsonb, t text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select case when jsonb_typeof(v)=t and t in('string','number','boolean') then v else 'null'::jsonb end $function$;

CREATE OR REPLACE FUNCTION private.data_export_snapshot(p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 with configured as (select value as config from jsonb_array_elements(p_binding#>'{delivery,datasets}')),
 owned_rows as materialized (select 'account' as key,jsonb_build_object('id',t.id,'email',t.email,'fullName',t.full_name,'city',t.city,'phone',t.phone,'activeMode',t.active_mode,'createdAt',t.created_at) as value from public.app_accounts t where t.id=p_account_id
union all
select 'profiles' as key,jsonb_build_object('id',t.id,'kind',t.kind,'displayName',t.display_name,'city',t.city,'headline',t.headline,'bio',t.bio,'status',t.profile_status,'skills',t.skills,'operatingCountryCode',t.operating_country_code,'dispatchEligibleSince',t.worker_dispatch_eligible_since,'dispatchClockSource',t.worker_dispatch_clock_source) as value from public.app_profiles t where t.account_id=p_account_id
union all
select 'availabilityWindows' as key,jsonb_build_object('id',t.id,'profileId',t.profile_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.availability_state,'label',t.label) as value from public.profile_availability_windows t join public.app_profiles p on p.id=t.profile_id where p.account_id=p_account_id
union all
select 'availabilityRules' as key,jsonb_build_object('id',t.id,'profileId',t.profile_id,'weekdays',t.weekdays,'startTime',t.start_time,'endTime',t.end_time,'startsOn',t.starts_on,'endsOn',t.ends_on,'active',t.active,'label',t.label) as value from public.profile_availability_rules t join public.app_profiles p on p.id=t.profile_id where p.account_id=p_account_id
union all
select 'calendar' as key,jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.state) as value from private.worker_calendar_events t where t.worker_account_id=p_account_id
union all
select 'needs' as key,jsonb_build_object('id',t.id,'title',t.title,'description',t.description,'status',t.status,'revision',t.revision,'countryCode',t.task_country_code,'timezone',t.task_timezone,'executionMode',t.execution_location_mode,'startsAt',t.starts_at,'endsAt',t.ends_at,'requiredSlots',t.required_slots) as value from public.needs t where t.requester_account_id=p_account_id
union all
select 'needPrivate' as key,jsonb_build_object('needId',t.need_id,'exactAddress',t.exact_address,'accessNotes',t.access_notes,'latitude',t.exact_lat,'longitude',t.exact_lng,'resolvedPoints',coalesce((select jsonb_agg(jsonb_build_object('slot',v->'slot','latitudeE6',v->'latitudeE6','longitudeE6',v->'longitudeE6','address',v->'address','accessNotes',v->'accessNotes') order by v->>'slot') from jsonb_array_elements(t.resolved_location#>'{value,points}') v),'[]'::jsonb)) as value from public.need_sensitive t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
union all
select 'responses' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'kind',t.response_kind,'status',t.status,'needRevision',t.submitted_against_need_revision,'priceRsd',t.price_rsd,'coveredSlots',t.covered_slots,'scopeNote',t.scope_note,'message',t.bounded_message,'createdAt',t.created_at) as value from public.marketplace_responses t where t.worker_account_id=p_account_id
union all
select 'ownQuestions' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'question',t.question_text,'status',t.status,'createdAt',t.created_at) as value from private.preselection_qa_questions t where t.asker_account_id=p_account_id
union all
select 'ownAnswers' as key,jsonb_build_object('id',t.id,'questionId',t.question_id,'version',t.answer_version,'answer',t.answer_text,'createdAt',t.created_at) as value from private.preselection_qa_answer_versions t where t.answered_by_account_id=p_account_id
union all
select 'agreements' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'status',t.status,'currentVersion',t.current_version,'createdAt',t.created_at) as value from public.agreements t where t.requester_account_id=p_account_id or t.worker_account_id=p_account_id
union all
select 'ownAgreementMessages' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'body',t.body,'createdAt',t.created_at,'agreementVersion',t.agreement_version,'assetIds',to_jsonb(t.photo_asset_ids),'voiceAssetId',t.voice_asset_id) as value from public.agreement_messages t join public.agreements a on a.id=t.agreement_id where t.sender_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'consent' as key,jsonb_build_object('id',t.id,'termsVersion',t.terms_version_label,'termsSha256',t.terms_content_sha256,'privacyVersion',t.privacy_version_label,'privacySha256',t.privacy_content_sha256,'acceptedAt',t.accepted_at) as value from public.account_legal_acceptance_events t where t.account_id=p_account_id
union all
select 'notifications' as key,jsonb_build_object('id',t.id,'role',t.recipient_role,'channel',t.channel,'state',t.state,'title',t.title,'body',t.body,'createdAt',t.created_at,'readAt',t.read_at) as value from public.notification_deliveries t where t.recipient_user_id=p_account_id
union all
select 'aiMessages' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'role',t.role,'content',t.body,'createdAt',t.created_at) as value from public.ai_messages t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'mediaMetadata' as key,jsonb_build_object('name',t.name,'createdAt',t.created_at,'bytesIncluded',false) as value from storage.objects t where t.bucket_id='profile-media' and split_part(t.name,'/',1)=p_account_id::text
union all
select 'exportRequests' as key,jsonb_build_object('id',t.id,'kind',t.request_kind,'status',t.status,'requestedAt',t.requested_at,'completedAt',t.completed_at) as value from public.data_export_requests t where t.account_id=p_account_id
union all
select 'ownAudit' as key,jsonb_build_object('id',t.id,'eventType',t.event_type,'entityType',t.entity_type,'entityId',t.entity_id,'createdAt',t.created_at) as value from private.marketplace_audit_log t where t.actor_user_id=p_account_id
union all
select 'ownAgreementReviews' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'rating',t.rating,'tags',t.tags,'createdAt',t.created_at,'comment',(select c.comment from private.agreement_review_comments_v1 c where c.review_id=t.id)) as value from private.agreement_reviews t join public.agreements a on a.id=t.agreement_id where t.reviewer_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'ownSafetyReports' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'agreementId',t.agreement_id,'category',t.category,'reason',t.reason,'narrative',t.narrative,'status',t.status,'createdAt',t.created_at) as value from private.safety_reports t where t.reporter_account_id=p_account_id
union all
select 'ownBlocks' as key,jsonb_build_object('targetAccountId',t.blocked_account_id,'active',t.active,'revision',t.revision,'updatedAt',t.updated_at) as value from private.account_blocks t where t.blocker_account_id=p_account_id
union all
select 'workerAiDrafts' as key,jsonb_build_object('conversationId',t.conversation_id,'profileId',t.profile_id,'revision',t.revision,'safety',t.safety,'profile',private.data_export_worker_candidate_v5(t.candidate),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.provider_capacity_draft),'createdAt',t.created_at) as value from private.worker_ai_sessions t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'workerAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'revision',t.revision,'activate',private.data_export_scalar_v5(t.envelope->'activate','boolean'),'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.envelope->'reviewedProviderCapacities'),'createdAt',t.created_at) as value from private.worker_ai_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'draftId',private.data_export_scalar_v5(t.envelope->'draftId','string'),'draftRevision',private.data_export_scalar_v5(t.envelope->'draftRevision','number'),'responseDeadline',private.data_export_scalar_v5(t.envelope->'responseDeadline','string'),'publicFacts',private.data_export_task_facts_v5(t.envelope->'publicProjection'),'privateFacts',private.data_export_task_facts_v5(t.envelope->'ownerPrivateProjection'),'createdAt',t.created_at) as value from private.ai_task_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiFacts' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'facts',private.data_export_task_facts_v5(jsonb_build_array(jsonb_build_object('key',t.fact_key,'value',t.fact_value,'displayValue',t.display_value,'status',t.status)))) as value from public.ai_structured_facts t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
union all
select 'workerAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.worker_ai_turns t where t.account_id=p_account_id
union all
select 'workerAiSaves' as key,jsonb_build_object('reviewId',t.review_id,'createdAt',t.created_at) as value from private.worker_ai_saves t where t.account_id=p_account_id
union all
select 'taskReviewCommands' as key,jsonb_build_object('reviewId',t.review_id,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'createdAt',t.created_at) as value from private.ai_task_review_commands t where t.account_id=p_account_id
union all
select 'taskAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'cancelledAt',t.cancelled_at,'createdAt',t.created_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.ai_need_turn_commands t where t.account_id=p_account_id
union all
select 'qaClassifications' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'needRevision',t.need_revision,'questionId',t.question_id,'type',t.command_type,'state',t.state,'outcome',t.outcome,'materiality',t.materiality,'createdAt',t.created_at) as value from private.qa_ai_commands t where t.account_id=p_account_id
union all
select 'qaCommands' as key,jsonb_build_object('type',t.command_type,'questionId',private.data_export_scalar_v5(t.result->'questionId','string'),'status',private.data_export_scalar_v5(t.result->'status','string'),'createdAt',t.created_at) as value from private.preselection_qa_commands t where t.actor_account_id=p_account_id
union all
select 'ownedMediaAssets' as key,jsonb_build_object('id',t.id,'scope',t.scope,'conversationId',t.conversation_id,'profileId',t.profile_id,'state',t.state,'selected',t.selected,'width',t.width,'height',t.height,'byteSize',t.byte_size,'bytesIncluded',false,'createdAt',t.created_at) as value from private.owned_media_assets t where t.account_id=p_account_id
union all
select 'testAdmission' as key,jsonb_build_object('admittedAt',t.admitted_at,'retiredAt',t.retired_at) as value from private.ai_test_accounts_v5 t where t.account_id=p_account_id
union all
select 'testAllocations' as key,jsonb_build_object('kind',t.kind,'allocatedMaximumMicrousd',t.max_cost_microusd,'measuredProviderCharge',coalesce(t.settlement_basis='MEASURED',false),'settledMicrousd',t.settled_microusd,'settlementBasis',t.settlement_basis,'settledAt',t.settled_at,'createdAt',t.created_at,
 'model',case when char_length(u.model) between 1 and 100 and char_length(btrim(u.model))>0 then u.model else null end,
 'promptTokens',case when u.prompt_tokens between 0 and 10000000 then u.prompt_tokens else null end,
 'outputTokens',case when u.output_tokens between 0 and 10000000 then u.output_tokens else null end,
 'totalTokens',case when u.total_tokens between 0 and 20000000 then u.total_tokens else null end,
 'usageRecordedAt',case when isfinite(u.recorded_at) then u.recorded_at else null end,
 'measuredAudioBytes',case when t.kind='STT' and t.measured_audio_bytes>0 then t.measured_audio_bytes::text else null end,
 'measuredTranscriptChars',case when t.kind='STT' and t.measured_transcript_chars>=0 then t.measured_transcript_chars else null end
 ) as value from private.ai_test_reservations_v5 t
 left join private.ai_test_usage_v5 u on u.operation_id=t.operation_id and u.account_id=t.account_id
 where t.account_id=p_account_id
union all
select 'closureRequests' as key,jsonb_build_object('id',t.id,'state',t.state,'revision',t.revision,'requestedAt',t.requested_at,'preparedAt',t.prepared_at,'closedAt',t.closed_at) as value from private.account_closure_requests t where t.account_id=p_account_id
union all
select 'closureExecution' as key,jsonb_build_object('requestId',t.request_id,'state',t.state,'requestedAt',t.requested_at,'closedAt',t.closed_at) as value from private.closure_executions_v5 t where t.account_id=p_account_id
union all
select 'closureActions' as key,jsonb_build_object('kind',t.kind,'state',t.state,'dispatchedAt',t.dispatched_at,'verifiedAt',t.verified_at,'evidence',t.evidence) as value from private.closure_actions_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMessages' as key,jsonb_build_object('id',t.id,'groupId',t.group_id,'body',t.body,'createdAt',t.created_at) as value
 from private.group_messages_v5 t where t.sender_account_id=p_account_id
union all
select 'ownGroupMemberships' as key,jsonb_build_object('groupId',t.group_id,'agreementId',t.agreement_id,'joinedAt',t.joined_at,'endedAt',t.ended_at) as value
 from private.group_memberships_v5 t where t.account_id=p_account_id
union all
select 'ownLocationSnapshots' as key,jsonb_build_object('agreementId',c.agreement_id,'agreementVersion',c.agreement_version,
 'latitude',t.latitude,'longitude',t.longitude,'accuracyMeters',t.accuracy_meters,'capturedAt',t.captured_at,'sharedAt',t.shared_at) as value
 from private.agreement_location_points t join private.agreement_location_commands c using(actor_account_id,client_request_id)
 join public.agreements a on a.id=c.agreement_id where t.actor_account_id=p_account_id and a.worker_account_id=p_account_id and c.kind='SHARE' and c.state='COMMITTED'
union all
select 'ownLocationCommands' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'kind',t.kind,'state',t.state,'createdAt',t.created_at) as value
 from private.agreement_location_commands t join public.agreements a on a.id=t.agreement_id where t.actor_account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
union all
select 'ownAcceptedTaskMedia' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'capturedAt',t.captured_at,'bytesIncluded',false,
 'assets',(select coalesce(jsonb_agg(jsonb_build_object('assetId',x->>'assetId','width',private.data_export_scalar_v5(x->'width','number'),'height',private.data_export_scalar_v5(x->'height','number'),'byteSize',private.data_export_scalar_v5(x->'byteSize','number')) order by ordinal),'[]') from jsonb_array_elements(t.assets) with ordinality as j(x,ordinal))) as value
 from private.agreement_media_snapshots_v5 t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and a.requester_account_id=p_account_id
union all
select 'ownSupportCases',jsonb_build_object('id',t.id,'caseNumber',t.case_number::text,'channel',t.channel,'topic',t.topic,'title',t.title,'desiredOutcome',t.desired_outcome,'context',t.context,'status',t.status,'revision',t.revision,'createdAt',t.created_at,'updatedAt',t.updated_at) from private.support_cases_v5 t where t.account_id=p_account_id
union all
select 'ownSupportEvents',jsonb_build_object('id',t.id,'caseId',t.case_id,'sequence',t.sequence::text,'kind',t.kind,'authorRole',t.author_role,'body',case when t.kind='SAFETY_REPORT' then (select narrative from private.safety_reports where id=c.safety_report_id) else t.body end,'decisionId',t.decision_id,'appealId',t.appeal_id,'createdAt',t.created_at) from private.support_events_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportDecisions',jsonb_build_object('id',t.id,'caseId',t.case_id,'caseRevision',t.case_revision,'outcome',t.outcome,'reasonCode',t.reason_code,'explanation',t.explanation,'effect',t.effect,'evidenceIds',to_jsonb(t.evidence_ids),'priorDecisionId',t.prior_decision_id,'createdAt',t.created_at) from private.support_decisions_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportAppeals',jsonb_build_object('id',t.id,'caseId',t.case_id,'decisionId',t.decision_id,'status',t.status,'decisionResultId',t.decision_result_id,'createdAt',t.created_at) from private.support_appeals_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportEvidence',jsonb_build_object('id',t.id,'caseId',t.case_id,'eventId',t.event_id,'reference',t.snapshot,'createdAt',t.created_at,'bytesIncluded',false) from private.support_evidence_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.submitted_by_account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportCommands',jsonb_build_object('kind',t.kind,'state',t.state,'caseId',t.case_id,'createdAt',t.created_at) from private.support_commands_v5 t where t.account_id=p_account_id
union all
select 'ownSupportReadMarkers',jsonb_build_object('caseId',t.case_id,'sequence',t.sequence::text,'updatedAt',t.updated_at) from private.support_read_markers_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementPhotos',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'width',t.width,'height',t.height,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_photo_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementVoice',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_voice_uploads_v1 t where t.account_id=p_account_id
union all
select 'ownErasureSteps',jsonb_build_object('generation',t.generation,'ordinal',t.ordinal,'state',t.state,'rowsChanged',t.affected_rows,'verifiedAt',t.verified_at) from private.closure_redaction_steps_v5 t where t.account_id=p_account_id
 union all select 'ownLocationMigrationPreimage',jsonb_build_object('needId',t.need_id,'capturedAt',t.captured_at,'confirmedAt',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then private.data_export_scalar_v5(t.resolved_location->'confirmedAt','string') else null end,'points',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then (select coalesce(jsonb_agg(jsonb_build_object('slot',private.data_export_scalar_v5(pt->'slot','string'),'address',private.data_export_scalar_v5(pt->'address','string'),'latitudeE6',private.data_export_scalar_v5(pt->'latitudeE6','number'),'longitudeE6',private.data_export_scalar_v5(pt->'longitudeE6','number')) order by ord),'[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(t.resolved_location#>'{value,points}')='array' then t.resolved_location#>'{value,points}' else '[]'::jsonb end) with ordinality as points(pt,ord) where jsonb_typeof(pt)='object') else '[]'::jsonb end) from private.geo_privacy_20261121_preimage t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'ownRetentionCursor',jsonb_build_object('abandonedAt',t.abandoned_at,'conversationId',t.conversation_id) from private.retention_scan_cursors t where t.scope_id=p_account_id and t.scope_id<>'00000000-0000-0000-0000-000000000000'::uuid
 union all select 'ownTaskPreEvaluations',jsonb_build_object('reviewId',t.review_id,'state',t.state,'outcome',t.outcome,'createdAt',t.created_at,'settledAt',t.settled_at) from private.ai_task_review_pre_evaluations t where t.account_id=p_account_id
 union all select 'ownResponseDeclines',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'status',t.result->>'status','createdAt',t.created_at) from private.response_decline_commands t where t.requester_account_id=p_account_id
 union all select 'ownClassificationHints',jsonb_build_object('conversationId',t.conversation_id,'draftRevision',t.draft_revision,'service',t.service,'mode',t.mode,'ambiguityPrompt',t.ambiguity_prompt,'reason',t.reason,'createdAt',t.created_at,'consumedAt',t.consumed_at) from private.classification_turn_hints t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
 union all select 'ownApplicationCapacitySnapshots',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'capacity',t.provider_capacity,'declarationRevision',t.provider_capacity_revision,'createdAt',t.created_at,'categoryId',t.provider_capacity_category_id) from private.response_application_snapshots t join public.marketplace_responses r on r.id=t.response_id where r.worker_account_id=p_account_id and t.provider_capacity_revision is not null
 union all select 'ownProviderCapacityDeclarations',jsonb_build_object('revision',t.revision,'capacity',t.capacity,'declaredAt',t.declared_at,'categoryId',t.category_id,'declarationScope',t.declaration_scope) from private.provider_capacity_declarations_v1 t where t.account_id=p_account_id
 union all select 'ownAgreementPersonalPeriods',jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'updatedAt',t.updated_at) from private.agreement_personal_periods t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
 union all select key,value from private.closure_taxonomy_export_rows_v1(p_account_id) union all select 'needRequirements',jsonb_build_object('needId',t.need_id,'criticalConditions',t.critical_conditions,'handoff',t.handoff) from public.need_requirement_details t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id),
 projected as (select r.key,(select jsonb_object_agg(field,r.value->field order by field) from jsonb_array_elements_text(c.config->'fields') field) as value
 from owned_rows r join configured c on c.config->>'key'=r.key and c.config->>'mode'='INCLUDE'),
 grouped as (select c.config->>'key' as key,coalesce(jsonb_agg(p.value order by p.value::text) filter(where p.key is not null),'[]'::jsonb) as rows
 from configured c left join projected p on p.key=c.config->>'key' where c.config->>'mode'='INCLUDE' group by c.config->>'key')
 select jsonb_build_object('schemaVersion','USKOCI_DATA_EXPORT_V2','receiptId',p_receipt_id,'accountId',p_account_id,'snapshotAt',p_cutoff,
 'projectionVersion','OWN_ACCOUNT_V5_19','policy',jsonb_build_object('policyId',p_binding->'policyId','policyVersion',p_binding->'policyVersion','privacyDocumentId',p_binding->'privacyDocumentId','privacyContentSha256',p_binding->'privacyContentSha256','sha256',p_binding->'sha256'),
 'datasets',(select jsonb_object_agg(key,rows order by key) from grouped),
 'datasetCounts',(select jsonb_object_agg(key,jsonb_array_length(rows) order by key) from grouped),
 'reviewedOmissions',(select coalesce(jsonb_agg(config order by config->>'key'),'[]'::jsonb) from configured where config->>'mode'='EXCLUDE'))::text
 where exists(select 1 from public.app_accounts where id=p_account_id);
$function$;

CREATE OR REPLACE FUNCTION private.data_export_task_facts_v5(v jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select coalesce(jsonb_agg(jsonb_build_object('key',x->>'key','value',case x->>'key' when 'need.title' then private.data_export_scalar_v5(x->'value','string') when 'need.description' then private.data_export_scalar_v5(x->'value','string') when 'need.category' then private.data_export_scalar_v5(x->'value','string') when 'need.price_mode' then private.data_export_scalar_v5(x->'value','string') when 'need.price_rsd' then private.data_export_scalar_v5(x->'value','number') when 'need.schedule_kind' then private.data_export_scalar_v5(x->'value','string') when 'need.starts_at' then private.data_export_scalar_v5(x->'value','string') when 'need.ends_at' then private.data_export_scalar_v5(x->'value','string') when 'need.people_needed' then private.data_export_scalar_v5(x->'value','number') when 'need.required_skills' then private.data_export_array_v5(x->'value','string') when 'need.required_tools' then private.data_export_array_v5(x->'value','string') when 'need.required_vehicles' then private.data_export_array_v5(x->'value','string') when 'need.required_licenses' then private.data_export_array_v5(x->'value','string') when 'need.minimum_experience_years' then private.data_export_scalar_v5(x->'value','number') when 'need.verified_identity_required' then private.data_export_scalar_v5(x->'value','boolean') when 'need.task_country_code' then private.data_export_scalar_v5(x->'value','string') when 'need.task_geography' then jsonb_build_object('mode',private.data_export_scalar_v5((x->'value')->'mode','string'),'start',jsonb_build_object('label',private.data_export_scalar_v5((x->'value')->'start'->'label','string'),'city',private.data_export_scalar_v5((x->'value')->'start'->'city','string'),'area',private.data_export_scalar_v5((x->'value')->'start'->'area','string')),'end',jsonb_build_object('label',private.data_export_scalar_v5((x->'value')->'end'->'label','string'),'city',private.data_export_scalar_v5((x->'value')->'end'->'city','string'),'area',private.data_export_scalar_v5((x->'value')->'end'->'area','string')),'serviceArea',jsonb_build_object('label',private.data_export_scalar_v5((x->'value')->'serviceArea'->'label','string'),'city',private.data_export_scalar_v5((x->'value')->'serviceArea'->'city','string'),'area',private.data_export_scalar_v5((x->'value')->'serviceArea'->'area','string')),'waypoints',coalesce((select jsonb_agg(jsonb_build_object('label',private.data_export_scalar_v5(x->'label','string'),'city',private.data_export_scalar_v5(x->'city','string'),'area',private.data_export_scalar_v5(x->'area','string')) order by ordinal) from jsonb_array_elements(case when jsonb_typeof((x->'value')->'waypoints')='array' then (x->'value')->'waypoints' else '[]'::jsonb end) with ordinality as a(x,ordinal) where jsonb_typeof(x)='object'),'[]'::jsonb)) when 'need.critical_conditions' then private.data_export_array_v5(x->'value','string') when 'need.public_photo_paths' then private.data_export_array_v5(x->'value','string') when 'need.exact_address' then private.data_export_scalar_v5(x->'value','string') when 'need.access_notes' then private.data_export_scalar_v5(x->'value','string') when 'need.resolved_location' then jsonb_build_object('points',coalesce((select jsonb_agg(jsonb_build_object('slot',private.data_export_scalar_v5(x->'slot','string'),'address',private.data_export_scalar_v5(x->'address','string'),'accessNotes',private.data_export_scalar_v5(x->'accessNotes','string'),'latitudeE6',private.data_export_scalar_v5(x->'latitudeE6','number'),'longitudeE6',private.data_export_scalar_v5(x->'longitudeE6','number')) order by ordinal) from jsonb_array_elements(case when jsonb_typeof(x#>'{value,points}')='array' then x#>'{value,points}' else '[]'::jsonb end) with ordinality as a(x,ordinal) where jsonb_typeof(x)='object'),'[]'::jsonb)) else null end,'displayValue',private.data_export_scalar_v5(x->'displayValue','string'),'status',private.data_export_scalar_v5(x->'status','string')) order by x->>'key'),'[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(v)='array' then v else '[]'::jsonb end) a(x) where jsonb_typeof(x)='object' and x->>'key' in('need.title','need.description','need.category','need.price_mode','need.price_rsd','need.schedule_kind','need.starts_at','need.ends_at','need.people_needed','need.required_skills','need.required_tools','need.required_vehicles','need.required_licenses','need.minimum_experience_years','need.verified_identity_required','need.task_country_code','need.task_geography','need.critical_conditions','need.public_photo_paths','need.exact_address','need.access_notes','need.resolved_location') $function$;

CREATE OR REPLACE FUNCTION private.data_export_worker_areas_v5(v jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE item jsonb; area jsonb; result jsonb:='[]'::jsonb;
BEGIN
  IF jsonb_typeof(v) IS DISTINCT FROM 'array' THEN RETURN result; END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(v) LOOP
    IF jsonb_typeof(item) IS DISTINCT FROM 'object' THEN CONTINUE; END IF;
    SELECT coalesce(jsonb_object_agg(key,value),'{}'::jsonb) INTO area
      FROM jsonb_each(item)
      WHERE key=ANY(ARRAY['kind','countryCode','label','city','sourceRef','latitude','longitude','radiusKm']);
    BEGIN
      PERFORM private.validate_worker_areas_v1(jsonb_build_array(area));
    EXCEPTION WHEN invalid_parameter_value THEN
      -- Export follows the existing tolerant projection contract: omit only
      -- this invalid entry; do not repair its facts or reject the whole account.
      CONTINUE;
    END;
    result:=result||jsonb_build_array(area);
  END LOOP;
  -- This projects historical entries. It neither edits nor validates a new
  -- active profile set, so order and repeated valid entries remain unchanged.
  RETURN result;
END $function$;

CREATE OR REPLACE FUNCTION private.data_export_worker_candidate_v5(v jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select jsonb_build_object('displayName',private.data_export_scalar_v5(v->'displayName','string'),'bio',private.data_export_scalar_v5(v->'bio','string'),'skills',private.data_export_array_v5(v->'skills','string'),'tools',private.data_export_array_v5(v->'tools','string'),'licenses',private.data_export_array_v5(v->'licenses','string'),'vehicles',private.data_export_array_v5(v->'vehicles','string'),'teamCapacity',private.data_export_scalar_v5(v->'teamCapacity','number'),'workAreas',private.data_export_worker_areas_v5(v->'workAreas'),'location',jsonb_build_object('operatingCountryCode',private.data_export_scalar_v5(v#>'{location,operatingCountryCode}','string'),'city',private.data_export_scalar_v5(v#>'{location,city}','string'),'radiusKm',private.data_export_scalar_v5(v#>'{location,radiusKm}','number'),'approximatePosition',jsonb_build_object('latitude',private.data_export_scalar_v5(v#>'{location,approximatePosition,latitude}','number'),'longitude',private.data_export_scalar_v5(v#>'{location,approximatePosition,longitude}','number'))),'availability',jsonb_build_object('timezone',private.data_export_scalar_v5(v#>'{availability,timezone}','string'),'availableNow',private.data_export_scalar_v5(v#>'{availability,availableNow}','boolean'),'rules',coalesce((select jsonb_agg(jsonb_build_object('id',private.data_export_scalar_v5(x->'id','string'),'startTime',private.data_export_scalar_v5(x->'startTime','string'),'endTime',private.data_export_scalar_v5(x->'endTime','string'),'startsOn',private.data_export_scalar_v5(x->'startsOn','string'),'endsOn',private.data_export_scalar_v5(x->'endsOn','string'),'label',private.data_export_scalar_v5(x->'label','string'),'active',private.data_export_scalar_v5(x->'active','boolean'),'weekdays',private.data_export_array_v5(x->'weekdays','number')) order by ordinal) from jsonb_array_elements(case when jsonb_typeof(v#>'{availability,rules}')='array' then v#>'{availability,rules}' else '[]'::jsonb end) with ordinality as a(x,ordinal) where jsonb_typeof(x)='object'),'[]'::jsonb),'windows',coalesce((select jsonb_agg(jsonb_build_object('id',private.data_export_scalar_v5(x->'id','string'),'startsAt',private.data_export_scalar_v5(x->'startsAt','string'),'endsAt',private.data_export_scalar_v5(x->'endsAt','string'),'state',private.data_export_scalar_v5(x->'state','string'),'label',private.data_export_scalar_v5(x->'label','string')) order by ordinal) from jsonb_array_elements(case when jsonb_typeof(v#>'{availability,windows}')='array' then v#>'{availability,windows}' else '[]'::jsonb end) with ordinality as a(x,ordinal) where jsonb_typeof(x)='object'),'[]'::jsonb))) $function$;

CREATE OR REPLACE FUNCTION private.data_export_worker_provider_capacities_v1(v jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce(jsonb_agg(jsonb_build_object(
  'service',private.data_export_scalar_v5(x->'service','string'),
  'categoryId',private.data_export_scalar_v5(x->'categoryId','string'),
  'capacity',private.data_export_scalar_v5(x->'capacity','string'),
  'previousRevision',private.data_export_scalar_v5(x->'previousRevision','number')
 ) ORDER BY ord),'[]'::jsonb)
 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v)='array' THEN v ELSE '[]'::jsonb END) WITH ORDINALITY AS a(x,ord)
 WHERE jsonb_typeof(x)='object' AND x->>'capacity' IN ('PRIVATE','BUSINESS','UNKNOWN');
$function$;

CREATE OR REPLACE FUNCTION private.dispatch_candidates_v2(nid uuid, p_limit integer)
 RETURNS TABLE(pid uuid, uid uuid, detail jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; cats uuid[]; place_only boolean; lo uuid; c record; d jsonb; got integer := 0;
begin
  -- Dopuna 10 t.7-8 (owner): EVERY relevant worker of a publication, ON_SITE, REMOTE or both, with equal standing: no waves,
  -- no ceiling, no ranking by distance or score, no ON_SITE priority. The order is the stable profile id only, so a technical
  -- chunk is never a business group: the next chunk continues after the last worker this revision reached (keyset).
  -- A worker reached for ANY revision of this task is not reached again (one notification per publication, t.10).
  select * into n from public.needs where id = nid;
  if not found or p_limit is null or p_limit < 1 then return; end if;
  cats := private.need_service_path_categories_v1(n.id);
  -- Place-only task: the 300 km superset of the area rule (t.11 finding) plus every worker with saved areas or no point.
  -- A task with a REMOTE alternative or without a place is not limited by geography at all.
  place_only := n.execution_location_mode in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
    and n.approx_geog is not null and private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') is not true;
  select od.worker_profile_id into lo from public.opportunity_deliveries od
   where od.need_id = n.id and od.need_revision = n.revision order by od.worker_profile_id desc limit 1;
  for c in
    select p.id as pid, p.account_id as uid
      from public.app_profiles p
      left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
     where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
       and (lo is null or p.id > lo)
       and (cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m
            where m.worker_account_id = p.account_id and m.active and m.category_id = any(cats)))
       and (not place_only or pref.approximate_geog is null
            or extensions.ST_DWithin(pref.approximate_geog, n.approx_geog, 300000.0)
            or jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0)
       and not exists(select 1 from public.opportunity_deliveries od
            where od.worker_account_id = p.account_id and od.need_id = n.id)
     order by p.id
  loop
    if private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
      d := private.match_detail(n.id, c.pid);
      if coalesce((d->>'dispatchEligible')::boolean, false) then
        pid := c.pid; uid := c.uid; detail := d; return next;
        got := got + 1;
        exit when got >= p_limit;
      end if;
    end if;
  end loop;
end;
$function$;

CREATE OR REPLACE FUNCTION private.dispatch_cheap_candidate_admitted(nid uuid, pid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists (
    select 1
    from public.needs n
    join public.app_profiles p on p.id = pid
    left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
    where n.id = nid
      and p.kind = 'WORKER'
      and p.profile_status = 'ACTIVE'
      and coalesce(pref.proactive_notifications, true) = true
      -- R09: old tasks stay discoverable; only a publication after the
      -- worker's immutable notification clock is proactively announced.
      and p.worker_dispatch_eligible_since is not null
      and n.published_at > p.worker_dispatch_eligible_since
      -- Final withdrawal is account/task scoped, not publication revision scoped.
      and (select r.status from public.marketplace_responses r
          where r.need_id = n.id and r.worker_account_id = p.account_id and r.status <> 'DRAFT'
          order by r.created_at desc, r.id desc limit 1) is distinct from 'WITHDRAWN'
      -- F20: a committed active or accepted offer already expresses interest in this
      -- exact publication. Account identity (not a possibly replaced profile)
      -- owns the suppression; Discovery/manual application stay unchanged.
      and not exists (
        select 1 from public.marketplace_responses r
        where r.need_id = n.id
          and r.worker_account_id = p.account_id
          and r.submitted_against_need_revision = n.revision
          and r.response_kind = 'OFFER'
          and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
      -- MATCH-V1 (owner 2026-10-07): the ONE shared "Odgovara mi" rule: kind of work + area + time and the existing
      -- hard exceptions (own task, other world, identity, exclusions). Tools, vehicles, experience and the
      -- minimum fee are no longer conditions; licenses were retired by WPP01. The rule takes the ROW columns, never
      -- the bare parameters: a parameter-only call is a one-time filter that would run before the status filter above,
      -- for every draft or suspended profile the candidate loop visits.
      and private.worker_need_match_v1(n.id, p.id)
      and not exists (
        select 1 from public.opportunity_deliveries od
        where od.worker_account_id = p.account_id
          and od.need_id = n.id
          and od.need_revision = n.revision)
  );
$function$;

CREATE OR REPLACE PROCEDURE private.dispatch_drain_v1(IN p_batch integer DEFAULT 25, IN p_max_seconds integer DEFAULT 50)
 LANGUAGE plpgsql
AS $procedure$
declare started timestamptz := clock_timestamp(); res jsonb;
begin
  if not pg_catalog.pg_try_advisory_lock(pg_catalog.hashtextextended('uskoci:dispatch_drain',0)) then return; end if;
  loop
    res := private.dispatch_tick(p_batch, pg_catalog.clock_timestamp());
    commit;
    exit when coalesce((res->>'processed')::integer, 0) = 0
      or pg_catalog.clock_timestamp() - started > pg_catalog.make_interval(secs => p_max_seconds);
  end loop;
  perform pg_catalog.pg_advisory_unlock(pg_catalog.hashtextextended('uskoci:dispatch_drain',0));
end;
$procedure$;

CREATE OR REPLACE FUNCTION private.dispatch_next_wave(nid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; sw jsonb; valid_min integer; budget integer; used integer; lim integer;
  roundid uuid := gen_random_uuid(); roundno integer; inserted integer := 0; c record; d jsonb;
  valid_until timestamptz; selected integer; remaining integer; more boolean;
begin
  -- Dopuna 10 t.7-12 (owner): one publication reaches every relevant worker at once. A call sends one technical chunk (at most
  -- workerNotifyPerTransaction recipients: every notified recipient holds shared-lock-table entries until commit); a full chunk
  -- answers SENT and the task is due again at once; a short chunk finishes the publication (DISTRIBUTION_COMPLETE): later
  -- profile changes never re-notify about it (t.10, ZA MENE shows it). No waves, ceiling, response stop, daily cap or ranking.
  select * into n from public.needs where id = nid for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;
  -- t.8: filling the places during the distribution does not cut it short (ACTIVE continues); a withdrawn, expired, cancelled
  -- or closed search does.
  if n.status not in ('PUBLISHED','SELECTION','ACTIVE') then
    return jsonb_build_object('status','STOPPED','reason','NEED_NOT_OPEN','inserted',0);
  end if;
  if n.remaining_search_closed_at is not null then
    return jsonb_build_object('status','STOPPED','reason','REMAINING_SEARCH_CLOSED','inserted',0);
  end if;
  if not public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,clock_timestamp()) then
    return jsonb_build_object('status','STOPPED','reason','SEARCH_WINDOW_CLOSED','inserted',0);
  end if;
  if private.taxonomy_need_scope_admitted_v2(n.id,'ON_SITE') is not true
     and private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') is not true then
    return jsonb_build_object('status','STOPPED','reason','TAXONOMY_PENDING','inserted',0);
  end if;

  select value into sw from private.marketplace_config where key = 'match_v1_dispatch';
  begin
    valid_min := (sw->>'validMinutes')::integer;
    budget := (sw->>'workerNotifyPerTransaction')::integer;
  exception when others then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end;
  if valid_min is null or valid_min < 1 or valid_min > 10080 or budget is null or budget < 50 or budget > 1500 then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end if;
  used := coalesce(nullif(current_setting('uskoci.dispatch_notified', true), '')::integer, 0);
  if budget - used < 1 then
    return jsonb_build_object('status','SENT','inserted',0,'waiting',true,'deferred','TRANSACTION_NOTIFY_BUDGET',
      'deadlineAt',statement_timestamp(),'txNotifyBudget',budget);
  end if;
  lim := budget - used;

  select coalesce(sum(covered_slots),0) into selected from public.need_selections where need_id = nid and status = 'SELECTED';
  remaining := greatest(0, n.required_slots - selected);
  select coalesce(max(round_no),0)+1 into roundno from public.dispatch_rounds where need_id = nid and need_revision = n.revision;
  valid_until := statement_timestamp() + make_interval(mins => valid_min);
  insert into public.dispatch_rounds(id,need_id,need_revision,round_no,urgency,batch_size,
      target_responses,candidate_limit_used,budget_source,status,deadline_at)
    values (roundid,n.id,n.revision,roundno,'NORMAL',lim,1,lim,'FIXED','SENT',valid_until);

  for c in select * from private.dispatch_candidates_v2(n.id, lim) loop
    d := c.detail;
    insert into public.opportunity_deliveries(worker_account_id,worker_profile_id,need_id,
        need_revision,dispatch_round_id,match_score,score_components,reason_codes,status,expires_at)
      values (c.uid,c.pid,n.id,n.revision,roundid,(d->>'score')::numeric,
        coalesce(d->'scoreComponents','{}'::jsonb) || jsonb_build_object(
          'taskLocationMode', d->'taskLocationMode','matchingExecutionScopes',d->'matchingExecutionScopes'),
        array(select jsonb_array_elements_text(d->'reasonCodes')), 'READY', valid_until)
      on conflict do nothing;
    if found then
      inserted := inserted + 1;
      perform private.emit_event(
        p_recipient => c.uid, p_role => 'WORKER',
        p_event_type => 'OPPORTUNITY_AVAILABLE',
        p_entity_type => 'NEED', p_entity_id => n.id, p_entity_version => n.revision,
        p_title => 'Nova prilika koja može da Vam odgovara',
        p_body => left(n.title,140),
        p_dedupe_key => 'opp:'||n.id::text||':'||n.revision::text||':'||c.uid::text,
        p_urgency => 'NORMAL',
        p_payload => jsonb_build_object('needRevision',n.revision,'reasonCodes',d->'reasonCodes','remainingSlots',remaining),
        p_expires_at => valid_until);
    end if;
  end loop;
  perform set_config('uskoci.dispatch_notified', (used + inserted)::text, true);
  more := inserted >= lim;

  if inserted = 0 then
    update public.dispatch_rounds set status = 'STOPPED', stop_reason = 'NO_ELIGIBLE_CANDIDATES' where id = roundid;
  end if;
  if not more then
    -- The publication of this revision has reached everybody it was for. A separate STOPPED marker (never SENT, so expiry
    -- and closing never rewrite it) tells enqueue_dispatch that a later re-queue of this revision is not a new publication.
    insert into public.dispatch_rounds(need_id,need_revision,round_no,urgency,batch_size,target_responses,candidate_limit_used,
        budget_source,status,stop_reason,deadline_at)
      values (n.id,n.revision,roundno+1,'NORMAL',1,1,1,'FIXED','STOPPED','DISTRIBUTION_COMPLETE',statement_timestamp());
  end if;
  return jsonb_build_object(
    'status', case when more then 'SENT' else 'COMPLETE' end,
    'reason', case when more then null else 'DISTRIBUTION_COMPLETE' end,
    'round', roundno, 'inserted', inserted, 'chunkLimit', lim,
    'deadlineAt', case when more then statement_timestamp() else null end,
    'selectedSlots', selected, 'remainingSlots', remaining, 'validUntil', valid_until, 'authoritative', true);
end;
$function$;

CREATE OR REPLACE FUNCTION private.dispatch_tick(p_batch integer DEFAULT 25, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  claimed uuid[]; r record; candidate record; res jsonb;
  tick_started timestamptz := clock_timestamp(); tick_budget numeric := 40; deferred integer := 0;
  processed integer := 0; sent integer := 0; stopped integer := 0; failed integer := 0;
  reason text; next_at timestamptz;
begin
  if p_batch is null or p_batch < 1 or p_batch > 200 then p_batch := 25; end if;

  -- Dopuna 10 t.10-12: a profile change no longer re-queues earlier publications (ZA MENE shows them; no retroactive push).
  -- Ticks may run back to back (sub-minute cron): one tick at a time, a tick that finds another running ends at once.
  if not pg_try_advisory_xact_lock(hashtextextended('uskoci:dispatch_tick',0)) then
    return jsonb_build_object('status','BUSY','processed',0);
  end if;

  -- MATCH-V1: the time budget of this tick (private.marketplace_config 'match_v1_dispatch', tickBudgetSeconds, default 40 s). One wave
  -- to hundreds of workers takes seconds. After the budget this tick starts no further task: the claimed tasks it did not start are
  -- released and come first on the next tick, so one heavy minute can never run into the statement timeout, roll back and repeat
  -- forever. At least one task is always handled. A bad setting never stops the dispatch (default 40 s).
  begin
    select coalesce((value->>'tickBudgetSeconds')::numeric, 40) into tick_budget
      from private.marketplace_config where key = 'match_v1_dispatch';
  exception when others then
    tick_budget := 40;
  end;
  tick_budget := least(greatest(coalesce(tick_budget, 40), 0.001), 100);

  -- Claim each free Need and queue in a bounded successful-claim batch.
  -- locked_until je zastita od procesa koji padne usred obrade.
  -- Each attempt locks its Need before its queue. A skipped queue rolls back
  -- this small subtransaction, releasing that unsuccessful Need lock. Thus a
  -- queue-only holder cannot starve the next free item or accumulate held Needs.
  claimed := '{}'::uuid[];
  for candidate in
    select s.need_id from private.dispatch_schedule s
    where s.next_run_at <= p_at
      and (s.locked_until is null or s.locked_until < p_at)
    order by s.next_run_at, s.need_id
  loop
    begin
      perform 1 from public.needs n where n.id = candidate.need_id
        for update of n skip locked;
      if not found then continue; end if;
      perform 1 from private.dispatch_schedule s
        where s.need_id = candidate.need_id and s.next_run_at <= p_at
          and (s.locked_until is null or s.locked_until < p_at)
        for update of s skip locked;
      if not found then
        raise exception using errcode = 'UD108', message = 'DISPATCH_QUEUE_SKIPPED';
      end if;
      update private.dispatch_schedule s
        set locked_until = p_at + interval '2 minutes', updated_at = statement_timestamp()
        where s.need_id = candidate.need_id;
      claimed := array_append(claimed, candidate.need_id);
    exception when sqlstate 'UD108' then
      null;
    end;
    exit when cardinality(claimed) >= p_batch;
  end loop;

  for r in select unnest(claimed) as need_id loop
    if processed > 0 and clock_timestamp() - tick_started > make_interval(secs => tick_budget) then
      update private.dispatch_schedule set locked_until = null where need_id = r.need_id;
      deferred := deferred + 1;
      continue;
    end if;
    processed := processed + 1;
    begin
      res := private.dispatch_next_wave(r.need_id);
      reason := coalesce(res->>'reason', res->>'status');

      if (res->>'status') = 'SENT' then
        sent := sent + 1;
        -- A full technical chunk: the rest of the same publication is due at once (no business wait).
        next_at := coalesce((res->>'deadlineAt')::timestamptz, p_at);
        update private.dispatch_schedule
           set next_run_at = next_at, locked_until = null, attempts = 0,
               last_status = 'SENT', last_reason = null, updated_at = statement_timestamp()
         where need_id = r.need_id;

      elsif reason in ('DISTRIBUTION_COMPLETE','NEED_NOT_OPEN','REMAINING_SEARCH_CLOSED','SEARCH_WINDOW_CLOSED') then
        stopped := stopped + 1;
        delete from private.dispatch_schedule where need_id = r.need_id;

      else
        -- TAXONOMY_PENDING: the task is not yet bound to its service; it is checked again with a growing pause (up to 6 h).
        stopped := stopped + 1;
        update private.dispatch_schedule
           set attempts = attempts + 1,
               locked_until = null,
               next_run_at = p_at + make_interval(
                 mins => least(360, greatest(5, (2 ^ least(attempts, 9))::integer))),
               last_status = 'STOPPED', last_reason = reason,
               updated_at = statement_timestamp()
         where need_id = r.need_id;
      end if;

    exception when others then
      failed := failed + 1;
      update private.dispatch_schedule
         set attempts = attempts + 1, locked_until = null,
             next_run_at = p_at + interval '10 minutes',
             last_status = 'ERROR', last_reason = left(sqlerrm, 200),
             updated_at = statement_timestamp()
       where need_id = r.need_id;
    end;
  end loop;

  return jsonb_build_object('processed',processed,'sent',sent,'stopped',stopped,
                            'failed',failed,'batch',p_batch,'claimed',cardinality(claimed),
                            'deferred',deferred);
end;
$function$;

CREATE OR REPLACE FUNCTION private.edge_worker_tick_v5(p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_base text;
  v_key text;
  v_workers jsonb := '{}'::jsonb;
  w record;
begin
  -- Close provider tickets older than the 24h receipt window even when
  -- Expo transport is disabled. The previous expiration lived only inside
  -- rpc_claim_push_transport, which an inactive transport never reaches.
  -- No new sends, claims, provider calls or ticket replays are created here.
  UPDATE public.notification_push_attempts a
     SET transport_state='UNKNOWN', outcome='FATAL',
         error_code='RECEIPT_UNAVAILABLE', lease_id=NULL, lease_until=NULL
   WHERE a.transport_state='TICKET_PENDING'
     AND a.ticket_received_at IS NOT NULL
     AND a.ticket_received_at <= p_at - interval '24 hours'
     AND (a.lease_until IS NULL OR a.lease_until <= p_at);
  select s.decrypted_secret into v_base from vault.decrypted_secrets s where s.name = 'uskoci_edge_base_url';
  select s.decrypted_secret into v_key from vault.decrypted_secrets s where s.name = 'uskoci_edge_worker_key';
  -- Only a Supabase project address over HTTPS, or the disposable local stack's own gateway.
  if v_base is null or v_base !~ '^(https://[a-z0-9]{20}\.supabase\.co|http://supabase_kong_[a-z0-9_-]+:8000)$' then
    return jsonb_build_object('kind', 'NOT_CONFIGURED', 'missing', 'BASE_URL');
  end if;
  -- The shape of a server key, a legacy JWT or a secret key (the length is checked apart: a regular expression
  -- repetition count cannot exceed 255). The key itself is never returned or logged.
  if v_key is null or length(v_key) not between 16 and 4096 or v_key !~ '^[A-Za-z0-9._~-]+$' then
    return jsonb_build_object('kind', 'NOT_CONFIGURED', 'missing', 'WORKER_KEY');
  end if;
  -- One call a minute per worker, and only when it has work. Every worker finishes or gives up inside
  -- 55 seconds, so two calls to the same worker never overlap. "Has work" may be wider than what a worker
  -- would take, never narrower: a wasted call is harmless, a skipped one leaves the work where it is.
  for w in
    select * from (values
      ('PUSH', 'uskoci-push-transport', '{"action":"tick"}'::jsonb,
        exists (select 1 from public.notification_deliveries d
                 where d.channel = 'PUSH' and d.push_started_at is null
                   and d.state in ('CREATED', 'QUEUED', 'FAILED_RETRYABLE'))
        or exists (select 1 from public.notification_push_attempts a
                    where a.transport_state in ('PENDING', 'RETRYABLE', 'SEND_LEASED', 'SEND_STARTED',
                                                'TICKET_PENDING', 'RECEIPT_LEASED'))),
      ('DATA_EXPORT', 'uskoci-data-export-worker', '{"action":"tick"}'::jsonb,
        (private.data_export_policy_binding() is not null
          and exists (select 1 from public.data_export_requests r
                       where r.export_revoked_at is null and r.status in ('REQUESTED', 'PROCESSING')))
        or exists (select 1 from private.data_export_artifacts x where x.cleanup_not_before <= p_at)),
      ('ACCOUNT_CLOSURE', 'uskoci-account-closure-worker', '{"action":"maintenance","maxSteps":8}'::jsonb,
        private.closure_erasure_binding_v5() is not null
        and exists (select 1 from private.closure_executions_v5 e where e.state = 'EXECUTING'))
    ) x(worker, slug, body, has_work)
  loop
    if w.has_work then
      v_workers := v_workers || jsonb_build_object(w.worker, jsonb_build_object('requestId',
        net.http_post(
          url := v_base || '/functions/v1/' || w.slug,
          body := w.body,
          -- PKG-030a: on apikey. A secret key (sb_secret_) is not a JWT, so as a Bearer it never passes the gateway.
          headers := jsonb_build_object('Content-Type', 'application/json', 'apikey', v_key),
          timeout_milliseconds := 60000)));
    else
      v_workers := v_workers || jsonb_build_object(w.worker, 'IDLE');
    end if;
  end loop;
  return jsonb_build_object('kind', 'TICKED', 'workers', v_workers);
end
$function$;

CREATE OR REPLACE FUNCTION private.effective_radius_km(base_radius integer)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select greatest(1, least(1000, coalesce(base_radius, 15)))::numeric; $function$;

CREATE OR REPLACE FUNCTION private.emit_event(p_recipient uuid, p_role text, p_event_type text, p_entity_type text, p_entity_id uuid, p_entity_version integer, p_title text, p_body text, p_dedupe_key text, p_urgency text DEFAULT 'NORMAL'::text, p_payload jsonb DEFAULT '{}'::jsonb, p_expires_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_event_id uuid;
  v_prefs public.notification_preferences%rowtype;
  v_cat text := private.category_of_event(p_event_type);
  v_cat_on boolean;
  v_prio text := 'NORMAL';
  v_suppress text;
begin
  p_urgency := 'NORMAL';
  p_title := private.notification_copy_v5(p_title);
  p_body := private.notification_copy_v5(p_body);
  -- 1) durable event, idempotentno
  insert into public.user_activity_events
    (recipient_user_id, recipient_role, event_type, entity_type, entity_id,
     entity_version, urgency, payload, dedupe_key)
  values (p_recipient, p_role, p_event_type, p_entity_type, p_entity_id,
     p_entity_version, p_urgency, p_payload, p_dedupe_key)
  on conflict (dedupe_key) do nothing
  returning id into v_event_id;

  if v_event_id is null then
    return null;  -- vec emitovano; nista se ne duplira
  end if;

  -- 2) preference; ako red ne postoji, za IN_APP vaze podrazumevane vrednosti. PUSH odlucuje jedan pomocnik (WI-34).
  select * into v_prefs from public.notification_preferences
   where user_id = p_recipient and role_context = p_role;
  if not found then
    v_prefs.in_app_enabled := true;
    v_prefs.quiet_hours_enabled := false;
      v_prefs.opportunities_enabled := true; v_prefs.responses_enabled := true;
    v_prefs.dogovor_enabled := true; v_prefs.execution_enabled := true;
    v_prefs.recovery_enabled := true; v_prefs.account_enabled := true;
  end if;

  v_cat_on := case v_cat
    when 'opportunities' then v_prefs.opportunities_enabled
    when 'responses'     then v_prefs.responses_enabled
    when 'dogovor'       then v_prefs.dogovor_enabled
    when 'execution'     then v_prefs.execution_enabled
    when 'recovery'      then v_prefs.recovery_enabled
    else v_prefs.account_enabled end;

  -- 3) IN_APP
  insert into public.notification_deliveries
    (event_id, recipient_user_id, recipient_role, channel, priority, state,
     suppression_reason, title, body, dedupe_key, expires_at)
  values (v_event_id, p_recipient, p_role, 'IN_APP', v_prio,
     case when v_prefs.in_app_enabled and v_cat_on then 'CREATED' else 'SUPPRESSED' end,
     case when v_prefs.in_app_enabled and v_cat_on then null
          when not v_cat_on then 'CATEGORY_OFF' else 'IN_APP_OFF' end,
     p_title, p_body, p_dedupe_key || ':in_app', p_expires_at)
  on conflict (dedupe_key) do nothing;

  -- 4) PUSH — ista odluka kao provera pre slanja i prikaz podesavanja (WI-34): bez reda nema push-a
  v_suppress := private.push_preference_suppression_v1(p_recipient, p_role, p_event_type, statement_timestamp());

  insert into public.notification_deliveries
    (event_id, recipient_user_id, recipient_role, channel, priority, state,
     suppression_reason, title, body, dedupe_key, expires_at)
  values (v_event_id, p_recipient, p_role, 'PUSH', v_prio,
     case when v_suppress is null then 'CREATED' else 'SUPPRESSED' end,
     v_suppress, p_title, p_body, p_dedupe_key || ':push', p_expires_at)
  on conflict (dedupe_key) do nothing;

  return v_event_id;
end;
$function$;

CREATE OR REPLACE FUNCTION private.enqueue_dispatch(p_need_id uuid, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Dopuna 10 t.10: a publication is distributed once. When its revision already reached everybody (DISTRIBUTION_COMPLETE),
  -- a later re-queue (a cancelled Dogovor, a reopened search, a status change) is not a new publication and adds nothing.
  insert into private.dispatch_schedule (need_id, next_run_at)
  select p_need_id, p_at
   where not exists (select 1 from public.dispatch_rounds r join public.needs n on n.id = r.need_id and n.revision = r.need_revision
                      where r.need_id = p_need_id and r.stop_reason = 'DISTRIBUTION_COMPLETE')
  on conflict (need_id) do update
    set next_run_at = least(private.dispatch_schedule.next_run_at, excluded.next_run_at),
        updated_at = statement_timestamp();
$function$;

CREATE OR REPLACE FUNCTION private.enqueue_on_need_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.status in ('PUBLISHED','SELECTION') then
    if tg_op = 'INSERT'
       or old.status is distinct from new.status
       or old.revision is distinct from new.revision then
      perform private.enqueue_dispatch(new.id, statement_timestamp());
      -- Durable dispatch_schedule is serviced outside the publication transaction.
    end if;
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status and new.status <> 'ACTIVE' then
    -- Dopuna 10 t.8: places filled (ACTIVE) do not cut a running distribution short; leaving the open lifecycle does.
    delete from private.dispatch_schedule where need_id = new.id;
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.execute_retention_job(p_job_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare j private.retention_jobs;b jsonb;v jsonb;now_at timestamptz;code text;v_result jsonb;message_count integer:=0;account uuid;
begin
 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 select account_id into account from private.retention_jobs where id=p_job_id;if not found then raise exception 'RETENTION_JOB_NOT_FOUND';end if;
 -- Preserve immutable result replay; acquire the shared closure fence first.
 perform pg_advisory_xact_lock_shared(private.closure_account_key(account));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 select * into j from private.retention_jobs where id=p_job_id for update;
 if p_attempt_id is null or j.attempt_id<>p_attempt_id then raise exception 'RETENTION_ATTEMPT_STALE' using errcode='PT409';end if;
 if j.result is not null then return j.result||jsonb_build_object('idempotentReplay',true);end if;
 perform 1 from public.ai_conversations where id=j.conversation_id for update;
 now_at:=clock_timestamp();b:=private.retention_execution_binding();v:=private.retention_ai_candidate(j.conversation_id);
 code:=case when j.lease_until<=now_at then 'LEASE_EXPIRED'
   when exists(select 1 from private.retention_holds where account_id=j.account_id and active and (conversation_id is null or conversation_id=j.conversation_id)) then 'HELD'
   when b is null or b->>'sha256'<>j.policy_sha256 then 'POLICY_CHANGED'
   when not coalesce(private.retention_ai_source_ready(),false) or v is null or v->>'sha256'<>j.source_sha256 or j.due_at>now_at then 'SOURCE_CHANGED' else null end;
 if code is null then
   begin
     -- No network or Storage work: final hold check and complete deletion commit
     -- atomically under the account+parent locks. The candidate has no facts,
     -- proposals, draft receipts or links to Need/edit evidence.
     message_count:=(v->>'messageCount')::integer;
     delete from public.ai_conversations where id=j.conversation_id;
     if not found then raise exception 'RETENTION_SOURCE_DISAPPEARED';end if;
     v_result:=jsonb_build_object('jobId',j.id,'status','SUCCEEDED','deletedConversation',true,'deletedMessages',message_count,'idempotentReplay',false);
     update private.retention_jobs set status='SUCCEEDED',result=v_result,last_code=null,next_attempt_at=null,updated_at=clock_timestamp() where id=j.id;
     perform private.audit_marketplace(null,'RETENTION_DELETE_COMPLETED','SYSTEM',j.id,null,jsonb_build_object('dataset',j.dataset,'policyId',j.policy_id,'deletedMessages',message_count));
     return v_result;
   exception when others then
     -- Subtransaction rollback restores every deleted row before recording a
     -- bounded technical retry. Never expose exception text or private content.
     code:='EXECUTION_FAILED';
   end;
 end if;
 v_result:=jsonb_build_object('jobId',j.id,'status',case when code='EXECUTION_FAILED' then 'FAILED' else 'BLOCKED' end,
 'code',code,'deletedConversation',false,'deletedMessages',0,'idempotentReplay',false);
 update private.retention_jobs set status=case when code='EXECUTION_FAILED' then 'FAILED' else 'BLOCKED' end,last_code=code,result=v_result,
  next_attempt_at=case when attempt_number<5 then clock_timestamp()+interval '60 seconds' else null end,updated_at=clock_timestamp() where id=j.id;
 perform private.audit_marketplace(null,'RETENTION_DELETE_DEFERRED','SYSTEM',j.id,null,jsonb_build_object('code',code,'attempt',j.attempt_number));
 return v_result;
end $function$;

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
      and not public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,p_at)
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
       and not public.need_time_open_v1(x.schedule_kind,x.starts_at,x.ends_at,x.published_at,x.task_timezone,p_at)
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
      and not public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,p_at)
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

CREATE OR REPLACE FUNCTION private.finalize_task_replacement(p_candidate uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r jsonb; n public.needs;
begin
 r:=private.task_replacement_origin(p_candidate);
 if r is null then return;end if;
 select * into n from public.needs where id=p_candidate for update;
 if n.requester_account_id is distinct from auth.uid() or n.status<>'DRAFT' then
  raise exception 'TASK_REVIEW_COMMAND_MISMATCH' using errcode='42501';end if;
 perform private.assert_task_replacement_source((r->>'sourceNeedId')::uuid,(r->>'sourceRevision')::integer,r->>'sourceFingerprint');

 if private.task_replacement_material(p_candidate) = private.task_replacement_material((r->>'sourceNeedId')::uuid) then
  raise exception 'NO_MATERIAL_CHANGE' using errcode='P0001';end if;
 perform private.cancel_replaced_task((r->>'sourceNeedId')::uuid,(r->>'sourceRevision')::integer,'Objava zamenjena novom verzijom');
 -- Applicant consent is never transferred. Existing cancellation delivery/read
 -- routing stays valid and points to the original closed task.
end $function$;

CREATE OR REPLACE FUNCTION private.grant_counterparty_ok(p_agreement_id uuid, p_granter uuid, p_grantee uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists (
    select 1 from public.agreements a
    where a.id = p_agreement_id
      and p_granter <> p_grantee
      and ((a.requester_account_id = p_granter and a.worker_account_id = p_grantee)
        or (a.worker_account_id = p_granter and a.requester_account_id = p_grantee))
  );
$function$;

CREATE OR REPLACE FUNCTION private.grant_is_ownable(p_agreement_id uuid, p_channel text, p_granter uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists (
    select 1 from public.agreements a
    where a.id = p_agreement_id
      and case p_channel
        when 'EXACT_LOCATION' then a.requester_account_id = p_granter
        when 'PHONE' then p_granter in (a.requester_account_id, a.worker_account_id)
        else false
      end
  );
$function$;

CREATE OR REPLACE FUNCTION private.group_agreement_changed_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin perform private.group_sync_agreement_v5(new);return new;end $function$;

CREATE OR REPLACE FUNCTION private.group_can_send_v5(g private.group_conversations_v5, u uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select private.group_member_v5(g,u) and not private.closure_account_restricted(g.requester_account_id)
 and exists(select 1 from public.needs n where n.id=g.need_id and n.status not in('COMPLETED','CANCELLED','EXPIRED','ARCHIVED'))
 and (g.requester_account_id=u or (exists(select 1 from private.group_memberships_v5 m where m.group_id=g.id and m.account_id=u and m.ended_sequence is null)
 and not private.safety_pair_blocked(u,g.requester_account_id)));
$function$;

CREATE OR REPLACE FUNCTION private.group_member_v5(g private.group_conversations_v5, u uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select u is not null and not private.closure_account_restricted(u)
 and (g.requester_account_id=u or exists(select 1 from private.group_memberships_v5 m where m.group_id=g.id and m.account_id=u));
$function$;

CREATE OR REPLACE FUNCTION private.group_message_receipt_v5(m private.group_messages_v5, replayed boolean)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',m.sender_account_id,'groupId',m.group_id,'clientRequestId',m.client_request_id,
 'messageId',m.id,'sequence',m.sequence::text,'bodySha256',m.body_sha256,'createdAt',m.created_at,'idempotentReplay',replayed,'authoritative',true);
$function$;

CREATE OR REPLACE FUNCTION private.group_need_changed_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 -- Serialize terminal visibility with sends without adding a second Need writer.
 perform 1 from private.group_conversations_v5 where need_id=new.id for update;return new;
end $function$;

CREATE OR REPLACE FUNCTION private.group_sync_agreement_v5(a public.agreements)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare g private.group_conversations_v5;n public.needs;first_account_admission boolean;admitted uuid;r uuid;
begin
 select * into g from private.group_conversations_v5 where need_id=a.need_id for update;
 if not found then
  -- A single worker bringing several people still has the existing private
  -- Agreement. The shared conversation starts with two independently selected
  -- accounts. There is no earlier group history to grant retroactively.
  select * into n from public.needs where id=a.need_id;
  if (select count(distinct worker_account_id) from public.agreements where need_id=a.need_id and status<>'CANCELLED')<2 then return;end if;
  insert into private.group_conversations_v5(need_id,requester_account_id) values(n.id,n.requester_account_id)
   on conflict(need_id) do nothing;
  select * into g from private.group_conversations_v5 where need_id=a.need_id for update;
  insert into private.group_memberships_v5(group_id,agreement_id,account_id,profile_id,joined_sequence)
   select g.id,x.id,x.worker_account_id,x.worker_profile_id,g.sequence+1 from public.agreements x
   where x.need_id=a.need_id and x.status<>'CANCELLED' on conflict(agreement_id) do nothing;
 end if;
 if a.status='CANCELLED' then
  update private.group_memberships_v5 set ended_sequence=g.sequence,ended_at=clock_timestamp()
   where agreement_id=a.id and ended_sequence is null;
 else
  -- The group row serializes first admission with sends and all later admissions.
  -- A prior membership for ANY agreement consumes the one-time history grant.
  first_account_admission:=not exists(select 1 from private.group_memberships_v5
   where group_id=g.id and account_id=a.worker_account_id);
  insert into private.group_memberships_v5(group_id,agreement_id,account_id,profile_id,joined_sequence)
   values(g.id,a.id,a.worker_account_id,a.worker_profile_id,g.sequence+1)
   on conflict(agreement_id) do nothing returning agreement_id into admitted;
  if first_account_admission and admitted is not null then
   -- Same shared closure/safety barriers as group send; the exclusive barrier
   -- owners never take group/domain row locks. Recheck eligibility AFTER locks.
   -- Grant omissions are final even if the person is subsequently unblocked.
   for r in select a.worker_account_id
    union select g.requester_account_id
    union select sender_account_id from private.group_messages_v5 where group_id=g.id
    order by 1 loop
    perform pg_advisory_xact_lock_shared(private.closure_account_key(r));
    if r<>a.worker_account_id then
     perform pg_advisory_xact_lock_shared(private.safety_pair_key(a.worker_account_id,r));
    end if;
   end loop;
   if not private.closure_account_restricted(a.worker_account_id)
    and not private.closure_account_restricted(g.requester_account_id)
    and not private.safety_pair_blocked(a.worker_account_id,g.requester_account_id) then
    insert into private.group_message_visibility_v5(message_id,account_id,read_at)
    select m.id,a.worker_account_id,null from private.group_messages_v5 m
     where m.group_id=g.id and m.sequence<=g.sequence
      and not private.closure_account_restricted(m.sender_account_id)
      and (m.sender_account_id=a.worker_account_id
       or not private.safety_pair_blocked(a.worker_account_id,m.sender_account_id))
    on conflict(message_id,account_id) do nothing;
   end if;
  end if;
 end if;
end $function$;

CREATE OR REPLACE FUNCTION private.guard_ai_fact_schema()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_conversation_schema text;
  v_registry_type text;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  select fact_schema_version
    into v_conversation_schema
    from public.ai_conversations
   where id=new.conversation_id;

  if not found then
    raise exception 'AI_CONVERSATION_NOT_FOUND' using errcode='23503';
  end if;

  if v_conversation_schema is distinct from new.fact_schema_version then
    raise exception 'AI_FACT_SCHEMA_MISMATCH' using errcode='22023';
  end if;

  if new.fact_schema_version='NEED_FACT_V2' then
    select value_type into v_registry_type
      from private.need_fact_registry
     where fact_key=new.fact_key;
    if not found or v_registry_type is distinct from new.value_type then
      raise exception 'V2_FACT_REGISTRY_MISMATCH' using errcode='22023',detail=new.fact_key;
    end if;
    if coalesce(char_length(btrim(new.display_value)),0)<1 then
      raise exception 'V2_FACT_DISPLAY_REQUIRED' using errcode='22023',detail=new.fact_key;
    end if;
    perform private.validate_need_v2_fact(new.fact_key,new.fact_value);
    if new.fact_key='need.verified_identity_required' and new.fact_value='true'::jsonb
     and (tg_op='INSERT' or new.fact_key is distinct from old.fact_key or new.fact_value is distinct from old.fact_value
      or new.conversation_id is distinct from old.conversation_id or new.fact_schema_version is distinct from old.fact_schema_version)
     and (tg_op='INSERT' and new.source='SYSTEM_DERIVED' and new.status='CONFIRMED'
      and new.confirmed_by_user_id=new.account_id and new.confirmed_at is not null
      and exists(select 1 from public.ai_conversations c join public.needs n on n.id=c.bound_need_id
       where c.id=new.conversation_id and c.account_id=new.account_id and n.requester_account_id=c.account_id
        and n.id=new.subject_need_id and n.verified_identity_required and c.purpose='NEED_INTAKE'
        and c.fact_schema_version='NEED_FACT_V2' and c.status='OPEN')) is not true
    then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
  end if;

  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.guard_ai_fact_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_role text:=auth.role();
  v_only_subject_binding boolean;
  v_only_supersede_start boolean;
  v_only_supersede_link boolean;
  v_need_owner uuid;
  v_need_status text;
  v_conv_account uuid;
  v_conv_schema text;
  v_conv_status text;
  v_conv_bound_need uuid;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  -- This trigger guards UPDATE only.
  if tg_op<>'UPDATE' then return new; end if;

  -- ------------------------------------------------------------
  -- 1) RU-2 canonical DRAFT binding.
  -- Exactly one field may change: subject_need_id NULL -> one newly selected
  -- DRAFT Need owned by the same account. The V2 conversation must still be
  -- OPEN and unbound; rpc_save_need_draft_from_review binds the conversation
  -- only after every fact has passed this guard.
  -- ------------------------------------------------------------
  v_only_subject_binding:=
       old.fact_schema_version='NEED_FACT_V2'
   and new.fact_schema_version='NEED_FACT_V2'
   and old.subject_need_id is null
   and new.subject_need_id is not null
   and (to_jsonb(new)-'subject_need_id') is not distinct from (to_jsonb(old)-'subject_need_id');

  if v_only_subject_binding then
    if v_uid is null or new.account_id is distinct from v_uid then
      raise exception 'FACT_SUBJECT_BIND_REQUIRES_OWNER_COMMAND' using errcode='42501';
    end if;

    select n.requester_account_id,n.status
      into v_need_owner,v_need_status
      from public.needs n
     where n.id=new.subject_need_id;
    if not found
       or v_need_owner is distinct from new.account_id
       or v_need_status<>'DRAFT' then
      raise exception 'FACT_SUBJECT_BIND_TARGET_INVALID' using errcode='42501';
    end if;

    select c.account_id,c.fact_schema_version,c.status,c.bound_need_id
      into v_conv_account,v_conv_schema,v_conv_status,v_conv_bound_need
      from public.ai_conversations c
     where c.id=new.conversation_id;
    if not found
       or v_conv_account is distinct from new.account_id
       or v_conv_schema<>'NEED_FACT_V2'
       or v_conv_status<>'OPEN'
       or v_conv_bound_need is not null then
      raise exception 'FACT_SUBJECT_BIND_CONVERSATION_INVALID' using errcode='42501';
    end if;

    return new;
  end if;

  -- ------------------------------------------------------------
  -- 2) Supersession start.
  -- Old live fact becomes superseded. No content/provenance field may change.
  -- This is used both by owner typed correction and the service-only V2 writer.
  -- ------------------------------------------------------------
  v_only_supersede_start:=
       old.superseded_at is null
   and new.superseded_at is not null
   and new.superseded_by is not distinct from old.superseded_by
   and (to_jsonb(new)-'superseded_at'-'superseded_by')
       is not distinct from
       (to_jsonb(old)-'superseded_at'-'superseded_by');

  if v_only_supersede_start then
    if not (
      (v_uid is not null and new.account_id=v_uid)
      or v_role='service_role'
    ) then
      raise exception 'FACT_SUPERSEDE_REQUIRES_OWNER_OR_SERVICE' using errcode='42501';
    end if;
    return new;
  end if;

  -- ------------------------------------------------------------
  -- 3) Supersession link.
  -- After the replacement fact exists, the already-superseded row may receive
  -- only superseded_by, and that target must be the live replacement for the
  -- same account/conversation/key/schema.
  -- ------------------------------------------------------------
  v_only_supersede_link:=
       old.superseded_at is not null
   and new.superseded_at is not distinct from old.superseded_at
   and old.superseded_by is null
   and new.superseded_by is not null
   and (to_jsonb(new)-'superseded_by') is not distinct from (to_jsonb(old)-'superseded_by');

  if v_only_supersede_link then
    if not (
      (v_uid is not null and new.account_id=v_uid)
      or v_role='service_role'
    ) then
      raise exception 'FACT_SUPERSEDE_LINK_REQUIRES_OWNER_OR_SERVICE' using errcode='42501';
    end if;
    if not exists (
      select 1
        from public.ai_structured_facts r
       where r.id=new.superseded_by
         and r.account_id=new.account_id
         and r.conversation_id=new.conversation_id
         and r.fact_key=new.fact_key
         and r.fact_schema_version=new.fact_schema_version
         and r.superseded_at is null
    ) then
      raise exception 'FACT_SUPERSEDE_LINK_TARGET_INVALID' using errcode='42501';
    end if;
    return new;
  end if;

  -- ------------------------------------------------------------
  -- 4) Human confirmation. Existing semantics preserved: owner only, immutable
  -- fact content, one allowed status transition, confirmation metadata derived.
  -- ------------------------------------------------------------
  if new.account_id is distinct from v_uid then
    raise exception 'FACT_NOT_OWNED_BY_CALLER' using errcode='42501';
  end if;

  if new.fact_key is distinct from old.fact_key then raise exception 'FACT_KEY_IMMUTABLE' using errcode='42501'; end if;
  if new.fact_value is distinct from old.fact_value then raise exception 'FACT_VALUE_IMMUTABLE' using errcode='42501'; end if;
  if new.source is distinct from old.source then raise exception 'FACT_SOURCE_IMMUTABLE' using errcode='42501'; end if;
  if new.evidence_excerpt is distinct from old.evidence_excerpt then raise exception 'FACT_EVIDENCE_IMMUTABLE' using errcode='42501'; end if;
  if new.scope is distinct from old.scope then raise exception 'FACT_SCOPE_IMMUTABLE' using errcode='42501'; end if;
  if new.confidence is distinct from old.confidence then raise exception 'FACT_CONFIDENCE_IMMUTABLE' using errcode='42501'; end if;
  if new.conversation_id is distinct from old.conversation_id then raise exception 'FACT_CONVERSATION_IMMUTABLE' using errcode='42501'; end if;
  if new.subject_need_id is distinct from old.subject_need_id then raise exception 'FACT_SUBJECT_IMMUTABLE' using errcode='42501'; end if;
  if new.fact_schema_version is distinct from old.fact_schema_version then raise exception 'FACT_SCHEMA_IMMUTABLE' using errcode='42501'; end if;
  if new.value_type is distinct from old.value_type then raise exception 'FACT_VALUE_TYPE_IMMUTABLE' using errcode='42501'; end if;
  if new.display_value is distinct from old.display_value then raise exception 'FACT_DISPLAY_IMMUTABLE' using errcode='42501'; end if;
  if new.superseded_at is distinct from old.superseded_at
     or new.superseded_by is distinct from old.superseded_by then
    raise exception 'FACT_SUPERSESSION_REQUIRES_CANONICAL_PATH' using errcode='42501';
  end if;

  if new.status is distinct from old.status then
    if not (old.status in ('NEEDS_CONFIRMATION','INFERRED','UNKNOWN') and new.status='CONFIRMED') then
      raise exception 'INVALID_FACT_STATUS_TRANSITION'
        using errcode='22023',detail=old.status||' -> '||new.status;
    end if;
    new.confirmed_by_user_id:=v_uid;
    new.confirmed_at:=statement_timestamp();
  elsif new.confirmed_at is distinct from old.confirmed_at
     or new.confirmed_by_user_id is distinct from old.confirmed_by_user_id then
    raise exception 'CONFIRMED_METADATA_REQUIRES_STATUS_TRANSITION' using errcode='42501';
  end if;

  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.guard_ai_proposal_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid := auth.uid();
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  -- Internal RPCs bypass all checks
  if current_setting('uskoci.ai_mutation', true) is not null then
    return new;
  end if;

  -- Ownership check
  if new.account_id is distinct from uid then
    raise exception using errcode='42501', message='PROPOSAL_NOT_OWNED_BY_CALLER';
  end if;

  -- Immutable content fields
  if new.action_kind is distinct from old.action_kind then
    raise exception using errcode='42501', message='PROPOSAL_ACTION_KIND_IMMUTABLE';
  end if;
  if new.payload is distinct from old.payload then
    raise exception using errcode='42501', message='PROPOSAL_PAYLOAD_IMMUTABLE';
  end if;
  if new.conversation_id is distinct from old.conversation_id then
    raise exception using errcode='42501', message='PROPOSAL_CONVERSATION_IMMUTABLE';
  end if;

  -- Status transition enforcement
  if new.status is distinct from old.status then
    if not (
      (old.status = 'PROPOSED' and new.status in ('CONFIRMED','REJECTED'))
    ) then
      raise exception using errcode='22023',
        message='INVALID_PROPOSAL_STATUS_TRANSITION',
        detail = old.status || ' -> ' || new.status;
    end if;

    -- Server-derive decision timestamp
    new.decided_at := statement_timestamp();
  end if;

  -- Reject fabrication: cannot set decided_at without transitioning status
  if new.status = old.status then
    if new.decided_at is distinct from old.decided_at then
      raise exception using errcode='42501',
        message='DECIDED_AT_REQUIRES_STATUS_TRANSITION';
    end if;
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_availability_timezone()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  select * into p from public.app_profiles where id=new.worker_profile_id for update;
  if not found or p.kind<>'WORKER' or p.account_id<>new.worker_account_id then
    raise exception 'WORKER_PROFILE_REQUIRED' using errcode='42501';
  end if;
  if not private.availability_timezone_valid(new.timezone) then
    raise exception 'AVAILABILITY_TIMEZONE_INVALID' using errcode='22023';
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_closed_remaining_search_delivery()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.status in ('READY','SEEN')
     and exists (
       select 1 from public.needs n
        where n.id = new.need_id
          and n.remaining_search_closed_at is not null
     ) then
    raise exception 'NEED_REMAINING_SEARCH_CLOSED' using errcode='P0001';
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_closed_remaining_search_response()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_closed timestamptz;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.status not in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED') then
    return new;
  end if;

  if tg_op = 'UPDATE'
     and new.status is not distinct from old.status
     and new.submitted_against_need_revision is not distinct from old.submitted_against_need_revision
     and new.current_version is not distinct from old.current_version then
    return new;
  end if;

  select n.remaining_search_closed_at into v_closed
    from public.needs n
   where n.id = new.need_id;

  if v_closed is not null then
    raise exception 'NEED_REMAINING_SEARCH_CLOSED' using errcode='P0001';
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_media_evidence_asset_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 perform pg_advisory_xact_lock(private.media_evidence_key_v5(old.account_id));
 if (exists(select 1 from private.media_evidence_refs_v5 where asset_id=old.id)
 or exists(select 1 from private.media_evidence_gaps_v5 where account_id=old.account_id)
 or exists(select 1 from private.agreement_media_snapshots_v5 where account_id=old.account_id and state='UNRESOLVED')) and
 (tg_op='DELETE' or (new.id,new.account_id,new.scope,new.conversation_id,new.profile_id) is distinct from (old.id,old.account_id,old.scope,old.conversation_id,old.profile_id)
 or (old.storage_path is not null and (new.storage_path,new.sanitized_sha256,new.width,new.height,new.byte_size) is distinct from (old.storage_path,old.sanitized_sha256,old.width,old.height,old.byte_size))
 or (old.state='READY' and new.state is distinct from old.state))
 then raise exception 'MEDIA_EVIDENCE_IMMUTABLE' using errcode='55000';end if;
 return case when tg_op='DELETE' then old else new end;
end $function$;

CREATE OR REPLACE FUNCTION private.guard_media_evidence_storage_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ declare own uuid;protected boolean;begin
 if old.bucket_id<>'profile-media' then return case when tg_op='DELETE' then old else new end;end if;
 if split_part(old.name,'/',1)~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' then own:=split_part(old.name,'/',1)::uuid;end if;
 if own is null then return case when tg_op='DELETE' then old else new end;end if;
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(own));
 select exists(select 1 from private.owned_media_assets m join private.media_evidence_refs_v5 r on r.asset_id=m.id and r.account_id=m.account_id where m.account_id=own and m.storage_path=old.name)
 or exists(select 1 from private.agreement_media_snapshots_v5 where account_id=own and state='UNRESOLVED')
 or exists(select 1 from private.media_evidence_gaps_v5 where account_id=own)
 or exists(select 1 from private.retention_holds h where h.account_id=own and h.active and (h.conversation_id is null or exists(select 1 from private.owned_media_assets m where m.account_id=own and m.storage_path=old.name and m.conversation_id=h.conversation_id))) into protected;
 if protected and (tg_op='DELETE' or (to_jsonb(new)-array['last_accessed_at']) is distinct from (to_jsonb(old)-array['last_accessed_at']))
 then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return case when tg_op='DELETE' then old else new end;
end $function$;

CREATE OR REPLACE FUNCTION private.guard_need_edit_base_marker()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if tg_op='UPDATE' then
    if new.need_edit_base_fingerprint is distinct from old.need_edit_base_fingerprint
       or (old.need_edit_base_fingerprint is not null and (
         new.bound_need_id is distinct from old.bound_need_id or new.account_id is distinct from old.account_id
         or new.purpose is distinct from old.purpose or new.fact_schema_version is distinct from old.fact_schema_version)) then
      raise exception 'EDIT_BASE_CONTEXT_SERVER_OWNED' using errcode='42501';
    end if;
    return new;
  end if;
  if new.need_edit_base_fingerprint is not null then raise exception 'EDIT_BASE_CONTEXT_SERVER_OWNED' using errcode='42501'; end if;
  if new.bound_need_id is not null and new.purpose='NEED_INTAKE' and new.fact_schema_version='NEED_FACT_V2' then
    select * into n from public.needs where id=new.bound_need_id for update;
    if found and n.status in('DRAFT','PUBLISHED','SELECTION') then
      if auth.uid() is null or n.requester_account_id is distinct from auth.uid() or new.account_id is distinct from auth.uid()
         or new.status<>'OPEN' then raise exception 'EDIT_BASE_CONTEXT_SERVER_OWNED' using errcode='42501'; end if;
      perform 1 from public.need_geography where need_id=n.id for share;
      perform 1 from public.need_sensitive where need_id=n.id for share;
      perform 1 from public.need_requirement_details where need_id=n.id for share;
      new.need_edit_base_fingerprint:=private.need_edit_base_marker(n.id);
    end if;
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_need_resolved_location_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if (tg_op='INSERT' and new.resolved_location is not null) or (tg_op='UPDATE' and new.resolved_location is distinct from old.resolved_location) then
    select * into n from public.needs where id=new.need_id;
    if auth.uid() is null or n.requester_account_id is distinct from auth.uid() or n.status is distinct from 'DRAFT'
      or exists(select 1 from public.agreements where need_id=new.need_id) or exists(select 1 from public.need_selections where need_id=new.need_id) then
      raise exception 'LOCATION_REVIEW_NOT_EDITABLE' using errcode='42501'; end if;
  end if;
  return new;
end;
$function$;

INSERT INTO uskoci_lab.replay_progress(stage,source_sha256) VALUES (1,'d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d');

COMMIT;
