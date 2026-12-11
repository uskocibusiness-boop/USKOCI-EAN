BEGIN;
DO $target$ BEGIN IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'M02_CONCURRENCY_WRONG_LAB'; END IF; END $target$;
DO $owned$ BEGIN IF (SELECT count(*) FROM uskoci_m02_concurrency_probe.control)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_m02_concurrency_probe.control WHERE purpose='MVCC_ONLY_SYNTHETIC_NO_BUSINESS_DATA')
 THEN RAISE EXCEPTION 'M02_CONCURRENCY_NOT_OWNED_FIXTURE'; END IF; END $owned$;
DROP SCHEMA uskoci_m02_concurrency_probe CASCADE;
COMMIT;
SELECT to_regnamespace('uskoci_m02_concurrency_probe') IS NULL AS isolated_fixture_removed;
