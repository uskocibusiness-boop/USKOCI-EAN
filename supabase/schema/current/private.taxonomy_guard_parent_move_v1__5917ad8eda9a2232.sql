CREATE OR REPLACE FUNCTION private.taxonomy_guard_parent_move_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF NEW.parent_id IS DISTINCT FROM OLD.parent_id THEN
  RAISE EXCEPTION 'TAXONOMY_PARENT_REASSIGNMENT_FORBIDDEN';
 END IF;
 RETURN NEW;
END $function$
