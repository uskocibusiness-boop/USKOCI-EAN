BEGIN;
SET LOCAL statement_timeout='25s';
DO $target$ BEGIN
 IF current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'
  OR current_user<>'postgres' OR current_database()<>'postgres'
  OR inet_server_addr() IS NULL OR inet_server_addr() NOT IN('127.0.0.1'::inet,'::1'::inet)
  OR current_setting('server_version_num')::integer/10000<>17
  OR coalesce((SELECT rolsuper FROM pg_roles WHERE rolname=current_user),true)
 THEN RAISE EXCEPTION 'M02_CONCURRENCY_REQUIRES_LOCAL_ONLY_LOOPBACK_PG17_NOSUPERUSER'; END IF;
END $target$;
DO $pristine$ BEGIN IF (SELECT count(*) FROM uskoci_m02_concurrency_probe.history)<>2
 OR EXISTS(SELECT 1 FROM uskoci_m02_concurrency_probe.publication) THEN RAISE EXCEPTION 'M02_CONCURRENCY_FIXTURE_NOT_PRISTINE'; END IF; END $pristine$;
UPDATE uskoci_m02_concurrency_probe.facts SET eligible=NOT eligible;
-- Session B observes only this granted lock, never uncommitted row contents.
SELECT pg_advisory_xact_lock(20261211,70201);
SELECT pg_sleep(15);
COMMIT;
SELECT 'M02_CONCURRENT_WRITER_COMMITTED' AS status;
