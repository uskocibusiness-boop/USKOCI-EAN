-- SOURCE ONLY: reconcile two object-only V2 families with their existing service.
-- A wardrobe, bed, table or dresser changes the furniture item, not assembly
-- competence. A sofa or mattress changes the item, not deep-cleaning competence.
-- The retained service IDs already cover the same ON_SITE scope. Historical IDs
-- stay present and point to their surviving service; no user data is rewritten.
-- Recheck the live catalog and every typed category reference before application.
BEGIN;
SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SET LOCAL lock_timeout = '5s';

CREATE TEMP TABLE taxonomy_object_leaf_merge (
  retired_id uuid PRIMARY KEY,
  retained_id uuid NOT NULL,
  retired_label text NOT NULL,
  retained_label text NOT NULL
) ON COMMIT DROP;
INSERT INTO taxonomy_object_leaf_merge VALUES
 ('a1300000-0000-4000-8000-000000000063','a1300000-0000-4000-8000-000000000062','Sastavljanje ormara','Sastavljanje nameštaja'),
 ('a1300000-0000-4000-8000-000000000064','a1300000-0000-4000-8000-000000000062','Sastavljanje kreveta','Sastavljanje nameštaja'),
 ('a1300000-0000-4000-8000-000000000065','a1300000-0000-4000-8000-000000000062','Sastavljanje stolova','Sastavljanje nameštaja'),
 ('a1300000-0000-4000-8000-000000000066','a1300000-0000-4000-8000-000000000062','Sastavljanje komoda','Sastavljanje nameštaja'),
 ('a1300000-0000-4000-8000-000000000090','a1300000-0000-4000-8000-000000000089','Dubinsko čišćenje sofa','Dubinsko čišćenje nameštaja i dušeka'),
 ('a1300000-0000-4000-8000-000000000091','a1300000-0000-4000-8000-000000000089','Dubinsko čišćenje dušeka','Dubinsko čišćenje nameštaja i dušeka');

DO $reconcile$
DECLARE
  v_ids uuid[];
  v_version bigint;
  v_before integer;
  v_found boolean;
  v_ref record;
BEGIN
  -- The catalog writer's transaction fence and fresh source catalog state.
  SELECT catalog_version + 1 INTO STRICT v_version
    FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
  SELECT count(*) INTO v_before FROM private.work_taxonomy_categories
    WHERE state='ESTABLISHED';
  SELECT array_agg(retired_id) INTO v_ids FROM taxonomy_object_leaf_merge;
  IF (SELECT count(*) FROM taxonomy_object_leaf_merge) <> 6 OR
     EXISTS (
       SELECT 1 FROM taxonomy_object_leaf_merge m
       LEFT JOIN private.work_taxonomy_categories old ON old.id=m.retired_id
       LEFT JOIN private.work_taxonomy_categories keep ON keep.id=m.retained_id
       WHERE old.state IS DISTINCT FROM 'ESTABLISHED' OR old.node_kind IS DISTINCT FROM 'SERVICE'
          OR old.label IS DISTINCT FROM m.retired_label OR old.parent_id IS DISTINCT FROM m.retained_id
          OR keep.state IS DISTINCT FROM 'ESTABLISHED' OR keep.node_kind IS DISTINCT FROM 'SERVICE'
          OR keep.label IS DISTINCT FROM m.retained_label
          OR EXISTS (SELECT 1 FROM private.work_taxonomy_categories child
                     WHERE child.parent_id=old.id AND child.state='ESTABLISHED')
          OR (SELECT array_agg(execution_scope ORDER BY execution_scope)
                FROM private.work_taxonomy_category_modes WHERE category_id=old.id)
             IS DISTINCT FROM ARRAY['ON_SITE']::text[]
          OR (SELECT array_agg(execution_scope ORDER BY execution_scope)
                FROM private.work_taxonomy_category_modes WHERE category_id=keep.id)
             IS DISTINCT FROM ARRAY['ON_SITE']::text[]
     ) THEN RAISE EXCEPTION 'TAXONOMY_OBJECT_LEAF_PREIMAGE_CHANGED'; END IF;

  -- Include non-FK category columns (bindings, confirmed modes and capacity),
  -- not just the declared foreign keys. Modes are retained as historical facts;
  -- audit is historical. Any other current reference needs its own migration.
  FOR v_ref IN
    SELECT n.nspname, c.relname, a.attname
    FROM pg_catalog.pg_attribute a
    JOIN pg_catalog.pg_class c ON c.oid=a.attrelid
    JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
    WHERE a.atttypid='uuid'::regtype AND a.attnum>0 AND NOT a.attisdropped
      AND c.relkind IN ('r','p') AND n.nspname IN ('private','public')
      AND (a.attname LIKE '%category%' OR a.attname IN ('source_id','target_id','parent_id','superseded_by'))
      AND NOT (n.nspname='private' AND c.relname='work_taxonomy_category_modes')
      AND NOT (n.nspname='private' AND c.relname='work_taxonomy_audit')
      AND NOT (n.nspname='private' AND c.relname='work_taxonomy_categories' AND a.attname='id')
  LOOP
    EXECUTE format('SELECT EXISTS(SELECT 1 FROM %I.%I WHERE %I = ANY($1))',
                   v_ref.nspname,v_ref.relname,v_ref.attname)
      INTO v_found USING v_ids;
    IF v_found THEN
      RAISE EXCEPTION 'TAXONOMY_OBJECT_LEAF_REFERENCED: %.%.%',
        v_ref.nspname,v_ref.relname,v_ref.attname;
    END IF;
  END LOOP;

  -- Signed catalog plans may hold an ID inside JSON even without a typed FK.
  -- A new pending plan needs a separate receipt-preserving reconciliation.
  IF EXISTS (
    SELECT 1 FROM private.work_taxonomy_review_batches_v1 b
    JOIN taxonomy_object_leaf_merge m
      ON b.plans::text LIKE '%'||m.retired_id::text||'%'
      OR b.result::text LIKE '%'||m.retired_id::text||'%'
  ) THEN RAISE EXCEPTION 'TAXONOMY_OBJECT_LEAF_SIGNED_PLAN_REFERENCED'; END IF;

  UPDATE private.work_taxonomy_categories old
     SET state='RETIRED', superseded_by=m.retained_id,
         catalog_version=v_version, updated_at=statement_timestamp()
    FROM taxonomy_object_leaf_merge m WHERE old.id=m.retired_id;
  INSERT INTO private.work_taxonomy_audit
    (action,category_id,normalized_key,catalog_version,source_ref)
  SELECT 'MERGED',m.retired_id,private.taxonomy_normalize_v1(m.retired_label),
         v_version,'OBJECT_ONLY_V2:'||m.retained_id::text
    FROM taxonomy_object_leaf_merge m;
  UPDATE private.work_taxonomy_control
     SET catalog_version=v_version,updated_at=statement_timestamp() WHERE singleton;
  IF (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> v_before-6
     OR EXISTS (SELECT 1 FROM taxonomy_object_leaf_merge m
       JOIN private.work_taxonomy_categories c ON c.id=m.retired_id
       WHERE c.state<>'RETIRED' OR c.superseded_by IS DISTINCT FROM m.retained_id)
  THEN RAISE EXCEPTION 'TAXONOMY_OBJECT_LEAF_POSTFLIGHT'; END IF;
END
$reconcile$;
COMMIT;
