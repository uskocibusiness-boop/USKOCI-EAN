CREATE OR REPLACE FUNCTION public.rpc_dispatch_account_closure_action_service(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;a private.closure_actions_v5;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then perform private.closure_erasure_assert_current_v5(e);else perform private.closure_assert_current_v5(e);end if;
 select * into a from private.closure_actions_v5 where id=p_action_id and generation=e.generation and account_id=p_account_id;
 if not found or p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'CLOSURE_ATTEMPT_STALE' using errcode='PT409';end if;
 if a.state<>'PENDING' then return jsonb_build_object('admitted',false,'action',private.closure_action_document_v5(a,e));end if;
 if a.kind='STORAGE_DELETE' and a.bucket='profile-media' and private.closure_erasure_media_protected_v5(p_account_id,a.object_path) then raise exception 'CLOSURE_SCOPED_EXCEPTION' using errcode='55000';end if;
 if a.kind in('RELATIONAL_REDACT','AUTH_IDENTITY_ERASE') and exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED') then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
 if a.kind='AUTH_IDENTITY_ERASE' then
  if exists(select 1 from storage.objects where owner_id=p_account_id::text or split_part(name,'/',1)=p_account_id::text) then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
  if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and (
   cardinality(private.closure_erasure_exceptions_v5(p_account_id))>0
   or not exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='RELATIONAL_REDACT' and state='VERIFIED')
   or exists(select 1 from private.closure_redaction_steps_v5 where generation=e.generation and state<>'VERIFIED')) then raise exception 'CLOSURE_RELATIONAL_NOT_CLEAN' using errcode='55000';end if;
 end if;
 update private.closure_actions_v5 set state='DISPATCHED',dispatched_at=clock_timestamp() where id=a.id returning * into a;
 return jsonb_build_object('admitted',true,'action',private.closure_action_document_v5(a,e));
end $function$
