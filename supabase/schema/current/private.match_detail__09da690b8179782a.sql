CREATE OR REPLACE FUNCTION private.match_detail(nid uuid, pid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s timestamptz; e timestamptz;
begin
  -- A pair of timestamps alone is not evidence of a fixed appointment:
  -- FLEXIBLE/TODAY_FLEXIBLE/TOMORROW_FLEXIBLE/WEEK_FLEXIBLE can have both.
  select n.starts_at,n.ends_at into s,e from public.needs n
    where n.id=nid and n.schedule_kind='FIXED_WINDOW';
  if s is null or e is null then s:=null; e:=null; end if;
  return private.match_detail_for_calendar_interval(nid,pid,s,e);
end;
$function$
