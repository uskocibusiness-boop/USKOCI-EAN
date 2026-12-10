CREATE OR REPLACE FUNCTION private.agreement_voice_asset_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  -- The account-closure erasure certificate (one locked row, one fixed patch, inside the service-owned SQL transaction) is the only way past this guard.
  if auth.role() = 'service_role' then
    if tg_op in ('UPDATE', 'DELETE') and private.closure_redaction_allowed_v5(tg_relid, tg_op, to_jsonb(old), case when tg_op = 'UPDATE' then to_jsonb(new) else null end) then
      if tg_op = 'DELETE' then return old; end if;
      return new;
    end if;
  end if;
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(old.account_id));
  if tg_op = 'DELETE' then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000'; end if;
  if (new.id, new.account_id, new.agreement_id, new.agreement_version, new.client_request_id, new.attempt_id, new.input_sha256, new.input_bytes, new.input_type, new.admitted_at, new.created_at)
     is distinct from (old.id, old.account_id, old.agreement_id, old.agreement_version, old.client_request_id, old.attempt_id, old.input_sha256, old.input_bytes, old.input_type, old.admitted_at, old.created_at)
     or (old.storage_path is not null and (new.storage_path, new.validated_sha256, new.byte_size, new.duration_ms) is distinct from (old.storage_path, old.validated_sha256, old.byte_size, old.duration_ms))
     or (old.attached_message_id is not null and (new.attached_message_id, new.state) is distinct from (old.attached_message_id, old.state))
     or (old.cancelled_at is not null and (new.cancelled_at, new.state) is distinct from (old.cancelled_at, old.state))
     or (old.dispatch_state = 'SETTLED' and (new.dispatch_state, new.dispatch_outcome) is distinct from (old.dispatch_state, old.dispatch_outcome))
     or (old.dispatch_state = 'DISPATCHING' and new.dispatch_state = 'NOT_DISPATCHED')
     or (old.state = 'FAILED' and new.state not in ('FAILED','CANCELLED'))
     or (old.state = 'READY' and new.state not in ('READY','CANCELLED'))
     or (old.state = 'STAGED' and new.state = 'PROCESSING') then
    raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000';
  end if;
  if new.attached_message_id is not null and not exists(select 1 from public.agreement_messages m where m.id = new.attached_message_id
      and m.sender_account_id = new.account_id and m.agreement_id = new.agreement_id and m.agreement_version = new.agreement_version and m.voice_asset_id = new.id) then
    raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode = '55000';
  end if;
  return new;
end $function$
