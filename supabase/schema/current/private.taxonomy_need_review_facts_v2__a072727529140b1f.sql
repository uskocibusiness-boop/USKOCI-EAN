CREATE OR REPLACE FUNCTION private.taxonomy_need_review_facts_v2(p_review jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_service text; v_anchor text; v_slot jsonb; v_modes text[]:=ARRAY[]::text[];
 v_handoff jsonb; v_slots jsonb;
BEGIN
 IF p_review->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
  OR jsonb_typeof(p_review->'publicProjection') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_review->'reviewedServiceModes') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM jsonb_array_elements(p_review->'publicProjection') f
    WHERE f->>'key'='need.category' AND f->>'status'<>'UNKNOWN')<>1
  OR jsonb_array_length(p_review->'reviewedServiceModes') NOT BETWEEN 1 AND 2
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 SELECT f->>'value' INTO v_service FROM jsonb_array_elements(p_review->'publicProjection') f
  WHERE f->>'key'='need.category' AND f->>'status'<>'UNKNOWN' AND jsonb_typeof(f->'value')='string';
 IF v_service IS NULL OR char_length(v_service) NOT BETWEEN 3 AND 120 OR v_service<>btrim(v_service)
  OR v_service~'[[:cntrl:]]'
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 v_slots:=p_review->'reviewedServiceModes';
 FOR v_slot IN SELECT value FROM jsonb_array_elements(v_slots) LOOP
  IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
   OR v_slot-ARRAY['service','mode']<>'{}'::jsonb
   OR v_slot->'service' IS DISTINCT FROM to_jsonb(v_service)
   OR coalesce(v_slot->>'mode','') NOT IN ('ON_SITE','REMOTE')
   OR v_slot->>'mode'=ANY(v_modes)
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
  v_modes:=array_append(v_modes,v_slot->>'mode');
 END LOOP;
 SELECT array_agg(m ORDER BY m) INTO v_modes FROM unnest(v_modes) m;
 v_anchor:=p_review#>>'{location,geography,mode}';
 -- Reuse the already existing guarded geography option, not the model's
 -- classification slots as independent consent. A mixed review must display
 -- and sign acceptsRemote=true; absence/false means single physical scope.
 IF (p_review#>'{location,geography}' ? 'acceptsRemote'
     AND jsonb_typeof(p_review#>'{location,geography,acceptsRemote}') IS DISTINCT FROM 'boolean')
  OR (('ON_SITE'=ANY(v_modes) AND 'REMOTE'=ANY(v_modes)) IS DISTINCT FROM
       (p_review#>'{location,geography,acceptsRemote}' IS NOT DISTINCT FROM 'true'::jsonb))
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF (v_anchor='REMOTE' AND v_modes<>ARRAY['REMOTE']::text[])
  OR (v_anchor IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') AND NOT ('ON_SITE'=ANY(v_modes)))
  OR (v_anchor IN ('POINT_TO_POINT','MULTI_STOP') AND 'REMOTE'=ANY(v_modes))
  OR coalesce(v_anchor,'') NOT IN ('REMOTE','STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF 'REMOTE'=ANY(v_modes) THEN
  IF (SELECT count(*) FROM jsonb_array_elements(p_review->'publicProjection') f
   WHERE f->>'key'='need.handoff' AND f->>'status'<>'UNKNOWN')<>1
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
  SELECT f->'value' INTO v_handoff FROM jsonb_array_elements(p_review->'publicProjection') f
   WHERE f->>'key'='need.handoff' AND f->>'status'<>'UNKNOWN';
  IF private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 END IF;
 RETURN jsonb_build_object('slots',v_slots,'scopes',to_jsonb(v_modes),'handoff',v_handoff,'geographyMode',v_anchor);
END
$function$
