CREATE OR REPLACE FUNCTION public.rpc_storage_account_open()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 begin if auth.uid() is null then return false;end if;perform private.closure_assert_open(auth.uid());return true;end;
$function$
