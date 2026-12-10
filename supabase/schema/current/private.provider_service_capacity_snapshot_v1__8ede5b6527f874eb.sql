CREATE OR REPLACE FUNCTION private.provider_service_capacity_snapshot_v1(a uuid, cid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_build_object('capacity',d.capacity,'revision',d.revision,'categoryId',d.category_id)
 FROM private.provider_capacity_declarations_v1 d
 WHERE d.account_id=a AND d.category_id=cid AND d.declaration_scope='PROFILE'
 AND EXISTS(SELECT 1 FROM private.provider_service_categories_v1(a) c WHERE c.category_id=cid)
 ORDER BY d.revision DESC LIMIT 1;
$function$
