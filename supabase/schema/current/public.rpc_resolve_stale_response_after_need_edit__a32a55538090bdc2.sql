CREATE OR REPLACE FUNCTION public.rpc_resolve_stale_response_after_need_edit(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN public.rpc_resolve_stale_response_with_scope_v2(p_response_id,p_expected_response_version,p_expected_need_revision,p_client_request_id,p_action,p_covered_slots,p_price_rsd,p_proposed_start_at,p_proposed_end_at,p_scope_note,p_provider_capacity,p_expected_capacity_revision,NULL::text);
END $function$
