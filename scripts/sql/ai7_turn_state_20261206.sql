-- AI-7 (owner, 06.12.2026). Two small changes in existing writers/readers; no table, no new grant, no new RPC.
--
-- 1) private.ai_need_turn_context(uuid): the context the NEED Edge receives gains `placeState`:
--      confirmedSlots  the slot names of need.resolved_location whose binding (task_geography, task_country_code, exact_address)
--                      equals the CURRENT facts, so a confirmation of an earlier version of the place never counts. Slot names only:
--                      no coordinates, no address, no ids.
--      reviewPrepared  an unexpired private.ai_task_reviews row whose source_hash equals the current review source (the same hash
--                      rpc_accept_ai_task_review checks), i.e. the review the app prepared still matches the facts. Any error while
--                      computing the source (e.g. media not ready) means false.
--    The `sha256` fence is over the unchanged material (binding, history, facts), so claim/dispatch/complete/prepared-input
--    checks are unchanged; `context` stays equal between claim and rpc_ai_prepare_input_service (both read this function).
--    Order: the Edge that accepts `placeState` (uskoci-ai-interview from this commit) goes FIRST; the old Edge (exact keys)
--    would refuse the new context.
-- 2) public.rpc_claim_worker_ai_turn_service: a session left in BLOCK by a refused request is screened again from CLARIFY when the
--    person sends the next message. The refused turn never changed the candidate (rpc_complete_worker_ai_turn_service keeps
--    s.candidate on BLOCK and bumps the revision, so an older review is stale); REVIEW is unchanged and still waits.
-- 3) public.rpc_ai_apply_interview_turn_v2_service: one more service-only action next to INVALIDATE_PRICE,
--    {"action":"CLEAR_SCHEDULE_BOUNDS"}. Accepted once per turn, only on ALLOW/CLARIFY and only together with a new
--    need.schedule_kind in the same turn; it supersedes the active need.starts_at/need.ends_at this turn does not set again, so a
--    fixed term changed to flexible or "po dogovoru" keeps no stale bound. The old Edge never sends it (old behaviour unchanged).
--    The rest of the body is byte-identical (the rollback file holds the exact preimage, functiondef md5 e65dc35d...).
do $pre$
begin
  if md5(pg_get_functiondef('private.ai_need_turn_context(uuid)'::regprocedure)) <> '9e6570afb5518430feb00651dad777c1'
  then raise exception 'AI7_PREIMAGE_MISMATCH ai_need_turn_context'; end if;
  if md5((select prosrc from pg_proc where oid='public.rpc_claim_worker_ai_turn_service(uuid,uuid,uuid,text)'::regprocedure)) <> '87132d4d0b67d205bbeaadfe4fbdc13b'
  then raise exception 'AI7_PREIMAGE_MISMATCH rpc_claim_worker_ai_turn_service'; end if;
  if md5(pg_get_functiondef('public.rpc_ai_apply_interview_turn_v2_service(uuid,uuid,text,text,text,jsonb)'::regprocedure)) <> 'e65dc35d7a7411c42b2f37a622ac9dcd'
  then raise exception 'AI7_PREIMAGE_MISMATCH rpc_ai_apply_interview_turn_v2_service'; end if;
end $pre$;

