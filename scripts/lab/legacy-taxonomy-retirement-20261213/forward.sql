-- SQL-018. LAB fvyqqudqvizjrxaflhex preimage, read only verified 2026-12-13.
-- Execute only as one transaction, after rechecking active Edge packages externally.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$
DECLARE
  relation_name text;
  relation_rows bigint;
BEGIN
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '431d9c3d17ef6d4f6007a01e5a860a03ff0cdcabd78a46362938cf76862616c3'
  OR private.closure_source_digest_v5() IS DISTINCT FROM 'acaaf8deae4a710657c8cb9cc4a28564cfdd94406bd23fceb8c48112ad52b807'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '3e0412982530f9228a8f8dd8f78e27de826b135b3bfb049f35ea63c6f81100e4'
  OR EXISTS (SELECT 1 FROM private.closure_source_v5)
  OR EXISTS (SELECT 1 FROM private.closure_erasure_source_v5)
  OR EXISTS (SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
 THEN RAISE EXCEPTION 'SQL018_R10_PREFLIGHT'; END IF;

 FOREACH relation_name IN ARRAY ARRAY[
  'work_taxonomy_legacy_kind_map','work_taxonomy_risk_actions',
  'work_taxonomy_sentence_prefixes','work_taxonomy_service_meanings',
  'work_taxonomy_service_scopes','work_taxonomy_service_verbs',
  'work_taxonomy_standard_coverage']
 LOOP
  IF to_regclass('private.'||relation_name) IS NULL THEN
   RAISE EXCEPTION 'SQL018_MISSING_RELATION: %', relation_name;
  END IF;
  EXECUTE format('SELECT count(*) FROM private.%I',relation_name) INTO relation_rows;
  IF relation_rows <> 0 THEN RAISE EXCEPTION 'SQL018_NONEMPTY_RELATION: %',relation_name; END IF;
 END LOOP;

 IF (SELECT count(*) FROM pg_class c WHERE c.relnamespace='private'::regnamespace
   AND c.relname=ANY(ARRAY['work_taxonomy_legacy_kind_map','work_taxonomy_risk_actions',
    'work_taxonomy_sentence_prefixes','work_taxonomy_service_meanings',
    'work_taxonomy_service_scopes','work_taxonomy_service_verbs',
    'work_taxonomy_standard_coverage'])
   AND c.relrowsecurity AND NOT c.relforcerowsecurity
   AND pg_get_userbyid(c.relowner)='postgres'
   AND c.relacl::text='{postgres=arwdDxtm/postgres,service_role=r/postgres}') <> 7
  OR (SELECT count(*) FROM pg_index i JOIN pg_class c ON c.oid=i.indrelid
   WHERE c.relnamespace='private'::regnamespace AND c.relname=ANY(ARRAY[
    'work_taxonomy_legacy_kind_map','work_taxonomy_risk_actions',
    'work_taxonomy_sentence_prefixes','work_taxonomy_service_meanings',
    'work_taxonomy_service_scopes','work_taxonomy_service_verbs',
    'work_taxonomy_standard_coverage'])) <> 11
  OR EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='private' AND tablename=ANY(ARRAY[
    'work_taxonomy_legacy_kind_map','work_taxonomy_risk_actions',
    'work_taxonomy_sentence_prefixes','work_taxonomy_service_meanings',
    'work_taxonomy_service_scopes','work_taxonomy_service_verbs',
    'work_taxonomy_standard_coverage']))
 THEN RAISE EXCEPTION 'SQL018_TABLE_METADATA_DRIFT'; END IF;

 IF md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_check_standard_coverage_v1()'))) IS DISTINCT FROM '40142ea31f36f85375bd608078cb8352'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_requirement_tier_inherited_v1(uuid,uuid)'))) IS DISTINCT FROM 'c0ddc6a6347384bfcb87d2cca96bc08a'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_service_meaning_ids_v1(text)'))) IS DISTINCT FROM '80ae8bc53187270e6f476dd34ef3c106'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_service_needs_disambiguation_v1(text)'))) IS DISTINCT FROM '63aeca7557aca0f049903799f3db088e'
 THEN RAISE EXCEPTION 'SQL018_HELPER_DRIFT'; END IF;

 IF (SELECT count(*) FROM pg_trigger WHERE tgrelid='private.work_taxonomy_standard_coverage'::regclass AND NOT tgisinternal AND tgname='taxonomy_check_standard_coverage') <> 1
  OR EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid IN (
   'private.work_taxonomy_legacy_kind_map'::regclass,'private.work_taxonomy_risk_actions'::regclass,
   'private.work_taxonomy_sentence_prefixes'::regclass,'private.work_taxonomy_service_meanings'::regclass,
   'private.work_taxonomy_service_scopes'::regclass,'private.work_taxonomy_service_verbs'::regclass,
   'private.work_taxonomy_standard_coverage'::regclass) AND NOT tgisinternal AND tgname<>'taxonomy_check_standard_coverage')
  OR EXISTS (SELECT 1 FROM pg_proc p WHERE p.proname NOT IN (
   'taxonomy_check_standard_coverage_v1','taxonomy_requirement_tier_inherited_v1',
   'taxonomy_service_meaning_ids_v1','taxonomy_service_needs_disambiguation_v1')
   AND p.prokind='f' AND p.prosrc ~* 'work_taxonomy_(legacy_kind_map|service_meanings|service_scopes|service_verbs|sentence_prefixes|risk_actions|standard_coverage)|taxonomy_(service_meaning_ids_v1|service_needs_disambiguation_v1|requirement_tier_inherited_v1|check_standard_coverage_v1)')
  OR EXISTS (SELECT 1 FROM pg_views WHERE definition ~* 'work_taxonomy_(legacy_kind_map|service_meanings|service_scopes|service_verbs|sentence_prefixes|risk_actions|standard_coverage)')
  OR EXISTS (SELECT 1 FROM cron.job WHERE command ~* 'work_taxonomy_(legacy_kind_map|service_meanings|service_scopes|service_verbs|sentence_prefixes|risk_actions|standard_coverage)|taxonomy_(service_meaning_ids_v1|service_needs_disambiguation_v1|requirement_tier_inherited_v1|check_standard_coverage_v1)')
  OR EXISTS (SELECT 1 FROM private.marketplace_config WHERE value::text ~* 'work_taxonomy_(legacy_kind_map|service_meanings|service_scopes|service_verbs|sentence_prefixes|risk_actions|standard_coverage)')
  OR EXISTS (SELECT 1 FROM private.closure_dataset_catalog_v5 WHERE array_to_string(relations,',') ~* 'work_taxonomy_(legacy_kind_map|service_meanings|service_scopes|service_verbs|sentence_prefixes|risk_actions|standard_coverage)')
 THEN RAISE EXCEPTION 'SQL018_EXTERNAL_REFERENCE_PREFLIGHT'; END IF;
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
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '1880d4ea235d274b4d59f4c8c4d05499cb1209ab293317853d43f08468b27a97'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '66e2532bc05e86df91bd3768945afaecb939cec894dce5c215584807729192e9'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '9b08c2a37c3f91df768f638242b0cf5f7c7944fa070b5bd4ef725459b2c92184'
  OR to_regclass('private.work_taxonomy_service_meanings') IS NOT NULL
  OR to_regclass('private.work_taxonomy_standard_coverage') IS NOT NULL
  OR to_regprocedure('private.taxonomy_service_meaning_ids_v1(text)') IS NOT NULL
  OR to_regprocedure('private.taxonomy_requirement_tier_inherited_v1(uuid,uuid)') IS NOT NULL
 THEN RAISE EXCEPTION 'SQL018_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
