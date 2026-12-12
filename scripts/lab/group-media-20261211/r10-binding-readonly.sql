-- Run only against the confirmed LAB project fvyqqudqvizjrxaflhex.
-- This is a read-only qualification preflight, not a binding installer.
-- The Supabase connection/project ref must be verified outside this SQL session.
select jsonb_build_object(
  'database', current_database(),
  'groupMedia', to_regclass('private.group_media_uploads_v5') is not null,
  'retiredPhoto', to_regclass('private.group_photo_uploads_v5') is not null,
  'closureBinding', private.closure_binding_v5(),
  'erasureBinding', private.closure_erasure_binding_v5(),
  'exportBinding', private.data_export_policy_binding(),
  'retentionBinding', private.retention_execution_binding(),
  'retentionAiSourceReady', private.retention_ai_source_ready(),
  'closureSourceDigest', private.closure_source_digest_v5(),
  'erasureProgramDigest', private.closure_erasure_program_digest_v5(),
  'exportProjectionSha', private.data_export_projection_sha_v5(),
  'ownGroupMedia', (
    select count(*)
    from jsonb_array_elements(private.data_export_dataset_catalog()) x
    where x->>'key' = 'ownGroupMedia'
  ),
  'policySets', (select count(*) from private.retention_policy_sets),
  'policyRules', (select count(*) from private.retention_policy_rules),
  'legalDocuments', (select count(*) from private.legal_document_versions)
) as preflight;
