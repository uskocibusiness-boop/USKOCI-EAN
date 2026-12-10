CREATE OR REPLACE FUNCTION private.viewer_same_world(p_account_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select auth.uid() is not null and private.accounts_same_world(p_account_id, auth.uid());
$function$
