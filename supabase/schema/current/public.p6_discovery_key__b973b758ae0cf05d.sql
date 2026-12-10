CREATE OR REPLACE FUNCTION public.p6_discovery_key(value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select lower(regexp_replace(public.p6_discovery_trim(value),U&'[\0009\000A\000B\000C\000D\0020\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF]+',' ','g') collate pg_catalog."sr-Latn-RS-x-icu")
$function$
