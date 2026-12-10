CREATE OR REPLACE FUNCTION public.rpc_read_selection_result(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text, p_covered_slots integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  u uuid := auth.uid();
  sid uuid;
  v_command private.selection_commands%rowtype;
  v_agreement public.agreements%rowtype;
  v_request_hash text;
BEGIN
  IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
  -- A still-unexpired JWT from a revoked/foreign session is no current authority.
  -- Use the existing server guard; missing or invalid session_id never falls back.
  BEGIN
    sid := (auth.jwt()->>'session_id')::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
    RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000';
  END;
  IF NOT private.push_session_valid(u,sid) THEN
    RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000';
  END IF;
  -- Same current-account closure authority as the Agreement SELECT policy.
  -- The existing shared lock orders this read with account closure.
  PERFORM private.closure_assert_open(u);
  IF p_need_id IS NULL OR p_response_id IS NULL
     OR p_need_revision IS NULL OR p_need_revision<1
     OR p_response_version IS NULL OR p_response_version<1
     OR p_covered_slots IS NULL OR p_covered_slots NOT BETWEEN 1 AND 50
     OR p_content_hash IS NULL OR p_content_hash !~ '^[a-f0-9]{64}$'
     OR p_client_request_id IS NULL OR char_length(btrim(p_client_request_id)) NOT BETWEEN 8 AND 200 THEN
    RAISE EXCEPTION 'SELECTION_COMMAND_INVALID' USING errcode='22023';
  END IF;

  SELECT * INTO v_command FROM private.selection_commands
    WHERE requester_account_id=u AND client_request_id=p_client_request_id;
  IF NOT FOUND THEN
    -- A snapshot with no committed receipt does not prove a prior request failed.
    -- No selection lock, writer or fallback from today's candidate is invoked.
    RETURN jsonb_build_object('schema','SELECTION_RESULT_V1','authoritative',true,'found',false,'result',null);
  END IF;
  -- Recompute the writer's hash from the caller's exact reviewed intent. Do not
  -- borrow today's task, application version or capacity to fill missing data.
  v_request_hash := encode(sha256(convert_to(jsonb_build_object(
    'requesterAccountId',u,'needId',p_need_id,'needRevision',p_need_revision,
    'responseId',p_response_id,'responseVersion',p_response_version,
    'contentHash',p_content_hash,'coveredSlots',p_covered_slots
  )::text,'UTF8')),'hex');
  IF v_command.request_hash IS DISTINCT FROM v_request_hash
     OR v_command.need_id IS DISTINCT FROM p_need_id
     OR v_command.need_revision IS DISTINCT FROM p_need_revision
     OR v_command.response_id IS DISTINCT FROM p_response_id
     OR v_command.response_version IS DISTINCT FROM p_response_version
     OR v_command.response_content_hash IS DISTINCT FROM p_content_hash
     OR v_command.covered_slots IS DISTINCT FROM p_covered_slots THEN
    RAISE EXCEPTION 'IDEMPOTENCY_KEY_REUSED' USING errcode='22023';
  END IF;
  SELECT * INTO v_agreement FROM public.agreements a
    WHERE a.id=v_command.agreement_id AND a.requester_account_id=u
      AND a.selection_id=v_command.selection_id AND a.need_id=v_command.need_id
      AND a.selected_response_id=v_command.response_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SELECTION_RESULT_UNAVAILABLE' USING errcode='42501';
  END IF;
  -- Blocking/partner closure preserve the caller's own cooperation history.
  -- This minimal receipt grants no messaging, contact, location or media access.
  -- A terminal Agreement is reported honestly, never as a newly active one.
  RETURN jsonb_build_object('schema','SELECTION_RESULT_V1','authoritative',true,'found',true,
    'result',jsonb_build_object(
      'agreementId',v_agreement.id,'agreementStatus',v_agreement.status,
      'needId',v_command.need_id,'needRevision',v_command.need_revision,
      'responseId',v_command.response_id,'responseVersion',v_command.response_version,
      'contentHash',v_command.response_content_hash,'coveredSlots',v_command.covered_slots,
      'clientRequestId',v_command.client_request_id));
END;
$function$
