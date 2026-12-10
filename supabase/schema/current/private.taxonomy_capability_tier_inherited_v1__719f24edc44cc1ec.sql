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
END $function$
