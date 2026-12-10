CREATE OR REPLACE FUNCTION private.group_message_receipt_v5(m private.group_messages_v5, replayed boolean)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',m.sender_account_id,'groupId',m.group_id,'clientRequestId',m.client_request_id,
 'messageId',m.id,'sequence',m.sequence::text,'bodySha256',m.body_sha256,'createdAt',m.created_at,'idempotentReplay',replayed,'authoritative',true);
$function$
