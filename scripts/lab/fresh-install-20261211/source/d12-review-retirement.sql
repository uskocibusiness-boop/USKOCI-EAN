-- D12 post-capture overlay for the isolated fresh-install stack.
-- Run only after exact baseline parity and the group-media processing lease.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
CREATE TEMP TABLE d12_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() AS source_digest,
       private.closure_erasure_program_digest_v5() AS erasure_digest,
       private.closure_schema_digest_v5_139() AS schema_digest;

DO $preflight$ BEGIN
  IF current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'
    OR current_database() <> 'postgres' OR current_user <> 'postgres'
    OR inet_server_addr() IS NULL
    OR inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)
    OR current_setting('server_version_num')::integer/10000 <> 17
    OR coalesce((SELECT rolsuper FROM pg_roles WHERE rolname=current_user),true)
    OR EXISTS (SELECT 1 FROM auth.users)
    OR EXISTS (SELECT 1 FROM storage.objects)
  THEN RAISE EXCEPTION 'D12_FRESH_LOCAL_EMPTY_TARGET_REQUIRED'; END IF;

  IF (SELECT count(*) FROM pg_proc p WHERE p.oid IN (
        'public.rpc_get_my_agreement_review(uuid)'::regprocedure,
        'public.rpc_submit_agreement_review(uuid,uuid,jsonb,jsonb,uuid)'::regprocedure)
      AND pg_get_userbyid(p.proowner) = 'postgres'
      AND p.proacl::text = '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
      AND ((p.proname = 'rpc_get_my_agreement_review' AND md5(p.prosrc) = '50ac52d8051ab4bed9c8cc212e6b0eac')
        OR (p.proname = 'rpc_submit_agreement_review' AND md5(p.prosrc) = 'e33d97a04f2948175a74148cd8c525af')))
       <> 2
  THEN RAISE EXCEPTION 'D12_LEGACY_PREIMAGE_DRIFT'; END IF;

  IF (SELECT count(*) FROM pg_proc p WHERE p.oid IN (
        'public.rpc_get_my_agreement_review_v2(uuid)'::regprocedure,
        'public.rpc_submit_agreement_review_v2(uuid,uuid,jsonb,jsonb,uuid,jsonb)'::regprocedure)
      AND pg_get_userbyid(p.proowner) = 'postgres'
      AND p.proacl::text = '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
      AND ((p.proname = 'rpc_get_my_agreement_review_v2' AND md5(p.prosrc) = 'c506ccaee6d97781a25d4a70dc333157')
        OR (p.proname = 'rpc_submit_agreement_review_v2' AND md5(p.prosrc) = '4dae51d1a5b14b9d76c4431495c138d1')))
       <> 2
  THEN RAISE EXCEPTION 'D12_V2_REPLACEMENT_DRIFT'; END IF;

  IF EXISTS (SELECT 1 FROM pg_depend d WHERE d.refclassid = 'pg_proc'::regclass
    AND d.refobjid IN (
      'public.rpc_get_my_agreement_review(uuid)'::regprocedure,
      'public.rpc_submit_agreement_review(uuid,uuid,jsonb,jsonb,uuid)'::regprocedure))
  THEN RAISE EXCEPTION 'D12_LEGACY_CATALOG_DEPENDENT'; END IF;
END $preflight$;

DROP FUNCTION public.rpc_get_my_agreement_review(uuid);
DROP FUNCTION public.rpc_submit_agreement_review(uuid,uuid,jsonb,jsonb,uuid);

DO $postflight$ BEGIN
  IF to_regprocedure('public.rpc_get_my_agreement_review(uuid)') IS NOT NULL
    OR to_regprocedure('public.rpc_submit_agreement_review(uuid,uuid,jsonb,jsonb,uuid)') IS NOT NULL
    OR to_regprocedure('public.rpc_get_my_agreement_review_v2(uuid)') IS NULL
    OR to_regprocedure('public.rpc_submit_agreement_review_v2(uuid,uuid,jsonb,jsonb,uuid,jsonb)') IS NULL
    OR private.closure_source_digest_v5() IS DISTINCT FROM (SELECT source_digest FROM pg_temp.d12_r10_before)
    OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM (SELECT erasure_digest FROM pg_temp.d12_r10_before)
    OR private.closure_schema_digest_v5_139() IS DISTINCT FROM (SELECT schema_digest FROM pg_temp.d12_r10_before)
  THEN RAISE EXCEPTION 'D12_RETIREMENT_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
NOTIFY pgrst, 'reload schema';
SELECT jsonb_build_object(
  'status','FRESH_D12_REVIEW_RETIREMENT_PASS',
  'legacyCount',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname IN ('rpc_get_my_agreement_review','rpc_submit_agreement_review')),
  'v2Count',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname IN ('rpc_get_my_agreement_review_v2','rpc_submit_agreement_review_v2')),
  'sourceDigest',private.closure_source_digest_v5(),
  'erasureDigest',private.closure_erasure_program_digest_v5(),
  'schemaDigest',private.closure_schema_digest_v5_139());
COMMIT;
