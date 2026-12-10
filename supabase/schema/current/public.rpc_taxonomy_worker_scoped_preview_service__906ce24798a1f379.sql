CREATE OR REPLACE FUNCTION public.rpc_taxonomy_worker_scoped_preview_service(p_execution_location_mode text, p_skill_label text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT private.taxonomy_worker_scoped_capability_preview_v1(
   p_execution_location_mode,p_skill_label)
$function$
