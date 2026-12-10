CREATE OR REPLACE FUNCTION private.agreement_voice_link_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if new.voice_asset_id is not null and not exists(select 1 from private.agreement_voice_uploads_v1 a
      where a.id = new.voice_asset_id and a.attached_message_id = new.id and a.account_id = new.sender_account_id
        and a.agreement_id = new.agreement_id and a.agreement_version = new.agreement_version and a.state = 'READY') then
    raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode = '55000';
  end if;
  return new;
end $function$
