CREATE OR REPLACE FUNCTION private.taxonomy_browse_children_v1(p_scope text, p_parent_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_children jsonb;
 v_total integer;
BEGIN
 IF p_scope NOT IN ('ON_SITE','REMOTE') OR p_scope IS NULL
 OR p_limit IS NULL OR p_limit<1 OR p_limit>100
 OR p_offset IS NULL OR p_offset<0 OR p_offset>100000 THEN
  RETURN jsonb_build_object('action','INVALID_SCOPE_OR_PAGING',
    'notificationAuthority','NONE');
 END IF;
 IF p_parent_id IS NOT NULL AND NOT EXISTS (
   SELECT 1 FROM private.work_taxonomy_categories c
   JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
   WHERE c.id=p_parent_id AND c.state<>'RETIRED'
     AND m.execution_scope=p_scope
 ) THEN
  RETURN jsonb_build_object('action','PARENT_NOT_IN_SCOPE',
   'scope',p_scope,'notificationAuthority','NONE');
 END IF;
 SELECT count(*) INTO v_total
 FROM private.work_taxonomy_categories c
 JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
 WHERE m.execution_scope=p_scope
   AND c.parent_id IS NOT DISTINCT FROM p_parent_id
   AND c.state<>'RETIRED';
 SELECT coalesce(jsonb_agg(jsonb_build_object(
   'categoryId',x.id,'label',x.label,'parentId',x.parent_id,
   'hasChildren',x.has_children
 ) ORDER BY x.label,x.id),'[]'::jsonb) INTO v_children
 FROM (
   SELECT c.id,c.label,c.parent_id,
     EXISTS(SELECT 1 FROM private.work_taxonomy_categories ch
      JOIN private.work_taxonomy_category_modes cm ON cm.category_id=ch.id
      WHERE ch.parent_id=c.id AND ch.state<>'RETIRED'
        AND cm.execution_scope=p_scope) AS has_children
   FROM private.work_taxonomy_categories c
   JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
   WHERE m.execution_scope=p_scope
     AND c.parent_id IS NOT DISTINCT FROM p_parent_id
     AND c.state<>'RETIRED'
   ORDER BY c.label,c.id
   LIMIT p_limit OFFSET p_offset
 ) x;
 RETURN jsonb_build_object(
  'action','BROWSE','scope',p_scope,'parentId',p_parent_id,
  'children',v_children,'count',v_total,'nextOffset',
  CASE WHEN v_total>p_offset+p_limit THEN p_offset+p_limit ELSE NULL END,
  'categoryBrowseOnly',true,'notificationAuthority','NONE');
END $function$
