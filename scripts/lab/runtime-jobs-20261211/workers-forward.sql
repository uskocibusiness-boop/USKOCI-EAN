-- Generated offline: scripts/lab/runtime-jobs-20261211/build.cjs.
-- LAB ONLY fvyqqudqvizjrxaflhex. No DEV mutation. No inline credential.
-- Restores established DB jobs; separately enables an actually configured push transport.
-- No budget/reset, retired taxonomy worker, legal policy or R10-ready fabrication.
-- Trigger enabled-state changes erasure+source digests; schema digest must stay unchanged.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL timezone='UTC';
SET LOCAL search_path=pg_catalog,public;
LOCK TABLE public.notification_deliveries IN SHARE ROW EXCLUSIVE MODE;
DO $jobs$ DECLARE before_digests jsonb; before_gates jsonb;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:lab-runtime-jobs:20261211',0)) THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_DEPLOYMENT_BUSY'; END IF;

 IF current_user<>'postgres' OR current_database()<>'postgres'
   OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
   OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
       AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_WRONG_TARGET'; END IF;
 IF (SELECT jsonb_agg(jsonb_build_object('name',extname,'version',extversion) ORDER BY extname)
   FROM pg_extension WHERE extname IN ('pg_cron','pg_net')) IS DISTINCT FROM '[{"name":"pg_cron","version":"1.6.4"},{"name":"pg_net","version":"0.20.4"}]'::jsonb
   OR current_setting('cron.timezone',true) IS DISTINCT FROM 'GMT' THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_SCHEDULER_DRIFT'; END IF;
 IF (SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'kind',p.prokind,
 'definition_md5',md5(pg_get_functiondef(p.oid)),'source_md5',md5(p.prosrc),'owner',pg_get_userbyid(p.proowner),
 'acl',p.proacl::text,'security_definer',p.prosecdef,'volatility',p.provolatile,'settings',p.proconfig)
 ORDER BY p.oid::regprocedure::text COLLATE "C") FROM pg_proc p WHERE p.oid=ANY(ARRAY[
 'private.ai_turn_sweep_v5(timestamp with time zone)'::regprocedure,'private.data_export_maintenance(integer)'::regprocedure,'private.dispatch_drain_v1(integer,integer)'::regprocedure,'private.dispatch_next_wave(uuid)'::regprocedure,'private.dispatch_tick(integer,timestamp with time zone)'::regprocedure,'private.edge_worker_tick_v5(timestamp with time zone)'::regprocedure,'private.expire_lifecycle(timestamp with time zone)'::regprocedure,'private.marketplace_tick(integer,timestamp with time zone)'::regprocedure,'private.retention_maintenance(integer)'::regprocedure,'private.trg_wake_push_worker_on_delivery()'::regprocedure,'private.wake_push_worker()'::regprocedure,'rpc_get_push_readiness()'::regprocedure,'rpc_record_push_readiness(text,text)'::regprocedure,'rpc_tick_auto_completion()'::regprocedure ]::oid[])) IS DISTINCT FROM '[{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.ai_turn_sweep_v5(timestamp with time zone)","source_md5":"3eb933c2c2cc076cbc7528a7817ed45b","volatility":"v","definition_md5":"aac6cdacae5403397c707439c260191c","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.data_export_maintenance(integer)","source_md5":"95448ab2792ff3ff1929c39c33166993","volatility":"v","definition_md5":"2940da7f1dda6bd525e6eba4ca226405","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"p","owner":"postgres","settings":null,"signature":"private.dispatch_drain_v1(integer,integer)","source_md5":"eab2aad44f3a015fe0330ac107358d0c","volatility":"v","definition_md5":"326320c74e675200a511d76ad0fed1ef","security_definer":false},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.dispatch_next_wave(uuid)","source_md5":"d8ec398f7ec8008b8b10c61fcaa5b4a6","volatility":"v","definition_md5":"9715b573594a15f7c6af40fd56111ea9","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.dispatch_tick(integer,timestamp with time zone)","source_md5":"56c65a892190c1682d9096243b7e7a3b","volatility":"v","definition_md5":"8990a034b80a3c193aaa9d98b2f391dd","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.edge_worker_tick_v5(timestamp with time zone)","source_md5":"7d03dc2c31a629785b5f222786bf4dd9","volatility":"v","definition_md5":"c6b2cf8d36c802efe40cab630b0efdb9","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.expire_lifecycle(timestamp with time zone)","source_md5":"4ed9dd4def8b8675cd689fed1adcd39d","volatility":"v","definition_md5":"cb5694dd9425ab9483d55b09fc49b99a","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.marketplace_tick(integer,timestamp with time zone)","source_md5":"10916563ac35d067e50546609faddbdf","volatility":"v","definition_md5":"f66c57b48f46f389e593ae2b8c5e3ba8","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.retention_maintenance(integer)","source_md5":"ceee19079bba714fd2b02b438c7eac86","volatility":"v","definition_md5":"c74e0db537eb4fe9ebb6e41fd4a69244","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.trg_wake_push_worker_on_delivery()","source_md5":"368b2fa3a66d885edbbd4ed946f644e1","volatility":"v","definition_md5":"5040dd99efa4cc7e6cf8045a12afe555","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.wake_push_worker()","source_md5":"e00bb01c0c20392ab004f39154cf1bf7","volatility":"v","definition_md5":"097e2177f8828c2aec6b926b54a7a26a","security_definer":true},{"acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"rpc_get_push_readiness()","source_md5":"bb2e7afbedd7b1f83e8bae01fc6e780f","volatility":"s","definition_md5":"b5e14c511f71899efd6cd10fa32122a0","security_definer":true},{"acl":"{postgres=X/postgres,service_role=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"rpc_record_push_readiness(text,text)","source_md5":"797371f07c9b7470814aadae50cb9f5c","volatility":"v","definition_md5":"4bee40d9c2f3412a994adc593dee9bb9","security_definer":true},{"acl":"{postgres=X/postgres,service_role=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"rpc_tick_auto_completion()","source_md5":"b617890420e11846dbe528ffc4d800d7","volatility":"v","definition_md5":"39ebee6620ccb03654dda4adf64abbbd","security_definer":true}]'::jsonb THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_ROUTINE_DRIFT'; END IF;
 IF (SELECT jsonb_agg(n.nspname||'.'||p.proname||'('||pg_get_function_identity_arguments(p.oid)||')' ORDER BY n.nspname,p.proname)
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN ('private','public')
 AND p.prosrc ~ 'net\.(http_post|http_get|http_delete|http_put)') IS DISTINCT FROM '["private.edge_worker_tick_v5(p_at timestamp with time zone)","private.wake_push_worker()"]'::jsonb THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_NETWORK_SURFACE_DRIFT'; END IF;
 IF (SELECT value FROM private.marketplace_config WHERE key='match_v1_dispatch') IS DISTINCT FROM '{"owner":"Dopuna 10 2026-12-10: all relevant at once","validMinutes":1440,"tickBudgetSeconds":40,"workerNotifyPerTransaction":1000}'::jsonb THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_MATCHING_CONFIG_DRIFT'; END IF;
 IF (SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')<>1
   OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_base_url'
       AND decrypted_secret='https://fvyqqudqvizjrxaflhex.supabase.co')<>1 THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_WRONG_WORKER_BASE'; END IF;

 IF jsonb_build_object('active_legal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),
 'retention_sets',(SELECT count(*) FROM private.retention_policy_sets),'retention_rules',(SELECT count(*) FROM private.retention_policy_rules),
 'erasure_bindings',(SELECT count(*) FROM private.closure_erasure_source_v5),'export_artifacts',(SELECT count(*) FROM private.data_export_artifacts),
 'pending_export_requests',(SELECT count(*) FROM public.data_export_requests WHERE status IN ('REQUESTED','PROCESSING')),
 'closure_executing',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING')) IS DISTINCT FROM '{"active_legal":0,"retention_sets":0,"retention_rules":0,"erasure_bindings":0,"export_artifacts":0,"closure_executing":0,"pending_export_requests":0}'::jsonb
   OR private.data_export_policy_binding() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_EXPORT_OR_CLOSURE_SCOPE_CHANGED'; END IF;
IF (SELECT coalesce(jsonb_agg(jsonb_build_object(
 'jobid',CASE WHEN jobname=ANY(ARRAY['uskoci_edge_workers','uskoci_marketplace_tick','uskoci_taxonomy_postsave_tick_prod']) THEN jobid ELSE NULL END,
 'jobname',jobname,'schedule',schedule,'active',active,'username',username,'database',database,
 'nodename',nodename,'nodeport',nodeport,'command_md5',md5(command)) ORDER BY jobname COLLATE "C"),'[]'::jsonb) FROM cron.job) IS DISTINCT FROM '[{"jobid":null,"active":true,"jobname":"uskoci_cron_log_cleanup","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"23 3 * * *","username":"postgres","command_md5":"e1ee65996769996016713071bbba465c"},{"jobid":null,"active":true,"jobname":"uskoci_dispatch_drain","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"10 seconds","username":"postgres","command_md5":"5627f21aef8db0b97eb393d2674703e3"},{"jobid":4,"active":false,"jobname":"uskoci_edge_workers","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres","command_md5":"6abaf04335ccd2f8240bafcd4dbfb314"},{"jobid":3,"active":true,"jobname":"uskoci_marketplace_tick","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres","command_md5":"93518fd0382301fc76f79037123bccfc"},{"jobid":6,"active":false,"jobname":"uskoci_taxonomy_postsave_tick_prod","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres","command_md5":"df864579e0508beb405ee22e5a1617ea"}]'::jsonb
   OR (SELECT jsonb_agg(jsonb_build_object('name',tgname,'enabled',tgenabled,'definition',pg_get_triggerdef(oid,true)))
 FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass AND tgname='trg_wake_push_on_delivery') IS DISTINCT FROM '[{"name":"trg_wake_push_on_delivery","enabled":"D","definition":"CREATE TRIGGER trg_wake_push_on_delivery AFTER INSERT ON notification_deliveries REFERENCING NEW TABLE AS new_table FOR EACH STATEMENT EXECUTE FUNCTION private.trg_wake_push_worker_on_delivery()"}]'::jsonb THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_DATABASE_STATE_MISMATCH'; END IF;

 -- Inspect only the shape in the server. Never return, log, or interpolate the key.
 -- This is not authentication: the actual service-auth probe below proves admission.
 IF (SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key')<>1
   OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_worker_key'
     AND length(decrypted_secret) BETWEEN 16 AND 4096
     AND (decrypted_secret ~ '^sb_secret_[A-Za-z0-9_-]+$'
       OR decrypted_secret ~ '^[A-Za-z0-9_-]+[.][A-Za-z0-9_-]+[.][A-Za-z0-9_-]+$'))<>1 THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_SERVER_WORKER_KEY_REQUIRED'; END IF;

 IF NOT EXISTS(SELECT 1 FROM private.push_runtime_readiness
   WHERE singleton AND sender_version='PRE_V3_PUSH_READINESS_V1'
     AND observation IN ('PROBE_ENABLED','TICK_OK')
     AND observed_at<=statement_timestamp() AND observed_at>statement_timestamp()-interval '300 seconds'
     AND (observation='PROBE_ENABLED' OR last_success_at=observed_at)) THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_ACTUAL_ENABLED_PUSH_OBSERVATION_REQUIRED'; END IF;

 before_digests:=jsonb_build_object('source',private.closure_source_digest_v5(),
 'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139()); before_gates:=jsonb_build_object('active_legal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),
 'retention_sets',(SELECT count(*) FROM private.retention_policy_sets),'retention_rules',(SELECT count(*) FROM private.retention_policy_rules),
 'erasure_bindings',(SELECT count(*) FROM private.closure_erasure_source_v5),'export_artifacts',(SELECT count(*) FROM private.data_export_artifacts),
 'pending_export_requests',(SELECT count(*) FROM public.data_export_requests WHERE status IN ('REQUESTED','PROCESSING')),
 'closure_executing',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING'));
 ALTER TABLE public.notification_deliveries ENABLE TRIGGER trg_wake_push_on_delivery;
 PERFORM cron.alter_job(job_id=>4,active=>true);

 IF (SELECT coalesce(jsonb_agg(jsonb_build_object(
 'jobid',CASE WHEN jobname=ANY(ARRAY['uskoci_edge_workers','uskoci_marketplace_tick','uskoci_taxonomy_postsave_tick_prod']) THEN jobid ELSE NULL END,
 'jobname',jobname,'schedule',schedule,'active',active,'username',username,'database',database,
 'nodename',nodename,'nodeport',nodeport,'command_md5',md5(command)) ORDER BY jobname COLLATE "C"),'[]'::jsonb) FROM cron.job) IS DISTINCT FROM '[{"jobid":null,"active":true,"jobname":"uskoci_cron_log_cleanup","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"23 3 * * *","username":"postgres","command_md5":"e1ee65996769996016713071bbba465c"},{"jobid":null,"active":true,"jobname":"uskoci_dispatch_drain","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"10 seconds","username":"postgres","command_md5":"5627f21aef8db0b97eb393d2674703e3"},{"jobid":4,"active":true,"jobname":"uskoci_edge_workers","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres","command_md5":"6abaf04335ccd2f8240bafcd4dbfb314"},{"jobid":3,"active":true,"jobname":"uskoci_marketplace_tick","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres","command_md5":"93518fd0382301fc76f79037123bccfc"},{"jobid":6,"active":false,"jobname":"uskoci_taxonomy_postsave_tick_prod","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres","command_md5":"df864579e0508beb405ee22e5a1617ea"}]'::jsonb
   OR (SELECT jsonb_agg(jsonb_build_object('name',tgname,'enabled',tgenabled,'definition',pg_get_triggerdef(oid,true)))
 FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass AND tgname='trg_wake_push_on_delivery') IS DISTINCT FROM '[{"name":"trg_wake_push_on_delivery","enabled":"O","definition":"CREATE TRIGGER trg_wake_push_on_delivery AFTER INSERT ON notification_deliveries REFERENCING NEW TABLE AS new_table FOR EACH STATEMENT EXECUTE FUNCTION private.trg_wake_push_worker_on_delivery()"}]'::jsonb THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_WORKERS_STATE_MISMATCH'; END IF;

 IF (jsonb_build_object('source',private.closure_source_digest_v5(),
 'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139())->>'schema') IS DISTINCT FROM before_digests->>'schema'
   OR (jsonb_build_object('source',private.closure_source_digest_v5(),
 'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139())->>'erasure') IS NOT DISTINCT FROM before_digests->>'erasure'
   OR (jsonb_build_object('source',private.closure_source_digest_v5(),
 'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139())->>'source') IS NOT DISTINCT FROM before_digests->>'source'
   OR jsonb_build_object('active_legal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),
 'retention_sets',(SELECT count(*) FROM private.retention_policy_sets),'retention_rules',(SELECT count(*) FROM private.retention_policy_rules),
 'erasure_bindings',(SELECT count(*) FROM private.closure_erasure_source_v5),'export_artifacts',(SELECT count(*) FROM private.data_export_artifacts),
 'pending_export_requests',(SELECT count(*) FROM public.data_export_requests WHERE status IN ('REQUESTED','PROCESSING')),
 'closure_executing',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING')) IS DISTINCT FROM before_gates THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_DIGEST_OR_GATE_TRANSITION_INVALID'; END IF;
END $jobs$;
SELECT jsonb_build_object('phase','workers','observed_at',statement_timestamp(),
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
