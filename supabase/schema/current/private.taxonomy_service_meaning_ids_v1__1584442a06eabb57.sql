CREATE OR REPLACE FUNCTION private.taxonomy_service_meaning_ids_v1(p_label text)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
 SELECT coalesce(array_agg(DISTINCT v.category_id),ARRAY[]::uuid[])
 FROM private.work_taxonomy_service_verbs v
 JOIN private.work_taxonomy_service_scopes s
   ON s.category_id=v.category_id
 JOIN private.work_taxonomy_service_meanings m
   ON m.category_id=v.category_id
 JOIN private.work_taxonomy_categories c
   ON c.id=v.category_id
 WHERE c.state<>'RETIRED'
   AND v.normalized_action =
     split_part(private.taxonomy_normalize_v1(p_label),' ',1)
   -- A numeric quantity (e.g. "2 sobe") is task SCOPE, not a work kind.
   -- Strip it only when the remaining complete phrase is VERIFIED in the
   -- trusted scope registry; "2 automobila" cannot become "sobe".
   AND s.normalized_scope =
     regexp_replace(
       substr(private.taxonomy_normalize_v1(p_label),
              char_length(v.normalized_action)+2),
       '^[1-9][0-9]{0,2}[[:space:]]+', ''
     )
$function$
