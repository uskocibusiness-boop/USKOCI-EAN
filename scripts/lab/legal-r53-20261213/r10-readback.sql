-- Read separately before/after LAB publication; no R10 activation or writes.
BEGIN TRANSACTION READ ONLY;
SET LOCAL statement_timeout = '30s';
SET LOCAL search_path = pg_catalog;
DO $r53_r10_target$
BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
     OR (SELECT count(*) FROM uskoci_lab.environment_marker) <> 1
     OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
         AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
    RAISE EXCEPTION 'LEGAL_R53_WRONG_LAB';
  END IF;
END;
$r53_r10_target$;
SELECT jsonb_build_object(
  'scope', 'R53_LEGAL_PUBLICATION_R10_SEPARATION',
  'observedAt', clock_timestamp(),
  'closureBinding', private.closure_binding_v5(),
  'erasureBinding', private.closure_erasure_binding_v5(),
  'exportBinding', private.data_export_policy_binding(),
  'retentionBinding', private.retention_execution_binding(),
  'retentionSourceReady', private.retention_ai_source_ready(),
  'closureSourceRows', (SELECT count(*) FROM private.closure_source_v5),
  'erasureSourceRows', (SELECT count(*) FROM private.closure_erasure_source_v5),
  'retentionPolicyRows', (SELECT count(*) FROM private.retention_policy_sets),
  'processorMapRows', (SELECT count(*) FROM private.processor_map_sets),
  'activeLegalDocuments', (SELECT count(*) FROM private.legal_document_versions WHERE is_active),
  'mutationPerformed', false
) AS result;
ROLLBACK;
