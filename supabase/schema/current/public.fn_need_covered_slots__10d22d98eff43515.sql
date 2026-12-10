CREATE OR REPLACE FUNCTION public.fn_need_covered_slots(p_need_id uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(sum(s.covered_slots), 0)::integer
    from public.need_selections s
   where s.need_id = p_need_id
     and s.status = 'SELECTED';
$function$
