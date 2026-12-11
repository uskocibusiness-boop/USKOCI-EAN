-- LAB-only native taxonomy probe; original SOURCE_ONLY candidate remains fenced.

-- Exact source SHA256: 92521833b22cf047ca3efc1ac20fafd770eabdd3d033ad3ef946beb05c5afe84

BEGIN;

SET LOCAL statement_timeout='120s';

SET LOCAL lock_timeout='5s';

DO $lab_triage$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 7
    OR NOT EXISTS (SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage=7 AND source_sha256='d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d')
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
    OR md5(pg_get_functiondef('private.worker_ai_initial(uuid)'::regprocedure))
       IS DISTINCT FROM '70dc67f07c511a5f6a50395424ff8fbf'
    OR to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') IS NOT NULL
    OR md5(pg_get_functiondef('private.taxonomy_risk_triage_v1(text)'::regprocedure))
       IS DISTINCT FROM '93a9cc569b82380081a44ab1a21ef55e'
    OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_TRIAGE_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_triage$;

DO $pre$
DECLARE item record;
BEGIN
 FOR item IN SELECT * FROM (VALUES
  ('private.taxonomy_first_plan_complete_receipt_v1(uuid,uuid,uuid,uuid,text,text,jsonb,jsonb,text,boolean)','7e8342ceb347cd2c8cdf306c604c4f1a'),
  ('public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','6219f1a3be192e34507e20ee8a5983a7'),
  ('private.taxonomy_risk_triage_v1(text)','93a9cc569b82380081a44ab1a21ef55e'),
  ('private.taxonomy_preview_v1(text)','621eecb4c5c3493212aa5eb6a347d7a6'),
  ('private.taxonomy_register_low_risk_v1(text,text,boolean)','e923f45d281d6f73b7b245997213679c'),
  ('private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)','d814157d31f569f59b8f15026e89a958'),
  ('private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1)','18d93f4c4efe56bf6e7b8fd1acaf4fea'),
  ('private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb)','094cfe33485fb920faa2ced366d458c5'),
  ('public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)','a3c9dc7734dab385d4d538d8ad69d8d0'),
  ('public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)','ce94de53f9cd3ec99e430df58c6f42db'),
  ('public.rpc_taxonomy_commit_admission_service(uuid)','0e7a1f4f6b143ef82d1e6605a6a6a5f2'),
  ('public.rpc_taxonomy_approve_admission(uuid,text,text)','963b73f123fa18ac0d3725eb0688e6da'),
  ('private.taxonomy_existing_ai_category_preview_v1(text,text,text[])','a248f6e7556debf9db5ddab6956460ed'),
  ('private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[])','e6fbbc401ec1e598d6abcc34707b9941'),
  ('public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])','520bcfceddaf1938b1a5d8aced58d64a'),
  ('private.taxonomy_worker_scoped_capability_preview_v1(text,text)','1805854b5d80c4122bd152a619c1ad4e'),
  ('public.rpc_taxonomy_worker_scoped_preview_service(text,text)','33233a1e0bd7d178fc665d5711dc37d9')
 ) expected(signature,body_md5) LOOP
  IF to_regprocedure(item.signature) IS NULL OR md5(pg_get_functiondef(to_regprocedure(item.signature))) IS DISTINCT FROM item.body_md5 THEN
   RAISE EXCEPTION 'TAXONOMY_V1_PREIMAGE_MISMATCH: %',item.signature;
  END IF;
 END LOOP;
 IF (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])'))
      IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
    OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])'))
      IS DISTINCT FROM 'postgres'
 THEN RAISE EXCEPTION 'TAXONOMY_V1_PREIMAGE_MISMATCH: public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[])'; END IF;
 IF to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') IS NOT NULL
  OR to_regprocedure('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)') IS NULL
  OR to_regprocedure('private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)') IS NULL
  OR to_regprocedure('private.worker_ai_service_mode_context_v1(uuid,uuid)') IS NULL
  OR to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)') IS NULL
  OR position('taxonomy_risk_triage_v1' IN pg_get_functiondef('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)'::regprocedure))>0
  OR position('taxonomy_risk_triage_v1' IN pg_get_functiondef('private.taxonomy_review_candidate_projection_v2(text,jsonb,jsonb,uuid,uuid)'::regprocedure))>0
  OR position('taxonomy_risk_triage_v1' IN pg_get_functiondef('private.worker_ai_service_mode_context_v1(uuid,uuid)'::regprocedure))>0
  OR position('taxonomy_risk_triage_v1' IN pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure))>0
 THEN RAISE EXCEPTION 'TAXONOMY_V2_PREREQUISITE_MISSING'; END IF;
 IF to_regclass('private.work_taxonomy_turn_hints_resolved_v1') IS NULL
  OR (SELECT c.relkind FROM pg_class c WHERE c.oid=to_regclass('private.work_taxonomy_turn_hints_resolved_v1')) IS DISTINCT FROM 'v'
  OR md5(pg_get_viewdef('private.work_taxonomy_turn_hints_resolved_v1'::regclass,true)) IS DISTINCT FROM 'f17fec7b4c7e4c411abd0c6eef8b2432'
  OR (SELECT c.reloptions::text FROM pg_class c WHERE c.oid=to_regclass('private.work_taxonomy_turn_hints_resolved_v1')) IS DISTINCT FROM '{security_invoker=true}'
  OR (SELECT c.relacl::text FROM pg_class c WHERE c.oid=to_regclass('private.work_taxonomy_turn_hints_resolved_v1')) IS DISTINCT FROM '{postgres=arwdDxtm/postgres}'
 THEN RAISE EXCEPTION 'TAXONOMY_V1_VIEW_PREIMAGE_MISMATCH'; END IF;
