CREATE OR REPLACE FUNCTION public.rpc_support_set_operator_service_v5(p_account_id uuid, p_active boolean, p_expected_revision integer, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare g private.support_operator_grants_v5;c private.support_grant_commands_v5;h text;r jsonb;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_active is null or p_expected_revision is null or p_expected_revision<0 or p_expected_revision>=2147483646 or p_client_request_id is null then raise exception 'SUPPORT_INPUT_INVALID' using errcode='22023';end if;
 perform pg_advisory_xact_lock(private.support_operator_key_v5());
 if p_active then perform private.support_safe_exit_v5(p_account_id);else perform pg_advisory_xact_lock_shared(private.closure_account_key(p_account_id));end if;
 perform pg_advisory_xact_lock(private.support_operator_key_v5());
 h:=encode(extensions.digest(jsonb_build_array(p_account_id,p_active,p_expected_revision)::text,'sha256'),'hex');
 select * into c from private.support_grant_commands_v5 where client_request_id=p_client_request_id;
 if found then if c.input_sha256<>h then raise exception 'SUPPORT_KEY_REUSED' using errcode='22023';end if;return c.receipt;end if;
 select * into g from private.support_operator_grants_v5 where singleton;
 if coalesce(g.revision,0)<>p_expected_revision then raise exception 'SUPPORT_GRANT_STALE' using errcode='PT409';end if;
 if g.active and g.account_id<>p_account_id then raise exception 'SUPPORT_OPERATOR_ALREADY_GRANTED' using errcode='55000';end if;
 if not p_active and g.account_id is distinct from p_account_id then raise exception 'SUPPORT_GRANT_STALE' using errcode='PT409';end if;
 if p_active and not exists(select 1 from auth.users where id=p_account_id and deleted_at is null and (banned_until is null or banned_until<=clock_timestamp())) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 insert into private.support_operator_grants_v5(singleton,account_id,purpose,active,revision,granted_at,updated_at)
 values(true,p_account_id,'PRIVATE_TEST_OWNER_SUPPORT',p_active,p_expected_revision+1,clock_timestamp(),clock_timestamp())
 on conflict(singleton) do update set account_id=excluded.account_id,active=excluded.active,revision=excluded.revision,granted_at=case when excluded.active then excluded.granted_at else support_operator_grants_v5.granted_at end,updated_at=excluded.updated_at;
 insert into private.support_operator_audit_v5(actor_account_id,action,grant_revision) values(p_account_id,case when p_active then 'SERVICE_GRANT' else 'SERVICE_REVOKE' end,p_expected_revision+1);
 r:=jsonb_build_object('accountId',p_account_id,'purpose','PRIVATE_TEST_OWNER_SUPPORT','active',p_active,'revision',p_expected_revision+1,'authoritative',true);
 insert into private.support_grant_commands_v5(client_request_id,account_id,input_sha256,receipt) values(p_client_request_id,p_account_id,h,r);return r;
end $function$
