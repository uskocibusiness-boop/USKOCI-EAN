CREATE OR REPLACE FUNCTION public.rpc_read_agreement_messages_page_v1(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer DEFAULT 50, p_before_created_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  return private.agreement_messages_v1_view(public.rpc_read_agreement_messages_page_v2(p_expected_user_id, p_agreement_id, p_limit, p_before_created_at, p_before_id),
    'AGREEMENT_MESSAGES_PAGE_V1');
end
$function$