END $pre$;

CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_complete_receipt_v1(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_safety text, p_turn jsonb, p_taxonomy_plan jsonb, p_completion_digest text, p_was_completed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE h private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE; captured jsonb;resolved jsonb;
 v_turn_id uuid;v_version bigint;v_proposals jsonb;v_digest text;
 v_input_digest text;
 v_category jsonb;v_geography jsonb;v_handoff jsonb;v_mode text;v_count integer;
 v_expected jsonb;v_capture jsonb;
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
 IF p_taxonomy_plan->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2' THEN
  RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000'; END IF;
  IF jsonb_typeof(p_taxonomy_plan) IS DISTINCT FROM 'object'
   OR NOT(p_taxonomy_plan ?& ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals'])
   OR p_taxonomy_plan-ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals']<>'{}'::jsonb
   OR p_taxonomy_plan->>'purpose' IS DISTINCT FROM p_purpose
   OR jsonb_typeof(p_taxonomy_plan->'catalogVersion') IS DISTINCT FROM 'number'
   OR (p_taxonomy_plan->>'catalogVersion')!~'^[1-9][0-9]{0,15}$'
   OR jsonb_typeof(p_taxonomy_plan->'catalogFingerprint') IS DISTINCT FROM 'string'
   OR (p_taxonomy_plan->>'catalogFingerprint')!~'^[0-9a-f]{64}$'
   OR jsonb_typeof(p_taxonomy_plan->'proposals') IS DISTINCT FROM 'array'
   OR pg_column_size(p_taxonomy_plan)>262144
  THEN RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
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
  -- A legacy completed hint cannot acquire typed catalog authority on replay.
  IF h.catalog_resolution->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2' THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_MISSING' USING errcode='PT409'; END IF;
  IF h.catalog_resolution->>'inputDigest' IS DISTINCT FROM v_input_digest
  OR h.catalog_resolution->>'completionDigest' IS DISTINCT FROM p_completion_digest THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  resolved:=h.catalog_resolution;
  RETURN jsonb_build_object('state',resolved->>'state','authority',
   'NONE','applicability','NOT_EVALUATED')
   ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
 END IF;
 IF p_was_completed THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_MISSING' USING errcode='PT409'; END IF;
 IF p_purpose='NEED_SERVICE' THEN
  SELECT count(*) INTO v_count FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.category';
  IF v_count<>1 THEN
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
 END IF;
 IF p_purpose='WORKER_CAPABILITY' THEN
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
 resolved:=resolved||jsonb_build_object('completionDigest',p_completion_digest);
 UPDATE private.work_taxonomy_gemini_turn_hints_v1 SET catalog_resolution=resolved WHERE id=h.id;
 RETURN jsonb_build_object('state',resolved->>'state','authority',
  'NONE','applicability','NOT_EVALUATED')
  ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
END; $function$;

CREATE OR REPLACE FUNCTION public.rpc_taxonomy_capture_gemini_turn_hints_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_turn_id uuid, p_attempt_id uuid, p_purpose text, p_catalog_version bigint, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_source text;v_digest text;v_existing private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 v_row jsonb;v_count integer;v_seen text[]:=ARRAY[]::text[];v_normalized text;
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
    pg_column_size(p_proposals)>262144 THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_INVALID' USING errcode='22023';
 END IF;
 v_count:=jsonb_array_length(p_proposals);
 IF p_proposals#>>'{0,schema}' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2' THEN
   RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000'; END IF;
 IF (p_purpose='WORKER_CAPABILITY' AND v_count NOT BETWEEN 1 AND 200)
    OR (p_purpose='NEED_SERVICE' AND v_count NOT BETWEEN 1 AND 2) THEN
   RAISE EXCEPTION 'TAXONOMY_CAPTURE_INVALID' USING errcode='22023';
 END IF;
 FOR v_row IN SELECT value FROM jsonb_array_elements(p_proposals) LOOP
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
   -- Identity duplicates cannot be used to smuggle another mode/service.
   -- The canonical normalizer collapses Serbian Cyrillic/Latin variants.
   v_normalized:=private.taxonomy_normalize_v1(v_row->>'service');
   v_normalized:=v_normalized||'|'||(v_row->>'mode');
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
        AND offered.skill=proposal.value->>'service'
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

DROP FUNCTION public.rpc_taxonomy_worker_scoped_preview_service(text,text) RESTRICT;

DROP FUNCTION public.rpc_taxonomy_ai_scoped_preview_service(text,text,text,text[]) RESTRICT;

DROP FUNCTION private.taxonomy_existing_ai_scoped_preview_v1(text,text,text,text[]) RESTRICT;

DROP FUNCTION private.taxonomy_existing_ai_category_preview_v1(text,text,text[]) RESTRICT;

DROP FUNCTION private.taxonomy_worker_scoped_capability_preview_v1(text,text) RESTRICT;

DROP FUNCTION private.taxonomy_preview_v1(text) RESTRICT;

DROP FUNCTION public.rpc_taxonomy_approve_admission(uuid,text,text) RESTRICT;

DROP FUNCTION public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb) RESTRICT;

DROP FUNCTION public.rpc_taxonomy_commit_admission_service(uuid) RESTRICT;

DROP FUNCTION public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb) RESTRICT;

