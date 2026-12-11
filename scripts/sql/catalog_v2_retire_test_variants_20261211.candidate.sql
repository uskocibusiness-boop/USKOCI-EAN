-- SOURCE ONLY: reconciles the 384-node DEV read-only preimage with the
-- already curated 369-node source seed. No live data is deleted or remapped.
-- All 15 nodes are task/object variants of a retained broader SERVICE;
-- retiring them does not assert that a narrower worker offered the broader skill.
-- This is NOT promotion-ready. The FK scan below only covers typed references.
-- The current SQL also stores catalog IDs, fingerprints or paths inside JSON:
-- private.ai_task_reviews.envelope, private.worker_ai_reviews.envelope,
-- private.work_taxonomy_review_batches_v1.plans/result,
-- private.work_taxonomy_worker_bindings_v1.result,
-- private.worker_ai_saves.receipt, and worker AI session candidates.
-- There are also signed review commands and turn handoffs. A final qualified
-- DEV cutover must inventory/dispose of those test-only records and their
-- dependent projections, not silently rewrite a narrower worker claim.
DO $source_only$ BEGIN
 RAISE EXCEPTION 'CATALOG_V2_VARIANTS_SOURCE_ONLY_NOT_DEV_READY';
END $source_only$;

BEGIN;
SET LOCAL lock_timeout='5s';
DO $preflight$
DECLARE v_version bigint; v_count integer; v_expected integer; v_ref record; v_found boolean;
BEGIN
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF v_version<1 OR v_version>=9007199254740991
    OR (SELECT auto_registration_enabled FROM private.work_taxonomy_control WHERE singleton)
 THEN RAISE EXCEPTION 'CATALOG_V2_VARIANTS_WRITER_FENCE_INVALID'; END IF;
 SELECT count(*) INTO v_count FROM private.work_taxonomy_categories WHERE state='ESTABLISHED';
 IF v_count<>384 THEN RAISE EXCEPTION 'CATALOG_V2_VARIANTS_ACTIVE_COUNT_DRIFT'; END IF;
 WITH expected(id,parent_id,label) AS (VALUES
  (82,81,'Redovno čišćenje stana'),(83,81,'Generalno čišćenje stana'),
  (84,81,'Čišćenje nakon selidbe'),(90,89,'Dubinsko čišćenje sofa'),
  (91,89,'Dubinsko čišćenje dušeka'),(107,102,'Pomoć pri premeštanju nameštaja'),
  (109,104,'Pomoć pri istovaru građevinskog materijala'),(119,117,'Dostava dokumenata'),
  (219,217,'Dizajn vizitkarti'),(220,217,'Dizajn letaka i plakata'),
  (222,217,'Dizajn grafike za društvene mreže'),(63,62,'Sastavljanje ormara'),
  (64,62,'Sastavljanje kreveta'),(65,62,'Sastavljanje stolova'),
  (66,62,'Sastavljanje komoda')
 ) SELECT count(*) INTO v_expected FROM expected e
 JOIN private.work_taxonomy_categories c
   ON c.id=('a1300000-0000-4000-8000-'||lpad(e.id::text,12,'0'))::uuid
  AND c.parent_id=('a1300000-0000-4000-8000-'||lpad(e.parent_id::text,12,'0'))::uuid
  AND c.node_kind='SERVICE' AND c.state='ESTABLISHED' AND c.label=e.label;
 IF v_expected<>15 THEN RAISE EXCEPTION 'CATALOG_V2_VARIANTS_PREIMAGE_DRIFT'; END IF;
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_categories c
    WHERE c.state='ESTABLISHED' AND c.parent_id IN (
      SELECT ('a1300000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid
      FROM unnest(ARRAY[82,83,84,90,91,107,109,119,219,220,222,63,64,65,66]) n))
 THEN RAISE EXCEPTION 'CATALOG_V2_VARIANTS_UNEXPECTED_DESCENDANT'; END IF;
 -- All business FK references must be disposed of explicitly in a final
 -- qualified DEV cutover. The mode table is catalog metadata and is retained.
 FOR v_ref IN SELECT con.conrelid::regclass AS relation, att.attname AS column_name
   FROM pg_constraint con
   JOIN pg_attribute att ON att.attrelid=con.conrelid AND att.attnum=con.conkey[1]
   WHERE con.contype='f' AND con.confrelid='private.work_taxonomy_categories'::regclass
     AND array_length(con.conkey,1)=1
     AND con.conrelid NOT IN (
       'private.work_taxonomy_categories'::regclass,
       'private.work_taxonomy_category_modes'::regclass)
 LOOP
  EXECUTE format('SELECT EXISTS(SELECT 1 FROM %s WHERE %I = ANY($1))',v_ref.relation,v_ref.column_name)
   INTO v_found USING ARRAY(
     SELECT ('a1300000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid
     FROM unnest(ARRAY[82,83,84,90,91,107,109,119,219,220,222,63,64,65,66]) n);
  IF v_found THEN RAISE EXCEPTION 'CATALOG_V2_VARIANTS_TEST_REFERENCES_REQUIRE_DISPOSITION: %',v_ref.relation; END IF;
 END LOOP;
END
$preflight$;

UPDATE private.work_taxonomy_categories SET state='RETIRED',updated_at=clock_timestamp()
WHERE state='ESTABLISHED' AND id IN (
 SELECT ('a1300000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid
 FROM unnest(ARRAY[82,83,84,90,91,107,109,119,219,220,222,63,64,65,66]) n);
UPDATE private.work_taxonomy_control
SET catalog_version=catalog_version+1,updated_at=clock_timestamp() WHERE singleton;
DO $postflight$
DECLARE v_snapshot jsonb;
BEGIN
 v_snapshot:=private.taxonomy_catalog_snapshot_v2();
 IF jsonb_array_length(v_snapshot->'snapshot'->'nodes')<>369
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='RETIRED'
        AND id IN (SELECT ('a1300000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid
                   FROM unnest(ARRAY[82,83,84,90,91,107,109,119,219,220,222,63,64,65,66]) n))<>15
 THEN RAISE EXCEPTION 'CATALOG_V2_VARIANTS_POSTFLIGHT_FAILED'; END IF;
END
$postflight$;
COMMIT;
