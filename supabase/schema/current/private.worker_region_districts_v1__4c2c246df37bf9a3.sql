CREATE OR REPLACE FUNCTION private.worker_region_districts_v1(code text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select case code
  when 'RS-VO' then array['RS-01','RS-02','RS-03','RS-04','RS-05','RS-06','RS-07']
  when 'RS-BG' then array['RS-00']
  when 'RS-SZ' then array['RS-08','RS-09','RS-12','RS-13','RS-16','RS-17','RS-18','RS-19']
  when 'RS-JI' then array['RS-10','RS-11','RS-14','RS-15','RS-20','RS-21','RS-22','RS-23','RS-24']
  when 'RS-BACKA' then array['RS-01','RS-05','RS-06']
  when 'RS-BANAT' then array['RS-02','RS-03','RS-04']
  when 'RS-SREM' then array['RS-07']
  else case when code ~ '^RS-(0[1-9]|1[0-9]|2[0-4])$' then array[code] end
 end;
$function$
