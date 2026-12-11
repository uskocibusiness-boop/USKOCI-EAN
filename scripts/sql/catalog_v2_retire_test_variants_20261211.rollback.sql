-- SOURCE ONLY. Reverses only the 15 state changes, never recreates test data.
DO $source_only$ BEGIN
 RAISE EXCEPTION 'CATALOG_V2_VARIANTS_ROLLBACK_SOURCE_ONLY';
END $source_only$;

BEGIN;
SET LOCAL lock_timeout='5s';
DO $preflight$
DECLARE v_version bigint;
BEGIN
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF v_version<2 OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED')<>369
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='RETIRED'
        AND id IN (SELECT ('a1300000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid
                   FROM unnest(ARRAY[82,83,84,90,91,107,109,119,219,220,222,63,64,65,66]) n))<>15
 THEN RAISE EXCEPTION 'CATALOG_V2_VARIANTS_ROLLBACK_PREIMAGE_DRIFT'; END IF;
END
$preflight$;
UPDATE private.work_taxonomy_categories SET state='ESTABLISHED',updated_at=clock_timestamp()
WHERE state='RETIRED' AND id IN (
 SELECT ('a1300000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid
 FROM unnest(ARRAY[82,83,84,90,91,107,109,119,219,220,222,63,64,65,66]) n);
UPDATE private.work_taxonomy_control
SET catalog_version=catalog_version+1,updated_at=clock_timestamp() WHERE singleton;
DO $postflight$
BEGIN
 IF jsonb_array_length(private.taxonomy_catalog_snapshot_v2()->'snapshot'->'nodes')<>384
 THEN RAISE EXCEPTION 'CATALOG_V2_VARIANTS_ROLLBACK_POSTFLIGHT'; END IF;
END
$postflight$;
COMMIT;
