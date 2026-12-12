-- SQL-002: retire only exact, non-constraint duplicates of enforced UNIQUE/PK indexes.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE duplicate_index_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
 private.closure_erasure_program_digest_v5() erasure_digest,
 private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$
DECLARE v_count integer;
BEGIN
 WITH pairs(schema_name,table_name,drop_name,keep_name) AS (VALUES
  ('private','dispatch_publication_members_v1','dispatch_original_profile_order_v1','dispatch_publication_members_v1_need_id_worker_profile_id_key'),
  ('private','processor_map_entries','processor_map_entries_map_idx','processor_entry_provider_uq'),
  ('private','retention_policy_rules','retention_policy_rules_policy_idx','retention_rule_class_uq'),
  ('private','work_taxonomy_service_scopes','work_taxonomy_service_scopes_lookup','work_taxonomy_service_scopes_pkey'),
  ('public','app_profiles','idx_app_profiles_account_kind','app_profiles_account_id_kind_key')
 )
 SELECT count(*) INTO v_count FROM pairs p
 JOIN pg_namespace n ON n.nspname=p.schema_name
 JOIN pg_class t ON t.relnamespace=n.oid AND t.relname=p.table_name
 JOIN pg_class d ON d.relnamespace=n.oid AND d.relname=p.drop_name
 JOIN pg_class k ON k.relnamespace=n.oid AND k.relname=p.keep_name
 JOIN pg_index di ON di.indexrelid=d.oid AND di.indrelid=t.oid
 JOIN pg_index ki ON ki.indexrelid=k.oid AND ki.indrelid=t.oid
 WHERE d.relam=k.relam AND d.relam=(SELECT oid FROM pg_am WHERE amname='btree')
  AND di.indisvalid AND di.indisready AND NOT di.indisunique AND NOT di.indisprimary
  AND ki.indisvalid AND ki.indisready AND ki.indisunique
  AND di.indkey=ki.indkey AND di.indclass=ki.indclass
  AND di.indcollation=ki.indcollation AND di.indoption=ki.indoption
  AND di.indnkeyatts=ki.indnkeyatts AND di.indnatts=ki.indnatts
  AND di.indexprs IS NOT DISTINCT FROM ki.indexprs
  AND di.indpred IS NOT DISTINCT FROM ki.indpred
  AND NOT EXISTS (SELECT 1 FROM pg_constraint c WHERE c.conindid=d.oid)
  AND EXISTS (SELECT 1 FROM pg_constraint c WHERE c.conindid=k.oid);
 IF v_count<>5 THEN RAISE EXCEPTION 'DUPLICATE_INDEX_PREFLIGHT_FAILED: %',v_count; END IF;
END $preflight$;
DROP INDEX private.dispatch_original_profile_order_v1;
DROP INDEX private.processor_map_entries_map_idx;
DROP INDEX private.retention_policy_rules_policy_idx;
DROP INDEX private.work_taxonomy_service_scopes_lookup;
DROP INDEX public.idx_app_profiles_account_kind;
DO $postflight$
BEGIN
 IF to_regclass('private.dispatch_original_profile_order_v1') IS NOT NULL
  OR to_regclass('private.processor_map_entries_map_idx') IS NOT NULL
  OR to_regclass('private.retention_policy_rules_policy_idx') IS NOT NULL
  OR to_regclass('private.work_taxonomy_service_scopes_lookup') IS NOT NULL
  OR to_regclass('public.idx_app_profiles_account_kind') IS NOT NULL
  OR EXISTS (SELECT 1 FROM duplicate_index_r10_before b
    WHERE b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
      OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
      OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139())
 THEN RAISE EXCEPTION 'DUPLICATE_INDEX_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
SELECT jsonb_build_object('status','DUPLICATE_INDEX_RETIREMENT_PASS',
 'sourceDigest',private.closure_source_digest_v5(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139());
COMMIT;
