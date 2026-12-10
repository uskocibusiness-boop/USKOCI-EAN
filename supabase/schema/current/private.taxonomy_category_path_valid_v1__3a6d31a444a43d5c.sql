CREATE OR REPLACE FUNCTION private.taxonomy_category_path_valid_v1(p_category_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE ancestry(id,parent_id,visited) AS (
   SELECT c.id,c.parent_id,ARRAY[c.id] FROM private.work_taxonomy_categories c
    WHERE c.id=p_category_id AND c.state='ESTABLISHED'
   UNION ALL
   SELECT c.id,c.parent_id,a.visited||c.id FROM ancestry a
     JOIN private.work_taxonomy_categories c ON c.id=a.parent_id AND c.state='ESTABLISHED'
     WHERE NOT c.id=ANY(a.visited)
 )
 SELECT EXISTS(SELECT 1 FROM ancestry WHERE parent_id IS NULL)
$function$
