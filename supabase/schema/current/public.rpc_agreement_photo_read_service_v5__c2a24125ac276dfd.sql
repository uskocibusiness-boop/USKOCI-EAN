CREATE OR REPLACE FUNCTION public.rpc_agreement_photo_read_service_v5(p_account_id uuid, p_session_id uuid, p_agreement_id uuid, p_asset_id uuid, p_message_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_photo_uploads_v5;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 perform private.agreement_photo_context_v5(p_account_id,p_agreement_id,null,false);
 select * into a from private.agreement_photo_uploads_v5 where id=p_asset_id and agreement_id=p_agreement_id and state='READY';
 if not found or(p_message_id is null and(a.account_id<>p_account_id or a.attached_message_id is not null))
 or(p_message_id is not null and not exists(select 1 from public.agreement_messages m where m.id=p_message_id and m.agreement_id=p_agreement_id
  and m.agreement_version=a.agreement_version and a.attached_message_id=m.id and a.id=any(m.photo_asset_ids))) then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 return jsonb_build_object('assetId',a.id,'agreementId',a.agreement_id,'messageId',p_message_id,'bucket','profile-media','path',a.storage_path,'sha256',a.sanitized_sha256,'contentType','image/jpeg','byteSize',a.byte_size,'authoritative',true);
end $function$
