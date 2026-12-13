-- O-10 extends the existing retention owner. No policy publication or source seal.
CREATE OR REPLACE FUNCTION private.retention_task_scope(p_need_id uuid)
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 WITH conversations AS (
  SELECT id FROM public.ai_conversations WHERE bound_need_id=p_need_id
  UNION SELECT conversation_id FROM private.need_draft_save_commands WHERE need_id=p_need_id
  UNION SELECT conversation_id FROM public.ai_structured_facts WHERE subject_need_id=p_need_id
  UNION SELECT r.conversation_id FROM private.ai_task_reviews r JOIN private.ai_task_review_commands c ON c.review_id=r.id WHERE c.need_id=p_need_id
  UNION SELECT r.conversation_id FROM private.ai_task_reviews r JOIN private.work_taxonomy_need_bindings_v1 b ON b.source_review_id=r.id WHERE b.need_id=p_need_id
 ), reviews AS (SELECT id FROM private.ai_task_reviews WHERE conversation_id IN(SELECT id FROM conversations)),
 responses AS (SELECT id FROM public.marketplace_responses WHERE need_id=p_need_id),
 questions AS (SELECT id FROM private.preselection_qa_questions WHERE need_id=p_need_id),
 events AS (SELECT id FROM public.user_activity_events WHERE (entity_type='NEED' AND entity_id=p_need_id)
  OR(entity_type='RESPONSE' AND entity_id IN(SELECT id FROM responses))
  OR(entity_type='CLARIFICATION' AND entity_id IN(SELECT id FROM questions))),
 batches AS(SELECT b.owner_account_id,private.dispatch_match_fact_key_v1(7::smallint,to_jsonb(b)) entity_key
  FROM private.work_taxonomy_review_batches_v1 b WHERE b.source_review_id IN(SELECT id FROM reviews) AND b.purpose='NEED_SERVICE'),
 accounts AS (
  SELECT requester_account_id id FROM public.needs WHERE id=p_need_id
  UNION SELECT worker_account_id FROM public.marketplace_responses WHERE need_id=p_need_id
  UNION SELECT worker_account_id FROM public.opportunity_deliveries WHERE need_id=p_need_id
  UNION SELECT worker_account_id FROM private.dispatch_publication_members_v1 WHERE need_id=p_need_id
  UNION SELECT owner_account_id FROM private.dispatch_match_facts_v1 WHERE (need_id=p_need_id AND source_kind IN(13,14))
   OR(source_kind=7 AND entity_key IN(SELECT entity_key FROM batches))
  UNION SELECT peer_account_id FROM private.dispatch_match_facts_v1 WHERE (need_id=p_need_id AND source_kind IN(13,14))
   OR(source_kind=7 AND entity_key IN(SELECT entity_key FROM batches))
  UNION SELECT owner_account_id FROM batches
  UNION SELECT asker_account_id FROM private.preselection_qa_questions WHERE need_id=p_need_id
  UNION SELECT answered_by_account_id FROM private.preselection_qa_answer_versions WHERE question_id IN(SELECT id FROM questions)
  UNION SELECT recipient_user_id FROM public.user_activity_events WHERE id IN(SELECT id FROM events)
 )
 SELECT jsonb_build_object('needId',p_need_id,
  'conversations',coalesce((SELECT jsonb_agg(id ORDER BY id) FROM conversations),'[]'),
  'reviews',coalesce((SELECT jsonb_agg(id ORDER BY id) FROM reviews),'[]'),
  'responses',coalesce((SELECT jsonb_agg(id ORDER BY id) FROM responses),'[]'),
  'questions',coalesce((SELECT jsonb_agg(id ORDER BY id) FROM questions),'[]'),
  'events',coalesce((SELECT jsonb_agg(id ORDER BY id) FROM events),'[]'),
  'accounts',coalesce((SELECT jsonb_agg(id ORDER BY id) FROM accounts WHERE id IS NOT NULL),'[]'),
  'batchKeys',coalesce((SELECT jsonb_agg(entity_key ORDER BY entity_key) FROM batches),'[]'));
$function$;

