CREATE OR REPLACE FUNCTION private.support_safety_capture_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin perform private.support_safety_case_v5(new);return new;end $function$
