-- Independent readback immediately after workers-activate.sql, before policy/source activation.
-- Reports actual installed state; does not manufacture successful scheduler/HTTP history.
BEGIN READ ONLY;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL search_path=pg_catalog,public;
SET LOCAL timezone='UTC';

SELECT jsonb_build_object('observed_at',clock_timestamp(),
 'jobs',(SELECT jsonb_agg(to_jsonb(j) ORDER BY jobid) FROM cron.job j),
 'push_wake',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
    AND tgname='trg_wake_push_on_delivery'),
 'digests',jsonb_build_object('source',private.closure_source_digest_v5(),
   'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139(),
   'projection',private.data_export_projection_sha_v5()),
 'physical_sha256',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(jsonb_build_object(
   'relation',format('%I.%I',n.nspname,c.relname),'relnatts',c.relnatts,
   'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid))
   ORDER BY format('%I.%I',n.nspname,c.relname)),'[]'::jsonb)
   FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m'))::text,'UTF8')),'hex'),
 'gates',jsonb_build_object(
 'active_legal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),
 'policy_sets',(SELECT count(*) FROM private.retention_policy_sets),
 'policy_rules',(SELECT count(*) FROM private.retention_policy_rules),
 'source_attestations',(SELECT count(*) FROM private.closure_source_v5),
 'erasure_attestations',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'export_requests',(SELECT count(*) FROM public.data_export_requests),
 'export_artifacts',(SELECT count(*) FROM private.data_export_artifacts),
 'closure_executing',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING'),
 'retention_storage',(SELECT count(*) FROM private.retention_storage_actions),
 'storage_objects',(SELECT count(*) FROM storage.objects),
 'push_due',(SELECT count(*) FROM public.notification_deliveries
   WHERE channel='PUSH' AND push_started_at IS NULL AND state IN('CREATED','QUEUED','FAILED_RETRYABLE')),
 'push_pending_attempts',(SELECT count(*) FROM public.notification_push_attempts
   WHERE transport_state IN('PENDING','RETRYABLE','SEND_LEASED','SEND_STARTED','TICKET_PENDING','RECEIPT_LEASED')),
 'source_ready',private.retention_ai_source_ready(),
 'all_12_bindings_closed',private.closure_binding_v5() IS NULL
   AND private.closure_erasure_binding_v5() IS NULL AND private.data_export_policy_binding() IS NULL
   AND private.retention_execution_binding() IS NULL AND private.retention_need_binding() IS NULL
   AND private.retention_legal_consent_binding() IS NULL AND private.retention_agreement_binding() IS NULL
   AND private.retention_upload_binding() IS NULL AND private.retention_core_binding() IS NULL
   AND private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NULL
   AND private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NULL
   AND private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL),
 'push_observation',(SELECT jsonb_build_object('sender_version',sender_version,'observation',observation,
    'observed_at',observed_at,'last_success_at',last_success_at)
    FROM private.push_runtime_readiness WHERE singleton)),
 jsonb_build_object('checked_at',clock_timestamp(),
   'expected_four_jobs',coalesce((SELECT jsonb_agg(to_jsonb(j) ORDER BY jobid) FROM cron.job j)='[{"jobid":3,"active":true,"command":"select private.marketplace_tick(25);","jobname":"uskoci_marketplace_tick","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres"},{"jobid":4,"active":true,"command":"select private.edge_worker_tick_v5()","jobname":"uskoci_edge_workers","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres"},{"jobid":9,"active":true,"command":"call private.dispatch_drain_v1()","jobname":"uskoci_dispatch_drain","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"10 seconds","username":"postgres"},{"jobid":10,"active":true,"command":"delete from cron.job_run_details where end_time < now() - interval ''7 days''","jobname":"uskoci_cron_log_cleanup","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"23 3 * * *","username":"postgres"}]'::jsonb,false),
   'push_trigger_enabled',(SELECT tgenabled='O' AND pg_get_triggerdef(oid,true)='CREATE TRIGGER trg_wake_push_on_delivery AFTER INSERT ON notification_deliveries REFERENCING NEW TABLE AS new_table FOR EACH STATEMENT EXECUTE FUNCTION private.trg_wake_push_worker_on_delivery()'
     FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass AND tgname='trg_wake_push_on_delivery'),
   'configuration_still_closed',jsonb_build_object(
 'active_legal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),
 'policy_sets',(SELECT count(*) FROM private.retention_policy_sets),
 'policy_rules',(SELECT count(*) FROM private.retention_policy_rules),
 'source_attestations',(SELECT count(*) FROM private.closure_source_v5),
 'erasure_attestations',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'export_requests',(SELECT count(*) FROM public.data_export_requests),
 'export_artifacts',(SELECT count(*) FROM private.data_export_artifacts),
 'closure_executing',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING'),
 'retention_storage',(SELECT count(*) FROM private.retention_storage_actions),
 'storage_objects',(SELECT count(*) FROM storage.objects),
 'push_due',(SELECT count(*) FROM public.notification_deliveries
   WHERE channel='PUSH' AND push_started_at IS NULL AND state IN('CREATED','QUEUED','FAILED_RETRYABLE')),
 'push_pending_attempts',(SELECT count(*) FROM public.notification_push_attempts
   WHERE transport_state IN('PENDING','RETRYABLE','SEND_LEASED','SEND_STARTED','TICKET_PENDING','RECEIPT_LEASED')),
 'source_ready',private.retention_ai_source_ready(),
 'all_12_bindings_closed',private.closure_binding_v5() IS NULL
   AND private.closure_erasure_binding_v5() IS NULL AND private.data_export_policy_binding() IS NULL
   AND private.retention_execution_binding() IS NULL AND private.retention_need_binding() IS NULL
   AND private.retention_legal_consent_binding() IS NULL AND private.retention_agreement_binding() IS NULL
   AND private.retention_upload_binding() IS NULL AND private.retention_core_binding() IS NULL
   AND private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NULL
   AND private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NULL
   AND private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL)='{"active_legal":2,"policy_sets":0,"policy_rules":0,"source_attestations":0,"erasure_attestations":0,"export_requests":0,"export_artifacts":0,"closure_executing":0,"retention_storage":0,"storage_objects":0,"push_due":0,"push_pending_attempts":0,"source_ready":false,"all_12_bindings_closed":true}'::jsonb,
   'last_edge_job',(SELECT jsonb_build_object('runid',runid,'status',status,'start_time',start_time,'end_time',end_time)
     FROM cron.job_run_details WHERE jobid=4 ORDER BY runid DESC LIMIT 1),
   'net_pending',(SELECT count(*) FROM net.http_request_queue)) AS worker_activation_readback;
COMMIT;

