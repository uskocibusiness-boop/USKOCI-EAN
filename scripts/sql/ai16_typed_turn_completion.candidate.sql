-- Existing turn completion and hint storage, typed catalog cutover.
-- Only one capture writer and first-plan receipt. No new table or RPC.
BEGIN;
DO $typed_completion_guard$ BEGIN RAISE EXCEPTION 'TYPED_COMPLETION_INTEGRAL_REVIEW_REQUIRED'; END $typed_completion_guard$;
DO $typed_completion_preimage$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)'::regprocedure)) IS DISTINCT FROM '0e88345092d21b62c1c140bdaae2e00d' THEN RAISE EXCEPTION 'TYPED_COMPLETION_PREIMAGE_DRIFT: taxonomy_first_plan_complete_receipt_v1'; END IF;
 IF md5(pg_get_functiondef('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)'::regprocedure)) IS DISTINCT FROM 'c363facdb26d33ae872e25e6a79e4306' THEN RAISE EXCEPTION 'TYPED_COMPLETION_PREIMAGE_DRIFT: rpc_taxonomy_capture_gemini_turn_hints_service'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)'::regprocedure)) IS DISTINCT FROM '547d43c7108780d54f3d2d9d90dd12e4' THEN RAISE EXCEPTION 'TYPED_COMPLETION_PREIMAGE_DRIFT: taxonomy_resolved_turn_proposals_v1'; END IF;
