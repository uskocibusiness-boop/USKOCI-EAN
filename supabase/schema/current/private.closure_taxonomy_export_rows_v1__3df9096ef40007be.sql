CREATE OR REPLACE FUNCTION private.closure_taxonomy_export_rows_v1(a uuid)
 RETURNS TABLE(key text, value jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;r record;
BEGIN
 IF a IS NULL THEN RAISE EXCEPTION 'F01_EXPORT_OWNER_REQUIRED';END IF;
 FOR c IN SELECT x FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x LOOP
  FOR r IN EXECUTE format('select to_jsonb(t) value from %s t where (%s)',(c->>'relation')::regclass,private.closure_taxonomy_scope_v1(c->>'relation')) USING a LOOP
   key:=c->>'key';value:=private.closure_taxonomy_project_v1(c->>'relation',r.value,a);RETURN NEXT;
  END LOOP;
 END LOOP;
END $function$
