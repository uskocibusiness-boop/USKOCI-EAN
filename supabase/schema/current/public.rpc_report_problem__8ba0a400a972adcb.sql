CREATE OR REPLACE FUNCTION public.rpc_report_problem(p_agreement_id uuid, p_narrative text, p_expected_terms_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  return public.rpc_report_problem(p_agreement_id, p_narrative);
end;
$function$
