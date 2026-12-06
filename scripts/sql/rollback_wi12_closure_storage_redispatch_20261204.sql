-- Rollback WI-12 F-325: only if the candidate body is still byte-identical; restores the exact DEV preimage.
DO $wi12_claim_rollback_preflight$
BEGIN
  IF md5(pg_get_functiondef('public.rpc_claim_account_closure_action_service(uuid,uuid)'::regprocedure)) IS DISTINCT FROM 'e0e360e8d2c32765249c8a5e5a3f00ef'
  THEN RAISE EXCEPTION 'WI12_CLAIM_ROLLBACK_DRIFT'; END IF;
END $wi12_claim_rollback_preflight$;
CREATE OR REPLACE FUNCTION public.rpc_claim_account_closure_action_service(p_account_id uuid, p_generation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;a private.closure_actions_v5;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_generation is null then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 if not found then raise exception 'CLOSURE_GENERATION_STALE' using errcode='PT409';end if;
 if e.state='CLOSED' then return jsonb_build_object('kind','CLOSED','receipt',e.receipt);end if;
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then perform private.closure_erasure_assert_current_v5(e);else perform private.closure_assert_current_v5(e);end if;
 update private.closure_executions_v5 set last_checked_at=clock_timestamp() where account_id=e.account_id;
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and not exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED')
 and not private.closure_auth_dispatched_v5(e.account_id) then perform private.closure_erasure_refresh_steps_v5(e);end if;
 select * into a from private.closure_actions_v5 where generation=e.generation and state<>'VERIFIED' order by case kind when 'STORAGE_DELETE' then 0 when 'RELATIONAL_REDACT' then 1 else 2 end,id limit 1;
 if not found then return jsonb_build_object('kind','FINALIZE','accountId',e.account_id,'generation',e.generation);end if;
 if a.kind='AUTH_IDENTITY_ERASE' and e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and cardinality(private.closure_erasure_exceptions_v5(e.account_id))>0 then
  return jsonb_build_object('kind','EXCEPTIONS_PENDING','progress',private.closure_erasure_progress_v5(e));end if;
 return private.closure_action_document_v5(a,e);
end $function$
