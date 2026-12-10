CREATE OR REPLACE FUNCTION private.closure_taxonomy_profile_erasing_v1(a uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT auth.role()='service_role' AND EXISTS(
 SELECT 1 FROM private.closure_redaction_certificate_v5 c
 JOIN private.closure_executions_v5 e ON e.account_id=c.account_id AND e.generation=c.generation
 JOIN private.closure_actions_v5 ac ON ac.id=c.action_id AND ac.generation=e.generation
 WHERE c.backend_pid=pg_backend_pid() AND c.transaction_id=txid_current() AND c.account_id=a
 AND c.relation_oid='public.app_profiles'::regclass AND c.operation='UPDATE'
 AND c.patch@>'{"skills":[]}'::jsonb AND e.state='EXECUTING'
 AND ac.kind='RELATIONAL_REDACT' AND ac.state='DISPATCHED');
$function$
