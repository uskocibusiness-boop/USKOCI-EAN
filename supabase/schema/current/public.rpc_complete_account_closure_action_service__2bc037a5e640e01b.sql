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
 if a.kind='AUTH_IDENTITY_ERASE' and (not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null and coalesce(encrypted_password,'')='' and coalesce(raw_user_meta_data,'{}')='{}' and coalesce(raw_app_meta_data,'{}')='{}' and coalesce(confirmation_token,'')='' and coalesce(recovery_token,'')='' and coalesce(email_change_token_current,'')='' and coalesce(email_change_token_new,'')='' and coalesce(phone_change_token,'')='')
 or exists(select 1 from auth.sessions where user_id=p_account_id)
 or exists(select 1 from auth.mfa_factors where user_id=p_account_id)
 or exists(select 1 from auth.refresh_tokens where user_id=p_account_id::text and revoked is distinct from true)
 or exists(select 1 from auth.one_time_tokens where user_id=p_account_id)
 or exists(select 1 from auth.webauthn_credentials where user_id=p_account_id)
 or exists(select 1 from auth.identities where user_id=p_account_id and identity_data is distinct from '{}'::jsonb)) then raise exception 'CLOSURE_AUTH_NOT_CLOSED' using errcode='55000';end if;
 if a.state<>'VERIFIED' then update private.closure_actions_v5 set state='VERIFIED',verified_at=clock_timestamp(),evidence=p_evidence where id=a.id returning * into a;end if;
 return private.closure_action_document_v5(a,e)||jsonb_build_object('evidence',a.evidence);
end $function$
