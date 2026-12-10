CREATE OR REPLACE FUNCTION private.agreement_voice_message_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1;
begin
  -- The account-closure erasure certificate (one locked row, one fixed patch, inside the service-owned SQL transaction) is the only way past this guard.
  if auth.role() = 'service_role' then
    if tg_op in ('UPDATE', 'DELETE') and private.closure_redaction_allowed_v5(tg_relid, tg_op, to_jsonb(old), case when tg_op = 'UPDATE' then to_jsonb(new) else null end) then
      if tg_op = 'DELETE' then return old; end if;
      return new;
    end if;
  end if;
  if tg_op = 'UPDATE' then
    if old.voice_asset_id is distinct from new.voice_asset_id
       or (old.voice_asset_id is not null and (new.id, new.agreement_id, new.agreement_version, new.sender_account_id, new.client_message_id, new.body, new.photo_asset_ids)
           is distinct from (old.id, old.agreement_id, old.agreement_version, old.sender_account_id, old.client_message_id, old.body, old.photo_asset_ids)) then
      raise exception 'MEDIA_MESSAGE_IMMUTABLE' using errcode = '55000';
    end if;
    return new;
  end if;
  if new.voice_asset_id is null then return new; end if;
  if auth.uid() is distinct from new.sender_account_id or new.client_message_id is null or btrim(new.body) <> '' or cardinality(new.photo_asset_ids) <> 0 then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
  end if;
  perform private.agreement_voice_context_v1(new.sender_account_id, new.agreement_id, new.agreement_version, true);
  select * into a from private.agreement_voice_uploads_v1 where id = new.voice_asset_id for update;
  if not found or a.account_id <> new.sender_account_id or a.agreement_id <> new.agreement_id or a.agreement_version <> new.agreement_version
     or a.state <> 'READY' or a.attached_message_id is not null then
    raise exception 'MEDIA_NOT_EDITABLE' using errcode = '42501';
  end if;
  return new;
end $function$
