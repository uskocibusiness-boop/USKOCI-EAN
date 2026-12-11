-- LAB ONLY. Controlled removal of the obsolete application schema.
-- Source preimage SHA256: d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d
-- The auth/storage hooks below are application-owned and must be restored by replay.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';
DO $preflight$ DECLARE item record; v_count bigint; BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT designation FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
    OR EXISTS (SELECT 1 FROM net._http_response)
    OR EXISTS (SELECT 1 FROM net.http_request_queue)
  THEN RAISE EXCEPTION 'LAB_CLEANUP_PRECHECK_FAILED'; END IF;
  IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
       WHERE n.nspname IN ('public','private','rls_private') AND c.relkind IN ('r','p')) <> 168
    OR (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
       WHERE n.nspname IN ('public','private','rls_private') AND p.prokind IN ('f','p')) <> 718
  THEN RAISE EXCEPTION 'LAB_CLEANUP_CATALOG_DRIFT'; END IF;
  IF (SELECT md5(string_agg(md5(pg_get_functiondef(p.oid)),''
                ORDER BY md5(pg_get_functiondef(p.oid))))
      FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname IN ('public','private','rls_private') AND p.prokind IN ('f','p'))
       IS DISTINCT FROM '2e665cd659d2fbb6a0762b145fbbb216'
  THEN RAISE EXCEPTION 'LAB_CLEANUP_FUNCTION_PREIMAGE_DRIFT'; END IF;
  FOR item IN SELECT n.nspname,c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname IN ('public','private','rls_private') AND c.relkind IN ('r','p') LOOP
    EXECUTE format('SELECT count(*) FROM %I.%I',item.nspname,item.relname) INTO v_count;
    IF v_count <> 0 AND NOT EXISTS (SELECT 1 FROM (VALUES
    ('private.ai_production_admission_v1'),
    ('private.ai_test_budget_v5'),
    ('private.connection_policy_versions'),
    ('private.location_market_configs'),
    ('private.work_taxonomy_aliases'),
    ('private.work_taxonomy_categories'),
    ('private.work_taxonomy_category_modes'),
    ('private.work_taxonomy_control'),
    ('private.work_taxonomy_review_outbox_control_v1')) allowed(name) WHERE allowed.name=item.nspname||'.'||item.relname)
    THEN RAISE EXCEPTION 'LAB_CLEANUP_NONREFERENCE_ROWS: %.%',item.nspname,item.relname; END IF;
  END LOOP;
END $preflight$;

-- A dropped application function also drops its dependent application hook on
-- auth.users or storage.objects. The stage replay restores the captured hooks.
ALTER ROLE authenticator RESET pgrst.db_pre_request;
DROP SCHEMA private CASCADE;
DROP SCHEMA IF EXISTS rls_private CASCADE;
DO $drop_public$ DECLARE item record; BEGIN
  FOR item IN SELECT c.relkind,c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relkind IN ('r','p','v','m','S','f')
      AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass
        AND d.objid=c.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
    ORDER BY CASE c.relkind WHEN 'v' THEN 1 WHEN 'm' THEN 1 WHEN 'r' THEN 2
             WHEN 'p' THEN 2 WHEN 'f' THEN 3 ELSE 4 END LOOP
    IF to_regclass(format('%I.%I','public',item.relname)) IS NOT NULL THEN
      EXECUTE format('DROP %s %I.%I CASCADE',
        CASE item.relkind WHEN 'v' THEN 'VIEW' WHEN 'm' THEN 'MATERIALIZED VIEW'
          WHEN 'S' THEN 'SEQUENCE' ELSE 'TABLE' END,'public',item.relname);
    END IF;
  END LOOP;
  FOR item IN SELECT p.oid,p.prokind,p.proname,pg_get_function_identity_arguments(p.oid) AS args
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public'
      AND p.prokind IN ('f','p') AND NOT EXISTS (SELECT 1 FROM pg_depend d
        WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid
          AND d.refclassid='pg_extension'::regclass AND d.deptype='e') LOOP
    IF EXISTS (SELECT 1 FROM pg_proc WHERE oid=item.oid) THEN
      EXECUTE format('DROP %s %I.%I(%s) CASCADE',
        CASE WHEN item.prokind='p' THEN 'PROCEDURE' ELSE 'FUNCTION' END,
        'public',item.proname,item.args);
    END IF;
  END LOOP;
END $drop_public$;
CREATE TABLE uskoci_lab.replay_progress (
  stage integer PRIMARY KEY CHECK(stage > 0),
  source_sha256 text NOT NULL,
  completed_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
REVOKE ALL ON uskoci_lab.replay_progress FROM PUBLIC, anon, authenticated, service_role;
DO $postflight$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
       WHERE n.nspname IN ('public','private','rls_private') AND c.relkind IN ('r','p','v','m','S')
         AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass
           AND d.objid=c.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e'))
    OR EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
       WHERE n.nspname IN ('public','private','rls_private')
         AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_proc'::regclass
           AND d.objid=p.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e'))
  THEN RAISE EXCEPTION 'LAB_CLEANUP_APPLICATION_OBJECT_REMAINS'; END IF;
END $postflight$;
COMMIT;
