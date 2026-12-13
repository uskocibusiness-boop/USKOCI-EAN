BEGIN READ ONLY;
SET LOCAL search_path=pg_catalog;
WITH selected_functions AS (
 SELECT jsonb_agg(jsonb_build_object(
  'schema',n.nspname,'name',p.proname,'signature',p.oid::regprocedure::text,
  'body_md5',md5(p.prosrc),'definition_md5',md5(pg_get_functiondef(p.oid)),
  'owner',pg_get_userbyid(p.proowner),'acl',p.proacl::text
 ) ORDER BY n.nspname,p.proname) AS entries
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE (n.nspname='public' AND p.proname IN (
  'rpc_submit_response','rpc_submit_response_with_capacity_v1',
  'rpc_read_response_submit_result','rpc_read_response_submit_result_with_capacity_v1',
  'rpc_submit_response_with_scope_v2','rpc_read_response_submit_result_with_scope_v2'
 )) OR (n.nspname='private' AND p.proname IN (
  'closure_schema_digest_v5_139','closure_erasure_program_digest_v5','closure_source_digest_v5',
  'retention_ai_source_ready','closure_binding_v5','closure_erasure_binding_v5',
  'data_export_policy_binding','retention_execution_binding','push_suppression'
 ))
)
SELECT jsonb_build_object(
 'captured_at',clock_timestamp(),'current_user',current_user,'database_name',current_database(),
 'server_version_num',current_setting('server_version_num'),
 'markers',(SELECT jsonb_agg(to_jsonb(m)) FROM uskoci_lab.environment_marker m),
 'schema_digest',private.closure_schema_digest_v5_139(),
 'erasure_digest',private.closure_erasure_program_digest_v5(),
 'source_digest',private.closure_source_digest_v5(),
 'source_ready',private.retention_ai_source_ready(),
 'closure_binding',private.closure_binding_v5(),
 'erasure_binding',private.closure_erasure_binding_v5(),
 'export_binding',private.data_export_policy_binding(),
 'retention_binding',private.retention_execution_binding(),
 'source_attestations',(SELECT count(*) FROM private.closure_source_v5),
 'erasure_attestations',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'bound_executions',(SELECT count(*) FROM private.closure_executions_v5 WHERE binding IS NOT NULL),
 'active_closure_requests',(SELECT count(*) FROM private.account_closure_requests WHERE state IN ('READY','EXECUTING','FAILED')),
 'functions',(SELECT entries FROM selected_functions)
) AS preflight;
ROLLBACK;
