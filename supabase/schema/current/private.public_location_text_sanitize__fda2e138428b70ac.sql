CREATE OR REPLACE FUNCTION private.public_location_text_sanitize(value text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
declare t text := value;
begin
  -- GEO-PRIVACY 2026-11-21: public place text never carries a house number or a coordinate.
  -- Kept: street/POI/area names, ordinal street names ("27. marta"), "Blok 45", 5-digit postal codes, road codes ("E-75").
  t := regexp_replace(t, '(?<![[:alnum:]])-?\d{1,3}[.,]\d{3,}(?![[:alnum:]])', ' ', 'g');
  t := regexp_replace(t, '(?<![[:alpha:]])(br|broj|ulaz|stan|sprat|lokal|бр|број|улаз|стан|спрат|локал)\.?\s*\d{1,4}([[:alpha:]](?![[:alpha:]]))?(?![[:alnum:]])', ' ', 'gi');
  t := regexp_replace(t, '(?<![[:alnum:]-])(?<!blok )(?<!блок )\d{1,4}([[:alpha:]](?![[:alpha:]]))?(\s*[/-]\s*\d{1,4}([[:alpha:]](?![[:alpha:]]))?)?(?![[:alnum:]])(?!\.\s*[[:alpha:]])', ' ', 'gi');
  t := regexp_replace(t, '\s+', ' ', 'g');
  t := regexp_replace(t, '\s+([,;.])(?=\s|$|[,;])', '\1', 'g');
  t := regexp_replace(t, '([,;])(\s*[,;.])+', '\1', 'g');
  t := regexp_replace(t, '^[\s,;./-]+|[\s,;/-]+$', '', 'g');
  return t;
end
$function$
