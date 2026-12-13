BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
SET LOCAL search_path=pg_catalog;
DO $o10_preflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'O10_WRONG_TARGET';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false THEN RAISE EXCEPTION 'O10_AUTHORITY_OR_READINESS_CHANGED';END IF;
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN('private','public','rls_private') AND NOT EXISTS
 (SELECT 1 FROM pg_depend d WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>771 THEN RAISE EXCEPTION 'O10_REQUIRES_QUALIFIED_771';END IF;
 IF EXISTS(SELECT 1 FROM (VALUES ('private.claim_retention_job(uuid)','4888ae9195e7732cf81a24d649723db8','{postgres=X/postgres}','p_account_id uuid'),('private.execute_retention_job(uuid,uuid)','2842dd02281aa105962a323bd0cd9a86','{postgres=X/postgres}','p_job_id uuid, p_attempt_id uuid'),('private.retention_execution_binding()','24adda1c25a113b458c0209cdf91065a','{postgres=X/postgres}',''),('private.retention_maintenance(integer)','ceee19079bba714fd2b02b438c7eac86','{postgres=X/postgres}','p_batch integer'),('private.guard_need_write()','851e954a95285d561cf263abf523012a','{postgres=X/postgres}',''),('private.reject_need_publication_decision_mutation()','b0885f470325a6f9aa36900e75bfe355','{postgres=X/postgres}',''),('private.closure_source_digest_v5()','00089183e9037d21e263156a4e76bbd1','{postgres=X/postgres}',''),('private.closure_erasure_program_digest_v5()','9204f67972a136cf0939ce645292475b','{postgres=X/postgres}',''),('public.rpc_get_retention_execution_status()','6ca839739111fa16ab18fa01f503a834','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}',''),('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','23ecffcb454ce09ad1c5ff0c8de3cfeb','{postgres=X/postgres}','r text, t jsonb, a uuid, g uuid'),('private.closure_redaction_scope_v5(text)','5d08d3f89406f81eab1d92745a98c119','{postgres=X/postgres}','r text'),('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','3579a6e99208b3b3031560f38da87918','{postgres=X/postgres}','p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone'),('private.data_export_dataset_catalog()','d19c8c80c717300496ea0c64c34a6cc1','{postgres=X/postgres}','')) expected(signature,body_md5,acl,args)
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(expected.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc)<>expected.body_md5 OR p.proowner<>'postgres'::regrole
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
 OR NOT p.prosecdef OR p.proacl::text IS DISTINCT FROM expected.acl
 OR pg_get_function_identity_arguments(p.oid) IS DISTINCT FROM expected.args) THEN RAISE EXCEPTION 'O10_ROUTINE_PREIMAGE_CHANGED';END IF;
 RAISE EXCEPTION 'O10_HOSTED_771_PREIMAGE_NOT_CAPTURED';
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp()) THEN RAISE EXCEPTION 'O10_ACTIVE_RETENTION_LEASE';END IF;
 IF EXISTS(SELECT 1 FROM private.retention_policy_sets WHERE retention_execution IS NOT NULL) THEN RAISE EXCEPTION 'O10_REQUIRES_INACTIVE_POLICY';END IF;
 IF EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.needs'::regclass AND attname='retention_terminal_at' AND NOT attisdropped) THEN RAISE EXCEPTION 'O10_ALREADY_PRESENT';END IF;
END $o10_preflight$;
ALTER TABLE public.needs ADD COLUMN retention_terminal_at timestamptz;
ALTER TABLE private.retention_jobs
 ALTER COLUMN conversation_id DROP NOT NULL,
 ADD COLUMN need_id uuid UNIQUE,
 ADD COLUMN execution_backend_pid integer,
 ADD COLUMN execution_transaction_id bigint,
 DROP CONSTRAINT retention_jobs_dataset_check,
 ADD CONSTRAINT retention_jobs_dataset_check CHECK(
  (dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL)
  OR(dataset='NEED_TERMINAL_NO_AGREEMENT' AND conversation_id IS NULL AND need_id IS NOT NULL)),
 ADD CONSTRAINT retention_jobs_execution_check CHECK((execution_backend_pid IS NULL)=(execution_transaction_id IS NULL)
  AND (execution_backend_pid IS NULL OR(dataset='NEED_TERMINAL_NO_AGREEMENT' AND status='CLAIMED')));
ALTER TABLE private.retention_scan_cursors
 ADD COLUMN terminal_at timestamptz,
 ADD COLUMN need_id uuid,
 ADD COLUMN last_dataset text NOT NULL DEFAULT 'AI_ABANDONED_UNBOUND',
 ADD CONSTRAINT retention_scan_task_check CHECK((terminal_at IS NULL)=(need_id IS NULL)),
 ADD CONSTRAINT retention_scan_dataset_check CHECK(last_dataset IN('AI_ABANDONED_UNBOUND','NEED_TERMINAL_NO_AGREEMENT'));
CREATE INDEX needs_retention_terminal_idx ON public.needs(retention_terminal_at,id)
 WHERE status IN('CANCELLED','EXPIRED') AND retention_terminal_at IS NOT NULL;
CREATE INDEX needs_retention_owner_terminal_idx ON public.needs(requester_account_id,retention_terminal_at,id)
 WHERE status IN('CANCELLED','EXPIRED') AND retention_terminal_at IS NOT NULL;
CREATE OR REPLACE FUNCTION private.retention_task_relations()
 RETURNS jsonb LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$ SELECT '[{"relation":"public.notification_push_attempts","predicate":"t.delivery_id in(select id from public.notification_deliveries where event_id=any($6))"},{"relation":"public.notification_deliveries","predicate":"t.event_id=any($6)"},{"relation":"public.user_activity_events","predicate":"t.id=any($6)"},{"relation":"private.preselection_qa_commands","predicate":"t.result->>''questionId''=any($5::text[])"},{"relation":"private.qa_ai_commands","predicate":"t.need_id=$1"},{"relation":"private.preselection_qa_materiality_decisions","predicate":"t.need_id=$1"},{"relation":"private.preselection_qa_policy_decisions","predicate":"t.need_id=$1"},{"relation":"private.preselection_qa_answer_versions","predicate":"t.question_id=any($5)"},{"relation":"private.preselection_qa_questions","predicate":"t.need_id=$1"},{"relation":"private.response_revision_resolution_commands","predicate":"t.response_id=any($4)"},{"relation":"private.response_decline_commands","predicate":"t.response_id=any($4)"},{"relation":"private.response_withdraw_commands","predicate":"t.response_id=any($4)"},{"relation":"private.response_submit_commands","predicate":"t.response_id=any($4)"},{"relation":"private.response_application_snapshots","predicate":"t.response_id=any($4)"},{"relation":"public.marketplace_response_versions","predicate":"t.response_id=any($4)"},{"relation":"public.marketplace_responses","predicate":"t.need_id=$1"},{"relation":"public.opportunity_deliveries","predicate":"t.need_id=$1"},{"relation":"private.dispatch_publication_members_v1","predicate":"t.need_id=$1"},{"relation":"private.dispatch_publications_v1","predicate":"t.need_id=$1"},{"relation":"private.dispatch_schedule","predicate":"t.need_id=$1"},{"relation":"public.dispatch_rounds","predicate":"t.need_id=$1"},{"relation":"private.remaining_search_close_commands","predicate":"t.need_id=$1"},{"relation":"private.need_publish_commands","predicate":"t.need_id=$1"},{"relation":"private.need_publication_decisions","predicate":"t.need_id=$1"},{"relation":"private.need_edit_commands","predicate":"t.need_id=$1"},{"relation":"private.need_revision_events","predicate":"t.need_id=$1"},{"relation":"private.need_draft_save_commands","predicate":"t.need_id=$1"},{"relation":"private.ai_task_review_commands","predicate":"t.need_id=$1"},{"relation":"private.ai_task_review_pre_evaluations","predicate":"t.review_id=any($3)"},{"relation":"private.work_taxonomy_need_bindings_v1","predicate":"t.need_id=$1"},{"relation":"private.work_taxonomy_need_skills","predicate":"t.need_id=$1"},{"relation":"private.work_taxonomy_need_snapshots","predicate":"t.need_id=$1"},{"relation":"private.work_taxonomy_review_batches_v1","predicate":"t.source_review_id=any($3) and t.purpose=''NEED_SERVICE''"},{"relation":"private.work_taxonomy_admissions_v1","predicate":"t.source_review_id=any($3) and t.purpose=''NEED_SERVICE''"},{"relation":"private.ai_need_open_commands","predicate":"t.conversation_id=any($2)"},{"relation":"private.ai_need_turn_commands","predicate":"t.conversation_id=any($2)"},{"relation":"private.classification_turn_hints","predicate":"t.conversation_id=any($2)"},{"relation":"private.work_taxonomy_gemini_turn_hints_v1","predicate":"t.conversation_id=any($2)"},{"relation":"private.ai_confirmed_pin_pending","predicate":"t.conversation_id=any($2)"},{"relation":"private.ai_confirmed_pin_results","predicate":"t.conversation_id=any($2)"},{"relation":"private.ai_task_reviews","predicate":"t.id=any($3)"},{"relation":"public.ai_messages","predicate":"t.conversation_id=any($2)"},{"relation":"public.ai_action_proposals","predicate":"t.conversation_id=any($2)"},{"relation":"public.ai_structured_facts","predicate":"t.conversation_id=any($2)"},{"relation":"public.ai_conversations","predicate":"t.id=any($2)"},{"relation":"private.dispatch_match_facts_v1","predicate":"(t.need_id=$1 and t.source_kind in(13,14)) or (t.source_kind=7 and t.entity_key=any($7))"},{"relation":"private.geo_privacy_20261121_preimage","predicate":"t.need_id=$1"},{"relation":"public.need_sensitive","predicate":"t.need_id=$1"},{"relation":"public.need_geography","predicate":"t.need_id=$1"},{"relation":"public.need_requirement_details","predicate":"t.need_id=$1"},{"relation":"public.needs","predicate":"t.id=$1"}]'::jsonb; $function$;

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

