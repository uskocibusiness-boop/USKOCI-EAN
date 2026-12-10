CREATE OR REPLACE FUNCTION private.agreement_photo_message_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare x uuid;a private.agreement_photo_uploads_v5;begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_op='UPDATE' then
  if old.photo_asset_ids is distinct from new.photo_asset_ids or(cardinality(old.photo_asset_ids)>0 and
   (new.id,new.agreement_id,new.agreement_version,new.sender_account_id,new.client_message_id,new.body) is distinct from
   (old.id,old.agreement_id,old.agreement_version,old.sender_account_id,old.client_message_id,old.body)) then raise exception 'MEDIA_MESSAGE_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 if cardinality(new.photo_asset_ids)=0 then return new;end if;
 if cardinality(new.photo_asset_ids)>6 or array_ndims(new.photo_asset_ids)<>1 or array_lower(new.photo_asset_ids,1)<>1
 or array_position(new.photo_asset_ids,null) is not null or(select count(distinct u) from unnest(new.photo_asset_ids)u)<>cardinality(new.photo_asset_ids)
 or auth.uid() is distinct from new.sender_account_id or new.client_message_id is null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 perform private.agreement_photo_context_v5(new.sender_account_id,new.agreement_id,new.agreement_version,true);
 foreach x in array new.photo_asset_ids loop
  select * into a from private.agreement_photo_uploads_v5 where id=x for update;
  if not found or a.account_id<>new.sender_account_id or a.agreement_id<>new.agreement_id or a.agreement_version<>new.agreement_version
  or a.state<>'READY' or a.attached_message_id is not null then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
 end loop;return new;
end $function$
