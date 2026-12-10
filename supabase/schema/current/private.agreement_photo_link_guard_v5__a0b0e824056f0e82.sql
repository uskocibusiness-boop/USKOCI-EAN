CREATE OR REPLACE FUNCTION private.agreement_photo_link_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if exists(select 1 from unnest(new.photo_asset_ids)x left join private.agreement_photo_uploads_v5 a on a.id=x
  where a.id is null or a.attached_message_id is distinct from new.id or a.account_id<>new.sender_account_id or a.agreement_id<>new.agreement_id
  or a.agreement_version<>new.agreement_version or a.state<>'READY') then raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode='55000';end if;
 return new;
end $function$
