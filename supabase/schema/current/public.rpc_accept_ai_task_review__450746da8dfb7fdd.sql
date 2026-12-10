CREATE OR REPLACE FUNCTION public.rpc_accept_ai_task_review(p_review_id uuid, p_displayed_content_digest text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.ai_task_reviews; c public.ai_conversations; cmd private.ai_task_review_commands;
 source_hash text; f record; saved jsonb; n public.needs;
 v_v2 boolean; v_facts jsonb; v_capture jsonb; v_batch jsonb; v_binding jsonb; v_handoff jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_client_request_id is null or p_displayed_content_digest is null or p_displayed_content_digest !~ '^[a-f0-9]{64}$'
 then raise exception 'TASK_REVIEW_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(u);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:task-review-command:'||u::text||':'||p_client_request_id::text,126));
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=u;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 if r.envelope->>'displayedContentDigest' IS DISTINCT FROM p_displayed_content_digest then raise exception 'TASK_REVIEW_DIGEST_MISMATCH' using errcode='PT409'; end if;
 v_v2:=r.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2';
 select * into c from public.ai_conversations where id=r.conversation_id and account_id=u for update;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 select * into cmd from private.ai_task_review_commands where account_id=u and client_request_id=p_client_request_id;
 if found and cmd.review_id<>r.id then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
 select * into cmd from private.ai_task_review_commands where review_id=r.id and account_id=u;
 if found then
  IF v_v2 AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_need_bindings_v1 b
   WHERE b.owner_account_id=u AND b.source_review_id=r.id AND b.request_key=cmd.client_request_id
    AND b.need_id=cmd.need_id AND b.need_revision=cmd.need_revision AND b.result->>'status'='BOUND_NEED_REVISION_V2')
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
  return private.ai_task_review_command_document(r.id);
 end if;
 if r.expires_at<=clock_timestamp() then raise exception 'TASK_REVIEW_EXPIRED' using errcode='PT409'; end if;
 if c.bound_need_id is not null then
  select * into n from public.needs where id=c.bound_need_id for update;
  if not found or n.requester_account_id<>u then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
  if n.id is distinct from (r.envelope->>'draftId')::uuid or n.revision is distinct from (r.envelope->>'draftRevision')::integer
  then raise exception 'TASK_REVIEW_STALE' using errcode='PT409'; end if;
  if n.status in ('PUBLISHED','SELECTION') and not (r.envelope ? 'replacement') then
   raise exception 'PUBLISHED_TASK_EDIT_NOT_READY' using errcode='P0001';
  end if;
  if r.envelope ? 'replacement' then
   perform private.assert_task_replacement_source((r.envelope#>>'{replacement,sourceNeedId}')::uuid,
    (r.envelope#>>'{replacement,sourceRevision}')::integer,r.envelope#>>'{replacement,sourceFingerprint}');
  elsif private.task_replacement_origin(n.id) is not null and n.status='DRAFT' then
   raise exception 'TASK_REVIEW_STALE' using errcode='PT409';
  end if;
 end if;
 source_hash:=encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex');
 if source_hash<>r.source_hash then raise exception 'TASK_REVIEW_STALE' using errcode='PT409'; end if;
 if r.policy_binding is distinct from private.ai_task_review_policy(r.envelope#>>'{location,taskCountryCode}')
 then raise exception 'TASK_REVIEW_POLICY_STALE' using errcode='PT409'; end if;
 if exists(select 1 from jsonb_array_elements(r.envelope->'publicProjection') identity_fact
  where identity_fact->>'key'='need.verified_identity_required' and identity_fact->'value'='true'::jsonb)
 then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
 if r.envelope->'canAccept' is distinct from 'true'::jsonb then raise exception 'TASK_REVIEW_INCOMPLETE' using errcode='22023'; end if;
 -- A previously displayed V1 review cannot create a new revision after typed
 -- cutover. Existing ACCEPTED/PUBLISHED command replay stays above this gate.
 -- Serialize with catalog writers at the same point as typed capture validation.
 IF NOT v_v2 THEN
  PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
  THEN RAISE EXCEPTION 'TASK_REVIEW_STALE' USING ERRCODE='PT409'; END IF;
 END IF;
 IF v_v2 THEN
  IF r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
   OR r.envelope->>'accountId' IS DISTINCT FROM u::text
   OR r.envelope->>'reviewId' IS DISTINCT FROM r.id::text
   OR p_displayed_content_digest IS DISTINCT FROM encode(extensions.digest(jsonb_build_object(
    'envelope',r.envelope-'displayedContentDigest','policy',r.policy_binding)::text,'sha256'),'hex')
   OR jsonb_typeof(r.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
  v_facts:=private.taxonomy_need_review_facts_v2(r.envelope);
  v_handoff:=NULLIF(v_facts->'handoff','null'::jsonb);
  SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','NEED_SERVICE',
   'catalogVersion',r.envelope->'classificationCatalogVersion',
   'catalogFingerprint',r.envelope->'classificationCatalogFingerprint',
   'proposals',coalesce(jsonb_agg(plan-'handoff' ORDER BY ord),'[]'::jsonb))
   INTO v_capture FROM jsonb_array_elements(r.envelope->'classificationCandidates') WITH ORDINALITY p(plan,ord);
  -- Same catalog fence as admission; no stale confirmation after draft writes.
  PERFORM private.taxonomy_validate_capture_v2(v_capture,'NEED_SERVICE',v_facts->'slots');
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') p
   WHERE p?'handoff' AND (p->>'mode' IS DISTINCT FROM 'REMOTE' OR p->'handoff' IS DISTINCT FROM v_handoff))
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
 END IF;
 -- Acceptance is confined to the exact server-stored IDs and normalized geography
 -- displayed by this review. No client loop or new/unseen AI turn can be accepted.
 perform public.rpc_save_need_location_review(c.id,r.envelope->>'geographyRevision',r.envelope->'location',true);
 for f in select id from public.ai_structured_facts where conversation_id=c.id and superseded_at is null
  and fact_key not in('need.task_country_code','need.task_geography','need.exact_address','need.access_notes','need.resolved_location') order by fact_key loop
  perform public.rpc_ai_confirm_fact(f.id);
 end loop;
 IF v_v2 AND v_facts->'scopes' ? 'REMOTE' AND
  (SELECT count(*) FROM public.ai_structured_facts fact WHERE fact.conversation_id=c.id AND fact.account_id=u
   AND fact.superseded_at IS NULL AND fact.fact_key='need.handoff' AND fact.status='CONFIRMED' AND fact.fact_value=v_handoff)<>1
 THEN RAISE EXCEPTION 'TASK_REVIEW_HANDOFF_STALE' USING ERRCODE='PT409'; END IF;
 if r.envelope ? 'replacement' and (r.envelope#>>'{replacement,targetBaseRevision}')::integer=0 then
  saved:=private.stage_task_replacement(c.id,r.requester_profile_id,'v5-replacement:'||r.id::text,r.envelope->'replacement');
 elsif c.bound_need_id is null then
  saved:=public.rpc_save_need_draft_from_review(c.id,r.requester_profile_id,'v5-draft:'||r.id::text);
 else
  saved:=public.rpc_confirm_need_edit_from_review_v2(c.bound_need_id,(r.envelope->>'draftRevision')::integer,c.id,'v5-edit:'||r.id::text);
 end if;
 insert into private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state)
 values(r.id,u,p_client_request_id,(saved->>'needId')::uuid,(saved->>'revision')::integer,'ACCEPTED');
 IF v_v2 THEN
  -- The older draft writer stores handoff only for REMOTE geography. A mixed
  -- task keeps its physical anchor, but also stores its signed handoff in
  -- the SAME requirement row. Do not write any address into this receipt.
  IF v_facts->'scopes'='["ON_SITE","REMOTE"]'::jsonb THEN
   INSERT INTO public.need_requirement_details(need_id,critical_conditions,handoff)
    VALUES((saved->>'needId')::uuid,ARRAY['Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)],v_handoff)
    ON CONFLICT(need_id) DO UPDATE SET
     critical_conditions=array_append(array_remove(
       CASE WHEN public.need_requirement_details.handoff IS NULL THEN public.need_requirement_details.critical_conditions
        ELSE array_remove(public.need_requirement_details.critical_conditions,
          'Predaja: '||private.taxonomy_handoff_display_v1(public.need_requirement_details.handoff)) END,
       'Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)),
       'Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)),
     handoff=v_handoff,updated_at=statement_timestamp();
  END IF;
  v_batch:=private.taxonomy_commit_signed_capture_v2(u,p_client_request_id,'NEED_SERVICE',r.id);
  IF v_batch->>'status' IS DISTINCT FROM 'COMMITTED_V2'
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
  v_binding:=public.rpc_taxonomy_bind_reviewed_need_service(u,p_client_request_id,r.id,(saved->>'needId')::uuid,(saved->>'revision')::integer);
  IF v_binding->>'status' IS DISTINCT FROM 'BOUND_NEED_REVISION_V2'
   OR v_binding->'executionScopes' IS DISTINCT FROM v_facts->'scopes'
  THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
 END IF;
 return private.ai_task_review_command_document(r.id);
end $function$
