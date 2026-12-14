BEGIN READ ONLY;
SET LOCAL search_path=pg_catalog;
SET LOCAL statement_timeout='30s';
SELECT jsonb_build_object(
 'observedAt',clock_timestamp(),
 'project','fvyqqudqvizjrxaflhex',
 'environment',(SELECT jsonb_agg(to_jsonb(m)) FROM uskoci_lab.environment_marker m),
 'currentUser',current_user,
 'database',current_database(),
 'serverVersion',current_setting('server_version'),
 'applicationRoutines',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN('public','private','rls_private') AND p.prokind IN('f','p')),
 'applicationRelations',(SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')),
 'applicationTables',(SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p')),
 'closureSourceDigest',private.closure_source_digest_v5(),
 'closureErasureDigest',private.closure_erasure_program_digest_v5(),
 'closureSchemaDigest',private.closure_schema_digest_v5_139(),
 'retentionSourceReady',private.retention_ai_source_ready(),
 'closureBindingNull',private.closure_binding_v5() IS NULL,
 'erasureBindingNull',private.closure_erasure_binding_v5() IS NULL,
 'exportBindingNull',private.data_export_policy_binding() IS NULL,
 'retentionBindingNull',private.retention_execution_binding() IS NULL,
 'closureSourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'closureErasureSourceRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'activeClosures',(SELECT count(*) FROM private.account_closure_requests WHERE state IN('READY','EXECUTING','FAILED')),
 'executingClosures',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING'),
 'claimedRetentionJobs',(SELECT count(*) FROM private.retention_jobs WHERE status='CLAIMED'),
 'integral797Ledger',(SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='20261214072539')
) AS metadata;
ROLLBACK;
