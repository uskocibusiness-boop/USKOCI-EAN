CREATE OR REPLACE FUNCTION public.rpc_taxonomy_assign_worker_skills_service(p_worker_account_id uuid, p_skill_labels text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
BEGIN
  IF auth.role() NOT IN ('service_role', 'authenticated') THEN
    RAISE EXCEPTION 'PERMISSION_DENIED' USING errcode='42501';
  END IF;
  RETURN private.sync_worker_skills_to_taxonomy_capabilities(p_worker_account_id, p_skill_labels);
END $function$
