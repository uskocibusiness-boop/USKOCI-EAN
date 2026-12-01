-- DEV/disposable only. Catalog metadata change rolled back; no source pins changed.
DO $test$
DECLARE base text;changed text;pin text;before_catalog jsonb;
BEGIN
 base:=private.closure_source_digest_v5();
 SELECT sha256 INTO pin FROM private.closure_erasure_source_v5 WHERE singleton;
 SELECT jsonb_agg(to_jsonb(c) order by data_class) INTO before_catalog FROM private.closure_dataset_catalog_v5 c;
 IF base IS NULL OR base=pin OR private.closure_erasure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'EXPECTED_UNADMITTED_CANDIDATE';END IF;
 BEGIN
 UPDATE private.closure_dataset_catalog_v5 SET relations=array_remove(relations,'private.classification_turn_hints') WHERE data_class='AI_VOLATILE';
 IF NOT FOUND THEN RAISE EXCEPTION 'CATALOG_FIXTURE_NOT_FOUND';END IF;
 changed:=private.closure_source_digest_v5();
 IF changed IS NULL OR changed=base THEN RAISE EXCEPTION 'CATALOG_NOT_BOUND';END IF;
 RAISE EXCEPTION 'rollback catalog fixture' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF private.closure_source_digest_v5() IS DISTINCT FROM base OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM pin OR (SELECT jsonb_agg(to_jsonb(c) order by data_class) FROM private.closure_dataset_catalog_v5 c) IS DISTINCT FROM before_catalog THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: candidate digest changes with catalog, rollback restores exact digest, old pin remains unadmitted' result;