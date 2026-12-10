CREATE OR REPLACE FUNCTION private.needs_sync_taxonomy_category_trigger_fn()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
  v_leaf text;
BEGIN
  -- Typed catalog is a coordinated cutover. The existing owned binder is
  -- then the ONLY category identity writer for reviewed task revisions.
  -- Never select a SERVICE or GROUP by a legacy label/alias/slash fallback.
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
    WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT') THEN
   NEW.category_id:=NULL;
   RETURN NEW;
  END IF;
  IF NEW.category IS NOT NULL AND btrim(NEW.category) <> '' THEN
    SELECT id INTO NEW.category_id
    FROM private.work_taxonomy_categories
    WHERE canonical_key = private.taxonomy_normalize_v1(NEW.category)
      AND state <> 'RETIRED'
    ORDER BY (parent_id IS NOT NULL) DESC, created_at ASC
    LIMIT 1;

    IF NEW.category_id IS NULL THEN
      SELECT c.id INTO NEW.category_id
      FROM private.work_taxonomy_categories c
      JOIN private.work_taxonomy_aliases a ON a.category_id = c.id
      WHERE a.normalized_key = private.taxonomy_normalize_v1(NEW.category)
        AND c.state <> 'RETIRED'
      ORDER BY (c.parent_id IS NOT NULL) DESC, c.created_at ASC
      LIMIT 1;
    END IF;

    IF NEW.category_id IS NULL AND NEW.category LIKE '%/%' THEN
      v_leaf := btrim(reverse(split_part(reverse(NEW.category), '/', 1)));
      SELECT id INTO NEW.category_id
      FROM private.work_taxonomy_categories
      WHERE canonical_key = private.taxonomy_normalize_v1(v_leaf)
        AND state <> 'RETIRED'
      ORDER BY (parent_id IS NOT NULL) DESC, created_at ASC
      LIMIT 1;

      IF NEW.category_id IS NULL THEN
        SELECT c.id INTO NEW.category_id
        FROM private.work_taxonomy_categories c
        JOIN private.work_taxonomy_aliases a ON a.category_id = c.id
        WHERE a.normalized_key = private.taxonomy_normalize_v1(v_leaf)
          AND c.state <> 'RETIRED'
        ORDER BY (c.parent_id IS NOT NULL) DESC, c.created_at ASC
        LIMIT 1;
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$function$
