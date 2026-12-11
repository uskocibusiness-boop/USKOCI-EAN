BEGIN;

SET LOCAL statement_timeout='120s';

SET LOCAL lock_timeout='5s';

DO $lab_orphan$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
  OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
  OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
  OR (SELECT sum(cardinality(relations)) FROM private.closure_dataset_catalog_v5) <> 126
  OR private.closure_source_digest_v5() IS DISTINCT FROM 'd01e9d45ddd50a4a121c2a893983ef8d849c0c25ac7f30786ae6336774d14384'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '92d636202d67022442b68b73addff21b6a075f4984489814a1ce9bb95b5f5add'
  OR to_regprocedure('private.worker_saved_remote_only_v1(uuid)') IS NULL
  OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
 THEN RAISE EXCEPTION 'LAB_ORPHAN_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_orphan$;

DO $preflight$ DECLARE v_cron boolean; BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_OWNER_REQUIRED'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('private.worker_saved_remote_only_v1(uuid)')))
      IS DISTINCT FROM '0f273cb6745398934896618f73497931'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_saved_remote_only_v1(uuid)'))
      IS DISTINCT FROM '{postgres=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_saved_remote_only_v1(uuid)'))
      IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_PREIMAGE_MISMATCH'; END IF;
 IF EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname NOT IN ('pg_catalog','information_schema') AND p.prokind IN ('f','p')
     AND p.oid <> 'private.worker_saved_remote_only_v1(uuid)'::regprocedure
     AND p.prosrc ~* 'worker_saved_remote_only_v1')
 THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_CALLER_PRESENT'; END IF;
 IF to_regclass('cron.job') IS NOT NULL THEN
  EXECUTE 'SELECT EXISTS (SELECT 1 FROM cron.job WHERE command ~* ''worker_saved_remote_only_v1'')' INTO v_cron;
  IF v_cron THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_CRON_CALLER'; END IF;
 END IF;
END $preflight$;

DROP FUNCTION private.worker_saved_remote_only_v1(uuid) RESTRICT;

DO $postflight$ BEGIN
 IF to_regprocedure('private.worker_saved_remote_only_v1(uuid)') IS NOT NULL
 THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_REMAINS'; END IF;
END $postflight$;

COMMIT;
