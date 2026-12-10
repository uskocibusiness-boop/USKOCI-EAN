CREATE OR REPLACE FUNCTION public.rpc_read_account_closure_execution(p_expected_user_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.closure_start_commands_v5;e private.closure_executions_v5;u uuid:=auth.uid();
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_client_request_id is null then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 select * into c from private.closure_start_commands_v5 where account_id=u and client_request_id=p_client_request_id;
 if not found then return jsonb_build_object('accountId',u,'clientRequestId',p_client_request_id,'found',false,'receipt',null,'execution',null,'authoritative',true);end if;
 select * into e from private.closure_executions_v5 where account_id=u and generation=(c.receipt->>'generation')::uuid;
 return jsonb_build_object('accountId',u,'clientRequestId',p_client_request_id,'found',true,'receipt',c.receipt,
 'execution',case when e.state='CLOSED' then e.receipt when e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then private.closure_erasure_progress_v5(e) else jsonb_build_object('accountId',u,'requestId',e.request_id,'generation',e.generation,'state',e.state,'policySha256',e.policy_sha256,'authoritative',true) end,'authoritative',true);
end $function$
