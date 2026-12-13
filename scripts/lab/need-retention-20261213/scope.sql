-- Only reviewed task relationships are admitted. This registry is executable
-- source and therefore belongs to the same source/erasure digest as the worker.
-- Export generations, profile facts, support evidence and safety records are
-- deliberately absent: their independent purpose is not the task's deadline.
CREATE OR REPLACE FUNCTION private.retention_need_ids(s jsonb,k text)
RETURNS uuid[] LANGUAGE sql IMMUTABLE SET search_path=pg_catalog
AS $function$
 SELECT coalesce(array_agg(v::uuid ORDER BY v),'{}'::uuid[])
 FROM jsonb_array_elements_text(coalesce(s->k,'[]'::jsonb)) x(v);
$function$;

CREATE OR REPLACE FUNCTION private.retention_need_scope_snapshot(nid uuid,previous jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 WITH c AS (SELECT id FROM private.retention_need_conversations(nid)
   UNION SELECT unnest(private.retention_need_ids(previous,'conversations'))),
 r AS (SELECT id FROM private.ai_task_reviews WHERE conversation_id IN(SELECT id FROM c)
   UNION SELECT source_review_id FROM private.work_taxonomy_need_bindings_v1 WHERE need_id=nid
   UNION SELECT unnest(private.retention_need_ids(previous,'reviews'))),
 q AS (SELECT id FROM private.preselection_qa_questions WHERE need_id=nid
   UNION SELECT unnest(private.retention_need_ids(previous,'questions'))),
 a AS (SELECT id FROM public.marketplace_responses WHERE need_id=nid
   UNION SELECT unnest(private.retention_need_ids(previous,'responses'))),
 bs AS (SELECT private.dispatch_match_fact_key_v1(7::smallint,to_jsonb(batch)) AS key,batch.source_review_id AS review_id
   FROM private.work_taxonomy_review_batches_v1 batch JOIN public.needs n ON n.id=nid
   WHERE batch.purpose='NEED_SERVICE' AND batch.owner_account_id=n.requester_account_id
    AND batch.source_review_id IN(SELECT id FROM r)
   UNION SELECT f.entity_key,(f.payload->>'source_review_id')::uuid FROM private.dispatch_match_facts_v1 f JOIN public.needs n ON n.id=nid
   WHERE f.source_kind=7 AND f.owner_account_id=n.requester_account_id
    AND f.payload->>'purpose'='NEED_SERVICE' AND f.payload->>'source_review_id' IN(SELECT id::text FROM r)),
 b AS (SELECT key FROM bs
   UNION SELECT jsonb_array_elements_text(coalesce(previous->'batchKeys','[]'::jsonb))),
 br AS (SELECT bs.key,review.id AS review_id,review.conversation_id FROM bs JOIN private.ai_task_reviews review ON review.id=bs.review_id
   UNION SELECT value->>'key',(value->>'reviewId')::uuid,(value->>'conversationId')::uuid
   FROM jsonb_array_elements(coalesce(previous->'batchReferences','[]'::jsonb)))
 SELECT jsonb_build_object('conversations',(SELECT coalesce(jsonb_agg(id ORDER BY id),'[]'::jsonb) FROM c),
  'reviews',(SELECT coalesce(jsonb_agg(id ORDER BY id),'[]'::jsonb) FROM r),
  'questions',(SELECT coalesce(jsonb_agg(id ORDER BY id),'[]'::jsonb) FROM q),
  'responses',(SELECT coalesce(jsonb_agg(id ORDER BY id),'[]'::jsonb) FROM a),
  'batchKeys',(SELECT coalesce(jsonb_agg(key ORDER BY key),'[]'::jsonb) FROM b),
  'batchReferences',(SELECT coalesce(jsonb_agg(jsonb_build_object('key',key,'reviewId',review_id,'conversationId',conversation_id)
    ORDER BY key,review_id,conversation_id),'[]'::jsonb) FROM br));
$function$;

CREATE OR REPLACE FUNCTION private.retention_need_relations()
RETURNS text[] LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT ARRAY[
  'private.classification_turn_hints','private.work_taxonomy_gemini_turn_hints_v1',
  'private.work_taxonomy_need_bindings_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_admissions_v1',
  'private.ai_task_review_pre_evaluations','private.ai_task_review_commands','private.ai_task_reviews',
  'private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.ai_need_turn_commands','private.ai_need_open_commands',
  'private.need_draft_save_commands','public.ai_action_proposals','public.ai_structured_facts','public.ai_messages',
  'private.owned_media_assets','public.ai_conversations',
  'private.geo_privacy_20261121_preimage','private.need_edit_commands','private.need_publish_commands',
  'private.need_revision_events','private.need_publication_decisions','private.remaining_search_close_commands',
  'private.qa_ai_commands','private.preselection_qa_commands','private.preselection_qa_answer_versions',
  'private.preselection_qa_materiality_decisions','private.preselection_qa_policy_decisions','private.preselection_qa_questions',
  'private.response_decline_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.response_application_snapshots','public.marketplace_response_versions',
  'public.marketplace_responses','private.dispatch_publication_members_v1','private.dispatch_publications_v1',
  'private.dispatch_schedule','public.opportunity_deliveries','public.dispatch_rounds',
  'public.notification_push_attempts','public.notification_deliveries','public.user_activity_events',
  'private.dispatch_match_facts_v1',
  'private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots',
  'public.need_sensitive','public.need_geography','public.need_requirement_details','public.needs']::text[];
$function$;

CREATE OR REPLACE FUNCTION private.retention_need_scope(r text)
RETURNS text LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
BEGIN
 IF NOT(r=ANY(private.retention_need_relations())) THEN RAISE EXCEPTION 'RETENTION_RELATION_NOT_ADMITTED';END IF;
 RETURN CASE
 WHEN r='public.needs' THEN 't.id=$1'
 WHEN r='public.ai_conversations' THEN 't.id=any(private.retention_need_ids($2,''conversations''))'
 WHEN r IN('private.classification_turn_hints','private.work_taxonomy_gemini_turn_hints_v1',
  'private.ai_task_reviews','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results',
  'private.ai_need_turn_commands','private.ai_need_open_commands','public.ai_action_proposals',
  'public.ai_structured_facts','public.ai_messages','private.owned_media_assets')
 THEN 't.conversation_id=any(private.retention_need_ids($2,''conversations''))'
 WHEN r='private.ai_task_review_pre_evaluations' THEN 't.review_id=any(private.retention_need_ids($2,''reviews''))'
 WHEN r IN('private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1')
 THEN 't.purpose=''NEED_SERVICE'' and t.source_review_id=any(private.retention_need_ids($2,''reviews''))'
 WHEN r='private.preselection_qa_commands' THEN 't.result->>''questionId''=any(select x::text from unnest(private.retention_need_ids($2,''questions'')) x)'
 WHEN r='private.preselection_qa_answer_versions' THEN 't.question_id=any(private.retention_need_ids($2,''questions''))'
 WHEN r IN('private.response_decline_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.response_application_snapshots','public.marketplace_response_versions')
 THEN 't.response_id=any(private.retention_need_ids($2,''responses''))'
 WHEN r='public.user_activity_events' THEN '(t.entity_type=''NEED'' and t.entity_id=$1) or (t.entity_type=''RESPONSE'' and t.entity_id=any(private.retention_need_ids($2,''responses''))) or (t.entity_type=''CLARIFICATION'' and t.entity_id=any(private.retention_need_ids($2,''questions'')))'
 WHEN r='public.notification_deliveries' THEN 't.event_id in(select id from public.user_activity_events e where (e.entity_type=''NEED'' and e.entity_id=$1) or (e.entity_type=''RESPONSE'' and e.entity_id=any(private.retention_need_ids($2,''responses''))) or (e.entity_type=''CLARIFICATION'' and e.entity_id=any(private.retention_need_ids($2,''questions''))))'
 WHEN r='public.notification_push_attempts' THEN 't.delivery_id in(select d.id from public.notification_deliveries d join public.user_activity_events e on e.id=d.event_id where (e.entity_type=''NEED'' and e.entity_id=$1) or (e.entity_type=''RESPONSE'' and e.entity_id=any(private.retention_need_ids($2,''responses''))) or (e.entity_type=''CLARIFICATION'' and e.entity_id=any(private.retention_need_ids($2,''questions''))))'
 WHEN r='private.dispatch_match_facts_v1' THEN '(t.source_kind in(13,14) and t.need_id=$1) or (t.source_kind=7 and t.entity_key=any(array(select jsonb_array_elements_text(coalesce($2->''batchKeys'',''[]''::jsonb))))
  and not exists(select 1 from private.dispatch_match_facts_v1 other where other.source_kind=7 and other.entity_key=t.entity_key and other.payload is not null
   and (other.payload->>''purpose'' is distinct from ''NEED_SERVICE'' or (other.payload->>''source_review_id'' is not null
    and not(other.payload->>''source_review_id''=any(array(select x::text from unnest(private.retention_need_ids($2,''reviews'')) x))))))
  and not exists(select 1 from private.work_taxonomy_review_batches_v1 batch
   where private.dispatch_match_fact_key_v1(7::smallint,to_jsonb(batch))=t.entity_key
    and (batch.purpose is distinct from ''NEED_SERVICE'' or batch.source_review_id is null
     or not(batch.source_review_id=any(private.retention_need_ids($2,''reviews''))))))'
 ELSE 't.need_id=$1' END;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_need_patch(r text,t jsonb,phase text)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE p jsonb:='{}'::jsonb; k text; marker jsonb:='{"erasedBy":"O10_PURPOSE_END"}'::jsonb;
