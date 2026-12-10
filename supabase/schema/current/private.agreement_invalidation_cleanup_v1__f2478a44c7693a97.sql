CREATE OR REPLACE FUNCTION private.agreement_invalidation_cleanup_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if new.status not in('CONFIRMED','SUPERSEDED')
    or new.requester_account_id is distinct from old.requester_account_id
    or new.worker_account_id is distinct from old.worker_account_id then
    delete from public.agreement_invalidations_v1 where agreement_id=new.id;
  end if;
  return new;
end
$function$
