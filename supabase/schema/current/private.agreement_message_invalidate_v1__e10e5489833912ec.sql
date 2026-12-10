CREATE OR REPLACE FUNCTION private.agreement_message_invalidate_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare ag public.agreements;
begin
  -- No NEW row field except its Agreement ID enters the projection or any log.
  -- Serialize with lifecycle cleanup: a message cannot recreate the cache from a
  -- pre-terminal snapshot after the closing transaction deleted it.
  select * into ag from public.agreements where id=new.agreement_id for share;
  if not found or ag.status not in('CONFIRMED','SUPERSEDED')
    or private.closure_account_restricted(ag.requester_account_id)
    or private.closure_account_restricted(ag.worker_account_id) then return new; end if;
  insert into public.agreement_invalidations_v1 as cache(agreement_id,revision) values(ag.id,1)
  on conflict(agreement_id) do update set revision=cache.revision+1;
  return new;
end
$function$
