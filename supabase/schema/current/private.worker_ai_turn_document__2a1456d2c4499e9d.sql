CREATE OR REPLACE FUNCTION private.worker_ai_turn_document(tid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('turnId',t.turn_id,'conversationId',t.conversation_id,'clientRequestId',t.client_request_id,
  'state',case when state='PROCESSING' and lease_expires_at<statement_timestamp() then 'UNKNOWN_OUTCOME' else state end,
  'attemptId',attempt_id,'retryAllowed',false,'authoritative',true)
 from private.worker_ai_turns t where turn_id=tid;
$function$
