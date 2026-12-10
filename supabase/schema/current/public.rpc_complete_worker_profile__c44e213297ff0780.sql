CREATE OR REPLACE FUNCTION public.rpc_complete_worker_profile(p_profile_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 BEGIN PERFORM private.complete_worker_profile_v1(p_profile_id,NULL,NULL); END; $function$
