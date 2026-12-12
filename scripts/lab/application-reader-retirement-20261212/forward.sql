-- SQL-008 / UI-002: retire the unbounded owner application reader.
-- The current client reads only rpc_list_my_applications_page; the discarded
-- route result had no consumer. Historical migrations remain unchanged.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
CREATE TEMP TABLE application_reader_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() AS source_digest,
       private.closure_erasure_program_digest_v5() AS erasure_digest,
       private.closure_schema_digest_v5_139() AS schema_digest;

DO $preflight$ BEGIN
  IF current_database() <> 'postgres' OR current_user <> 'postgres'
    OR to_regprocedure('public.rpc_list_my_applications()') IS NULL
    OR (SELECT md5(p.prosrc) FROM pg_proc p
        WHERE p.oid='public.rpc_list_my_applications()'::regprocedure)
       IS DISTINCT FROM 'c1c90413bc9ca4ed5cf229baced962de'
    OR (SELECT p.proacl::text FROM pg_proc p
        WHERE p.oid='public.rpc_list_my_applications()'::regprocedure)
       IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
    OR EXISTS (SELECT 1 FROM pg_depend d
        WHERE d.refobjid='public.rpc_list_my_applications()'::regprocedure
          AND d.objid<>d.refobjid)
    OR to_regprocedure('public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)') IS NULL
    OR NOT has_function_privilege('authenticated',
        'public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)','EXECUTE')
  THEN RAISE EXCEPTION 'APPLICATION_READER_RETIREMENT_PREFLIGHT_FAILED'; END IF;
END $preflight$;

DROP FUNCTION public.rpc_list_my_applications();

DO $postflight$ BEGIN
  IF to_regprocedure('public.rpc_list_my_applications()') IS NOT NULL
    OR to_regprocedure('public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)') IS NULL
    OR private.closure_source_digest_v5() IS DISTINCT FROM
       (SELECT source_digest FROM pg_temp.application_reader_r10_before)
    OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM
       (SELECT erasure_digest FROM pg_temp.application_reader_r10_before)
    OR private.closure_schema_digest_v5_139() IS DISTINCT FROM
       (SELECT schema_digest FROM pg_temp.application_reader_r10_before)
  THEN RAISE EXCEPTION 'APPLICATION_READER_RETIREMENT_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
NOTIFY pgrst, 'reload schema';
SELECT jsonb_build_object('status','APPLICATION_READER_RETIREMENT_PASS',
  'oldReader',to_regprocedure('public.rpc_list_my_applications()'),
  'pagedReader',to_regprocedure('public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)'),
  'sourceDigest',private.closure_source_digest_v5(),
  'erasureDigest',private.closure_erasure_program_digest_v5(),
  'schemaDigest',private.closure_schema_digest_v5_139());
COMMIT;
