-- Rollback of discovery_remote_admission_20261209.sql: restores the exact preimage (md5 verified) and drops the reader.
BEGIN;
DO $rb$
DECLARE v_new text := regexp_replace(pg_get_functiondef('public.rpc_discovery_v1(jsonb)'::regprocedure),
  'public\.discovery_remote_admitted_v1\(([a-z]+)\.id\)', 'private.taxonomy_need_scope_admitted_v2(\1.id,''REMOTE'')', 'g');
BEGIN
  EXECUTE v_new;
  IF md5(pg_get_functiondef('public.rpc_discovery_v1(jsonb)'::regprocedure)) IS DISTINCT FROM 'd9284c56a8545ee1825724f3b1367ef8' THEN
    RAISE EXCEPTION 'DISCOVERY_REMOTE_ROLLBACK_MISMATCH';
  END IF;
END $rb$;
DROP FUNCTION public.discovery_remote_admitted_v1(uuid);
COMMIT;
