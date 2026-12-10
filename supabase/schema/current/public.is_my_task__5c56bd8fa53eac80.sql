CREATE OR REPLACE FUNCTION public.is_my_task(p_need_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if not public.rpc_storage_account_open() then raise exception 'ACCOUNT_NOT_OPEN' using errcode='42501'; end if;
  return exists(select 1 from public.needs n where n.id=p_need_id and n.requester_account_id=auth.uid());
end;
$function$
