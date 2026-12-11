-- Generated offline: scripts/lab/runtime-jobs-20261211/build.cjs.
-- LAB ONLY fvyqqudqvizjrxaflhex. No DEV mutation. No inline credential.
-- Restores established DB jobs; separately enables an actually configured push transport.
-- No budget/reset, retired taxonomy worker, legal policy or R10-ready fabrication.
-- Trigger enabled-state changes erasure+source digests; schema digest must stay unchanged.
-- Read only. No legal/retention/erasure activation or readiness record is written.
BEGIN READ ONLY;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL timezone='UTC';
SET LOCAL search_path=pg_catalog,public;
SELECT jsonb_build_object('phase','export-closure-dependencies','observed_at',statement_timestamp(),
 'jobs',(SELECT coalesce(jsonb_agg(jsonb_build_object(
 'jobid',CASE WHEN jobname=ANY(ARRAY['uskoci_edge_workers','uskoci_marketplace_tick','uskoci_taxonomy_postsave_tick_prod']) THEN jobid ELSE NULL END,
 'jobname',jobname,'schedule',schedule,'active',active,'username',username,'database',database,
 'nodename',nodename,'nodeport',nodeport,'command_md5',md5(command)) ORDER BY jobname COLLATE "C"),'[]'::jsonb) FROM cron.job),'push_wake',(SELECT jsonb_agg(jsonb_build_object('name',tgname,'enabled',tgenabled,'definition',pg_get_triggerdef(oid,true)))
 FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass AND tgname='trg_wake_push_on_delivery'),'matching_config',
 (SELECT value FROM private.marketplace_config WHERE key='match_v1_dispatch'),
 'worker_key_present',(SELECT count(*)=1 FROM vault.secrets WHERE name='uskoci_edge_worker_key'),
 'push_observation',(SELECT jsonb_build_object('sender_version',sender_version,'observation',observation,
 'observed_at',observed_at,'last_success_at',last_success_at) FROM private.push_runtime_readiness WHERE singleton),
 'net_queue_count',(SELECT count(*) FROM net.http_request_queue),
 'export_binding_ready',private.data_export_policy_binding() IS NOT NULL,
 'closure_binding_ready',private.closure_erasure_binding_v5() IS NOT NULL,
 'closed_gates',jsonb_build_object('active_legal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),
 'retention_sets',(SELECT count(*) FROM private.retention_policy_sets),'retention_rules',(SELECT count(*) FROM private.retention_policy_rules),
 'erasure_bindings',(SELECT count(*) FROM private.closure_erasure_source_v5),'export_artifacts',(SELECT count(*) FROM private.data_export_artifacts),
 'pending_export_requests',(SELECT count(*) FROM public.data_export_requests WHERE status IN ('REQUESTED','PROCESSING')),
 'closure_executing',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING')),'digests',jsonb_build_object('source',private.closure_source_digest_v5(),
 'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139())) AS runtime_jobs;
COMMIT;