END $typed_completion_preimage$;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_capture_gemini_turn_hints_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_turn_id uuid, p_attempt_id uuid, p_purpose text, p_catalog_version bigint, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_source text;v_digest text;v_existing private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 v_row jsonb;v_count integer;v_seen text[]:=ARRAY[]::text[];v_normalized text;v_typed boolean;
BEGIN
 PERFORM private.closure_assert_open(p_account_id);
 -- Definer privileges alone are not authorization; require the actual JWT role.
 IF coalesce(auth.jwt()->>'role','') <> 'service_role' THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_DENIED' USING errcode='42501';
 END IF;
 IF p_account_id IS NULL OR p_conversation_id IS NULL OR
    p_client_request_id IS NULL OR p_turn_id IS NULL OR p_attempt_id IS NULL OR
    p_purpose NOT IN ('WORKER_CAPABILITY','NEED_SERVICE') OR
    coalesce(p_catalog_version,0) < 1 OR
    jsonb_typeof(p_proposals) IS DISTINCT FROM 'array' OR
    pg_column_size(p_proposals)>18000 THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_INVALID' USING errcode='22023';
 END IF;
 v_count:=jsonb_array_length(p_proposals);
 v_typed:=p_proposals#>>'{0,schema}' IS NOT DISTINCT FROM 'CATALOG_PROPOSAL_V2';
 IF (p_purpose='WORKER_CAPABILITY' AND v_count NOT BETWEEN 1 AND 24)
    OR (p_purpose='NEED_SERVICE' AND v_count NOT BETWEEN 1 AND (CASE WHEN v_typed THEN 2 ELSE 6 END)) THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_INVALID' USING errcode='22023';
 END IF;
 FOR v_row IN SELECT value FROM jsonb_array_elements(p_proposals) LOOP
   IF v_typed THEN
    -- Only a bounded untrusted hint here. Full structural validation belongs
    -- to the existing owned completion and final signed Save, not a second resolver.
    IF jsonb_typeof(v_row) IS DISTINCT FROM 'object'
     OR v_row->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2'
     OR v_row->'version' IS DISTINCT FROM to_jsonb(p_catalog_version)
     OR jsonb_typeof(v_row->'catalogFingerprint') IS DISTINCT FROM 'string'
     OR (v_row->>'catalogFingerprint')!~'^[0-9a-f]{64}$'
     OR jsonb_typeof(v_row->'service') IS DISTINCT FROM 'string'
     OR char_length(v_row->>'service') NOT BETWEEN 3 AND 120
     OR v_row->>'service'<>btrim(v_row->>'service')
     OR v_row->>'mode' IS NULL OR v_row->>'mode' NOT IN ('ON_SITE','REMOTE')
     OR (v_row?'handoff' AND (v_row->>'mode'<>'REMOTE' OR private.taxonomy_handoff_valid_v1(v_row->'handoff') IS NOT TRUE))
    THEN RAISE EXCEPTION 'TAXONOMY_CAPTURE_PLAN_INVALID' USING errcode='22023'; END IF;
   ELSIF jsonb_typeof(v_row)<>'object'
      OR NOT (v_row ?& array['service','mode','action','categoryId','parentId','proposedPath','reason','catalogVersion'])
      OR (v_row-array['service','mode','action','categoryId','parentId','proposedPath','reason','catalogVersion','handoff'])<>'{}'::jsonb
      OR (v_row?'handoff' AND (v_row->>'mode'<>'REMOTE'
          OR NOT private.taxonomy_handoff_valid_v1(v_row->'handoff')))
      OR jsonb_typeof(v_row->'service') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'reason') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'mode') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'action') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'categoryId') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'parentId') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_row->'catalogVersion') IS DISTINCT FROM 'number'
      OR char_length(btrim(v_row->>'service')) NOT BETWEEN 3 AND 120
      OR char_length(btrim(v_row->>'reason')) NOT BETWEEN 10 AND 1000
      OR v_row->>'mode' NOT IN ('REMOTE','ON_SITE')
      OR v_row->>'action' NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
      OR (v_row->>'catalogVersion')::bigint IS DISTINCT FROM p_catalog_version
      OR jsonb_typeof(v_row->'proposedPath')<>'array'
      OR (v_row->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') AND
          (v_row->>'categoryId' IS NULL OR v_row->>'categoryId'=''
           OR v_row->>'parentId'<>'' OR jsonb_array_length(v_row->'proposedPath')<>0))
      OR (v_row->>'action'='CREATE_CHILD' AND
          (v_row->>'categoryId'<>'' OR v_row->>'parentId' IS NULL
           OR v_row->>'parentId'='' OR jsonb_array_length(v_row->'proposedPath')<1))
      OR (v_row->>'action'='CREATE_NEW_BRANCH' AND
          (v_row->>'categoryId'<>'' OR v_row->>'parentId'<>''
           OR jsonb_array_length(v_row->'proposedPath')<1))
   THEN RAISE EXCEPTION 'TAXONOMY_CAPTURE_PLAN_INVALID' USING errcode='22023'; END IF;
   -- Identity duplicates cannot be used to smuggle another mode/service.
   -- The canonical normalizer collapses Serbian Cyrillic/Latin variants.
   v_normalized:=private.taxonomy_normalize_v1(v_row->>'service');
   IF p_purpose='WORKER_CAPABILITY' OR v_typed THEN v_normalized:=v_normalized||'|'||(v_row->>'mode'); END IF;
   IF v_normalized IS NULL OR char_length(v_normalized)<3 OR v_normalized=ANY(v_seen) THEN
     RAISE EXCEPTION 'TAXONOMY_CAPTURE_DUPLICATE_OR_INVALID_SERVICE' USING errcode='22023';
   END IF;
   v_seen:=array_append(v_seen,v_normalized);
 END LOOP;

 -- Only a DURABLY COMPLETED turn with the exact owner/attempt identity
 -- can produce a hint. A claimed/failed/cancelled or forged turn cannot.
 IF p_purpose='WORKER_CAPABILITY' THEN
   -- Completion takes this same lock before revision + 1. Hold it until the
   -- hint is inserted so a later completion cannot lend its source hash to
   -- an older succeeded turn.
   PERFORM 1 FROM private.worker_ai_sessions
    WHERE account_id=p_account_id AND conversation_id=p_conversation_id FOR UPDATE;
   SELECT encode(extensions.digest(
     convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex')
   INTO v_source
   FROM private.worker_ai_turns t
   JOIN private.worker_ai_sessions s
     ON s.account_id=t.account_id AND s.conversation_id=t.conversation_id
   WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
     AND t.client_request_id=p_client_request_id
     AND t.turn_id=p_turn_id AND t.attempt_id=p_attempt_id
     AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL
     AND t.completion_hash ~ '^[0-9a-f]{64}$'
     AND t.source_revision+1=s.revision;
 ELSE
   -- Need completion serializes on the owned conversation. Its durable
   -- receipt names the assistant message produced by that exact completion.
   -- Refuse a late capture after another turn/message, or during a new turn.
   PERFORM 1 FROM public.ai_conversations
    WHERE id=p_conversation_id AND account_id=p_account_id FOR UPDATE;
   SELECT encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex')
   INTO v_source
   FROM private.ai_need_turn_commands t
   JOIN public.ai_conversations c ON c.id=t.conversation_id
   JOIN public.ai_messages message ON message.conversation_id=c.id
     AND message.account_id=p_account_id AND message.role='ASSISTANT'
     AND message.id::text=t.receipt->>'assistantMessageId'
   WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
     AND t.client_request_id=p_client_request_id
     AND t.turn_id=p_turn_id AND t.attempt_id=p_attempt_id
     AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL AND c.account_id=p_account_id
     AND c.purpose='NEED_INTAKE'
     AND t.receipt->'authoritative'='true'::jsonb
     AND t.receipt->>'schemaVersion'='NEED_FACT_V2'
     AND NOT EXISTS(SELECT 1 FROM public.ai_messages newer
       WHERE newer.conversation_id=c.id AND newer.sequence_no>message.sequence_no)
     AND NOT EXISTS(SELECT 1 FROM private.ai_need_turn_commands newer
       WHERE newer.conversation_id=c.id AND newer.account_id=p_account_id
         AND (newer.state='PROCESSING' OR
           (newer.state='SUCCEEDED' AND newer.updated_at>t.updated_at)));
 END IF;
 IF v_source IS NULL THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_TURN_UNCONFIRMED' USING errcode='42501';
 END IF;
 -- A succeeded LLM turn is NOT proof that any named service is in the current
 -- worker profile. The candidate's saved skills must contain every proposed
 -- service now, including after a later correction/removal in the same turn.
 -- A partial set is permitted as an untrusted hint, but the eventual owner
 -- review will refuse READY unless it covers ALL current services.
 IF p_purpose='WORKER_CAPABILITY' AND EXISTS(
    SELECT 1 FROM jsonb_array_elements(p_proposals) proposal(value)
    WHERE NOT EXISTS(
      SELECT 1 FROM private.worker_ai_sessions s,
        LATERAL jsonb_array_elements_text(s.candidate->'skills') offered(skill)
      WHERE s.account_id=p_account_id AND s.conversation_id=p_conversation_id
        AND (CASE WHEN v_typed THEN offered.skill=proposal.value->>'service'
          ELSE private.taxonomy_normalize_v1(offered.skill)=private.taxonomy_normalize_v1(proposal.value->>'service') END)
    )
 ) THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_WORKER_SERVICE_NOT_OFFERED' USING errcode='22023';
 END IF;
 v_digest:=encode(extensions.digest(p_proposals::text,'sha256'),'hex');
 INSERT INTO private.work_taxonomy_gemini_turn_hints_v1(
   purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,
   source_fingerprint,catalog_version,proposals,payload_digest)
 VALUES(p_purpose,p_account_id,p_conversation_id,p_client_request_id,
   p_turn_id,p_attempt_id,v_source,p_catalog_version,p_proposals,v_digest)
 ON CONFLICT(purpose,account_id,turn_id) DO NOTHING;
 SELECT * INTO v_existing FROM private.work_taxonomy_gemini_turn_hints_v1
   WHERE purpose=p_purpose AND account_id=p_account_id AND turn_id=p_turn_id;
 IF NOT FOUND OR v_existing.client_request_id<>p_client_request_id
   OR v_existing.attempt_id<>p_attempt_id
   OR v_existing.conversation_id<>p_conversation_id
   OR v_existing.source_fingerprint<>v_source
   OR v_existing.catalog_version<>p_catalog_version
   OR v_existing.payload_digest<>v_digest
   OR v_existing.proposals IS DISTINCT FROM p_proposals THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_REPLAY_CONFLICT' USING errcode='22023';
 END IF;
 RETURN jsonb_build_object('action','HINT_CAPTURED','authority','NONE');
END $function$;

-- Classification continuity is narrower than the signed full review source:
-- price, dates, messages, and confirmed pin coordinates do not reclassify work.
-- Reuse this exact projection at capture and Prepare; no new table or grant.
CREATE FUNCTION private.taxonomy_need_classification_digest_v2(p_account_id uuid,p_conversation_id uuid)
RETURNS text LANGUAGE sql STABLE SECURITY INVOKER SET search_path='pg_catalog'
AS $classification$
 WITH facts AS MATERIALIZED (
   SELECT f.fact_key,f.fact_value FROM public.ai_structured_facts f
   WHERE f.account_id=p_account_id AND f.conversation_id=p_conversation_id
     AND f.superseded_at IS NULL AND f.status<>'UNKNOWN'
     AND f.fact_key IN ('need.category','need.description','need.task_geography','need.handoff')
 ), scope AS (
   SELECT CASE
     WHEN g.fact_value?'acceptsRemote' AND jsonb_typeof(g.fact_value->'acceptsRemote') IS DISTINCT FROM 'boolean' THEN NULL
     WHEN g.fact_value->'acceptsRemote'='true'::jsonb THEN
       CASE WHEN g.fact_value->>'mode' IN ('STATIONARY','AREA_BASED') THEN 'BOTH' END
     ELSE private.taxonomy_execution_scope_v1(g.fact_value->>'mode') END AS mode
   FROM facts g WHERE g.fact_key='need.task_geography'
 )
 SELECT encode(extensions.digest(jsonb_build_object(
   'service',(SELECT fact_value FROM facts WHERE fact_key='need.category'),
   'description',coalesce((SELECT fact_value#>>'{}' FROM facts WHERE fact_key='need.description'),''),
   'mode',(SELECT mode FROM scope),
   'handoff',CASE WHEN (SELECT mode FROM scope) IN ('REMOTE','BOTH')
     THEN (SELECT fact_value FROM facts WHERE fact_key='need.handoff') END
 )::text,'sha256'),'hex');
$classification$;
REVOKE ALL ON FUNCTION private.taxonomy_need_classification_digest_v2(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_complete_receipt_v1(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_safety text, p_turn jsonb, p_taxonomy_plan jsonb, p_completion_digest text, p_was_completed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE h private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE; captured jsonb;resolved jsonb;
 v_turn_id uuid;v_version bigint;v_proposals jsonb;v_digest text;
 v_input_digest text;
 v_category jsonb;v_geography jsonb;v_handoff jsonb;v_mode text;v_count integer;
 v_typed boolean;v_expected jsonb;v_capture jsonb;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_DENIED' USING errcode='42501'; END IF;
 IF p_turn->>'conversationId' IS DISTINCT FROM p_conversation_id::text
 OR p_turn->>'clientRequestId' IS DISTINCT FROM p_client_request_id::text
 OR (p_purpose='WORKER_CAPABILITY' AND p_turn->>'attemptId' IS DISTINCT FROM p_attempt_id::text) THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 IF p_turn->>'state' IS DISTINCT FROM 'SUCCEEDED' THEN
  RETURN jsonb_build_object('state','NOT_ELIGIBLE','authority','NONE'); END IF;
 v_turn_id:=(p_turn->>'turnId')::uuid;
 IF v_turn_id IS NULL OR p_was_completed IS NULL OR p_completion_digest IS NULL
 OR p_completion_digest !~ '^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 -- Need's public receipt deliberately has no attemptId. Bind it to the exact
 -- durable command instead of demanding a Worker-only field from the receipt.
 IF p_purpose='NEED_SERVICE' THEN
  IF NOT EXISTS(SELECT 1 FROM private.ai_need_turn_commands t
    WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
      AND t.client_request_id=p_client_request_id AND t.turn_id=v_turn_id
      AND t.attempt_id=p_attempt_id AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL)
   OR p_turn IS DISTINCT FROM private.ai_need_turn_status(p_account_id,p_conversation_id,p_client_request_id) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 ELSIF p_purpose='WORKER_CAPABILITY' THEN
  IF NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t
    WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
      AND t.client_request_id=p_client_request_id AND t.turn_id=v_turn_id
      AND t.attempt_id=p_attempt_id AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL)
   OR p_turn IS DISTINCT FROM private.worker_ai_turn_document(v_turn_id) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 ELSE RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 IF p_purpose='NEED_SERVICE' AND p_turn#>>'{receipt,safety}' IS DISTINCT FROM p_safety THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 IF p_safety IS NULL OR p_safety NOT IN('ALLOW','CLARIFY') THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_SAFETY_INVALID' USING errcode='22023'; END IF;
 v_typed:=p_taxonomy_plan->>'schema' IS NOT DISTINCT FROM 'CATALOG_CAPTURE_V2';
 IF v_typed THEN
  IF jsonb_typeof(p_taxonomy_plan) IS DISTINCT FROM 'object'
   OR NOT(p_taxonomy_plan ?& ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals'])
   OR p_taxonomy_plan-ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals']<>'{}'::jsonb
   OR p_taxonomy_plan->>'purpose' IS DISTINCT FROM p_purpose
   OR jsonb_typeof(p_taxonomy_plan->'catalogVersion') IS DISTINCT FROM 'number'
   OR (p_taxonomy_plan->>'catalogVersion')!~'^[1-9][0-9]{0,15}$'
   OR jsonb_typeof(p_taxonomy_plan->'catalogFingerprint') IS DISTINCT FROM 'string'
   OR (p_taxonomy_plan->>'catalogFingerprint')!~'^[0-9a-f]{64}$'
   OR jsonb_typeof(p_taxonomy_plan->'proposals') IS DISTINCT FROM 'array'
   OR pg_column_size(p_taxonomy_plan)>18000
  THEN RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 ELSIF jsonb_typeof(p_taxonomy_plan) IS DISTINCT FROM 'object'
 OR NOT(p_taxonomy_plan ?& array['catalogVersion','proposals','anchors'])
 OR p_taxonomy_plan-array['catalogVersion','proposals','anchors']<>'{}'::jsonb
 OR jsonb_typeof(p_taxonomy_plan->'catalogVersion') IS DISTINCT FROM 'number'
 OR (p_taxonomy_plan->>'catalogVersion') !~ '^[1-9][0-9]*$'
 OR jsonb_typeof(p_taxonomy_plan->'proposals') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_taxonomy_plan->'anchors') IS DISTINCT FROM 'array'
 OR pg_column_size(p_taxonomy_plan)>18000 THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 v_version:=(p_taxonomy_plan->>'catalogVersion')::bigint;
 v_proposals:=p_taxonomy_plan->'proposals';
 IF jsonb_array_length(v_proposals)<1 THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 v_digest:=encode(extensions.digest(v_proposals::text,'sha256'),'hex');
 v_input_digest:=encode(extensions.digest(p_taxonomy_plan::text,'sha256'),'hex');
 SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1
  WHERE account_id=p_account_id AND purpose=p_purpose AND turn_id=v_turn_id;
 IF FOUND THEN
  IF h.conversation_id IS DISTINCT FROM p_conversation_id
  OR h.client_request_id IS DISTINCT FROM p_client_request_id
  OR h.attempt_id IS DISTINCT FROM p_attempt_id
  OR h.catalog_version IS DISTINCT FROM v_version OR h.payload_digest IS DISTINCT FROM v_digest
  OR h.proposals IS DISTINCT FROM v_proposals THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  -- A legacy completed hint cannot acquire new catalog authority on replay.
  IF h.catalog_resolution IS NULL THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_MISSING' USING errcode='PT409'; END IF;
  IF h.catalog_resolution->>'inputDigest' IS DISTINCT FROM v_input_digest
  OR h.catalog_resolution->>'completionDigest' IS DISTINCT FROM p_completion_digest THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  resolved:=h.catalog_resolution;
  RETURN jsonb_build_object('state',resolved->>'state','authority',
   CASE WHEN NOT v_typed AND resolved->>'state'='RESOLVED' THEN 'CATALOG_ONLY' ELSE 'NONE' END,'applicability','NOT_EVALUATED')
   ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
 END IF;
 IF p_was_completed THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_MISSING' USING errcode='PT409'; END IF;
 IF p_purpose='NEED_SERVICE' THEN
  SELECT count(*) INTO v_count FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.category';
  IF v_count<>1 OR (NOT v_typed AND jsonb_array_length(v_proposals)<>1) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
  SELECT fact_value INTO v_category FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.category';
  SELECT fact_value INTO v_geography FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.task_geography';
  SELECT fact_value INTO v_handoff FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.handoff';
  v_mode:=CASE WHEN v_geography->>'mode'='REMOTE' THEN 'REMOTE'
   WHEN v_geography->>'mode' IN('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END;
  IF v_typed THEN
   -- Reuse the already existing explicit geography fact. Neither category
   -- choices nor the model's plan may invent a second execution option.
   IF jsonb_typeof(v_category) IS DISTINCT FROM 'string' OR v_mode IS NULL
    OR (v_geography?'acceptsRemote' AND jsonb_typeof(v_geography->'acceptsRemote') IS DISTINCT FROM 'boolean')
    OR (v_geography->'acceptsRemote'='true'::jsonb AND v_geography->>'mode' NOT IN ('STATIONARY','AREA_BASED'))
   THEN RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
   v_expected:=jsonb_build_array(jsonb_build_object('service',v_category,'mode',v_mode));
   IF v_geography->'acceptsRemote'='true'::jsonb THEN
    v_expected:=v_expected||jsonb_build_array(jsonb_build_object('service',v_category,'mode','REMOTE'));
   END IF;
   IF jsonb_array_length(v_proposals)<>jsonb_array_length(v_expected)
    OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_proposals) plan
     WHERE NOT v_expected @> jsonb_build_array(jsonb_build_object('service',plan->'service','mode',plan->'mode'))
      OR (plan->>'mode'='REMOTE' AND (private.taxonomy_handoff_valid_v1(v_handoff) IS NOT TRUE
        OR plan->'handoff' IS DISTINCT FROM v_handoff))
      OR (plan->>'mode'='ON_SITE' AND plan?'handoff'))
   THEN RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
  ELSIF jsonb_typeof(v_category) IS DISTINCT FROM 'string' OR v_mode IS NULL
  OR private.taxonomy_normalize_v1(v_proposals#>>'{0,service}') IS DISTINCT FROM private.taxonomy_normalize_v1(v_category#>>'{}')
  OR v_proposals#>>'{0,mode}' IS DISTINCT FROM v_mode
  OR coalesce(v_proposals#>'{0,handoff}','null'::jsonb) IS DISTINCT FROM
     coalesce(CASE WHEN v_mode='REMOTE' THEN v_handoff END,'null'::jsonb) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
 END IF;
 IF v_typed AND p_purpose='WORKER_CAPABILITY' THEN
  -- Existing capture writer independently checks current owned offered skills.
  -- These are proposals, never saved mode or legal-capacity consent.
  SELECT coalesce(jsonb_agg(jsonb_build_object('service',p->'service','mode',p->'mode') ORDER BY ord),'[]'::jsonb)
  INTO v_expected FROM jsonb_array_elements(v_proposals) WITH ORDINALITY x(p,ord);
 END IF;
 -- Existing writer owns bounded shape, USER-offered worker skills, source hash,
 -- completed attempt, lifecycle lock, idempotency and persistent hint storage.
 captured:=public.rpc_taxonomy_capture_gemini_turn_hints_service(p_account_id,p_conversation_id,
  p_client_request_id,v_turn_id,p_attempt_id,p_purpose,v_version,v_proposals);
 IF captured->>'action' IS DISTINCT FROM 'HINT_CAPTURED' OR captured->>'authority' IS DISTINCT FROM 'NONE' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_CAPTURE_RECEIPT_INVALID' USING errcode='55000'; END IF;
 SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1
  WHERE account_id=p_account_id AND purpose=p_purpose AND turn_id=v_turn_id;
 IF v_typed THEN
  SELECT p_taxonomy_plan||jsonb_build_object('proposals',coalesce(jsonb_agg(p-'handoff' ORDER BY ord),'[]'::jsonb))
   INTO v_capture FROM jsonb_array_elements(v_proposals) WITH ORDINALITY x(p,ord);
  -- The turn's existing receipt is sufficient: no catalog mutation, aliases,
  -- lexical resolver, new table or provider request before owner confirmation.
  BEGIN
   PERFORM private.taxonomy_validate_capture_v2(v_capture,p_purpose,v_expected);
   resolved:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED',
     'inputDigest',v_input_digest,'catalogFingerprint',p_taxonomy_plan->>'catalogFingerprint');
   IF p_purpose='NEED_SERVICE' THEN
    resolved:=resolved||jsonb_build_object('classificationInputDigest',
      private.taxonomy_need_classification_digest_v2(p_account_id,p_conversation_id));
   END IF;
  EXCEPTION WHEN serialization_failure THEN
   IF SQLERRM IS DISTINCT FROM 'CATALOG_V2_BINDING_STALE' THEN RAISE; END IF;
   resolved:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','DEFERRED','code','CATALOG_CHANGED',
     'inputDigest',v_input_digest,'catalogFingerprint',p_taxonomy_plan->>'catalogFingerprint');
  END;
 ELSE
  resolved:=private.taxonomy_resolve_turn_catalog_v1(h.id,v_input_digest,p_taxonomy_plan->'anchors',p_safety);
 END IF;
 resolved:=resolved||jsonb_build_object('completionDigest',p_completion_digest);
 UPDATE private.work_taxonomy_gemini_turn_hints_v1 SET catalog_resolution=resolved WHERE id=h.id;
 RETURN jsonb_build_object('state',resolved->>'state','authority',
  CASE WHEN NOT v_typed AND resolved->>'state'='RESOLVED' THEN 'CATALOG_ONLY' ELSE 'NONE' END,'applicability','NOT_EVALUATED')
  ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
END; $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_resolved_turn_proposals_v1(h private.work_taxonomy_gemini_turn_hints_v1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE version bigint;i integer;p jsonb;item jsonb;v_category_id uuid;answer jsonb:='[]'::jsonb;
BEGIN
 -- V1 readers must not reinterpret a V2 proposal as a resolved leaf ID.
 IF h.proposals#>>'{0,schema}'='CATALOG_PROPOSAL_V2' THEN RETURN '[]'::jsonb; END IF;
 IF h.catalog_resolution IS NULL THEN RETURN h.proposals; END IF;
 IF h.catalog_resolution->>'state' IS DISTINCT FROM 'RESOLVED'
 OR jsonb_array_length(h.catalog_resolution->'items') IS DISTINCT FROM jsonb_array_length(h.proposals) THEN RETURN '[]'::jsonb; END IF;
 SELECT catalog_version INTO version FROM private.work_taxonomy_control WHERE singleton;
 IF version IS NULL THEN RETURN '[]'::jsonb; END IF;
 FOR i IN 0..jsonb_array_length(h.proposals)-1 LOOP
  p:=h.proposals->i;item:=h.catalog_resolution->'items'->i;v_category_id:=(item->>'categoryId')::uuid;
  IF private.taxonomy_turn_category_identity_v1(v_category_id) IS DISTINCT FROM item->>'identity'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=v_category_id AND m.execution_scope=p->>'mode')
   OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=v_category_id AND child.state='ESTABLISHED')
   OR private.taxonomy_risk_triage_v1(p->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id=v_category_id
      AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE') THEN RETURN '[]'::jsonb; END IF;
  answer:=answer||jsonb_build_array(p||jsonb_build_object('action','REUSE_EXISTING','categoryId',v_category_id,
   'parentId','','proposedPath','[]'::jsonb,'catalogVersion',version));
 END LOOP;
 RETURN answer;
END $function$;
COMMIT;
