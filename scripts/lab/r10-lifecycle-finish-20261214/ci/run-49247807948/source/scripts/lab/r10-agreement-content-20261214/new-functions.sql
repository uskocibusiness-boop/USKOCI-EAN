CREATE OR REPLACE FUNCTION private.retention_agreement_binding()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;m jsonb;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 SELECT retention_execution->'agreementMessages' INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF m IS DISTINCT FROM '{"schemaVersion":1,"adapterVersion":"R53_AGREEMENT_MESSAGES_COMPLETED_V1","dataset":"AGREEMENT_MESSAGES","dataClass":"AGREEMENT_MESSAGES","action":"REDACT_CONTENT_AND_DELETE_MEDIA","trigger":"CANONICAL_COMPLETED_AGREEMENT","calendarYears":1,"calendarZone":"UTC"}'::jsonb
 OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes WHERE code='AGREEMENT_MESSAGES' AND active AND required)
 OR NOT EXISTS(SELECT 1 FROM private.retention_policy_rules WHERE policy_id=(b->>'policyId')::uuid AND data_class='AGREEMENT_MESSAGES')
 THEN RETURN NULL;END IF;
 RETURN (b-'retentionSeconds')||jsonb_build_object('dataset','AGREEMENT_MESSAGES','calendarYears',1,'calendarZone','UTC');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_candidate(p_agreement_id uuid,p_group_id uuid,p_account_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE a public.agreements;x public.agreement_execution;g private.group_conversations_v5;n public.needs;
 s jsonb;members jsonb;parties jsonb;finished timestamptz;due timestamptz;
BEGIN
 IF p_account_id IS NULL OR ((p_agreement_id IS NOT NULL)=(p_group_id IS NOT NULL)) THEN RETURN NULL;END IF;
 IF p_agreement_id IS NOT NULL THEN
  SELECT * INTO a FROM public.agreements WHERE id=p_agreement_id;
  IF NOT FOUND OR a.status<>'COMPLETED' OR p_account_id NOT IN(a.requester_account_id,a.worker_account_id) THEN RETURN NULL;END IF;
  SELECT * INTO x FROM public.agreement_execution WHERE agreement_id=a.id;
  IF NOT FOUND OR x.state<>'COMPLETED' OR x.agreement_version<>a.current_version OR x.completed_at IS NULL
   OR NOT isfinite(x.completed_at) OR x.completed_at>statement_timestamp() THEN RETURN NULL;END IF;
  finished:=x.completed_at;
  SELECT jsonb_agg(v ORDER BY v) INTO parties FROM (SELECT DISTINCT unnest(ARRAY[a.requester_account_id,a.worker_account_id]) v) q;
  s:=jsonb_build_object('kind','AGREEMENT','subjectId',a.id,'needId',a.need_id,'agreementVersion',a.current_version,
   'accountId',p_account_id,'completedAt',finished,'parties',parties);
 ELSE
  SELECT * INTO g FROM private.group_conversations_v5 WHERE id=p_group_id;IF NOT FOUND THEN RETURN NULL;END IF;
  SELECT * INTO n FROM public.needs WHERE id=g.need_id;
  IF NOT FOUND OR n.status NOT IN('COMPLETED','CANCELLED','EXPIRED','ARCHIVED') THEN RETURN NULL;END IF;
  IF p_account_id<>g.requester_account_id AND NOT EXISTS(SELECT 1 FROM private.group_memberships_v5 WHERE group_id=g.id AND account_id=p_account_id)
  THEN RETURN NULL;END IF;
  -- A shared group remains useful to every current or historical Agreement.
  -- One participant's completion never starts deletion for the others.
  IF NOT EXISTS(SELECT 1 FROM public.agreements WHERE need_id=g.need_id)
   OR EXISTS(SELECT 1 FROM public.agreements a0 LEFT JOIN public.agreement_execution x0 ON x0.agreement_id=a0.id
    WHERE a0.need_id=g.need_id AND (a0.status<>'COMPLETED' OR x0.agreement_id IS NULL OR x0.state<>'COMPLETED'
     OR x0.agreement_version<>a0.current_version OR x0.completed_at IS NULL OR NOT isfinite(x0.completed_at)
     OR x0.completed_at>statement_timestamp()))
   OR EXISTS(SELECT 1 FROM private.group_memberships_v5 m LEFT JOIN public.agreements a0 ON a0.id=m.agreement_id
    WHERE m.group_id=g.id AND (a0.id IS NULL OR a0.need_id<>g.need_id)) THEN RETURN NULL;END IF;
  SELECT max(x0.completed_at),jsonb_agg(jsonb_build_object('id',a0.id,'version',a0.current_version,'completedAt',x0.completed_at)
    ORDER BY a0.id) INTO finished,members
   FROM public.agreements a0 JOIN public.agreement_execution x0 ON x0.agreement_id=a0.id WHERE a0.need_id=g.need_id;
  SELECT jsonb_agg(v ORDER BY v) INTO parties FROM (
   SELECT g.requester_account_id v UNION SELECT requester_account_id FROM public.agreements WHERE need_id=g.need_id
   UNION SELECT worker_account_id FROM public.agreements WHERE need_id=g.need_id
   UNION SELECT account_id FROM private.group_memberships_v5 WHERE group_id=g.id) q;
  s:=jsonb_build_object('kind','GROUP','subjectId',g.id,'needId',g.need_id,'needStatus',n.status,
   'accountId',p_account_id,'completedAt',finished,'parties',parties,'agreements',members);
 END IF;
 -- Calendar arithmetic is explicit UTC, including leap-day anniversaries.
 due:=((finished AT TIME ZONE 'UTC')+interval '1 year') AT TIME ZONE 'UTC';
 RETURN s||jsonb_build_object('dueAt',due,'due',due<=statement_timestamp(),
  'sha256',encode(extensions.digest(s::text,'sha256'),'hex'));
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_lock(p_agreement_id uuid,p_group_id uuid,p_account_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE v jsonb;u uuid;v_agreement_id uuid;
BEGIN
 v:=private.retention_agreement_candidate(p_agreement_id,p_group_id,p_account_id);IF v IS NULL THEN RETURN false;END IF;
 -- Try locks make two owners of a shared group defer instead of forming a cycle.
 FOR u IN SELECT value::uuid FROM jsonb_array_elements_text(v->'parties') ORDER BY value LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(u))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||u::text,0)) THEN RETURN false;END IF;
 END LOOP;
 IF private.closure_account_restricted(p_account_id) OR EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING') THEN RETURN false;END IF;
 PERFORM 1 FROM public.needs WHERE id=(v->>'needId')::uuid FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN RETURN false;END IF;
 FOR v_agreement_id IN SELECT a.id FROM public.agreements a WHERE
  (p_agreement_id IS NOT NULL AND a.id=p_agreement_id) OR (p_group_id IS NOT NULL AND a.need_id=(v->>'needId')::uuid) ORDER BY a.id LOOP
  PERFORM 1 FROM public.agreements WHERE id=v_agreement_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
  PERFORM 1 FROM public.agreement_execution x WHERE x.agreement_id=v_agreement_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
 END LOOP;
 IF p_group_id IS NOT NULL THEN
  PERFORM 1 FROM private.group_conversations_v5 WHERE id=p_group_id FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN RETURN false;END IF;
 END IF;
 IF NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(p_account_id)) THEN RETURN false;END IF;
 RETURN private.retention_agreement_candidate(p_agreement_id,p_group_id,p_account_id) IS NOT NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_held(v jsonb)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 SELECT v IS NULL OR EXISTS(SELECT 1 FROM private.retention_holds h
  WHERE h.active AND h.conversation_id IS NULL AND h.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')));
$function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_assets(j private.retention_jobs)
RETURNS TABLE(relation_name text,asset_id uuid,bucket text,object_path text,document jsonb)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 SELECT 'private.agreement_photo_uploads_v5',m.id,'profile-media',m.storage_path,to_jsonb(m)
 FROM private.agreement_photo_uploads_v5 m WHERE j.dataset='AGREEMENT_MESSAGES' AND j.group_id IS NULL
  AND m.agreement_id=j.agreement_id AND m.account_id=j.account_id
 UNION ALL
 SELECT 'private.agreement_voice_uploads_v1',m.id,'agreement-voice',m.storage_path,to_jsonb(m)
 FROM private.agreement_voice_uploads_v1 m WHERE j.dataset='AGREEMENT_MESSAGES' AND j.group_id IS NULL
  AND m.agreement_id=j.agreement_id AND m.account_id=j.account_id
 UNION ALL
 SELECT 'private.group_media_uploads_v5',m.id,CASE m.kind WHEN 'PHOTO' THEN 'profile-media' ELSE 'agreement-voice' END,m.storage_path,to_jsonb(m)
 FROM private.group_media_uploads_v5 m WHERE j.dataset='AGREEMENT_MESSAGES' AND j.agreement_id IS NULL
  AND m.group_id=j.group_id AND m.account_id=j.account_id;
$function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_asset_blocker(j private.retention_jobs,r text,d jsonb,p_delete boolean DEFAULT false)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE a record;v jsonb;
BEGIN
 SELECT * INTO a FROM private.retention_agreement_assets(j) WHERE relation_name=r AND asset_id=(d->>'id')::uuid AND document=d;
 IF NOT FOUND THEN RETURN 'SHARED_REFERENCE';END IF;
 v:=private.retention_agreement_candidate(j.agreement_id,j.group_id,j.account_id);
 IF v IS NULL OR private.closure_account_restricted(j.account_id) OR EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING') THEN RETURN 'SOURCE_CHANGED';END IF;
 IF private.retention_agreement_held(v) THEN RETURN 'HELD';END IF;
 IF d->>'dispatch_state'='DISPATCHING' OR d->>'state'='PROCESSING' THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF EXISTS(SELECT 1 FROM private.media_evidence_refs_v5 WHERE asset_id=a.asset_id)
  OR EXISTS(SELECT 1 FROM private.media_evidence_gaps_v5 WHERE account_id=j.account_id)
  OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE account_id=j.account_id AND state='UNRESOLVED')
  OR (a.object_path IS NOT NULL AND private.closure_erasure_media_protected_v5(j.account_id,a.object_path))
  OR EXISTS(SELECT 1 FROM public.agreement_messages m WHERE a.asset_id=ANY(m.photo_asset_ids) OR m.voice_asset_id=a.asset_id)
  OR EXISTS(SELECT 1 FROM private.group_messages_v5 m WHERE m.media_asset_id=a.asset_id)
 THEN RETURN 'SHARED_REFERENCE';END IF;
 IF p_delete AND a.object_path IS NOT NULL AND (
  NOT EXISTS(SELECT 1 FROM private.retention_storage_actions s WHERE s.job_id=j.id AND s.asset_id=a.asset_id
   AND s.bucket=a.bucket AND s.object_path=a.object_path AND s.state='VERIFIED')
  OR EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path)) THEN RETURN 'STORAGE_PENDING';END IF;
 RETURN NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_mutation_allowed(rel oid,op text,before_row jsonb,after_row jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;
BEGIN
 IF NOT(rel IN('public.agreement_messages'::regclass,'private.group_messages_v5'::regclass,
  'private.agreement_photo_uploads_v5'::regclass,'private.agreement_voice_uploads_v1'::regclass,'private.group_media_uploads_v5'::regclass))
 THEN RETURN false;END IF;
 SELECT mutation_certificate INTO c FROM private.retention_jobs WHERE dataset='AGREEMENT_MESSAGES' AND status='CLAIMED'
  AND mutation_certificate->>'backendPid'=pg_backend_pid()::text AND mutation_certificate->>'transactionId'=txid_current()::text
  AND mutation_certificate->>'relationOid'=rel::text AND mutation_certificate->>'operation'=op
  AND mutation_certificate->>'beforeSha256'=encode(extensions.digest(before_row::text,'sha256'),'hex');
 IF NOT FOUND OR c IS NULL THEN RETURN false;END IF;
 RETURN CASE op WHEN 'DELETE' THEN after_row IS NULL AND c->'afterSha256'='null'::jsonb
  WHEN 'UPDATE' THEN after_row IS NOT NULL AND c->>'afterSha256'=encode(extensions.digest(after_row::text,'sha256'),'hex')
  ELSE false END;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_apply_row(jid uuid,rel regclass,row_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;before_row jsonb;after_row jsonb;op text;patch jsonb;changed integer;assignment text;
 marker constant text:='Sadržaj uklonjen po isteku roka čuvanja.';
BEGIN
 SELECT * INTO j FROM private.retention_jobs WHERE id=jid FOR UPDATE;
 b:=private.retention_agreement_binding();v:=private.retention_agreement_candidate(j.agreement_id,j.group_id,j.account_id);
 IF NOT FOUND OR j.dataset<>'AGREEMENT_MESSAGES' OR j.status<>'CLAIMED' OR j.lease_until<=clock_timestamp()
  OR b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 OR NOT coalesce(private.retention_ai_source_ready(),false)
  OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256 OR v->'due' IS DISTINCT FROM 'true'::jsonb
  OR private.retention_agreement_held(v) OR private.closure_account_restricted(j.account_id)
  OR EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING')
  OR NOT(rel IN('public.agreement_messages'::regclass,'private.group_messages_v5'::regclass,
   'private.agreement_photo_uploads_v5'::regclass,'private.agreement_voice_uploads_v1'::regclass,'private.group_media_uploads_v5'::regclass))
 THEN RAISE EXCEPTION 'RETENTION_MUTATION_INVALID' USING ERRCODE='42501';END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1 FOR UPDATE',rel) INTO before_row USING row_id;
 IF before_row IS NULL THEN RETURN false;END IF;
 IF rel='public.agreement_messages'::regclass THEN
  IF before_row->>'sender_account_id' IS DISTINCT FROM j.account_id::text OR before_row->>'agreement_id' IS DISTINCT FROM j.agreement_id::text
   OR j.group_id IS NOT NULL THEN RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';END IF;
  op:='UPDATE';patch:=jsonb_build_object('body',marker,'photo_asset_ids','[]'::jsonb,'voice_asset_id',NULL);
 ELSIF rel='private.group_messages_v5'::regclass THEN
  IF before_row->>'sender_account_id' IS DISTINCT FROM j.account_id::text OR before_row->>'group_id' IS DISTINCT FROM j.group_id::text
   OR j.agreement_id IS NOT NULL THEN RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';END IF;
  op:='UPDATE';patch:=jsonb_build_object('body',marker,'body_sha256',encode(extensions.digest(marker,'sha256'),'hex'),'media_asset_id',NULL);
 ELSE
  IF private.retention_agreement_asset_blocker(j,rel::text,before_row,true) IS NOT NULL THEN RETURN false;END IF;
  op:='DELETE';
 END IF;
 after_row:=CASE WHEN op='UPDATE' THEN before_row||patch END;
 IF op='UPDATE' AND after_row=before_row THEN RETURN false;END IF;
 UPDATE private.retention_jobs SET mutation_certificate=jsonb_build_object('backendPid',pg_backend_pid(),'transactionId',txid_current()::text,
  'relationOid',rel::oid::text,'operation',op,'beforeSha256',encode(extensions.digest(before_row::text,'sha256'),'hex'),
  'afterSha256',CASE WHEN after_row IS NOT NULL THEN encode(extensions.digest(after_row::text,'sha256'),'hex') END) WHERE id=j.id;
 BEGIN
  IF op='DELETE' THEN
   EXECUTE format('DELETE FROM %s t WHERE id=$1 AND to_jsonb(t)=$2',rel) USING row_id,before_row;
  ELSE
   SELECT string_agg(format('%1$I=x.%1$I',key),',' ORDER BY key) INTO assignment FROM jsonb_object_keys(patch) k(key);
   EXECUTE format('UPDATE %s t SET %s FROM jsonb_populate_record(NULL::%s,$3) x WHERE t.id=$1 AND to_jsonb(t)=$2',rel,assignment,rel)
    USING row_id,before_row,after_row;
  END IF;
  GET DIAGNOSTICS changed=ROW_COUNT;
 EXCEPTION WHEN foreign_key_violation THEN changed:=0;
 END;
 UPDATE private.retention_jobs SET mutation_certificate=NULL WHERE id=j.id;
 RETURN changed=1;
END $function$;

CREATE OR REPLACE FUNCTION private.claim_agreement_retention_job(p_account_id uuid DEFAULT NULL::uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;candidate record;v jsonb;j private.retention_jobs;token uuid;now_at timestamptz;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 b:=private.retention_agreement_binding();
 IF b IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');END IF;
 -- The cursor may skip any number of busy/closing parents. A pre-lock
 -- LIMIT would repeatedly hide a later independent eligible subject.
 FOR candidate IN
  WITH owners AS (
   -- Candidate discovery starts from canonical completed parents, not a scan
   -- of all message bodies.365 days is only an indexable lower bound;
   -- the exact UTC calendar anniversary below is the deletion authority.
   SELECT a.id agreement_id,NULL::uuid group_id,unnest(ARRAY[a.requester_account_id,a.worker_account_id]) account_id
    FROM public.agreement_execution x JOIN public.agreements a ON a.id=x.agreement_id
    WHERE a.status='COMPLETED' AND x.state='COMPLETED' AND x.agreement_version=a.current_version
     AND x.completed_at IS NOT NULL AND x.completed_at<=statement_timestamp()-interval '365 days'
   UNION SELECT NULL::uuid,g.id,g.requester_account_id FROM private.group_conversations_v5 g
    JOIN public.needs n ON n.id=g.need_id WHERE n.status IN('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')
   UNION SELECT NULL::uuid,g.id,m.account_id FROM private.group_conversations_v5 g
    JOIN public.needs n ON n.id=g.need_id JOIN private.group_memberships_v5 m ON m.group_id=g.id
    WHERE n.status IN('COMPLETED','CANCELLED','EXPIRED','ARCHIVED'))
  SELECT o.*,coalesce(j0.next_attempt_at,'-infinity'::timestamptz) retry_at
   FROM owners o LEFT JOIN private.retention_jobs j0 ON j0.dataset='AGREEMENT_MESSAGES' AND j0.account_id=o.account_id
    AND j0.agreement_id IS NOT DISTINCT FROM o.agreement_id AND j0.group_id IS NOT DISTINCT FROM o.group_id
   WHERE (p_account_id IS NULL OR o.account_id=p_account_id) AND NOT private.closure_account_restricted(o.account_id)
    AND (j0.id IS NULL OR (j0.status<>'SUCCEEDED' AND coalesce(j0.next_attempt_at,'-infinity'::timestamptz)<=clock_timestamp()
     AND (j0.status<>'CLAIMED' OR j0.lease_until<=clock_timestamp())))
    AND (EXISTS(SELECT 1 FROM public.agreement_messages m WHERE m.agreement_id=o.agreement_id AND m.sender_account_id=o.account_id)
     OR EXISTS(SELECT 1 FROM private.agreement_photo_uploads_v5 m WHERE m.agreement_id=o.agreement_id AND m.account_id=o.account_id)
     OR EXISTS(SELECT 1 FROM private.agreement_voice_uploads_v1 m WHERE m.agreement_id=o.agreement_id AND m.account_id=o.account_id)
     OR EXISTS(SELECT 1 FROM private.group_messages_v5 m WHERE m.group_id=o.group_id AND m.sender_account_id=o.account_id)
     OR EXISTS(SELECT 1 FROM private.group_media_uploads_v5 m WHERE m.group_id=o.group_id AND m.account_id=o.account_id))
    AND private.retention_agreement_candidate(o.agreement_id,o.group_id,o.account_id)->'due'='true'::jsonb
   ORDER BY retry_at,o.account_id,o.agreement_id,o.group_id
 LOOP
  IF NOT private.retention_agreement_lock(candidate.agreement_id,candidate.group_id,candidate.account_id) THEN CONTINUE;END IF;
  v:=private.retention_agreement_candidate(candidate.agreement_id,candidate.group_id,candidate.account_id);
  IF v IS NULL OR v->'due' IS DISTINCT FROM 'true'::jsonb THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE dataset='AGREEMENT_MESSAGES' AND account_id=candidate.account_id
   AND agreement_id IS NOT DISTINCT FROM candidate.agreement_id AND group_id IS NOT DISTINCT FROM candidate.group_id FOR UPDATE;
  now_at:=clock_timestamp();
  IF FOUND AND (j.status='SUCCEEDED' OR j.next_attempt_at>now_at OR (j.status='CLAIMED' AND j.lease_until>now_at)) THEN CONTINUE;END IF;
  token:=gen_random_uuid();
  IF j.id IS NULL THEN
   INSERT INTO private.retention_jobs(account_id,agreement_id,group_id,dataset,phase,status,attempt_id,attempt_number,lease_until,
    policy_id,policy_sha256,source_sha256,source_scope,due_at)
   VALUES(candidate.account_id,candidate.agreement_id,candidate.group_id,'AGREEMENT_MESSAGES','RETENTION_END','CLAIMED',token,1,
    now_at+interval '120 seconds',(b->>'policyId')::uuid,b->>'sha256',v->>'sha256',v,(v->>'dueAt')::timestamptz) RETURNING * INTO j;
  ELSE
   UPDATE private.retention_jobs SET status='CLAIMED',attempt_id=token,attempt_number=attempt_number+1,
    lease_until=now_at+interval '120 seconds',policy_id=(b->>'policyId')::uuid,policy_sha256=b->>'sha256',
    source_sha256=v->>'sha256',source_scope=v,due_at=(v->>'dueAt')::timestamptz,
    next_attempt_at=NULL,last_code=NULL,result=NULL,mutation_certificate=NULL,updated_at=now_at WHERE id=j.id RETURNING * INTO j;
  END IF;
  RETURN jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,
   'dataset',j.dataset,'phase',j.phase,'policyVersion',b->>'policyVersion');
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.execute_agreement_retention_job(p_job_id uuid,p_attempt_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;r record;code text;blocked text[]:='{}';v_result jsonb;
 changed integer:=0;deleted integer:=0;pending boolean;remaining boolean;
 marker constant text:='Sadržaj uklonjen po isteku roka čuvanja.';
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id AND dataset='AGREEMENT_MESSAGES';
 IF NOT FOUND OR j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN
  RETURN jsonb_build_object('jobId',j.id,'dataset',j.dataset,'status','WAITING','code','SOURCE_CHANGED','rowsChanged',0,'idempotentReplay',false);
 END IF;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 b:=private.retention_agreement_binding();v:=private.retention_agreement_candidate(j.agreement_id,j.group_id,j.account_id);
 code:=CASE WHEN j.status<>'CLAIMED' OR j.lease_until<=clock_timestamp() THEN 'LEASE_EXPIRED'
  WHEN b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 THEN 'POLICY_CHANGED'
  WHEN NOT coalesce(private.retention_ai_source_ready(),false) OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256
   OR v->'due' IS DISTINCT FROM 'true'::jsonb THEN 'SOURCE_CHANGED'
  WHEN private.retention_agreement_held(v) THEN 'HELD' END;
 IF code IS NOT NULL THEN
  v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'status','BLOCKED','code',code,'rowsChanged',0,'idempotentReplay',false);
  UPDATE private.retention_jobs SET status='BLOCKED',last_code=code,result=v_result,mutation_certificate=NULL,
   next_attempt_at=clock_timestamp()+interval '60 seconds',updated_at=clock_timestamp() WHERE id=j.id;
  RETURN v_result;
 END IF;
 -- Only ordinary message content is removed. The global client key and source
 -- identity remain an opaque anti-replay receipt; core terms and support copies
 -- have separate existing purposes. No arbitrary caller patch is accepted.
 IF j.agreement_id IS NOT NULL THEN
  FOR r IN SELECT id FROM public.agreement_messages WHERE agreement_id=j.agreement_id AND sender_account_id=j.account_id
   AND (body<>marker OR cardinality(photo_asset_ids)>0 OR voice_asset_id IS NOT NULL) ORDER BY created_at,id LIMIT 100 FOR UPDATE SKIP LOCKED LOOP
   IF private.retention_agreement_apply_row(j.id,'public.agreement_messages',r.id) THEN changed:=changed+1;END IF;
  END LOOP;
 ELSE
  FOR r IN SELECT id FROM private.group_messages_v5 WHERE group_id=j.group_id AND sender_account_id=j.account_id
   AND (body<>marker OR body_sha256<>encode(extensions.digest(marker,'sha256'),'hex') OR media_asset_id IS NOT NULL)
   ORDER BY sequence,id LIMIT 100 FOR UPDATE SKIP LOCKED LOOP
   IF private.retention_agreement_apply_row(j.id,'private.group_messages_v5',r.id) THEN changed:=changed+1;END IF;
  END LOOP;
 END IF;
 -- Protected or unsettled assets do not consume the work batch and cannot
 -- starve an independent later asset. They remain visible in the result.
 FOR r IN SELECT a.* FROM private.retention_agreement_assets(j) a
  WHERE private.retention_agreement_asset_blocker(j,a.relation_name,a.document,false) IS NULL
   AND (a.object_path IS NULL OR NOT EXISTS(SELECT 1 FROM private.retention_storage_actions queued
    WHERE queued.job_id=j.id AND queued.asset_id=a.asset_id AND queued.bucket=a.bucket
     AND queued.object_path=a.object_path AND queued.state<>'VERIFIED'))
  ORDER BY a.asset_id LIMIT 100 LOOP
  code:=private.retention_agreement_asset_blocker(j,r.relation_name,r.document,false);
  IF code IS NOT NULL THEN blocked:=array_append(blocked,code);CONTINUE;END IF;
  IF r.object_path IS NOT NULL THEN
   INSERT INTO private.retention_storage_actions(job_id,account_id,asset_id,bucket,object_path)
    VALUES(j.id,j.account_id,r.asset_id,r.bucket,r.object_path) ON CONFLICT(job_id,bucket,object_path) DO NOTHING;
  END IF;
  IF private.retention_agreement_apply_row(j.id,r.relation_name::regclass,r.asset_id) THEN deleted:=deleted+1;END IF;
 END LOOP;
 SELECT coalesce(array_agg(DISTINCT private.retention_agreement_asset_blocker(j,a.relation_name,a.document,false))
  FILTER(WHERE private.retention_agreement_asset_blocker(j,a.relation_name,a.document,false) IS NOT NULL),'{}'::text[])
  INTO blocked FROM private.retention_agreement_assets(j) a;
 pending:=EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND state<>'VERIFIED');
 remaining:=EXISTS(SELECT 1 FROM private.retention_agreement_assets(j))
  OR EXISTS(SELECT 1 FROM public.agreement_messages WHERE agreement_id=j.agreement_id AND sender_account_id=j.account_id
   AND (body<>marker OR cardinality(photo_asset_ids)>0 OR voice_asset_id IS NOT NULL))
  OR EXISTS(SELECT 1 FROM private.group_messages_v5 WHERE group_id=j.group_id AND sender_account_id=j.account_id
   AND (body<>marker OR body_sha256<>encode(extensions.digest(marker,'sha256'),'hex') OR media_asset_id IS NOT NULL));
 code:=CASE WHEN pending THEN 'STORAGE_PENDING' WHEN 'HELD'=ANY(blocked) THEN 'HELD'
  WHEN 'PRODUCER_UNSETTLED'=ANY(blocked) THEN 'PRODUCER_UNSETTLED' WHEN 'SHARED_REFERENCE'=ANY(blocked) THEN 'SHARED_REFERENCE' END;
 v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'phase',j.phase,
  'status',CASE WHEN remaining OR pending THEN 'WAITING' ELSE 'SUCCEEDED' END,'code',code,
  'redactedMessages',changed,'deletedMediaRecords',deleted,'storagePending',pending,'idempotentReplay',false);
 UPDATE private.retention_jobs SET status=CASE WHEN remaining OR pending THEN 'WAITING' ELSE 'SUCCEEDED' END,
  last_code=code,result=v_result,mutation_certificate=NULL,
  next_attempt_at=CASE WHEN remaining OR pending THEN clock_timestamp()+interval '60 seconds' END,updated_at=clock_timestamp() WHERE id=j.id;
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_maintenance(p_batch integer DEFAULT 25)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE j jsonb;r jsonb;i integer;finished integer:=0;deferred integer:=0;messages integer:=0;media integer:=0;
BEGIN
 FOR i IN 1..greatest(1,least(coalesce(p_batch,25),25)) LOOP
  j:=private.claim_agreement_retention_job();IF j->>'kind'<>'CLAIMED' THEN EXIT;END IF;
  r:=private.execute_agreement_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
  messages:=messages+coalesce((r->>'redactedMessages')::integer,0);media:=media+coalesce((r->>'deletedMediaRecords')::integer,0);
  IF r->>'status'='SUCCEEDED' THEN finished:=finished+1;ELSE deferred:=deferred+1;END IF;
 END LOOP;
 RETURN jsonb_build_object('completedJobs',finished,'deferred',deferred,'redactedMessages',messages,'deletedMediaRecords',media,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','scope','PROVEN_COMPLETED_ONLY');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_storage_authorized(j private.retention_jobs,a private.retention_storage_actions)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;v jsonb;r record;
BEGIN
 IF j.id IS NULL OR j.dataset IS DISTINCT FROM 'AGREEMENT_MESSAGES' OR j.phase IS DISTINCT FROM 'RETENTION_END'
  OR a.job_id IS DISTINCT FROM j.id OR a.account_id IS DISTINCT FROM j.account_id OR j.status IS DISTINCT FROM 'WAITING'
  OR j.last_code IS DISTINCT FROM 'STORAGE_PENDING' THEN RETURN false;END IF;
 b:=private.retention_agreement_binding();v:=private.retention_agreement_candidate(j.agreement_id,j.group_id,j.account_id);
 IF b IS NULL OR b->>'policyId' IS DISTINCT FROM j.policy_id::text OR b->>'sha256' IS DISTINCT FROM j.policy_sha256
  OR NOT coalesce(private.retention_ai_source_ready(),false) OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256
  OR v->'due' IS DISTINCT FROM 'true'::jsonb OR private.retention_agreement_held(v) OR private.closure_account_restricted(j.account_id)
  OR EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING')
 THEN RETURN false;END IF;
 SELECT * INTO r FROM private.retention_agreement_assets(j) WHERE asset_id=a.asset_id AND bucket=a.bucket AND object_path=a.object_path;
 IF NOT FOUND THEN RETURN false;END IF;
 RETURN private.retention_agreement_asset_blocker(j,r.relation_name,r.document,false) IS NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_storage_lock_asset(j private.retention_jobs,a private.retention_storage_actions)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE r record;v jsonb;
BEGIN
 SELECT * INTO r FROM private.retention_agreement_assets(j) WHERE asset_id=a.asset_id AND bucket=a.bucket AND object_path=a.object_path;
 IF NOT FOUND THEN RETURN false;END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1 FOR UPDATE SKIP LOCKED',r.relation_name::regclass) INTO v USING a.asset_id;
 RETURN v IS NOT NULL AND v=r.document;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_storage_delete_allowed(p_bucket text,p_path text,p_asset_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE j private.retention_jobs;a private.retention_storage_actions;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT j0.* INTO j FROM private.retention_storage_actions a0 JOIN private.retention_jobs j0 ON j0.id=a0.job_id
  WHERE j0.dataset='AGREEMENT_MESSAGES' AND a0.bucket=p_bucket AND a0.object_path=p_path AND a0.asset_id=p_asset_id
   AND a0.state='DISPATCHED' ORDER BY a0.created_at,a0.id LIMIT 1;
 IF NOT FOUND OR NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN RETURN false;END IF;
 SELECT * INTO j FROM private.retention_jobs WHERE id=j.id FOR UPDATE;
 SELECT * INTO a FROM private.retention_storage_actions WHERE job_id=j.id AND bucket=p_bucket AND object_path=p_path
  AND asset_id=p_asset_id AND state='DISPATCHED' FOR UPDATE;
 IF NOT FOUND OR NOT private.retention_agreement_storage_lock_asset(j,a) THEN RETURN false;END IF;
 -- Storage's service connection may lack JWT claims. The exact dispatched
 -- action, fresh policy/source, immutable path and scoped holds are authority.
 RETURN private.retention_agreement_storage_authorized(j,a);
END $function$;
