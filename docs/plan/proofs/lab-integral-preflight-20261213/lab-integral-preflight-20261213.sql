-- Independent current LAB precondition evidence; no application or catalog mutation.
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL statement_timeout='30s';
SET LOCAL lock_timeout='3s';
SET LOCAL search_path=pg_catalog;
WITH expected AS MATERIALIZED (
 SELECT x FROM jsonb_array_elements('[{"schema":"private","name":"closure_binding_v5","signature":"private.closure_binding_v5()","body_md5":"4c0b3152eeb1a42441eb534554ab6355","definition_md5":"36c7ad59ca022c85a9abee2f7e0d3aec","owner":"postgres","acl":"{postgres=X/postgres}"},{"schema":"private","name":"closure_erasure_binding_v5","signature":"private.closure_erasure_binding_v5()","body_md5":"d6d7e7f6f108fff45a4df5126949fa04","definition_md5":"6c1b9fa576fcba9754f19be2ecdf0fb5","owner":"postgres","acl":"{postgres=X/postgres}"},{"schema":"private","name":"closure_erasure_program_digest_v5","signature":"private.closure_erasure_program_digest_v5()","body_md5":"6d884c4048ce596a1d7ccb2e779fed32","definition_md5":"4b0d4060c6392019afd5e0fb45ec5bff","owner":"postgres","acl":"{postgres=X/postgres}"},{"schema":"private","name":"closure_schema_digest_v5_139","signature":"private.closure_schema_digest_v5_139()","body_md5":"988b9d3ab9c0dc7341cd30a391184e40","definition_md5":"5165a1c4787401db76b0a5cc894731e0","owner":"postgres","acl":"{postgres=X/postgres}"},{"schema":"private","name":"closure_source_digest_v5","signature":"private.closure_source_digest_v5()","body_md5":"f96789aa80b4cdf6121c1b0ec8da33cb","definition_md5":"8a0135e041cc570e688e753475842447","owner":"postgres","acl":"{postgres=X/postgres}"},{"schema":"private","name":"data_export_policy_binding","signature":"private.data_export_policy_binding()","body_md5":"c7db43a70eb279ce95b09d75088f6d19","definition_md5":"31cbd5894731a788c035acd73fd8b6c4","owner":"postgres","acl":"{postgres=X/postgres}"},{"schema":"private","name":"push_suppression","signature":"private.push_suppression(public.notification_deliveries)","body_md5":"8404411a7c856627ece2c28f5b3cc350","definition_md5":"a2b177bde20eecef405892a39e247f30","owner":"postgres","acl":"{postgres=X/postgres}"},{"schema":"private","name":"retention_ai_source_ready","signature":"private.retention_ai_source_ready()","body_md5":"24a8a72354859d4663ef30b98d0c1761","definition_md5":"c8de604af7087b8a83a711df88eff371","owner":"postgres","acl":"{postgres=X/postgres}"},{"schema":"private","name":"retention_execution_binding","signature":"private.retention_execution_binding()","body_md5":"24adda1c25a113b458c0209cdf91065a","definition_md5":"c04a26e2707913990c4a1d74bb17e49f","owner":"postgres","acl":"{postgres=X/postgres}"},{"schema":"public","name":"rpc_read_response_submit_result","signature":"public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)","body_md5":"f7e9160f6467549680dfc7633315c41c","definition_md5":"874c24def907a1dfeda4831e502c7c8d","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"},{"schema":"public","name":"rpc_read_response_submit_result_with_capacity_v1","signature":"public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)","body_md5":"37c01cd28eb1f97eb4b3f1c610787f9c","definition_md5":"a1094b2edadd41b98ec6182024cb08be","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"schema":"public","name":"rpc_read_response_submit_result_with_scope_v2","signature":"public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)","body_md5":"beb50b98627e9d83ac5b17b8288b63d7","definition_md5":"811b63e3f8276b77122a8d87fefda45d","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"schema":"public","name":"rpc_submit_response","signature":"public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text)","body_md5":"6ef68d66a3757f2171f84fe69ba719c1","definition_md5":"bcf6614534775ff118b8a0c905d38d95","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}"},{"schema":"public","name":"rpc_submit_response_with_capacity_v1","signature":"public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer)","body_md5":"84798e203eab301fb84f85091cd6bb76","definition_md5":"58cae721504111f202d8d0cc3faadf1a","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"schema":"public","name":"rpc_submit_response_with_scope_v2","signature":"public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)","body_md5":"1e7dc99ab6a175643c5862d89693c40b","definition_md5":"811be5774e6ba0f7ee25f2c52ed9a184","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"}]'::jsonb) x
), observed AS MATERIALIZED (
 SELECT x->>'signature' AS signature,p.oid IS NOT NULL AS present,
  n.nspname AS schema,p.proname AS name,md5(p.prosrc) AS body_md5,
  md5(pg_get_functiondef(p.oid)) AS definition_md5,pg_get_userbyid(p.proowner) AS owner,p.proacl::text AS acl,
  p.oid IS NOT NULL AND md5(p.prosrc)=x->>'body_md5'
   AND md5(pg_get_functiondef(p.oid))=x->>'definition_md5'
   AND pg_get_userbyid(p.proowner)=x->>'owner' AND p.proacl::text=x->>'acl' AS exact_preimage_match
 FROM expected LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
 LEFT JOIN pg_namespace n ON n.oid=p.pronamespace
), app_relations AS MATERIALIZED (
 SELECT c.relkind FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m','f','S','c')
), gates AS MATERIALIZED (
 SELECT private.closure_binding_v5() IS NULL AS closure_binding_null,
 private.closure_erasure_binding_v5() IS NULL AS erasure_binding_null,
 private.data_export_policy_binding() IS NULL AS export_binding_null,
 private.retention_execution_binding() IS NULL AS retention_binding_null,
 private.retention_ai_source_ready() AS source_ready
)
SELECT jsonb_build_object(
 'schemaVersion','USKOCI_LAB_INTEGRAL_READONLY_PREFLIGHT_V1',
 'captured_at',clock_timestamp(),'snapshot',pg_current_snapshot()::text,
 'transaction_read_only',current_setting('transaction_read_only'),
 'transaction_isolation',current_setting('transaction_isolation'),'search_path',current_setting('search_path'),
 'current_user',current_user,'database_name',current_database(),'server_version_num',current_setting('server_version_num'),
 'markers',(SELECT jsonb_agg(to_jsonb(m) ORDER BY project_ref) FROM uskoci_lab.environment_marker m),
 'application_routines',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN('public','private','rls_private')),
 'application_relations',(SELECT count(*) FROM app_relations),
 'relation_kinds',(SELECT jsonb_object_agg(relkind,amount) FROM(SELECT relkind,count(*) amount FROM app_relations GROUP BY relkind) k),
 'sql006_ledger',coalesce((SELECT jsonb_agg(jsonb_build_object('version',version,'name',name,
  'statementCount',cardinality(statements),'statementsSha256',encode(sha256(convert_to(array_to_string(statements,E'\n'),'UTF8')),'hex')) ORDER BY version)
  FROM supabase_migrations.schema_migrations WHERE name='application_submit_wrapper_retirement_20261213'),'[]'::jsonb),
 'latest_migrations',(SELECT jsonb_agg(to_jsonb(last) ORDER BY version DESC) FROM
  (SELECT version,name FROM supabase_migrations.schema_migrations ORDER BY version DESC LIMIT 5) last),
 'legacy_wrappers_present',(SELECT count(*) FROM observed WHERE present AND name IN('rpc_submit_response','rpc_submit_response_with_capacity_v1','rpc_read_response_submit_result','rpc_read_response_submit_result_with_capacity_v1')),
 'expected_metadata_pins',(SELECT count(*) FROM expected),
 'matched_metadata_pins',(SELECT count(*) FROM observed WHERE exact_preimage_match),
 'functions',(SELECT jsonb_agg(to_jsonb(o) ORDER BY signature) FROM observed o),
 'gates',(SELECT to_jsonb(g) FROM gates g),
 'schema_digest',private.closure_schema_digest_v5_139(),
 'erasure_digest',private.closure_erasure_program_digest_v5(),
 'source_digest',private.closure_source_digest_v5(),
 'source_attestations',(SELECT count(*) FROM private.closure_source_v5),
 'erasure_attestations',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'closure_execution_total',(SELECT count(*) FROM private.closure_executions_v5),
 'active_closure_executions',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING'),
 'bound_closure_executions',(SELECT count(*) FROM private.closure_executions_v5 WHERE binding IS NOT NULL),
 'active_closure_requests',(SELECT count(*) FROM private.account_closure_requests WHERE state IN('READY','EXECUTING','FAILED')),
 'retention_storage_table_present',to_regclass('private.retention_storage_actions') IS NOT NULL,
 'need_terminal_clock_present',to_regprocedure('private.retention_need_terminal_clock()') IS NOT NULL
) AS preflight;
ROLLBACK;
