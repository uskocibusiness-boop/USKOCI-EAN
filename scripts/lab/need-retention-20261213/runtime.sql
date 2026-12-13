-- Source only. The existing policy and exact-source attestations remain the
-- authorizers. There is no fixture clock, caller-supplied period or auto-enable.
CREATE OR REPLACE FUNCTION private.retention_need_terminal_clock()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.retention_terminal_at IS NOT NULL OR NEW.retention_terminal_clock_source IS NOT NULL
  OR NEW.retention_location_erased_at IS NOT NULL OR NEW.retention_content_erased_at IS NOT NULL
  THEN RAISE EXCEPTION 'RETENTION_CLOCK_SERVER_OWNED' USING ERRCODE='42501';END IF;
  RETURN NEW;
 END IF;
 IF private.retention_need_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),to_jsonb(NEW)) THEN RETURN NEW;END IF;
 IF NEW.retention_terminal_at IS DISTINCT FROM OLD.retention_terminal_at
 OR NEW.retention_terminal_clock_source IS DISTINCT FROM OLD.retention_terminal_clock_source
 OR NEW.retention_location_erased_at IS DISTINCT FROM OLD.retention_location_erased_at
 OR NEW.retention_content_erased_at IS DISTINCT FROM OLD.retention_content_erased_at
 THEN RAISE EXCEPTION 'RETENTION_CLOCK_SERVER_OWNED' USING ERRCODE='42501';END IF;
 IF NEW.status IN ('CANCELLED','EXPIRED') AND OLD.status IS DISTINCT FROM NEW.status THEN
  -- The preceding canonical lifecycle guard admits exactly one irreversible
  -- transition. No generic updated_at, task start/end or client date is used.
  NEW.retention_terminal_at:=clock_timestamp();
  NEW.retention_terminal_clock_source:='TRANSITION';
 END IF;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_need_binding()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE b jsonb; m jsonb;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 SELECT retention_execution->'needTerminal' INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF jsonb_typeof(m) IS DISTINCT FROM 'object'
 OR m-ARRAY['schemaVersion','adapterVersion','dataset','dataClass','action','trigger','retentionSeconds','preciseLocationAction','subject']<>'{}'::jsonb
 OR NOT(m ?& ARRAY['schemaVersion','adapterVersion','dataset','dataClass','action','trigger','retentionSeconds','preciseLocationAction','subject'])
 OR m->'schemaVersion' IS DISTINCT FROM '1'::jsonb
 OR m->>'adapterVersion' IS DISTINCT FROM 'O10_NEED_TERMINAL_UNAGREED_V1'
 OR m->>'dataset' IS DISTINCT FROM 'NEED_TERMINAL_UNAGREED'
 OR m->>'dataClass' IS DISTINCT FROM 'NEED_PUBLIC'
 OR m->>'action' IS DISTINCT FROM 'DELETE'
 OR m->>'trigger' IS DISTINCT FROM 'SERVER_TERMINAL_TRANSITION'
 OR m->'retentionSeconds' IS DISTINCT FROM '2592000'::jsonb
 OR m->>'preciseLocationAction' IS DISTINCT FROM 'PURPOSE_END'
 OR m->>'subject' IS DISTINCT FROM 'NEVER_AGREED'
 OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes WHERE code='NEED_PUBLIC' AND active AND required)
 THEN RETURN NULL;END IF;
 RETURN b||jsonb_build_object('retentionSeconds',2592000,'dataset','NEED_TERMINAL_UNAGREED');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_need_candidate(p_need_id uuid,p_at timestamptz DEFAULT clock_timestamp())
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE n public.needs; phase text; due timestamptz; material jsonb;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=p_need_id;
 IF NOT FOUND OR n.status NOT IN ('CANCELLED','EXPIRED') OR n.retention_terminal_at IS NULL
 OR EXISTS(SELECT 1 FROM public.agreements WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM public.need_selections WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.selection_commands WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.connection_activations WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.group_conversations_v5 WHERE need_id=n.id)
 OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE need_id=n.id)
 THEN RETURN NULL;END IF;
 phase:=CASE WHEN n.retention_location_erased_at IS NULL AND p_at<n.retention_terminal_at+interval '2592000 seconds'
   THEN 'PURPOSE_END' ELSE 'RETENTION_END' END;
 due:=CASE WHEN phase='PURPOSE_END' THEN n.retention_terminal_at ELSE n.retention_terminal_at+interval '2592000 seconds' END;
 material:=jsonb_build_object('schema','O10_NEED_TERMINAL_UNAGREED_V1','needId',n.id,
  'accountId',n.requester_account_id,'status',n.status,'revision',n.revision,
  'terminalAt',n.retention_terminal_at,'terminalClockSource',n.retention_terminal_clock_source,
  'locationErasedAt',n.retention_location_erased_at,'contentErasedAt',n.retention_content_erased_at);
 RETURN jsonb_build_object('needId',n.id,'accountId',n.requester_account_id,'phase',phase,
  'terminalAt',n.retention_terminal_at,'dueAt',due,'due',due<=p_at,
  'sha256',encode(extensions.digest(material::text,'sha256'),'hex'));
