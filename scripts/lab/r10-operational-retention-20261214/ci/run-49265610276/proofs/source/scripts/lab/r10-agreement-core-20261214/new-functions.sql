-- Separate AGREEMENT_CORE successor. Apply only after the reviewed unfinished-upload delta.
-- Existing retention_jobs is the single owner; no new scheduler, table or service.
-- The frozen812 input and every existing approved period remain unchanged.

CREATE OR REPLACE FUNCTION private.retention_core_binding()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;m jsonb;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 SELECT retention_execution->'agreementCore' INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF m IS DISTINCT FROM '{"schemaVersion":1,"adapterVersion":"R53_AGREEMENT_CORE_COMPLETED_V1","dataset":"AGREEMENT_CORE","dataClass":"AGREEMENT_CORE","action":"MINIMIZE_COMPLETED_PRESERVE_RECEIPTS","trigger":"CANONICAL_COMPLETED_AGREEMENT","calendarYears":3,"calendarZone":"UTC"}'::jsonb
 OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes WHERE code='AGREEMENT_CORE' AND active AND required)
 OR NOT EXISTS(SELECT 1 FROM private.retention_policy_rules WHERE policy_id=(b->>'policyId')::uuid AND data_class='AGREEMENT_CORE')
 THEN RETURN NULL;END IF;
 RETURN b||jsonb_build_object('dataset','AGREEMENT_CORE','calendarYears',3,'calendarZone','UTC');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_candidate(aid uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE a public.agreements;x public.agreement_execution;r public.marketplace_responses;s jsonb;due_at timestamptz;parties jsonb;
BEGIN
 SELECT * INTO a FROM public.agreements WHERE id=aid;
 IF NOT FOUND OR a.status<>'COMPLETED' OR a.requester_account_id=a.worker_account_id THEN RETURN NULL;END IF;
 SELECT * INTO x FROM public.agreement_execution WHERE agreement_id=a.id;
 IF NOT FOUND OR x.state<>'COMPLETED' OR x.agreement_version<>a.current_version OR x.completed_at IS NULL
 OR NOT isfinite(x.completed_at) OR x.completed_at>statement_timestamp() THEN RETURN NULL;END IF;
 SELECT * INTO r FROM public.marketplace_responses WHERE id=a.selected_response_id;
 IF NOT FOUND OR r.status<>'SELECTED' OR r.need_id<>a.need_id OR r.worker_account_id<>a.worker_account_id
 OR r.worker_profile_id<>a.worker_profile_id OR NOT EXISTS(SELECT 1 FROM public.needs WHERE id=a.need_id AND requester_account_id=a.requester_account_id)
 THEN RETURN NULL;END IF;
 SELECT jsonb_agg(v ORDER BY v) INTO parties FROM unnest(ARRAY[a.requester_account_id,a.worker_account_id]) v;
 due_at:=((x.completed_at AT TIME ZONE 'UTC')+interval '3 years') AT TIME ZONE 'UTC';
 s:=jsonb_build_object('schema','R53_AGREEMENT_CORE_COMPLETED_V1','agreementId',a.id,'agreementVersion',a.current_version,
  'needId',a.need_id,'selectedResponseId',a.selected_response_id,'accountId',a.requester_account_id,
  'workerAccountId',a.worker_account_id,'parties',parties,'completedAt',x.completed_at,'dueAt',due_at);
 RETURN s||jsonb_build_object('sha256',encode(extensions.digest(s::text,'sha256'),'hex'),'due',due_at<=statement_timestamp());
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_blocker(v jsonb)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE aid uuid;nid uuid;
BEGIN
 IF v IS NULL THEN RETURN 'SOURCE_CHANGED';END IF;
 aid:=(v->>'agreementId')::uuid;nid:=(v->>'needId')::uuid;
 -- CLOSED is a finished lifecycle, not an everlasting exemption from this
 -- approved period. A live closure retains exclusive ownership until settled.
 IF EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING')
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.active
  AND h.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties'))
  AND(h.conversation_id IS NULL OR EXISTS(SELECT 1 FROM private.retention_need_conversations(nid) c WHERE c.id=h.conversation_id)))
 THEN RETURN 'HELD';END IF;
 -- A concrete live case/appeal protects the shared source. Resolved snapshots
 -- and ratings remain in their own restricted/reputation classes. A historical
 -- problem flag alone does not claim an unresolved case three years later.
 IF EXISTS(SELECT 1 FROM private.safety_reports r WHERE (r.agreement_id=aid OR(r.agreement_id IS NULL AND r.need_id=nid))
  AND r.status IN('RECEIVED','IN_REVIEW'))
 OR EXISTS(SELECT 1 FROM private.support_cases_v5 c WHERE
  ((c.context->>'kind'='AGREEMENT' AND c.context->>'id'=aid::text)
   OR(c.context->>'kind'='TASK' AND c.context->>'id'=nid::text)
   OR EXISTS(SELECT 1 FROM private.support_evidence_v5 e WHERE e.case_id=c.id
    AND((e.source_kind='AGREEMENT' AND e.source_id=aid) OR(e.source_kind='TASK' AND e.source_id=nid))))
  AND(c.status NOT IN('DECIDED','CLOSED') OR EXISTS(SELECT 1 FROM private.support_appeals_v5 p WHERE p.case_id=c.id AND p.status<>'DECIDED')))
 THEN RETURN 'HELD';END IF;
 IF EXISTS(SELECT 1 FROM public.agreement_change_proposals WHERE agreement_id=aid AND status='PENDING')
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF EXISTS(SELECT 1 FROM public.agreement_versions WHERE agreement_id=aid
  AND created_by_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')))
 OR EXISTS(SELECT 1 FROM public.agreement_change_proposals WHERE agreement_id=aid
  AND(proposed_by_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties'))
   OR(responded_by_account_id IS NOT NULL AND responded_by_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')))))
 OR EXISTS(SELECT 1 FROM public.agreement_execution WHERE agreement_id=aid AND problem_opened_by IS NOT NULL
  AND problem_opened_by NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')))
 OR EXISTS(SELECT 1 FROM private.agreement_personal_periods WHERE agreement_id=aid
  AND account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')))
 OR EXISTS(SELECT 1 FROM private.worker_calendar_events WHERE agreement_id=aid AND worker_account_id::text<>v->>'workerAccountId')
 OR EXISTS(SELECT 1 FROM public.access_grants WHERE agreement_id=aid
  AND(granted_by_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties'))
   OR granted_to_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties'))))
 OR EXISTS(SELECT 1 FROM private.agreement_location_commands WHERE agreement_id=aid
  AND actor_account_id NOT IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')))
 OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE agreement_id=aid AND account_id::text<>v->>'accountId')
 OR EXISTS(SELECT 1 FROM private.media_evidence_refs_v5 WHERE source_kind='AGREEMENT_VERSION' AND source_id=aid
  AND account_id::text<>v->>'accountId')
 OR EXISTS(SELECT 1 FROM private.response_application_snapshots sn JOIN public.agreements a ON a.selected_response_id=sn.response_id
  WHERE a.id=aid AND sn.worker_profile_id<>a.worker_profile_id)
 OR EXISTS(SELECT 1 FROM private.dispatch_match_facts_v1 f WHERE f.source_kind=10 AND f.payload->>'agreement_id'=aid::text
  AND(f.owner_account_id::text IS DISTINCT FROM v->>'workerAccountId' OR f.peer_account_id IS NOT NULL))
 THEN RETURN 'SOURCE_CHANGED';END IF;
 RETURN NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_lock(aid uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE v jsonb;u uuid;
BEGIN
 v:=private.retention_core_candidate(aid);IF v IS NULL THEN RETURN false;END IF;
 -- The same support source barrier used by support_reference_v5. A new case
 -- cannot race the final evidence decision. Try acquisition never waits in a
 -- cycle against an ordinary writer that already owns a parent row.
 IF NOT pg_try_advisory_xact_lock(private.support_operator_key_v5()) THEN RETURN false;END IF;
 FOR u IN SELECT value::uuid FROM jsonb_array_elements_text(v->'parties') ORDER BY value LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(u))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||u::text,0))
   OR NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(u)) THEN RETURN false;END IF;
 END LOOP;
 PERFORM 1 FROM public.needs WHERE id=(v->>'needId')::uuid FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN RETURN false;END IF;
 PERFORM 1 FROM public.agreements WHERE id=aid FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN RETURN false;END IF;
 PERFORM 1 FROM public.agreement_execution WHERE agreement_id=aid FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN RETURN false;END IF;
 PERFORM 1 FROM public.marketplace_responses WHERE id=(v->>'selectedResponseId')::uuid FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN false;END IF;
 RETURN private.retention_core_candidate(aid) IS NOT NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_relations()
RETURNS text[] LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 SELECT ARRAY[
 'public.agreement_versions','public.agreement_change_proposals','public.agreement_execution',
 'private.agreement_location_points','private.agreement_personal_periods','private.worker_calendar_events','public.access_grants',
 'private.media_evidence_refs_v5','private.agreement_media_snapshots_v5',
 'public.marketplace_responses','public.marketplace_response_versions','private.response_application_snapshots','private.response_submit_commands',
 'private.dispatch_match_facts_v1'
 ]::text[];
$function$;

CREATE OR REPLACE FUNCTION private.retention_core_scope(r text)
RETURNS text LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 CASE r
 WHEN 'public.agreement_versions','public.agreement_change_proposals','public.agreement_execution',
  'private.agreement_personal_periods','private.worker_calendar_events','public.access_grants','private.agreement_media_snapshots_v5'
  THEN RETURN 't.agreement_id=$1';
 WHEN 'private.agreement_location_points' THEN
  RETURN 'EXISTS(SELECT 1 FROM private.agreement_location_commands c WHERE c.actor_account_id=t.actor_account_id AND c.client_request_id=t.client_request_id AND c.agreement_id=$1)';
 WHEN 'private.media_evidence_refs_v5' THEN RETURN 't.source_kind=''AGREEMENT_VERSION'' AND t.source_id=$1';
 WHEN 'private.dispatch_match_facts_v1' THEN
  RETURN 't.source_kind=10 AND t.owner_account_id=($2->>''workerAccountId'')::uuid AND t.payload->>''agreement_id''=$1::text';
 WHEN 'public.marketplace_responses' THEN RETURN 't.id=($2->>''selectedResponseId'')::uuid AND t.need_id=($2->>''needId'')::uuid AND t.worker_account_id=($2->>''workerAccountId'')::uuid';
 WHEN 'public.marketplace_response_versions','private.response_application_snapshots' THEN RETURN 't.response_id=($2->>''selectedResponseId'')::uuid';
 WHEN 'private.response_submit_commands' THEN RETURN 't.response_id=($2->>''selectedResponseId'')::uuid AND t.worker_account_id=($2->>''workerAccountId'')::uuid';
 ELSE RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';
 END CASE;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_patch(r text,t jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE p jsonb;marker constant jsonb:='{"schemaVersion":1,"retentionState":"EXPIRED","adapterVersion":"R53_AGREEMENT_CORE_COMPLETED_V1","scope_note":""}'::jsonb;
BEGIN
 IF r IS NULL OR t IS NULL OR NOT(r=ANY(private.retention_core_relations())) THEN
  RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';END IF;
 CASE r
 WHEN 'private.agreement_location_points','private.agreement_personal_periods','private.worker_calendar_events','public.access_grants',
  'private.media_evidence_refs_v5','private.agreement_media_snapshots_v5','private.dispatch_match_facts_v1' THEN
  RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 WHEN 'public.agreement_versions' THEN
  p:=jsonb_build_object('terms',marker,'content_hash',encode(extensions.digest(
   jsonb_build_object('agreementId',t->'agreement_id','version',t->'version','retention',marker)::text,'sha256'),'hex'));
 WHEN 'public.agreement_change_proposals' THEN
  p:=jsonb_build_object('proposed_terms',marker,'reason',NULL,'content_hash',encode(extensions.digest(
   jsonb_build_object('proposalId',t->'id','baseVersion',t->'base_version','retention',marker)::text,'sha256'),'hex'));
 WHEN 'public.agreement_execution' THEN
  p:=jsonb_build_object('worker_marked_done_at',NULL,'requester_deadline_at',NULL,
   'problem_opened_at',NULL,'problem_narrative',NULL,'problem_opened_by',NULL);
 WHEN 'public.marketplace_responses' THEN
  p:=jsonb_build_object('price_rsd',NULL,'price_basis',NULL,'scope_note','','bounded_message','',
   'proposed_start_at',NULL,'proposed_end_at',NULL);
 WHEN 'public.marketplace_response_versions' THEN
  p:=jsonb_build_object('price_rsd',NULL,'price_basis',NULL,'scope_note','','proposed_start_at',NULL,'proposed_end_at',NULL,
   'content_hash',encode(extensions.digest(
    jsonb_build_object('responseId',t->'response_id','version',t->'version','retention',marker)::text,'sha256'),'hex'));
 WHEN 'private.response_application_snapshots' THEN
  -- This child has no dependent receipt. Identity/version remain in the
  -- response and command ledgers; old personal declarations have no new use.
  RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 WHEN 'private.response_submit_commands' THEN
  p:=jsonb_build_object('result',marker||jsonb_build_object('responseId',t->'response_id',
   'applicationId',t->'response_id','version',t->'response_version','authoritative',true));
 END CASE;
 IF NOT EXISTS(SELECT 1 FROM jsonb_each(p) x WHERE t->x.key IS DISTINCT FROM x.value) THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('operation','UPDATE','patch',p);
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_mutation_allowed(rel oid,op text,before_row jsonb,after_row jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;
BEGIN
 IF op NOT IN('UPDATE','DELETE') OR before_row IS NULL OR(op='UPDATE' AND after_row IS NULL)
 OR NOT(rel::regclass::text=ANY(private.retention_core_relations())) THEN RETURN false;END IF;
 SELECT mutation_certificate INTO c FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE' AND status='CLAIMED'
  AND lease_until>clock_timestamp() AND mutation_certificate->>'backendPid'=pg_backend_pid()::text
  AND mutation_certificate->>'transactionId'=txid_current()::text AND mutation_certificate->>'relationOid'=rel::text
  AND mutation_certificate->>'operation'=op
  AND mutation_certificate->>'beforeSha256'=encode(extensions.digest(before_row::text,'sha256'),'hex');
 RETURN FOUND AND c IS NOT NULL AND(c->>'afterSha256') IS NOT DISTINCT FROM
  CASE WHEN after_row IS NOT NULL THEN encode(extensions.digest(after_row::text,'sha256'),'hex') END;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_job_admitted(t jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE v jsonb;b jsonb;
BEGIN
 IF t->>'dataset' IS DISTINCT FROM 'AGREEMENT_CORE' OR t->>'phase' IS DISTINCT FROM 'RETENTION_END'
 OR t->>'status' IS DISTINCT FROM 'CLAIMED' OR t->>'agreement_id' IS NULL
 OR t->>'group_id' IS NOT NULL OR t->>'need_id' IS NOT NULL OR t->>'conversation_id' IS NOT NULL
 OR t->>'media_relation' IS NOT NULL OR t->>'media_asset_id' IS NOT NULL THEN RETURN false;END IF;
 v:=private.retention_core_candidate((t->>'agreement_id')::uuid);b:=private.retention_core_binding();
 RETURN v IS NOT NULL AND v->'due'='true'::jsonb AND b IS NOT NULL
  AND coalesce(private.retention_ai_source_ready(),false)
  AND t->>'account_id'=v->>'accountId' AND t->>'source_sha256'=v->>'sha256'
  AND t->'source_scope'=v AND t->>'policy_id'=b->>'policyId' AND t->>'policy_sha256'=b->>'sha256'
  AND(t->>'due_at')::timestamptz=(v->>'dueAt')::timestamptz
  AND(t->>'lease_until')::timestamptz>clock_timestamp()
  AND private.retention_core_blocker(v) IS NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_apply_row(jid uuid,r text,row_tid tid,before_row jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE j private.retention_jobs;actual jsonb;p jsonb;after_row jsonb;op text;assignment text;changed integer;
BEGIN
 SELECT * INTO j FROM private.retention_jobs WHERE id=jid FOR UPDATE;
 IF NOT FOUND OR NOT coalesce(private.retention_core_job_admitted(to_jsonb(j)),false)
 OR NOT(r=ANY(private.retention_core_relations())) THEN RAISE EXCEPTION 'RETENTION_MUTATION_INVALID' USING ERRCODE='42501';END IF;
 IF r='private.dispatch_match_facts_v1' THEN
  -- The existing publication/GC barrier protects an unfinished as-of audience.
  -- Only this old calendar copy waits; every independent fixed-patch row can progress.
  IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:dispatch-fact-gc:v1',0))
   OR EXISTS(SELECT 1 FROM private.dispatch_publications_v1 WHERE audience_completed_at IS NULL AND stopped_at IS NULL)
   THEN RETURN false;END IF;
 END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE ctid=$3 AND(%s) FOR UPDATE',r::regclass,private.retention_core_scope(r))
  INTO actual USING j.agreement_id,j.source_scope,row_tid;
 IF actual IS NULL OR actual IS DISTINCT FROM before_row THEN RETURN false;END IF;
 p:=private.retention_core_patch(r,actual);IF p IS NULL THEN RETURN false;END IF;
 op:=p->>'operation';after_row:=CASE WHEN op='UPDATE' THEN actual||(p->'patch') END;
 UPDATE private.retention_jobs SET mutation_certificate=jsonb_build_object('backendPid',pg_backend_pid(),'transactionId',txid_current()::text,
  'relationOid',r::regclass::oid::text,'operation',op,'beforeSha256',encode(extensions.digest(actual::text,'sha256'),'hex'),
  'afterSha256',CASE WHEN after_row IS NOT NULL THEN encode(extensions.digest(after_row::text,'sha256'),'hex') END) WHERE id=j.id;
 IF op='DELETE' THEN
  EXECUTE format('DELETE FROM %s t WHERE ctid=$3 AND(%s) AND to_jsonb(t)=$4',r::regclass,private.retention_core_scope(r))
   USING j.agreement_id,j.source_scope,row_tid,actual;
 ELSE
  SELECT string_agg(format('%1$I=x.%1$I',key),',' ORDER BY key) INTO assignment FROM jsonb_object_keys(p->'patch') k(key);
  EXECUTE format('UPDATE %s t SET %s FROM jsonb_populate_record(NULL::%s,$5) x WHERE t.ctid=$3 AND(%s) AND to_jsonb(t)=$4',
   r::regclass,assignment,r::regclass,private.retention_core_scope(r))
   USING j.agreement_id,j.source_scope,row_tid,actual,after_row;
 END IF;
 GET DIAGNOSTICS changed=ROW_COUNT;
 UPDATE private.retention_jobs SET mutation_certificate=NULL WHERE id=j.id;
 RETURN changed=1;
END $function$;

CREATE OR REPLACE FUNCTION private.claim_core_retention_job(p_account_id uuid DEFAULT NULL::uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;c record;v jsonb;j private.retention_jobs;token uuid;moment timestamptz;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 b:=private.retention_core_binding();IF b IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');END IF;
 FOR c IN SELECT a.id,a.requester_account_id,x.completed_at,coalesce(j0.next_attempt_at,'-infinity'::timestamptz) retry_at
  FROM public.agreements a JOIN public.agreement_execution x ON x.agreement_id=a.id
  LEFT JOIN private.retention_jobs j0 ON j0.dataset='AGREEMENT_CORE' AND j0.agreement_id=a.id AND j0.account_id=a.requester_account_id
  WHERE a.status='COMPLETED' AND x.state='COMPLETED' AND x.agreement_version=a.current_version
   AND x.completed_at IS NOT NULL AND isfinite(x.completed_at)
   -- Indexed broad prefilter only; the candidate's UTC calendar anniversary
   -- decides eligibility, including a February29 anniversary on February28.
   AND x.completed_at<=statement_timestamp()-interval '1095 days'
   AND(p_account_id IS NULL OR p_account_id IN(a.requester_account_id,a.worker_account_id))
   AND(j0.id IS NULL OR(j0.status<>'SUCCEEDED' AND coalesce(j0.next_attempt_at,'-infinity'::timestamptz)<=clock_timestamp()
    AND(j0.status<>'CLAIMED' OR j0.lease_until<=clock_timestamp())))
  ORDER BY retry_at,x.completed_at,a.id
 LOOP
  -- No fixed prefix before locks: held/closed-in-progress subjects cannot
  -- indefinitely hide a later independent due Agreement.
  IF NOT private.retention_core_lock(c.id) THEN CONTINUE;END IF;
  v:=private.retention_core_candidate(c.id);
  IF v IS NULL OR v->'due' IS DISTINCT FROM 'true'::jsonb OR private.retention_core_blocker(v) IS NOT NULL THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE' AND agreement_id=c.id
   AND account_id=c.requester_account_id FOR UPDATE;
  moment:=clock_timestamp();
  IF FOUND AND(j.status='SUCCEEDED' OR j.next_attempt_at>moment OR(j.status='CLAIMED' AND j.lease_until>moment)) THEN CONTINUE;END IF;
  token:=gen_random_uuid();
  IF j.id IS NULL THEN
   INSERT INTO private.retention_jobs(account_id,agreement_id,dataset,phase,status,attempt_id,attempt_number,lease_until,
    policy_id,policy_sha256,source_sha256,source_scope,due_at)
   VALUES(c.requester_account_id,c.id,'AGREEMENT_CORE','RETENTION_END','CLAIMED',token,1,moment+interval '120 seconds',
    (b->>'policyId')::uuid,b->>'sha256',v->>'sha256',v,(v->>'dueAt')::timestamptz) RETURNING * INTO j;
  ELSE
   UPDATE private.retention_jobs SET status='CLAIMED',attempt_id=token,attempt_number=attempt_number+1,lease_until=moment+interval '120 seconds',
    policy_id=(b->>'policyId')::uuid,policy_sha256=b->>'sha256',source_sha256=v->>'sha256',source_scope=v,due_at=(v->>'dueAt')::timestamptz,
    next_attempt_at=NULL,last_code=NULL,result=NULL,mutation_certificate=NULL,updated_at=moment WHERE id=j.id RETURNING * INTO j;
  END IF;
  RETURN jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,
   'dataset',j.dataset,'phase',j.phase,'policyVersion',b->>'policyVersion');
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.execute_core_retention_job(p_job_id uuid,p_attempt_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;r text;t record;code text;changed integer:=0;remaining boolean:=false;more boolean;answer jsonb;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id AND dataset='AGREEMENT_CORE';
 IF NOT FOUND OR j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 IF NOT private.retention_core_lock(j.agreement_id) THEN
  RETURN jsonb_build_object('jobId',j.id,'dataset',j.dataset,'status','WAITING','code','PRODUCER_UNSETTLED','idempotentReplay',false);END IF;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 b:=private.retention_core_binding();v:=private.retention_core_candidate(j.agreement_id);
 code:=CASE WHEN j.status<>'CLAIMED' OR j.lease_until<=clock_timestamp() THEN 'LEASE_EXPIRED'
  WHEN b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 THEN 'POLICY_CHANGED'
  WHEN NOT coalesce(private.retention_ai_source_ready(),false) OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256
   OR v->'due' IS DISTINCT FROM 'true'::jsonb OR j.account_id::text IS DISTINCT FROM v->>'accountId' THEN 'SOURCE_CHANGED'
  ELSE private.retention_core_blocker(v) END;
 IF code IS NULL THEN
  FOREACH r IN ARRAY private.retention_core_relations() LOOP
   FOR t IN EXECUTE format('SELECT t.ctid row_tid,to_jsonb(t) document FROM %s t WHERE(%s) AND private.retention_core_patch($3,to_jsonb(t)) IS NOT NULL ORDER BY t.ctid LIMIT $4 FOR UPDATE SKIP LOCKED',
    r::regclass,private.retention_core_scope(r)) USING j.agreement_id,j.source_scope,r,100-changed LOOP
    IF private.retention_core_apply_row(j.id,r,t.row_tid,t.document) THEN changed:=changed+1;END IF;
   END LOOP;
   EXIT WHEN changed>=100;
  END LOOP;
  FOREACH r IN ARRAY private.retention_core_relations() LOOP
   EXECUTE format('SELECT EXISTS(SELECT 1 FROM %s t WHERE(%s) AND private.retention_core_patch($3,to_jsonb(t)) IS NOT NULL)',
    r::regclass,private.retention_core_scope(r)) INTO more USING j.agreement_id,j.source_scope,r;
   remaining:=remaining OR more;
  END LOOP;
  IF remaining THEN code:='ROWS_REMAIN';END IF;
 END IF;
 answer:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'phase',j.phase,
  'status',CASE WHEN code IS NULL THEN 'SUCCEEDED' WHEN code='ROWS_REMAIN' THEN 'WAITING' ELSE 'BLOCKED' END,
  'code',code,'rowsMinimized',changed,'receiptPreserved',true,'idempotentReplay',false);
 UPDATE private.retention_jobs SET status=answer->>'status',last_code=code,result=answer,mutation_certificate=NULL,
  next_attempt_at=CASE WHEN code IS NOT NULL THEN clock_timestamp()+interval '60 seconds' END,updated_at=clock_timestamp()
  WHERE id=j.id;
 RETURN answer;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_maintenance(p_batch integer DEFAULT 25)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE i integer;j jsonb;r jsonb;finished integer:=0;deferred integer:=0;
BEGIN
 FOR i IN 1..greatest(1,least(coalesce(p_batch,25),25)) LOOP
  j:=private.claim_core_retention_job();IF j->>'kind'<>'CLAIMED' THEN EXIT;END IF;
  r:=private.execute_core_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
  IF r->>'status'='SUCCEEDED' THEN finished:=finished+1;ELSE deferred:=deferred+1;END IF;
 END LOOP;
 RETURN jsonb_build_object('minimizedAgreements',finished,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_subject(r text,d jsonb)
RETURNS uuid LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE aid uuid;
BEGIN
 IF d IS NULL OR NOT(r=ANY(private.retention_core_relations())) THEN RETURN NULL;END IF;
 CASE r
 WHEN 'public.marketplace_responses' THEN
  SELECT id INTO aid FROM public.agreements WHERE selected_response_id=(d->>'id')::uuid;
 WHEN 'public.marketplace_response_versions','private.response_application_snapshots','private.response_submit_commands' THEN
  SELECT id INTO aid FROM public.agreements WHERE selected_response_id=(d->>'response_id')::uuid;
 WHEN 'private.agreement_location_points' THEN
  SELECT agreement_id INTO aid FROM private.agreement_location_commands
   WHERE actor_account_id=(d->>'actor_account_id')::uuid AND client_request_id=(d->>'client_request_id')::uuid;
 WHEN 'private.media_evidence_refs_v5' THEN
  IF d->>'source_kind'='AGREEMENT_VERSION' THEN aid:=(d->>'source_id')::uuid;END IF;
 WHEN 'private.dispatch_match_facts_v1' THEN
  IF d->>'source_kind'='10' THEN aid:=(d#>>'{payload,agreement_id}')::uuid;END IF;
 ELSE aid:=(d->>'agreement_id')::uuid;
 END CASE;
 RETURN aid;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_row_fence()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE r text:=TG_TABLE_SCHEMA||'.'||TG_TABLE_NAME;
 before_row jsonb:=CASE WHEN TG_OP<>'INSERT' THEN to_jsonb(OLD) END;
 after_row jsonb:=CASE WHEN TG_OP<>'DELETE' THEN to_jsonb(NEW) END;
 prior_id uuid;next_id uuid;
BEGIN
 IF TG_OP IN('UPDATE','DELETE') AND(
  private.retention_core_mutation_allowed(TG_RELID,TG_OP,before_row,after_row)
  OR(auth.role()='service_role' AND private.closure_redaction_allowed_v5(TG_RELID,TG_OP,before_row,after_row))) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;
 -- SQL NULL replaces an expired price, never a fictitious zero. Only the
 -- exact fixed-patch certificate can create that new terminal representation.
 IF TG_OP IN('INSERT','UPDATE') AND r IN('public.marketplace_responses','public.marketplace_response_versions')
 AND after_row->>'price_rsd' IS NULL THEN RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';END IF;
 prior_id:=private.retention_core_subject(r,before_row);next_id:=private.retention_core_subject(r,after_row);
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE'
  AND agreement_id IN(prior_id,next_id)) THEN RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';END IF;
 IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_core_document(aid uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
 -- This projection describes persisted minimization, never merely the passage
 -- of time or a queued job. Both terminal facts and the exact tombstone must
 -- exist. The second shape is the same tombstone after AF-D22's empty scope.
 SELECT jsonb_build_object('schemaVersion',1,'state','MINIMIZED','calendarYears',3,'calendarZone','UTC',
  'completedAt',x.completed_at,'coveredSlots',r.covered_slots)
 FROM public.agreements a JOIN public.agreement_execution x ON x.agreement_id=a.id AND x.agreement_version=a.current_version
 JOIN public.agreement_versions v ON v.agreement_id=a.id AND v.version=a.current_version
 JOIN public.marketplace_responses r ON r.id=a.selected_response_id AND r.worker_account_id=a.worker_account_id
 WHERE a.id=aid AND a.status='COMPLETED' AND x.state='COMPLETED' AND x.completed_at IS NOT NULL AND isfinite(x.completed_at)
 AND v.terms IN(
  '{"schemaVersion":1,"retentionState":"EXPIRED","adapterVersion":"R53_AGREEMENT_CORE_COMPLETED_V1"}'::jsonb,
  '{"schemaVersion":1,"retentionState":"EXPIRED","adapterVersion":"R53_AGREEMENT_CORE_COMPLETED_V1","scope_note":""}'::jsonb)
 AND EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE' AND agreement_id=a.id);
$function$;

CREATE OR REPLACE FUNCTION private.retention_core_read_projection(kind text,doc jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE aid uuid;retained jsonb;patch jsonb;
BEGIN
 IF doc IS NULL THEN RETURN NULL;END IF;
 CASE kind
 WHEN 'AGREEMENT' THEN aid:=(doc->>'id')::uuid;
 WHEN 'APPLICATION' THEN aid:=(doc->>'agreementId')::uuid;
 WHEN 'APPLICATION_COMMAND' THEN
  SELECT id INTO aid FROM public.agreements WHERE selected_response_id=(doc->>'id')::uuid
   AND need_id=(doc->>'need_id')::uuid AND worker_account_id=(doc->>'worker_account_id')::uuid;
 ELSE RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';
 END CASE;
 IF aid IS NULL THEN RETURN doc;END IF;
 retained:=private.retention_core_document(aid);IF retained IS NULL THEN RETURN doc;END IF;
 IF kind='AGREEMENT' THEN
  -- Keep canonical needId/applicationId receipt identity for the existing grouped page.
  -- The client hides links to expired content while retaining the group key.
  patch:=jsonb_build_object('title','Završen Dogovor','terms',NULL,'requiredSlots',NULL,'startsAt',NULL,
   'approximateArea',NULL,'approximateCity',NULL,
   'problemOpened',false,'requesterDeadlineAt',NULL,'myPhoneShared',false,'theirPhone',NULL,'pendingChange',NULL,'ratingDue',false);
 ELSIF kind='APPLICATION' THEN
  patch:=jsonb_build_object('title','Završena saradnja','description',NULL,'scopeNote','','approximateArea',NULL,'approximateCity',NULL,
   'priceRsd',NULL,'applicationPriceBasis',NULL,'applicationPriceMode',NULL,'priceMode',NULL,'priceBasis',NULL,
   'requiredSlots',NULL,'startsAt',NULL,'endsAt',NULL,'scheduleKind',NULL,'executionLocationMode',NULL,'taskTimezone',NULL,'executionScope',NULL,
   'requiresStaleReview',false,'attentionRequired',false,'canWithdraw',false,'priceReviewRequired',false,'calendarConflict',false);
 ELSE
  patch:=jsonb_build_object('price_rsd',NULL,'price_basis',NULL,'scope_note','','proposed_start_at',NULL,'proposed_end_at',NULL,
   'execution_scope',NULL,'agreement_id',aid);
 END IF;
 RETURN doc||patch||jsonb_build_object('coreRetention',retained);
END $function$;
