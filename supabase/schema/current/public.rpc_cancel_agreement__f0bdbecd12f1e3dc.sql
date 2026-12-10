CREATE OR REPLACE FUNCTION public.rpc_cancel_agreement(p_agreement_id uuid, p_reason text, p_expected_terms_version integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  perform public.rpc_cancel_agreement(p_agreement_id, p_reason);
end;
$function$
