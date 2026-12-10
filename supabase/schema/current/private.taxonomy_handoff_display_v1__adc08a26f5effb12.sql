CREATE OR REPLACE FUNCTION private.taxonomy_handoff_display_v1(p jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE parts text[]:='{}';countries text;
BEGIN
 IF p IS NULL OR NOT private.taxonomy_handoff_valid_v1(p) THEN RETURN NULL; END IF;
 IF p->'required'='false'::jsonb THEN RETURN 'Bez fizičke predaje'; END IF;
 IF p ? 'shippingCountries' THEN
  SELECT string_agg(value,', ' ORDER BY ord) INTO countries
    FROM jsonb_array_elements_text(p->'shippingCountries') WITH ORDINALITY t(value,ord);
  parts:=array_append(parts,'Slanje: '||countries);
 END IF;
 IF p ? 'localExchange' THEN parts:=array_append(parts,
   'Lično preuzimanje: '||(p#>>'{localExchange,city}')||' ('||(p#>>'{localExchange,countryCode}')||')'); END IF;
 RETURN array_to_string(parts,' ili ');
END $function$
