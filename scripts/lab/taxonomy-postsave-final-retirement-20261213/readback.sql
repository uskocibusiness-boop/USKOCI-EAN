-- Read-only current LAB proof after ledger 20261213141036. No secrets or user rows.
SELECT jsonb_build_object(
  'observedAt', now(),
  'projectMarker', (SELECT jsonb_agg(jsonb_build_object(
    'projectRef', project_ref, 'purpose', purpose)) FROM uskoci_lab.environment_marker),
  'schemaDigest', private.closure_schema_digest_v5_139(),
  'sourceDigest', private.closure_source_digest_v5(),
  'erasureDigest', private.closure_erasure_program_digest_v5(),
  'exportProjectionSha', private.data_export_projection_sha_v5(),
  'closureBinding', private.closure_binding_v5(),
  'erasureBinding', private.closure_erasure_binding_v5(),
  'exportBinding', private.data_export_policy_binding(),
  'retentionBinding', private.retention_execution_binding(),
  'retentionAiSourceReady', private.retention_ai_source_ready(),
  'policySets', (SELECT count(*) FROM private.retention_policy_sets),
  'policyRules', (SELECT count(*) FROM private.retention_policy_rules),
  'legalDocuments', (SELECT count(*) FROM private.legal_document_versions),
  'v2RootCount', (SELECT count(*) FROM private.work_taxonomy_categories
    WHERE state='ESTABLISHED' AND node_kind='ROOT'),
  'retiredRelations', (SELECT jsonb_object_agg(x,to_regclass(x) IS NULL)
    FROM unnest(ARRAY['private.work_taxonomy_binding_control_v1',
      'private.work_taxonomy_review_outbox_control_v1',
      'private.work_taxonomy_review_outbox_v1']) x),
  'retiredFunctions', (SELECT jsonb_object_agg(x,to_regprocedure(x) IS NULL)
    FROM unnest(ARRAY['private.taxonomy_queue_review_after_save_v1()',
      'public.rpc_taxonomy_bind_ready_reviews_service(integer)',
      'public.rpc_taxonomy_claim_reviewed_batches_service(integer)',
      'public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)',
      'public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)']) x),
  'taxonomyCronCount', (SELECT count(*) FROM cron.job
    WHERE jobname ILIKE '%taxonomy%' OR command ILIKE '%taxonomy%'),
  'retiredFunctionReferences', (SELECT count(*) FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN('private','public')
      AND p.prosrc ~* 'work_taxonomy_review_outbox(_control)?_v1|work_taxonomy_binding_control_v1|taxonomy_queue_review_after_save_v1|rpc_taxonomy_(bind_ready_reviews|claim_reviewed_batches|finalize_reviewed_batch|reconcile_reviewed_outbox)_service'),
  'taxonomyExportOutboxRows', (SELECT count(*)
    FROM jsonb_array_elements(private.closure_taxonomy_export_catalog_v1()) x
    WHERE x::text LIKE '%work_taxonomy_review_outbox_v1%'
      OR x->>'key' = 'taxonomyQueue'),
  'taxonomyInventoryCount', jsonb_array_length(private.closure_taxonomy_inventory_v1()),
  'closureSourceRows', (SELECT count(*) FROM private.closure_source_v5),
  'closureErasureSourceRows', (SELECT count(*) FROM private.closure_erasure_source_v5)
) AS readback;
