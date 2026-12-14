-- LAB ONLY fvyqqudqvizjrxaflhex. Prepared source for root review; not an execution claim.
-- Requires independent OPERATIONAL_HOSTED_850_READBACK_PASS before this step.
-- Replace only __PUSH_REQUEST_ID__, __EXPORT_REQUEST_ID__, __CLOSURE_REQUEST_ID__
-- with three actual distinct positive request IDs from fresh enabled no-work probes.
-- Current observed DISABLED results are inadmissible; no flag/readiness/attestation writes.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL search_path=pg_catalog,public;
SET LOCAL timezone='UTC';
LOCK TABLE public.notification_deliveries IN SHARE ROW EXCLUSIVE MODE;

DO $worker_activation$
DECLARE
 proof_ids bigint[]:=ARRAY[__PUSH_REQUEST_ID__::bigint,__EXPORT_REQUEST_ID__::bigint,__CLOSURE_REQUEST_ID__::bigint];
 actual_digests jsonb; actual_gates jsonb; actual_physical text; checked_at timestamptz;
 response_count integer; response_ok boolean;
BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
    OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
    OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
       AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_WRONG_TARGET';
 END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:lab-runtime-jobs:20261211',0)) THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_BUSY';
 END IF;
 IF (SELECT count(*) FROM unnest(proof_ids) x WHERE x>0)<>3
    OR (SELECT count(DISTINCT x) FROM unnest(proof_ids) x)<>3 THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_ACTUAL_DISTINCT_REQUEST_IDS_REQUIRED';
 END IF;
 IF (SELECT jsonb_agg(jsonb_build_object('name',extname,'version',extversion) ORDER BY extname)
     FROM pg_extension WHERE extname IN('pg_cron','pg_net'))
      IS DISTINCT FROM '[{"name":"pg_cron","version":"1.6.4"},{"name":"pg_net","version":"0.20.4"}]'::jsonb
    OR current_setting('cron.timezone',true) IS DISTINCT FROM 'GMT' THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_SCHEDULER_DRIFT';
 END IF;
 IF (SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,
      'definition_md5',md5(pg_get_functiondef(p.oid)),'source_md5',md5(p.prosrc),
      'owner',pg_get_userbyid(p.proowner),'acl',p.proacl::text,'kind',p.prokind,
      'settings',p.proconfig,'security_definer',p.prosecdef,'volatility',p.provolatile)
      ORDER BY p.oid::regprocedure::text COLLATE "C") FROM pg_proc p WHERE p.oid=ANY(ARRAY[
      'private.closure_erasure_binding_v5()'::regprocedure,
      'private.edge_worker_tick_v5(timestamp with time zone)'::regprocedure,
      'private.retention_agreement_binding()'::regprocedure,
      'private.retention_need_binding()'::regprocedure,
      'private.retention_upload_binding()'::regprocedure,
      'private.trg_wake_push_worker_on_delivery()'::regprocedure,
      'private.wake_push_worker()'::regprocedure,
      'public.rpc_claim_retention_storage_action_service()'::regprocedure,
      'public.rpc_list_account_closure_work_service(integer)'::regprocedure]::oid[]))
      IS DISTINCT FROM '[{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.closure_erasure_binding_v5()","source_md5":"d6d7e7f6f108fff45a4df5126949fa04","volatility":"s","definition_md5":"6c1b9fa576fcba9754f19be2ecdf0fb5","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.edge_worker_tick_v5(timestamp with time zone)","source_md5":"0780a64a254d680ec1ecdfa1d4f5ed21","volatility":"v","definition_md5":"701c47e994ebae7d7dd6390c15d54369","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog","TimeZone=UTC"],"signature":"private.retention_agreement_binding()","source_md5":"89094033bdf1ac91c414cbec5d578759","volatility":"s","definition_md5":"13c3b3cc75fd91cb6ef5a450bfbd3ae7","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.retention_need_binding()","source_md5":"f176193b2af6ea5d470281e2f7e7dcaf","volatility":"s","definition_md5":"b8e6c91e074eb17ab7c3d2f705befc58","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.retention_upload_binding()","source_md5":"312ad18f18358da3702e1319bd7c7f26","volatility":"s","definition_md5":"369b5d84570b2f62aee621281cc44d59","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.trg_wake_push_worker_on_delivery()","source_md5":"368b2fa3a66d885edbbd4ed946f644e1","volatility":"v","definition_md5":"5040dd99efa4cc7e6cf8045a12afe555","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.wake_push_worker()","source_md5":"e00bb01c0c20392ab004f39154cf1bf7","volatility":"v","definition_md5":"097e2177f8828c2aec6b926b54a7a26a","security_definer":true},{"signature":"rpc_claim_retention_storage_action_service()","definition_md5":"140205fc23bacd29a9effde16ebe92c6","source_md5":"dce2772d3bf0180b0547cb785f8eb20e","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","kind":"f","settings":["search_path=pg_catalog"],"security_definer":true,"volatility":"v"},{"signature":"rpc_list_account_closure_work_service(integer)","definition_md5":"d014b13be542cfb85e18846116b0e0bb","source_md5":"602aab9015452f179596eec9ca59738a","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","kind":"f","settings":["search_path=pg_catalog"],"security_definer":true,"volatility":"s"}]'::jsonb THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_SQL850_TRANSPORT_DRIFT';
 END IF;
 actual_digests:=jsonb_build_object('source',private.closure_source_digest_v5(),
   'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139(),
   'projection',private.data_export_projection_sha_v5());
 actual_physical:=encode(sha256(convert_to((SELECT coalesce(jsonb_agg(jsonb_build_object(
   'relation',format('%I.%I',n.nspname,c.relname),'relnatts',c.relnatts,
   'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid))
   ORDER BY format('%I.%I',n.nspname,c.relname)),'[]'::jsonb)
   FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m'))::text,'UTF8')),'hex');
 IF actual_digests IS DISTINCT FROM '{"source":"22b2e2a28f480eb113208a78d05eaa0f5efc912e189d2cc33358d09d30328e3a","erasure":"51b665a480bbc45bdc15afda338961f7c7185d2f19c032f1b8ba900f9f652ede","schema":"da045a1c29a888ab255e1782f67d6ef49bbb1e6880664c530ca41c9a0e080b99","projection":"43149b7cd6decd51e7b748bd9ddb4f7d42facf006655e076785d9f8004f1bd01"}'::jsonb
    OR actual_physical IS DISTINCT FROM 'bbe0224c4b586624a8c861aa1bb5d62a3c451285a9b74510e74b61e9aceb70cf'
    OR (SELECT count(*) FROM pg_proc WHERE pronamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace))<>850
    OR (SELECT count(*) FROM pg_class WHERE relnamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace)
        AND relkind IN('r','p','v','m','S','f'))<>170 THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_QUALIFIED_SQL850_DRIFT';
 END IF;
 IF (SELECT jsonb_agg(to_jsonb(j) ORDER BY jobid) FROM cron.job j) IS DISTINCT FROM '[{"jobid":3,"active":true,"command":"select private.marketplace_tick(25);","jobname":"uskoci_marketplace_tick","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres"},{"jobid":4,"active":false,"command":"select private.edge_worker_tick_v5()","jobname":"uskoci_edge_workers","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres"},{"jobid":9,"active":true,"command":"call private.dispatch_drain_v1()","jobname":"uskoci_dispatch_drain","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"10 seconds","username":"postgres"},{"jobid":10,"active":true,"command":"delete from cron.job_run_details where end_time < now() - interval ''7 days''","jobname":"uskoci_cron_log_cleanup","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"23 3 * * *","username":"postgres"}]'::jsonb
    OR (SELECT jsonb_build_object('enabled',tgenabled,'definition',pg_get_triggerdef(oid,true),
         'internal',tgisinternal,'constraint',tgconstraint::text)
        FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
        AND tgname='trg_wake_push_on_delivery')
      IS DISTINCT FROM '{"enabled":"D","definition":"CREATE TRIGGER trg_wake_push_on_delivery AFTER INSERT ON notification_deliveries REFERENCING NEW TABLE AS new_table FOR EACH STATEMENT EXECUTE FUNCTION private.trg_wake_push_worker_on_delivery()","internal":false,"constraint":"0"}'::jsonb THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_EXPECTED_INACTIVE_STATE_REQUIRED';
 END IF;
 IF (SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')<>1
    OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_base_url'
       AND decrypted_secret='https://fvyqqudqvizjrxaflhex.supabase.co')<>1
    OR (SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key')<>1
    OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_worker_key'
       AND length(decrypted_secret) BETWEEN 16 AND 4096
       AND decrypted_secret ~ '^sb_secret_[A-Za-z0-9_-]+$')<>1 THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_ACTUAL_MODERN_CREDENTIAL_REQUIRED';
 END IF;
 actual_gates:=jsonb_build_object(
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
   AND private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL);
 IF actual_gates IS DISTINCT FROM '{"active_legal":2,"policy_sets":0,"policy_rules":0,"source_attestations":0,"erasure_attestations":0,"export_requests":0,"export_artifacts":0,"closure_executing":0,"retention_storage":0,"storage_objects":0,"push_due":0,"push_pending_attempts":0,"source_ready":false,"all_12_bindings_closed":true}'::jsonb
    OR EXISTS(SELECT 1 FROM net.http_request_queue) THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_EMPTY_CLOSED_WINDOW_REQUIRED';
 END IF;
 checked_at:=clock_timestamp();
 -- Actual handler results, tied to caller-supplied real request IDs, never a made-up readiness row.
 WITH wanted(id,document) AS (
   VALUES (proof_ids[1],'{"kind":"READINESS_RECORDED","enabled":true}'::jsonb),
          (proof_ids[2],'{"kind":"TICK_COMPLETED"}'::jsonb),
          (proof_ids[3],'{"kind":"MAINTENANCE_CHECKED","checked":0,"verified":0,"pending":0,"closed":0,"blocked":0,"retention":{"checked":0,"verified":0,"pending":0,"blocked":0,"notReady":true}}'::jsonb)
 ), evidence AS (
   SELECT w.id,w.document AS expected,r.id AS response_id,r.status_code,r.timed_out,r.error_msg,r.created,
     CASE WHEN r.content IS NOT NULL AND pg_input_is_valid(r.content,'jsonb')
          THEN r.content::jsonb ELSE '{}'::jsonb END AS actual
   FROM wanted w LEFT JOIN net._http_response r ON r.id=w.id
 )
 SELECT count(response_id),coalesce(bool_and(
   response_id IS NOT NULL AND status_code=200 AND timed_out IS false AND error_msg IS NULL
   AND created<=checked_at AND created>checked_at-interval '300 seconds' AND actual=expected),false)
 INTO response_count,response_ok FROM evidence;
 IF response_count<>3 OR response_ok IS DISTINCT FROM true THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_REAL_ENABLED_WORKER_RESPONSES_REQUIRED';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM private.push_runtime_readiness
   WHERE singleton AND sender_version='PRE_V3_PUSH_READINESS_V1'
     AND observation IN('PROBE_ENABLED','TICK_OK')
     AND observed_at<=checked_at AND observed_at>checked_at-interval '300 seconds'
     AND (observation='PROBE_ENABLED' OR last_success_at=observed_at)) THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_ACTUAL_ENABLED_PUSH_OBSERVATION_REQUIRED';
 END IF;

 -- The only durable mutations: the existing push wake trigger and existing aggregate Cron id4.
 ALTER TABLE public.notification_deliveries ENABLE TRIGGER trg_wake_push_on_delivery;
 PERFORM cron.alter_job(job_id=>4,active=>true);
 IF (SELECT jsonb_agg(to_jsonb(j) ORDER BY jobid) FROM cron.job j) IS DISTINCT FROM '[{"jobid":3,"active":true,"command":"select private.marketplace_tick(25);","jobname":"uskoci_marketplace_tick","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres"},{"jobid":4,"active":true,"command":"select private.edge_worker_tick_v5()","jobname":"uskoci_edge_workers","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres"},{"jobid":9,"active":true,"command":"call private.dispatch_drain_v1()","jobname":"uskoci_dispatch_drain","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"10 seconds","username":"postgres"},{"jobid":10,"active":true,"command":"delete from cron.job_run_details where end_time < now() - interval ''7 days''","jobname":"uskoci_cron_log_cleanup","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"23 3 * * *","username":"postgres"}]'::jsonb
    OR (SELECT jsonb_build_object('enabled',tgenabled,'definition',pg_get_triggerdef(oid,true),
         'internal',tgisinternal,'constraint',tgconstraint::text)
        FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
        AND tgname='trg_wake_push_on_delivery')
      IS DISTINCT FROM '{"enabled":"O","definition":"CREATE TRIGGER trg_wake_push_on_delivery AFTER INSERT ON notification_deliveries REFERENCING NEW TABLE AS new_table FOR EACH STATEMENT EXECUTE FUNCTION private.trg_wake_push_worker_on_delivery()","internal":false,"constraint":"0"}'::jsonb
    OR private.closure_source_digest_v5() IS NOT DISTINCT FROM actual_digests->>'source'
    OR private.closure_erasure_program_digest_v5() IS NOT DISTINCT FROM actual_digests->>'erasure'
    OR private.closure_schema_digest_v5_139() IS DISTINCT FROM actual_digests->>'schema'
    OR private.data_export_projection_sha_v5() IS DISTINCT FROM actual_digests->>'projection'
    OR encode(sha256(convert_to((SELECT coalesce(jsonb_agg(jsonb_build_object(
   'relation',format('%I.%I',n.nspname,c.relname),'relnatts',c.relnatts,
   'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid))
   ORDER BY format('%I.%I',n.nspname,c.relname)),'[]'::jsonb)
   FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m'))::text,'UTF8')),'hex') IS DISTINCT FROM actual_physical
    OR jsonb_build_object(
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
   AND private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL) IS DISTINCT FROM actual_gates THEN
   RAISE EXCEPTION 'LAB_WORKER_ACTIVATION_TRANSITION_INVALID';
 END IF;
END $worker_activation$;
SELECT jsonb_build_object('status','LAB_WORKER_ACTIVATION_PASS') || jsonb_build_object('observed_at',clock_timestamp(),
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
    FROM private.push_runtime_readiness WHERE singleton)) AS worker_activation;
COMMIT;

