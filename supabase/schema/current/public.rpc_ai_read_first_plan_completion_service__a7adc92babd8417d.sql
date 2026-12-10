CREATE OR REPLACE FUNCTION public.rpc_ai_read_first_plan_completion_service(p_writer text, p_arguments jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE aid uuid;cid uuid;rid uuid;attempt uuid;v_purpose text;fields text[];
 done boolean;v_turn_id uuid;live boolean;completed jsonb;resolved jsonb;receipt jsonb;digest text;
 h private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_DENIED' USING errcode='42501'; END IF;
 fields:=array['p_account_id','p_conversation_id','p_client_request_id','p_attempt_id','p_taxonomy_plan'];
 IF p_writer='rpc_complete_worker_ai_turn_with_first_plan_service' THEN
  v_purpose:='WORKER_CAPABILITY';fields:=fields||array['p_output'];
 ELSIF p_writer IN('rpc_ai_complete_need_turn_with_first_plan_service','rpc_ai_complete_need_location_turn_with_first_plan_service') THEN
  v_purpose:='NEED_SERVICE';fields:=fields||array['p_user_message','p_assistant_message','p_safety','p_proposals'];
  IF p_writer='rpc_ai_complete_need_location_turn_with_first_plan_service' THEN
   fields:=fields||array['p_location_context','p_location_action']; END IF;
 ELSE RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 IF jsonb_typeof(p_arguments) IS DISTINCT FROM 'object' OR pg_column_size(p_arguments)>65536
 OR NOT(p_arguments ?& fields) OR p_arguments-fields<>'{}'::jsonb THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 aid:=(p_arguments->>'p_account_id')::uuid;cid:=(p_arguments->>'p_conversation_id')::uuid;
 rid:=(p_arguments->>'p_client_request_id')::uuid;attempt:=(p_arguments->>'p_attempt_id')::uuid;
 done:=private.taxonomy_first_plan_lock_v1(aid,cid,rid,attempt,v_purpose);
 IF v_purpose='NEED_SERVICE' THEN
  SELECT t.turn_id,t.state='PROCESSING' AND t.provider_dispatched AND t.cancelled_at IS NULL
    AND t.lease_expires_at>clock_timestamp() INTO v_turn_id,live
   FROM private.ai_need_turn_commands t WHERE t.account_id=aid AND t.conversation_id=cid
    AND t.client_request_id=rid AND t.attempt_id=attempt;
 ELSE
  SELECT t.turn_id,t.state='PROCESSING' AND t.provider_dispatched AND t.cancelled_at IS NULL
    AND t.lease_expires_at>clock_timestamp() INTO v_turn_id,live
   FROM private.worker_ai_turns t WHERE t.account_id=aid AND t.conversation_id=cid
    AND t.client_request_id=rid AND t.attempt_id=attempt;
 END IF;
 IF NOT done THEN
  RETURN jsonb_build_object('state',CASE WHEN live THEN 'PENDING' ELSE 'STOPPED' END); END IF;
  digest:=private.taxonomy_first_plan_input_digest_v1(p_writer,p_arguments);
  SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1 x
  WHERE x.account_id=aid AND x.conversation_id=cid AND x.client_request_id=rid
   AND x.turn_id=v_turn_id AND x.attempt_id=attempt AND x.purpose=v_purpose;
 IF NOT FOUND OR h.catalog_resolution IS NULL
 OR h.catalog_resolution->>'completionDigest' IS DISTINCT FROM digest THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
 resolved:=h.catalog_resolution;
 IF v_purpose='WORKER_CAPABILITY' THEN completed:=private.worker_ai_turn_document(v_turn_id);
 ELSIF p_writer='rpc_ai_complete_need_location_turn_with_first_plan_service' THEN
  completed:=private.ai_location_turn_document(aid,cid,rid);
 ELSE completed:=private.ai_need_turn_status(aid,cid,rid); END IF;
 receipt:=jsonb_build_object('state',resolved->>'state','authority',
  CASE WHEN resolved->>'state'='RESOLVED' THEN 'CATALOG_ONLY' ELSE 'NONE' END,'applicability','NOT_EVALUATED')
  ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
 RETURN jsonb_build_object('state','COMPLETED','envelope',jsonb_build_object('completion',completed,'firstPlan',receipt));
END; $function$
