CREATE OR REPLACE FUNCTION private.closure_taxonomy_owner_immutable_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 -- The existing owner guard checks the resulting owner. A second narrow guard
 -- prevents moving a historical copy away from its original closing account.
 IF (to_jsonb(OLD)->TG_ARGV[0]) IS DISTINCT FROM (to_jsonb(NEW)->TG_ARGV[0])
 THEN RAISE EXCEPTION 'F01_OWNER_IMMUTABLE';END IF;
 RETURN NEW;
END $function$
