CREATE OR REPLACE FUNCTION private.assert_application_execution_scope_v1(p_need_id uuid, p_worker_account_id uuid, p_mode text, p_mixed boolean, p_scope text, p_match jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF p_mixed IS TRUE OR private.taxonomy_need_mixed_declared_v2(p_need_id) THEN
  IF p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE')
   OR NOT coalesce(p_scope=ANY(private.application_execution_scopes_v1(p_need_id,p_worker_account_id,p_match)),false)
  THEN RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_REQUIRED' USING errcode='22023'; END IF;
 ELSIF p_scope IS NOT NULL AND (p_scope IS DISTINCT FROM (CASE WHEN p_mode='REMOTE' THEN 'REMOTE'
  WHEN p_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
  OR NOT coalesce(p_scope=ANY(private.application_execution_scopes_v1(p_need_id,p_worker_account_id,p_match)),false)) THEN
  -- An explicitly scoped receipt remains bound to the current typed admission,
  -- even when a former mixed task no longer admits its REMOTE alternative.
  RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_INVALID' USING errcode='22023';
 END IF;
END $function$
