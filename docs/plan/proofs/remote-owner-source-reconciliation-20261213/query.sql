-- One small read-only reconciliation snapshot after remote owner-source advance.
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL statement_timeout='30s';
SET LOCAL lock_timeout='3s';
SET LOCAL search_path=pg_catalog;
DO $identity$
BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'WRONG_ISOLATED_LAB'; END IF;
END $identity$;
SELECT jsonb_build_object(
 'scope','REMOTE_OWNER_SOURCE_RECONCILIATION_SMALL_READ_ONLY',
 'observedAt',clock_timestamp(),
 'transactionReadOnly',current_setting('transaction_read_only'),
 'transactionIsolation',current_setting('transaction_isolation'),
 'databaseUser',current_user,'databaseName',current_database(),
 'postgresMajor',current_setting('server_version_num')::integer/10000,
 'environmentMarkers',(SELECT jsonb_agg(jsonb_build_object('projectRef',project_ref,'purpose',purpose) ORDER BY project_ref) FROM uskoci_lab.environment_marker),
 'applicationRoutines',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN('public','private','rls_private')),
 'applicationRelations',(SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m','f','S','c')),
 'legacyWrappers',(SELECT jsonb_agg(jsonb_build_object('name',p.proname,'bodyMd5',md5(p.prosrc),'definitionMd5',md5(pg_get_functiondef(p.oid))) ORDER BY p.proname) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname IN('rpc_submit_response','rpc_submit_response_with_capacity_v1','rpc_read_response_submit_result','rpc_read_response_submit_result_with_capacity_v1')),
 'sql006LedgerRows',(SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name='application_submit_wrapper_retirement_20261213'),
 'integralLedgerRows',(SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name='terminal_task_retention_integral_20261213'),
 'latestMigrations',(SELECT jsonb_agg(to_jsonb(m) ORDER BY version DESC) FROM (SELECT version,name FROM supabase_migrations.schema_migrations ORDER BY version DESC LIMIT 8) m),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'sourceDigest',private.closure_source_digest_v5(),
 'closureBindingNull',private.closure_binding_v5() IS NULL,
 'erasureBindingNull',private.closure_erasure_binding_v5() IS NULL,
 'exportBindingNull',private.data_export_policy_binding() IS NULL,
 'retentionBindingNull',private.retention_execution_binding() IS NULL,
 'retentionSourceReady',private.retention_ai_source_ready(),
 'sourceAttestations',(SELECT count(*) FROM private.closure_source_v5),
 'erasureAttestations',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'activeClosureExecutions',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING'),
 'boundClosureExecutions',(SELECT count(*) FROM private.closure_executions_v5 WHERE binding IS NOT NULL),
 'activeClosureRequests',(SELECT count(*) FROM private.account_closure_requests WHERE state IN('READY','EXECUTING','FAILED')),
 'retentionStorageTablePresent',to_regclass('private.retention_storage_actions') IS NOT NULL,
 'needTerminalClockPresent',to_regprocedure('private.retention_need_terminal_clock()') IS NOT NULL,
 'legalDocumentCount',(SELECT count(*) FROM private.legal_document_versions),
 'activeLegalDocumentCount',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),
 'legalDocuments',(SELECT coalesce(jsonb_agg(jsonb_build_object('kind',document_kind,'version',version_label,'contentSha256',content_sha256,'active',is_active,'publishedAt',published_at,'effectiveAt',effective_at) ORDER BY document_kind,version_label),'[]'::jsonb) FROM private.legal_document_versions),
 'legalAcceptanceCount',(SELECT count(*) FROM public.account_legal_acceptance_events),
 'retentionPolicySetCount',(SELECT count(*) FROM private.retention_policy_sets),
 'processorMapSetCount',(SELECT count(*) FROM private.processor_map_sets),
 'mutationPerformed',false
) AS readback;
ROLLBACK;
