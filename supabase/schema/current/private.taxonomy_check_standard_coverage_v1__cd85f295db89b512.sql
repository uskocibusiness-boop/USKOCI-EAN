CREATE OR REPLACE FUNCTION private.taxonomy_check_standard_coverage_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM private.work_taxonomy_categories c
  JOIN private.work_taxonomy_categories p ON p.id=NEW.parent_category_id
  WHERE c.id=NEW.child_category_id AND c.parent_id=p.id
    AND c.state='ESTABLISHED' AND p.state='ESTABLISHED'
    AND EXISTS (
      SELECT 1 FROM private.work_taxonomy_category_modes cm
      JOIN private.work_taxonomy_category_modes pm
        ON pm.execution_scope=cm.execution_scope AND pm.category_id=p.id
      WHERE cm.category_id=c.id
    )
 ) THEN RAISE EXCEPTION 'TAXONOMY_COVERAGE_NOT_VERIFIED_PARENT_SCOPE'; END IF;
 RETURN NEW;
END $function$
