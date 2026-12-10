CREATE OR REPLACE FUNCTION private.worker_need_match_v1(nid uuid, pid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- MATCH-V1 (owner 2026-10-07): "Odgovara mi" as one boolean. Notifications (dispatch) and "Za mene" read exactly this.
  select coalesce((private.worker_need_fit_v1(nid,pid,true)->>'matches')::boolean,false);
$function$
