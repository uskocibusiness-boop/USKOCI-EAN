CREATE OR REPLACE FUNCTION public.rpc_complete_worker_ai_turn_with_first_plan_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_output jsonb, p_taxonomy_plan jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE completed jsonb;plan jsonb;was_completed boolean;
BEGIN
 was_completed:=private.taxonomy_first_plan_lock_v1(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id,'WORKER_CAPABILITY');
 completed:=public.rpc_complete_worker_ai_turn_service(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id,p_output);
 plan:=private.taxonomy_first_plan_complete_receipt_v1(p_account_id,p_conversation_id,p_client_request_id,
  p_attempt_id,'WORKER_CAPABILITY',p_output->>'safety',completed,p_taxonomy_plan,
  private.taxonomy_first_plan_input_digest_v1('rpc_complete_worker_ai_turn_with_first_plan_service',
   jsonb_build_object('p_output',p_output,'p_taxonomy_plan',p_taxonomy_plan)),was_completed);
 RETURN jsonb_build_object('completion',completed,'firstPlan',plan);
END; $function$
