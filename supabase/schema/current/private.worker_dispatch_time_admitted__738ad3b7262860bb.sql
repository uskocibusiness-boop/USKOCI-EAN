CREATE OR REPLACE FUNCTION private.worker_dispatch_time_admitted(nid uuid, pid uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  -- MATCH-V1 (owner 2026-10-07): the time part of "Odgovara mi" and its order live in
  -- private.worker_need_time_tier_v1; this wrapper keeps its signature for existing readers.
  return private.worker_need_time_tier_v1(nid,pid) is not null;
end;
$function$
