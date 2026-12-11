-- SOURCE ONLY rollback paired with catalog_v2_org_rationalization_20261211.candidate.sql.
-- Restores only the five exact DEV preimage rows; no test claim or review is recreated.
DO $source_only$ BEGIN
 RAISE EXCEPTION 'CATALOG_V2_ORG_ROLLBACK_SOURCE_ONLY';
END $source_only$;

BEGIN;
SET LOCAL lock_timeout='5s';
DO $preflight$
DECLARE v_version bigint;
BEGIN
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF v_version<2 OR
    (SELECT count(*) FROM private.work_taxonomy_categories c
      WHERE c.state='ESTABLISHED' AND
      ((c.id='a1300000-0000-4000-8000-000000000242'::uuid AND c.node_kind='GROUP' AND c.label='Pisanje i obrada tekstova' AND c.parent_id='a1300000-0000-4000-8000-000000000241'::uuid) OR
       (c.id IN ('a1300000-0000-4000-8000-000000000249'::uuid,'a1300000-0000-4000-8000-000000000254'::uuid) AND c.node_kind='GROUP' AND c.parent_id='a1300000-0000-4000-8000-000000000241'::uuid) OR
       (c.id='a1300000-0000-4000-8000-000000000385'::uuid AND c.node_kind='SERVICE' AND c.parent_id='a1300000-0000-4000-8000-000000000075'::uuid) OR
       (c.id='a1300000-0000-4000-8000-000000000386'::uuid AND c.node_kind='SERVICE' AND c.parent_id='a1300000-0000-4000-8000-000000000188'::uuid)))<>5
 THEN RAISE EXCEPTION 'CATALOG_V2_ORG_ROLLBACK_PREIMAGE_DRIFT'; END IF;
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_worker_capabilities cap
    WHERE cap.category_id IN ('a1300000-0000-4000-8000-000000000385'::uuid,
                              'a1300000-0000-4000-8000-000000000386'::uuid))
 THEN RAISE EXCEPTION 'CATALOG_V2_ORG_ROLLBACK_NEW_CLAIMS'; END IF;
END
$preflight$;

UPDATE private.work_taxonomy_categories
SET parent_id='a1300000-0000-4000-8000-000000000242'::uuid,updated_at=clock_timestamp()
WHERE id IN ('a1300000-0000-4000-8000-000000000249'::uuid,
             'a1300000-0000-4000-8000-000000000254'::uuid);
UPDATE private.work_taxonomy_categories
SET parent_id='a1300000-0000-4000-8000-000000000216'::uuid,updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000385'::uuid;
UPDATE private.work_taxonomy_categories
SET parent_id='a1300000-0000-4000-8000-000000000199'::uuid,updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000386'::uuid;
UPDATE private.work_taxonomy_categories
SET label='Tekst i prevodi',canonical_key=private.taxonomy_normalize_v1('Tekst i prevodi'),updated_at=clock_timestamp()
WHERE id='a1300000-0000-4000-8000-000000000242'::uuid;
UPDATE private.work_taxonomy_control
SET catalog_version=catalog_version+1,updated_at=clock_timestamp() WHERE singleton;
DO $postflight$ BEGIN
 PERFORM private.taxonomy_catalog_snapshot_v2();
 IF (SELECT count(*) FROM private.work_taxonomy_categories c
      WHERE (c.id='a1300000-0000-4000-8000-000000000242'::uuid AND c.label='Tekst i prevodi') OR
            (c.id IN ('a1300000-0000-4000-8000-000000000249'::uuid,'a1300000-0000-4000-8000-000000000254'::uuid) AND c.parent_id='a1300000-0000-4000-8000-000000000242'::uuid) OR
            (c.id='a1300000-0000-4000-8000-000000000385'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000216'::uuid) OR
            (c.id='a1300000-0000-4000-8000-000000000386'::uuid AND c.parent_id='a1300000-0000-4000-8000-000000000199'::uuid))<>5
 THEN RAISE EXCEPTION 'CATALOG_V2_ORG_ROLLBACK_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
