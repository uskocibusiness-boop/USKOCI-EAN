CREATE OR REPLACE FUNCTION private.media_asset_document(a private.owned_media_assets)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('assetId',a.id,'accountId',a.account_id,'scope',a.scope,'conversationId',a.conversation_id,'profileId',a.profile_id,
  'clientRequestId',a.client_request_id,'state',a.state,'selected',a.selected,'ref',case when a.state='READY' then a.storage_path else null end,
  'sha256',case when a.state='READY' then a.sanitized_sha256 else null end,'width',case when a.state='READY' then a.width else null end,
  'height',case when a.state='READY' then a.height else null end,'byteSize',case when a.state='READY' then a.byte_size else null end,
  'contentType','image/jpeg','authoritative',true);
$function$
