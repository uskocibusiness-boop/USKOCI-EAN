-- Rollback: tačno prethodno telo (FOR UPDATE).
BEGIN;
DO $pre$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_lock_bound_catalog_v2(bigint,text)'::regprocedure)) IS DISTINCT FROM '6147c49dcab6d5bae58f643c20ab0e4f' THEN RAISE EXCEPTION 'CATALOG_LOCK_ROLLBACK_PREIMAGE_MISMATCH'; END IF;
END $pre$;
CREATE OR REPLACE FUNCTION private.taxonomy_lock_bound_catalog_v2(p_version bigint, p_fingerprint text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_version bigint; v_envelope jsonb;
BEGIN
 IF p_version IS NULL OR p_version NOT BETWEEN 1 AND 9007199254740991
   OR p_fingerprint IS NULL OR p_fingerprint !~ '^[0-9a-f]{64}$' THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_INVALID' USING ERRCODE='22023';
 END IF;
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 -- 09.12.2026: an unrelated catalog change is not staleness. The caller validates
 -- every referenced ID, parent, kind and mode against this fresh snapshot.
 IF v_version < p_version THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_INVALID' USING ERRCODE='22023';
 END IF;
 v_envelope:=private.taxonomy_catalog_snapshot_v2();
 RETURN v_envelope;
END
$function$;
DO $post$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_lock_bound_catalog_v2(bigint,text)'::regprocedure)) IS DISTINCT FROM 'b7331247e14af57b058981230a6bb621' THEN RAISE EXCEPTION 'CATALOG_LOCK_ROLLBACK_POSTIMAGE_MISMATCH'; END IF;
END $post$;
COMMIT;
