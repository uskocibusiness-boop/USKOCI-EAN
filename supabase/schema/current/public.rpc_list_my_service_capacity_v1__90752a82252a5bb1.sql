CREATE OR REPLACE FUNCTION public.rpc_list_my_service_capacity_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=private.provider_capacity_actor_v1(); rows jsonb;
BEGIN
 SELECT coalesce(jsonb_agg(jsonb_build_object('categoryId',c.category_id,'label',c.label,'capacity',coalesce(d.capacity,'UNKNOWN'),'revision',coalesce(d.revision,0),'declaredAt',d.declared_at) ORDER BY c.label,c.category_id),'[]'::jsonb) INTO rows
 FROM private.provider_service_categories_v1(u) c LEFT JOIN LATERAL
 (SELECT x.capacity,x.revision,x.declared_at FROM private.provider_capacity_declarations_v1 x WHERE x.account_id=u AND x.category_id=c.category_id AND x.declaration_scope='PROFILE' ORDER BY x.revision DESC LIMIT 1) d ON true;
 RETURN jsonb_build_object('accountId',u,'services',rows,'authoritative',true);
END $function$
