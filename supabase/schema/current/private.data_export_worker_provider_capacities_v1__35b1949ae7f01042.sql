CREATE OR REPLACE FUNCTION private.data_export_worker_provider_capacities_v1(v jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce(jsonb_agg(jsonb_build_object(
  'service',private.data_export_scalar_v5(x->'service','string'),
  'categoryId',private.data_export_scalar_v5(x->'categoryId','string'),
  'capacity',private.data_export_scalar_v5(x->'capacity','string'),
  'previousRevision',private.data_export_scalar_v5(x->'previousRevision','number')
 ) ORDER BY ord),'[]'::jsonb)
 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v)='array' THEN v ELSE '[]'::jsonb END) WITH ORDINALITY AS a(x,ord)
 WHERE jsonb_typeof(x)='object' AND x->>'capacity' IN ('PRIVATE','BUSINESS','UNKNOWN');
$function$
