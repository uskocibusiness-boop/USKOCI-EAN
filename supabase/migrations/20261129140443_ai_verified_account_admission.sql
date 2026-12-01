-- Registration eligibility replaces DEV-only test membership. Historical test rows
-- and reservations are intentionally retained. Actual closure and Auth bans remain enforced.
CREATE OR REPLACE FUNCTION private.ai_account_eligible_v1(p_account_id uuid)
RETURNS boolean LANGUAGE sql VOLATILE SET search_path TO 'pg_catalog'
AS $eligible$
  SELECT p_account_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM auth.users u
      JOIN public.app_accounts a ON a.id=u.id
      WHERE u.id=p_account_id AND u.confirmed_at IS NOT NULL
        AND u.is_anonymous IS FALSE AND u.deleted_at IS NULL
        AND (u.banned_until IS NULL OR u.banned_until<=clock_timestamp())
    )
    AND NOT private.closure_account_restricted(p_account_id);
$eligible$;
REVOKE ALL ON FUNCTION private.ai_account_eligible_v1(uuid) FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rpc_ai_test_budget_reserve_service(p_account_id uuid, p_operation_id uuid, p_kind text, p_max_cost_microusd bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
declare
  v_budget private.ai_test_budget_v5%rowtype;
  v_existing private.ai_test_reservations_v5%rowtype;
  v_id uuid;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED'; end if;
  if p_account_id is null or p_operation_id is null or p_kind not in ('LLM','STT') or p_kind is null
    or p_max_cost_microusd is distinct from (case p_kind when 'LLM' then 250000::bigint when 'STT' then 200000::bigint end) then
    raise exception 'AI_TEST_RESERVATION_INVALID';
  end if;

  -- Match existing closure ordering before the global budget row. A closing
  -- account cannot acquire a fresh provider operation.
  perform pg_advisory_xact_lock_shared(private.closure_account_key(p_account_id));
  -- Every reservation shares this row, so different accounts cannot each spend $5.
  select * into strict v_budget from private.ai_test_budget_v5 where singleton for update;
  select * into v_existing from private.ai_test_reservations_v5 where operation_id = p_operation_id;
  if found then
    if v_existing.account_id <> p_account_id or v_existing.kind <> p_kind
      or v_existing.max_cost_microusd <> p_max_cost_microusd then
      raise exception 'AI_TEST_OPERATION_CONFLICT';
    end if;
    -- Admission is deliberately false: a retry may read its existing receipt but cannot call a provider again.
    return jsonb_build_object('admitted',false,'reservationId',v_existing.id,'replay',true,'code','AI_TEST_OPERATION_REPLAY');
  end if;

  if not v_budget.enabled or not v_budget.reservation_cap_enforced
    or clock_timestamp() >= v_budget.price_valid_until then
    return jsonb_build_object('admitted',false,'reservationId',null,'replay',false,'code','AI_TEST_BUDGET_NOT_READY');
  end if;
  if not private.ai_account_eligible_v1(p_account_id) then
    return jsonb_build_object('admitted',false,'reservationId',null,'replay',false,'code','AI_TEST_ACCOUNT_NOT_ADMITTED');
  end if;
  if v_budget.reserved_microusd + p_max_cost_microusd > v_budget.ceiling_microusd then
    return jsonb_build_object('admitted',false,'reservationId',null,'replay',false,'code','AI_TEST_BUDGET_EXHAUSTED');
  end if;

  insert into private.ai_test_reservations_v5(operation_id,account_id,kind,max_cost_microusd)
    values(p_operation_id,p_account_id,p_kind,p_max_cost_microusd) returning id into v_id;
  update private.ai_test_budget_v5 set reserved_microusd=reserved_microusd+p_max_cost_microusd where singleton;
  return jsonb_build_object('admitted',true,'reservationId',v_id,'replay',false,'code','AI_TEST_RESERVED');
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_dispatch_prepared_input_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_input_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE prepared jsonb;snapshot jsonb;budget private.ai_test_budget_v5;reservation private.ai_test_reservations_v5;
 dispatched boolean;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING errcode='42501';END IF;
 IF p_attempt_id IS NULL OR p_input_sha256 IS NULL OR p_input_sha256!~'^[0-9a-f]{64}$'
 THEN RAISE EXCEPTION 'R06_INPUT_DISPATCH_IDENTITY_REQUIRED' USING errcode='22023';END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(p_account_id));
 prepared:=public.rpc_ai_read_prepared_input_service(p_account_id,p_conversation_id,p_client_request_id,p_purpose);
 IF prepared->>'state'<>'PREPARED' THEN RETURN jsonb_build_object('state',prepared->>'state','dispatched',false);END IF;
 snapshot:=prepared->'snapshot';
 IF snapshot->>'attemptId' IS DISTINCT FROM p_attempt_id::text OR prepared->>'inputSha256' IS DISTINCT FROM p_input_sha256
 THEN RAISE EXCEPTION 'R06_INPUT_DISPATCH_MISMATCH' USING errcode='55000';END IF;
 SELECT * INTO STRICT budget FROM private.ai_test_budget_v5 WHERE singleton FOR UPDATE;
 -- Use the clock after the lock wait: neither a price window nor a lease can
 -- be extended by a statement that began before it expired.
 IF NOT budget.enabled OR NOT budget.reservation_cap_enforced OR budget.price_valid_until<=clock_timestamp()
  OR budget.reserved_microusd>budget.ceiling_microusd
  OR NOT private.ai_account_eligible_v1(p_account_id)
 THEN RETURN jsonb_build_object('state','NOT_ADMITTED','dispatched',false);END IF;
 SELECT * INTO reservation FROM private.ai_test_reservations_v5
  WHERE id=(snapshot->>'reservationId')::uuid FOR UPDATE;
 IF NOT FOUND OR reservation.operation_id IS DISTINCT FROM p_client_request_id
  OR reservation.account_id IS DISTINCT FROM p_account_id OR reservation.kind<>'LLM'
  OR reservation.max_cost_microusd<>250000 OR reservation.settled_microusd IS NOT NULL
 THEN RETURN jsonb_build_object('state','READ_ONLY','dispatched',false);END IF;
 IF p_purpose='NEED_SERVICE' THEN
  dispatched:=public.rpc_ai_dispatch_need_turn_v2_service(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id);
 ELSE
  dispatched:=(public.rpc_dispatch_worker_ai_turn_service(p_account_id,p_conversation_id,p_client_request_id,p_attempt_id)->'dispatched')='true'::jsonb;
 END IF;
 IF dispatched IS DISTINCT FROM true THEN RETURN jsonb_build_object('state','NOT_DISPATCHED','dispatched',false);END IF;
 IF p_purpose='WORKER_CAPABILITY'
  AND pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||p_account_id::text,0)) THEN
  -- Read held state in a separate volatile statement after acquiring the lock;
  -- a just-committed hold must not be hidden by the pre-acquire snapshot.
  IF NOT EXISTS(SELECT 1 FROM private.retention_holds WHERE account_id=p_account_id AND active
   AND (conversation_id IS NULL OR conversation_id=p_conversation_id))
  AND EXISTS(SELECT 1 FROM private.worker_ai_turns t JOIN public.ai_messages m ON m.id=t.user_message_id
   WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id AND t.client_request_id=p_client_request_id
    AND t.attempt_id=p_attempt_id AND m.account_id=t.account_id AND m.conversation_id=t.conversation_id
    AND m.role='USER' AND m.body=snapshot#>>'{input,userText}') THEN
  UPDATE private.worker_ai_turns SET prepared_input=NULL,prepared_input_sha256=NULL
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id AND client_request_id=p_client_request_id
    AND attempt_id=p_attempt_id AND provider_dispatched AND prepared_input_sha256=p_input_sha256;
  END IF;
 END IF;
 RETURN jsonb_build_object('state','DISPATCHED','dispatched',true,'inputSha256',p_input_sha256,'snapshot',snapshot);
END $function$;
