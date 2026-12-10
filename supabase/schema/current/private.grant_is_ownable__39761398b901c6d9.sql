CREATE OR REPLACE FUNCTION private.grant_is_ownable(p_agreement_id uuid, p_channel text, p_granter uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists (
    select 1 from public.agreements a
    where a.id = p_agreement_id
      and case p_channel
        when 'EXACT_LOCATION' then a.requester_account_id = p_granter
        when 'PHONE' then p_granter in (a.requester_account_id, a.worker_account_id)
        else false
      end
  );
$function$
