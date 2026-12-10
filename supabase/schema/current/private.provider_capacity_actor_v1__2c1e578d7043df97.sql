CREATE OR REPLACE FUNCTION private.provider_capacity_actor_v1()
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=auth.uid(); sid text:=auth.jwt()->>'session_id';
BEGIN
 IF u IS NULL OR auth.role() IS DISTINCT FROM 'authenticated' OR sid IS NULL OR sid!~'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501';END IF;
 PERFORM private.closure_assert_open(u);
 IF NOT private.ai_account_eligible_v1(u) OR NOT private.push_session_valid(u,sid::uuid) THEN RAISE EXCEPTION 'ACCOUNT_NOT_ELIGIBLE' USING ERRCODE='42501';END IF;
 RETURN u;
END $function$
