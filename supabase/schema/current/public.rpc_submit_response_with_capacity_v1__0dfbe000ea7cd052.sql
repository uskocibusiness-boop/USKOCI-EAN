CREATE OR REPLACE FUNCTION public.rpc_submit_response_with_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN public.rpc_submit_response_with_scope_v2(p_need_id,p_need_revision,p_worker_profile_id,p_covered_slots,p_price_rsd,p_proposed_start_at,p_proposed_end_at,p_scope_note,p_client_request_id,p_provider_capacity,p_expected_capacity_revision,NULL::text);
END;
$function$
