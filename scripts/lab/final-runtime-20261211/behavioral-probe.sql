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
