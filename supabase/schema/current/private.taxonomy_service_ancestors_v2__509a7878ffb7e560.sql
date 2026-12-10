CREATE OR REPLACE FUNCTION private.taxonomy_service_ancestors_v2(p_category_id uuid, p_scope text)
 RETURNS TABLE(category_id uuid, depth integer, mode_supported boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT w.category_id,w.depth,w.mode_supported
 FROM private.taxonomy_service_path_witness_v2(p_category_id,p_scope) w
 ORDER BY w.depth
$function$
