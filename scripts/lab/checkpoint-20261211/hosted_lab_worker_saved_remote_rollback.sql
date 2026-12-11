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
  OR to_regprocedure('private.worker_saved_remote_only_v1(uuid)') IS NOT NULL
  OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
 THEN RAISE EXCEPTION 'LAB_ORPHAN_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_orphan$;

DO $preflight$ BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_ROLLBACK_OWNER_REQUIRED'; END IF;
 IF to_regprocedure('private.worker_saved_remote_only_v1(uuid)') IS NOT NULL
 THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_ROLLBACK_OBJECT_PRESENT'; END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION private.worker_saved_remote_only_v1(aid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select coalesce((select r.envelope->>'classificationState'='READY'
 and jsonb_array_length(r.envelope->'reviewedServiceModes')>0
 and not exists(select 1 from jsonb_array_elements(r.envelope->'reviewedServiceModes') m where m->>'mode'<>'REMOTE')
 from private.worker_ai_saves s join private.worker_ai_reviews r on r.id=s.review_id and r.account_id=s.account_id
 where s.account_id=aid order by s.created_at desc,s.review_id desc limit 1),false);
$function$;

REVOKE ALL ON FUNCTION private.worker_saved_remote_only_v1(uuid)
 FROM PUBLIC, anon, authenticated, service_role, postgres;

GRANT EXECUTE ON FUNCTION private.worker_saved_remote_only_v1(uuid) TO postgres;

DO $postflight$ BEGIN
 IF md5(pg_get_functiondef(to_regprocedure('private.worker_saved_remote_only_v1(uuid)')))
      IS DISTINCT FROM '0f273cb6745398934896618f73497931'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_saved_remote_only_v1(uuid)'))
      IS DISTINCT FROM '{postgres=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_saved_remote_only_v1(uuid)'))
      IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_ROLLBACK_PREIMAGE_MISMATCH'; END IF;
END $postflight$;

COMMIT;
