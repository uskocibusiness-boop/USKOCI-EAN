CREATE OR REPLACE FUNCTION private.agreement_photo_document_v5(a private.agreement_photo_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',a.account_id,'agreementId',a.agreement_id,'agreementVersion',a.agreement_version,'clientRequestId',a.client_request_id,
 'assetId',a.id,'state',a.state,'attachedMessageId',a.attached_message_id,'photo',case when a.state='READY' then jsonb_build_object('assetId',a.id,'width',a.width,'height',a.height,'byteSize',a.byte_size,'contentType','image/jpeg') else null end,'authoritative',true);$function$
