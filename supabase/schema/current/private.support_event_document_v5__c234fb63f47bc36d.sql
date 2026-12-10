CREATE OR REPLACE FUNCTION private.support_event_document_v5(e private.support_events_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('id',e.id,'caseId',e.case_id,'sequence',e.sequence::text,'kind',e.kind,'authorRole',e.author_role,
 'body',case when e.kind='SAFETY_REPORT' then (select r.narrative from private.safety_reports r join private.support_cases_v5 c on c.safety_report_id=r.id where c.id=e.case_id) else e.body end,
 'createdAt',e.created_at,'decisionId',e.decision_id,'appealId',e.appeal_id)
$function$
