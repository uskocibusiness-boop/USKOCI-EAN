BEGIN;
DO $target$ BEGIN
 IF current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'
  OR current_user<>'postgres' OR current_database()<>'postgres'
  OR inet_server_addr() IS NULL OR inet_server_addr() NOT IN('127.0.0.1'::inet,'::1'::inet)
  OR current_setting('server_version_num')::integer/10000<>17
  OR coalesce((SELECT rolsuper FROM pg_roles WHERE rolname=current_user),true)
 THEN RAISE EXCEPTION 'M02_CONCURRENCY_REQUIRES_LOCAL_ONLY_LOOPBACK_PG17_NOSUPERUSER'; END IF;
END $target$;
DO $owned$ BEGIN IF (SELECT count(*) FROM uskoci_m02_concurrency_probe.control)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_m02_concurrency_probe.control WHERE purpose='MVCC_ONLY_SYNTHETIC_NO_BUSINESS_DATA')
 THEN RAISE EXCEPTION 'M02_CONCURRENCY_NOT_OWNED_FIXTURE'; END IF; END $owned$;
DROP SCHEMA uskoci_m02_concurrency_probe CASCADE;
COMMIT;
SELECT to_regnamespace('uskoci_m02_concurrency_probe') IS NULL AS isolated_fixture_removed;
