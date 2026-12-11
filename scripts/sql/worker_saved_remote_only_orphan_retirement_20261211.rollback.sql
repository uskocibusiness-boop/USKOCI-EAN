-- SOURCE ONLY: restore the exact captured private V1 helper if a coordinated
-- schema rollback needs it. This does not restore any business data.
DO $source_only$ BEGIN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_ROLLBACK_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_ROLLBACK_OWNER_REQUIRED'; END IF;
 IF to_regprocedure('private.worker_saved_remote_only_v1(uuid)') IS NOT NULL
 THEN RAISE EXCEPTION 'WORKER_SAVED_REMOTE_ONLY_ROLLBACK_OBJECT_PRESENT'; END IF;
END $preflight$;

-- Captured DEV preimage private.worker_saved_remote_only_v1__09f11360e26bcdd0.sql.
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
