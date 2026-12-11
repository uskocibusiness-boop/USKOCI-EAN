BEGIN;

SET LOCAL statement_timeout='120s';

SET LOCAL lock_timeout='5s';

DO $lab_orphan$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
  OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
  OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
  OR (SELECT sum(cardinality(relations)) FROM private.closure_dataset_catalog_v5) <> 126
  OR private.closure_source_digest_v5() IS DISTINCT FROM 'd01e9d45ddd50a4a121c2a893983ef8d849c0c25ac7f30786ae6336774d14384'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '92d636202d67022442b68b73addff21b6a075f4984489814a1ce9bb95b5f5add'
  OR to_regprocedure('private.taxonomy_capability_tier_v1(uuid,integer,uuid)') IS NOT NULL OR to_regprocedure('private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)') IS NOT NULL
  OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
 THEN RAISE EXCEPTION 'LAB_ORPHAN_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_orphan$;

DO $preflight$ BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'TAXONOMY_CAPABILITY_TIER_ROLLBACK_OWNER_REQUIRED'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'TAXONOMY_CAPABILITY_TIER_ROLLBACK_R10_GATES_OPEN'; END IF;
 IF to_regprocedure('private.taxonomy_capability_tier_v1(uuid,integer,uuid)') IS NOT NULL
  OR to_regprocedure('private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)') IS NOT NULL
 THEN RAISE EXCEPTION 'TAXONOMY_CAPABILITY_TIER_ROLLBACK_OBJECT_PRESENT'; END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION private.taxonomy_capability_tier_v1(p_need_id uuid, p_need_revision integer, p_worker_account_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 req uuid;
 found_requirement boolean := false;
 match_rank integer;
 overall_rank integer := 3;
BEGIN
 IF p_worker_account_id IS NULL OR p_need_id IS NULL OR p_need_revision IS NULL THEN
  RETURN 'NO_SAFE_MATCH';
 END IF;
 -- A snapshot is never an entitlement unless explicitly confirmed by publisher.
 IF NOT EXISTS (
  SELECT 1 FROM private.work_taxonomy_need_snapshots s
  WHERE s.need_id=p_need_id AND s.need_revision=p_need_revision
    AND s.classification_state='CONFIRMED' AND s.reviewed_by_requester
    AND s.category_id IS NOT NULL
 ) THEN RETURN 'NO_SAFE_MATCH'; END IF;
 -- The primary work type is always mandatory. Explicit additional
 -- competencies are conjunctive; they never replace the primary service.
 -- This is a capability check only and grants no notification entitlement.
 FOR req IN
  SELECT s.category_id FROM private.work_taxonomy_need_snapshots s
  WHERE s.need_id=p_need_id AND s.need_revision=p_need_revision
  UNION ALL
  SELECT x.category_id FROM private.work_taxonomy_need_skills x
  WHERE x.need_id=p_need_id AND x.need_revision=p_need_revision
 LOOP
  found_requirement := true;
  -- A worker's explicit opt-out for the requested work always wins over
  -- equivalent or related grants from a *different* confirmed skill.
  IF EXISTS (
    SELECT 1 FROM private.work_taxonomy_worker_capabilities e
    WHERE e.worker_account_id=p_worker_account_id
      AND e.category_id=req AND e.excluded
  ) THEN RETURN 'NO_SAFE_MATCH'; END IF;
  IF NOT EXISTS (SELECT 1 FROM private.work_taxonomy_categories c
                 WHERE c.id=req AND c.state<>'RETIRED') THEN
   RETURN 'NO_SAFE_MATCH';
  END IF;
  match_rank := 0;
  -- EXACT: the worker personally confirmed the canonical skill.
  IF EXISTS (
    SELECT 1 FROM private.work_taxonomy_worker_capabilities w
    WHERE w.worker_account_id=p_worker_account_id
      AND w.category_id=req AND NOT w.excluded
  ) THEN match_rank := 3;
  -- EQUIVALENT: a trusted, verified directed equivalence, not fuzzy AI proximity.
  ELSIF EXISTS (
    SELECT 1 FROM private.work_taxonomy_worker_capabilities w
    JOIN private.work_taxonomy_relations r
      ON r.source_id=w.category_id AND r.target_id=req
    WHERE w.worker_account_id=p_worker_account_id AND NOT w.excluded
      AND r.relation='EQUIVALENT_VERIFIED'
      AND r.verification='VERIFIED' AND r.evidence_ref IS NOT NULL
  ) THEN match_rank := 2;
  -- RELATED: BOTH a verified competence relationship AND THIS worker's
  -- explicit acceptance of this exact source -> target work, with opt-in.
  ELSIF EXISTS (
    SELECT 1 FROM private.work_taxonomy_worker_capabilities w
    JOIN private.work_taxonomy_relations r
      ON r.source_id=w.category_id AND r.target_id=req
    JOIN private.work_taxonomy_related_acceptances a
      ON a.worker_account_id=w.worker_account_id
     AND a.source_category_id=w.category_id AND a.target_category_id=req
     AND a.relationship_version=r.version
    WHERE w.worker_account_id=p_worker_account_id AND NOT w.excluded
      AND w.allow_related_offers
      AND r.relation='CAPABILITY_CONFIRMED'
      AND r.verification='VERIFIED' AND r.evidence_ref IS NOT NULL
  ) THEN match_rank := 1;
  END IF;
  IF match_rank=0 THEN RETURN 'NO_SAFE_MATCH'; END IF;
  overall_rank := LEAST(overall_rank,match_rank);
 END LOOP;
 IF NOT found_requirement THEN RETURN 'NO_SAFE_MATCH'; END IF;
 RETURN CASE overall_rank WHEN 3 THEN 'EXACT'
                           WHEN 2 THEN 'EQUIVALENT'
                           WHEN 1 THEN 'RELATED_CONFIRMED'
                           ELSE 'NO_SAFE_MATCH' END;
END
$function$;

REVOKE ALL ON FUNCTION private.taxonomy_capability_tier_v1(uuid,integer,uuid) FROM PUBLIC, anon, authenticated, service_role, postgres;

GRANT EXECUTE ON FUNCTION private.taxonomy_capability_tier_v1(uuid,integer,uuid) TO postgres, service_role;

CREATE OR REPLACE FUNCTION private.taxonomy_capability_tier_inherited_v1(p_need_id uuid, p_need_revision integer, p_worker_account_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE req uuid; tier text; got boolean:=false; worst integer:=4;
 has_inherited boolean:=false;
BEGIN
 IF p_need_id IS NULL OR p_need_revision IS NULL OR p_worker_account_id IS NULL
 OR NOT EXISTS (
   SELECT 1 FROM private.work_taxonomy_need_snapshots s
   WHERE s.need_id=p_need_id AND s.need_revision=p_need_revision
    AND s.classification_state='CONFIRMED' AND s.reviewed_by_requester
    AND s.category_id IS NOT NULL
 ) THEN RETURN 'NO_SAFE_MATCH'; END IF;
 FOR req IN
  SELECT s.category_id FROM private.work_taxonomy_need_snapshots s
   WHERE s.need_id=p_need_id AND s.need_revision=p_need_revision
  UNION ALL
  SELECT x.category_id FROM private.work_taxonomy_need_skills x
   WHERE x.need_id=p_need_id AND x.need_revision=p_need_revision
 LOOP
  got:=true;
  tier:=private.taxonomy_requirement_tier_inherited_v1(req,p_worker_account_id);
  IF tier='NO_SAFE_MATCH' THEN RETURN tier; END IF;
  IF tier='INHERITED_STANDARD' THEN has_inherited:=true; END IF;
  worst:=LEAST(worst,CASE tier
    WHEN 'EXACT' THEN 4 WHEN 'INHERITED_STANDARD' THEN 3
    WHEN 'EQUIVALENT' THEN 2 WHEN 'RELATED_CONFIRMED' THEN 1 ELSE 0 END);
 END LOOP;
 IF NOT got THEN RETURN 'NO_SAFE_MATCH'; END IF;
 RETURN CASE worst WHEN 4 THEN 'EXACT'
    WHEN 3 THEN 'INHERITED_STANDARD'
    WHEN 2 THEN 'EQUIVALENT'
    WHEN 1 THEN 'RELATED_CONFIRMED'
    ELSE 'NO_SAFE_MATCH' END;
END $function$;

REVOKE ALL ON FUNCTION private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid) FROM PUBLIC, anon, authenticated, service_role, postgres;

GRANT EXECUTE ON FUNCTION private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid) TO postgres, service_role;

DO $postflight$ BEGIN
 IF md5(pg_get_functiondef(to_regprocedure('private.taxonomy_capability_tier_v1(uuid,integer,uuid)')))
      IS DISTINCT FROM 'fa470ef81e607bc103a0657dce3cd8ba'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_capability_tier_v1(uuid,integer,uuid)'))
      IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_capability_tier_v1(uuid,integer,uuid)'))
      IS DISTINCT FROM 'postgres'
  OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)')))
      IS DISTINCT FROM '337e9ef3fa800d9e902c3d590b788d67'
  OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)'))
      IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)'))
      IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'TAXONOMY_CAPABILITY_TIER_ROLLBACK_POSTIMAGE_MISMATCH'; END IF;
END $postflight$;

COMMIT;
