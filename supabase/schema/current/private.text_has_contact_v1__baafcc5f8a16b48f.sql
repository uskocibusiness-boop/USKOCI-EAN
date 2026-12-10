CREATE OR REPLACE FUNCTION private.text_has_contact_v1(t text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select t is not null and (
   regexp_replace(t, '[0-9]{1,2}\.\s?[0-9]{1,2}\.(\s?[0-9]{2,4}\.?)?', ' ', 'g') ~ '[0-9]([[:space:]./-]?[0-9]){7,}'
   or t ~* '[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)+'
   or t ~* '(https?://|www\.)'
   or t ~ '(^|[[:space:]])@[A-Za-z0-9_.]{3,}'
 );
$function$
