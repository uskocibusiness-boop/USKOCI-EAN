CREATE OR REPLACE FUNCTION public.discovery_for_me_categories_v1()
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Load 09.12: the categories at or below a service the CALLER confirmed with an active mode (the service path of a task
  -- runs up through parent_id, so a task outside this set cannot match the caller). Null without a V2 catalog: no filter.
  -- Only category ids, no other account's data.
  select case when not exists(select 1 from private.work_taxonomy_categories c where c.state='ESTABLISHED' and c.node_kind='ROOT') then null
   else coalesce((with recursive d(id) as (
      select m.category_id from private.taxonomy_confirmed_worker_modes_v1 m where m.worker_account_id=auth.uid() and m.active
      union select c.id from private.work_taxonomy_categories c join d on c.parent_id=d.id)
     select array_agg(id) from d),'{}'::uuid[]) end;
$function$
