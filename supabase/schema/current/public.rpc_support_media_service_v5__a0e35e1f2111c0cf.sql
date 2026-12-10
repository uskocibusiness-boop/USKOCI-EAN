CREATE OR REPLACE FUNCTION public.rpc_support_media_service_v5(p_account_id uuid, p_session_id uuid, p_case_id uuid, p_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.support_cases_v5;g integer;m private.owned_media_assets;p private.agreement_photo_uploads_v5;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 g:=private.support_operator_revision_v5(p_account_id);select * into c from private.support_cases_v5 where id=p_case_id;
 if not found or(c.account_id<>p_account_id and g is null) or not exists(select 1 from private.media_evidence_refs_v5 where source_kind='SUPPORT_CASE' and source_id=c.id and asset_id=p_asset_id)
 then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
 select * into p from private.agreement_photo_uploads_v5 where id=p_asset_id and state='READY' and attached_message_id is not null;
 if found then
  if c.account_id<>p_account_id then insert into private.support_operator_audit_v5(actor_account_id,action,case_id,grant_revision) values(p_account_id,'MEDIA_READ',c.id,g);end if;
  if not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
  return jsonb_build_object('assetId',p.id,'caseId',c.id,'bucket','profile-media','path',p.storage_path,'sha256',p.sanitized_sha256,'contentType','image/jpeg','byteSize',p.byte_size,'authoritative',true);
 end if;
 select * into m from private.owned_media_assets where id=p_asset_id and state='READY' and dispatch_outcome='STORED';
 if not found then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
 if c.account_id<>p_account_id then insert into private.support_operator_audit_v5(actor_account_id,action,case_id,grant_revision) values(p_account_id,'MEDIA_READ',c.id,g);end if;
 if not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 return jsonb_build_object('assetId',m.id,'caseId',c.id,'bucket','profile-media','path',m.storage_path,'sha256',m.sanitized_sha256,'contentType','image/jpeg','byteSize',m.byte_size,'authoritative',true);
end $function$
