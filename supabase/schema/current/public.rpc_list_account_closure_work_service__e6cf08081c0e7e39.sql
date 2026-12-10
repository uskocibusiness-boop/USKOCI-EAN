CREATE OR REPLACE FUNCTION public.rpc_list_account_closure_work_service(p_limit integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;result jsonb;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_limit is null or p_limit<1 or p_limit>8 then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 b:=private.closure_erasure_binding_v5();if b is null then return '[]'::jsonb;end if;
 select coalesce(jsonb_agg(jsonb_build_object('accountId',x.account_id,'generation',x.generation)),'[]') into result from(
 select e.account_id,e.generation from private.closure_executions_v5 e where e.state='EXECUTING' and e.policy_sha256=b->>'sha256'
 and cardinality(private.closure_erasure_hard_blockers_v5(e.account_id))=0
 and (exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind in('STORAGE_DELETE','RELATIONAL_REDACT') and state<>'VERIFIED') or cardinality(private.closure_erasure_exceptions_v5(e.account_id))=0)
 order by coalesce(e.last_checked_at,e.requested_at),e.account_id limit p_limit) x;return result;
end $function$
