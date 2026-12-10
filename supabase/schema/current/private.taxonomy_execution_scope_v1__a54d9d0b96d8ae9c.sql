CREATE OR REPLACE FUNCTION private.taxonomy_execution_scope_v1(p_location_mode text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT CASE WHEN p_location_mode='REMOTE' THEN 'REMOTE'
   WHEN p_location_mode IN
    ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
     THEN 'ON_SITE'
   ELSE NULL END
$function$
