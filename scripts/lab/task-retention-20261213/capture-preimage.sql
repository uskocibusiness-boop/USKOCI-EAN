-- Read-only, after the parent has confirmed SQL006 -> WI70 on this LAB.
BEGIN READ ONLY;
SET LOCAL search_path=pg_catalog;
SET LOCAL statement_timeout='30s';
SELECT jsonb_build_object(
 'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),
 'capturedAt',clock_timestamp(),
 'routineCount',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('private','public','rls_private') AND NOT EXISTS
  (SELECT 1 FROM pg_depend d WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e')),
 'retentionAiSourceReady',private.retention_ai_source_ready(),
 'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL
  AND private.closure_erasure_binding_v5() IS NULL AND private.closure_binding_v5() IS NULL,
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'sourceDigest',private.closure_source_digest_v5(),
 'erasureDigest',private.closure_erasure_program_digest_v5());
COMMIT;
