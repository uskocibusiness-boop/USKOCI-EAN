CREATE OR REPLACE FUNCTION private.group_agreement_changed_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin perform private.group_sync_agreement_v5(new);return new;end $function$
