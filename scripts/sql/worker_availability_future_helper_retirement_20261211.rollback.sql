-- SOURCE ONLY: restore the exact current-schema helper preimage before any
-- historical weekly time-tier rollback. No tables or business data change.
DO $source_only$ BEGIN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_ROLLBACK_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_ROLLBACK_OWNER_REQUIRED'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('private.worker_need_time_tier_v1(uuid,uuid)')))
      IS DISTINCT FROM '7100e0d2c47d1472331de7de4d9b6126'
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_ROLLBACK_ORDER_INVALID'; END IF;
 IF to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)') IS NOT NULL
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_ROLLBACK_OBJECT_PRESENT'; END IF;
END $preflight$;
-- Captured DEV preimage: private.availability_is_future__8c601e2d4be60fbe.sql
CREATE OR REPLACE FUNCTION private.availability_is_future(kind text, s timestamp with time zone, e timestamp with time zone, at_now timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select coalesce(isfinite(s) and isfinite(e) and s<e and e>at_now
    and (s>at_now or kind in ('TOMORROW_FLEXIBLE','WEEK_FLEXIBLE')),false);
$function$;
REVOKE ALL ON FUNCTION private.availability_is_future(text,timestamptz,timestamptz,timestamptz)
 FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.availability_is_future(text,timestamptz,timestamptz,timestamptz) TO postgres;
DO $postflight$ BEGIN
 IF md5(pg_get_functiondef(to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)')))
      IS DISTINCT FROM 'fc3a38b1737a359bdcb90af1c4c27e71'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)'))
      IS DISTINCT FROM '{postgres=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)'))
      IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_FUTURE_ROLLBACK_PREIMAGE_MISMATCH'; END IF;
END $postflight$;
COMMIT;
