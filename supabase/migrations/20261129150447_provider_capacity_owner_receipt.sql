-- Bind receipt to authenticated owner for account-switch-safe client validation.
CREATE OR REPLACE FUNCTION public.rpc_declare_my_provider_capacity_v1(p_capacity text, p_expected_revision integer, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=private.provider_capacity_actor_v1(); r private.provider_capacity_declarations_v1; latest integer;
BEGIN
 IF p_capacity IS NULL OR p_capacity NOT IN ('PRIVATE','BUSINESS') OR p_expected_revision IS NULL OR p_expected_revision<0 OR p_client_request_id IS NULL THEN RAISE EXCEPTION 'INVALID_PROVIDER_CAPACITY' USING ERRCODE='22023';END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||u::text,0));
 SELECT * INTO r FROM private.provider_capacity_declarations_v1 WHERE account_id=u AND client_request_id=p_client_request_id;
 IF FOUND THEN
  IF r.capacity IS DISTINCT FROM p_capacity OR r.revision IS DISTINCT FROM p_expected_revision+1 THEN RAISE EXCEPTION 'IDEMPOTENCY_KEY_REUSED' USING ERRCODE='22023';END IF;
 ELSE
  SELECT coalesce(max(revision),0) INTO latest FROM private.provider_capacity_declarations_v1 WHERE account_id=u;
  IF latest<>p_expected_revision THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409';END IF;
  INSERT INTO private.provider_capacity_declarations_v1(account_id,revision,capacity,client_request_id) VALUES(u,latest+1,p_capacity,p_client_request_id) RETURNING * INTO r;
 END IF;
 RETURN jsonb_build_object('accountId',u,'capacity',r.capacity,'revision',r.revision,'declaredAt',r.declared_at,'selfDeclared',true,'authoritative',true);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_my_provider_capacity_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=private.provider_capacity_actor_v1(); r private.provider_capacity_declarations_v1;
BEGIN
 SELECT * INTO r FROM private.provider_capacity_declarations_v1 WHERE account_id=u ORDER BY revision DESC LIMIT 1;
 RETURN jsonb_build_object('accountId',u,'capacity',coalesce(r.capacity,'UNKNOWN'),'revision',coalesce(r.revision,0),'declaredAt',r.declared_at,'selfDeclared',r.revision IS NOT NULL,'authoritative',true);
END $function$;
