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
 -- ROOT MASTER t. 37 (09.12.2026): readers share the catalog row instead of serializing every AI turn,
 -- prepare and review of all users. A catalog writer (Save/Accept/direct add) takes FOR UPDATE before it
 -- validates, so it still excludes concurrent version changes; validators no longer block one another.
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR SHARE;
 -- 09.12.2026: an unrelated catalog change is not staleness. The caller validates
 -- every referenced ID, parent, kind and mode against this fresh snapshot.
 IF v_version < p_version THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_INVALID' USING ERRCODE='22023';
 END IF;
 v_envelope:=private.taxonomy_catalog_snapshot_v2();
 RETURN v_envelope;
END
$function$
