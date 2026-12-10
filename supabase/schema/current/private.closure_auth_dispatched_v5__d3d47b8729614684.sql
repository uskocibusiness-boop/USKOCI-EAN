CREATE OR REPLACE FUNCTION private.closure_auth_dispatched_v5(a uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
 where e.account_id=a and ac.account_id=a and ac.kind='AUTH_IDENTITY_ERASE' and ac.state in('DISPATCHED','VERIFIED'))
 or exists(select 1 from private.account_closure_requests where account_id=a and state='CLOSED');
$function$
