CREATE OR REPLACE FUNCTION private.provider_capacity_snapshot_v1(a uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_build_object('capacity',d.capacity,'revision',d.revision)
 FROM private.provider_capacity_declarations_v1 d WHERE d.account_id=a AND d.category_id IS NULL ORDER BY d.revision DESC LIMIT 1;
$function$
