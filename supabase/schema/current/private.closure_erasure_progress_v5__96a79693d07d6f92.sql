CREATE OR REPLACE FUNCTION private.closure_erasure_progress_v5(e private.closure_executions_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',e.account_id,'requestId',e.request_id,'generation',e.generation,'state',e.state,'policySha256',e.policy_sha256,
 'adapterVersion','OWNER_AF_D22_EVENT_ERASURE_V1','ordinaryContentErased',exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='RELATIONAL_REDACT' and state='VERIFIED'),
 'completedSteps',(select count(*) from private.closure_redaction_steps_v5 where generation=e.generation and state='VERIFIED'),
 'totalSteps',cardinality(private.closure_redaction_relations_v5()),'exceptions',to_jsonb(private.closure_erasure_exceptions_v5(e.account_id)),'authoritative',true);
$function$
