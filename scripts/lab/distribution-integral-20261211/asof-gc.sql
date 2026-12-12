-- SOURCE ONLY: compose with the installed R10 closure/export owners and their
-- source, erasure and schema digests before any permanent M02 installation.
-- This component deliberately grants no client or service-role entry point.

CREATE FUNCTION private.dispatch_match_fact_gc_v1(p_limit integer DEFAULT 200) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE removed integer:=0;
BEGIN
 IF p_limit IS NULL OR p_limit<1 OR p_limit>500 THEN RAISE EXCEPTION 'DISPATCH_GC_LIMIT_INVALID'; END IF;
 -- Publication has the shared side. A held exclusive lock keeps the pending
 -- snapshot check stable until this transaction commits.
 IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:dispatch-fact-gc:v1',0))
 THEN RETURN jsonb_build_object('status','BUSY','deleted',0); END IF;
 IF EXISTS(SELECT 1 FROM private.dispatch_publications_v1
  WHERE audience_completed_at IS NULL AND stopped_at IS NULL)
 THEN RETURN jsonb_build_object('status','PENDING_AUDIENCE','deleted',0); END IF;
 -- Do not prune across an in-flight source insert or hold change. The latest
 -- version of each key is retained for future publication; only older versions
 -- with no legal hold are eligible. NOWAIT leaves ordinary writers unblocked.
 BEGIN
  LOCK TABLE private.retention_holds IN SHARE MODE NOWAIT;
  LOCK TABLE private.dispatch_match_facts_v1 IN SHARE MODE NOWAIT;
 EXCEPTION WHEN lock_not_available THEN
  RETURN jsonb_build_object('status','BUSY','deleted',0);
 END;
 WITH ranked AS MATERIALIZED(
  SELECT revision,row_number() OVER(PARTITION BY source_kind,entity_key ORDER BY revision DESC) ordinal
  FROM private.dispatch_match_facts_v1
 ), candidates AS MATERIALIZED(
  SELECT f.revision FROM private.dispatch_match_facts_v1 f JOIN ranked r USING(revision)
  WHERE r.ordinal>1
   AND NOT EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.active
    AND h.account_id IN(f.owner_account_id,f.peer_account_id))
  ORDER BY f.revision LIMIT p_limit
 )
 DELETE FROM private.dispatch_match_facts_v1 f USING candidates c WHERE f.revision=c.revision;
 GET DIAGNOSTICS removed=ROW_COUNT;
 RETURN jsonb_build_object('status','PRUNED','deleted',removed);
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_gc_v1(integer) FROM PUBLIC,anon,authenticated,service_role;
