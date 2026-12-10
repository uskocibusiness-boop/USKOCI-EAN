CREATE OR REPLACE FUNCTION private.data_export_worker_areas_v5(v jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE item jsonb; area jsonb; result jsonb:='[]'::jsonb;
BEGIN
  IF jsonb_typeof(v) IS DISTINCT FROM 'array' THEN RETURN result; END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(v) LOOP
    IF jsonb_typeof(item) IS DISTINCT FROM 'object' THEN CONTINUE; END IF;
    SELECT coalesce(jsonb_object_agg(key,value),'{}'::jsonb) INTO area
      FROM jsonb_each(item)
      WHERE key=ANY(ARRAY['kind','countryCode','label','city','sourceRef','latitude','longitude','radiusKm']);
    BEGIN
      PERFORM private.validate_worker_areas_v1(jsonb_build_array(area));
    EXCEPTION WHEN invalid_parameter_value THEN
      -- Export follows the existing tolerant projection contract: omit only
      -- this invalid entry; do not repair its facts or reject the whole account.
      CONTINUE;
    END;
    result:=result||jsonb_build_array(area);
  END LOOP;
  -- This projects historical entries. It neither edits nor validates a new
  -- active profile set, so order and repeated valid entries remain unchanged.
  RETURN result;
END $function$