BEGIN
 IF NOT(r=ANY(private.retention_need_relations())) OR phase NOT IN('PURPOSE_END','RETENTION_END')
 THEN RAISE EXCEPTION 'RETENTION_PATCH_NOT_ADMITTED';END IF;
 -- Unlink the known immutable fact chain before deleting it. A foreign chain
 -- is a shared-reference exception, never an implicit cascading rewrite.
 IF r='public.ai_structured_facts' AND t->'superseded_by'<>'null'::jsonb THEN
  RETURN jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('superseded_by',null));
 END IF;
 IF phase='RETENTION_END' THEN RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);END IF;
 IF r IN('public.need_sensitive','private.geo_privacy_20261121_preimage','public.ai_messages',
  'public.ai_structured_facts','public.ai_action_proposals','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results')
 THEN RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);END IF;
 IF r='private.need_revision_events' THEN
  p:=jsonb_build_object('previous_material_snapshot',(t->'previous_material_snapshot')-'privateLocation',
   'new_material_snapshot',(t->'new_material_snapshot')-'privateLocation');
 ELSIF r='private.ai_task_reviews' THEN p:=jsonb_build_object('envelope',marker);
 ELSIF r='private.ai_task_review_commands' THEN
  FOREACH k IN ARRAY ARRAY['evaluation_binding','evaluation','published'] LOOP
   IF t->k<>'null'::jsonb THEN p:=p||jsonb_build_object(k,marker);END IF;
  END LOOP;
 ELSIF r='private.ai_need_turn_commands' THEN
  p:=jsonb_build_object('prepared_input',null,'prepared_input_sha256',null);
  IF t->'receipt'<>'null'::jsonb THEN p:=p||jsonb_build_object('receipt',marker);END IF;
 ELSIF r IN('private.need_draft_save_commands','private.need_edit_commands') THEN
  p:=jsonb_build_object('result',marker);
 ELSIF r='public.ai_conversations' THEN
  -- The opaque conversation identity remains while its media/retry ledger is
  -- required. Its private payload has been erased as whole typed records.
  p:=jsonb_build_object('status','COMPLETED','retention_unbound_origin',false,
   'need_edit_base_fingerprint',null);
 END IF;
 -- Each changed column must equal its complete replacement. JSON containment
 -- would accept an old snapshot that still has the removed privateLocation
 -- key, or a marker object that still carries additional private fields.
 IF p='{}'::jsonb OR NOT EXISTS(SELECT 1 FROM jsonb_each(p) x
  WHERE t->x.key IS DISTINCT FROM x.value) THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('operation','UPDATE','patch',p);
