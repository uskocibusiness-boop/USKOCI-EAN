CREATE OR REPLACE FUNCTION private.taxonomy_need_mixed_declared_v2(p_need_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN EXISTS(SELECT 1 FROM public.needs n
  JOIN private.work_taxonomy_need_bindings_v1 b ON b.need_id=n.id
   AND b.need_revision=n.revision AND b.owner_account_id=n.requester_account_id
   AND b.category_id=n.category_id
  WHERE n.id=p_need_id AND n.execution_location_mode IN ('STATIONARY','AREA_BASED')
   AND b.result->>'status'='BOUND_NEED_REVISION_V2'
   AND b.result->'executionScopes'='["ON_SITE","REMOTE"]'::jsonb);
END
$function$
