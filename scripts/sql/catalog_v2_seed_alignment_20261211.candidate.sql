-- SOURCE ONLY: six earlier curated source/DEV organizational differences.
-- No ID or mode changes. #350 moves below broader SERVICE #257; this adds
-- a legitimate broad-ability match for forms but never widens a #350 claim.
-- Existing DEV test confirmations must be disposed of before final cutover.
DO $source_only$ BEGIN
 RAISE EXCEPTION 'CATALOG_V2_ALIGNMENT_SOURCE_ONLY_NOT_DEV_READY';
END $source_only$;

BEGIN;
SET LOCAL lock_timeout='5s';
DO $preflight$
DECLARE v_version bigint;
BEGIN
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF v_version<1 OR v_version>=9007199254740991
    OR (SELECT auto_registration_enabled FROM private.work_taxonomy_control WHERE singleton)
 THEN RAISE EXCEPTION 'CATALOG_V2_ALIGNMENT_WRITER_FENCE_INVALID'; END IF;
 IF (SELECT count(*) FROM private.work_taxonomy_categories c
     WHERE c.state='ESTABLISHED' AND c.node_kind='SERVICE' AND (
      (c.id='a1300000-0000-4000-8000-000000000060'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000055'::uuid AND c.label='Popločavanje dvorišta') OR
      (c.id='a1300000-0000-4000-8000-000000000097'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000080'::uuid AND c.label='Čišćenje snega') OR
      (c.id='a1300000-0000-4000-8000-000000000098'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000080'::uuid AND c.label='Održavanje bazena') OR
      (c.id='a1300000-0000-4000-8000-000000000343'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000339'::uuid AND c.label='Restauracija predmeta') OR
      (c.id='a1300000-0000-4000-8000-000000000350'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000256'::uuid AND c.label='Pomoć pri popunjavanju obrazaca') OR
      (c.id='a1300000-0000-4000-8000-000000000118'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000117'::uuid AND c.label='Dostava paketa')) )<>6
    OR (SELECT count(*) FROM private.work_taxonomy_categories c
        WHERE c.state='ESTABLISHED' AND c.id IN (
          'a1300000-0000-4000-8000-000000000126'::uuid,
          'a1300000-0000-4000-8000-000000000321'::uuid,
          'a1300000-0000-4000-8000-000000000257'::uuid))<>3
 THEN RAISE EXCEPTION 'CATALOG_V2_ALIGNMENT_PREIMAGE_DRIFT'; END IF;
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_categories c
     WHERE c.id<>'a1300000-0000-4000-8000-000000000118'::uuid
       AND c.canonical_key=private.taxonomy_normalize_v1('Dostava paketa i dokumenata'))
 THEN RAISE EXCEPTION 'CATALOG_V2_ALIGNMENT_LABEL_COLLISION'; END IF;
 -- Test confirmations tied to changed service witnesses, or to #257 whose
 -- coverage would gain #350, must be explicitly disposed of in final DEV cutover.
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_worker_capabilities cap
   WHERE cap.category_id IN (
    'a1300000-0000-4000-8000-000000000060'::uuid,
    'a1300000-0000-4000-8000-000000000097'::uuid,
    'a1300000-0000-4000-8000-000000000098'::uuid,
    'a1300000-0000-4000-8000-000000000343'::uuid,
    'a1300000-0000-4000-8000-000000000350'::uuid,
    'a1300000-0000-4000-8000-000000000118'::uuid,
    'a1300000-0000-4000-8000-000000000257'::uuid))
 THEN RAISE EXCEPTION 'CATALOG_V2_ALIGNMENT_TEST_CLAIMS_REQUIRE_DISPOSITION'; END IF;
END
$preflight$;

UPDATE private.work_taxonomy_categories SET parent_id='a1300000-0000-4000-8000-000000000126'::uuid,updated_at=clock_timestamp()
WHERE id IN ('a1300000-0000-4000-8000-000000000060'::uuid,
             'a1300000-0000-4000-8000-000000000097'::uuid,
             'a1300000-0000-4000-8000-000000000098'::uuid);
UPDATE private.work_taxonomy_categories SET parent_id='a1300000-0000-4000-8000-000000000321'::uuid,updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000343'::uuid;
UPDATE private.work_taxonomy_categories SET parent_id='a1300000-0000-4000-8000-000000000257'::uuid,updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000350'::uuid;
UPDATE private.work_taxonomy_categories
SET label='Dostava paketa i dokumenata',canonical_key=private.taxonomy_normalize_v1('Dostava paketa i dokumenata'),updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000118'::uuid;
UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=clock_timestamp() WHERE singleton;
DO $postflight$
DECLARE v_snapshot jsonb;
BEGIN
 v_snapshot:=private.taxonomy_catalog_snapshot_v2();
 IF (SELECT count(*) FROM private.work_taxonomy_categories c
     WHERE (c.id IN ('a1300000-0000-4000-8000-000000000060'::uuid,
                     'a1300000-0000-4000-8000-000000000097'::uuid,
                     'a1300000-0000-4000-8000-000000000098'::uuid)
            AND c.parent_id='a1300000-0000-4000-8000-000000000126'::uuid) OR
           (c.id='a1300000-0000-4000-8000-000000000343'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000321'::uuid) OR
           (c.id='a1300000-0000-4000-8000-000000000350'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000257'::uuid) OR
           (c.id='a1300000-0000-4000-8000-000000000118'::uuid AND c.label='Dostava paketa i dokumenata'))<>6
    OR v_snapshot->'snapshot'->'nodes' IS NULL
 THEN RAISE EXCEPTION 'CATALOG_V2_ALIGNMENT_POSTFLIGHT_FAILED'; END IF;
END
$postflight$;
COMMIT;
