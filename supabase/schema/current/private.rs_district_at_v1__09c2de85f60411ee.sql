CREATE OR REPLACE FUNCTION private.rs_district_at_v1(lat numeric, lng numeric)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select b.code from private.rs_district_boundary b
 where lat is not null and lng is not null
   and extensions.st_covers(b.geom, extensions.st_setsrid(extensions.st_makepoint(lng::float8, lat::float8), 4326))
 order by b.code limit 1;
$function$
