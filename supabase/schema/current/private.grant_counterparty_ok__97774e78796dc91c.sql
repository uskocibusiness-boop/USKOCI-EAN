CREATE OR REPLACE FUNCTION private.grant_counterparty_ok(p_agreement_id uuid, p_granter uuid, p_grantee uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists (
    select 1 from public.agreements a
    where a.id = p_agreement_id
      and p_granter <> p_grantee
      and ((a.requester_account_id = p_granter and a.worker_account_id = p_grantee)
        or (a.worker_account_id = p_granter and a.requester_account_id = p_grantee))
  );
$function$
