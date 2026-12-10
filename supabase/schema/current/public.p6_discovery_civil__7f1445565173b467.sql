CREATE OR REPLACE FUNCTION public.p6_discovery_civil(value text)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare y integer; m integer; d integer; last_day integer;
begin
 if value is null or value !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then return false; end if;
 y:=left(value,4)::integer; m:=substr(value,6,2)::integer; d:=right(value,2)::integer;
 if m<1 or m>12 then return false; end if;
 last_day:=(array[31,case when y%4=0 and (y%100<>0 or y%400=0) then 29 else 28 end,31,30,31,30,31,31,30,31,30,31])[m];
 return d between 1 and last_day;
end $function$
