CREATE OR REPLACE FUNCTION private.agreement_exact_location_applicable_v1(p_agreement_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT EXISTS(SELECT 1 FROM public.agreements a JOIN public.needs n ON n.id=a.need_id
  LEFT JOIN public.agreement_versions first_version ON first_version.agreement_id=a.id AND first_version.version=1
  LEFT JOIN public.agreement_versions current_version ON current_version.agreement_id=a.id AND current_version.version=a.current_version
  WHERE a.id=p_agreement_id AND n.execution_location_mode IS DISTINCT FROM 'REMOTE'
   AND coalesce((SELECT e.mode='PHYSICAL' FROM public.agreement_execution e WHERE e.agreement_id=a.id),
       n.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED'),false)
   AND NOT EXISTS(SELECT 1 FROM public.agreement_execution e WHERE e.agreement_id=a.id AND e.mode='REMOTE')
   AND CASE WHEN (n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE')) OR first_version.terms ? 'executionScope' OR current_version.terms ? 'executionScope'
      THEN first_version.terms->>'executionScope'='ON_SITE' AND current_version.terms->>'executionScope'='ON_SITE'
       AND EXISTS(SELECT 1 FROM public.agreement_execution e WHERE e.agreement_id=a.id AND e.agreement_version=a.current_version AND e.mode='PHYSICAL')
      ELSE true END);
$function$