CREATE OR REPLACE FUNCTION private.ai_need_turn_context(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;history jsonb;facts jsonb;provider_facts jsonb;binding jsonb;material jsonb;
 slots jsonb:='[]'::jsonb;review_prepared boolean:=false;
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
 return jsonb_build_object('sha256',encode(extensions.digest(convert_to(material::text,'UTF8'),'sha256'),'hex'),
  'context',jsonb_build_object('schemaVersion','NEED_FACT_V2',
  'history',(select coalesce(jsonb_agg(h.value-'id'-'safety' order by h.position),'[]'::jsonb) from jsonb_array_elements(history) with ordinality h(value,position)),
  'activeFacts',provider_facts,
  'placeState',jsonb_build_object('confirmedSlots',slots,'reviewPrepared',review_prepared)));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_worker_ai_turn_service(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; t private.worker_ai_turns; hash text; message_id uuid;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 if p_client_request_id is null or p_text is null or length(btrim(p_text)) not between 1 and 4000
 then raise exception 'WORKER_AI_INPUT_INVALID' using errcode='22023'; end if;
 hash:=encode(extensions.digest(p_text,'sha256'),'hex');
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||p_account_id::text||p_client_request_id::text,0));
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=p_account_id for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into t from private.worker_ai_turns where account_id=p_account_id and client_request_id=p_client_request_id;
 if found then
  if t.conversation_id<>p_conversation_id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
  if t.cancelled_at is not null then return jsonb_build_object('acquired',false,'turn',private.worker_ai_turn_document(t.turn_id));end if;
  if t.body_hash<>hash then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('acquired',false,'turn',private.worker_ai_turn_document(t.turn_id));
 end if;
 -- AI-7 (owner, 06.12.2026): one refused request does not lock JA MOGU. The refused turn kept the candidate; the next message is
 -- screened again from CLARIFY. REVIEW still waits.
 if s.safety='BLOCK' then
  update private.worker_ai_sessions set safety='CLARIFY' where conversation_id=p_conversation_id and account_id=p_account_id;
  s.safety:='CLARIFY';
 end if;
 perform public.rpc_read_worker_ai_context_service(p_account_id,p_conversation_id);
 perform 1 from public.ai_conversations where id=p_conversation_id for update;
 if exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING')
 then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if (select count(*) from private.worker_ai_turns where account_id=p_account_id and created_at>clock_timestamp()-interval '1 minute')>=6
 then raise exception 'WORKER_AI_RATE_LIMITED' using errcode='55000'; end if;
 insert into private.worker_ai_turns(account_id,conversation_id,client_request_id,body_hash,source_revision,state,lease_expires_at)
 values(p_account_id,p_conversation_id,p_client_request_id,hash,s.revision,'PROCESSING',clock_timestamp()+interval '60 seconds') returning * into t;
 insert into public.ai_messages(account_id,conversation_id,role,body) values(p_account_id,p_conversation_id,'USER',p_text) returning id into message_id;
 update private.worker_ai_turns set user_message_id=message_id where turn_id=t.turn_id;
 return jsonb_build_object('acquired',true,'turn',private.worker_ai_turn_document(t.turn_id));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_apply_interview_turn_v2_service(p_account_id uuid, p_conversation_id uuid, p_user_message text, p_assistant_message text, p_safety text, p_proposals jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_conv public.ai_conversations%rowtype;
  v_item jsonb;
  v_key text;
  v_value jsonb;
  v_display text;
  v_evidence text;
  v_confidence numeric;
  v_value_type text;
  v_fact_id uuid;
  v_fact_ids uuid[]:='{}'::uuid[];
  v_previous_ids uuid[];
  v_user_message_id uuid;
  v_assistant_message_id uuid;
  v_proposals jsonb:=coalesce(p_proposals,'[]'::jsonb);
  v_price_invalidation_seen boolean:=FALSE;
  v_schedule_clear_seen boolean:=FALSE;
begin
  if p_account_id is null or p_conversation_id is null then raise exception 'TURN_IDENTITY_REQUIRED' using errcode='22004'; end if;
  if coalesce(char_length(btrim(p_user_message)),0)<1 or char_length(btrim(p_user_message))>4000 then raise exception 'USER_MESSAGE_INVALID' using errcode='22023'; end if;
  if coalesce(char_length(btrim(p_assistant_message)),0)<1 or char_length(btrim(p_assistant_message))>1500 then raise exception 'ASSISTANT_MESSAGE_INVALID' using errcode='22023'; end if;
  if p_safety not in ('ALLOW','CLARIFY','REVIEW','BLOCK') then raise exception 'SAFETY_DECISION_INVALID' using errcode='22023'; end if;
  if jsonb_typeof(v_proposals)<>'array' or jsonb_array_length(v_proposals)>22 then raise exception 'PROPOSALS_INVALID' using errcode='22023'; end if;
  if p_safety='BLOCK' and jsonb_array_length(v_proposals)>0 then raise exception 'BLOCK_CANNOT_PERSIST_PROPOSALS' using errcode='22023'; end if;

  select * into v_conv
    from public.ai_conversations
   where id=p_conversation_id
   for update;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if v_conv.account_id<>p_account_id then raise exception 'CONVERSATION_OWNER_MISMATCH' using errcode='42501'; end if;
  if v_conv.purpose<>'NEED_INTAKE' then raise exception 'CONVERSATION_PURPOSE_MISMATCH' using errcode='P0001'; end if;
  if v_conv.fact_schema_version<>'NEED_FACT_V2' then raise exception 'V2_CONVERSATION_REQUIRED' using errcode='P0001'; end if;
  if v_conv.status<>'OPEN' then raise exception 'CONVERSATION_CLOSED' using errcode='P0001'; end if;

  for v_item in select value from jsonb_array_elements(v_proposals)
  loop
    if jsonb_typeof(v_item)<>'object' then raise exception 'PROPOSAL_OBJECT_REQUIRED' using errcode='22023'; end if;

    -- R07a: a single, owner-scoped retraction changes price meaning only.
    -- A classification or model reply may request this, but the service-only
    -- writer validates it in the SAME transaction as the persisted turn.
    IF v_item->>'action'='INVALIDATE_PRICE' THEN
      IF p_safety NOT IN ('CLARIFY','REVIEW') OR v_price_invalidation_seen
        OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(v_item)) <> 2
        OR NOT (v_item ? 'reason')
        OR v_item->>'reason' IS NULL
        OR v_item->>'reason' NOT IN ('UNSUPPORTED_CURRENCY','AMBIGUOUS_CURRENCY','UNSUPPORTED_PRICE_BASIS')
        OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_proposals) concurrent_fact
                   WHERE concurrent_fact->>'key' IN ('need.price_mode','need.price_rsd','need.price_basis'))
      THEN
        RAISE EXCEPTION 'AI_PRICE_INVALIDATION_INVALID' USING errcode='22023';
      END IF;
      UPDATE public.ai_structured_facts
         SET superseded_at=statement_timestamp(),superseded_by=NULL
       WHERE account_id=p_account_id AND conversation_id=p_conversation_id
         AND fact_schema_version='NEED_FACT_V2' AND scope='NEED_DRAFT'
         AND fact_key IN ('need.price_mode','need.price_rsd','need.price_basis')
         AND superseded_at IS NULL;
      v_price_invalidation_seen:=TRUE;
      CONTINUE;
    END IF;
    -- AI-7 (owner, 06.12.2026): a schedule changed to flexible or "po dogovoru" keeps no stale bound. Only together with a new
    -- schedule kind in the SAME turn; it supersedes only the bounds this turn does not set again.
    IF v_item->>'action'='CLEAR_SCHEDULE_BOUNDS' THEN
      IF p_safety NOT IN ('ALLOW','CLARIFY') OR v_schedule_clear_seen
        OR (SELECT count(*) FROM pg_catalog.jsonb_object_keys(v_item)) <> 1
        OR NOT EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_proposals) kind_fact
                        WHERE kind_fact->>'key'='need.schedule_kind')
      THEN
        RAISE EXCEPTION 'AI_SCHEDULE_CLEAR_INVALID' USING errcode='22023';
      END IF;
      UPDATE public.ai_structured_facts
         SET superseded_at=statement_timestamp(),superseded_by=NULL
       WHERE account_id=p_account_id AND conversation_id=p_conversation_id
         AND fact_schema_version='NEED_FACT_V2' AND scope='NEED_DRAFT'
         AND fact_key IN ('need.starts_at','need.ends_at')
         AND fact_key NOT IN (SELECT bound->>'key' FROM pg_catalog.jsonb_array_elements(v_proposals) bound
                               WHERE bound->>'key' IS NOT NULL)
         AND superseded_at IS NULL;
      v_schedule_clear_seen:=TRUE;
      CONTINUE;
    END IF;
    IF v_item ? 'action' THEN
      RAISE EXCEPTION 'AI_ACTION_UNSUPPORTED' USING errcode='22023';
    END IF;
    v_key:=nullif(btrim(v_item->>'key'),'');
    v_value:=v_item->'value';
    v_display:=nullif(btrim(v_item->>'displayValue'),'');
    v_evidence:=nullif(btrim(v_item->>'evidence'),'');
    if v_key in('need.resolved_location','need.public_photo_paths') then raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;
    if v_key is null then raise exception 'V2_FACT_KEY_INVALID' using errcode='22023'; end if;
    if v_display is null or char_length(v_display)>1000 then raise exception 'V2_FACT_DISPLAY_INVALID' using errcode='22023',detail=v_key; end if;
    if v_evidence is null or char_length(v_evidence)>500 then raise exception 'V2_FACT_EVIDENCE_INVALID' using errcode='22023',detail=v_key; end if;
    begin v_confidence:=(v_item->>'confidence')::numeric; exception when others then raise exception 'V2_FACT_CONFIDENCE_INVALID' using errcode='22023',detail=v_key; end;
    if v_confidence is null or v_confidence<0 or v_confidence>1 then raise exception 'V2_FACT_CONFIDENCE_INVALID' using errcode='22023',detail=v_key; end if;

    select value_type into v_value_type from private.need_fact_registry where fact_key=v_key;
    if not found then raise exception 'V2_FACT_KEY_INVALID' using errcode='22023',detail=v_key; end if;
    perform private.validate_need_v2_fact(v_key,v_value);

    v_fact_id:=extensions.gen_random_uuid();
    with superseded as (
      update public.ai_structured_facts
         set superseded_at=statement_timestamp(),superseded_by=null
       where conversation_id=p_conversation_id
         and fact_key=v_key
         and superseded_at is null
       returning id
    )
    select coalesce(array_agg(id),'{}'::uuid[]) into v_previous_ids from superseded;

    insert into public.ai_structured_facts(
      id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
      confidence,evidence_excerpt,fact_schema_version,value_type,display_value
    ) values (
      v_fact_id,p_account_id,p_conversation_id,v_conv.bound_need_id,v_key,v_value,
      'NEEDS_CONFIRMATION','AI_INFERENCE','NEED_DRAFT',v_confidence,v_evidence,
      'NEED_FACT_V2',v_value_type,v_display
    );

    if cardinality(v_previous_ids)>0 then
      update public.ai_structured_facts set superseded_by=v_fact_id where id=any(v_previous_ids);
    end if;
    v_fact_ids:=array_append(v_fact_ids,v_fact_id);
  end loop;

  insert into public.ai_messages(account_id,conversation_id,role,body)
  values(p_account_id,p_conversation_id,'USER',btrim(p_user_message))
  returning id into v_user_message_id;

  insert into public.ai_messages(account_id,conversation_id,role,body,safety,proposed_fact_ids)
  values(p_account_id,p_conversation_id,'ASSISTANT',btrim(p_assistant_message),p_safety,v_fact_ids)
  returning id into v_assistant_message_id;

  return jsonb_build_object(
    'conversationId',p_conversation_id,
    'userMessageId',v_user_message_id,
    'assistantMessageId',v_assistant_message_id,
    'proposedCount',cardinality(v_fact_ids),
    'proposedFactIds',to_jsonb(v_fact_ids),
    'schemaVersion','NEED_FACT_V2',
    'safety',p_safety,
    'authoritative',true
  );
end
$function$;