END $function$;

CREATE OR REPLACE FUNCTION private.retention_need_row_blocker(j private.retention_jobs,r text,t jsonb)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE cid uuid; own uuid; peer uuid; rid uuid; path text; child text; more boolean;
BEGIN
 IF private.retention_need_account_held(j.account_id) THEN RETURN 'HELD';END IF;
 own:=nullif(coalesce(t->>'account_id',t->>'worker_account_id',t->>'asker_account_id',
  t->>'answered_by_account_id',t->>'actor_account_id',t->>'recipient_user_id',t->>'owner_account_id'),'')::uuid;
 -- These children carry only their immutable parent key. Their parent's
 -- account hold/closure fence protects the same personal copy, not all rows
 -- of this task. A missing parent is not permission to erase an unknown owner.
 IF r='public.notification_push_attempts' THEN
  SELECT recipient_user_id INTO own FROM public.notification_deliveries WHERE id=(t->>'delivery_id')::uuid;
  IF NOT FOUND THEN RETURN 'SHARED_REFERENCE';END IF;
 ELSIF r='public.marketplace_response_versions' THEN
  SELECT worker_account_id INTO own FROM public.marketplace_responses WHERE id=(t->>'response_id')::uuid;
  IF NOT FOUND THEN RETURN 'SHARED_REFERENCE';END IF;
 END IF;
 peer:=CASE WHEN r='private.dispatch_match_facts_v1' THEN nullif(t->>'peer_account_id','')::uuid END;
 FOREACH own IN ARRAY array_remove(ARRAY[own,peer],NULL::uuid) LOOP
  IF private.retention_need_account_held(own) THEN RETURN 'HELD';END IF;
  IF private.closure_account_restricted(own) THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 END LOOP;
 IF r='private.dispatch_match_facts_v1' AND t->>'source_kind'='7' THEN
  -- A tombstone has no payload. Keep the exact review/conversation mapping
  -- captured before parent cleanup so a later scoped hold still owns its key.
  FOR cid IN SELECT DISTINCT (value->>'conversationId')::uuid
   FROM jsonb_array_elements(coalesce(j.source_scope->'batchReferences','[]'::jsonb))
   WHERE value->>'key'=t->>'entity_key' LOOP
   IF private.retention_need_conversation_held(j.account_id,cid) THEN RETURN 'HELD';END IF;
   IF EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=cid)
    AND NOT EXISTS(SELECT 1 FROM private.retention_need_conversations(j.need_id) c WHERE c.id=cid AND c.exclusive)
   THEN RETURN 'SHARED_REFERENCE';END IF;
  END LOOP;
 END IF;
 cid:=CASE WHEN r='public.ai_conversations' THEN (t->>'id')::uuid ELSE nullif(t->>'conversation_id','')::uuid END;
 IF r IN('private.ai_task_review_commands','private.ai_task_review_pre_evaluations') THEN
  SELECT conversation_id INTO cid FROM private.ai_task_reviews WHERE id=(t->>'review_id')::uuid;
 END IF;
 IF r IN('private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_need_bindings_v1') THEN
  SELECT conversation_id INTO cid FROM private.ai_task_reviews WHERE id=(t->>'source_review_id')::uuid;
 END IF;
 IF cid IS NOT NULL THEN
  IF NOT EXISTS(SELECT 1 FROM private.retention_need_conversations(j.need_id) c WHERE c.id=cid AND c.exclusive)
   THEN RETURN 'SHARED_REFERENCE';END IF;
  IF private.retention_need_conversation_held(j.account_id,cid) THEN RETURN 'HELD';END IF;
  IF EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE conversation_id=cid AND state='PROCESSING')
   THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 END IF;
 -- A classifier flag is not an account/conversation legal hold. Only that
 -- concrete security message is restricted for the approved90d security
 -- period; unrelated text/facts/location copies continue to be erased.
 IF r='public.ai_messages' AND t->>'safety' IN('REVIEW','BLOCK')
 AND (t->>'created_at')::timestamptz+interval '7776000 seconds'>clock_timestamp()
 THEN RETURN 'HELD';END IF;
 IF r IN('private.ai_task_review_commands','private.ai_task_review_pre_evaluations','private.qa_ai_commands')
 AND t->>'state' IN('PROCESSING','EVALUATING') THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF r='public.ai_structured_facts' AND EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE superseded_by=(t->>'id')::uuid)
 AND t->'superseded_by'='null'::jsonb THEN RETURN 'SHARED_REFERENCE';END IF;
 IF r='private.dispatch_publications_v1' THEN
  IF t->'audience_completed_at'='null'::jsonb AND t->'stopped_at'='null'::jsonb THEN RETURN 'PRODUCER_UNSETTLED';END IF;
  IF EXISTS(SELECT 1 FROM private.dispatch_publication_members_v1 m WHERE m.need_id=j.need_id
    AND private.retention_need_account_held(m.worker_account_id)) THEN RETURN 'HELD';END IF;
 END IF;
 IF r='private.dispatch_match_facts_v1' AND EXISTS(SELECT 1 FROM private.dispatch_publications_v1
  WHERE need_id=j.need_id AND audience_completed_at IS NULL AND stopped_at IS NULL)
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF r='private.owned_media_assets' THEN
  IF t->>'scope'<>'TASK' OR own IS DISTINCT FROM j.account_id THEN RETURN 'SHARED_REFERENCE';END IF;
  IF t->>'dispatch_state'='DISPATCHING' OR t->>'state'='PROCESSING' THEN RETURN 'PRODUCER_UNSETTLED';END IF;
  path:=t->>'storage_path';
  IF path IS NOT NULL THEN
   IF private.closure_erasure_media_protected_v5(j.account_id,path) THEN RETURN 'HELD';END IF;
   IF NOT private.retention_need_media_exclusive(j.need_id,(t->>'id')::uuid) THEN RETURN 'SHARED_REFERENCE';END IF;
   IF NOT EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND asset_id=(t->>'id')::uuid
     AND object_path=path AND state='VERIFIED') OR EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='profile-media' AND name=path)
   THEN RETURN 'STORAGE_PENDING';END IF;
  END IF;
 END IF;
 IF r='public.ai_conversations' AND j.phase='RETENTION_END'
 AND EXISTS(SELECT 1 FROM private.owned_media_assets WHERE conversation_id=cid) THEN RETURN 'STORAGE_PENDING';END IF;
 IF r='public.ai_conversations' AND j.phase='RETENTION_END' AND (
  EXISTS(SELECT 1 FROM private.ai_task_reviews WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_need_open_commands WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.need_draft_save_commands WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.classification_turn_hints WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM public.ai_messages WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM public.ai_action_proposals WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_pending WHERE conversation_id=cid)
  OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_results WHERE conversation_id=cid)
 ) THEN RETURN 'SHARED_REFERENCE';END IF;
 IF r IN('public.needs','public.need_sensitive','private.need_publication_decisions')
 AND EXISTS(SELECT 1 FROM private.safety_reports WHERE need_id=j.need_id) THEN RETURN 'HELD';END IF;
 IF r='public.needs' AND j.phase='RETENTION_END' THEN
  FOREACH child IN ARRAY private.retention_need_relations() LOOP
   IF child='public.needs' THEN CONTINUE;END IF;
   EXECUTE format('SELECT EXISTS(SELECT 1 FROM %s t WHERE (%s))',child::regclass,private.retention_need_scope(child))
    INTO more USING j.need_id,j.source_scope;
   IF more THEN RETURN 'SHARED_REFERENCE';END IF;
  END LOOP;
 END IF;
 RETURN NULL;
END $function$;
