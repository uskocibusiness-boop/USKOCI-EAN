CREATE OR REPLACE FUNCTION private.taxonomy_need_scope_admitted_v2(p_need_id uuid, p_scope text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_category uuid;v_revision integer;v_owner uuid;v_scope text;v_handoff jsonb;v_anchor text;
BEGIN
 IF p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE') THEN RETURN false; END IF;
 SELECT n.category_id,n.revision,n.requester_account_id,
 CASE n.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE' WHEN 'STATIONARY' THEN 'ON_SITE'
 WHEN 'POINT_TO_POINT' THEN 'ON_SITE' WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE' END,d.handoff
 ,n.execution_location_mode INTO v_category,v_revision,v_owner,v_scope,v_handoff,v_anchor FROM public.needs n
 LEFT JOIN public.need_requirement_details d ON d.need_id=n.id WHERE n.id=p_need_id;
 IF NOT FOUND OR v_category IS NULL OR v_revision IS NULL OR v_owner IS NULL OR v_scope IS NULL
 OR (p_scope='ON_SITE' AND v_scope<>'ON_SITE')
 OR (p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true) THEN RETURN false; END IF;
 -- A current receipt cannot admit a detached service or one below a retired
 -- ancestor. Use the same rooted path authority as the worker scope matcher.
 IF NOT EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(v_category,p_scope) path
 WHERE path.depth=0 AND path.mode_supported) THEN RETURN false; END IF;
 RETURN EXISTS(
  SELECT 1 FROM private.work_taxonomy_need_snapshots s
  JOIN private.work_taxonomy_need_bindings_v1 b ON b.need_id=s.need_id AND b.need_revision=s.need_revision
   AND b.category_id=s.category_id AND b.catalog_version=s.catalog_version AND b.owner_account_id=v_owner
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=b.owner_account_id
   AND batch.request_key=b.request_key AND batch.source_review_id=b.source_review_id
   AND batch.purpose='NEED_SERVICE' AND batch.catalog_version=b.catalog_version
  JOIN private.ai_task_review_commands cmd ON cmd.review_id=b.source_review_id AND cmd.account_id=b.owner_account_id
   AND cmd.client_request_id=b.request_key AND cmd.need_id=b.need_id AND cmd.need_revision=b.need_revision
  WHERE s.need_id=p_need_id AND s.need_revision=v_revision AND s.category_id=v_category
   AND s.reviewed_by_requester AND s.classification_state='CONFIRMED'
   AND b.result->>'status'='BOUND_NEED_REVISION_V2'
   AND b.result->'executionScopes' IN ('["ON_SITE"]'::jsonb,'["REMOTE"]'::jsonb,'["ON_SITE","REMOTE"]'::jsonb)
   AND b.result->'executionScopes' ? p_scope
   AND b.result->'executionScopes' ? v_scope
   AND (v_scope<>'REMOTE' OR b.result->'executionScopes'='["REMOTE"]'::jsonb)
   AND (v_anchor NOT IN ('POINT_TO_POINT','MULTI_STOP') OR b.result->'executionScopes'='["ON_SITE"]'::jsonb)
   AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
    WHERE item->>'categoryId'=v_category::text AND item->>'mode'=p_scope
     AND (p_scope='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM v_handoff))
   AND cmd.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
 );
END
$function$