CREATE OR REPLACE FUNCTION private.guard_need_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  token text := current_setting('uskoci.need_lifecycle', true);
  material boolean;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  -- The clock records the server-observed final transition. User input, schedule
  -- dates and mutable updated_at never backdate eligibility. Existing terminal
  -- rows start conservatively at the first observed/backfill timestamp.
  if tg_op='INSERT' then new.retention_terminal_at:=null;
  elsif old.status in('COMPLETED','CANCELLED','EXPIRED','ARCHIVED') then
    new.retention_terminal_at:=coalesce(old.retention_terminal_at,clock_timestamp());
  elsif new.status in('COMPLETED','CANCELLED','EXPIRED','ARCHIVED') then new.retention_terminal_at:=clock_timestamp();
  else new.retention_terminal_at:=null;end if;

  if (tg_op='INSERT' and (new.task_country_code is not null or new.task_timezone is not null))
    or (tg_op='UPDATE' and (new.task_country_code is distinct from old.task_country_code or new.task_timezone is distinct from old.task_timezone)) then
    if current_setting('uskoci.need_region',true) is distinct from 'CONFIRMED_REVIEW' then
      raise exception 'NEED_COUNTRY_REQUIRES_CONFIRMED_REVIEW' using errcode='42501';
    end if;
    perform private.require_location_country(to_jsonb(new.task_country_code));
    if new.task_timezone is distinct from (select default_timezone from private.location_market_configs where country_code=new.task_country_code) then
      raise exception 'NEED_COUNTRY_TIMEZONE_MISMATCH' using errcode='22023';
    end if;
  end if;
  if not exists (
    select 1 from public.app_profiles p
     where p.id = new.requester_profile_id
       and p.account_id = new.requester_account_id
       and p.kind = 'REQUESTER'
  ) then
    raise exception using errcode='42501', message='PROFILE_NOT_OWNED_BY_ACCOUNT';
  end if;

  if tg_op = 'INSERT' then
    if new.status <> 'DRAFT'
       and not (new.status = 'PUBLISHED' and token = 'PUBLISH') then
      raise exception using errcode='22023', message='NEED_MUST_START_AS_DRAFT';
    end if;
    if token is null then
      new.urgent := false;
      new.urgent_activated_at := null;
      new.urgent_expires_at := null;
      new.urgent_policy_version := null;
      new.published_at := null;
    end if;
    return new;
  end if;

  if old.status in ('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')
     and (
       (to_jsonb(new) - array['urgent','updated_at','retention_terminal_at'])
         is distinct from
       (to_jsonb(old) - array['urgent','updated_at','retention_terminal_at'])
       or (not coalesce(old.urgent, false) and coalesce(new.urgent, false))
     ) then
    raise exception using errcode='22023', message='NEED_TERMINAL_IMMUTABLE';
  end if;

  if new.requester_account_id <> old.requester_account_id then
    raise exception using errcode='42501', message='NEED_OWNER_IMMUTABLE';
  end if;

  material :=
       new.task_country_code is distinct from old.task_country_code
    or new.task_timezone is distinct from old.task_timezone
    or
       new.title is distinct from old.title
    or new.description is distinct from old.description
    or new.category is distinct from old.category
    or new.required_slots is distinct from old.required_slots
    or new.mode is distinct from old.mode
    or new.requester_price_rsd is distinct from old.requester_price_rsd
    or new.price_basis is distinct from old.price_basis
    or new.required_skills is distinct from old.required_skills
    or new.required_tools is distinct from old.required_tools
    or new.required_vehicles is distinct from old.required_vehicles
    or new.required_licenses is distinct from old.required_licenses
    or new.minimum_experience_years is distinct from old.minimum_experience_years
    or new.verified_identity_required is distinct from old.verified_identity_required
    or new.schedule_kind is distinct from old.schedule_kind
    or new.starts_at is distinct from old.starts_at
    or new.ends_at is distinct from old.ends_at
    or new.execution_location_mode is distinct from old.execution_location_mode
    or new.approximate_lat is distinct from old.approximate_lat
    or new.approximate_lng is distinct from old.approximate_lng
    or new.approximate_city is distinct from old.approximate_city
    or new.approximate_area is distinct from old.approximate_area
    or new.public_photo_paths is distinct from old.public_photo_paths;

  if token = 'CONFIRM_EDIT' then
    if old.status not in ('DRAFT','PUBLISHED','SELECTION') or new.status <> 'DRAFT' then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_STATUS_INVALID';
    end if;
    if new.revision <> old.revision + 1 then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_REVISION_INVALID';
    end if;
    if exists (select 1 from public.agreements a where a.need_id = old.id)
       or exists (select 1 from public.need_selections s where s.need_id = old.id)
       or exists (select 1 from public.marketplace_responses r where r.need_id = old.id and r.status = 'SELECTED') then
      raise exception using errcode='P0001', message='NEED_EDIT_LOCKED_AFTER_FIRST_DOGOVOR';
    end if;
    if new.published_at is not null then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_PUBLICATION_METADATA_NOT_CLEARED';
    end if;
    if coalesce(new.urgent, false)
       or new.urgent_activated_at is not null
       or new.urgent_expires_at is not null
       or new.urgent_policy_version is not null then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_URGENT_METADATA_NOT_CLEARED';
    end if;
    return new;
  end if;

  -- R09: the publication/revision witness cannot be refreshed by an empty
  -- or unrelated lifecycle token. CONFIRM_EDIT and authorized closure return
  -- above; the only remaining publication writer is canonical DRAFT->PUBLISHED.
  if new.revision is distinct from old.revision then
    raise exception 'NEED_REVISION_IS_SERVER_OWNED' using errcode='42501';
  end if;
  if new.published_at is distinct from old.published_at
     and (token is distinct from 'PUBLISH' or old.status <> 'DRAFT' or new.status <> 'PUBLISHED') then
    raise exception 'PUBLISHED_AT_IS_SERVER_OWNED' using errcode='42501';
  end if;

  if new.status is distinct from old.status then
    if not (
         (token = 'PUBLISH' and old.status = 'DRAFT' and new.status = 'PUBLISHED')
      or (token = 'SELECT' and old.status in ('PUBLISHED','SELECTION') and new.status in ('SELECTION','ACTIVE'))
      or (token = 'CANCEL_NEED' and old.status in ('DRAFT','PUBLISHED','SELECTION') and new.status = 'CANCELLED')
      or (token = 'CANCEL_AGREEMENT' and old.status in ('ACTIVE','SELECTION') and new.status = 'SELECTION')
      or (token = 'EXPIRE' and old.status in ('PUBLISHED','SELECTION') and new.status = 'EXPIRED')
      or (token = 'COMPLETE' and old.status in ('ACTIVE','SELECTION') and new.status = 'COMPLETED')
    ) then
      raise exception using errcode='22023', message='NEED_STATUS_TRANSITION_REQUIRES_RPC';
    end if;
  end if;

  if token is null then
    if new.revision is distinct from old.revision then
      raise exception using errcode='42501', message='NEED_REVISION_IS_SERVER_OWNED';
    end if;
    if new.urgent is distinct from old.urgent then raise exception using errcode='42501', message='URGENT_IS_SERVER_OWNED'; end if;
    if new.urgent_activated_at is distinct from old.urgent_activated_at then raise exception using errcode='42501', message='URGENT_ACTIVATED_AT_IS_SERVER_OWNED'; end if;
    if new.urgent_expires_at is distinct from old.urgent_expires_at then raise exception using errcode='42501', message='URGENT_EXPIRES_AT_IS_SERVER_OWNED'; end if;
    if new.urgent_policy_version is distinct from old.urgent_policy_version then raise exception using errcode='42501', message='URGENT_POLICY_VERSION_IS_SERVER_OWNED'; end if;
    if new.published_at is distinct from old.published_at then raise exception using errcode='42501', message='PUBLISHED_AT_IS_SERVER_OWNED'; end if;
  end if;

  if material then
    if old.status in ('PUBLISHED','SELECTION') then
      raise exception using errcode='22023', message='PUBLIC_NEED_EDIT_REQUIRES_CONFIRM_COMMAND';
    elsif old.status <> 'DRAFT' then
      raise exception using errcode='P0001', message='NEED_NOT_EDITABLE';
    end if;
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.retention_execution_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p private.retention_policy_sets;m jsonb;privacy private.legal_document_versions;rules jsonb;binding jsonb;
begin
 select * into p from private.retention_policy_sets where retired_at is null and effective_at<=statement_timestamp();
 if not found or p.retention_execution is null then return null;end if;m:=p.retention_execution;
 if (m-'taskRetention')-ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256']<>'{}'::jsonb
 or not(m ?& ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256'])
 or m->'schemaVersion' is distinct from '1'::jsonb or m->>'adapterVersion' is distinct from 'P3_AI_ABANDONED_UNBOUND_V1'
 or m->>'dataClass' is distinct from 'AI_VOLATILE' or m->>'dataset' is distinct from 'AI_ABANDONED_UNBOUND'
 or m->>'action' is distinct from 'DELETE' or m->>'trigger' is distinct from 'OBSERVED_ABANDONMENT'
 or jsonb_typeof(m->'retentionSeconds') is distinct from 'number' or (m->>'retentionSeconds')!~'^[1-9][0-9]{0,9}$'
 or coalesce(m->>'privacyDocumentId','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 or coalesce(m->>'privacyContentSha256','')!~'^[a-f0-9]{64}$' or coalesce(m->>'contentSha256','')!~'^[a-f0-9]{64}$'
 then return null;end if;
 if (m->>'retentionSeconds')::numeric>2147483647 then return null;end if;
 -- Opt-in is part of the existing signed legal binding; absent retains the old AI-only contract.
 if m?'taskRetention' and m->'taskRetention' is distinct from
  '{"schemaVersion":1,"dataset":"NEED_TERMINAL_NO_AGREEMENT","action":"DELETE","trigger":"OBSERVED_TERMINAL_WITHOUT_AGREEMENT","retentionSeconds":2592000}'::jsonb
 then return null;end if;
 if m?'taskRetention' and not exists(select 1 from private.retention_data_classes d
  join private.retention_policy_rules r on r.data_class=d.code and r.policy_id=p.id where d.code='NEED_PUBLIC' and d.active and d.required)
 then return null;end if;
 if encode(extensions.digest(convert_to((m-'contentSha256')::text,'UTF8'),'sha256'),'hex')<>m->>'contentSha256' then return null;end if;
 select * into privacy from private.legal_document_versions where id=(m->>'privacyDocumentId')::uuid and document_kind='PRIVACY'
 and is_active and published_at<=statement_timestamp() and effective_at<=statement_timestamp() and content_sha256=m->>'privacyContentSha256';
 if not found or not exists(select 1 from private.retention_data_classes where code='AI_VOLATILE' and active and required)
 or exists(select 1 from private.retention_data_classes d where d.active and d.required and not exists(select 1 from private.retention_policy_rules r where r.policy_id=p.id and r.data_class=d.code))
 then return null;end if;
 select jsonb_agg(to_jsonb(r) order by r.data_class) into rules from private.retention_policy_rules r where policy_id=p.id;
 binding:=jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'effectiveAt',p.effective_at,'counselReference',p.counsel_reference,
 'rules',rules,'execution',m,'privacy',jsonb_build_object('id',privacy.id,'contentSha256',privacy.content_sha256,'version',privacy.version_label));
 return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'retentionSeconds',m->'retentionSeconds','taskRetentionSeconds',m#>'{taskRetention,retentionSeconds}',
 'sha256',encode(extensions.digest(convert_to(binding::text,'UTF8'),'sha256'),'hex'));
end $function$;

CREATE OR REPLACE FUNCTION private.claim_retention_job(p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;candidate record;c public.ai_conversations;v jsonb;j private.retention_jobs;now_at timestamptz;due timestamptz;token uuid;
 scan private.retention_scan_cursors;scope uuid:=coalesce(p_account_id,'00000000-0000-0000-0000-000000000000'::uuid);
begin
 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 b:=private.retention_execution_binding();if b is null then return jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');end if;
 if not coalesce(private.retention_ai_source_ready(),false) then return jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');end if;
 if p_account_id is not null then
  if not pg_try_advisory_xact_lock_shared(private.closure_account_key(p_account_id)) then return jsonb_build_object('kind','NONE');end if;
  if private.closure_account_restricted(p_account_id) then return jsonb_build_object('kind','NONE');end if;
 end if;
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:retention-scan:'||scope::text,0)) then return jsonb_build_object('kind','NONE');end if;
 insert into private.retention_scan_cursors(scope_id) values(scope) on conflict do nothing;
 select * into scan from private.retention_scan_cursors where scope_id=scope for update;
 -- Alternate datasets using the existing scope cursor; a sustained task or AI
 -- backlog cannot prevent the other approved dataset from receiving a turn.
 if scan.last_dataset<>'NEED_TERMINAL_NO_AGREEMENT' then
   v:=private.claim_retention_task(p_account_id,b);if v->>'kind'='CLAIMED' then return v;end if;
 end if;
 now_at:=clock_timestamp();
 if scan.abandoned_at is not null and not exists(select 1 from public.ai_conversations c0 where c0.status='ABANDONED' and c0.retention_unbound_origin
  and not private.closure_account_restricted(c0.account_id) and c0.retention_abandoned_at is not null and (p_account_id is null or c0.account_id=p_account_id)
  and (c0.retention_abandoned_at,c0.id)>(scan.abandoned_at,scan.conversation_id)
  and c0.retention_abandoned_at<=now_at-make_interval(secs=>(b->>'retentionSeconds')::integer)) then
  scan.abandoned_at:=null;scan.conversation_id:=null;
 end if;
 for candidate in select c0.id,c0.account_id,c0.retention_abandoned_at from public.ai_conversations c0 where c0.status='ABANDONED' and c0.retention_unbound_origin and c0.retention_abandoned_at is not null
 and not private.closure_account_restricted(c0.account_id) and (p_account_id is null or c0.account_id=p_account_id) and c0.retention_abandoned_at<=now_at-make_interval(secs=>(b->>'retentionSeconds')::integer)
 and (scan.abandoned_at is null or (c0.retention_abandoned_at,c0.id)>(scan.abandoned_at,scan.conversation_id))
 order by c0.retention_abandoned_at,c0.id limit 100 loop
   -- Closure always precedes retention and parent locks. Busy/restricted accounts
   -- are skipped; no new CLAIMED row can deadlock its closure guard.
   if not pg_try_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id)) then continue;end if;
   if private.closure_account_restricted(candidate.account_id) then continue;end if;
   update private.retention_scan_cursors set abandoned_at=candidate.retention_abandoned_at,conversation_id=candidate.id where scope_id=scope;
   if not pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||candidate.account_id::text,0)) then continue;end if;
   select * into c from public.ai_conversations where id=candidate.id for update skip locked;if not found then continue;end if;
   now_at:=clock_timestamp();v:=private.retention_ai_candidate(c.id);if v is null then continue;end if;
   due:=(v->>'abandonedAt')::timestamptz+make_interval(secs=>(b->>'retentionSeconds')::integer);if due>now_at then continue;end if;
   if exists(select 1 from private.retention_holds where account_id=c.account_id and active and (conversation_id is null or conversation_id=c.id)) then continue;end if;
   select * into j from private.retention_jobs where conversation_id=c.id for update;
   if found and (j.status='SUCCEEDED' or j.attempt_number>=5 or (j.status='CLAIMED' and j.lease_until>now_at) or j.next_attempt_at>now_at) then continue;end if;
   token:=gen_random_uuid();
   insert into private.retention_jobs(account_id,conversation_id,status,attempt_id,attempt_number,lease_until,policy_id,policy_sha256,source_sha256,due_at)
   values(c.account_id,c.id,'CLAIMED',token,1,now_at+interval '120 seconds',(b->>'policyId')::uuid,b->>'sha256',v->>'sha256',due)
   on conflict(conversation_id) do update set status='CLAIMED',attempt_id=excluded.attempt_id,attempt_number=retention_jobs.attempt_number+1,
    lease_until=excluded.lease_until,policy_id=excluded.policy_id,policy_sha256=excluded.policy_sha256,source_sha256=excluded.source_sha256,due_at=excluded.due_at,
    next_attempt_at=null,last_code=null,result=null,updated_at=now_at returning * into j;
   perform private.audit_marketplace(null,'RETENTION_JOB_CLAIMED','SYSTEM',j.id,null,jsonb_build_object('attempt',j.attempt_number,'policyId',j.policy_id,'dataset',j.dataset));
   update private.retention_scan_cursors set last_dataset='AI_ABANDONED_UNBOUND' where scope_id=scope;
   return jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,'dataset',j.dataset,'policyVersion',b->>'policyVersion');
 end loop;
 if scan.last_dataset='NEED_TERMINAL_NO_AGREEMENT' then
   v:=private.claim_retention_task(p_account_id,b);if v->>'kind'='CLAIMED' then return v;end if;
 end if;
 return jsonb_build_object('kind','NONE');
