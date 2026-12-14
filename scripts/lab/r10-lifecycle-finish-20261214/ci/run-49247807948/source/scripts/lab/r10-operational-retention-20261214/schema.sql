-- Add one closed terminal receipt shape to the existing table. Every existing
-- MESSAGE admission validation/authorization uniqueness/claim constraint remains in force.
-- The existing opportunity producer is admitted only for its exact WORKER shape;
-- all common target/device/revision/deadline fields below remain mandatory.
ALTER TABLE public.notification_push_attempts
 DROP CONSTRAINT push_single_target_shape_v1,
 ADD CONSTRAINT push_single_target_shape_v1 CHECK (
 (single_target_admission IS NULL OR COALESCE(jsonb_typeof(single_target_admission) = 'object'::text AND single_target_admission ?& ARRAY['schema'::text, 'authorizationId'::text, 'recipientAccountId'::text, 'recipientRole'::text, 'eventId'::text, 'eventType'::text, 'deviceId'::text, 'deviceRevision'::text, 'boundSessionId'::text, 'expiresAt'::text, 'receiptDeadline'::text] AND (single_target_admission - ARRAY['schema'::text, 'authorizationId'::text, 'recipientAccountId'::text, 'recipientRole'::text, 'eventId'::text, 'eventType'::text, 'deviceId'::text, 'deviceRevision'::text, 'boundSessionId'::text, 'expiresAt'::text, 'receiptDeadline'::text]) = '{}'::jsonb AND (single_target_admission ->> 'schema'::text) = 'PUSH_SINGLE_TARGET_V1'::text AND (((single_target_admission ->> 'eventType'::text) = 'MESSAGE_RECEIVED'::text AND ((single_target_admission ->> 'recipientRole'::text) = ANY (ARRAY['REQUESTER'::text, 'WORKER'::text]))) OR ((single_target_admission ->> 'eventType'::text) = 'OPPORTUNITY_AVAILABLE'::text AND (single_target_admission ->> 'recipientRole'::text) = 'WORKER'::text)) AND jsonb_typeof(single_target_admission -> 'authorizationId'::text) = 'string'::text AND (single_target_admission ->> 'authorizationId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'recipientAccountId'::text) = 'string'::text AND (single_target_admission ->> 'recipientAccountId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'eventId'::text) = 'string'::text AND (single_target_admission ->> 'eventId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'deviceId'::text) = 'string'::text AND (single_target_admission ->> 'deviceId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'boundSessionId'::text) = 'string'::text AND (single_target_admission ->> 'boundSessionId'::text) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'::text AND jsonb_typeof(single_target_admission -> 'deviceRevision'::text) = 'number'::text AND (single_target_admission ->> 'deviceRevision'::text) ~ '^[0-9]+$'::text AND jsonb_typeof(single_target_admission -> 'expiresAt'::text) = 'string'::text AND isfinite((single_target_admission ->> 'expiresAt'::text)::timestamp with time zone) AND jsonb_typeof(single_target_admission -> 'receiptDeadline'::text) = 'string'::text AND isfinite((single_target_admission ->> 'receiptDeadline'::text)::timestamp with time zone), false))
 OR (COALESCE(jsonb_typeof(single_target_admission)='object'
 AND single_target_admission ?& ARRAY['schema','authorizationId','inputSha256']
 AND(single_target_admission-ARRAY['schema','authorizationId','inputSha256'])='{}'::jsonb
 AND single_target_admission->>'schema'='PUSH_SINGLE_TARGET_RETIRED_V1'
 AND jsonb_typeof(single_target_admission->'authorizationId')='string'
 AND(single_target_admission->>'authorizationId')~'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
 AND jsonb_typeof(single_target_admission->'inputSha256')='string'
 AND(single_target_admission->>'inputSha256')~'^[0-9a-f]{64}$'
 AND single_target_authorization_id IS NOT NULL
 AND single_target_authorization_id::text=single_target_admission->>'authorizationId'
 AND single_target_claimed_at IS NOT NULL
 AND transport_state IN('PROVIDER_ACCEPTED','FINAL','UNKNOWN','SUPPRESSED')
 AND device_id IS NULL AND device_revision IS NULL AND provider_ticket_id IS NULL AND error_code IS NULL
 AND lease_id IS NULL AND lease_until IS NULL AND next_attempt_at IS NULL
 AND ticket_received_at IS NULL AND receipt_checked_at IS NULL AND last_claimed_at IS NULL
 AND rejected_ticket_ids='{}'::text[],false)));

-- The four age scans use server-created rows. No queue, timer or table is added.
CREATE INDEX retention_operational_audit_created_idx ON private.marketplace_audit_log(created_at,id)
 WHERE event_type IN('DATA_EXPORT_REQUESTED','DATA_EXPORT_PROCESSING','DATA_EXPORT_READY','DATA_EXPORT_ATTEMPT_FAILED','DATA_EXPORT_ARTIFACT_DELETED','DATA_EXPORT_CLEANUP_RETRY','DATA_EXPORT_EXPIRED','DATA_EXPORT_CANCELLED','DATA_EXPORT_REVOKED','DATA_EXPORT_DOWNLOAD_AUTHORIZED','RETENTION_JOB_CLAIMED','RETENTION_DELETE_COMPLETED','RETENTION_DELETE_DEFERRED','RETENTION_LEGAL_CONSENT_DELETED','ACCOUNT_BLOCKED','ACCOUNT_UNBLOCKED');
CREATE INDEX retention_operational_push_created_idx ON public.notification_push_attempts(created_at,id)
 WHERE transport_state IN('PROVIDER_ACCEPTED','FINAL','UNKNOWN','SUPPRESSED')
 AND(single_target_admission->>'schema') IS DISTINCT FROM 'PUSH_SINGLE_TARGET_RETIRED_V1';
CREATE INDEX retention_operational_delivery_created_idx ON public.notification_deliveries(created_at,id)
 WHERE channel='PUSH' AND(title<>'' OR body<>'');
CREATE INDEX retention_operational_access_created_idx ON private.support_operator_audit_v5(created_at,id)
 WHERE action IN('DETAIL_READ','MEDIA_READ','MARK_READ','INBOX_OPERATOR','INBOX_SAFETY');
