CREATE OR REPLACE FUNCTION private.closure_action_document_v5(a private.closure_actions_v5, e private.closure_executions_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',a.account_id,'requestId',e.request_id,'generation',a.generation,'actionId',a.id,'attemptId',a.attempt_id,'kind',a.kind,'state',a.state,'bucket',a.bucket,'objectPath',a.object_path,'policySha256',e.policy_sha256);
$function$