CREATE OR REPLACE FUNCTION private.retention_task_candidate(p_need_id uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE n public.needs;s jsonb;cs uuid[];rs uuid[];responses uuid[];qs uuid[];ev uuid[];accounts uuid[];batch_keys text[];
 item jsonb;row_hash text;row_count bigint;parts jsonb:='[]';code text;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=p_need_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('kind','BLOCKED','code','SOURCE_MISSING');END IF;
 IF n.status NOT IN('CANCELLED','EXPIRED') OR n.retention_terminal_at IS NULL THEN
  RETURN jsonb_build_object('kind','BLOCKED','code','NOT_TERMINAL');END IF;
 -- Any historical Agreement has its own approved retention period. Status is irrelevant.
 IF EXISTS(SELECT 1 FROM public.agreements WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM public.need_selections WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.connection_activations WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.selection_commands WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.group_conversations_v5 WHERE need_id=n.id) THEN
  RETURN jsonb_build_object('kind','BLOCKED','code','AGREEMENT_HISTORY');END IF;
 s:=private.retention_task_scope(n.id);
 SELECT ARRAY(SELECT jsonb_array_elements_text(s->'conversations')::uuid),
 ARRAY(SELECT jsonb_array_elements_text(s->'reviews')::uuid),
 ARRAY(SELECT jsonb_array_elements_text(s->'responses')::uuid),
 ARRAY(SELECT jsonb_array_elements_text(s->'questions')::uuid),
 ARRAY(SELECT jsonb_array_elements_text(s->'events')::uuid),
 ARRAY(SELECT jsonb_array_elements_text(s->'accounts')::uuid),
 ARRAY(SELECT jsonb_array_elements_text(s->'batchKeys')) INTO cs,rs,responses,qs,ev,accounts,batch_keys;
 IF EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.active AND
   ((h.account_id=ANY(accounts) AND h.conversation_id IS NULL) OR h.conversation_id=ANY(cs)))
 THEN code:='HELD';
 ELSIF EXISTS(SELECT 1 FROM private.safety_reports WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.support_cases_v5 WHERE (context->>'kind'='TASK' AND context->>'id'=n.id::text)
  OR(context->>'kind'='TASK_REVIEW' AND context->>'id'=ANY(rs::text[])))
 OR EXISTS(SELECT 1 FROM private.support_evidence_v5 WHERE (source_kind='TASK' AND source_id=n.id)
  OR(source_kind='TASK_REVIEW' AND source_id=ANY(rs))) THEN code:='SCOPED_EVIDENCE';
 ELSIF EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=ANY(cs) AND
   (account_id<>n.requester_account_id OR purpose<>'NEED_INTAKE' OR bound_need_id IS NOT NULL AND bound_need_id<>n.id))
 OR EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE conversation_id=ANY(cs) AND
   (account_id<>n.requester_account_id OR subject_need_id IS NOT NULL AND subject_need_id<>n.id OR scope<>'NEED_DRAFT'))
 OR EXISTS(SELECT 1 FROM public.ai_structured_facts f WHERE NOT(f.conversation_id=ANY(cs)) AND f.superseded_by IN
   (SELECT id FROM public.ai_structured_facts WHERE conversation_id=ANY(cs)))
 OR EXISTS(SELECT 1 FROM public.ai_messages m WHERE NOT(m.conversation_id=ANY(cs)) AND m.proposed_fact_ids &&
   ARRAY(SELECT id FROM public.ai_structured_facts WHERE conversation_id=ANY(cs)))
 OR EXISTS(SELECT 1 FROM private.need_draft_save_commands WHERE conversation_id=ANY(cs) AND (need_id<>n.id OR account_id<>n.requester_account_id))
 OR EXISTS(SELECT 1 FROM private.ai_task_reviews WHERE id=ANY(rs) AND account_id<>n.requester_account_id)
 OR EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE conversation_id=ANY(cs) AND account_id<>n.requester_account_id)
 OR EXISTS(SELECT 1 FROM private.ai_need_open_commands WHERE conversation_id=ANY(cs) AND account_id<>n.requester_account_id)
 OR EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 WHERE conversation_id=ANY(cs) AND account_id<>n.requester_account_id)
 OR EXISTS(SELECT 1 FROM private.ai_task_review_commands WHERE review_id=ANY(rs) AND (need_id<>n.id OR account_id<>n.requester_account_id))
 OR EXISTS(SELECT 1 FROM private.work_taxonomy_need_bindings_v1 WHERE source_review_id=ANY(rs) AND (need_id<>n.id OR owner_account_id<>n.requester_account_id))
 OR EXISTS(SELECT 1 FROM private.work_taxonomy_admissions_v1 WHERE source_review_id=ANY(rs) AND (purpose<>'NEED_SERVICE' OR owner_account_id<>n.requester_account_id))
 OR EXISTS(SELECT 1 FROM private.work_taxonomy_review_batches_v1 WHERE source_review_id=ANY(rs) AND (purpose<>'NEED_SERVICE' OR owner_account_id<>n.requester_account_id))
 OR EXISTS(SELECT 1 FROM public.ai_messages WHERE conversation_id=ANY(cs) AND account_id<>n.requester_account_id)
 OR EXISTS(SELECT 1 FROM public.ai_action_proposals WHERE conversation_id=ANY(cs) AND account_id<>n.requester_account_id)
 OR EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 WHERE source_review_id=ANY(rs))
 OR EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 WHERE source_review_id=ANY(rs))
 OR EXISTS(SELECT 1 FROM private.worker_ai_sessions WHERE conversation_id=ANY(cs))
 OR EXISTS(SELECT 1 FROM private.worker_ai_reviews WHERE conversation_id=ANY(cs))
 OR EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE conversation_id=ANY(cs))
 OR EXISTS(SELECT 1 FROM private.qa_ai_commands c WHERE c.need_id<>n.id AND
   (c.policy_decision_id IN(SELECT id FROM private.preselection_qa_policy_decisions WHERE need_id=n.id)
   OR c.materiality_decision_id IN(SELECT id FROM private.preselection_qa_materiality_decisions WHERE need_id=n.id)))
 THEN code:='SHARED_REFERENCE';
 ELSIF cardinality(n.public_photo_paths)>0
 OR EXISTS(SELECT 1 FROM private.owned_media_assets WHERE conversation_id=ANY(cs))
 OR EXISTS(SELECT 1 FROM private.need_publication_decisions WHERE need_id=n.id AND cardinality(public_media_refs)>0)
 OR EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE conversation_id=ANY(cs) AND fact_key='need.public_photo_paths'
   AND fact_value IS DISTINCT FROM '[]'::jsonb AND fact_value IS NOT NULL)
 THEN code:='MEDIA_REQUIRES_STORAGE_CLEANUP';
 ELSIF EXISTS(SELECT 1 FROM private.ai_need_turn_commands WHERE conversation_id=ANY(cs) AND state='PROCESSING')
 OR EXISTS(SELECT 1 FROM private.ai_task_review_commands WHERE review_id=ANY(rs) AND state IN('PROCESSING','EVALUATING'))
 OR EXISTS(SELECT 1 FROM private.ai_task_review_pre_evaluations WHERE review_id=ANY(rs) AND state='EVALUATING')
 OR EXISTS(SELECT 1 FROM private.qa_ai_commands WHERE need_id=n.id AND state='PROCESSING')
 OR EXISTS(SELECT 1 FROM public.notification_push_attempts a JOIN public.notification_deliveries d ON d.id=a.delivery_id
  WHERE d.event_id=ANY(ev) AND a.lease_until>clock_timestamp()) THEN code:='ACTIVE_WORK';
 ELSIF EXISTS(SELECT 1 FROM unnest(accounts) a WHERE private.closure_account_restricted(a)) THEN code:='ACCOUNT_CLOSING';
 END IF;
 IF code IS NOT NULL THEN RETURN jsonb_build_object('kind','BLOCKED','code',code);END IF;
 -- Each hash covers a complete row, not a selected convenient subset. The allowlist is
 -- also the deletion program; a missing sidecar cannot be hidden by the proof helper.
 FOR item IN SELECT value FROM jsonb_array_elements(private.retention_task_relations()) LOOP
  EXECUTE format('select count(*),encode(sha256(convert_to(coalesce(string_agg(h,%L order by h),%L),%L)),%L) from (select encode(sha256(convert_to(to_jsonb(t)::text,%L)),%L) h from %s t where %s) rows',
   '', '', 'UTF8','hex','UTF8','hex',item->>'relation',item->>'predicate')
  INTO row_count,row_hash USING n.id,cs,rs,responses,qs,ev,batch_keys;
  parts:=parts||jsonb_build_array(jsonb_build_object('relation',item->>'relation','count',row_count,'sha256',row_hash));
 END LOOP;
 RETURN jsonb_build_object('kind','ELIGIBLE','accountId',n.requester_account_id,'terminalAt',n.retention_terminal_at,
  'scope',s,'inventory',parts,'sha256',encode(sha256(convert_to(jsonb_build_object('scope',s,'inventory',parts)::text,'UTF8')),'hex'));
