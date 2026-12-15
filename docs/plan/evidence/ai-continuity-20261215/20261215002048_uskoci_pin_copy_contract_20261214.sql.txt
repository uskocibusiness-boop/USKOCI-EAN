-- LAB-only atomic copy-provenance and deterministic map cutover.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='60s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::integer/10000<>17
 OR current_setting('check_function_bodies')<>'on'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'PIN_COPY_WRONG_TARGET';END IF;
END $target$;
LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions,
 private.processor_map_sets,private.processor_provider_inventory,private.closure_source_v5,private.closure_erasure_source_v5,
 private.retention_jobs,private.retention_storage_actions,private.closure_executions_v5,private.closure_actions_v5,
 public.data_export_requests,private.data_export_artifacts IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE storage.objects IN SHARE MODE;
LOCK TABLE private.ai_need_turn_commands IN SHARE ROW EXCLUSIVE MODE;
DO $drain$ BEGIN
 IF EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE state='PROCESSING' AND cancelled_at IS NULL
  AND (lease_expires_at IS NULL OR lease_expires_at>clock_timestamp()))
 THEN RAISE EXCEPTION 'PIN_COPY_ACTIVE_TURN_DRAIN_REQUIRED';END IF;
END $drain$;
DO $guard$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM 'ba25dcd99b48901dff7b64fc3208c5399e64512384cc566233caff11e8fb2831'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '809e242cced12be30bdf601fe579cae1e46d4604d6e139767bd51b7f20ef7aaf'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM 'd9a7dc346b698a2d24492eb40ae88cfc80385258887ac8a796f3f393e87a1269'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.data_export_policy_binding() IS NULL OR private.closure_erasure_binding_v5() IS NULL
 OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1
 OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM 'ba25dcd99b48901dff7b64fc3208c5399e64512384cc566233caff11e8fb2831'
 OR to_regprocedure('private.ai_need_copy_contract_ready(uuid)') IS NOT NULL
 OR EXISTS(SELECT 1 FROM (VALUES ('private.ai_complete_need_turn_v2_core(uuid,uuid,uuid,uuid,text,text,text,jsonb,boolean)','b1a0f1b4d4049afc0e7e1e52dafc1210','{postgres=X/postgres}','postgres','v',false),
('private.ai_need_turn_context(uuid)','b6a1b67a85f7839dde5a347722ac79a7','{postgres=X/postgres}','postgres','s',true),
('private.ai_need_turn_status(uuid,uuid,uuid)','b3a76ce842a8e4f7812cdaf93f514550','{postgres=X/postgres}','postgres','v',false),
('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)','d08db53bfe8ba6896df45b3921a739fa','{postgres=X/postgres,service_role=X/postgres}','postgres','s',true),
('public.rpc_get_ai_confirmed_pin_state(uuid)','2c07dc528f68becd040445b63f03141e','{postgres=X/postgres,authenticated=X/postgres}','postgres','s',true),
('public.rpc_save_need_location_review(uuid,text,jsonb,boolean)','00a9ce6d6a11058f28d2bea306da36de','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres','v',true),
('private.ai_pin_guard_review()','9bf8afb073de60d0a5fd761339ef09cb','{postgres=X/postgres}','postgres','v',true),
('private.retention_ai_source_ready()','b5861d431a0f44ebddf3f08c6203985a','{postgres=X/postgres}','postgres','s',true)) x(signature,body_md5,acl,owner,volatility,definer)
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR p.prosecdef IS DISTINCT FROM x.definer
   OR p.provolatile::text IS DISTINCT FROM x.volatility OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'PIN_COPY_PREIMAGE_DRIFT';END IF;
END $guard$;
CREATE TEMP TABLE pin_copy_metadata ON COMMIT DROP AS
 SELECT p.oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p
 WHERE p.oid IN ('private.ai_complete_need_turn_v2_core(uuid,uuid,uuid,uuid,text,text,text,jsonb,boolean)'::regprocedure,'private.ai_need_turn_context(uuid)'::regprocedure,'private.ai_need_turn_status(uuid,uuid,uuid)'::regprocedure,'public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)'::regprocedure,'public.rpc_get_ai_confirmed_pin_state(uuid)'::regprocedure,'public.rpc_save_need_location_review(uuid,text,jsonb,boolean)'::regprocedure,'private.ai_pin_guard_review()'::regprocedure,'private.retention_ai_source_ready()'::regprocedure);
CREATE OR REPLACE FUNCTION private.ai_need_copy_contract_ready(p_conversation_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- A version belongs to concrete facts actually written by an owned model turn.
 -- A price-only turn, later clock time, manual copy or missing snapshot cannot
 -- certify unchanged legacy text. Empty copy needs no semantic pin operation.
 SELECT NOT EXISTS(
  SELECT 1 FROM public.ai_structured_facts f
  WHERE f.conversation_id=p_conversation_id AND f.superseded_at IS NULL
   AND f.fact_key IN ('need.title','need.description') AND f.status<>'UNKNOWN'
   AND NOT EXISTS(
    SELECT 1 FROM private.ai_need_turn_commands t
    WHERE t.account_id=f.account_id AND t.conversation_id=f.conversation_id
     AND t.state='SUCCEEDED' AND t.receipt->'authoritative'='true'::jsonb
     AND t.receipt#>>'{copyContract,version}'='LOCATION_SEPARATE_V1'
     AND jsonb_typeof(t.receipt#>'{copyContract,factIds}')='array'
     AND (t.receipt#>'{copyContract,factIds}') ? f.id::text))
$function$;
REVOKE ALL ON FUNCTION private.ai_need_copy_contract_ready(uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION private.ai_complete_need_turn_v2_core(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb, p_capture_schedule_continuity boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;t private.ai_need_turn_commands;raw jsonb;receipt_value jsonb;hash_value text;now_at timestamptz;
 continuity_source jsonb;continuity_prior jsonb;continuity_after jsonb;copy_ids jsonb;
 continuity_hint private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
begin
 if p_capture_schedule_continuity is null then raise exception 'R06_CONTINUITY_MODE_REQUIRED' using errcode='22023';end if;
 if p_account_id is null or p_conversation_id is null or p_client_request_id is null or p_attempt_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22023';end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 select * into t from private.ai_need_turn_commands where account_id=p_account_id and client_request_id=p_client_request_id for update;
 hash_value:=encode(extensions.digest(convert_to(jsonb_build_object('conversationId',c.id,'text',btrim(p_user_message))::text,'UTF8'),'sha256'),'hex');
 if not found or t.conversation_id<>c.id or t.request_hash<>hash_value then raise exception 'AI_REQUEST_ID_REUSED' using errcode='22023';end if;
 if t.state='SUCCEEDED' then return private.ai_need_turn_status(p_account_id,c.id,p_client_request_id);end if;
 if t.state<>'PROCESSING' or t.attempt_id<>p_attempt_id or not t.provider_dispatched or t.cancelled_at is not null then return private.ai_need_turn_status(p_account_id,c.id,p_client_request_id);end if;
 now_at:=clock_timestamp();
 if c.status<>'OPEN' or t.lease_expires_at<=now_at or t.context_hash is distinct from (private.ai_need_turn_context(c.id)->>'sha256') then
  update private.ai_need_turn_commands set state='FAILED',updated_at=now_at where account_id=p_account_id and client_request_id=p_client_request_id;
  return private.ai_need_turn_status(p_account_id,c.id,p_client_request_id);
 end if;

 -- Carry only a successful existing classification across a scheduling-only turn.
 -- This is a fresh non-authoritative capture, never mutation of an old receipt.
 IF p_capture_schedule_continuity AND p_safety IN ('ALLOW','CLARIFY') AND jsonb_typeof(p_proposals)='array'
    AND jsonb_array_length(p_proposals)>0 AND NOT EXISTS(
      SELECT 1 FROM jsonb_array_elements(p_proposals) p
      WHERE p->>'key' IS NULL OR p->>'key' NOT IN
        ('need.starts_at','need.ends_at','need.schedule_kind')) THEN
   BEGIN
     continuity_source:=private.ai_task_review_source(c.id);
   EXCEPTION WHEN SQLSTATE '55000' THEN
     -- Media not ready: preserve the existing completion; do not reuse a hint.
     continuity_source:=NULL;
   END;
   IF continuity_source IS NOT NULL THEN
     -- The new claim is part of the complete source. Reconstruct the exact
     -- previous capture source by removing only this owned incoming turn.
     continuity_prior:=jsonb_set(continuity_source,'{turns}',coalesce((
       SELECT jsonb_agg(x ORDER BY x->>'id')
       FROM jsonb_array_elements(continuity_source->'turns') x
       WHERE x->>'id' IS DISTINCT FROM t.turn_id::text),'[]'::jsonb));
     SELECT h.* INTO continuity_hint FROM private.work_taxonomy_gemini_turn_hints_v1 h
     WHERE h.purpose='NEED_SERVICE' AND h.account_id=p_account_id AND h.conversation_id=c.id
       AND h.source_fingerprint=encode(extensions.digest(continuity_prior::text,'sha256'),'hex')
       AND h.catalog_version=(SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton)
     ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
   END IF;
 END IF;

 -- The Edge, not Gemini, adds this closed generator-version witness after
 -- parsing a current request. A frozen R06 request without it stays legacy.
 IF jsonb_typeof(p_proposals)='array' AND EXISTS(
  SELECT 1 FROM jsonb_array_elements(p_proposals) p WHERE p ? 'copyContract'
   AND (p->>'copyContract' IS DISTINCT FROM 'LOCATION_SEPARATE_V1'
    OR p->>'key' IS NULL OR p->>'key' NOT IN ('need.title','need.description')))
 THEN RAISE EXCEPTION 'AI_COPY_CONTRACT_INVALID' USING errcode='22023';END IF;
 -- Existing V2 writer owns proposal validation, supersession, provenance and messages.
 raw:=public.rpc_ai_apply_interview_turn_v2_service(p_account_id,c.id,p_user_message,p_assistant_message,p_safety,p_proposals);
 receipt_value:=jsonb_build_object('userMessageId',raw->'userMessageId','assistantMessageId',raw->'assistantMessageId',
  'proposedCount',raw->'proposedCount','safety',raw->'safety','schemaVersion',raw->'schemaVersion','authoritative',raw->'authoritative');
 if raw->>'conversationId' is distinct from c.id::text or raw->>'schemaVersion' is distinct from 'NEED_FACT_V2'
  or raw->'authoritative' is distinct from 'true'::jsonb or raw->>'userMessageId' is null or raw->>'assistantMessageId' is null
  or (raw->>'proposedCount')::integer not between 0 and 22
 then raise exception 'AI_TURN_RECEIPT_INVALID' using errcode='P0001';end if;
 SELECT coalesce(jsonb_agg(f.id::text ORDER BY f.id),'[]'::jsonb) INTO copy_ids
 FROM public.ai_structured_facts f
 WHERE f.account_id=p_account_id AND f.conversation_id=c.id
  AND (raw->'proposedFactIds') ? f.id::text
  AND f.fact_key IN ('need.title','need.description')
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(p_proposals) p
   WHERE p->>'key'=f.fact_key AND p->>'copyContract'='LOCATION_SEPARATE_V1');
 IF jsonb_array_length(copy_ids)>0 THEN
  receipt_value:=receipt_value||jsonb_build_object('copyContract',
   jsonb_build_object('version','LOCATION_SEPARATE_V1','factIds',copy_ids));
 END IF;
 update private.ai_need_turn_commands set state='SUCCEEDED',receipt=receipt_value,updated_at=clock_timestamp()
 where account_id=p_account_id and client_request_id=p_client_request_id;
 -- A real ordinary turn upgrades only the copy it actually supplied. Once all
 -- current copy has that witness, an earlier pin requires no extra AI operation.
 IF private.ai_need_copy_contract_ready(c.id) THEN
  WITH settled AS (DELETE FROM private.ai_confirmed_pin_pending
   WHERE conversation_id=c.id RETURNING location_revision)
  DELETE FROM private.ai_confirmed_pin_results r USING settled s
   WHERE r.conversation_id=c.id AND r.location_revision=s.location_revision;
 END IF;

 IF continuity_hint.id IS NOT NULL AND raw->>'safety' IN ('ALLOW','CLARIFY') THEN
   continuity_after:=private.ai_task_review_source(c.id);
   -- Recheck all non-scheduling fact rows and media/Need/conversation state.
   -- No name, category, mode, handoff, description or ownership relaxation.
   IF (continuity_after-'facts'-'messages'-'turns')=(continuity_source-'facts'-'messages'-'turns')
     AND coalesce((SELECT jsonb_agg(x ORDER BY x->>'fact_key',x->>'id')
       FROM jsonb_array_elements(continuity_after->'facts') x
       WHERE x->>'fact_key' NOT IN ('need.starts_at','need.ends_at','need.schedule_kind')),'[]'::jsonb)
       =coalesce((SELECT jsonb_agg(x ORDER BY x->>'fact_key',x->>'id')
       FROM jsonb_array_elements(continuity_source->'facts') x
       WHERE x->>'fact_key' NOT IN ('need.starts_at','need.ends_at','need.schedule_kind')),'[]'::jsonb)
     AND continuity_hint.catalog_version=(SELECT catalog_version FROM private.work_taxonomy_control WHERE singleton) THEN
     PERFORM public.rpc_taxonomy_capture_gemini_turn_hints_service(p_account_id,c.id,p_client_request_id,
       t.turn_id,p_attempt_id,'NEED_SERVICE',continuity_hint.catalog_version,continuity_hint.proposals);
   END IF;
 END IF;

 return private.ai_need_turn_status(p_account_id,c.id,p_client_request_id);
end $function$;

CREATE OR REPLACE FUNCTION private.ai_need_turn_context(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;history jsonb;facts jsonb;provider_facts jsonb;binding jsonb;material jsonb;
 slots jsonb:='[]'::jsonb;review_prepared boolean:=false;classification jsonb;
begin
 select * into c from public.ai_conversations where id=p_conversation_id;
 if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 select coalesce(jsonb_agg(to_jsonb(m) order by m.sequence_no),'[]'::jsonb) into history from
  (select id,role,body,safety,sequence_no from public.ai_messages where conversation_id=c.id order by sequence_no desc limit 40) m;
 select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'fact_key',f.fact_key,'fact_value',f.fact_value,
  'value_type',f.value_type,'display_value',f.display_value,'fact_schema_version',f.fact_schema_version,
  'status',f.status,'source',f.source,'created_at',f.created_at) order by f.created_at,f.id),'[]'::jsonb)
 into facts from public.ai_structured_facts f where f.conversation_id=c.id and f.superseded_at is null;
 if jsonb_array_length(facts)>64 then raise exception 'AI_CONTEXT_TOO_LARGE' using errcode='22001';end if;
 binding:=jsonb_build_object('conversationId',c.id,'accountId',c.account_id,'status',c.status,
  'boundNeedId',c.bound_need_id,'schema',c.fact_schema_version,'editBase',c.need_edit_base_fingerprint);
 material:=jsonb_build_object('binding',binding,'history',history,'facts',facts);
 if octet_length(material::text)>524288 then raise exception 'AI_CONTEXT_TOO_LARGE' using errcode='22001';end if;
 -- The full material hash fences manual edits, but the private witness never
 -- leaves SQL. Only the current AI-proposable registry reaches the provider.
 select coalesce(jsonb_agg(f.value-'id' order by f.ordinality),'[]'::jsonb) into provider_facts
 from jsonb_array_elements(facts) with ordinality f(value,ordinality)
 join private.need_fact_registry r on r.fact_key=f.value->>'fact_key'
 where f.value->>'fact_key' not in('need.resolved_location','need.public_photo_paths','need.verified_identity_required');
 -- AI-7: which points the person confirmed for the CURRENT place (slot names only), and whether the prepared review still matches.
 with cur as (select f.value->>'fact_key' k,f.value->'fact_value' v from jsonb_array_elements(facts) f(value) where f.value->>'status'<>'UNKNOWN'),
  rl as (select v from cur where k='need.resolved_location' and jsonb_typeof(v)='object' and jsonb_typeof(v->'points')='array')
 select coalesce(jsonb_agg(distinct p->>'slot') filter (where jsonb_typeof(p->'slot')='string'),'[]'::jsonb) into slots
 from rl cross join lateral jsonb_array_elements(rl.v->'points') p
 where rl.v#>'{binding,geography}' is not distinct from (select v from cur where k='need.task_geography' limit 1)
  and rl.v#>'{binding,taskCountryCode}' is not distinct from (select v from cur where k='need.task_country_code' limit 1)
  and coalesce(rl.v#>'{binding,exactAddress}','null'::jsonb) is not distinct from coalesce((select v from cur where k='need.exact_address' limit 1),'null'::jsonb);
 if exists(select 1 from private.ai_task_reviews r where r.conversation_id=c.id and r.expires_at>clock_timestamp()) then
  begin
   review_prepared:=exists(select 1 from private.ai_task_reviews r where r.conversation_id=c.id and r.expires_at>clock_timestamp()
    and r.source_hash=encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex'));
  exception when others then review_prepared:=false;
  end;
 end if;
 -- ROOT MASTER 09.12.2026: Gemini continues from the last accepted decision of THIS conversation (its own
 -- completed-turn hint table; no second memory). current=false: service, mode or handoff changed since then.
 select jsonb_build_object('current',coalesce(h.catalog_resolution->>'classificationInputDigest'
   =private.taxonomy_need_classification_digest_v2(c.account_id,c.id),false),
  'decisions',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('mode',d->>'mode','action',d->>'action',
    'categoryId',nullif(d->>'categoryId',''),'categoryLabel',k.label,'parentId',nullif(d->>'parentId',''),'parentLabel',pk.label,
    'path',case when jsonb_typeof(d->'path')='array' then d->'path' end)) order by x.o),'[]'::jsonb)
   from jsonb_array_elements(h.proposals) with ordinality x(d,o)
   left join private.work_taxonomy_categories k on k.id::text=d->>'categoryId'
   left join private.work_taxonomy_categories pk on pk.id::text=d->>'parentId'))
 into classification
 from private.work_taxonomy_gemini_turn_hints_v1 h
 where h.purpose='NEED_SERVICE' and h.account_id=c.account_id and h.conversation_id=c.id
  and h.catalog_resolution->>'state'='RESOLVED' and jsonb_typeof(h.proposals)='array'
  and jsonb_array_length(h.proposals) between 1 and 2
 order by h.created_at desc,h.id desc limit 1;
 return jsonb_build_object('sha256',encode(extensions.digest(convert_to(material::text,'UTF8'),'sha256'),'hex'),
  'context',jsonb_build_object('schemaVersion','NEED_FACT_V2',
  'history',(select coalesce(jsonb_agg(h.value-'id'-'safety' order by h.position),'[]'::jsonb) from jsonb_array_elements(history) with ordinality h(value,position)
    where not exists(select 1 from public.ai_messages m where m.id=(h.value->>'id')::uuid and m.pin_event_revision is not null)),
  'activeFacts',provider_facts,
  'placeState',jsonb_build_object('confirmedSlots',slots,'reviewPrepared',review_prepared,
   'copyNeedsRefresh',not private.ai_need_copy_contract_ready(c.id)),
  'classification',classification));
end $function$;

CREATE OR REPLACE FUNCTION private.ai_need_turn_status(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;t private.ai_need_turn_commands;ready boolean;state_value text;
begin
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for share;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2'
 then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 IF EXISTS(SELECT 1 FROM private.retention_jobs j WHERE j.dataset='NEED_TERMINAL_UNAGREED'
 AND c.id=ANY(private.retention_need_ids(j.source_scope,'conversations'))) THEN
  RAISE EXCEPTION 'TASK_PRIVATE_SOURCE_RETIRED' USING ERRCODE='55000';END IF;
 if p_client_request_id is null then raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';end if;
 select * into t from private.ai_need_turn_commands where account_id=p_account_id and client_request_id=p_client_request_id;
 if found and t.conversation_id<>c.id then raise exception 'AI_REQUEST_ID_REUSED' using errcode='22023';end if;
 ready:=c.status='OPEN' and not exists(select 1 from private.ai_need_turn_commands x where x.conversation_id=c.id
  and x.client_request_id<>p_client_request_id and x.state='PROCESSING' and (x.lease_expires_at is null or x.lease_expires_at > clock_timestamp()));
 state_value:=case when t.turn_id is null then 'ABSENT' else t.state end;
 return jsonb_build_object('conversationId',c.id,'clientRequestId',p_client_request_id,'state',state_value,'turnId',t.turn_id,
  'retryAllowed',ready and (state_value='ABSENT' or (state_value='FAILED' and not t.provider_dispatched and t.cancelled_at is null and t.prepared_at is null)),
  'receipt',t.receipt-'location'-'copyContract');
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_confirmed_pin_context_service(p_account_id uuid, p_conversation_id uuid, p_location_revision text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; current_review jsonb; existing uuid;
begin
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$' then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  current_review:=private.need_location_review_document(c.id);
  if c.status<>'OPEN' or current_review->>'revision' is distinct from p_location_revision
    or current_review->'confirmed' is distinct from 'true'::jsonb then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  -- Compatibility read for older clients: a technical location confirmation is
  -- never permission to purchase an extra model turn or fabricate AI dialogue.
  return jsonb_build_object('state',case when private.ai_need_copy_contract_ready(c.id)
    then 'SETTLED' else 'NEEDS_CONVERSATION' end,'locationRevision',p_location_revision);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_ai_confirmed_pin_state(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; review jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=auth.uid();
  if not found or c.purpose<>'NEED_INTAKE' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  IF NOT rls_private.retention_need_source_visible(p_conversation_id) THEN RAISE EXCEPTION 'TASK_PRIVATE_SOURCE_RETIRED' USING ERRCODE='55000';END IF;
  if private.ai_need_copy_contract_ready(c.id) or not exists(select 1 from private.ai_confirmed_pin_pending
    where conversation_id=c.id) then
    return jsonb_build_object('state','SETTLED');
  end if;
  review:=private.need_location_review_document(c.id);
  return jsonb_build_object('state','PENDING','revision',case when review->'confirmed'='true'::jsonb
    and review->>'revision'=(select p.location_revision from private.ai_confirmed_pin_pending p where p.conversation_id=c.id)
    then review->>'revision' else null end);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_save_need_location_review(p_conversation_id uuid, p_expected_revision text, p_value jsonb, p_confirmed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; before_doc jsonb; after_doc jsonb; wanted jsonb; k text; fv jsonb;
  old_fact public.ai_structured_facts; new_id uuid; display text;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_confirmed is distinct from true then raise exception 'LOCATION_CONFIRMATION_REQUIRED' using errcode='22023'; end if;
  if p_expected_revision is null or p_expected_revision !~ '^[0-9a-f]{64}$' then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  wanted:=private.normalize_need_location(p_value);
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=auth.uid() for update;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'LOCATION_REVIEW_NOT_FOUND' using errcode='42501';
  end if;
  if c.status<>'OPEN' then raise exception 'LOCATION_REVIEW_NOT_EDITABLE' using errcode='55000'; end if;
  -- The conversation lock is also taken by the existing AI turn and reviewed-save
  -- commands. Each accepted write updates that row, fencing stale RR snapshots.
  before_doc:=private.need_location_review_document(c.id);
  if before_doc->'confirmed'='true'::jsonb and before_doc->'value'=wanted then
    if private.ai_need_copy_contract_ready(c.id) then
      delete from private.ai_confirmed_pin_pending where conversation_id=c.id;
    end if;
    return jsonb_build_object('saved',true,'idempotentReplay',true,'review',before_doc);
  end if;
  if before_doc->>'revision'<>p_expected_revision then raise exception 'LOCATION_VERSION_CONFLICT' using errcode='PT409'; end if;
  update public.ai_conversations set status='OPEN' where id=c.id;
  foreach k in array ARRAY['need.task_country_code','need.task_geography','need.exact_address','need.access_notes','need.resolved_location'] loop
    fv:=wanted->case k when 'need.task_country_code' then 'taskCountryCode' when 'need.task_geography' then 'geography' when 'need.exact_address' then 'exactAddress' when 'need.resolved_location' then 'resolvedLocation' else 'accessNotes' end;
    select * into old_fact from public.ai_structured_facts where conversation_id=c.id and fact_key=k and superseded_at is null for update;
    if found and old_fact.fact_value=fv and old_fact.status='CONFIRMED' then continue; end if;
    if old_fact.id is not null then
      update public.ai_structured_facts set superseded_at=statement_timestamp() where id=old_fact.id;
    end if;
    if fv='null'::jsonb then continue; end if;
    perform private.validate_need_v2_fact(k,fv);
    display:=case when k='need.resolved_location' then 'Potvrđene tačke: '||jsonb_array_length(fv->'points')::text when k='need.task_geography' then
      case when fv->>'mode'='REMOTE' then 'Rad na daljinu' else
        coalesce(fv#>>'{start,city}',fv#>>'{serviceArea,city}',fv#>>'{start,area}',fv#>>'{serviceArea,area}',fv#>>'{start,label}',fv#>>'{serviceArea,label}') end
      else left(fv#>>'{}',1000) end;
    new_id:=extensions.gen_random_uuid();
    insert into public.ai_structured_facts(id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
      confidence,evidence_excerpt,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
    values(new_id,auth.uid(),c.id,c.bound_need_id,k,fv,'CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,null,auth.uid(),statement_timestamp(),
      'NEED_FACT_V2',case when k in ('need.task_geography','need.resolved_location') then 'OBJECT' else 'TEXT' end,display);
    if old_fact.id is not null then update public.ai_structured_facts set superseded_by=new_id where id=old_fact.id; end if;
  end loop;
  after_doc:=private.need_location_review_document(c.id);
  if after_doc->'confirmed'='true'::jsonb
    and not private.ai_need_copy_contract_ready(c.id) then
    insert into private.ai_confirmed_pin_pending(conversation_id,account_id,location_revision)
      values(c.id,c.account_id,after_doc->>'revision')
      on conflict(conversation_id) do update set account_id=excluded.account_id,
        location_revision=excluded.location_revision,changed_at=clock_timestamp();
  else
    -- Current location-independent copy (including an empty draft) needs no
    -- semantic pin event. Price, schedule and other unrelated facts stay intact.
    -- Historical prepared results retain their existing privacy lifecycle.
    delete from private.ai_confirmed_pin_pending where conversation_id=c.id;
  end if;
  return jsonb_build_object('saved',true,'idempotentReplay',false,'review',after_doc);
end;
$function$;

CREATE OR REPLACE FUNCTION private.ai_pin_guard_review()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare cid uuid;
begin
  if tg_table_name='ai_task_reviews' then
    cid:=(to_jsonb(new)->>'conversation_id')::uuid;
  else
    select r.conversation_id into cid from private.ai_task_reviews r
      where r.id=(to_jsonb(new)->>'review_id')::uuid;
  end if;
  if exists(select 1 from private.ai_confirmed_pin_pending p where p.conversation_id=cid)
    and not private.ai_need_copy_contract_ready(cid) then
    raise exception 'PIN_EVENT_PENDING' using errcode='PT409';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.retention_ai_source_ready()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:7ac64bd041337bed63050ab1d685caf1',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:da806150d17097506a9545731f95c4f3',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:5d8d1a2fb5bc8d5d7cdb93ce686ed49b',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:a12fe88a4e6e77821eaf87454dd24ab6',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and private.closure_source_digest_v5()='9e794da4dbb265c6495696e27e3b5a6f51bf1247670ddeee7aff0d3c37aabd02';
$function$;
UPDATE private.closure_erasure_source_v5 SET sha256='9e794da4dbb265c6495696e27e3b5a6f51bf1247670ddeee7aff0d3c37aabd02' WHERE singleton AND sha256='ba25dcd99b48901dff7b64fc3208c5399e64512384cc566233caff11e8fb2831';
DO $guard$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM '9e794da4dbb265c6495696e27e3b5a6f51bf1247670ddeee7aff0d3c37aabd02'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '1dbe21651f2239845a3ebed852ab9b1ebd9bb64a845fd96e267904951a14c9b0'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '9d4848050cb343b1445986b330a7fd4dc62f57eb80543bc1161268add73e0fd4'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.data_export_policy_binding() IS NULL OR private.closure_erasure_binding_v5() IS NULL
 OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1
 OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM '9e794da4dbb265c6495696e27e3b5a6f51bf1247670ddeee7aff0d3c37aabd02'
 OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.ai_need_copy_contract_ready(uuid)')
  AND md5(p.prosrc)='d46a156fdf27beb16100a522f9d3b060' AND p.proacl::text='{postgres=X/postgres}'
  AND pg_get_userbyid(p.proowner)='postgres' AND p.prosecdef AND p.provolatile='s'
  AND p.proconfig=ARRAY['search_path=pg_catalog']::text[])
 OR EXISTS(SELECT 1 FROM (VALUES ('private.ai_complete_need_turn_v2_core(uuid,uuid,uuid,uuid,text,text,text,jsonb,boolean)','e7a0e707fe92687abf0febff890a2d7b','{postgres=X/postgres}','postgres','v',false),
('private.ai_need_turn_context(uuid)','82ab7293dd3993e9bcbe88c32bac9960','{postgres=X/postgres}','postgres','s',true),
('private.ai_need_turn_status(uuid,uuid,uuid)','b0c6d944259a8911a5166b75f1430177','{postgres=X/postgres}','postgres','v',false),
('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)','0ce9dd34f0908c1a6ff0a7e56ebe7d2c','{postgres=X/postgres,service_role=X/postgres}','postgres','s',true),
('public.rpc_get_ai_confirmed_pin_state(uuid)','b80927cf22d6584b1a005537da6c8eec','{postgres=X/postgres,authenticated=X/postgres}','postgres','s',true),
('public.rpc_save_need_location_review(uuid,text,jsonb,boolean)','2f07449240020a6c36789db03a791110','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}','postgres','v',true),
('private.ai_pin_guard_review()','27492e8d9ffef30d67980d10d0aac3f7','{postgres=X/postgres}','postgres','v',true),
('private.retention_ai_source_ready()','ae68235718873e26184a5a883a777b76','{postgres=X/postgres}','postgres','s',true)) x(signature,body_md5,acl,owner,volatility,definer)
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR p.prosecdef IS DISTINCT FROM x.definer
   OR p.provolatile::text IS DISTINCT FROM x.volatility OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'PIN_COPY_POSTIMAGE_DRIFT';END IF;
END $guard$;
DO $metadata$ BEGIN
 IF EXISTS(SELECT 1 FROM pin_copy_metadata b JOIN pg_proc p ON p.oid=b.oid WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata)
 THEN RAISE EXCEPTION 'PIN_COPY_METADATA_CHANGED';END IF;
END $metadata$;
SELECT 'PIN_COPY_APPLIED' AS result;
COMMIT;
