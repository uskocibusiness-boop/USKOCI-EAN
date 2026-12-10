CREATE OR REPLACE FUNCTION private.support_decision_document_v5(d private.support_decisions_v5)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('id',d.id,'caseId',d.case_id,'caseRevision',d.case_revision,'outcome',d.outcome,'reasonCode',d.reason_code,
 'explanation',d.explanation,'effect',d.effect,'evidenceIds',to_jsonb(d.evidence_ids),'priorDecisionId',d.prior_decision_id,'createdAt',d.created_at,'reviewType',case when d.prior_decision_id is null then 'INITIAL' else 'RECONSIDERATION' end)
$function$
