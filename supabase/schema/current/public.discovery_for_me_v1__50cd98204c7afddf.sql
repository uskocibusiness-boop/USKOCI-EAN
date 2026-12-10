CREATE OR REPLACE FUNCTION public.discovery_for_me_v1(p_need_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- DISCOVERY-ZAMENE (owner 2026-10-07): does this OPEN public task match the CALLER's own worker profile? The profile is
  -- always the caller's (auth.uid()); a task that is not open and published answers false, so nothing beyond Discovery leaks.
  select coalesce((select private.worker_need_match_v1(n.id,p.id)
    from public.needs n
    join public.app_profiles p on p.account_id=auth.uid() and p.kind='WORKER' and p.profile_status='ACTIVE'
   where n.id=p_need_id and n.status in ('PUBLISHED','SELECTION') and n.published_at is not null
     and n.remaining_search_closed_at is null),false);
$function$
