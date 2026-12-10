CREATE OR REPLACE FUNCTION public.rpc_ai_complete_need_location_turn_with_first_plan_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_location_context jsonb, p_location_action text, p_taxonomy_plan jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE completed jsonb;plan jsonb;was_completed boolean;
BEGIN
 was_completed:=private.taxonomy_first_plan_lock_v1(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id,'NEED_SERVICE');
 completed:=public.rpc_ai_complete_need_location_turn_v1_service(p_account_id,p_conversation_id,p_client_request_id,
  p_attempt_id,p_user_message,p_assistant_message,p_safety,p_proposals,p_location_context,p_location_action);
 plan:=private.taxonomy_first_plan_complete_receipt_v1(p_account_id,p_conversation_id,p_client_request_id,
  p_attempt_id,'NEED_SERVICE',p_safety,completed->'turn',p_taxonomy_plan,
  private.taxonomy_first_plan_input_digest_v1('rpc_ai_complete_need_location_turn_with_first_plan_service',
   jsonb_build_object('p_user_message',p_user_message,'p_assistant_message',p_assistant_message,
    'p_safety',p_safety,'p_proposals',p_proposals,'p_location_context',p_location_context,
    'p_location_action',p_location_action,'p_taxonomy_plan',p_taxonomy_plan)),was_completed);
 RETURN jsonb_build_object('completion',completed,'firstPlan',plan);
END; $function$
