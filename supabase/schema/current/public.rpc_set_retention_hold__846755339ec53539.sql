CREATE OR REPLACE FUNCTION public.rpc_set_retention_hold(p_account_id uuid, p_conversation_id uuid, p_hold_key text, p_active boolean, p_expected_revision bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare h private.retention_holds;
begin
 if coalesce(auth.role(),'')<>'service_role' then raise exception 'TRUSTED_SERVER_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_active is null or p_expected_revision is null or p_expected_revision<0
 or p_expected_revision>=9007199254740991 or char_length(coalesce(p_hold_key,'')) not between 8 and 128 then raise exception 'RETENTION_HOLD_INVALID' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||p_account_id::text,0));
 if not exists(select 1 from public.app_accounts where id=p_account_id) then raise exception 'RETENTION_ACCOUNT_NOT_FOUND';end if;
 select * into h from private.retention_holds where account_id=p_account_id and hold_key=p_hold_key for update;
 if found then
   if h.conversation_id is distinct from p_conversation_id then raise exception 'RETENTION_HOLD_SCOPE_MISMATCH';end if;
   if h.revision=p_expected_revision+1 and h.active=p_active then return jsonb_build_object('holdId',h.id,'revision',h.revision,'active',h.active,'idempotentReplay',true);end if;
   if h.revision<>p_expected_revision then raise exception 'RETENTION_HOLD_REVISION_STALE' using errcode='PT409';end if;
 elsif p_expected_revision<>0 then raise exception 'RETENTION_HOLD_REVISION_STALE' using errcode='PT409';end if;
 if p_conversation_id is not null and not exists(select 1 from public.ai_conversations where id=p_conversation_id and account_id=p_account_id)
 then raise exception 'RETENTION_TARGET_NOT_FOUND';end if;
 insert into private.retention_holds(account_id,hold_key,conversation_id,active,revision) values(p_account_id,p_hold_key,p_conversation_id,p_active,1)
 on conflict(account_id,hold_key) do update set active=excluded.active,revision=retention_holds.revision+1,updated_at=clock_timestamp() returning * into h;
 perform private.audit_marketplace(null,case when p_active then 'RETENTION_HOLD_SET' else 'RETENTION_HOLD_RELEASED' end,'SYSTEM',h.id,null,jsonb_build_object('revision',h.revision));
 return jsonb_build_object('holdId',h.id,'revision',h.revision,'active',h.active,'idempotentReplay',false);
end $function$
