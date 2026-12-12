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

CREATE FUNCTION private.dispatch_personal_export_v1(p_account_id uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
 SELECT jsonb_build_object(
  'matchingFacts',coalesce((SELECT jsonb_agg(jsonb_build_object(
   'revision',f.revision,'kind',f.source_kind,'recordedAt',f.recorded_at,
   'deleted',f.deleted,'payload',f.payload) ORDER BY f.revision)
   FROM private.dispatch_match_facts_v1 f WHERE f.owner_account_id=p_account_id),'[]'::jsonb),
  'ownPublications',coalesce((SELECT jsonb_agg(jsonb_build_object(
   'needId',p.need_id,'needRevision',p.captured_revision,'publishedAt',p.published_at,
   'audienceCompletedAt',p.audience_completed_at,'distributionCompletedAt',p.distribution_completed_at,
   'stoppedAt',p.stopped_at,'memberCount',p.member_count) ORDER BY p.captured_at,p.need_id)
   FROM private.dispatch_publications_v1 p WHERE p.requester_account_id=p_account_id),'[]'::jsonb),
  'ownMemberships',coalesce((SELECT jsonb_agg(jsonb_build_object(
   'needId',m.need_id,'needRevision',m.captured_revision,'recordedAt',m.recorded_at,
   'checkedAt',m.delivery_checked_at,'outcome',m.delivery_outcome,
   'reasonCodes',m.delivery_reason_codes) ORDER BY m.recorded_at,m.need_id)
   FROM private.dispatch_publication_members_v1 m WHERE m.worker_account_id=p_account_id),'[]'::jsonb))
$fn$;
REVOKE ALL ON FUNCTION private.dispatch_personal_export_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_personal_erasure_v1(p_account_id uuid,p_generation uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE execution private.closure_executions_v5;facts integer;publications integer;members integer;
BEGIN
 IF p_account_id IS NULL OR p_generation IS NULL THEN RAISE EXCEPTION 'CLOSURE_INPUT_INVALID'; END IF;
 SELECT * INTO execution FROM private.closure_executions_v5 e
  WHERE e.account_id=p_account_id AND e.generation=p_generation FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'CLOSURE_GENERATION_STALE'; END IF;
 PERFORM private.closure_erasure_assert_current_v5(execution);
 IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:dispatch-fact-gc:v1',0))
 THEN RAISE EXCEPTION 'ERASURE_PRODUCER_UNSETTLED'; END IF;
 IF EXISTS(SELECT 1 FROM private.dispatch_publications_v1
  WHERE audience_completed_at IS NULL AND stopped_at IS NULL)
 THEN RAISE EXCEPTION 'ERASURE_PRODUCER_UNSETTLED'; END IF;
 IF EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.account_id=p_account_id AND h.active)
 THEN RAISE EXCEPTION 'ERASURE_HOLD_ACTIVE'; END IF;
 BEGIN
  LOCK TABLE private.dispatch_match_facts_v1 IN SHARE ROW EXCLUSIVE MODE NOWAIT;
 EXCEPTION WHEN lock_not_available THEN RAISE EXCEPTION 'ERASURE_PRODUCER_UNSETTLED'; END;
 DELETE FROM private.dispatch_publication_members_v1 WHERE worker_account_id=p_account_id;
 GET DIAGNOSTICS members=ROW_COUNT;
 DELETE FROM private.dispatch_publications_v1 WHERE requester_account_id=p_account_id;
 GET DIAGNOSTICS publications=ROW_COUNT;
 -- A peer block is also personal to the closing account. Deleting its journal
 -- history cannot resurrect it in a pending audience because of the gate above.
 DELETE FROM private.dispatch_match_facts_v1
  WHERE owner_account_id=p_account_id OR peer_account_id=p_account_id;
 GET DIAGNOSTICS facts=ROW_COUNT;
 RETURN jsonb_build_object('facts',facts,'publications',publications,'memberships',members);
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_personal_erasure_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
