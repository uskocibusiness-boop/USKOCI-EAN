CREATE OR REPLACE FUNCTION private.own_task_counts(a uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object(
    'total', count(*),
    'active', count(*) filter (where n.status in ('PUBLISHED','SELECTION','ACTIVE')),
    'drafts', count(*) filter (where n.status = 'DRAFT'),
    'history', count(*) filter (where n.status in ('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')),
    'waiting', count(*) filter (where n.status in ('PUBLISHED','SELECTION','ACTIVE')
      and greatest(1, n.required_slots) - greatest(0, least(greatest(1, n.required_slots), public.covered_slots(n))) > 0
      and coalesce(public.selectable_application_count(n), 0) > 0))
  from public.needs n where n.requester_account_id = a
$function$
