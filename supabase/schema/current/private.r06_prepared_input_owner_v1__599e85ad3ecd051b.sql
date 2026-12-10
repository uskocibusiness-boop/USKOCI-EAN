CREATE OR REPLACE FUNCTION private.r06_prepared_input_owner_v1(a uuid, c uuid, r uuid, purpose text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE n private.ai_need_turn_commands;w private.worker_ai_turns;s private.worker_ai_sessions;
 parent public.ai_conversations;command jsonb;context jsonb;state_value text;source_identity text;
BEGIN
 IF a IS NULL OR c IS NULL OR r IS NULL OR purpose IS NULL OR purpose NOT IN('NEED_SERVICE','WORKER_CAPABILITY')
 THEN RAISE EXCEPTION 'R06_INPUT_IDENTITY_REQUIRED' USING errcode='22023';END IF;
 PERFORM private.closure_assert_open(a);
 -- A reservation operation is global; serialize preparation across both owners.
 PERFORM pg_advisory_xact_lock(hashtextextended('r06-prepared-operation:'||r::text,0));
 IF purpose='NEED_SERVICE' THEN
  PERFORM pg_advisory_xact_lock(hashtextextended('w03-account:'||a::text,0));
  SELECT * INTO parent FROM public.ai_conversations WHERE id=c AND account_id=a FOR UPDATE;
  IF NOT FOUND OR parent.purpose<>'NEED_INTAKE' OR parent.fact_schema_version<>'NEED_FACT_V2'
  THEN RAISE EXCEPTION 'R06_INPUT_NOT_OWNED' USING errcode='42501';END IF;
  SELECT * INTO n FROM private.ai_need_turn_commands WHERE account_id=a AND client_request_id=r FOR UPDATE;
  IF NOT FOUND OR n.conversation_id<>c THEN RAISE EXCEPTION 'R06_INPUT_NOT_OWNED' USING errcode='42501';END IF;
  command:=to_jsonb(n);
  IF parent.status<>'OPEN' OR n.cancelled_at IS NOT NULL THEN state_value:='CLOSED';
  ELSIF n.provider_dispatched THEN state_value:='READ_ONLY';
  ELSIF n.state<>'PROCESSING' OR n.lease_expires_at<=clock_timestamp() THEN state_value:='EXPIRED';
  ELSE
   context:=private.ai_need_turn_context(c);
   source_identity:=context->>'sha256';context:=context->'context';
   state_value:=CASE WHEN n.context_hash IS DISTINCT FROM source_identity THEN 'STALE' ELSE 'READY' END;
  END IF;
 ELSE
  PERFORM pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||a::text||r::text,0));
  SELECT * INTO s FROM private.worker_ai_sessions WHERE account_id=a AND conversation_id=c FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'R06_INPUT_NOT_OWNED' USING errcode='42501';END IF;
  SELECT * INTO parent FROM public.ai_conversations pc WHERE pc.id=c AND pc.account_id=a AND pc.purpose='PROFILE' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'R06_INPUT_NOT_OWNED' USING errcode='42501';END IF;
  SELECT * INTO w FROM private.worker_ai_turns WHERE account_id=a AND client_request_id=r FOR UPDATE;
  IF NOT FOUND OR w.conversation_id<>c THEN RAISE EXCEPTION 'R06_INPUT_NOT_OWNED' USING errcode='42501';END IF;
  command:=to_jsonb(w);
  IF parent.status<>'OPEN' OR w.cancelled_at IS NOT NULL THEN state_value:='CLOSED';
  ELSIF w.provider_dispatched THEN state_value:='READ_ONLY';
  ELSIF w.state<>'PROCESSING' OR w.lease_expires_at<=clock_timestamp() THEN state_value:='EXPIRED';
  ELSIF w.source_revision<>s.revision OR s.safety NOT IN('ALLOW','CLARIFY') OR s.base_hash IS DISTINCT FROM private.worker_ai_source_hash(a)
   THEN state_value:='STALE';
  ELSE
   context:=public.rpc_read_worker_ai_context_service(a,c);
   source_identity:=encode(extensions.digest(context::text,'sha256'),'hex');state_value:='READY';
  END IF;
 END IF;
 RETURN jsonb_build_object('state',state_value,'command',command,'context',context,'sourceIdentity',source_identity);
END $function$
