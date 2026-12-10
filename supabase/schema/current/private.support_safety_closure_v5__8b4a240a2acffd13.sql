CREATE OR REPLACE FUNCTION private.support_safety_closure_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin perform private.support_safe_exit_v5(new.reporter_account_id,new.target_account_id);return new;end $function$
