CREATE OR REPLACE FUNCTION private.data_export_scalar_v5(v jsonb, t text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select case when jsonb_typeof(v)=t and t in('string','number','boolean') then v else 'null'::jsonb end $function$
