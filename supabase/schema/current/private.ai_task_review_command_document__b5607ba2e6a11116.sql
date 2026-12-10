CREATE OR REPLACE FUNCTION private.ai_task_review_command_document(rid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('reviewId',c.review_id,'clientRequestId',c.client_request_id,'needId',c.need_id,
  'needRevision',c.need_revision,'state',case when c.state='EVALUATING' and c.lease_expires_at<statement_timestamp()
   then 'UNKNOWN_OUTCOME' else c.state end,'evaluation',c.evaluation,'published',c.published,'authoritative',true)
 from private.ai_task_review_commands c where c.review_id=rid;
$function$
