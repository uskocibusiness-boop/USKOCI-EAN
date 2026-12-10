CREATE OR REPLACE FUNCTION private.application_capacity_declare_v1(a uuid, c uuid, declared text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE d private.provider_capacity_declarations_v1; result jsonb;
BEGIN
 IF c IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF declared IS NULL OR declared NOT IN ('PRIVATE','BUSINESS') THEN
   RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_REQUIRED' USING ERRCODE='22023';
 END IF;
 SELECT * INTO d FROM private.provider_capacity_declarations_v1
 WHERE account_id=a AND category_id=c ORDER BY revision DESC LIMIT 1;
 IF d.capacity IS NOT DISTINCT FROM declared AND d.declaration_scope='APPLICATION' THEN
   RETURN jsonb_build_object('capacity',d.capacity,'revision',d.revision,'categoryId',d.category_id);
 END IF;
 WITH ins AS (
   INSERT INTO private.provider_capacity_declarations_v1(account_id,category_id,capacity,revision,previous_revision,client_request_id,declaration_scope)
   VALUES(a,c,declared,(SELECT coalesce(max(revision),0)+1 FROM private.provider_capacity_declarations_v1 WHERE account_id=a),
     coalesce(d.revision,0),gen_random_uuid(),'APPLICATION')
   RETURNING capacity,revision,category_id
 ) SELECT jsonb_build_object('capacity',capacity,'revision',revision,'categoryId',category_id) INTO result FROM ins;
 RETURN result;
END $function$
