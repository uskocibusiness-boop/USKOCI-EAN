CREATE OR REPLACE FUNCTION public.rpc_get_my_provider_capacity_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=private.provider_capacity_actor_v1(); r private.provider_capacity_declarations_v1;
BEGIN
 SELECT * INTO r FROM private.provider_capacity_declarations_v1 WHERE account_id=u AND category_id IS NULL ORDER BY revision DESC LIMIT 1;
 RETURN jsonb_build_object('accountId',u,'capacity',coalesce(r.capacity,'UNKNOWN'),'revision',coalesce(r.revision,0),'declaredAt',r.declared_at,'selfDeclared',r.revision IS NOT NULL,'authoritative',true);
END $function$
