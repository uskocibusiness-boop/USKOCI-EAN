BEGIN;
SET LOCAL statement_timeout='25s';
DO $target$ BEGIN IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'M02_CONCURRENCY_WRONG_LAB'; END IF; END $target$;
DO $barrier$ DECLARE until_at timestamptz:=clock_timestamp()+interval '12 seconds'; BEGIN
 LOOP
  EXIT WHEN EXISTS(SELECT 1 FROM pg_locks WHERE locktype='advisory' AND classid=20261211::oid
    AND objid=70201::oid AND objsubid=2 AND granted);
  IF clock_timestamp()>=until_at THEN RAISE EXCEPTION 'M02_CONCURRENT_WRITER_NOT_READY'; END IF;
  PERFORM pg_sleep(0.025);
 END LOOP;
END $barrier$;
INSERT INTO uskoci_m02_concurrency_probe.publication(id) VALUES('publication');
COMMIT;
SELECT 'M02_CONCURRENT_PUBLICATION_COMMITTED_BEFORE_WRITER' AS status;