end $function$;

CREATE OR REPLACE FUNCTION private.execute_retention_job(p_job_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare j private.retention_jobs;b jsonb;v jsonb;now_at timestamptz;code text;v_result jsonb;message_count integer:=0;account uuid;
begin
 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 select account_id into account from private.retention_jobs where id=p_job_id;if not found then raise exception 'RETENTION_JOB_NOT_FOUND';end if;
 -- Preserve immutable result replay; acquire the shared closure fence first.
 perform pg_advisory_xact_lock_shared(private.closure_account_key(account));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 select * into j from private.retention_jobs where id=p_job_id for update;
 if p_attempt_id is null or j.attempt_id<>p_attempt_id then raise exception 'RETENTION_ATTEMPT_STALE' using errcode='PT409';end if;
 if j.result is not null then return j.result||jsonb_build_object('idempotentReplay',true);end if;
 if j.dataset='NEED_TERMINAL_NO_AGREEMENT' then return private.execute_retention_task(j);end if;
 perform 1 from public.ai_conversations where id=j.conversation_id for update;
 now_at:=clock_timestamp();b:=private.retention_execution_binding();v:=private.retention_ai_candidate(j.conversation_id);
 code:=case when j.lease_until<=now_at then 'LEASE_EXPIRED'
   when exists(select 1 from private.retention_holds where account_id=j.account_id and active and (conversation_id is null or conversation_id=j.conversation_id)) then 'HELD'
   when b is null or b->>'sha256'<>j.policy_sha256 then 'POLICY_CHANGED'
   when not coalesce(private.retention_ai_source_ready(),false) or v is null or v->>'sha256'<>j.source_sha256 or j.due_at>now_at then 'SOURCE_CHANGED' else null end;
 if code is null then
   begin
     -- No network or Storage work: final hold check and complete deletion commit
     -- atomically under the account+parent locks. The candidate has no facts,
     -- proposals, draft receipts or links to Need/edit evidence.
     message_count:=(v->>'messageCount')::integer;
     delete from public.ai_conversations where id=j.conversation_id;
     if not found then raise exception 'RETENTION_SOURCE_DISAPPEARED';end if;
     v_result:=jsonb_build_object('jobId',j.id,'status','SUCCEEDED','deletedConversation',true,'deletedMessages',message_count,'idempotentReplay',false);
     update private.retention_jobs set status='SUCCEEDED',result=v_result,last_code=null,next_attempt_at=null,updated_at=clock_timestamp() where id=j.id;
     perform private.audit_marketplace(null,'RETENTION_DELETE_COMPLETED','SYSTEM',j.id,null,jsonb_build_object('dataset',j.dataset,'policyId',j.policy_id,'deletedMessages',message_count));
     return v_result;
   exception when others then
     -- Subtransaction rollback restores every deleted row before recording a
     -- bounded technical retry. Never expose exception text or private content.
     code:='EXECUTION_FAILED';
   end;
 end if;
 v_result:=jsonb_build_object('jobId',j.id,'status',case when code='EXECUTION_FAILED' then 'FAILED' else 'BLOCKED' end,
 'code',code,'deletedConversation',false,'deletedMessages',0,'idempotentReplay',false);
 update private.retention_jobs set status=case when code='EXECUTION_FAILED' then 'FAILED' else 'BLOCKED' end,last_code=code,result=v_result,
  next_attempt_at=case when attempt_number<5 then clock_timestamp()+interval '60 seconds' else null end,updated_at=clock_timestamp() where id=j.id;
 perform private.audit_marketplace(null,'RETENTION_DELETE_DEFERRED','SYSTEM',j.id,null,jsonb_build_object('code',code,'attempt',j.attempt_number));
 return v_result;
end $function$;

CREATE OR REPLACE FUNCTION private.reject_need_publication_decision_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  -- This exception is DELETE-only, targets one claimed task, and exists only
  -- inside the actual executor transaction. No public GUC or account-closure
  -- certificate grants ordinary retention authority.
  if tg_op='DELETE' and exists(select 1 from private.retention_jobs j
    where j.need_id=old.need_id and j.dataset='NEED_TERMINAL_NO_AGREEMENT' and j.status='CLAIMED'
    and j.execution_backend_pid=pg_backend_pid() and j.execution_transaction_id=txid_current()
    and j.lease_until>clock_timestamp() and j.due_at<=clock_timestamp()) then return old;end if;
  raise exception 'PUBLICATION_DECISION_IMMUTABLE' using errcode='55000';
end;
$function$;

CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare i integer;j jsonb;r jsonb;deleted integer:=0;deferred integer:=0;tasks integer:=0;
begin
 for i in 1..greatest(1,least(coalesce(p_batch,25),25)) loop
   j:=private.claim_retention_job();if j->>'kind'<>'CLAIMED' then
     return jsonb_build_object('deletedConversations',deleted,'deletedTasks',tasks,'deferred',deferred,'state',j->>'kind','code',j->>'code','storageCleanup','NOT_APPLICABLE');end if;
   r:=private.execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
   if r->>'status'='SUCCEEDED' then if j->>'dataset'='NEED_TERMINAL_NO_AGREEMENT' then tasks:=tasks+1;else deleted:=deleted+1;end if;else deferred:=deferred+1;end if;
 end loop;
 return jsonb_build_object('deletedConversations',deleted,'deletedTasks',tasks,'deferred',deferred,'state','BATCH_COMPLETED','storageCleanup','NOT_APPLICABLE');
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;source_ready boolean;ready boolean;unsupported jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 b:=private.retention_execution_binding();source_ready:=coalesce(private.retention_ai_source_ready(),false);ready:=b is not null and source_ready;
 select coalesce(jsonb_agg(code order by code),'[]'::jsonb) into unsupported from private.retention_data_classes where active and code<>'AI_VOLATILE';
 return jsonb_build_object('engineVersion','P3_AI_ABANDONED_UNBOUND_V1','executionAdmitted',ready,'policyVersion',b->>'policyVersion',
 'datasets',jsonb_build_array(jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',ready,
 'reason',case when b is null then 'POLICY_NOT_READY' when not source_ready then 'SOURCE_NOT_READY' else null end)),
 'unsupportedDataClasses',unsupported,'storageCleanup','NOT_APPLICABLE')
  ||jsonb_build_object('taskRetention',jsonb_build_object('dataset','NEED_TERMINAL_NO_AGREEMENT','retentionSeconds',2592000,
   'ready',coalesce(ready and b->'taskRetentionSeconds'='2592000'::jsonb,false),'mediaSupported',false,
   'storageCleanup','TASK_MEDIA_NOT_YET_SUPPORTED'));
