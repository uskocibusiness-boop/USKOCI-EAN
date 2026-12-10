CREATE OR REPLACE FUNCTION public.rpc_get_worker_availability()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare pid uuid; status text;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  select p.id,p.profile_status into pid,status from public.app_profiles p
    where p.account_id=auth.uid() and p.kind='WORKER';
  if pid is null then raise exception 'WORKER_PROFILE_REQUIRED' using errcode='55000'; end if;
  if status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  return private.worker_availability_document(pid);
end;
$function$
