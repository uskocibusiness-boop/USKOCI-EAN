CREATE OR REPLACE FUNCTION private.safety_report_context_allowed(actor uuid, target uuid, nid uuid, aid uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.agreements; n public.needs;
begin
 if aid is not null then
  select * into a from public.agreements where id=aid;
  return found and actor in(a.requester_account_id,a.worker_account_id) and target in(a.requester_account_id,a.worker_account_id)
   and actor<>target and (nid is null or nid=a.need_id);
 elsif nid is not null then
  select * into n from public.needs where id=nid;
  if not found then return false; end if;
  return (actor=n.requester_account_id and exists(select 1 from public.marketplace_responses r where r.need_id=nid and r.worker_account_id=target))
   or (target=n.requester_account_id and (n.status in('PUBLISHED','SELECTION') or exists(select 1 from public.marketplace_responses r where r.need_id=nid and r.worker_account_id=actor)));
 end if;
 return exists(select 1 from public.app_profiles where account_id=target and profile_status='ACTIVE')
  or exists(select 1 from public.agreements where actor in(requester_account_id,worker_account_id) and target in(requester_account_id,worker_account_id));
end;
$function$
