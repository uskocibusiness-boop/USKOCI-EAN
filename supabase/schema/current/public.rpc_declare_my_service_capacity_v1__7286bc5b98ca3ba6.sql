CREATE OR REPLACE FUNCTION public.rpc_declare_my_service_capacity_v1(p_category_id uuid, p_capacity text, p_expected_revision integer, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=private.provider_capacity_actor_v1(); r private.provider_capacity_declarations_v1; latest integer; next_revision integer;
BEGIN
 IF p_category_id IS NULL OR p_capacity IS NULL OR p_capacity NOT IN ('PRIVATE','BUSINESS') OR p_expected_revision IS NULL OR p_expected_revision<0 OR p_client_request_id IS NULL THEN RAISE EXCEPTION 'INVALID_PROVIDER_CAPACITY' USING ERRCODE='22023';END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||u::text,0));
 SELECT * INTO r FROM private.provider_capacity_declarations_v1 WHERE account_id=u AND client_request_id=p_client_request_id;
 IF FOUND THEN
  IF r.category_id IS DISTINCT FROM p_category_id OR r.capacity IS DISTINCT FROM p_capacity OR r.previous_revision IS DISTINCT FROM p_expected_revision THEN RAISE EXCEPTION 'IDEMPOTENCY_KEY_REUSED' USING ERRCODE='22023';END IF;
 ELSE
  IF NOT EXISTS(SELECT 1 FROM private.provider_service_categories_v1(u) WHERE category_id=p_category_id) THEN RAISE EXCEPTION 'SERVICE_NOT_CONFIRMED' USING ERRCODE='42501';END IF;
  SELECT coalesce(max(revision),0) INTO latest FROM private.provider_capacity_declarations_v1 WHERE account_id=u AND category_id=p_category_id;
  IF latest<>p_expected_revision THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409';END IF;
  SELECT coalesce(max(revision),0)+1 INTO next_revision FROM private.provider_capacity_declarations_v1 WHERE account_id=u;
  INSERT INTO private.provider_capacity_declarations_v1(account_id,revision,capacity,client_request_id,category_id,previous_revision)
  VALUES(u,next_revision,p_capacity,p_client_request_id,p_category_id,latest) RETURNING * INTO r;
 END IF;
 RETURN jsonb_build_object('accountId',u,'categoryId',r.category_id,'capacity',r.capacity,'revision',r.revision,'declaredAt',r.declared_at,'authoritative',true);
END $function$
