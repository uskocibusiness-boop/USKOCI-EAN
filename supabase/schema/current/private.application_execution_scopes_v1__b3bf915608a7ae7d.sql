CREATE OR REPLACE FUNCTION private.application_execution_scopes_v1(p_need_id uuid, p_worker_account_id uuid, p_match jsonb)
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT CASE WHEN coalesce((p_match->>'responseAllowed')::boolean,false) THEN
   ARRAY(SELECT s.scope FROM unnest(ARRAY['ON_SITE','REMOTE']::text[]) WITH ORDINALITY s(scope,ord)
     WHERE private.taxonomy_need_scope_admitted_v2(p_need_id,s.scope)
     ORDER BY s.ord)
 ELSE ARRAY[]::text[] END;
$function$
