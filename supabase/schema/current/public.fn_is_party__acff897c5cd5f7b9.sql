CREATE OR REPLACE FUNCTION public.fn_is_party(p_agreement_id uuid, p_uid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select exists (select 1 from public.agreements a
    where a.id = p_agreement_id and (a.requester_account_id = p_uid or a.worker_account_id = p_uid));
$function$
