CREATE OR REPLACE FUNCTION private.agreement_location_receipt(c private.agreement_location_commands)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('agreementId',c.agreement_id,'agreementVersion',c.agreement_version,
 'clientRequestId',c.client_request_id,'kind',c.kind,'state',c.state,'inputSha256',c.input_hash,'recordedAt',c.created_at,'authoritative',true);
$function$
