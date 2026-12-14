-- LAB ONLY fvyqqudqvizjrxaflhex. Exact SQL850 closed/empty surfaces and deployed closure v14.
-- Prepared source: parent root executes the reviewed probe after independent SQL850 qualification.
-- A single bounded maintenance action uses the real Vault key solely inside the HTTPS apikey header.
-- Never return the key, key hash, request headers, raw response or raw transport error.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL search_path=pg_catalog,public;
SET LOCAL timezone='UTC';
DO $closure_probe_admission$
BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
    OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
    OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
       AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
   RAISE EXCEPTION 'LAB_CLOSURE_PROBE_WRONG_TARGET';
 END IF;
 IF (SELECT extversion FROM pg_extension WHERE extname='pg_net') IS DISTINCT FROM '0.20.4'
    OR md5(pg_get_functiondef('net.http_post(text,jsonb,jsonb,jsonb,integer)'::regprocedure))
       IS DISTINCT FROM '05103078b4b36c776bc0925f4fecf8e2' THEN
   RAISE EXCEPTION 'LAB_CLOSURE_PROBE_NETWORK_API_DRIFT';
 END IF;
 -- Exact installed SQL850 service contracts and their closed early-binding gates.
 -- Closure list/three legacy bindings are shared with812; retention claim and upload binding are850.
 IF (SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,
       'definition_md5',md5(pg_get_functiondef(p.oid)),'source_md5',md5(p.prosrc),
       'owner',pg_get_userbyid(p.proowner),'acl',p.proacl::text,'kind',p.prokind,
       'settings',p.proconfig,'security_definer',p.prosecdef,'volatility',p.provolatile)
       ORDER BY p.oid::regprocedure::text COLLATE "C")
     FROM pg_proc p WHERE p.oid=ANY(ARRAY[
       'private.closure_erasure_binding_v5()'::regprocedure,
       'private.retention_agreement_binding()'::regprocedure,
       'private.retention_need_binding()'::regprocedure,
       'private.retention_upload_binding()'::regprocedure,
       'public.rpc_claim_retention_storage_action_service()'::regprocedure,
       'public.rpc_list_account_closure_work_service(integer)'::regprocedure]::oid[]))
     IS DISTINCT FROM '[{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.closure_erasure_binding_v5()","source_md5":"d6d7e7f6f108fff45a4df5126949fa04","volatility":"s","definition_md5":"6c1b9fa576fcba9754f19be2ecdf0fb5","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog","TimeZone=UTC"],"signature":"private.retention_agreement_binding()","source_md5":"89094033bdf1ac91c414cbec5d578759","volatility":"s","definition_md5":"13c3b3cc75fd91cb6ef5a450bfbd3ae7","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.retention_need_binding()","source_md5":"f176193b2af6ea5d470281e2f7e7dcaf","volatility":"s","definition_md5":"b8e6c91e074eb17ab7c3d2f705befc58","security_definer":true},{"acl":"{postgres=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.retention_upload_binding()","source_md5":"312ad18f18358da3702e1319bd7c7f26","volatility":"s","definition_md5":"369b5d84570b2f62aee621281cc44d59","security_definer":true},{"signature":"rpc_claim_retention_storage_action_service()","definition_md5":"140205fc23bacd29a9effde16ebe92c6","source_md5":"dce2772d3bf0180b0547cb785f8eb20e","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","kind":"f","settings":["search_path=pg_catalog"],"security_definer":true,"volatility":"v"},{"signature":"rpc_list_account_closure_work_service(integer)","definition_md5":"d014b13be542cfb85e18846116b0e0bb","source_md5":"602aab9015452f179596eec9ca59738a","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","kind":"f","settings":["search_path=pg_catalog"],"security_definer":true,"volatility":"s"}]'::jsonb THEN
   RAISE EXCEPTION 'LAB_CLOSURE_PROBE_SQL850_CONTRACT_DRIFT';
 END IF;
 IF (SELECT count(*) FROM cron.job WHERE jobname='uskoci_edge_workers'
       AND active=false AND schedule='* * * * *'
       AND command='select private.edge_worker_tick_v5()')<>1
    OR (SELECT count(*) FROM pg_trigger
       WHERE tgrelid='public.notification_deliveries'::regclass
       AND tgname='trg_wake_push_on_delivery' AND tgenabled='D'
       AND tgfoid='private.trg_wake_push_worker_on_delivery()'::regprocedure)<>1 THEN
   RAISE EXCEPTION 'LAB_CLOSURE_PROBE_AUTOMATIC_TRANSPORT_NOT_ISOLATED';
 END IF;
 IF (SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')<>1
    OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_base_url'
       AND decrypted_secret='https://fvyqqudqvizjrxaflhex.supabase.co')<>1
    OR (SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key')<>1
    OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_worker_key'
       AND length(decrypted_secret) BETWEEN 16 AND 4096
       AND decrypted_secret ~ '^sb_secret_[A-Za-z0-9_-]+$')<>1 THEN
   RAISE EXCEPTION 'LAB_CLOSURE_PROBE_ACTUAL_MODERN_CREDENTIAL_REQUIRED';
 END IF;
 -- An enabled handler reaches only [] and NOT_READY/POLICY_NOT_READY.
 -- Root keeps this isolated no-work/no-policy window open until response readback.
 IF EXISTS(SELECT 1 FROM public.data_export_requests)
    OR EXISTS(SELECT 1 FROM private.data_export_artifacts)
    OR EXISTS(SELECT 1 FROM private.retention_policy_sets)
    OR EXISTS(SELECT 1 FROM private.retention_policy_rules)
    OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
    OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state='EXECUTING')
    OR EXISTS(SELECT 1 FROM private.retention_storage_actions)
    OR EXISTS(SELECT 1 FROM storage.objects)
    OR private.data_export_policy_binding() IS NOT NULL
    OR private.closure_erasure_binding_v5() IS NOT NULL
    OR private.retention_need_binding() IS NOT NULL
    OR private.retention_agreement_binding() IS NOT NULL
    OR private.retention_upload_binding() IS NOT NULL
    OR private.retention_ai_source_ready() IS DISTINCT FROM false
    OR EXISTS(SELECT 1 FROM net.http_request_queue) THEN
   RAISE EXCEPTION 'LAB_CLOSURE_PROBE_SCOPE_NOT_EMPTY_AND_CLOSED';
 END IF;
END $closure_probe_admission$;

SELECT jsonb_build_object(
 'status','LAB_CLOSURE_PROBE_QUEUED',
 'queued_at',clock_timestamp(),
 'closure_request_id',net.http_post(
   url:='https://fvyqqudqvizjrxaflhex.supabase.co/functions/v1/uskoci-account-closure-worker',
   headers:=jsonb_build_object('Content-Type','application/json',
     'apikey',(SELECT decrypted_secret FROM vault.decrypted_secrets
               WHERE name='uskoci_edge_worker_key')),
   body:='{"action":"maintenance","maxSteps":1}'::jsonb,
   timeout_milliseconds:=60000
 )) AS closure_probe_dispatch;
COMMIT;

