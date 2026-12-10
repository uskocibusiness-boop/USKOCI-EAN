CREATE OR REPLACE FUNCTION private.closure_taxonomy_scope_v1(r text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;
BEGIN
 SELECT x INTO c FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x WHERE x->>'relation'=r;
 IF c IS NULL THEN RAISE EXCEPTION 'F01_RELATION_NOT_ADMITTED'; END IF;
 IF c->>'mode'='NEED' THEN
  RETURN format('t.%I in(select id from public.needs where requester_account_id=$1)',c->>'ownerColumn');
 END IF;
 RETURN format('t.%I=$1',c->>'ownerColumn');
END $function$
