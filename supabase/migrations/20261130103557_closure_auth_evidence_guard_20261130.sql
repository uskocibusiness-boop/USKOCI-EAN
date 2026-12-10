-- Closure Auth completion and finalization use identical restrictive evidence.
-- Does not activate any policy, modify Auth rows, or repin a digest.
DO $candidate$
DECLARE c text; f text;
 cs regprocedure:='public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)'::regprocedure;
 fs regprocedure:='public.rpc_finalize_account_closure_service(uuid,uuid)'::regprocedure;
 old_guard text:=$old$not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null and coalesce(encrypted_password,'')='' and coalesce(raw_user_meta_data,'{}')='{}' and coalesce(raw_app_meta_data,'{}')='{}') or exists(select 1 from auth.sessions where user_id=p_account_id)$old$;
 new_guard text:=$new$not exists(select 1 from auth.users where id=p_account_id and deleted_at is not null and coalesce(encrypted_password,'')='' and coalesce(raw_user_meta_data,'{}')='{}' and coalesce(raw_app_meta_data,'{}')='{}' and coalesce(confirmation_token,'')='' and coalesce(recovery_token,'')='' and coalesce(email_change_token_current,'')='' and coalesce(email_change_token_new,'')='' and coalesce(phone_change_token,'')='')
 or exists(select 1 from auth.sessions where user_id=p_account_id)
 or exists(select 1 from auth.mfa_factors where user_id=p_account_id)
 or exists(select 1 from auth.refresh_tokens where user_id=p_account_id::text and revoked is distinct from true)
 or exists(select 1 from auth.one_time_tokens where user_id=p_account_id)
 or exists(select 1 from auth.webauthn_credentials where user_id=p_account_id)
 or exists(select 1 from auth.identities where user_id=p_account_id and identity_data is distinct from '{}'::jsonb)$new$;
 final_anchor text:=$anchor$if e.state='CLOSED' then return e.receipt;end if;$anchor$;
BEGIN
 IF private.closure_erasure_binding_v5() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state='EXECUTING') THEN RAISE EXCEPTION 'CLOSURE_ACTIVE'; END IF;
 c:=pg_get_functiondef(cs); f:=pg_get_functiondef(fs);
 IF md5(c)<>'84c0f8d0a0bbed0a18bbf1edc3f0a611' OR md5(f)<>'77182881349acebea00f1d0f66f19b5a' OR strpos(c,old_guard)=0 OR strpos(f,final_anchor)=0 THEN RAISE EXCEPTION 'SOURCE_DRIFT'; END IF;
 EXECUTE replace(c,old_guard,new_guard);
 EXECUTE replace(f,final_anchor,final_anchor||E'\n if ('||new_guard||') then raise exception ''CLOSURE_AUTH_NOT_CLOSED'' using errcode=''55000'';end if;');
 IF private.closure_erasure_binding_v5() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.retention_ai_source_ready() IS DISTINCT FROM false THEN RAISE EXCEPTION 'UNEXPECTED_GATE_STATE'; END IF;
END $candidate$;
