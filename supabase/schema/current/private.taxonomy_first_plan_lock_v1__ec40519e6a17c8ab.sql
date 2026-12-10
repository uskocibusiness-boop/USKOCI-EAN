CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_lock_v1(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_state text;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_DENIED' USING errcode='42501'; END IF;
 IF p_account_id IS NULL OR p_conversation_id IS NULL OR p_client_request_id IS NULL OR p_attempt_id IS NULL THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 PERFORM private.closure_assert_open(p_account_id);
 IF p_purpose='NEED_SERVICE' THEN
  PERFORM pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
  PERFORM 1 FROM public.ai_conversations WHERE id=p_conversation_id AND account_id=p_account_id FOR UPDATE;
  SELECT state INTO v_state FROM private.ai_need_turn_commands
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
     AND client_request_id=p_client_request_id AND attempt_id=p_attempt_id FOR UPDATE;
 ELSIF p_purpose='WORKER_CAPABILITY' THEN
  PERFORM pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||p_account_id::text||p_client_request_id::text,0));
  PERFORM 1 FROM private.worker_ai_sessions WHERE account_id=p_account_id AND conversation_id=p_conversation_id FOR UPDATE;
  PERFORM 1 FROM public.ai_conversations WHERE id=p_conversation_id AND account_id=p_account_id AND purpose='PROFILE' FOR UPDATE;
  SELECT state INTO v_state FROM private.worker_ai_turns
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
     AND client_request_id=p_client_request_id AND attempt_id=p_attempt_id FOR UPDATE;
 ELSE RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 IF v_state IS NULL THEN RAISE EXCEPTION 'R06_FIRST_PLAN_DENIED' USING errcode='42501'; END IF;
 RETURN v_state='SUCCEEDED';
END; $function$
