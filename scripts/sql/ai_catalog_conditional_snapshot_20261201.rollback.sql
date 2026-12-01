-- DEV rollback candidate only; NOT executed or approved for PROD.
-- Before execution: disable conditional catalog on both AI Edge handlers and
-- verify no active caller depends on this RPC (or restore prior qualified bundles).
-- Use an independently approved forward rollback migration; never delete ledger rows.
BEGIN;
DO $guard$
BEGIN
  IF to_regprocedure('public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)') IS NULL
     OR encode(sha256(convert_to(pg_get_functiondef(
          'public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text)'::regprocedure
        ),'UTF8')),'hex') IS DISTINCT FROM
        'e5f45ff83a06f164fd307d69ba2a5f76dd977bc62290c048653d9888e160be8a' THEN
    RAISE EXCEPTION 'CONDITIONAL_SNAPSHOT_ROLLBACK_PREIMAGE_MISMATCH';
  END IF;
END;
$guard$;
DROP FUNCTION public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text) RESTRICT;
COMMIT;
