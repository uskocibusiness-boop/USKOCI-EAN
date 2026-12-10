CREATE OR REPLACE FUNCTION private.closure_taxonomy_try_owner_v1(a uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF a IS NULL OR NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(a)) THEN RETURN false;END IF;
 RETURN NOT private.closure_account_restricted(a);
END $function$
