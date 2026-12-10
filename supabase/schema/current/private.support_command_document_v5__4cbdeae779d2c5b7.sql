CREATE OR REPLACE FUNCTION private.support_command_document_v5(a uuid, k uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',a,'clientRequestId',k,'kind',c.kind,'state',coalesce(c.state,'ABSENT'),'caseId',c.case_id,'expectedRevision',c.expected_revision,'inputSha256',c.input_sha256,'receipt',c.receipt,'authoritative',true)
 from (select 1) x left join private.support_commands_v5 c on c.account_id=a and c.client_request_id=k
$function$
