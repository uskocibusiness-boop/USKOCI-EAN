CREATE OR REPLACE FUNCTION public.rpc_propose_agreement_change(p_agreement_id uuid, p_expected_version integer, p_terms jsonb, p_content_hash text, p_client_request_id text)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception using
    errcode = '42501',
    message = 'LEGACY_RPC_RETIRED',
    hint = 'Use rpc_propose_agreement_change_v2 and rpc_respond_agreement_change.';
end
$function$
