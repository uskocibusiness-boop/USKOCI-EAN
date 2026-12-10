CREATE OR REPLACE FUNCTION private.agreement_voice_transfer_v1(a private.agreement_voice_uploads_v1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object('receipt', private.agreement_voice_document_v1(a), 'attemptId', a.attempt_id, 'path', a.storage_path, 'sha256', a.validated_sha256,
    'byteSize', a.byte_size, 'durationMs', a.duration_ms, 'dispatchState', a.dispatch_state, 'dispatchOutcome', a.dispatch_outcome);$function$
