CREATE OR REPLACE FUNCTION private.need_search_time_admitted_v1(p_need_id uuid, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs%rowtype;
  execution_end timestamptz;
begin
  if p_need_id is null or p_at is null or not isfinite(p_at) then return false; end if;
  select * into n from public.needs where id=p_need_id;
  if not found then return false; end if;
  -- Dopuna 7 (owner): there is no separate application deadline; the task's own time is the only search window.
  -- Dopuna 9 t.13: the one rule lives in need_time_open_v1 (row columns), so the lists can apply it without a read per task.
  return public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,p_at);
end
$function$
