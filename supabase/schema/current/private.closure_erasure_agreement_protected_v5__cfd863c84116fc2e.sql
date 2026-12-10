CREATE OR REPLACE FUNCTION private.closure_erasure_agreement_protected_v5(g uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select exists(select 1 from public.agreement_execution where agreement_id=g and problem_opened_at is not null)
 or exists(select 1 from private.safety_reports where agreement_id=g)
 or exists(select 1 from private.support_cases_v5 where context->>'kind'='AGREEMENT' and context->>'id'=g::text)
 or exists(select 1 from private.support_evidence_v5 where source_kind='AGREEMENT' and source_id=g);
$function$