END $function$;

CREATE OR REPLACE FUNCTION private.retention_need_mutation_allowed(rel oid,op text,before_row jsonb,after_row jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE c jsonb;
BEGIN
 -- Only the private executor can mint the certificate, inside its current
 -- locked transaction. GUCs, caller relation names and caller patches are not
 -- mutation authority. The certificate contains only this exact row's hash.
 SELECT mutation_certificate INTO c FROM private.retention_jobs
 WHERE dataset='NEED_TERMINAL_UNAGREED' AND status='CLAIMED'
 AND mutation_certificate->>'backendPid'=pg_backend_pid()::text
 AND mutation_certificate->>'transactionId'=txid_current()::text
 AND mutation_certificate->>'relationOid'=rel::text
 AND mutation_certificate->>'operation'=op
 AND mutation_certificate->>'beforeSha256'=encode(extensions.digest(before_row::text,'sha256'),'hex');
 IF NOT FOUND OR c IS NULL THEN RETURN false;END IF;
 IF op='DELETE' THEN RETURN after_row IS NULL AND c->'afterSha256'='null'::jsonb;END IF;
 RETURN op='UPDATE' AND after_row IS NOT NULL
  AND encode(extensions.digest((CASE WHEN rel='public.needs'::regclass THEN after_row-'approx_geog' ELSE after_row END)::text,'sha256'),'hex')=c->>'afterSha256';
END $function$;

CREATE OR REPLACE FUNCTION private.retention_need_conversations(p_need_id uuid)
RETURNS TABLE(id uuid,account_id uuid,exclusive boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT c.id,c.account_id,
  c.account_id=n.requester_account_id AND c.purpose='NEED_INTAKE'
  AND (c.bound_need_id IS NULL OR c.bound_need_id=n.id)
  AND NOT EXISTS(SELECT 1 FROM private.need_draft_save_commands d WHERE d.conversation_id=c.id AND d.need_id<>n.id)
  AND NOT EXISTS(SELECT 1 FROM public.ai_structured_facts f WHERE f.conversation_id=c.id AND f.subject_need_id IS NOT NULL AND f.subject_need_id<>n.id)
  AND NOT EXISTS(SELECT 1 FROM private.ai_task_review_commands x JOIN private.ai_task_reviews r ON r.id=x.review_id
    WHERE r.conversation_id=c.id AND x.need_id<>n.id)
  AND NOT EXISTS(SELECT 1 FROM private.worker_ai_sessions WHERE conversation_id=c.id)
  AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns WHERE conversation_id=c.id)
  AND NOT EXISTS(SELECT 1 FROM private.worker_ai_reviews WHERE conversation_id=c.id)
 FROM public.needs n JOIN public.ai_conversations c ON c.bound_need_id=n.id
  OR EXISTS(SELECT 1 FROM private.need_draft_save_commands d WHERE d.conversation_id=c.id AND d.need_id=n.id)
  OR EXISTS(SELECT 1 FROM public.ai_structured_facts f WHERE f.conversation_id=c.id AND f.subject_need_id=n.id)
 WHERE n.id=p_need_id;
$function$;

CREATE OR REPLACE FUNCTION rls_private.retention_need_source_visible(cid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT NOT EXISTS(SELECT 1 FROM private.retention_jobs j
  WHERE j.dataset='NEED_TERMINAL_UNAGREED' AND j.account_id=auth.uid()
   AND cid=ANY(private.retention_need_ids(j.source_scope,'conversations')));
$function$;















CREATE OR REPLACE FUNCTION private.retention_need_account_held(p_account_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.retention_holds WHERE account_id=p_account_id AND active AND conversation_id IS NULL);
$function$;

CREATE OR REPLACE FUNCTION private.retention_need_conversation_held(p_account_id uuid,p_conversation_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.retention_holds WHERE account_id=p_account_id AND active
  AND (conversation_id IS NULL OR conversation_id=p_conversation_id));
$function$;

CREATE OR REPLACE FUNCTION private.retention_need_apply_row(jid uuid,r text,row_tid tid,before_row jsonb,action jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE j private.retention_jobs;rel regclass;op text:=action->>'operation';p jsonb:=action->'patch';assignment text;after_row jsonb;changed integer;
BEGIN
 SELECT * INTO j FROM private.retention_jobs WHERE id=jid FOR UPDATE;
 IF NOT FOUND OR j.dataset<>'NEED_TERMINAL_UNAGREED' OR j.status<>'CLAIMED'
 OR NOT(r=ANY(private.retention_need_relations())) OR op NOT IN('UPDATE','DELETE') OR jsonb_typeof(p)<>'object'
 THEN RAISE EXCEPTION 'RETENTION_MUTATION_INVALID' USING ERRCODE='42501';END IF;
 rel:=r::regclass;
 after_row:=CASE WHEN op='UPDATE' THEN before_row||p END;
 UPDATE private.retention_jobs SET mutation_certificate=jsonb_build_object('backendPid',pg_backend_pid(),
  'transactionId',txid_current()::text,'relationOid',rel::oid::text,'operation',op,
  'beforeSha256',encode(extensions.digest(before_row::text,'sha256'),'hex'),
  'afterSha256',CASE WHEN op='UPDATE' THEN encode(extensions.digest((CASE WHEN r='public.needs' THEN after_row-'approx_geog' ELSE after_row END)::text,'sha256'),'hex') END)
  WHERE id=j.id;
 BEGIN
  IF op='DELETE' THEN
   EXECUTE format('DELETE FROM %s t WHERE ctid=$1 AND to_jsonb(t)=$2',rel) USING row_tid,before_row;
  ELSE
   SELECT string_agg(format('%1$I=x.%1$I',key),',' ORDER BY key) INTO assignment FROM jsonb_object_keys(p) x(key);
   IF assignment IS NULL THEN RAISE EXCEPTION 'RETENTION_EMPTY_PATCH';END IF;
   EXECUTE format('UPDATE %s t SET %s FROM jsonb_populate_record(NULL::%s,$3) x WHERE t.ctid=$1 AND to_jsonb(t)=$2',rel,assignment,rel)
    USING row_tid,before_row,after_row;
  END IF;
  GET DIAGNOSTICS changed=ROW_COUNT;
 EXCEPTION WHEN foreign_key_violation THEN
  -- Keep the exact source while a genuine shared/held dependency still owns
  -- it. Other unrelated rows in this job can finish; no global bypass exists.
  changed:=0;
 END;
 UPDATE private.retention_jobs SET mutation_certificate=NULL WHERE id=j.id;
 RETURN changed=1;
END $function$;

CREATE OR REPLACE FUNCTION private.claim_need_retention_job(p_account_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE b jsonb;n public.needs;j private.retention_jobs;v jsonb;now_at timestamptz;token uuid;old_row jsonb;old_tid tid;
BEGIN
 b:=private.retention_need_binding();IF b IS NULL THEN RETURN jsonb_build_object('kind','NONE');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NONE');END IF;
 FOR n IN SELECT n0.* FROM public.needs n0 LEFT JOIN private.retention_jobs j0 ON j0.need_id=n0.id
  WHERE n0.status IN('CANCELLED','EXPIRED') AND (p_account_id IS NULL OR n0.requester_account_id=p_account_id)
  AND NOT private.closure_account_restricted(n0.requester_account_id)
  AND NOT EXISTS(SELECT 1 FROM public.agreements WHERE need_id=n0.id)
  AND NOT EXISTS(SELECT 1 FROM public.need_selections WHERE need_id=n0.id)
  AND NOT EXISTS(SELECT 1 FROM private.selection_commands WHERE need_id=n0.id)
  AND NOT EXISTS(SELECT 1 FROM private.connection_activations WHERE need_id=n0.id)
  AND NOT EXISTS(SELECT 1 FROM private.group_conversations_v5 WHERE need_id=n0.id)
  AND NOT EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE need_id=n0.id)
  AND (j0.id IS NULL OR (j0.status<>'SUCCEEDED' AND coalesce(j0.next_attempt_at,'-infinity'::timestamptz)<=clock_timestamp()
   AND (j0.status<>'CLAIMED' OR j0.lease_until<=clock_timestamp())))
  ORDER BY coalesce(j0.next_attempt_at,n0.retention_terminal_at,n0.created_at),n0.id LIMIT 100 LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(n.requester_account_id))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||n.requester_account_id::text,0)) THEN CONTINUE;END IF;
  SELECT n0.* INTO n FROM public.needs n0 WHERE n0.id=n.id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR n.status NOT IN('CANCELLED','EXPIRED') OR private.closure_account_restricted(n.requester_account_id)
   OR EXISTS(SELECT 1 FROM public.agreements WHERE need_id=n.id)
   OR EXISTS(SELECT 1 FROM public.need_selections WHERE need_id=n.id)
   OR EXISTS(SELECT 1 FROM private.selection_commands WHERE need_id=n.id)
   OR EXISTS(SELECT 1 FROM private.connection_activations WHERE need_id=n.id)
   OR EXISTS(SELECT 1 FROM private.group_conversations_v5 WHERE need_id=n.id)
   OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE need_id=n.id)
  THEN CONTINUE;END IF;
  now_at:=clock_timestamp();SELECT * INTO j FROM private.retention_jobs WHERE need_id=n.id FOR UPDATE;
  IF FOUND AND (j.status='SUCCEEDED' OR j.next_attempt_at>now_at OR (j.status='CLAIMED' AND j.lease_until>now_at)) THEN CONTINUE;END IF;
  v:=private.retention_need_candidate(n.id);
  IF n.retention_terminal_at IS NOT NULL AND (v IS NULL OR v->'due'<>'true'::jsonb) THEN CONTINUE;END IF;
  token:=gen_random_uuid();
  INSERT INTO private.retention_jobs(account_id,conversation_id,need_id,dataset,phase,status,attempt_id,attempt_number,lease_until,
   policy_id,policy_sha256,source_sha256,source_scope,due_at)
  VALUES(n.requester_account_id,NULL,n.id,'NEED_TERMINAL_UNAGREED',coalesce(v->>'phase','PURPOSE_END'),'CLAIMED',token,1,now_at+interval '120 seconds',
   (b->>'policyId')::uuid,b->>'sha256',coalesce(v->>'sha256',encode(extensions.digest(to_jsonb(n)::text,'sha256'),'hex')),
   private.retention_need_scope_snapshot(n.id,coalesce(j.source_scope,'{}'::jsonb)),coalesce((v->>'dueAt')::timestamptz,now_at))
  ON CONFLICT(need_id) DO UPDATE SET phase=excluded.phase,status='CLAIMED',attempt_id=excluded.attempt_id,
   attempt_number=retention_jobs.attempt_number+1,lease_until=excluded.lease_until,policy_id=excluded.policy_id,
   policy_sha256=excluded.policy_sha256,source_sha256=excluded.source_sha256,source_scope=excluded.source_scope,due_at=excluded.due_at,
   next_attempt_at=NULL,last_code=NULL,result=NULL,mutation_certificate=NULL,updated_at=now_at RETURNING * INTO j;
  IF n.retention_terminal_at IS NULL THEN
   -- Legacy terminal data has no trustworthy historical transition clock.
   -- Record the first actual server observation, label it honestly, clear
   -- precise location now, and conservatively start its30d period here.
   SELECT ctid,to_jsonb(n0) INTO old_tid,old_row FROM public.needs n0 WHERE id=n.id;
   PERFORM private.retention_need_apply_row(j.id,'public.needs',old_tid,old_row,
    jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('retention_terminal_at',now_at,'retention_terminal_clock_source','OBSERVED_TERMINAL')));
   v:=private.retention_need_candidate(n.id);
   IF v IS NULL THEN RAISE EXCEPTION 'RETENTION_TERMINAL_OBSERVATION_FAILED';END IF;
   UPDATE private.retention_jobs SET source_sha256=v->>'sha256',due_at=(v->>'dueAt')::timestamptz WHERE id=j.id RETURNING * INTO j;
  END IF;
  RETURN jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,
   'dataset',j.dataset,'phase',j.phase,'policyVersion',b->>'policyVersion');
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.execute_need_retention_job(p_job_id uuid,p_attempt_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;n public.needs;account uuid;r text;item record;action jsonb;
 changed integer:=0;blocked text[]:='{}';row_blockers text[];code text;pending boolean:=false;remaining boolean:=false;v_result jsonb;own uuid;
 old_row jsonb;old_tid tid;new_clock timestamptz;location_remaining boolean:=false;row_accounts uuid[];
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT account_id INTO account FROM private.retention_jobs WHERE id=p_job_id;
 IF account IS NULL THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(account));
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF j.dataset<>'NEED_TERMINAL_UNAGREED' OR j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 SELECT * INTO n FROM public.needs WHERE id=j.need_id FOR UPDATE;
 b:=private.retention_need_binding();v:=private.retention_need_candidate(j.need_id);
 code:=CASE WHEN j.lease_until<=clock_timestamp() THEN 'LEASE_EXPIRED'
  WHEN b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 THEN 'POLICY_CHANGED'
  WHEN NOT coalesce(private.retention_ai_source_ready(),false) OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256
   OR v->>'phase' IS DISTINCT FROM j.phase OR v->'due'<>'true'::jsonb OR private.closure_account_restricted(account) THEN 'SOURCE_CHANGED'
  WHEN private.retention_need_account_held(account) THEN 'HELD' END;
 IF code IS NOT NULL THEN
  v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'phase',j.phase,'status','BLOCKED','code',code,'rowsChanged',0,'idempotentReplay',false);
  UPDATE private.retention_jobs SET status='BLOCKED',last_code=code,result=v_result,next_attempt_at=clock_timestamp()+interval '60 seconds' WHERE id=j.id;
  RETURN v_result;
 END IF;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 j.source_scope:=private.retention_need_scope_snapshot(n.id,j.source_scope);
 UPDATE private.retention_jobs SET source_scope=j.source_scope WHERE id=j.id;
 -- Each bounded batch makes durable progress. Holds/shared sources skip only
 -- their precise rows; there is no lifetime attempt cap for this dataset.
 FOREACH r IN ARRAY private.retention_need_relations() LOOP
  -- Reuse M02's publication/GC fence only for its exact task-owned history.
  -- A busy snapshot defers these facts; independent rows still make progress.
  IF r='private.dispatch_match_facts_v1' AND j.phase='RETENTION_END'
   AND NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:dispatch-fact-gc:v1',0)) THEN
   blocked:=array_append(blocked,'PRODUCER_UNSETTLED');CONTINUE;END IF;
  FOR item IN EXECUTE format('SELECT t.ctid AS row_tid,to_jsonb(t) AS document FROM %s t WHERE (%s) AND private.retention_need_patch($3,to_jsonb(t),$4) IS NOT NULL AND ($3=''public.needs'' OR private.retention_need_row_blocker($5,$3,to_jsonb(t)) IS NULL) ORDER BY t.ctid LIMIT 100 FOR UPDATE OF t SKIP LOCKED',r::regclass,private.retention_need_scope(r))
   USING j.need_id,j.source_scope,r,j.phase,j LOOP
   own:=nullif(coalesce(item.document->>'account_id',item.document->>'worker_account_id',item.document->>'asker_account_id',
    item.document->>'answered_by_account_id',item.document->>'actor_account_id',item.document->>'recipient_user_id',item.document->>'owner_account_id'),'')::uuid;
   IF r='public.notification_push_attempts' THEN
    SELECT recipient_user_id INTO own FROM public.notification_deliveries WHERE id=(item.document->>'delivery_id')::uuid;
   ELSIF r='public.marketplace_response_versions' THEN
    SELECT worker_account_id INTO own FROM public.marketplace_responses WHERE id=(item.document->>'response_id')::uuid;
   END IF;
   row_accounts:=array_remove(ARRAY[own,CASE WHEN r='private.dispatch_match_facts_v1'
    THEN nullif(item.document->>'peer_account_id','')::uuid END],NULL::uuid);
   code:=NULL;
   FOREACH own IN ARRAY row_accounts LOOP
    IF own<>account AND (NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(own))
     OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||own::text,0))) THEN
     code:='HELD';blocked:=array_append(blocked,code);EXIT;END IF;
   END LOOP;
   IF code IS NOT NULL THEN CONTINUE;END IF;
   code:=private.retention_need_row_blocker(j,r,item.document);
   IF r='public.needs' AND j.phase='RETENTION_END' AND code='SHARED_REFERENCE'
    AND item.document->'retention_content_erased_at'='null'::jsonb
    AND NOT EXISTS(SELECT 1 FROM public.need_sensitive WHERE need_id=j.need_id AND resolved_location IS NOT NULL) THEN
    -- Only the opaque FK parent stays for a scoped retained dependency. Its
    -- unrelated ordinary public content does not acquire that longer purpose.
    action:=jsonb_build_object('operation','UPDATE','patch',jsonb_build_object(
     'title','Podaci zadatka uklonjeni','description','Podaci su uklonjeni po isteku roka čuvanja.','category','OBRISANO','category_id',null,
     'approximate_city','','approximate_area','','approximate_lat',null,'approximate_lng',null,
     'starts_at',null,'ends_at',null,'required_skills','[]'::jsonb,'required_tools','[]'::jsonb,
     'required_vehicles','[]'::jsonb,'required_licenses','[]'::jsonb,'public_photo_paths','[]'::jsonb,
     'requester_price_rsd',null,'urgent',false,'urgent_activated_at',null,'urgent_expires_at',null,
     'urgent_policy_version',null,'remaining_search_close_reason',null,'retention_content_erased_at',clock_timestamp()));
    IF private.retention_need_apply_row(j.id,r,item.row_tid,item.document,action) THEN changed:=changed+1;END IF;
   END IF;
   IF code IS NOT NULL THEN blocked:=array_append(blocked,code);CONTINUE;END IF;
   action:=private.retention_need_patch(r,item.document,j.phase);
   IF private.retention_need_apply_row(j.id,r,item.row_tid,item.document,action) THEN changed:=changed+1;
   ELSE blocked:=array_append(blocked,'SHARED_REFERENCE');END IF;
  END LOOP;
 END LOOP;
 -- The marker is authoritative only after every admitted private-location
 -- carrier is empty/redacted. Shared/held sources are reported, not guessed.
 IF EXISTS(SELECT 1 FROM public.needs WHERE id=j.need_id) THEN
  FOREACH r IN ARRAY private.retention_need_relations() LOOP
   EXECUTE format('SELECT coalesce(bool_or(private.retention_need_patch($3,to_jsonb(t),''PURPOSE_END'') IS NOT NULL),false),array_agg(DISTINCT private.retention_need_row_blocker($4,$3,to_jsonb(t))) FILTER(WHERE private.retention_need_patch($3,to_jsonb(t),$5) IS NOT NULL) FROM %s t WHERE (%s)',r::regclass,private.retention_need_scope(r))
    INTO pending,row_blockers USING j.need_id,j.source_scope,r,j,j.phase;
   location_remaining:=location_remaining OR pending;
   blocked:=blocked||coalesce(row_blockers,'{}'::text[]);
  END LOOP;
  IF NOT location_remaining THEN
   SELECT ctid,to_jsonb(n0) INTO old_tid,old_row FROM public.needs n0 WHERE id=j.need_id;
   IF old_row->'retention_location_erased_at'='null'::jsonb THEN
    new_clock:=clock_timestamp();
    PERFORM private.retention_need_apply_row(j.id,'public.needs',old_tid,old_row,
     jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('retention_location_erased_at',new_clock)));
   END IF;
  END IF;
  v:=private.retention_need_candidate(j.need_id);
  UPDATE private.retention_jobs SET source_sha256=v->>'sha256' WHERE id=j.id RETURNING * INTO j;
 END IF;
 IF j.phase='RETENTION_END' AND EXISTS(SELECT 1 FROM public.needs WHERE id=j.need_id) THEN
  INSERT INTO private.retention_storage_actions(job_id,account_id,asset_id,bucket,object_path)
  SELECT j.id,account,m.id,'profile-media',m.storage_path FROM private.owned_media_assets m
  WHERE m.conversation_id=ANY(private.retention_need_ids(j.source_scope,'conversations'))
   AND m.account_id=account AND m.scope='TASK' AND m.storage_path IS NOT NULL
   AND m.dispatch_state<>'DISPATCHING' AND m.state<>'PROCESSING'
   AND private.retention_need_media_exclusive(j.need_id,m.id)
   AND NOT private.closure_erasure_media_protected_v5(account,m.storage_path)
  ON CONFLICT(job_id,bucket,object_path) DO NOTHING;
 END IF;
 SELECT EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND state<>'VERIFIED') INTO pending;
 remaining:=EXISTS(SELECT 1 FROM public.needs WHERE id=j.need_id);
 code:=CASE WHEN pending THEN 'STORAGE_PENDING' WHEN 'HELD'=ANY(blocked) THEN 'HELD'
  WHEN 'PRODUCER_UNSETTLED'=ANY(blocked) THEN 'PRODUCER_UNSETTLED' WHEN 'SHARED_REFERENCE'=ANY(blocked) THEN 'SHARED_REFERENCE' END;
 v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'phase',j.phase,
  'status',CASE WHEN NOT remaining THEN 'SUCCEEDED' ELSE 'WAITING' END,'code',code,'rowsChanged',changed,
  'locationErased',NOT location_remaining,'deletedNeed',NOT remaining,'storagePending',pending,'idempotentReplay',false);
 UPDATE private.retention_jobs SET status=CASE WHEN NOT remaining THEN 'SUCCEEDED' ELSE 'WAITING' END,
  last_code=code,result=v_result,mutation_certificate=NULL,
  next_attempt_at=CASE WHEN NOT remaining THEN NULL WHEN j.phase='PURPOSE_END' AND NOT location_remaining
   THEN greatest(clock_timestamp(),n.retention_terminal_at+interval '2592000 seconds') ELSE clock_timestamp()+interval '60 seconds' END,
  updated_at=clock_timestamp() WHERE id=j.id;
 RETURN v_result;
END $function$;
