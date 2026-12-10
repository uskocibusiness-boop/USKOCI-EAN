CREATE OR REPLACE FUNCTION private.guard_review_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin raise exception 'REVIEW_IMMUTABLE' using errcode='42501'; end;
$function$
