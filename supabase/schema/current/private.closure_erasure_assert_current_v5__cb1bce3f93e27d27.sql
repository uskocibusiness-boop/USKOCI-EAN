CREATE OR REPLACE FUNCTION private.closure_erasure_assert_current_v5(e private.closure_executions_v5)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;begin
 if e.account_id is null or e.state<>'EXECUTING' or e.binding->>'adapterVersion' is distinct from 'OWNER_AF_D22_EVENT_ERASURE_V1' then raise exception 'CLOSURE_GENERATION_STALE' using errcode='PT409';end if;
 b:=private.closure_erasure_binding_v5();
 if b is null or b->>'sha256' is distinct from e.policy_sha256 or b is distinct from e.binding then raise exception 'CLOSURE_POLICY_CHANGED' using errcode='55000';end if;
 if cardinality(private.closure_erasure_hard_blockers_v5(e.account_id))>0 then raise exception 'CLOSURE_BLOCKED' using errcode='55000';end if;
end $function$
