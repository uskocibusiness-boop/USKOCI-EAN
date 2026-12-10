-- Rollback only if the candidate function is still byte-identical. SOURCE ONLY.
BEGIN;
DO $wi17_selection_rollback_preflight$
BEGIN
  IF md5(pg_get_functiondef('private.auto_grant_exact_location_on_execution_v1()'::regprocedure))
       IS DISTINCT FROM '98443583eb64fec1779503bdebbc066d'
  THEN RAISE EXCEPTION 'WI17_SELECTION_ROLLBACK_DRIFT'; END IF;
END $wi17_selection_rollback_preflight$;
CREATE OR REPLACE FUNCTION private.auto_grant_exact_location_on_execution_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  -- Grant at confirmation, to the worker of THIS Dogovor, only when its own mode is not REMOTE.
  if new.mode = 'REMOTE' or new.state <> 'CONFIRMED' then return new; end if;
  insert into public.access_grants (agreement_id, channel, granted_by_account_id, granted_to_account_id,
    status, granted_at, revoked_at, expires_at)
  select a.id, 'EXACT_LOCATION', a.requester_account_id, a.worker_account_id, 'GRANTED', statement_timestamp(), null, null
    from public.agreements a
   where a.id = new.agreement_id and a.status = 'CONFIRMED'
     and coalesce((private.need_publication_location_readiness(a.need_id)->>'complete')::boolean, false)
  on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id) do nothing;
  return new;
end;
$function$;
COMMIT;
