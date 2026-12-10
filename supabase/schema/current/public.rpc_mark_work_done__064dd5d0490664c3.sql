CREATE OR REPLACE FUNCTION public.rpc_mark_work_done(p_agreement_id uuid, p_expected_terms_version integer)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  return public.rpc_mark_work_done(p_agreement_id);
end;
$function$
