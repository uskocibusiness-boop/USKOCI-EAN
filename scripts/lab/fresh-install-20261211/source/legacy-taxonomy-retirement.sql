-- SQL-018 overlay for the pinned fresh-install capture. Apply after its
-- application parity and reference seed, before any R10 seal is installed.
-- The existing fresh runner does not yet consume this overlay.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$
DECLARE relation_name text; relation_rows bigint;
BEGIN
 IF EXISTS (SELECT 1 FROM private.closure_source_v5)
  OR EXISTS (SELECT 1 FROM private.closure_erasure_source_v5)
  OR EXISTS (SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
 THEN RAISE EXCEPTION 'SQL018_FRESH_R10_BINDING_PRESENT'; END IF;
 FOREACH relation_name IN ARRAY ARRAY[
  'work_taxonomy_legacy_kind_map','work_taxonomy_risk_actions',
  'work_taxonomy_sentence_prefixes','work_taxonomy_service_meanings',
  'work_taxonomy_service_scopes','work_taxonomy_service_verbs',
  'work_taxonomy_standard_coverage']
 LOOP
  IF to_regclass('private.'||relation_name) IS NULL THEN
   RAISE EXCEPTION 'SQL018_FRESH_MISSING_RELATION: %',relation_name;
  END IF;
  EXECUTE format('SELECT count(*) FROM private.%I',relation_name) INTO relation_rows;
  IF relation_rows <> 0 THEN RAISE EXCEPTION 'SQL018_FRESH_NONEMPTY_RELATION: %',relation_name; END IF;
 END LOOP;
 IF md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_check_standard_coverage_v1()'))) IS DISTINCT FROM '40142ea31f36f85375bd608078cb8352'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_requirement_tier_inherited_v1(uuid,uuid)'))) IS DISTINCT FROM 'c0ddc6a6347384bfcb87d2cca96bc08a'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_service_meaning_ids_v1(text)'))) IS DISTINCT FROM '80ae8bc53187270e6f476dd34ef3c106'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_service_needs_disambiguation_v1(text)'))) IS DISTINCT FROM '63aeca7557aca0f049903799f3db088e'
 THEN RAISE EXCEPTION 'SQL018_FRESH_HELPER_DRIFT'; END IF;
END $preflight$;

DROP TRIGGER taxonomy_check_standard_coverage ON private.work_taxonomy_standard_coverage;
DROP FUNCTION private.taxonomy_check_standard_coverage_v1();
DROP FUNCTION private.taxonomy_requirement_tier_inherited_v1(uuid,uuid);
DROP FUNCTION private.taxonomy_service_meaning_ids_v1(text);
DROP FUNCTION private.taxonomy_service_needs_disambiguation_v1(text);
DROP TABLE private.work_taxonomy_service_scopes;
DROP TABLE private.work_taxonomy_service_verbs;
DROP TABLE private.work_taxonomy_service_meanings;
DROP TABLE private.work_taxonomy_standard_coverage;
DROP TABLE private.work_taxonomy_risk_actions;
DROP TABLE private.work_taxonomy_sentence_prefixes;
DROP TABLE private.work_taxonomy_legacy_kind_map;

DO $postflight$ BEGIN
 IF EXISTS (SELECT 1 FROM pg_class WHERE relnamespace='private'::regnamespace AND relname=ANY(ARRAY[
  'work_taxonomy_legacy_kind_map','work_taxonomy_risk_actions',
  'work_taxonomy_sentence_prefixes','work_taxonomy_service_meanings',
  'work_taxonomy_service_scopes','work_taxonomy_service_verbs',
  'work_taxonomy_standard_coverage']))
  OR EXISTS (SELECT 1 FROM pg_proc WHERE pronamespace='private'::regnamespace AND proname=ANY(ARRAY[
   'taxonomy_check_standard_coverage_v1','taxonomy_requirement_tier_inherited_v1',
   'taxonomy_service_meaning_ids_v1','taxonomy_service_needs_disambiguation_v1']))
 THEN RAISE EXCEPTION 'SQL018_FRESH_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;

SELECT jsonb_build_object('status','LEGACY_TAXONOMY_RETIREMENT_PASS','remainingTables',(SELECT count(*) FROM pg_class WHERE relnamespace='private'::regnamespace AND relname=ANY(ARRAY['work_taxonomy_legacy_kind_map','work_taxonomy_risk_actions','work_taxonomy_sentence_prefixes','work_taxonomy_service_meanings','work_taxonomy_service_scopes','work_taxonomy_service_verbs','work_taxonomy_standard_coverage'])),'remainingFunctions',(SELECT count(*) FROM pg_proc WHERE pronamespace='private'::regnamespace AND proname=ANY(ARRAY['taxonomy_check_standard_coverage_v1','taxonomy_requirement_tier_inherited_v1','taxonomy_service_meaning_ids_v1','taxonomy_service_needs_disambiguation_v1']))) AS result;
