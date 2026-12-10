-- DEV rollback preimage for Auth evidence guard. Do not apply while a closure is executing.
DO $guard$ BEGIN
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state='EXECUTING') OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'CLOSURE_ACTIVE';END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.rpc_complete_account_closure_action_service(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid, p_evidence text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;a private.closure_actions_v5;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform pg_advisory_xact_lock(private.closure_account_key(p_account_id));
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 select * into a from private.closure_actions_v5 where id=p_action_id and generation=p_generation and account_id=p_account_id;
 if e.account_id is null or a.id is null or p_attempt_id is null or a.attempt_id is distinct from p_attempt_id or a.state='PENDING' then raise exception 'CLOSURE_ATTEMPT_STALE' using errcode='PT409';end if;
 if a.kind='RELATIONAL_REDACT' then raise exception 'CLOSURE_EVIDENCE_INVALID' using errcode='22023';end if;
 if p_evidence is distinct from (case a.kind when 'STORAGE_DELETE' then 'STORAGE_OBJECT_ABSENT' else 'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED' end) then raise exception 'CLOSURE_EVIDENCE_INVALID' using errcode='22023';end if;
 if a.kind='STORAGE_DELETE' and exists(select 1 from storage.objects where bucket_id=a.bucket and name=a.object_path) then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
 if a.kind='AUTH_IDENTITY_ERASE' and (not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null and coalesce(encrypted_password,'')='' and coalesce(raw_user_meta_data,'{}')='{}' and coalesce(raw_app_meta_data,'{}')='{}') or exists(select 1 from auth.sessions where user_id=p_account_id)) then raise exception 'CLOSURE_AUTH_NOT_CLOSED' using errcode='55000';end if;
 if a.state<>'VERIFIED' then update private.closure_actions_v5 set state='VERIFIED',verified_at=clock_timestamp(),evidence=p_evidence where id=a.id returning * into a;end if;
 return private.closure_action_document_v5(a,e)||jsonb_build_object('evidence',a.evidence);
end $function$;
CREATE OR REPLACE FUNCTION public.rpc_finalize_account_closure_service(p_account_id uuid, p_generation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;v_receipt jsonb;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 if not found then raise exception 'CLOSURE_GENERATION_STALE' using errcode='PT409';end if;
 if e.state='CLOSED' then return e.receipt;end if;
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then
  perform private.closure_erasure_assert_current_v5(e);
  if cardinality(private.closure_erasure_exceptions_v5(p_account_id))>0 or exists(select 1 from private.closure_redaction_steps_v5 where generation=e.generation and state<>'VERIFIED')
  or not exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='RELATIONAL_REDACT' and state='VERIFIED') then raise exception 'CLOSURE_RELATIONAL_NOT_CLEAN' using errcode='55000';end if;
 else perform private.closure_assert_current_v5(e);end if;
 if exists(select 1 from private.closure_actions_v5 where generation=e.generation and state<>'VERIFIED')
 or exists(select 1 from storage.objects where owner_id=p_account_id::text or split_part(name,'/',1)=p_account_id::text)
 or not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null)
 or exists(select 1 from auth.sessions where user_id=p_account_id) then raise exception 'CLOSURE_EVIDENCE_INCOMPLETE' using errcode='55000';end if;
 v_receipt:=jsonb_build_object('accountId',e.account_id,'requestId',e.request_id,'generation',e.generation,'state','CLOSED','closedAt',clock_timestamp(),'policySha256',e.policy_sha256,
 'authOutcome','AUTH_IDENTITY_ERASED_SUBJECT_RETAINED','mediaOutcome','OWNED_OBJECTS_DELETED',
 'relationalOutcome',case when e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then 'ORDINARY_PERSONAL_CONTENT_ERASED' else 'RETAINED_RESTRICTED' end,
 'retainedDatasets',case when e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then '[]'::jsonb else e.binding#>'{execution,datasets}' end,'authoritative',true);
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then v_receipt:=v_receipt||jsonb_build_object('adapterVersion','OWNER_AF_D22_EVENT_ERASURE_V1','pseudonymousAuditRetained',true,'exceptions','[]'::jsonb);end if;
 update private.closure_executions_v5 set state='CLOSED',closed_at=(v_receipt->>'closedAt')::timestamptz,receipt=v_receipt where account_id=p_account_id;
 update private.account_closure_requests set state='CLOSED',revision=revision+1,closed_at=(v_receipt->>'closedAt')::timestamptz,execution_receipt=v_receipt,updated_at=clock_timestamp() where account_id=p_account_id;
 return v_receipt;
end $function$;
