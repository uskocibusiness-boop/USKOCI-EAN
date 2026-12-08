-- AI-13.5 SOURCE ONLY. Only reversible before ANY kind backfill or caller integration.
BEGIN;
DO $ai13_source_only$ BEGIN RAISE EXCEPTION 'AI13_SOURCE_ONLY_INTEGRAL_REVIEW_REQUIRED'; END; $ai13_source_only$;
DO $rollback$ BEGIN
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE node_kind IS NOT NULL) THEN
  RAISE EXCEPTION 'AI13_ROLLBACK_REQUIRES_DATA_RESTORE'; END IF;
END $rollback$;
DROP FUNCTION private.taxonomy_scope_fit_v2(uuid,uuid,text) RESTRICT;
DROP FUNCTION private.taxonomy_need_scope_admitted_v2(uuid,text) RESTRICT;
DROP FUNCTION private.taxonomy_need_mixed_declared_v2(uuid) RESTRICT;
DROP FUNCTION private.taxonomy_commit_signed_capture_v2(uuid,uuid,text,uuid) RESTRICT;
DROP FUNCTION private.taxonomy_need_review_facts_v2(jsonb) RESTRICT;
DROP FUNCTION private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid) RESTRICT;
DROP FUNCTION private.taxonomy_validate_capture_v2(jsonb,text,jsonb) RESTRICT;
DROP FUNCTION private.taxonomy_lock_bound_catalog_v2(bigint,text) RESTRICT;
DROP FUNCTION private.taxonomy_review_scope_witness_v2(uuid,text) RESTRICT;
DROP FUNCTION private.taxonomy_service_ancestors_v2(uuid,text) RESTRICT;
DROP FUNCTION private.taxonomy_service_path_witness_v2(uuid,text) RESTRICT;
DROP FUNCTION private.taxonomy_catalog_snapshot_v2() RESTRICT;
DROP INDEX private.taxonomy_established_parent_v2_idx;
DROP INDEX private.taxonomy_established_root_v2_idx;
ALTER TABLE private.work_taxonomy_categories DROP CONSTRAINT taxonomy_node_kind_v2_check;
ALTER TABLE private.work_taxonomy_categories DROP COLUMN node_kind RESTRICT;
COMMIT;
