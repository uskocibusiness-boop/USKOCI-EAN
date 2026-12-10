CREATE OR REPLACE FUNCTION private.taxonomy_turn_category_identity_v1(p_category uuid)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE ancestry AS (
  SELECT c.id,c.label,c.parent_id,ARRAY[c.id] path FROM private.work_taxonomy_categories c
   WHERE c.id=p_category AND c.state='ESTABLISHED'
  UNION ALL
  SELECT c.id,c.label,c.parent_id,a.path||c.id FROM ancestry a
   JOIN private.work_taxonomy_categories c ON c.id=a.parent_id
   WHERE c.state='ESTABLISHED' AND NOT c.id=ANY(a.path)
 ) SELECT CASE WHEN EXISTS(SELECT 1 FROM ancestry WHERE parent_id IS NULL)
  THEN encode(extensions.digest(coalesce(jsonb_agg(jsonb_build_array(id,label,parent_id)
   ORDER BY cardinality(path)),'[]'::jsonb)::text,'sha256'),'hex') END FROM ancestry;
$function$
