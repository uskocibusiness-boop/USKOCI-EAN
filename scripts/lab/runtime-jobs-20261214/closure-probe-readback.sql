-- Replace __CLOSURE_REQUEST_ID__ only with the actual positive integer ID returned by closure-probe.sql.
-- Read exact request evidence and only allowlisted facts. No latest-row lookup or secret/header/body output.
BEGIN READ ONLY;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL search_path=pg_catalog,public;
SET LOCAL timezone='UTC';
WITH response AS (
 SELECT __CLOSURE_REQUEST_ID__::bigint AS request_id,r.id IS NULL AS pending,
        r.status_code,r.timed_out,r.error_msg IS NOT NULL AS transport_error,r.created AS response_created_at,
        CASE WHEN r.content IS NOT NULL AND pg_input_is_valid(r.content,'jsonb')
             THEN r.content::jsonb ELSE '{}'::jsonb END AS document,
        CASE WHEN r.content IS NOT NULL
             THEN encode(extensions.digest(convert_to(r.content,'UTF8'),'sha256'),'hex') END AS response_sha256
 FROM (SELECT 1) anchor LEFT JOIN net._http_response r ON r.id=__CLOSURE_REQUEST_ID__::bigint
), facts AS (
 SELECT *,
   (NOT pending AND status_code=200 AND timed_out IS false AND NOT transport_error
     AND document='{"kind":"DISABLED"}'::jsonb) AS authenticated_disabled,
   (NOT pending AND status_code=200 AND timed_out IS false AND NOT transport_error
     AND document='{"kind":"MAINTENANCE_CHECKED","checked":0,"verified":0,"pending":0,"closed":0,"blocked":0,"retention":{"checked":0,"verified":0,"pending":0,"blocked":0,"notReady":true}}'::jsonb)
     AS authenticated_enabled_empty_maintenance
 FROM response
)
SELECT jsonb_build_object(
 'observed_at',clock_timestamp(),
 'request_id',request_id,'pending',pending,'status_code',status_code,'timed_out',timed_out,
 'transport_error',transport_error,'response_created_at',response_created_at,'response_sha256',response_sha256,
 'kind',CASE WHEN document->>'kind' IN ('DISABLED','MAINTENANCE_CHECKED') THEN document->>'kind' END,
 'code',CASE WHEN document->>'code' IN ('SERVICE_ROLE_REQUIRED','AUTH_REQUIRED','CLOSURE_INPUT_INVALID',
              'CLOSURE_NOT_AVAILABLE','EXPORT_UNAVAILABLE','EXPORT_INVALID_RESPONSE','INVALID_REQUEST',
              'METHOD_NOT_ALLOWED') THEN document->>'code' END,
 'authenticated_disabled',authenticated_disabled,
 'authenticated_enabled_empty_maintenance',authenticated_enabled_empty_maintenance,
 'closure_counts',CASE WHEN document->>'kind'='MAINTENANCE_CHECKED'
   THEN jsonb_build_object(
     'checked',CASE WHEN document->'checked'='0'::jsonb THEN 0 END,
     'verified',CASE WHEN document->'verified'='0'::jsonb THEN 0 END,
     'pending',CASE WHEN document->'pending'='0'::jsonb THEN 0 END,
     'closed',CASE WHEN document->'closed'='0'::jsonb THEN 0 END,
     'blocked',CASE WHEN document->'blocked'='0'::jsonb THEN 0
                    WHEN document->'blocked'='1'::jsonb THEN 1 END) END,
 'retention_counts',CASE WHEN document->>'kind'='MAINTENANCE_CHECKED'
   THEN jsonb_build_object(
     'checked',CASE WHEN document->'retention'->'checked'='0'::jsonb THEN 0 END,
     'verified',CASE WHEN document->'retention'->'verified'='0'::jsonb THEN 0 END,
     'pending',CASE WHEN document->'retention'->'pending'='0'::jsonb THEN 0 END,
     'blocked',CASE WHEN document->'retention'->'blocked'='0'::jsonb THEN 0
                    WHEN document->'retention'->'blocked'='1'::jsonb THEN 1 END,
     'notReady',CASE WHEN jsonb_typeof(document->'retention'->'notReady')='boolean'
                    THEN document->'retention'->'notReady' END) END,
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
    'need_binding',private.retention_need_binding() IS NOT NULL,
    'agreement_binding',private.retention_agreement_binding() IS NOT NULL,
    'upload_binding',private.retention_upload_binding() IS NOT NULL,
    'edge_schedule_active',(SELECT active FROM cron.job WHERE jobname='uskoci_edge_workers'),
    'push_wake',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
        AND tgname='trg_wake_push_on_delivery'))
) AS closure_probe_readback
FROM facts;
COMMIT;

