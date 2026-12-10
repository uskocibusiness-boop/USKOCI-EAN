CREATE OR REPLACE FUNCTION public.rpc_taxonomy_ai_catalog_context_service(p_execution_location_mode text, p_limit integer DEFAULT 80, p_after_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT private.taxonomy_ai_catalog_context_v1(
  p_execution_location_mode,p_limit,p_after_key
 )
$function$
