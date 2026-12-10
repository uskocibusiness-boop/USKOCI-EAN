CREATE OR REPLACE FUNCTION private.closure_taxonomy_export_catalog_v1()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_agg(jsonb_build_object('key',x->>'key','fields',x->'fields','dataClass',x->>'dataClass',
 'ownershipFilter',private.closure_taxonomy_scope_v1(x->>'relation')) ORDER BY x->>'key')
 FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x;
$function$
