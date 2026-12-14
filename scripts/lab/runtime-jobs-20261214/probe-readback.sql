-- Root must replace __PUSH_REQUEST_ID__ and __EXPORT_REQUEST_ID__ with the two actual
-- positive integer request IDs returned by probe.sql. No guessed or latest-row lookup.
-- Return only allowlisted response facts; never content, headers or raw error messages.
BEGIN READ ONLY;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL search_path=pg_catalog,public;
SET LOCAL timezone='UTC';

WITH expected(label,request_id) AS (
 VALUES ('PUSH_PROBE',__PUSH_REQUEST_ID__::bigint),
        ('EXPORT_EMPTY_TICK',__EXPORT_REQUEST_ID__::bigint)
), responses AS (
 SELECT e.label,e.request_id,r.id IS NULL AS pending,r.status_code,r.timed_out,
        r.error_msg IS NOT NULL AS transport_error,
        CASE WHEN r.content IS NOT NULL AND pg_input_is_valid(r.content,'jsonb')
             THEN r.content::jsonb ELSE '{}'::jsonb END AS document,
        CASE WHEN r.content IS NOT NULL
             THEN encode(extensions.digest(convert_to(r.content,'UTF8'),'sha256'),'hex') END AS response_sha256
 FROM expected e LEFT JOIN net._http_response r ON r.id=e.request_id
)
SELECT jsonb_build_object(
 'observed_at',clock_timestamp(),
 'responses',(SELECT jsonb_agg(jsonb_build_object(
   'label',label,'request_id',request_id,'pending',pending,'status_code',status_code,
   'timed_out',timed_out,'transport_error',transport_error,'response_sha256',response_sha256,
   'kind',CASE WHEN document->>'kind' IN ('READINESS_RECORDED','TICK_COMPLETED','DISABLED','BUSY')
               THEN document->>'kind' END,
   'enabled',CASE WHEN jsonb_typeof(document->'enabled')='boolean' THEN document->'enabled' END,
   'code',CASE WHEN document->>'code' IN ('FORBIDDEN','AUTH_REQUIRED','EXPORT_UNAVAILABLE',
               'EXPORT_INVALID_RESPONSE','INVALID_REQUEST','METHOD_NOT_ALLOWED','EXPORT_REQUEST_INVALID')
               THEN document->>'code' END) ORDER BY label) FROM responses),
 'push_observation',(SELECT jsonb_build_object('sender_version',sender_version,
    'observation',observation,'observed_at',observed_at,'last_success_at',last_success_at)
    FROM private.push_runtime_readiness WHERE singleton),
 'surfaces',jsonb_build_object(
    'export_requests',(SELECT count(*) FROM public.data_export_requests),
    'export_artifacts',(SELECT count(*) FROM private.data_export_artifacts),
    'storage_objects',(SELECT count(*) FROM storage.objects),
    'policy_sets',(SELECT count(*) FROM private.retention_policy_sets),
    'policy_rules',(SELECT count(*) FROM private.retention_policy_rules),
    'erasure_bindings',(SELECT count(*) FROM private.closure_erasure_source_v5),
    'closure_executing',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING'),
    'retention_storage',(SELECT count(*) FROM private.retention_storage_actions),
    'source_ready',private.retention_ai_source_ready(),
    'export_binding',private.data_export_policy_binding() IS NOT NULL,
    'closure_binding',private.closure_erasure_binding_v5() IS NOT NULL,
    'edge_schedule_active',(SELECT active FROM cron.job WHERE jobname='uskoci_edge_workers'),
    'push_wake',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
        AND tgname='trg_wake_push_on_delivery'))
) AS worker_probe_readback;
COMMIT;
