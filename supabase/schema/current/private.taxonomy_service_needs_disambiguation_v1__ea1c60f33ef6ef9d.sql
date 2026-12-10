CREATE OR REPLACE FUNCTION private.taxonomy_service_needs_disambiguation_v1(p_label text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
 SELECT EXISTS (
   SELECT 1 FROM private.work_taxonomy_service_verbs v
   JOIN private.work_taxonomy_categories c ON c.id=v.category_id
   WHERE c.state<>'RETIRED'
     AND v.normalized_action=split_part(private.taxonomy_normalize_v1(p_label),' ',1)
 )
$function$
