-- D12 legacy review RPC retirement. Apply only to the confirmed LAB project.
-- Historical migrations and the captured fresh-install snapshot remain immutable.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
CREATE TEMP TABLE d12_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() AS source_digest,
       private.closure_erasure_program_digest_v5() AS erasure_digest,
       private.closure_schema_digest_v5_139() AS schema_digest;

DO $preflight$ BEGIN
  IF (SELECT source_digest FROM pg_temp.d12_r10_before) IS DISTINCT FROM
       'da475b329f540dc9821291a7de2c99a2d838fa289628b1de94810b44236cf50e'
    OR (SELECT erasure_digest FROM pg_temp.d12_r10_before) IS DISTINCT FROM
       '71e11c6c52900b19bc48278d8c0dc3d56a7dcc39d2c7d97d5d9338e14a3ba47d'
    OR (SELECT schema_digest FROM pg_temp.d12_r10_before) IS DISTINCT FROM
       '0de68e06817295f4537d568210a0eada4350d796d8aa217eae0466143a5693f4'
  THEN RAISE EXCEPTION 'D12_R10_PREIMAGE_DRIFT'; END IF;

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
COMMIT;
