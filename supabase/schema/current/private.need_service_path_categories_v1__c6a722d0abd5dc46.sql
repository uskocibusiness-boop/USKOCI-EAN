CREATE OR REPLACE FUNCTION private.need_service_path_categories_v1(p_need_id uuid)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Load 09.12: the categories of a task's service path (itself and its ancestors through parent_id, both execution
  -- scopes). With the V2 catalog a worker matches a task only through an active confirmed mode on one of them
  -- (taxonomy_scope_fit_v2), so this is an exact pre-filter for candidate loops. Null without a V2 catalog: no filter.
  select case when not exists(select 1 from private.work_taxonomy_categories c where c.state='ESTABLISHED' and c.node_kind='ROOT') then null
   else coalesce((select array_agg(distinct w.category_id) from public.needs n
     cross join lateral (select category_id from private.taxonomy_service_path_witness_v2(n.category_id,'ON_SITE')
       union select category_id from private.taxonomy_service_path_witness_v2(n.category_id,'REMOTE')) w
     where n.id=p_need_id and n.category_id is not null),'{}'::uuid[]) end;
$function$
