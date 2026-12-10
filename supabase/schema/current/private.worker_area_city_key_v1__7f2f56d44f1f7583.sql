CREATE OR REPLACE FUNCTION private.worker_area_city_key_v1(value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select regexp_replace(translate(replace(replace(replace(lower(btrim(coalesce(value,''))),'љ','lj'),'њ','nj'),'џ','dz'),
 'абвгдђежзијклмнопрстћуфхцчшčćšžđ','abvgddezzijklmnoprstcufhccsccszd'),'\s+',' ','g');
$function$