DROP FUNCTION private.taxonomy_register_low_risk_v1(text,text,boolean) RESTRICT;

DROP VIEW private.work_taxonomy_turn_hints_resolved_v1 RESTRICT;

DROP FUNCTION private.taxonomy_resolved_turn_proposals_v1(private.work_taxonomy_gemini_turn_hints_v1) RESTRICT;

DROP FUNCTION private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text) RESTRICT;

DROP FUNCTION private.taxonomy_review_exact_projection_v1(text,jsonb,jsonb) RESTRICT;

DROP FUNCTION private.taxonomy_risk_triage_v1(text) RESTRICT;

DO $post$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  CROSS JOIN unnest(ARRAY[
   'taxonomy_risk_triage_v1','taxonomy_preview_v1','taxonomy_register_low_risk_v1',
   'taxonomy_resolve_turn_catalog_v1','taxonomy_resolved_turn_proposals_v1',
   'taxonomy_review_exact_projection_v1','taxonomy_existing_ai_category_preview_v1',
   'rpc_taxonomy_ai_scoped_preview_service',
   'taxonomy_existing_ai_scoped_preview_v1','taxonomy_worker_scoped_capability_preview_v1',
   'rpc_taxonomy_worker_scoped_preview_service','rpc_taxonomy_approve_admission',
   'rpc_taxonomy_prepare_admission_service','rpc_taxonomy_commit_admission_service',
   'rpc_taxonomy_commit_reviewed_batch_service']) retired(name)
  WHERE n.nspname IN ('private','public') AND p.prokind='f'
   AND position(retired.name IN p.prosrc)>0) THEN
  RAISE EXCEPTION 'TAXONOMY_RETIRED_CALLER_REMAINS'; END IF;
END $post$;

COMMIT;
