CREATE OR REPLACE FUNCTION public.rpc_save_worker_capacity(p_expected_revision text, p_team_capacity jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception 'WORKER_TEAM_CAPACITY_RETIRED' using errcode='55000';
end;
$function$
