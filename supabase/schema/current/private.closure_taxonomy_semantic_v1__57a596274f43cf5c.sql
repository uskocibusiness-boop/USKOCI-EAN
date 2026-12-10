CREATE OR REPLACE FUNCTION private.closure_taxonomy_semantic_v1(v jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE answer jsonb;k text;x jsonb;
BEGIN
 IF jsonb_typeof(v)='array' THEN
  SELECT coalesce(jsonb_agg(private.closure_taxonomy_semantic_v1(value) ORDER BY ord),'[]'::jsonb) INTO answer
  FROM jsonb_array_elements(v) WITH ORDINALITY e(value,ord);RETURN answer;
 ELSIF jsonb_typeof(v)='object' THEN
  SELECT coalesce(jsonb_object_agg(key,private.closure_taxonomy_semantic_v1(value)),'{}'::jsonb) INTO answer
  FROM jsonb_each(v) WHERE key=ANY(private.closure_taxonomy_semantic_keys_v1());RETURN answer;
 END IF;
 RETURN v;
END $function$
