CREATE OR REPLACE FUNCTION public.rpc_read_agreement_message_window_v1(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer DEFAULT 24, p_after_count integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  return private.agreement_messages_v1_view(public.rpc_read_agreement_message_window_v2(p_expected_user_id, p_agreement_id, p_target_message_id, p_before_count, p_after_count),
    'AGREEMENT_MESSAGE_WINDOW_V1');
end
$function$
