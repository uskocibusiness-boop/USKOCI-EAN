-- SOURCE ONLY. A small, identity-preserving part of the final V2 catalog cutover.
-- The 10.12 DEV read-only tree still has 384 active nodes; the curated fresh seed
-- has 369. This package does not retire the 15 DEV-only test nodes and is not a
-- standalone DEV deployment. Remove the guard only inside a qualified final
-- cutover with an explicit disposition for test-only signed reviews and claims.
-- Full display paths change for 24 DEV services. Only #385/#386 change
-- their direct SERVICE path witness; GROUP ancestry does not grant ability.
-- No category ID, SERVICE parent, mode or confirmed narrower claim is rewritten.
DO $source_only$ BEGIN
 RAISE EXCEPTION 'CATALOG_V2_ORG_SOURCE_ONLY_NOT_DEV_READY';
END $source_only$;

BEGIN;
SET LOCAL lock_timeout='5s';
DO $preflight$
DECLARE v_version bigint; v_affected integer;
BEGIN
 IF to_regprocedure('private.taxonomy_catalog_snapshot_v2()') IS NULL
    OR to_regprocedure('private.taxonomy_normalize_v1(text)') IS NULL
    OR to_regclass('private.work_taxonomy_worker_capabilities') IS NULL
 THEN RAISE EXCEPTION 'CATALOG_V2_ORG_SCHEMA_MISMATCH'; END IF;
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF v_version < 1 OR v_version >= 9007199254740991
    OR (SELECT auto_registration_enabled FROM private.work_taxonomy_control WHERE singleton)
 THEN RAISE EXCEPTION 'CATALOG_V2_ORG_WRITER_FENCE_INVALID'; END IF;
 IF (SELECT count(*) FROM private.work_taxonomy_categories c
      WHERE c.state='ESTABLISHED' AND
      ((c.id='a1300000-0000-4000-8000-000000000242'::uuid AND c.node_kind='GROUP' AND c.parent_id='a1300000-0000-4000-8000-000000000241'::uuid AND c.label='Tekst i prevodi') OR
       (c.id='a1300000-0000-4000-8000-000000000249'::uuid AND c.node_kind='GROUP' AND c.parent_id='a1300000-0000-4000-8000-000000000242'::uuid AND c.label='Prevođenje tekstova') OR
       (c.id='a1300000-0000-4000-8000-000000000254'::uuid AND c.node_kind='GROUP' AND c.parent_id='a1300000-0000-4000-8000-000000000242'::uuid AND c.label='Usmeno prevođenje') OR
       (c.id='a1300000-0000-4000-8000-000000000385'::uuid AND c.node_kind='SERVICE' AND c.parent_id='a1300000-0000-4000-8000-000000000216'::uuid AND c.label='Izrada tehničkih crteža i CAD dokumentacije') OR
       (c.id='a1300000-0000-4000-8000-000000000386'::uuid AND c.node_kind='SERVICE' AND c.parent_id='a1300000-0000-4000-8000-000000000199'::uuid AND c.label='Podešavanje i održavanje veb-hostinga')))=5
    AND (SELECT count(*) FROM private.work_taxonomy_categories c
      WHERE c.state='ESTABLISHED' AND c.node_kind='GROUP'
        AND c.id IN ('a1300000-0000-4000-8000-000000000075'::uuid,
                     'a1300000-0000-4000-8000-000000000188'::uuid,
                     'a1300000-0000-4000-8000-000000000241'::uuid))=3
 THEN NULL; ELSE RAISE EXCEPTION 'CATALOG_V2_ORG_PREIMAGE_DRIFT'; END IF;
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_categories c
    WHERE c.id<>'a1300000-0000-4000-8000-000000000242'::uuid
      AND c.canonical_key=private.taxonomy_normalize_v1('Pisanje i obrada tekstova'))
 THEN RAISE EXCEPTION 'CATALOG_V2_ORG_LABEL_COLLISION'; END IF;
 WITH RECURSIVE impacted(id) AS (
   SELECT c.id FROM private.work_taxonomy_categories c
   WHERE c.id IN ('a1300000-0000-4000-8000-000000000242'::uuid,
                  'a1300000-0000-4000-8000-000000000249'::uuid,
                  'a1300000-0000-4000-8000-000000000254'::uuid,
                  'a1300000-0000-4000-8000-000000000385'::uuid,
                  'a1300000-0000-4000-8000-000000000386'::uuid)
   UNION
   SELECT c.id FROM private.work_taxonomy_categories c
   JOIN impacted p ON c.parent_id=p.id WHERE c.state='ESTABLISHED'
 )
 SELECT count(*) INTO v_affected FROM impacted i
 JOIN private.work_taxonomy_categories c ON c.id=i.id WHERE c.node_kind='SERVICE';
 IF v_affected<>24 THEN RAISE EXCEPTION 'CATALOG_V2_ORG_DESCENDANT_DRIFT'; END IF;
 -- Only direct SERVICE parent changes alter the current worker witness.
 -- Existing test claims to those IDs need explicit disposition in final cutover.
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_worker_capabilities cap
    WHERE cap.category_id IN ('a1300000-0000-4000-8000-000000000385'::uuid,
                              'a1300000-0000-4000-8000-000000000386'::uuid))
 THEN RAISE EXCEPTION 'CATALOG_V2_ORG_TEST_CLAIMS_REQUIRE_DISPOSITION'; END IF;
END
$preflight$;

UPDATE private.work_taxonomy_categories
SET label='Pisanje i obrada tekstova',
    canonical_key=private.taxonomy_normalize_v1('Pisanje i obrada tekstova'),
    updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000242'::uuid;
UPDATE private.work_taxonomy_categories
SET parent_id='a1300000-0000-4000-8000-000000000241'::uuid,updated_at=clock_timestamp()
WHERE id IN ('a1300000-0000-4000-8000-000000000249'::uuid,
             'a1300000-0000-4000-8000-000000000254'::uuid);
UPDATE private.work_taxonomy_categories
SET parent_id='a1300000-0000-4000-8000-000000000075'::uuid,updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000385'::uuid;
UPDATE private.work_taxonomy_categories
SET parent_id='a1300000-0000-4000-8000-000000000188'::uuid,updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000386'::uuid;
UPDATE private.work_taxonomy_control
SET catalog_version=catalog_version+1,updated_at=clock_timestamp() WHERE singleton;

DO $postflight$
DECLARE v_snapshot jsonb;
BEGIN
 v_snapshot:=private.taxonomy_catalog_snapshot_v2();
 IF (v_snapshot->'snapshot'->'nodes') IS NULL OR
    (SELECT count(*) FROM private.work_taxonomy_categories c
      WHERE (c.id='a1300000-0000-4000-8000-000000000242'::uuid AND c.label='Pisanje i obrada tekstova' AND c.parent_id='a1300000-0000-4000-8000-000000000241'::uuid) OR
            (c.id IN ('a1300000-0000-4000-8000-000000000249'::uuid,'a1300000-0000-4000-8000-000000000254'::uuid) AND c.parent_id='a1300000-0000-4000-8000-000000000241'::uuid) OR
            (c.id='a1300000-0000-4000-8000-000000000385'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000075'::uuid) OR
            (c.id='a1300000-0000-4000-8000-000000000386'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000188'::uuid))<>5
 THEN RAISE EXCEPTION 'CATALOG_V2_ORG_POSTFLIGHT_FAILED'; END IF;
END
$postflight$;
COMMIT;
