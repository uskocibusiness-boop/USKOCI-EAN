CREATE OR REPLACE FUNCTION public.p6_discovery_area(area text, city text, remote boolean)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare a text:=public.p6_discovery_unquote(area); c text:=public.p6_discovery_unquote(city);
begin
 if remote then return 'Na daljinu'; end if;
 if a is null then return coalesce(c,'Lokacija nije navedena'); end if;
 if c is null or exists(select 1 from unnest(string_to_array(a,',')) s
   where lower(public.p6_discovery_trim(s) collate pg_catalog."sr-Latn-RS-x-icu")=lower(c collate pg_catalog."sr-Latn-RS-x-icu")) then return a; end if;
 return a||', '||c;
end $function$
