CREATE OR REPLACE FUNCTION public.rpc_support_capabilities_v5(p_expected_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);g integer:=private.support_operator_revision_v5(u);begin
 perform private.support_auth_v5(u);
 return jsonb_build_object('accountId',u,'operatorAvailable',g is not null,'canCreate',not exists(select 1 from private.closure_executions_v5 where account_id=u)
 and not exists(select 1 from private.account_closure_requests where account_id=u and state in('EXECUTING','CLOSED')),'authoritative',true);
end $function$