END $function$;

CREATE OR REPLACE FUNCTION private.claim_retention_task(p_account_id uuid, p_binding jsonb)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE scan private.retention_scan_cursors;c record;n public.needs;v jsonb;j private.retention_jobs;at_now timestamptz:=clock_timestamp();
 scope uuid:=coalesce(p_account_id,'00000000-0000-0000-0000-000000000000'::uuid);token uuid;
BEGIN
 IF p_binding->'taskRetentionSeconds' IS DISTINCT FROM '2592000'::jsonb THEN RETURN jsonb_build_object('kind','NONE');END IF;
 SELECT * INTO scan FROM private.retention_scan_cursors WHERE scope_id=scope FOR UPDATE;
 IF scan.terminal_at IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.needs n0 WHERE n0.status IN('CANCELLED','EXPIRED')
  AND n0.retention_terminal_at<=at_now-make_interval(secs=>2592000) AND (p_account_id IS NULL OR n0.requester_account_id=p_account_id)
  AND (n0.retention_terminal_at,n0.id)>(scan.terminal_at,scan.need_id)) THEN scan.terminal_at:=NULL;scan.need_id:=NULL;END IF;
 FOR c IN SELECT id,requester_account_id,retention_terminal_at FROM public.needs n0
  WHERE status IN('CANCELLED','EXPIRED') AND retention_terminal_at<=at_now-make_interval(secs=>2592000)
  AND(p_account_id IS NULL OR requester_account_id=p_account_id)
  AND(scan.terminal_at IS NULL OR (retention_terminal_at,id)>(scan.terminal_at,scan.need_id))
  ORDER BY retention_terminal_at,id LIMIT 100 LOOP
  UPDATE private.retention_scan_cursors SET terminal_at=c.retention_terminal_at,need_id=c.id WHERE scope_id=scope;
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(c.requester_account_id))
  OR private.closure_account_restricted(c.requester_account_id) THEN CONTINUE;END IF;
  IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||c.requester_account_id::text,0)) THEN CONTINUE;END IF;
  SELECT * INTO n FROM public.needs WHERE id=c.id FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN CONTINUE;END IF;
  v:=private.retention_task_candidate(n.id);IF v->>'kind'<>'ELIGIBLE' THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE need_id=n.id FOR UPDATE;
  IF FOUND AND(j.status='SUCCEEDED' OR j.attempt_number>=5 OR(j.status='CLAIMED' AND j.lease_until>at_now) OR j.next_attempt_at>at_now) THEN CONTINUE;END IF;
  token:=gen_random_uuid();
  INSERT INTO private.retention_jobs(account_id,conversation_id,need_id,dataset,status,attempt_id,attempt_number,lease_until,policy_id,policy_sha256,source_sha256,due_at)
  VALUES(n.requester_account_id,NULL,n.id,'NEED_TERMINAL_NO_AGREEMENT','CLAIMED',token,1,at_now+interval '120 seconds',
   (p_binding->>'policyId')::uuid,p_binding->>'sha256',v->>'sha256',n.retention_terminal_at+make_interval(secs=>2592000))
  ON CONFLICT(need_id) DO UPDATE SET status='CLAIMED',attempt_id=excluded.attempt_id,attempt_number=retention_jobs.attempt_number+1,
   lease_until=excluded.lease_until,policy_id=excluded.policy_id,policy_sha256=excluded.policy_sha256,source_sha256=excluded.source_sha256,due_at=excluded.due_at,
   next_attempt_at=NULL,last_code=NULL,result=NULL,execution_backend_pid=NULL,execution_transaction_id=NULL,updated_at=at_now RETURNING * INTO j;
  UPDATE private.retention_scan_cursors SET last_dataset=j.dataset WHERE scope_id=scope;
  PERFORM private.audit_marketplace(NULL,'RETENTION_JOB_CLAIMED','SYSTEM',j.id,NULL,jsonb_build_object('attempt',j.attempt_number,'policyId',j.policy_id,'dataset',j.dataset));
  RETURN jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,'dataset',j.dataset,'policyVersion',p_binding->>'policyVersion');
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.execute_retention_task(j private.retention_jobs)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;v jsonb;scope jsonb;cs uuid[];rs uuid[];responses uuid[];qs uuid[];ev uuid[];batch_keys text[];account uuid;item jsonb;
 code text;v_result jsonb;count_before bigint;locked_count bigint;deleted_count bigint;total bigint:=0;
