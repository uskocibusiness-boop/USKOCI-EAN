-- Restore only the five indexes dropped by SQL-002; never replace their UNIQUE/PK counterparts.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE duplicate_index_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
 private.closure_erasure_program_digest_v5() erasure_digest,
 private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$
BEGIN
 IF to_regclass('private.dispatch_original_profile_order_v1') IS NOT NULL
  OR to_regclass('private.processor_map_entries_map_idx') IS NOT NULL
  OR to_regclass('private.retention_policy_rules_policy_idx') IS NOT NULL
  OR to_regclass('private.work_taxonomy_service_scopes_lookup') IS NOT NULL
  OR to_regclass('public.idx_app_profiles_account_kind') IS NOT NULL
  OR to_regclass('private.dispatch_publication_members_v1_need_id_worker_profile_id_key') IS NULL
  OR to_regclass('private.processor_entry_provider_uq') IS NULL
  OR to_regclass('private.retention_rule_class_uq') IS NULL
  OR to_regclass('private.work_taxonomy_service_scopes_pkey') IS NULL
  OR to_regclass('public.app_profiles_account_id_kind_key') IS NULL
 THEN RAISE EXCEPTION 'DUPLICATE_INDEX_ROLLBACK_PREFLIGHT_FAILED'; END IF;
END $preflight$;
CREATE INDEX dispatch_original_profile_order_v1 ON private.dispatch_publication_members_v1 USING btree (need_id, worker_profile_id);
CREATE INDEX processor_map_entries_map_idx ON private.processor_map_entries USING btree (map_id, provider_code);
CREATE INDEX retention_policy_rules_policy_idx ON private.retention_policy_rules USING btree (policy_id, data_class);
CREATE INDEX work_taxonomy_service_scopes_lookup ON private.work_taxonomy_service_scopes USING btree (category_id, normalized_scope);
CREATE INDEX idx_app_profiles_account_kind ON public.app_profiles USING btree (account_id, kind);
DO $postflight$
BEGIN
 IF EXISTS (SELECT 1 FROM duplicate_index_r10_before b
    WHERE b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
      OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
      OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139())
 THEN RAISE EXCEPTION 'DUPLICATE_INDEX_ROLLBACK_R10_CHANGED'; END IF;
END $postflight$;
SELECT jsonb_build_object('status','DUPLICATE_INDEX_ROLLBACK_PASS');
COMMIT;
