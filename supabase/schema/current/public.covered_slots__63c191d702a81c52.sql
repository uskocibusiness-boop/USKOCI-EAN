CREATE OR REPLACE FUNCTION public.covered_slots(n needs)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(sum(s.covered_slots), 0)::integer
    from public.need_selections s
   where s.need_id = n.id and s.status = 'SELECTED';
$function$
