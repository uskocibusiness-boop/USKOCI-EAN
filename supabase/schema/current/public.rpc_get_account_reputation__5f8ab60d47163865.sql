CREATE OR REPLACE FUNCTION public.rpc_get_account_reputation(p_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_account_id is null or not exists(select 1 from public.app_accounts where id=p_account_id)
 or private.closure_account_restricted(auth.uid()) or private.closure_account_restricted(p_account_id)
 or (auth.uid()<>p_account_id and private.safety_pair_blocked(auth.uid(),p_account_id)) then
  raise exception 'REPUTATION_NOT_AVAILABLE' using errcode='42501';
 end if;
 return private.account_reputation(p_account_id);
end;
$function$
