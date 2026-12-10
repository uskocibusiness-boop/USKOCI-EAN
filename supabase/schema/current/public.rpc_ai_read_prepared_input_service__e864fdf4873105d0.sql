CREATE OR REPLACE FUNCTION public.rpc_ai_read_prepared_input_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_purpose text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE owned jsonb;command jsonb;state_value text;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING errcode='42501';END IF;
 owned:=private.r06_prepared_input_owner_v1(p_account_id,p_conversation_id,p_client_request_id,p_purpose);command:=owned->'command';
 state_value:=owned->>'state';
 IF state_value IN('CLOSED','READ_ONLY') THEN RETURN jsonb_build_object('state',state_value);END IF;
 IF command->'prepared_input'='null'::jsonb AND command->>'prepared_at' IS NOT NULL
 THEN RETURN jsonb_build_object('state','ERASED');END IF;
 IF state_value<>'READY' THEN RETURN jsonb_build_object('state',state_value);END IF;
 IF command->'prepared_input'='null'::jsonb THEN RETURN jsonb_build_object('state',CASE WHEN command->>'prepared_at' IS NULL THEN 'ABSENT' ELSE 'ERASED' END);END IF;
 IF command#>>'{prepared_input,attemptId}' IS DISTINCT FROM command->>'attempt_id'
  OR command#>>'{prepared_input,sourceIdentity}' IS DISTINCT FROM owned->>'sourceIdentity'
 THEN RETURN jsonb_build_object('state','STALE');END IF;
 IF encode(extensions.digest((command->'prepared_input')::text,'sha256'),'hex') IS DISTINCT FROM command->>'prepared_input_sha256'
 THEN RAISE EXCEPTION 'R06_INPUT_DIGEST_MISMATCH' USING errcode='55000';END IF;
 IF NOT EXISTS(SELECT 1 FROM private.ai_test_reservations_v5 WHERE id=(command->>'prepared_reservation_id')::uuid
  AND operation_id=p_client_request_id AND account_id=p_account_id AND kind='LLM' AND max_cost_microusd=250000 AND settled_microusd IS NULL)
 THEN RETURN jsonb_build_object('state','READ_ONLY');END IF;
 IF (command->>'lease_expires_at')::timestamptz<=clock_timestamp()
 THEN RETURN jsonb_build_object('state','EXPIRED');END IF;
 RETURN jsonb_build_object('state','PREPARED','inputSha256',command->>'prepared_input_sha256','snapshot',command->'prepared_input');
END $function$
