-- LAB ONLY fvyqqudqvizjrxaflhex. Prepared source; root executes the reviewed bytes.
-- Two bounded existing actions: push probe (no claim/provider call), empty export tick.
-- The actual Vault key stays inside PostgreSQL and the HTTPS apikey header.
-- No secret value/hash, request header, policy, Cron or source-attestation write is returned.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL search_path=pg_catalog,public;
SET LOCAL timezone='UTC';
DO $probe_admission$
BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
    OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
    OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
       AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
   RAISE EXCEPTION 'LAB_WORKER_PROBE_WRONG_TARGET';
 END IF;
 IF (SELECT extversion FROM pg_extension WHERE extname='pg_net') IS DISTINCT FROM '0.20.4'
    OR md5(pg_get_functiondef('net.http_post(text,jsonb,jsonb,jsonb,integer)'::regprocedure))
       IS DISTINCT FROM '05103078b4b36c776bc0925f4fecf8e2' THEN
   RAISE EXCEPTION 'LAB_WORKER_PROBE_NETWORK_API_DRIFT';
 END IF;
 -- These exact three RPC contracts are identical in original native812 and clean850 object maps.
 -- Pin all original routine authority metadata and both body/full-definition hashes.
 IF (SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,
       'definition_md5',md5(pg_get_functiondef(p.oid)),'source_md5',md5(p.prosrc),
       'owner',pg_get_userbyid(p.proowner),'acl',p.proacl::text,'kind',p.prokind,
       'settings',p.proconfig,'security_definer',p.prosecdef,'volatility',p.provolatile)
       ORDER BY p.oid::regprocedure::text COLLATE "C")
     FROM pg_proc p WHERE p.oid=ANY(ARRAY[
       'public.rpc_claim_data_export(uuid,uuid)'::regprocedure,
       'public.rpc_claim_data_export_cleanup(uuid,uuid)'::regprocedure,
       'public.rpc_record_push_readiness(text,text)'::regprocedure]::oid[]))
     IS DISTINCT FROM '[{"acl":"{postgres=X/postgres,service_role=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"rpc_claim_data_export(uuid,uuid)","source_md5":"e756c199dc01ffd649d4dd9704acb926","volatility":"v","definition_md5":"9ba9e6295ccfa2c00d87b527c12ea4fe","security_definer":true},{"acl":"{postgres=X/postgres,service_role=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"rpc_claim_data_export_cleanup(uuid,uuid)","source_md5":"89b9b8d1565a30e5fb8ea287f8ddce3c","volatility":"v","definition_md5":"bf9da37b252ce1013c405098ed5b6d8f","security_definer":true},{"acl":"{postgres=X/postgres,service_role=X/postgres}","kind":"f","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"rpc_record_push_readiness(text,text)","source_md5":"797371f07c9b7470814aadae50cb9f5c","volatility":"v","definition_md5":"4bee40d9c2f3412a994adc593dee9bb9","security_definer":true}]'::jsonb THEN
   RAISE EXCEPTION 'LAB_WORKER_PROBE_RPC_CONTRACT_DRIFT';
 END IF;
 IF (SELECT count(*) FROM cron.job WHERE jobname='uskoci_edge_workers'
       AND active=false AND schedule='* * * * *'
       AND command='select private.edge_worker_tick_v5()')<>1
    OR (SELECT count(*) FROM pg_trigger
       WHERE tgrelid='public.notification_deliveries'::regclass
       AND tgname='trg_wake_push_on_delivery' AND tgenabled='D'
       AND tgfoid='private.trg_wake_push_worker_on_delivery()'::regprocedure)<>1 THEN
   RAISE EXCEPTION 'LAB_WORKER_PROBE_AUTOMATIC_TRANSPORT_NOT_ISOLATED';
 END IF;
 IF (SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')<>1
    OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_base_url'
       AND decrypted_secret='https://fvyqqudqvizjrxaflhex.supabase.co')<>1
    OR (SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key')<>1
    OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_worker_key'
       AND length(decrypted_secret) BETWEEN 16 AND 4096
       AND decrypted_secret ~ '^sb_secret_[A-Za-z0-9_-]+$')<>1 THEN
   RAISE EXCEPTION 'LAB_WORKER_PROBE_ACTUAL_MODERN_CREDENTIAL_REQUIRED';
 END IF;
 -- No accepted work or enabled privacy writer may appear during the root-owned probe window.
 -- In particular, empty export requests/artifacts make both original claim RPCs return NONE.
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
    OR private.retention_ai_source_ready() IS DISTINCT FROM false
    OR EXISTS(SELECT 1 FROM net.http_request_queue) THEN
   RAISE EXCEPTION 'LAB_WORKER_PROBE_SCOPE_NOT_EMPTY_AND_CLOSED';
 END IF;
END $probe_admission$;
SELECT jsonb_build_object(
 'phase','LAB_EXISTING_WORKER_AUTH_PROBES',
 'queued_at',clock_timestamp(),
 'push_request_id',net.http_post(
    url:='https://fvyqqudqvizjrxaflhex.supabase.co/functions/v1/uskoci-push-transport',
    body:='{"action":"probe"}'::jsonb,
    headers:=jsonb_build_object('Content-Type','application/json','apikey',
       (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='uskoci_edge_worker_key')),
    timeout_milliseconds:=60000),
 'export_request_id',net.http_post(
    url:='https://fvyqqudqvizjrxaflhex.supabase.co/functions/v1/uskoci-data-export-worker',
    body:='{"action":"tick"}'::jsonb,
    headers:=jsonb_build_object('Content-Type','application/json','apikey',
       (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='uskoci_edge_worker_key')),
    timeout_milliseconds:=60000)
) AS worker_auth_probes;
COMMIT;
