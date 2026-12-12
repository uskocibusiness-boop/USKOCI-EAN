BEGIN;
SET LOCAL statement_timeout='25s';
DO $target$ BEGIN IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'M02_CONCURRENCY_WRONG_LAB'; END IF; END $target$;
DO $absent$ BEGIN IF to_regnamespace('uskoci_m02_concurrency_probe') IS NOT NULL
 THEN RAISE EXCEPTION 'M02_CONCURRENCY_SCHEMA_ALREADY_EXISTS_INSPECT_FIRST'; END IF; END $absent$;
CREATE SCHEMA uskoci_m02_concurrency_probe AUTHORIZATION postgres;
REVOKE ALL ON SCHEMA uskoci_m02_concurrency_probe FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE uskoci_m02_concurrency_probe.control(purpose text PRIMARY KEY);
INSERT INTO uskoci_m02_concurrency_probe.control VALUES('MVCC_ONLY_SYNTHETIC_NO_BUSINESS_DATA');
CREATE SEQUENCE uskoci_m02_concurrency_probe.fact_order CACHE 1;
CREATE TABLE uskoci_m02_concurrency_probe.facts(worker text PRIMARY KEY,eligible boolean NOT NULL);
CREATE TABLE uskoci_m02_concurrency_probe.history(worker text NOT NULL,eligible boolean NOT NULL,
 seq bigint PRIMARY KEY DEFAULT nextval('uskoci_m02_concurrency_probe.fact_order'),
 writer xid8 NOT NULL DEFAULT pg_current_xact_id());
CREATE TABLE uskoci_m02_concurrency_probe.publication(id text PRIMARY KEY,
 barrier bigint NOT NULL DEFAULT nextval('uskoci_m02_concurrency_probe.fact_order'),
 snapshot pg_snapshot NOT NULL DEFAULT pg_current_snapshot(),writer xid8 NOT NULL DEFAULT pg_current_xact_id());
CREATE FUNCTION uskoci_m02_concurrency_probe.record_fact() RETURNS trigger LANGUAGE plpgsql
 SET search_path TO 'pg_catalog' AS $fn$ BEGIN
 INSERT INTO uskoci_m02_concurrency_probe.history(worker,eligible) VALUES(NEW.worker,NEW.eligible);RETURN NEW;
END $fn$;
CREATE TRIGGER record_fact AFTER INSERT OR UPDATE ON uskoci_m02_concurrency_probe.facts
 FOR EACH ROW EXECUTE FUNCTION uskoci_m02_concurrency_probe.record_fact();
CREATE FUNCTION uskoci_m02_concurrency_probe.original_facts() RETURNS TABLE(worker text,eligible boolean)
 LANGUAGE sql STABLE SET search_path TO 'pg_catalog' AS $fn$
 SELECT DISTINCT ON(h.worker) h.worker,h.eligible
 FROM uskoci_m02_concurrency_probe.history h CROSS JOIN uskoci_m02_concurrency_probe.publication p
 WHERE p.id='publication' AND h.seq<p.barrier AND (h.writer=p.writer OR pg_visible_in_snapshot(h.writer,p.snapshot))
 ORDER BY h.worker,h.seq DESC;
$fn$;
REVOKE ALL ON ALL TABLES IN SCHEMA uskoci_m02_concurrency_probe FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA uskoci_m02_concurrency_probe FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA uskoci_m02_concurrency_probe FROM PUBLIC,anon,authenticated,service_role;
INSERT INTO uskoci_m02_concurrency_probe.facts VALUES('A',true),('B',false);
COMMIT;
