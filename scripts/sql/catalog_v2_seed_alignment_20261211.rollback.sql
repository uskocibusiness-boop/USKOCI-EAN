-- SOURCE ONLY. Paired rollback for the six seed-alignment rows.
DO $source_only$ BEGIN
 RAISE EXCEPTION 'CATALOG_V2_ALIGNMENT_ROLLBACK_SOURCE_ONLY';
END $source_only$;

BEGIN;
SET LOCAL lock_timeout='5s';
DO $preflight$
DECLARE v_version bigint;
BEGIN
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF v_version<2 OR
    (SELECT count(*) FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED' AND (
      (c.id IN ('a1300000-0000-4000-8000-000000000060'::uuid,
                'a1300000-0000-4000-8000-000000000097'::uuid,
                'a1300000-0000-4000-8000-000000000098'::uuid)
       AND c.parent_id='a1300000-0000-4000-8000-000000000126'::uuid) OR
      (c.id='a1300000-0000-4000-8000-000000000343'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000321'::uuid) OR
      (c.id='a1300000-0000-4000-8000-000000000350'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000257'::uuid) OR
      (c.id='a1300000-0000-4000-8000-000000000118'::uuid AND c.label='Dostava paketa i dokumenata')))<>6
 THEN RAISE EXCEPTION 'CATALOG_V2_ALIGNMENT_ROLLBACK_PREIMAGE_DRIFT'; END IF;
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_worker_capabilities cap
    WHERE cap.category_id IN (
      'a1300000-0000-4000-8000-000000000060'::uuid,
      'a1300000-0000-4000-8000-000000000097'::uuid,
      'a1300000-0000-4000-8000-000000000098'::uuid,
      'a1300000-0000-4000-8000-000000000343'::uuid,
      'a1300000-0000-4000-8000-000000000350'::uuid,
      'a1300000-0000-4000-8000-000000000118'::uuid,
      'a1300000-0000-4000-8000-000000000257'::uuid))
 THEN RAISE EXCEPTION 'CATALOG_V2_ALIGNMENT_ROLLBACK_NEW_CLAIMS'; END IF;
END
$preflight$;
UPDATE private.work_taxonomy_categories SET parent_id='a1300000-0000-4000-8000-000000000055'::uuid,updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000060'::uuid;
UPDATE private.work_taxonomy_categories SET parent_id='a1300000-0000-4000-8000-000000000080'::uuid,updated_at=clock_timestamp()
WHERE id IN ('a1300000-0000-4000-8000-000000000097'::uuid,
             'a1300000-0000-4000-8000-000000000098'::uuid);
UPDATE private.work_taxonomy_categories SET parent_id='a1300000-0000-4000-8000-000000000339'::uuid,updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000343'::uuid;
UPDATE private.work_taxonomy_categories SET parent_id='a1300000-0000-4000-8000-000000000256'::uuid,updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000350'::uuid;
UPDATE private.work_taxonomy_categories
SET label='Dostava paketa',canonical_key=private.taxonomy_normalize_v1('Dostava paketa'),updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000118'::uuid;
UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=clock_timestamp() WHERE singleton;
DO $postflight$ BEGIN
 PERFORM private.taxonomy_catalog_snapshot_v2();
 IF (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') NOT IN (369,384)
 THEN RAISE EXCEPTION 'CATALOG_V2_ALIGNMENT_ROLLBACK_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