end $function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_patch_v5(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p jsonb:='{}';k text;h text;ag public.agreements;terms jsonb;
begin
 if r is null or t is null or a is null or g is null or not(r=any(private.closure_redaction_relations_v5()))
 then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 if r=ANY(ARRAY['private.dispatch_publication_members_v1','private.dispatch_publications_v1','private.dispatch_match_facts_v1']::text[]) then
  -- Only an original as-of fact or a row of this pending publication can
  -- still be needed. An unrelated pending task must not stall account closure.
  if exists(select 1 from private.dispatch_publications_v1 p
   where p.audience_completed_at is null and p.stopped_at is null
    and ((r in('private.dispatch_publications_v1','private.dispatch_publication_members_v1')
      and p.need_id=(t->>'need_id')::uuid)
     or (r='private.dispatch_match_facts_v1' and (t->>'revision')::bigint<p.fact_barrier
      and ((t->>'writer_xid')::xid8=p.publisher_xid
       or pg_visible_in_snapshot((t->>'writer_xid')::xid8,p.publication_snapshot)))))
  then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from private.retention_holds h where h.active and h.account_id in(a,
     nullif(t->>'owner_account_id','')::uuid,nullif(t->>'peer_account_id','')::uuid))
  then return null;end if;
  if r='private.dispatch_publications_v1' and exists(
   select 1 from private.dispatch_publication_members_v1 m join private.retention_holds h
   on h.account_id=m.worker_account_id and h.active where m.need_id=(t->>'need_id')::uuid)
  then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r=ANY(ARRAY['private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_patch_v1(r,t,a,g);end if;
 if r='private.geo_privacy_20261121_preimage' then
  if not exists(select 1 from public.needs n where n.id=(t->>'need_id')::uuid and n.requester_account_id=a) then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or exists(select 1 from public.ai_conversations c where c.id=h.conversation_id and c.account_id=a and c.bound_need_id=(t->>'need_id')::uuid))) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.retention_scan_cursors' then
  if t->>'scope_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  if t->>'scope_id'='00000000-0000-0000-0000-000000000000' then
   p:='{}'::jsonb;
   if exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a) then
    p:=p||jsonb_build_object('abandoned_at',null,'conversation_id',null);end if;
   if exists(select 1 from public.needs n where n.id=(t->>'need_id')::uuid and n.requester_account_id=a)
    or exists(select 1 from private.retention_jobs j where j.need_id=(t->>'need_id')::uuid and j.account_id=a) then
    p:=p||jsonb_build_object('terminal_at',null,'need_id',null);end if;
   if p<>'{}'::jsonb then return jsonb_build_object('operation','UPDATE','patch',p);end if;
  end if;
  return null;
 end if;
 if r='private.ai_task_review_pre_evaluations' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null;end if;
  if exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=v.conversation_id) where v.id=(t->>'review_id')::uuid and v.account_id=a) then return null;end if;
  if t->>'state'='EVALUATING' and (t->>'lease_expires_at')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.response_decline_commands' then
  if t->>'requester_account_id' IS DISTINCT FROM a::text then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.classification_turn_hints' then
  if not exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a)
   or exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.provider_capacity_declarations_v1' then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and h.conversation_id is null) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results') then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if r='private.ai_confirmed_pin_results' and exists(
    select 1 from private.retention_holds h where h.account_id=a and h.active
      and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)
  ) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.agreement_personal_periods' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null; end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.agreement_invalidations_v1' then
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
 h:=encode(extensions.digest(convert_to('AF-D22:ERASED:'||r||':'||coalesce(t->>'id',t->>'client_request_id',t->>'conversation_id',t->>'review_id',t->>'account_id','subject'),'UTF8'),'sha256'),'hex');
 -- Support command receipts are metadata only. A related scoped case keeps its
 -- exact recovery/hash contract until that exception is resolved; no narrative
 -- is copied into the redaction ledger. Cancelled opaque tombstones stay usable.
 if r in('private.support_commands_v5','private.support_grant_commands_v5') then return null;end if;
 if r in('public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.worker_ai_sessions','private.ai_task_reviews','private.worker_ai_reviews','private.need_draft_save_commands')
 and exists(select 1 from private.retention_holds where account_id=a and active and conversation_id=
  case when r='public.ai_conversations' then (t->>'id')::uuid else (t->>'conversation_id')::uuid end) then return null;end if;
 if r='private.ai_task_review_commands' and exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='private.worker_ai_saves' and exists(select 1 from private.worker_ai_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='public.ai_structured_facts' then
  if t->'superseded_by'<>'null'::jsonb then return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('superseded_by',null));end if;
  if exists(select 1 from public.ai_structured_facts where superseded_by=(t->>'id')::uuid) then return null;end if;
 end if;
 if r in('public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'public.need_sensitive','public.need_geography','public.need_requirement_details',
  'private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries',
  'public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries',
  'private.dispatch_schedule','public.access_grants',
  'public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization',
  'private.support_read_markers_v5','private.group_message_visibility_v5','private.agreement_review_comments_v1') then
  if r='private.data_export_artifacts' and exists(select 1 from storage.objects where bucket_id='data-export-artifacts'
    and (name=t->>'object_path' or left(name,length(t->>'object_path')+1)=(t->>'object_path')||'.'))
  then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.group_media_uploads_v5' then
   if t->>'dispatch_state'='DISPATCHING' and (t->>'dispatch_deadline')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
   if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
   if exists(select 1 from storage.objects where bucket_id=case t->>'kind' when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
   return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
  end if;
  if r='private.agreement_voice_uploads_v1' then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from storage.objects where bucket_id='agreement-voice' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.owned_media_assets','private.agreement_photo_uploads_v5') then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
  if exists(select 1 from storage.objects where bucket_id='profile-media' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.app_accounts' then p:=jsonb_build_object('email','','phone','','full_name','','city','');
 elsif r='public.app_profiles' then p:=jsonb_build_object('display_name','','city','','headline','','bio','','avatar_path',null,
  'portfolio','[]'::jsonb,'skills','[]'::jsonb,'tools','[]'::jsonb,'licenses','[]'::jsonb,'vehicles','[]'::jsonb,'exclusions','[]'::jsonb,
  'years_experience',0,'radius_km',1,'available_now',false,'available_now_expires_at',null,'team_capacity',1,
  'minimum_fee_rsd',0,'rating_requester',null,'rating_worker',null,'operating_country_code',null,'profile_status','CLOSED',
  'worker_dispatch_eligible_since',null,'worker_dispatch_clock_source',null);
 elsif r='public.needs' then p:=jsonb_build_object('title','Obrisan zadatak','description','Sadržaj uklonjen pri zatvaranju naloga.','category','OBRISANO',
  'approximate_city','','approximate_area','','approximate_lat',null,'approximate_lng',null,
  'starts_at',null,'ends_at',null,'required_skills','[]'::jsonb,'required_tools','[]'::jsonb,'required_vehicles','[]'::jsonb,'required_licenses','[]'::jsonb,
  'public_photo_paths','[]'::jsonb,'requester_price_rsd',null,'urgent',false,
  'urgent_activated_at',null,'urgent_expires_at',null,'urgent_policy_version',null,'remaining_search_close_reason',null);
 elsif r in('private.ai_task_reviews','private.worker_ai_reviews') then p:=jsonb_build_object('envelope',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'),'provider_capacity_draft','[]'::jsonb);
 elsif r='private.ai_task_review_commands' then
  foreach k in array array['evaluation_binding','evaluation','published'] loop
   if t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 elsif r='private.need_revision_events' then p:=jsonb_build_object('previous_material_snapshot',jsonb_build_object('erasedBy','AF-D22'),'new_material_snapshot',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='public.data_export_requests' then p:=jsonb_build_object('active_export_attempt_id',null,
  'export_revoked_at',coalesce(nullif(t->'export_revoked_at','null'::jsonb),to_jsonb((select requested_at from private.closure_executions_v5 where generation=g and account_id=a))));
 elsif r='private.need_publication_decisions' then p:=jsonb_build_object('public_geography_snapshot',jsonb_build_object('erasedBy','AF-D22'),'public_media_refs','[]'::jsonb,'reviewer_provenance','{}'::jsonb,'service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.preselection_qa_questions' then p:=jsonb_build_object('question_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r='private.preselection_qa_answer_versions' then p:=jsonb_build_object('answer_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r in('private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions') then
  if exists(select 1 from private.qa_ai_commands q where q.account_id<>a and
   (case when r='private.preselection_qa_policy_decisions' then q.policy_decision_id else q.materiality_decision_id end)=(t->>'id')::uuid
   and not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
    where e.account_id=q.account_id and ac.kind='RELATIONAL_REDACT' and ac.state='VERIFIED')) then return null;end if;
  p:=jsonb_build_object('service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.response_application_snapshots' then
  p:=jsonb_build_object('worker_skills','[]'::jsonb,'worker_tools','[]'::jsonb,'worker_licenses','[]'::jsonb,'worker_vehicles','[]'::jsonb);
  if not exists(select 1 from public.agreements x where x.selected_response_id=(t->>'response_id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then
    p:=p||jsonb_build_object('provider_capacity',null,'provider_capacity_revision',null,'provider_capacity_category_id',null);
  end if;
 elsif r in('public.marketplace_responses','public.marketplace_response_versions') then
  if exists(select 1 from public.agreements x where x.selected_response_id=coalesce(t->>'response_id',t->>'id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then return null;end if;
  p:=jsonb_build_object('scope_note','');if t?'bounded_message' then p:=p||jsonb_build_object('bounded_message','');end if;
 elsif r='public.agreement_messages' then
  -- A selected Support copy survives in its immutable scoped snapshot. The
  -- original ordinary chat row does not need the same plaintext forever.
  p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','photo_asset_ids','[]'::jsonb,'voice_asset_id',null);
 elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','media_asset_id',null);
 elsif r in('public.agreement_versions','public.agreement_change_proposals') then
  if private.closure_erasure_agreement_protected_v5((t->>'agreement_id')::uuid) then return null;end if;
  k:=case when r='public.agreement_versions' then 'terms' else 'proposed_terms' end;
  if exists(select 1 from private.closure_scope_sources_v5 where account_id=a and generation=g and agreement_id=(t->>'agreement_id')::uuid
   and source_kind=case when r='public.agreement_versions' then 'VERSION' else 'PROPOSAL' end
   and source_id=case when r='public.agreement_versions' then t->>'version' else t->>'id' end and scope_author=a) then
   terms:=(t->k)||jsonb_build_object('scope_note','');p:=jsonb_build_object(k,terms);
  end if;
  if r='public.agreement_change_proposals' and t->>'proposed_by_account_id'=a::text then p:=p||jsonb_build_object('reason','Sadržaj uklonjen pri zatvaranju naloga.');end if;
  if p='{}'::jsonb then return null;end if;
 elsif r='public.agreement_execution' then
  -- The source problem itself is an unresolved evidence exception.
  if t->'problem_opened_at'<>'null'::jsonb then return null;end if;
  p:=jsonb_build_object('problem_narrative',null);
 elsif r='private.agreement_location_points' then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 elsif r='public.user_activity_events' then
  if t->>'recipient_user_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  p:=jsonb_build_object('payload',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.marketplace_audit_log' then p:=jsonb_build_object('detail',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.retention_holds' then
  if t->'active'='true'::jsonb then return null;end if;
  p:=jsonb_build_object('hold_key','AF-D22:'||(t->>'id'));
 elsif r='private.ai_test_accounts_v5' then
  if t->'retired_at'='null'::jsonb then p:=jsonb_build_object('retired_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 elsif r='private.support_operator_grants_v5' then
  if t->'active'='true'::jsonb then p:=jsonb_build_object('active',false,'revision',(t->>'revision')::integer+1,'updated_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 end if;
 -- Content-derived request hashes are no longer original-content proofs after
 -- erasure. Policy/document/source-program digests and charged units are kept.
 foreach k in array array['request_hash','input_hash','input_sha256','text_sha256','semantic_hash','content_fingerprint',
  'question_fingerprint','answer_fingerprint','context_hash','body_hash','body_sha256','completion_hash','source_hash','base_hash',
  'canonical_fingerprint','private_materiality_marker','content_hash','evaluation_result_hash','need_edit_base_fingerprint'] loop
  if t?k and jsonb_typeof(t->k)='string' then p:=p||jsonb_build_object(k,h);end if;
 end loop;
 -- These JSON command results are private source copies, not immutable legal
 -- terms. Keep identity/state columns for anti-replay, never old narrative JSON.
 if r in('private.requester_identity_commands','private.worker_ai_saves','private.need_draft_save_commands',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.qa_ai_commands',
  'private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands',
  'private.account_block_commands','private.retention_jobs','private.support_commands_v5','private.support_grant_commands_v5') then
  foreach k in array array['receipt','result'] loop
   if t?k and t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 end if;
 if r in('private.ai_need_turn_commands','private.worker_ai_turns') and t?'prepared_input' then
  p:=p||jsonb_build_object('prepared_input',null,'prepared_input_sha256',null);
 end if;
 -- An operator's note about a person is not audit metadata the subject must live with. The
 -- lineage class, its revision and its timestamps stay; the free text becomes a fixed code.
 if r in('private.account_lineage_v5','private.account_lineage_events_v5') then
  p:=p||jsonb_build_object('reason','CLOSURE_ERASED_OPERATOR_NOTE','source_ref','CLOSURE_ERASED_SOURCE_REF');
 end if;
 if r='public.needs' then p:=p||jsonb_build_object('category_id',null);end if;
 if p='{}'::jsonb or t@>p then return null;end if;
 return jsonb_build_object('operation','UPDATE','patch',p);
end $function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_scope_v5(r text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if r='private.dispatch_match_facts_v1' then return 't.owner_account_id=$1 or t.peer_account_id=$1';end if;
 if r='private.dispatch_publications_v1' then return 't.requester_account_id=$1';end if;
 if r='private.dispatch_publication_members_v1' then return 't.worker_account_id=$1';end if;
 if r=ANY(ARRAY['private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_scope_v1(r);end if;
 if not(r=any(private.closure_redaction_relations_v5())) then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 return case
 when r='public.agreement_invalidations_v1' then
  't.agreement_id in(select id from public.agreements where requester_account_id=$1 or worker_account_id=$1)'
 when r='private.geo_privacy_20261121_preimage' then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.retention_scan_cursors' then '(t.scope_id=$1 or (t.scope_id=''00000000-0000-0000-0000-000000000000''::uuid and (t.conversation_id in(select id from public.ai_conversations where account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.need_id in(select need_id from private.retention_jobs where account_id=$1 and need_id is not null))))'
 when r='private.ai_task_review_pre_evaluations' then 't.account_id=$1'
 when r='private.response_decline_commands' then 't.requester_account_id=$1'
 when r='private.classification_turn_hints' then 't.conversation_id in(select id from public.ai_conversations where account_id=$1)'
 when r='private.provider_capacity_declarations_v1' then 't.account_id=$1'
 when r='private.agreement_personal_periods' then 't.account_id=$1'
 when r='public.app_accounts' then 't.id=$1'
 when r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','public.app_profiles','public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews',
  'private.worker_ai_sessions','private.ai_need_turn_commands','private.worker_ai_turns','private.need_draft_save_commands','private.qa_ai_commands',
  'private.data_export_artifacts','public.data_export_requests','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.group_media_uploads_v5',
  'private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5',
  'private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','private.support_read_markers_v5','private.account_lineage_v5','private.account_lineage_events_v5') then 't.account_id=$1'
 when r='private.agreement_review_comments_v1' then 't.author_account_id=$1' when r in('private.need_edit_commands','private.need_publish_commands','private.remaining_search_close_commands') then 't.requester_account_id=$1'
 when r in('private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands',
  'public.marketplace_responses','public.worker_match_preferences','private.worker_calendar_events','public.opportunity_deliveries') then 't.worker_account_id=$1'
 when r='private.worker_calendar_serialization' then 't.worker_profile_id in(select id from public.app_profiles where account_id=$1)'
 when r in('public.need_sensitive','public.need_geography','public.need_requirement_details','private.need_revision_events','private.need_publication_decisions',
  'private.dispatch_schedule','public.dispatch_rounds') then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='public.needs' then 't.requester_account_id=$1'
 when r in('private.response_application_snapshots','public.marketplace_response_versions') then 't.response_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 when r='private.preselection_qa_questions' then 't.asker_account_id=$1'
 when r='private.preselection_qa_answer_versions' then 't.answered_by_account_id=$1'
 when r='private.preselection_qa_policy_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select policy_decision_id from private.qa_ai_commands where account_id=$1))'
 when r='private.preselection_qa_materiality_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select materiality_decision_id from private.qa_ai_commands where account_id=$1))'
 when r in('private.preselection_qa_commands','private.account_block_commands','private.agreement_location_commands','private.agreement_location_points') then 't.actor_account_id=$1'
 when r in('public.agreement_messages','private.group_messages_v5') then 't.sender_account_id=$1'
 when r='public.agreement_change_proposals' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_versions' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_execution' then 't.problem_opened_by=$1'
 when r='public.access_grants' then '$1 in(t.granted_by_account_id,t.granted_to_account_id)'
 when r in('public.notification_preferences','public.notification_push_devices') then 't.user_id=$1'
 when r='public.notification_push_attempts' then 't.delivery_id in(select id from public.notification_deliveries where recipient_user_id=$1) or t.device_id in(select id from public.notification_push_devices where user_id=$1)'
 when r='public.notification_deliveries' then 't.recipient_user_id=$1'
 when r='public.user_activity_events' then 't.recipient_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.marketplace_audit_log' then 't.actor_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1) or t.entity_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 else null end;
end $function$;

CREATE OR REPLACE FUNCTION private.data_export_snapshot(p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 with configured as (select value as config from jsonb_array_elements(p_binding#>'{delivery,datasets}')),
 owned_rows as materialized (select 'account' as key,jsonb_build_object('id',t.id,'email',t.email,'fullName',t.full_name,'city',t.city,'phone',t.phone,'activeMode',t.active_mode,'createdAt',t.created_at) as value from public.app_accounts t where t.id=p_account_id
union all
select 'profiles' as key,jsonb_build_object('id',t.id,'kind',t.kind,'displayName',t.display_name,'city',t.city,'headline',t.headline,'bio',t.bio,'status',t.profile_status,'skills',t.skills,'operatingCountryCode',t.operating_country_code,'dispatchEligibleSince',t.worker_dispatch_eligible_since,'dispatchClockSource',t.worker_dispatch_clock_source) as value from public.app_profiles t where t.account_id=p_account_id
union all
select 'calendar' as key,jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.state) as value from private.worker_calendar_events t where t.worker_account_id=p_account_id
union all
select 'needs' as key,jsonb_build_object('id',t.id,'title',t.title,'description',t.description,'status',t.status,'revision',t.revision,'countryCode',t.task_country_code,'timezone',t.task_timezone,'executionMode',t.execution_location_mode,'startsAt',t.starts_at,'endsAt',t.ends_at,'requiredSlots',t.required_slots,'retentionTerminalAt',t.retention_terminal_at) as value from public.needs t where t.requester_account_id=p_account_id
union all
select 'needPrivate' as key,jsonb_build_object('needId',t.need_id,'exactAddress',t.exact_address,'accessNotes',t.access_notes,'latitude',t.exact_lat,'longitude',t.exact_lng,'resolvedPoints',coalesce((select jsonb_agg(jsonb_build_object('slot',v->'slot','latitudeE6',v->'latitudeE6','longitudeE6',v->'longitudeE6','address',v->'address','accessNotes',v->'accessNotes') order by v->>'slot') from jsonb_array_elements(t.resolved_location#>'{value,points}') v),'[]'::jsonb)) as value from public.need_sensitive t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
union all
select 'responses' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'kind',t.response_kind,'status',t.status,'needRevision',t.submitted_against_need_revision,'priceRsd',t.price_rsd,'coveredSlots',t.covered_slots,'scopeNote',t.scope_note,'message',t.bounded_message,'createdAt',t.created_at) as value from public.marketplace_responses t where t.worker_account_id=p_account_id
union all
select 'ownQuestions' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'question',t.question_text,'status',t.status,'createdAt',t.created_at) as value from private.preselection_qa_questions t where t.asker_account_id=p_account_id
union all
select 'ownAnswers' as key,jsonb_build_object('id',t.id,'questionId',t.question_id,'version',t.answer_version,'answer',t.answer_text,'createdAt',t.created_at) as value from private.preselection_qa_answer_versions t where t.answered_by_account_id=p_account_id
union all
select 'agreements' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'status',t.status,'currentVersion',t.current_version,'createdAt',t.created_at) as value from public.agreements t where t.requester_account_id=p_account_id or t.worker_account_id=p_account_id
union all
select 'ownAgreementMessages' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'body',t.body,'createdAt',t.created_at,'agreementVersion',t.agreement_version,'assetIds',to_jsonb(t.photo_asset_ids),'voiceAssetId',t.voice_asset_id) as value from public.agreement_messages t join public.agreements a on a.id=t.agreement_id where t.sender_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'consent' as key,jsonb_build_object('id',t.id,'termsVersion',t.terms_version_label,'termsSha256',t.terms_content_sha256,'privacyVersion',t.privacy_version_label,'privacySha256',t.privacy_content_sha256,'acceptedAt',t.accepted_at) as value from public.account_legal_acceptance_events t where t.account_id=p_account_id
union all
select 'notifications' as key,jsonb_build_object('id',t.id,'role',t.recipient_role,'channel',t.channel,'state',t.state,'title',t.title,'body',t.body,'createdAt',t.created_at,'readAt',t.read_at) as value from public.notification_deliveries t where t.recipient_user_id=p_account_id
union all
select 'aiMessages' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'role',t.role,'content',t.body,'pinEventRevision',t.pin_event_revision,'createdAt',t.created_at) as value from public.ai_messages t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinPending' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,'changedAt',t.changed_at) as value
 from private.ai_confirmed_pin_pending t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinResults' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,
 'assistantMessage',t.assistant_message,'title',t.title,'description',t.description,'createdAt',t.created_at) as value
 from private.ai_confirmed_pin_results t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'mediaMetadata' as key,jsonb_build_object('name',t.name,'createdAt',t.created_at,'bytesIncluded',false) as value from storage.objects t where t.bucket_id='profile-media' and split_part(t.name,'/',1)=p_account_id::text
union all
select 'exportRequests' as key,jsonb_build_object('id',t.id,'kind',t.request_kind,'status',t.status,'requestedAt',t.requested_at,'completedAt',t.completed_at) as value from public.data_export_requests t where t.account_id=p_account_id
union all
select 'ownAudit' as key,jsonb_build_object('id',t.id,'eventType',t.event_type,'entityType',t.entity_type,'entityId',t.entity_id,'createdAt',t.created_at) as value from private.marketplace_audit_log t where t.actor_user_id=p_account_id
union all
select 'ownAgreementReviews' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'rating',t.rating,'tags',t.tags,'createdAt',t.created_at,'comment',(select c.comment from private.agreement_review_comments_v1 c where c.review_id=t.id)) as value from private.agreement_reviews t join public.agreements a on a.id=t.agreement_id where t.reviewer_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'ownSafetyReports' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'agreementId',t.agreement_id,'category',t.category,'reason',t.reason,'narrative',t.narrative,'status',t.status,'createdAt',t.created_at) as value from private.safety_reports t where t.reporter_account_id=p_account_id
union all
select 'ownBlocks' as key,jsonb_build_object('targetAccountId',t.blocked_account_id,'active',t.active,'revision',t.revision,'updatedAt',t.updated_at) as value from private.account_blocks t where t.blocker_account_id=p_account_id
union all
select 'workerAiDrafts' as key,jsonb_build_object('conversationId',t.conversation_id,'profileId',t.profile_id,'revision',t.revision,'safety',t.safety,'profile',private.data_export_worker_candidate_v5(t.candidate),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.provider_capacity_draft),'createdAt',t.created_at) as value from private.worker_ai_sessions t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'workerAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'revision',t.revision,'activate',private.data_export_scalar_v5(t.envelope->'activate','boolean'),'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.envelope->'reviewedProviderCapacities'),'createdAt',t.created_at) as value from private.worker_ai_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'draftId',private.data_export_scalar_v5(t.envelope->'draftId','string'),'draftRevision',private.data_export_scalar_v5(t.envelope->'draftRevision','number'),'responseDeadline',private.data_export_scalar_v5(t.envelope->'responseDeadline','string'),'publicFacts',private.data_export_task_facts_v5(t.envelope->'publicProjection'),'privateFacts',private.data_export_task_facts_v5(t.envelope->'ownerPrivateProjection'),'createdAt',t.created_at) as value from private.ai_task_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiFacts' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'facts',private.data_export_task_facts_v5(jsonb_build_array(jsonb_build_object('key',t.fact_key,'value',t.fact_value,'displayValue',t.display_value,'status',t.status)))) as value from public.ai_structured_facts t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
union all
select 'workerAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.worker_ai_turns t where t.account_id=p_account_id
union all
select 'workerAiSaves' as key,jsonb_build_object('reviewId',t.review_id,'createdAt',t.created_at) as value from private.worker_ai_saves t where t.account_id=p_account_id
union all
select 'taskReviewCommands' as key,jsonb_build_object('reviewId',t.review_id,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'createdAt',t.created_at) as value from private.ai_task_review_commands t where t.account_id=p_account_id
union all
select 'taskAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'cancelledAt',t.cancelled_at,'createdAt',t.created_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.ai_need_turn_commands t where t.account_id=p_account_id
union all
select 'qaClassifications' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'needRevision',t.need_revision,'questionId',t.question_id,'type',t.command_type,'state',t.state,'outcome',t.outcome,'materiality',t.materiality,'createdAt',t.created_at) as value from private.qa_ai_commands t where t.account_id=p_account_id
union all
select 'qaCommands' as key,jsonb_build_object('type',t.command_type,'questionId',private.data_export_scalar_v5(t.result->'questionId','string'),'status',private.data_export_scalar_v5(t.result->'status','string'),'createdAt',t.created_at) as value from private.preselection_qa_commands t where t.actor_account_id=p_account_id
union all
select 'ownedMediaAssets' as key,jsonb_build_object('id',t.id,'scope',t.scope,'conversationId',t.conversation_id,'profileId',t.profile_id,'state',t.state,'selected',t.selected,'width',t.width,'height',t.height,'byteSize',t.byte_size,'bytesIncluded',false,'createdAt',t.created_at) as value from private.owned_media_assets t where t.account_id=p_account_id
union all
select 'testAdmission' as key,jsonb_build_object('admittedAt',t.admitted_at,'retiredAt',t.retired_at) as value from private.ai_test_accounts_v5 t where t.account_id=p_account_id
union all
select 'testAllocations' as key,jsonb_build_object('kind',t.kind,'allocatedMaximumMicrousd',t.max_cost_microusd,'measuredProviderCharge',coalesce(t.settlement_basis='MEASURED',false),'settledMicrousd',t.settled_microusd,'settlementBasis',t.settlement_basis,'settledAt',t.settled_at,'createdAt',t.created_at,
 'model',case when char_length(u.model) between 1 and 100 and char_length(btrim(u.model))>0 then u.model else null end,
 'promptTokens',case when u.prompt_tokens between 0 and 10000000 then u.prompt_tokens else null end,
 'outputTokens',case when u.output_tokens between 0 and 10000000 then u.output_tokens else null end,
 'totalTokens',case when u.total_tokens between 0 and 20000000 then u.total_tokens else null end,
 'usageRecordedAt',case when isfinite(u.recorded_at) then u.recorded_at else null end,
 'measuredAudioBytes',case when t.kind='STT' and t.measured_audio_bytes>0 then t.measured_audio_bytes::text else null end,
 'measuredTranscriptChars',case when t.kind='STT' and t.measured_transcript_chars>=0 then t.measured_transcript_chars else null end
 ) as value from private.ai_test_reservations_v5 t
 left join private.ai_test_usage_v5 u on u.operation_id=t.operation_id and u.account_id=t.account_id
 where t.account_id=p_account_id
union all
select 'closureRequests' as key,jsonb_build_object('id',t.id,'state',t.state,'revision',t.revision,'requestedAt',t.requested_at,'preparedAt',t.prepared_at,'closedAt',t.closed_at) as value from private.account_closure_requests t where t.account_id=p_account_id
union all
select 'closureExecution' as key,jsonb_build_object('requestId',t.request_id,'state',t.state,'requestedAt',t.requested_at,'closedAt',t.closed_at) as value from private.closure_executions_v5 t where t.account_id=p_account_id
union all
select 'closureActions' as key,jsonb_build_object('kind',t.kind,'state',t.state,'dispatchedAt',t.dispatched_at,'verifiedAt',t.verified_at,'evidence',t.evidence) as value from private.closure_actions_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMessages' as key,jsonb_build_object('id',t.id,'groupId',t.group_id,'body',t.body,'createdAt',t.created_at) as value
 from private.group_messages_v5 t where t.sender_account_id=p_account_id
union all
select 'ownGroupMemberships' as key,jsonb_build_object('groupId',t.group_id,'agreementId',t.agreement_id,'joinedAt',t.joined_at,'endedAt',t.ended_at) as value
 from private.group_memberships_v5 t where t.account_id=p_account_id
union all
select 'ownLocationSnapshots' as key,jsonb_build_object('agreementId',c.agreement_id,'agreementVersion',c.agreement_version,
 'latitude',t.latitude,'longitude',t.longitude,'accuracyMeters',t.accuracy_meters,'capturedAt',t.captured_at,'sharedAt',t.shared_at) as value
 from private.agreement_location_points t join private.agreement_location_commands c using(actor_account_id,client_request_id)
 join public.agreements a on a.id=c.agreement_id where t.actor_account_id=p_account_id and a.worker_account_id=p_account_id and c.kind='SHARE' and c.state='COMMITTED'
union all
select 'ownLocationCommands' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'kind',t.kind,'state',t.state,'createdAt',t.created_at) as value
 from private.agreement_location_commands t join public.agreements a on a.id=t.agreement_id where t.actor_account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
union all
select 'ownAcceptedTaskMedia' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'capturedAt',t.captured_at,'bytesIncluded',false,
 'assets',(select coalesce(jsonb_agg(jsonb_build_object('assetId',x->>'assetId','width',private.data_export_scalar_v5(x->'width','number'),'height',private.data_export_scalar_v5(x->'height','number'),'byteSize',private.data_export_scalar_v5(x->'byteSize','number')) order by ordinal),'[]') from jsonb_array_elements(t.assets) with ordinality as j(x,ordinal))) as value
 from private.agreement_media_snapshots_v5 t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and a.requester_account_id=p_account_id
union all
select 'ownSupportCases',jsonb_build_object('id',t.id,'caseNumber',t.case_number::text,'channel',t.channel,'topic',t.topic,'title',t.title,'desiredOutcome',t.desired_outcome,'context',t.context,'status',t.status,'revision',t.revision,'createdAt',t.created_at,'updatedAt',t.updated_at) from private.support_cases_v5 t where t.account_id=p_account_id
union all
select 'ownSupportEvents',jsonb_build_object('id',t.id,'caseId',t.case_id,'sequence',t.sequence::text,'kind',t.kind,'authorRole',t.author_role,'body',case when t.kind='SAFETY_REPORT' then (select narrative from private.safety_reports where id=c.safety_report_id) else t.body end,'decisionId',t.decision_id,'appealId',t.appeal_id,'createdAt',t.created_at) from private.support_events_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportDecisions',jsonb_build_object('id',t.id,'caseId',t.case_id,'caseRevision',t.case_revision,'outcome',t.outcome,'reasonCode',t.reason_code,'explanation',t.explanation,'effect',t.effect,'evidenceIds',to_jsonb(t.evidence_ids),'priorDecisionId',t.prior_decision_id,'createdAt',t.created_at) from private.support_decisions_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportAppeals',jsonb_build_object('id',t.id,'caseId',t.case_id,'decisionId',t.decision_id,'status',t.status,'decisionResultId',t.decision_result_id,'createdAt',t.created_at) from private.support_appeals_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportEvidence',jsonb_build_object('id',t.id,'caseId',t.case_id,'eventId',t.event_id,'reference',t.snapshot,'createdAt',t.created_at,'bytesIncluded',false) from private.support_evidence_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.submitted_by_account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportCommands',jsonb_build_object('kind',t.kind,'state',t.state,'caseId',t.case_id,'createdAt',t.created_at) from private.support_commands_v5 t where t.account_id=p_account_id
union all
select 'ownSupportReadMarkers',jsonb_build_object('caseId',t.case_id,'sequence',t.sequence::text,'updatedAt',t.updated_at) from private.support_read_markers_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementPhotos',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'width',t.width,'height',t.height,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_photo_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMedia',jsonb_build_object('id',t.id,'groupId',t.group_id,'messageId',t.attached_message_id,'kind',t.kind,'state',t.state,'width',t.width,'height',t.height,'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.admitted_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.group_media_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementVoice',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_voice_uploads_v1 t where t.account_id=p_account_id
union all
select 'ownErasureSteps',jsonb_build_object('generation',t.generation,'ordinal',t.ordinal,'state',t.state,'rowsChanged',t.affected_rows,'verifiedAt',t.verified_at) from private.closure_redaction_steps_v5 t where t.account_id=p_account_id
 union all select 'ownLocationMigrationPreimage',jsonb_build_object('needId',t.need_id,'capturedAt',t.captured_at,'confirmedAt',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then private.data_export_scalar_v5(t.resolved_location->'confirmedAt','string') else null end,'points',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then (select coalesce(jsonb_agg(jsonb_build_object('slot',private.data_export_scalar_v5(pt->'slot','string'),'address',private.data_export_scalar_v5(pt->'address','string'),'latitudeE6',private.data_export_scalar_v5(pt->'latitudeE6','number'),'longitudeE6',private.data_export_scalar_v5(pt->'longitudeE6','number')) order by ord),'[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(t.resolved_location#>'{value,points}')='array' then t.resolved_location#>'{value,points}' else '[]'::jsonb end) with ordinality as points(pt,ord) where jsonb_typeof(pt)='object') else '[]'::jsonb end) from private.geo_privacy_20261121_preimage t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'ownRetentionCursor',jsonb_build_object('abandonedAt',t.abandoned_at,'conversationId',t.conversation_id,'terminalAt',t.terminal_at,'needId',t.need_id,'lastDataset',t.last_dataset) from private.retention_scan_cursors t where t.scope_id=p_account_id and t.scope_id<>'00000000-0000-0000-0000-000000000000'::uuid
 union all select 'ownTaskPreEvaluations',jsonb_build_object('reviewId',t.review_id,'state',t.state,'outcome',t.outcome,'createdAt',t.created_at,'settledAt',t.settled_at) from private.ai_task_review_pre_evaluations t where t.account_id=p_account_id
 union all select 'ownResponseDeclines',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'status',t.result->>'status','createdAt',t.created_at) from private.response_decline_commands t where t.requester_account_id=p_account_id
 union all select 'ownClassificationHints',jsonb_build_object('conversationId',t.conversation_id,'draftRevision',t.draft_revision,'service',t.service,'mode',t.mode,'ambiguityPrompt',t.ambiguity_prompt,'reason',t.reason,'createdAt',t.created_at,'consumedAt',t.consumed_at) from private.classification_turn_hints t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
 union all select 'ownApplicationCapacitySnapshots',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'capacity',t.provider_capacity,'declarationRevision',t.provider_capacity_revision,'createdAt',t.created_at,'categoryId',t.provider_capacity_category_id) from private.response_application_snapshots t join public.marketplace_responses r on r.id=t.response_id where r.worker_account_id=p_account_id and t.provider_capacity_revision is not null
 union all select 'ownProviderCapacityDeclarations',jsonb_build_object('revision',t.revision,'capacity',t.capacity,'declaredAt',t.declared_at,'categoryId',t.category_id,'declarationScope',t.declaration_scope) from private.provider_capacity_declarations_v1 t where t.account_id=p_account_id
 union all select 'ownAgreementPersonalPeriods',jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'updatedAt',t.updated_at) from private.agreement_personal_periods t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
 union all select key,value from private.closure_taxonomy_export_rows_v1(p_account_id) union all select 'needRequirements',jsonb_build_object('needId',t.need_id,'criticalConditions',t.critical_conditions,'handoff',t.handoff) from public.need_requirement_details t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'dispatchMatchingFacts',jsonb_build_object('revision',t.revision,'sourceKind',t.source_kind,
  'entityKey',t.entity_key,'recordedAt',t.recorded_at,'deleted',t.deleted,'payload',t.payload)
  from private.dispatch_match_facts_v1 t where t.owner_account_id=p_account_id
 union all select 'dispatchOwnPublications',jsonb_build_object('needId',t.need_id,'needRevision',t.captured_revision,
  'publishedAt',t.published_at,'audienceCompletedAt',t.audience_completed_at,
  'distributionCompletedAt',t.distribution_completed_at,'stoppedAt',t.stopped_at,'memberCount',t.member_count)
  from private.dispatch_publications_v1 t where t.requester_account_id=p_account_id
 union all select 'dispatchOwnMemberships',jsonb_build_object('needId',t.need_id,'needRevision',t.captured_revision,
  'recordedAt',t.recorded_at,'checkedAt',t.delivery_checked_at,
  'outcome',t.delivery_outcome,'reasonCodes',t.delivery_reason_codes)
  from private.dispatch_publication_members_v1 t where t.worker_account_id=p_account_id),
 projected as (select r.key,(select jsonb_object_agg(field,r.value->field order by field) from jsonb_array_elements_text(c.config->'fields') field) as value
 from owned_rows r join configured c on c.config->>'key'=r.key and c.config->>'mode'='INCLUDE'),
 grouped as (select c.config->>'key' as key,coalesce(jsonb_agg(p.value order by p.value::text) filter(where p.key is not null),'[]'::jsonb) as rows
 from configured c left join projected p on p.key=c.config->>'key' where c.config->>'mode'='INCLUDE' group by c.config->>'key')
 select jsonb_build_object('schemaVersion','USKOCI_DATA_EXPORT_V2','receiptId',p_receipt_id,'accountId',p_account_id,'snapshotAt',p_cutoff,
 'projectionVersion','OWN_ACCOUNT_V5_20','policy',jsonb_build_object('policyId',p_binding->'policyId','policyVersion',p_binding->'policyVersion','privacyDocumentId',p_binding->'privacyDocumentId','privacyContentSha256',p_binding->'privacyContentSha256','sha256',p_binding->'sha256'),
 'datasets',(select jsonb_object_agg(key,rows order by key) from grouped),
 'datasetCounts',(select jsonb_object_agg(key,jsonb_array_length(rows) order by key) from grouped),
 'reviewedOmissions',(select coalesce(jsonb_agg(config order by config->>'key'),'[]'::jsonb) from configured where config->>'mode'='EXCLUDE'))::text
 where exists(select 1 from public.app_accounts where id=p_account_id);
$function$;

CREATE OR REPLACE FUNCTION private.data_export_dataset_catalog()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select '[{"key":"account","fields":["activeMode","city","createdAt","email","fullName","id","phone"],"dataClass":"ACCOUNT_IDENTITY","ownershipFilter":"t.id=REQUEST_ACCOUNT"},{"key":"profiles","fields":["bio","city","displayName","headline","id","kind","operatingCountryCode","skills","status","dispatchEligibleSince","dispatchClockSource"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"calendar","fields":["agreementId","endsAt","startsAt","state"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"needs","fields":["countryCode","description","endsAt","executionMode","id","requiredSlots","retentionTerminalAt","revision","startsAt","status","timezone","title"],"dataClass":"NEED_PUBLIC","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"needPrivate","fields":["accessNotes","exactAddress","latitude","longitude","needId","resolvedPoints"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"},{"key":"responses","fields":["coveredSlots","createdAt","id","kind","message","needId","needRevision","priceRsd","scopeNote","status"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownQuestions","fields":["createdAt","id","needId","question","status"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.asker_account_id=REQUEST_ACCOUNT"},{"key":"ownAnswers","fields":["answer","createdAt","id","questionId","version"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.answered_by_account_id=REQUEST_ACCOUNT"},{"key":"agreements","fields":["createdAt","currentVersion","id","needId","status"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementMessages","fields":["agreementId","body","createdAt","id","agreementVersion","assetIds","voiceAssetId"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"consent","fields":["acceptedAt","id","privacySha256","privacyVersion","termsSha256","termsVersion"],"dataClass":"LEGAL_CONSENT","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"notifications","fields":["body","channel","createdAt","id","readAt","role","state","title"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.recipient_user_id=REQUEST_ACCOUNT"},{"key":"aiMessages","fields":["content","conversationId","createdAt","id","pinEventRevision","role"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"mediaMetadata","fields":["bytesIncluded","createdAt","name"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.bucket_id=''profile-media'' and split_part(t.name,''/'',1)=REQUEST_ACCOUNT::text"},{"key":"exportRequests","fields":["completedAt","id","kind","requestedAt","status"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAudit","fields":["createdAt","entityId","entityType","eventType","id"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.actor_user_id=REQUEST_ACCOUNT"},{"key":"ownAgreementReviews","fields":["agreementId","createdAt","id","rating","tags","comment"],"dataClass":"AGREEMENT_REVIEWS","ownershipFilter":"t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"ownSafetyReports","fields":["agreementId","category","createdAt","id","narrative","needId","reason","status"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.reporter_account_id=REQUEST_ACCOUNT"},{"key":"ownBlocks","fields":["active","revision","targetAccountId","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.blocker_account_id=REQUEST_ACCOUNT"},{"key":"workerAiDrafts","fields":["conversationId","createdAt","profile","profileId","revision","safety","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiReviews","fields":["activate","conversationId","createdAt","id","profile","revision","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiReviews","fields":["conversationId","createdAt","draftId","draftRevision","id","privateFacts","publicFacts","responseDeadline"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiFacts","fields":["conversationId","facts","id"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"workerAiSaves","fields":["createdAt","reviewId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskReviewCommands","fields":["createdAt","needId","needRevision","reviewId","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaClassifications","fields":["createdAt","id","materiality","needId","needRevision","outcome","questionId","state","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaCommands","fields":["createdAt","questionId","status","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT"},{"key":"ownedMediaAssets","fields":["byteSize","bytesIncluded","conversationId","createdAt","height","id","profileId","scope","selected","state","width"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAdmission","fields":["admittedAt","retiredAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureRequests","fields":["closedAt","id","preparedAt","requestedAt","revision","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureExecution","fields":["closedAt","requestId","requestedAt","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureActions","fields":["dispatchedAt","evidence","kind","state","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMessages","fields":["id","groupId","body","createdAt"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMemberships","fields":["groupId","agreementId","joinedAt","endedAt"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownLocationSnapshots","fields":["agreementId","agreementVersion","latitude","longitude","accuracyMeters","capturedAt","sharedAt"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownLocationCommands","fields":["agreementId","agreementVersion","kind","state","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"},{"key":"ownAcceptedTaskMedia","fields":["agreementId","agreementVersion","needId","needRevision","state","assets","capturedAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCases","fields":["id","caseNumber","channel","topic","title","desiredOutcome","context","status","revision","createdAt","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvents","fields":["id","caseId","sequence","kind","authorRole","body","decisionId","appealId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportDecisions","fields":["id","caseId","caseRevision","outcome","reasonCode","explanation","effect","evidenceIds","priorDecisionId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportAppeals","fields":["id","caseId","decisionId","status","decisionResultId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvidence","fields":["id","caseId","eventId","reference","createdAt","bytesIncluded"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCommands","fields":["kind","state","caseId","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportReadMarkers","fields":["caseId","sequence","updatedAt"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementPhotos","fields":["id","agreementId","agreementVersion","messageId","state","width","height","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownErasureSteps","fields":["generation","ordinal","state","rowsChanged","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementVoice","fields":["id","agreementId","agreementVersion","messageId","state","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || private.closure_taxonomy_export_catalog_v1() || '[{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]'::jsonb || '[{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId","terminalAt","needId","lastDataset"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"}]'::jsonb || '[{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"aiPinPending","fields":["conversationId","locationRevision","changedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"aiPinResults","fields":["conversationId","locationRevision","assistantMessage","title","description","createdAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownGroupMedia","fields":["id","groupId","messageId","kind","state","width","height","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"dispatchMatchingFacts","fields":["revision","sourceKind","entityKey","recordedAt","deleted","payload"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.owner_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnPublications","fields":["needId","needRevision","publishedAt","audienceCompletedAt","distributionCompletedAt","stoppedAt","memberCount"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnMemberships","fields":["needId","needRevision","recordedAt","checkedAt","outcome","reasonCodes"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb $function$;

CREATE OR REPLACE FUNCTION private.closure_source_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(private.closure_schema_digest_v5_139()||':'||private.closure_erasure_program_digest_v5()||':'||private.agreement_invalidation_surface_v1()||':'||private.agreement_voice_surface_v1()||':'||string_agg(signature||':'||md5(p.prosrc),E'\n' order by signature),'UTF8'),'sha256'),'hex')
 from unnest(array['private.claim_retention_job(uuid)','private.claim_retention_task(uuid,jsonb)','private.execute_retention_job(uuid,uuid)','private.execute_retention_task(private.retention_jobs)','private.guard_need_write()','private.reject_need_publication_decision_mutation()','private.retention_execution_binding()','private.retention_maintenance(integer)','private.retention_task_candidate(uuid)','private.retention_task_relations()','private.retention_task_scope(uuid)','public.rpc_get_retention_execution_status()','private.data_export_descriptor(uuid,uuid)','private.data_export_lock(uuid,uuid,boolean)','private.data_export_maintenance(integer)','private.data_export_part_document(private.data_export_artifacts)','private.revoke_data_export_receipt(uuid,uuid)','public.rpc_authorize_data_export_download(uuid,uuid)','public.rpc_claim_data_export(uuid,uuid)','public.rpc_claim_data_export_cleanup(uuid,uuid)','public.rpc_complete_data_export(uuid,uuid,bigint,text)','public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','public.rpc_confirm_data_export_download(uuid,uuid)','public.rpc_fail_data_export(uuid,uuid,text,boolean)','public.rpc_get_data_export_status()','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','public.rpc_renew_data_export_lease(uuid,uuid)','public.rpc_request_data_export(text)','public.rpc_resolve_data_export_download(uuid,uuid,uuid)','private.capture_agreement_media_v5(uuid,integer,boolean)','private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)',
 'private.media_owner_protected_v5(uuid)','private.media_evidence_key_v5(uuid)','private.closure_blockers_v5(uuid)','private.resolve_media_snapshot_v5(uuid,jsonb)',
 'private.support_auth_v5(uuid)','private.support_operator_key_v5()','private.support_command_key_v5(uuid,uuid)',
 'private.support_safe_exit_v5(uuid,uuid)','private.support_operator_revision_v5(uuid)','private.support_immutable_v5()',
 'private.support_case_guard_v5()','private.support_command_document_v5(uuid,uuid)',
 'public.rpc_support_read_command_v5(uuid,uuid)','public.rpc_support_cancel_command_v5(uuid,uuid)',
 'private.support_reference_v5(uuid,jsonb)','private.support_capture_media_v5(uuid,integer,jsonb)',
 'private.support_safety_case_v5(private.safety_reports,boolean)','private.support_safety_capture_v5()','private.support_safety_closure_v5()',
 'private.support_event_document_v5(private.support_events_v5)','private.support_decision_document_v5(private.support_decisions_v5)',
 'private.support_allowed_actions_v5(private.support_cases_v5,uuid,integer)',
 'public.rpc_support_set_operator_service_v5(uuid,boolean,integer,uuid)','public.rpc_support_submit_v5(uuid,uuid,text,uuid,integer,text)',
 'public.rpc_support_capabilities_v5(uuid)','public.rpc_support_inbox_v5(uuid,text,text)',
 'public.rpc_support_detail_v5(uuid,uuid,text)','public.rpc_support_mark_read_v5(uuid,uuid,text)',
 'public.rpc_support_find_context_v5(uuid,text,uuid)','public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)',
 'public.rpc_closure_api_guard()',
 'private.agreement_photo_key_v5(uuid)','private.agreement_photo_context_v5(uuid,uuid,integer,boolean)',
 'private.agreement_photo_document_v5(private.agreement_photo_uploads_v5)','private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5)',
 'private.agreement_photo_message_guard_v5()','private.agreement_photo_link_guard_v5()','private.agreement_photo_asset_guard_v5()','private.agreement_photo_storage_guard_v5()',
 'public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_send_agreement_photo_message_v5(uuid,uuid,integer,text,text,uuid[])','public.rpc_read_agreement_photo_messages_v5(uuid,uuid,uuid[])','private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)','private.closure_redaction_relations_v5()','private.closure_erasure_media_protected_v5(uuid,text)','private.closure_erasure_agreement_protected_v5(uuid)','private.closure_erasure_scope_author_v5(uuid,integer)','private.closure_erasure_exceptions_v5(uuid)','private.closure_redaction_scope_v5(text)','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','private.closure_erasure_lock_v5(uuid)','private.closure_erasure_hard_blockers_v5(uuid)','private.closure_erasure_binding_v5()','private.closure_erasure_assert_current_v5(private.closure_executions_v5)','private.closure_erasure_progress_v5(private.closure_executions_v5)','private.closure_erasure_refresh_steps_v5(private.closure_executions_v5)','private.closure_auth_dispatched_v5(uuid)','private.closure_support_source_fence_v5(uuid,text,uuid)','public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)','public.rpc_review_account_closure_execution(uuid)','public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)','public.rpc_claim_account_closure_action_service(uuid,uuid)','public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)','public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)','public.rpc_finalize_account_closure_service(uuid,uuid)','public.rpc_read_account_closure_execution(uuid,uuid)','public.rpc_list_account_closure_work_service(integer)','public.handle_uskoci_auth_user_updated()','private.closure_assert_current_v5(private.closure_executions_v5)',
 'public.rpc_agreement_invalidation_visible_v1(uuid)','private.agreement_message_invalidate_v1()',
 'private.agreement_invalidation_cleanup_v1()','private.agreement_invalidation_surface_v1()','private.agreement_voice_key_v1(uuid)','private.agreement_voice_context_v1(uuid,uuid,integer,boolean)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_message_guard_v1()','private.agreement_voice_link_guard_v1()','private.agreement_voice_asset_guard_v1()','private.agreement_voice_storage_guard_v1()','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)','public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)','private.agreement_voice_surface_v1()','private.ai_location_context_valid(jsonb)','private.ai_location_request_hash(uuid,text,jsonb)','private.ai_location_review_matches(uuid,jsonb)','private.ai_location_turn_document(uuid,uuid,uuid)','private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)','public.rpc_ai_read_need_location_turn_v1(uuid,uuid)','public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)','public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)','private.ai_need_turn_status(uuid,uuid,uuid)','public.rpc_claim_push_transport(text)','public.rpc_begin_push_send(uuid,uuid)','public.rpc_complete_push_transport(uuid,uuid,text,text)','private.push_session_valid(uuid,uuid)','private.push_suppression(public.notification_deliveries)','private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)','public.rpc_claim_push_single_target(uuid)','public.rpc_claim_push_single_target_receipt(uuid)','private.revoke_push_single_target_v1(uuid)','private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)',
 'private.group_can_send_v5(private.group_conversations_v5,uuid)',
 'private.group_media_document_v5(private.group_media_uploads_v5)',
 'private.group_media_link_guard_v5()',
 'private.group_media_message_guard_v5()',
 'private.group_media_metadata_v5(private.group_media_uploads_v5)',
 'private.group_media_storage_guard_v5()',
 'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
 'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
 'private.initialize_auth_account_v1(uuid,boolean)',
 'private.notification_preferences_settings(public.notification_preferences)',
 'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
 'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
 'public.handle_uskoci_auth_user_created()',
 'public.rpc_agreement_mutual_cancel_v1(uuid)',
 'public.rpc_cancel_agreement(uuid,text)',
 'public.rpc_complete_google_registration_v1(uuid,boolean)',
 'public.rpc_get_notification_preferences(uuid,text)',
 'public.rpc_get_public_profile(uuid)',
 'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
 'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
 'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
 'public.rpc_read_locality_boundaries_service(text[])',
 'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
 'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
 'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
 'public.rpc_store_locality_boundary_service(text,text,text,jsonb)']) signature
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=193
$function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[
 'private.claim_retention_task(uuid,jsonb)',
 'private.execute_retention_task(private.retention_jobs)',
 'private.guard_need_write()',
 'private.reject_need_publication_decision_mutation()',
 'private.retention_maintenance(integer)',
 'private.retention_task_candidate(uuid)',
 'private.retention_task_relations()',
 'private.retention_task_scope(uuid)',
 'public.rpc_get_retention_execution_status()',
  'private.data_export_descriptor(uuid,uuid)',
  'private.data_export_lock(uuid,uuid,boolean)',
  'private.data_export_maintenance(integer)',
  'private.data_export_part_document(private.data_export_artifacts)',
  'private.revoke_data_export_receipt(uuid,uuid)',
  'public.rpc_authorize_data_export_download(uuid,uuid)',
  'public.rpc_claim_data_export(uuid,uuid)',
  'public.rpc_claim_data_export_cleanup(uuid,uuid)',
  'public.rpc_complete_data_export(uuid,uuid,bigint,text)',
  'public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)',
  'public.rpc_confirm_data_export_download(uuid,uuid)',
  'public.rpc_fail_data_export(uuid,uuid,text,boolean)',
  'public.rpc_get_data_export_status()',
  'public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)',
  'public.rpc_renew_data_export_lease(uuid,uuid)',
  'public.rpc_request_data_export(text)',
  'public.rpc_resolve_data_export_download(uuid,uuid,uuid)',
  'private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)',
  'private.taxonomy_validate_capture_v2(jsonb, text, jsonb)',
  'private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)',
  'public.rpc_save_need_location_review(uuid, text, jsonb, boolean)',
  'private.ai_pin_guard_review()',
  'public.rpc_get_ai_confirmed_pin_state(uuid)',
  'public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)',
  'public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)',
  'public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)',
  'private.worker_provider_capacity_bind_review_v1()',
  'private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)',
  'private.worker_provider_capacity_context_v1(uuid,uuid,jsonb)',
  'private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)',
  'private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)',
  'public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)',
  'public.rpc_get_worker_execution_modes(uuid,boolean)',
  'private.application_capacity_declare_v1(uuid,uuid,text)',
  'public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)',
  'public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)',
  'public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)',
  'private.stale_response_capacity_v1(uuid,uuid,integer,uuid)',
  'public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer)',
  'private.data_export_worker_provider_capacities_v1(jsonb)',
  'public.rpc_read_worker_ai_context_service(uuid,uuid)',
  'public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)',
  'public.rpc_patch_worker_ai(uuid,integer,jsonb)',
  'public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)',
  'public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)',
  'public.rpc_save_worker_ai_review(uuid,text,uuid)',
  'public.rpc_prepare_worker_ai_review(uuid,integer,boolean)',
  'public.rpc_complete_worker_profile(uuid)',
  'public.rpc_complete_worker_ai_turn_with_first_plan_service(uuid,uuid,uuid,uuid,jsonb,jsonb)',
  'private.account_closure_preparation(uuid)',
  'private.provider_capacity_actor_v1()',
  'private.provider_service_categories_v1(uuid)',
  'public.rpc_list_need_candidates(uuid)',
  'public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)',
  'private.provider_service_capacity_snapshot_v1(uuid, uuid)',
  'public.rpc_list_my_service_capacity_v1()',
  'public.rpc_declare_my_service_capacity_v1(uuid, text, integer, uuid)',
  'private.provider_capacity_snapshot_v1(uuid)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid, integer, integer, text, text, integer, integer, timestamp with time zone, timestamp with time zone, text)',
  'public.rpc_get_my_provider_capacity_v1()',
  'public.rpc_declare_my_provider_capacity_v1(text, integer, uuid)',
  'private.ai_account_eligible_v1(uuid)',
  'private.claim_retention_job(uuid)',
  'private.classification_conversation_revision_v1(uuid)',
  'private.classification_hint_owner_open_v1(uuid)',
  'private.closure_account_key(uuid)',
  'private.closure_account_restricted(uuid)',
  'private.closure_assert_open(uuid, uuid)',
  'private.data_export_array_v5(jsonb, text)',
  'private.data_export_scalar_v5(jsonb, text)',
  'private.data_export_task_facts_v5(jsonb)',
  'private.data_export_worker_areas_v5(jsonb)',
  'private.data_export_worker_candidate_v5(jsonb)',
  'private.execute_retention_job(uuid, uuid)',
  'private.public_location_point_sanitize(jsonb)',
  'private.public_location_text_sanitize(text)',
  'private.public_topology_sanitize(jsonb)',
  'private.retention_ai_candidate(uuid)',
  'private.retention_execution_binding()',
  'private.sanitize_need_geography_public_topology()',
  'private.validate_worker_areas_v1(jsonb)',
  'public.rpc_ai_dispatch_prepared_input_service(uuid, uuid, uuid, uuid, text, text)',
  'public.rpc_ai_prepare_input_service(uuid, uuid, uuid, uuid, text, jsonb)',
  'public.rpc_ai_test_budget_reserve_service(uuid, uuid, text, bigint)',
  'public.rpc_claim_ai_task_review_pre_evaluation_service(uuid, uuid, text, text)',
  'public.rpc_clear_my_agreement_period(uuid)',
  'public.rpc_complete_ai_task_review_pre_evaluation_service(uuid, text, uuid, text, text[], text[], text)',
  'public.rpc_decline_response(uuid, integer, integer, text)',
  'public.rpc_get_my_agreement_periods(timestamp with time zone, timestamp with time zone)',
  'public.rpc_prepare_account_closure(uuid, integer, uuid)',
  'public.rpc_read_ai_task_review_pre_evaluation_service(uuid, text, text)',
  'public.rpc_set_my_agreement_period(uuid, timestamp with time zone, timestamp with time zone)',
  'public.rpc_set_retention_hold(uuid, uuid, text, boolean, bigint)',
  'public.rpc_taxonomy_consume_turn_hint_revision_service(uuid, bigint, text)',
  'public.rpc_taxonomy_consume_turn_hint_service(uuid, text)',
  'public.rpc_taxonomy_get_unconsumed_turn_hint_service(uuid, bigint)',
  'public.rpc_taxonomy_store_classification_turn_hint_service(uuid, bigint, text, text, text, text)'
 ,
  'private.agreement_voice_storage_guard_v1()',
  'private.closure_blockers_v5(uuid)',
  'private.closure_erasure_media_protected_v5(uuid,text)',
  'private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)',
  'private.closure_redaction_relations_v5()',
  'private.closure_redaction_scope_v5(text)',
  'private.data_export_dataset_catalog()',
  'private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)',
  'private.group_can_send_v5(private.group_conversations_v5,uuid)',
  'private.group_media_document_v5(private.group_media_uploads_v5)',
  'private.group_media_link_guard_v5()',
  'private.group_media_message_guard_v5()',
  'private.group_media_metadata_v5(private.group_media_uploads_v5)',
  'private.group_media_storage_guard_v5()',
  'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
  'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
  'private.initialize_auth_account_v1(uuid,boolean)',
  'private.notification_preferences_settings(public.notification_preferences)',
  'private.support_capture_media_v5(uuid,integer,jsonb)',
  'private.support_reference_v5(uuid,jsonb)',
  'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
  'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
  'public.handle_uskoci_auth_user_created()',
  'public.rpc_agreement_mutual_cancel_v1(uuid)',
  'public.rpc_cancel_agreement(uuid,text)',
  'public.rpc_complete_google_registration_v1(uuid,boolean)',
  'public.rpc_get_notification_preferences(uuid,text)',
  'public.rpc_get_public_profile(uuid)',
  'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
  'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
  'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
  'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
  'public.rpc_read_locality_boundaries_service(text[])',
  'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
  'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
  'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
  'public.rpc_store_locality_boundary_service(text,text,text,jsonb)',
  'public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)'
 ]::text[]) signature)
 select encode(extensions.digest(convert_to(jsonb_build_object(
 'functions',(select jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'source',md5(p.prosrc),'owner',p.proowner,'acl',p.proacl::text,'definer',p.prosecdef,'strict',p.proisstrict,'volatility',p.provolatile,'language',p.prolang,'config',p.proconfig,'args',p.proargtypes::text,'result',p.prorettype) order by p.oid::regprocedure::text)
 from pg_proc p where p.oid in(select to_regprocedure(x) from unnest('{"private.capture_agreement_media_v5(uuid,integer,boolean)","private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)",private.media_owner_protected_v5(uuid),private.media_evidence_key_v5(uuid),private.closure_blockers_v5(uuid),"private.resolve_media_snapshot_v5(uuid,jsonb)",private.support_auth_v5(uuid),private.support_operator_key_v5(),"private.support_command_key_v5(uuid,uuid)","private.support_safe_exit_v5(uuid,uuid)",private.support_operator_revision_v5(uuid),private.support_immutable_v5(),private.support_case_guard_v5(),"private.support_command_document_v5(uuid,uuid)","public.rpc_support_read_command_v5(uuid,uuid)","public.rpc_support_cancel_command_v5(uuid,uuid)","private.support_reference_v5(uuid,jsonb)","private.support_capture_media_v5(uuid,integer,jsonb)","private.support_safety_case_v5(private.safety_reports,boolean)",private.support_safety_capture_v5(),private.support_safety_closure_v5(),private.support_event_document_v5(private.support_events_v5),private.support_decision_document_v5(private.support_decisions_v5),"private.support_allowed_actions_v5(private.support_cases_v5,uuid,integer)","public.rpc_support_set_operator_service_v5(uuid,boolean,integer,uuid)","public.rpc_support_submit_v5(uuid,uuid,text,uuid,integer,text)",public.rpc_support_capabilities_v5(uuid),"public.rpc_support_inbox_v5(uuid,text,text)","public.rpc_support_detail_v5(uuid,uuid,text)","public.rpc_support_mark_read_v5(uuid,uuid,text)","public.rpc_support_find_context_v5(uuid,text,uuid)","public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)",public.rpc_closure_api_guard(),private.agreement_photo_key_v5(uuid),"private.agreement_photo_context_v5(uuid,uuid,integer,boolean)",private.agreement_photo_document_v5(private.agreement_photo_uploads_v5),private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5),private.agreement_photo_message_guard_v5(),private.agreement_photo_link_guard_v5(),private.agreement_photo_asset_guard_v5(),private.agreement_photo_storage_guard_v5(),"public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)","public.rpc_agreement_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)","public.rpc_send_agreement_photo_message_v5(uuid,uuid,integer,text,text,uuid[])","public.rpc_read_agreement_photo_messages_v5(uuid,uuid,uuid[])","private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)",private.closure_redaction_relations_v5(),"private.closure_erasure_media_protected_v5(uuid,text)",private.closure_erasure_agreement_protected_v5(uuid),"private.closure_erasure_scope_author_v5(uuid,integer)",private.closure_erasure_exceptions_v5(uuid),private.closure_redaction_scope_v5(text),"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)",private.closure_erasure_lock_v5(uuid),private.closure_erasure_hard_blockers_v5(uuid),private.closure_erasure_binding_v5(),private.closure_erasure_assert_current_v5(private.closure_executions_v5),private.closure_erasure_progress_v5(private.closure_executions_v5),private.closure_erasure_refresh_steps_v5(private.closure_executions_v5),private.closure_auth_dispatched_v5(uuid),"private.closure_support_source_fence_v5(uuid,text,uuid)","public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)",public.rpc_review_account_closure_execution(uuid),"public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)","public.rpc_claim_account_closure_action_service(uuid,uuid)","public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)","public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)","public.rpc_finalize_account_closure_service(uuid,uuid)","public.rpc_read_account_closure_execution(uuid,uuid)",public.rpc_list_account_closure_work_service(integer),public.handle_uskoci_auth_user_updated(),private.closure_assert_current_v5(private.closure_executions_v5),private.closure_source_digest_v5(),private.closure_erasure_program_digest_v5(),private.agreement_voice_key_v1(uuid),"private.agreement_voice_context_v1(uuid,uuid,integer,boolean)",private.agreement_voice_document_v1(private.agreement_voice_uploads_v1),private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1),private.agreement_voice_message_guard_v1(),private.agreement_voice_link_guard_v1(),private.agreement_voice_asset_guard_v1(),private.agreement_voice_storage_guard_v1(),"public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)","public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)","public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)",private.agreement_voice_surface_v1(),private.ai_location_context_valid(jsonb),"private.ai_location_request_hash(uuid,text,jsonb)","private.ai_location_review_matches(uuid,jsonb)","private.ai_location_turn_document(uuid,uuid,uuid)","private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)","public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)","public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)","public.rpc_ai_read_need_location_turn_v1(uuid,uuid)","public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)","public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)","private.ai_need_turn_status(uuid,uuid,uuid)","public.rpc_claim_push_transport(text)","public.rpc_begin_push_send(uuid,uuid)","public.rpc_complete_push_transport(uuid,uuid,text,text)","private.push_session_valid(uuid,uuid)","private.push_suppression(public.notification_deliveries)","private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)","public.rpc_claim_push_single_target(uuid)","public.rpc_claim_push_single_target_receipt(uuid)","private.revoke_push_single_target_v1(uuid)"}'::text[]) x)
 or p.oid in(select to_regprocedure(x) from unnest(ARRAY['private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','private.closure_redaction_scope_v5(text)','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','private.closure_redaction_relations_v5()','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)']::text[]) x)
 or p.oid in(select oid from extra_required)
 or p.oid in(select tgfoid from pg_trigger where not tgisinternal and tgrelid in(select unnest(private.closure_redaction_relations_v5())::regclass))),
 'tables',(select jsonb_agg(jsonb_build_array(c.oid::regclass::text,c.relowner,c.relacl::text,c.relrowsecurity,c.relforcerowsecurity) order by c.oid::regclass::text)
 from pg_class c where c.relnamespace in('private'::regnamespace,'public'::regnamespace) and c.relkind in('r','p')),
 'datasetCatalog',(select jsonb_agg(jsonb_build_object('class',data_class,'relations',relations) order by data_class) from private.closure_dataset_catalog_v5),
 'rowPolicies',(select jsonb_agg(jsonb_build_object('table',c.oid::regclass::text,'name',pol.polname,'command',pol.polcmd,'permissive',pol.polpermissive,'roles',pol.polroles,'using',pg_get_expr(pol.polqual,pol.polrelid),'check',pg_get_expr(pol.polwithcheck,pol.polrelid)) order by c.oid::regclass::text,pol.polname) from pg_policy pol join pg_class c on c.oid=pol.polrelid where c.relnamespace in('private'::regnamespace,'public'::regnamespace) or c.oid='storage.objects'::regclass),
 'triggerState',(select jsonb_agg(jsonb_build_array(t.tgrelid::regclass::text,t.tgname,t.tgenabled) order by t.tgrelid::regclass::text,t.tgname)
 from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal
 and (c.relnamespace in('private'::regnamespace,'public'::regnamespace) or t.tgrelid='storage.objects'::regclass))
 )::text,'UTF8'),'sha256'),'hex')
 where not exists(select 1 from extra_required where oid is null)
 $function$;

ALTER FUNCTION private.retention_task_relations() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_task_relations() FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_task_scope(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_task_scope(uuid) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.retention_task_candidate(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.retention_task_candidate(uuid) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.claim_retention_task(uuid,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.claim_retention_task(uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION private.execute_retention_task(private.retention_jobs) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.execute_retention_task(private.retention_jobs) FROM PUBLIC,anon,authenticated,service_role;
-- Conservative server observation only. Never backdate from a mutable lifecycle field.
UPDATE public.needs SET retention_terminal_at=clock_timestamp()
 WHERE status IN('COMPLETED','CANCELLED','EXPIRED','ARCHIVED') AND retention_terminal_at IS NULL
 AND NOT private.closure_account_restricted(requester_account_id);
DO $o10_postflight$ BEGIN
IF EXISTS(SELECT 1 FROM (VALUES ('private.retention_task_relations()','ce79c35aac6baadbb337bcd9e99a46bf'),('private.retention_task_scope(uuid)','ba74be5dbc17e03cfb90504ae396caec'),('private.retention_task_candidate(uuid)','75fb505cc051c659fdcbc24ac8910e1c'),('private.claim_retention_task(uuid,jsonb)','835bf9b0102951bdaa8823e2ca571842'),('private.execute_retention_task(private.retention_jobs)','a64194b48d12bbf5ada2f2052feffc4a'),('private.guard_need_write()','e1ecc5b5ef06cbdb7c53beda61b2922f'),('private.retention_execution_binding()','1ee06c277e1203abeab9ca611a901767'),('private.claim_retention_job(uuid)','dea9a0ff7ba313c107b7d3e1ca466f65'),('private.execute_retention_job(uuid,uuid)','bbd7b0c69003b9c75ca5c15f4730cd95'),('private.reject_need_publication_decision_mutation()','62c34796b6f47441ab24679e451ec3c7'),('private.retention_maintenance(integer)','8534b7986ae89dc5a6445804e73b12e8'),('public.rpc_get_retention_execution_status()','982dc5eb04fcd22d85d6de247f904313'),('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','9863f99e21d2bd6fc3dd1078854af3cf'),('private.closure_redaction_scope_v5(text)','2e43e905d9d69ac3d3a55bd37fa106e8'),('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','e556835220c2e4b51524cc0e1893eb27'),('private.data_export_dataset_catalog()','5910bcbfa8808e89024b2eef92f56f20'),('private.closure_source_digest_v5()','8cd2a453be682498c458a86421ee3bfe'),('private.closure_erasure_program_digest_v5()','bc74407a1ae934769d46d824612408d7')) expected(signature,body_md5)
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(expected.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc)<>expected.body_md5 OR p.proowner<>'postgres'::regrole
 OR NOT p.prosecdef OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'O10_POSTIMAGE_CHANGED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false OR private.retention_execution_binding() IS NOT NULL THEN RAISE EXCEPTION 'O10_READINESS_ADVANCED';END IF;
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE execution_backend_pid IS NOT NULL OR execution_transaction_id IS NOT NULL) THEN RAISE EXCEPTION 'O10_EXECUTION_MARKER_LEAK';END IF;
END $o10_postflight$;
COMMIT;
