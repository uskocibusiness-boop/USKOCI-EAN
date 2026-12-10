CREATE OR REPLACE FUNCTION private.agreement_list_search_v1(p_value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  SELECT btrim(regexp_replace(replace(regexp_replace(lower(normalize(
    translate(replace(replace(replace(lower(coalesce(p_value,'')),'љ','lj'),'њ','nj'),'џ','dž'),
      'абвгдђежзијклмнопрстћуфхцчш','abvgdđežzijklmnoprstćufhcčš'), NFKD)),
    U&'[\0300-\036f]','','g'),'đ','d'),'[^a-z0-9]+',' ','g'));
$function$
