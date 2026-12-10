CREATE OR REPLACE FUNCTION private.data_export_array_v5(v jsonb, t text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select coalesce(jsonb_agg(x order by ordinal),'[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(v)='array' then v else '[]'::jsonb end) with ordinality a(x,ordinal) where jsonb_typeof(x)=t and t in('string','number','boolean') $function$
