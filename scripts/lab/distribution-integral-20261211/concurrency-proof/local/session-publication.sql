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
