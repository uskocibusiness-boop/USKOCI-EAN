-- SOURCE-ONLY: dependency/rollback specimen, not a deployable migration.
BEGIN;
DO $ai12_source_only$ BEGIN RAISE EXCEPTION 'AI12_SOURCE_ONLY_R10_REVIEW_REQUIRED'; END; $ai12_source_only$;
DO $ai12_preflight$
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('private.expire_urgent(timestamp with time zone)'))) IS DISTINCT FROM '9f720db8ba5ada342cdf657db28f64cf' OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.expire_urgent(timestamp with time zone)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.expire_urgent(timestamp with time zone)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'AI12_PREIMAGE_DRIFT_expire_urgent'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)'))) IS DISTINCT FROM 'd9b0aae8d18217052fba973b09b55402' OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'AI12_PREIMAGE_DRIFT_schedule_fit'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)'))) IS DISTINCT FROM '5d30dd29fb24788be980b7a54879334f' OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'AI12_PREIMAGE_DRIFT_worker_available_periods'; END IF;
  IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE p.prokind IN ('f','p') AND n.nspname NOT IN ('pg_catalog','information_schema') AND p.prosrc ~* '\m(expire_urgent|schedule_fit|worker_available_periods)\M' AND p.oid NOT IN ('private.expire_urgent(timestamp with time zone)'::regprocedure,'private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text)'::regprocedure,'private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text)'::regprocedure)) THEN RAISE EXCEPTION 'AI12_UNEXPECTED_ROUTINE_CALLER'; END IF;
  IF EXISTS(SELECT 1 FROM cron.job WHERE command ~* '\m(expire_urgent|schedule_fit|worker_available_periods)\M') THEN RAISE EXCEPTION 'AI12_UNEXPECTED_CRON_CALLER'; END IF;
END;
$ai12_preflight$;
DROP FUNCTION private.expire_urgent(timestamp with time zone) RESTRICT;
DROP FUNCTION private.schedule_fit(uuid,timestamp with time zone,timestamp with time zone,text) RESTRICT;
DROP FUNCTION private.worker_available_periods(uuid,timestamp with time zone,timestamp with time zone,text) RESTRICT;
COMMIT;
