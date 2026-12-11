BEGIN;
SET LOCAL statement_timeout='25s';
DO $target$ BEGIN IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'M02_CONCURRENCY_WRONG_LAB'; END IF; END $target$;
DO $pristine$ BEGIN IF (SELECT count(*) FROM uskoci_m02_concurrency_probe.history)<>2
 OR EXISTS(SELECT 1 FROM uskoci_m02_concurrency_probe.publication) THEN RAISE EXCEPTION 'M02_CONCURRENCY_FIXTURE_NOT_PRISTINE'; END IF; END $pristine$;
UPDATE uskoci_m02_concurrency_probe.facts SET eligible=NOT eligible;
-- Session B observes only this granted lock, never uncommitted row contents.
SELECT pg_advisory_xact_lock(20261211,70201);
SELECT pg_sleep(15);
COMMIT;
SELECT 'M02_CONCURRENT_WRITER_COMMITTED' AS status;
