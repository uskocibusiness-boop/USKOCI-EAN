CREATE OR REPLACE FUNCTION private.closure_assert_current_v5(e private.closure_executions_v5)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;
begin
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then perform private.closure_erasure_assert_current_v5(e);return;end if;
 if e.account_id is null or e.state<>'EXECUTING' then raise exception 'CLOSURE_GENERATION_STALE' using errcode='PT409';end if;
 perform 1 from private.retention_policy_sets where retired_at is null for share;
 perform 1 from private.retention_policy_rules order by id for share;
 perform 1 from private.legal_document_versions where is_active order by id for share;
 b:=private.closure_binding_v5();if b is null or b->>'sha256' is distinct from e.policy_sha256 then raise exception 'CLOSURE_POLICY_CHANGED' using errcode='55000';end if;
 if cardinality(private.closure_blockers_v5(e.account_id))>0 then raise exception 'CLOSURE_BLOCKED' using errcode='55000';end if;
 if exists(select 1 from jsonb_array_elements(e.binding#>'{execution,datasets}') d where e.requested_at+make_interval(secs=>(d->>'retentionSeconds')::integer)<=clock_timestamp()) then raise exception 'CLOSURE_RETAINED_RULE_DUE' using errcode='55000';end if;
end $function$
