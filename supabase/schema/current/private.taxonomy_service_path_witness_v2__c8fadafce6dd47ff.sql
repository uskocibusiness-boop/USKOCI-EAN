CREATE OR REPLACE FUNCTION private.taxonomy_service_path_witness_v2(p_category_id uuid, p_scope text)
 RETURNS TABLE(category_id uuid, depth integer, mode_supported boolean, path_fingerprint text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE chain(id,parent_id,node_kind,d,visited,path_doc) AS (
   SELECT c.id,c.parent_id,c.node_kind,0,ARRAY[c.id],
    jsonb_build_array(jsonb_build_object('id',c.id,'parentId',c.parent_id,'kind',c.node_kind,'label',c.label))
   FROM private.work_taxonomy_categories c
   WHERE c.id=p_category_id AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
    AND p_scope IN ('ON_SITE','REMOTE') AND EXISTS(
     SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id AND m.execution_scope=p_scope)
   UNION ALL
   SELECT p.id,p.parent_id,p.node_kind,c.d+1,c.visited||p.id,
    c.path_doc||jsonb_build_array(jsonb_build_object('id',p.id,'parentId',p.parent_id,'kind',p.node_kind,'label',p.label))
   FROM chain c JOIN private.work_taxonomy_categories p ON p.id=c.parent_id
    AND p.state='ESTABLISHED' AND p.node_kind IS NOT NULL
   WHERE NOT p.id=ANY(c.visited)
 ), valid AS (
   SELECT 1 FROM chain WHERE node_kind='ROOT' AND parent_id IS NULL
 )
 SELECT c.id,c.d,EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
  WHERE m.category_id=c.id AND m.execution_scope=p_scope),
  encode(sha256(convert_to(jsonb_build_object('mode',p_scope,'path',c.path_doc)::text,'UTF8')),'hex')
 FROM chain c WHERE c.node_kind='SERVICE' AND EXISTS(SELECT 1 FROM valid)
 ORDER BY c.d
$function$
