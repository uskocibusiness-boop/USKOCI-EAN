CREATE OR REPLACE FUNCTION public.need_relative_schedule_end_v1(p_kind text, p_published timestamp with time zone, p_timezone text)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- The end of a relative period (today / tomorrow / this week) from its publication; only the given values are read.
  select private.relative_schedule_end_v5(p_kind,p_published,p_timezone);
$function$
