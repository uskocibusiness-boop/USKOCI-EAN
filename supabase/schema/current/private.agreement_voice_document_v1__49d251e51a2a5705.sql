CREATE OR REPLACE FUNCTION private.agreement_voice_document_v1(a private.agreement_voice_uploads_v1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object('accountId', a.account_id, 'agreementId', a.agreement_id, 'agreementVersion', a.agreement_version, 'clientRequestId', a.client_request_id,
    'assetId', a.id, 'state', a.state, 'attachedMessageId', a.attached_message_id,
    'voice', case when a.state = 'READY' then jsonb_build_object('assetId', a.id, 'durationMs', a.duration_ms, 'byteSize', a.byte_size, 'contentType', 'audio/mp4') else null end,
    'authoritative', true);$function$
