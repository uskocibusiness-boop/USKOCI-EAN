CREATE OR REPLACE FUNCTION public.rpc_taxonomy_ai_scoped_preview_service(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT private.taxonomy_existing_ai_scoped_preview_v1(
   p_execution_location_mode,p_ai_category,p_public_description,p_explicit_required_skills)
$function$