BEGIN
 -- The public owner already verified attempt identity and owns the job/account locks.
 -- Try-lock additional participant scopes so a concurrent closure/hold never forms
 -- an inverted wait graph. The same job can safely retry after the busy writer.
 PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;
 v:=private.retention_task_candidate(j.need_id);scope:=v->'scope';
 FOR account IN SELECT jsonb_array_elements_text(coalesce(scope->'accounts','[]'))::uuid LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(account))
  OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0)) THEN code:='SOURCE_CHANGED';EXIT;END IF;
 END LOOP;
 IF code IS NULL AND v->>'kind'='ELIGIBLE' THEN
  SELECT ARRAY(SELECT jsonb_array_elements_text(scope->'conversations')::uuid),ARRAY(SELECT jsonb_array_elements_text(scope->'reviews')::uuid),
   ARRAY(SELECT jsonb_array_elements_text(scope->'responses')::uuid),ARRAY(SELECT jsonb_array_elements_text(scope->'questions')::uuid),
   ARRAY(SELECT jsonb_array_elements_text(scope->'events')::uuid),ARRAY(SELECT jsonb_array_elements_text(scope->'batchKeys')) INTO cs,rs,responses,qs,ev,batch_keys;
  FOR item IN SELECT value FROM jsonb_array_elements(private.retention_task_relations()) LOOP
   SELECT (x->>'count')::bigint INTO count_before FROM jsonb_array_elements(v->'inventory') x WHERE x->>'relation'=item->>'relation';
   EXECUTE format('select count(*) from (select 1 from %s t where %s for update skip locked) locked',item->>'relation',item->>'predicate')
    INTO locked_count USING j.need_id,cs,rs,responses,qs,ev,batch_keys;
   IF locked_count<>count_before THEN code:='SOURCE_CHANGED';EXIT;END IF;
  END LOOP;
 END IF;
 b:=private.retention_execution_binding();v:=private.retention_task_candidate(j.need_id);
 code:=coalesce(code,CASE WHEN j.lease_until<=clock_timestamp() THEN 'LEASE_EXPIRED'
  WHEN v->>'code' IN('HELD','SCOPED_EVIDENCE') THEN 'HELD'
  WHEN b IS NULL OR b->>'sha256'<>j.policy_sha256 OR b->'taskRetentionSeconds' IS DISTINCT FROM '2592000'::jsonb THEN 'POLICY_CHANGED'
  WHEN NOT coalesce(private.retention_ai_source_ready(),false) OR v->>'kind'<>'ELIGIBLE' OR v->>'sha256'<>j.source_sha256
   OR j.due_at>clock_timestamp() OR (v->>'terminalAt')::timestamptz+make_interval(secs=>2592000)>clock_timestamp() THEN 'SOURCE_CHANGED' END);
 IF code IS NULL THEN
  BEGIN
   UPDATE private.retention_jobs SET execution_backend_pid=pg_backend_pid(),execution_transaction_id=txid_current() WHERE id=j.id;
   FOR item IN SELECT value FROM jsonb_array_elements(private.retention_task_relations()) LOOP
    EXECUTE format('delete from %s t where %s',item->>'relation',item->>'predicate') USING j.need_id,cs,rs,responses,qs,ev,batch_keys;
    GET DIAGNOSTICS deleted_count=ROW_COUNT;total:=total+deleted_count;
   END LOOP;
   IF EXISTS(SELECT 1 FROM public.needs WHERE id=j.need_id) THEN RAISE EXCEPTION 'RETENTION_TASK_NOT_DELETED';END IF;
   v_result:=jsonb_build_object('jobId',j.id,'status','SUCCEEDED','deletedTask',true,'deletedRows',total,'storageCleanup','NOT_APPLICABLE','idempotentReplay',false);
   UPDATE private.retention_jobs SET status='SUCCEEDED',result=v_result,last_code=NULL,next_attempt_at=NULL,
    execution_backend_pid=NULL,execution_transaction_id=NULL,updated_at=clock_timestamp() WHERE id=j.id;
   PERFORM private.audit_marketplace(NULL,'RETENTION_DELETE_COMPLETED','SYSTEM',j.id,NULL,jsonb_build_object('dataset',j.dataset,'policyId',j.policy_id,'deletedRows',total));
   RETURN v_result;
  EXCEPTION WHEN OTHERS THEN code:='EXECUTION_FAILED';END;
 END IF;
 v_result:=jsonb_build_object('jobId',j.id,'status',CASE WHEN code='EXECUTION_FAILED' THEN 'FAILED' ELSE 'BLOCKED' END,
  'code',code,'deletedTask',false,'deletedRows',0,'idempotentReplay',false);
 UPDATE private.retention_jobs SET status=v_result->>'status',result=v_result,last_code=code,
  next_attempt_at=CASE WHEN attempt_number<5 THEN clock_timestamp()+interval '60 seconds' END,
  execution_backend_pid=NULL,execution_transaction_id=NULL,updated_at=clock_timestamp() WHERE id=j.id;
 PERFORM private.audit_marketplace(NULL,'RETENTION_DELETE_DEFERRED','SYSTEM',j.id,NULL,jsonb_build_object('code',code,'attempt',j.attempt_number));
 RETURN v_result;
END $function$;
