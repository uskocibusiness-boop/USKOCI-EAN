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
 if (not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null and coalesce(encrypted_password,'')='' and coalesce(raw_user_meta_data,'{}')='{}' and coalesce(raw_app_meta_data,'{}')='{}' and coalesce(confirmation_token,'')='' and coalesce(recovery_token,'')='' and coalesce(email_change_token_current,'')='' and coalesce(email_change_token_new,'')='' and coalesce(phone_change_token,'')='')
 or exists(select 1 from auth.sessions where user_id=p_account_id)
 or exists(select 1 from auth.mfa_factors where user_id=p_account_id)
 or exists(select 1 from auth.refresh_tokens where user_id=p_account_id::text and revoked is distinct from true)
 or exists(select 1 from auth.one_time_tokens where user_id=p_account_id)
 or exists(select 1 from auth.webauthn_credentials where user_id=p_account_id)
 or exists(select 1 from auth.identities where user_id=p_account_id and identity_data is distinct from '{}'::jsonb)) then raise exception 'CLOSURE_AUTH_NOT_CLOSED' using errcode='55000';end if;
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
end $function$
