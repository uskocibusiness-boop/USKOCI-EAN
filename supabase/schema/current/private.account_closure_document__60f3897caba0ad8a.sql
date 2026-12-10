CREATE OR REPLACE FUNCTION private.account_closure_document(r private.account_closure_requests)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select jsonb_build_object('accountId',r.account_id,'requestId',r.id,'state',r.state,'revision',r.revision,
 'requestedAt',r.requested_at,'preparedAt',r.prepared_at,'preparation',r.preparation,
 'restricted',r.state in('READY','EXECUTING','FAILED','CLOSED'),'canExecute',false,'authoritative',true); $function$
