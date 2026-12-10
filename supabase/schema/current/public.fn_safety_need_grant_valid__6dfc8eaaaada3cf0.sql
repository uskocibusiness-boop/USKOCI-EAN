CREATE OR REPLACE FUNCTION public.fn_safety_need_grant_valid(p_need_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select auth.uid() is not null and exists(select 1 from public.agreements a join public.access_grants g on g.agreement_id=a.id
 where a.need_id=p_need_id and a.status='CONFIRMED' and a.worker_account_id=auth.uid()
 and private.agreement_exact_location_applicable_v1(a.id)
 and g.channel='EXACT_LOCATION' and g.status='GRANTED' and g.granted_to_account_id=auth.uid() and g.granted_by_account_id=a.requester_account_id
 and (g.expires_at is null or g.expires_at>statement_timestamp()) and private.safety_grant_valid(g.granted_by_account_id,g.granted_to_account_id,g.granted_at)); $function$
