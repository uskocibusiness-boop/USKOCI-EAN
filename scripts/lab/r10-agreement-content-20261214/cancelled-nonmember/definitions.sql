CREATE OR REPLACE FUNCTION private.retention_agreement_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;m jsonb;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 SELECT retention_execution->'agreementMessages' INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF m IS DISTINCT FROM '{"schemaVersion":1,"adapterVersion":"R53_AGREEMENT_MESSAGES_TERMINAL_V2","dataset":"AGREEMENT_MESSAGES","dataClass":"AGREEMENT_MESSAGES","action":"REDACT_CONTENT_AND_DELETE_MEDIA","trigger":"CANONICAL_COMPLETED_OR_CANCELLED_AGREEMENT","calendarYears":1,"calendarZone":"UTC"}'::jsonb
 OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes WHERE code='AGREEMENT_MESSAGES' AND active AND required)
 OR NOT EXISTS(SELECT 1 FROM private.retention_policy_rules WHERE policy_id=(b->>'policyId')::uuid AND data_class='AGREEMENT_MESSAGES')
 THEN RETURN NULL;END IF;
 RETURN (b-'retentionSeconds')||jsonb_build_object('dataset','AGREEMENT_MESSAGES','calendarYears',1,'calendarZone','UTC');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_candidate(p_agreement_id uuid, p_group_id uuid, p_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE a public.agreements;x public.agreement_execution;g private.group_conversations_v5;n public.needs;
 s jsonb;members jsonb;parties jsonb;finished timestamptz;due timestamptz;
BEGIN
 IF p_account_id IS NULL OR ((p_agreement_id IS NOT NULL)=(p_group_id IS NOT NULL)) THEN RETURN NULL;END IF;
 IF p_agreement_id IS NOT NULL THEN
  SELECT * INTO a FROM public.agreements WHERE id=p_agreement_id;
  IF NOT FOUND OR a.status NOT IN('COMPLETED','CANCELLED') OR p_account_id NOT IN(a.requester_account_id,a.worker_account_id) THEN RETURN NULL;END IF;
  SELECT * INTO x FROM public.agreement_execution WHERE agreement_id=a.id;
  IF NOT FOUND OR x.state IS DISTINCT FROM a.status OR x.agreement_version<>a.current_version THEN RETURN NULL;END IF;
  IF a.status='COMPLETED' THEN
   finished:=x.completed_at;
  ELSE
   IF x.cancelled_at_source IS NULL OR x.cancelled_at_source NOT IN('SERVER_TRANSITION','MATCHED_EVENT','MATCHED_MUTUAL_RECEIPT') THEN RETURN NULL;END IF;
   finished:=x.cancelled_at;
  END IF;
  IF finished IS NULL OR NOT isfinite(finished) OR finished>statement_timestamp() THEN RETURN NULL;END IF;
  SELECT jsonb_agg(v ORDER BY v) INTO parties FROM (SELECT DISTINCT unnest(ARRAY[a.requester_account_id,a.worker_account_id]) v) q;
  s:=jsonb_build_object('kind','AGREEMENT','subjectId',a.id,'needId',a.need_id,'agreementVersion',a.current_version,
   'accountId',p_account_id,'terminalState',a.status,'terminalAt',finished,
   'completedAt',CASE WHEN a.status='COMPLETED' THEN finished END,
   'cancelledAt',CASE WHEN a.status='CANCELLED' THEN finished END,
   'cancellationClockSource',CASE WHEN a.status='CANCELLED' THEN x.cancelled_at_source END,'parties',parties);
 ELSE
  SELECT * INTO g FROM private.group_conversations_v5 WHERE id=p_group_id;IF NOT FOUND THEN RETURN NULL;END IF;
  SELECT * INTO n FROM public.needs WHERE id=g.need_id;
  IF NOT FOUND OR n.status NOT IN('COMPLETED','CANCELLED','EXPIRED','ARCHIVED') THEN RETURN NULL;END IF;
  IF p_account_id<>g.requester_account_id AND NOT EXISTS(SELECT 1 FROM private.group_memberships_v5 WHERE group_id=g.id AND account_id=p_account_id)
  THEN RETURN NULL;END IF;
  -- The shared conversation belongs to its actual current/historical members.
  -- A cancelled Agreement that never joined this group has a separate private
  -- purpose; it does not extend these participants' completed-content period.
  -- The owner's 2026-12-14 decision admits a recorded member's canonical
  -- cancellation clock; every relevant collaboration must still be terminal.
  IF NOT EXISTS(SELECT 1 FROM public.agreements a0 WHERE a0.need_id=g.need_id
    AND (a0.status<>'CANCELLED' OR EXISTS(SELECT 1 FROM private.group_memberships_v5 m
      WHERE m.group_id=g.id AND m.agreement_id=a0.id)))
   OR EXISTS(SELECT 1 FROM public.agreements a0 LEFT JOIN public.agreement_execution x0 ON x0.agreement_id=a0.id
    WHERE a0.need_id=g.need_id
     AND (a0.status<>'CANCELLED' OR EXISTS(SELECT 1 FROM private.group_memberships_v5 m
       WHERE m.group_id=g.id AND m.agreement_id=a0.id))
     AND (a0.status NOT IN('COMPLETED','CANCELLED') OR x0.agreement_id IS NULL
      OR x0.state IS DISTINCT FROM a0.status OR x0.agreement_version<>a0.current_version
      OR CASE WHEN a0.status='COMPLETED' THEN x0.completed_at IS NULL OR NOT isfinite(x0.completed_at) OR x0.completed_at>statement_timestamp()
       ELSE x0.cancelled_at IS NULL OR NOT isfinite(x0.cancelled_at) OR x0.cancelled_at>statement_timestamp()
        OR x0.cancelled_at_source IS NULL OR x0.cancelled_at_source NOT IN('SERVER_TRANSITION','MATCHED_EVENT','MATCHED_MUTUAL_RECEIPT') END))
   OR EXISTS(SELECT 1 FROM private.group_memberships_v5 m LEFT JOIN public.agreements a0 ON a0.id=m.agreement_id
    WHERE m.group_id=g.id AND (a0.id IS NULL OR a0.need_id<>g.need_id)) THEN RETURN NULL;END IF;
  SELECT max(CASE WHEN a0.status='COMPLETED' THEN x0.completed_at ELSE x0.cancelled_at END),
   jsonb_agg(jsonb_build_object('id',a0.id,'version',a0.current_version,'terminalState',a0.status,
    'terminalAt',CASE WHEN a0.status='COMPLETED' THEN x0.completed_at ELSE x0.cancelled_at END,
    'completedAt',CASE WHEN a0.status='COMPLETED' THEN x0.completed_at END,
    'cancelledAt',CASE WHEN a0.status='CANCELLED' THEN x0.cancelled_at END,
    'cancellationClockSource',CASE WHEN a0.status='CANCELLED' THEN x0.cancelled_at_source END)
    ORDER BY a0.id) INTO finished,members
   FROM public.agreements a0 JOIN public.agreement_execution x0 ON x0.agreement_id=a0.id WHERE a0.need_id=g.need_id
    AND (a0.status<>'CANCELLED' OR EXISTS(SELECT 1 FROM private.group_memberships_v5 m
      WHERE m.group_id=g.id AND m.agreement_id=a0.id));
  SELECT jsonb_agg(v ORDER BY v) INTO parties FROM (
   SELECT g.requester_account_id v
   UNION SELECT a0.requester_account_id FROM public.agreements a0 WHERE a0.need_id=g.need_id
    AND (a0.status<>'CANCELLED' OR EXISTS(SELECT 1 FROM private.group_memberships_v5 m
      WHERE m.group_id=g.id AND m.agreement_id=a0.id))
   UNION SELECT a0.worker_account_id FROM public.agreements a0 WHERE a0.need_id=g.need_id
    AND (a0.status<>'CANCELLED' OR EXISTS(SELECT 1 FROM private.group_memberships_v5 m
      WHERE m.group_id=g.id AND m.agreement_id=a0.id))
   UNION SELECT account_id FROM private.group_memberships_v5 WHERE group_id=g.id) q;
  s:=jsonb_build_object('kind','GROUP','subjectId',g.id,'needId',g.need_id,'needStatus',n.status,
   'accountId',p_account_id,'terminalAt',finished,
   'completedAt',CASE WHEN NOT EXISTS(SELECT 1 FROM jsonb_array_elements(members) m WHERE m->>'terminalState'='CANCELLED') THEN finished END,
   'parties',parties,'agreements',members);
 END IF;
 -- Calendar arithmetic is explicit UTC, including leap-day anniversaries.
 due:=((finished AT TIME ZONE 'UTC')+interval '1 year') AT TIME ZONE 'UTC';
 RETURN s||jsonb_build_object('dueAt',due,'due',due<=statement_timestamp(),
  'sha256',encode(extensions.digest(s::text,'sha256'),'hex'));
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_lock(p_agreement_id uuid, p_group_id uuid, p_account_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
  (p_agreement_id IS NOT NULL AND a.id=p_agreement_id) OR (p_group_id IS NOT NULL AND a.need_id=(v->>'needId')::uuid
   AND a.id IN(SELECT (member->>'id')::uuid FROM jsonb_array_elements(v->'agreements') member)) ORDER BY a.id LOOP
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

CREATE OR REPLACE FUNCTION private.claim_agreement_retention_job(p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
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
   -- Candidate discovery starts from canonical terminal parents, not a scan
   -- of all message bodies.365 days is only an indexable lower bound;
   -- the exact UTC calendar anniversary below is the deletion authority.
   SELECT a.id agreement_id,NULL::uuid group_id,unnest(ARRAY[a.requester_account_id,a.worker_account_id]) account_id
    FROM public.agreement_execution x JOIN public.agreements a ON a.id=x.agreement_id
    WHERE a.status IN('COMPLETED','CANCELLED') AND x.state=a.status AND x.agreement_version=a.current_version
     AND ((a.status='COMPLETED' AND x.completed_at IS NOT NULL AND x.completed_at<=statement_timestamp()-interval '365 days')
      OR(a.status='CANCELLED' AND x.cancelled_at IS NOT NULL AND x.cancelled_at<=statement_timestamp()-interval '365 days'))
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

CREATE OR REPLACE FUNCTION private.retention_agreement_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','scope','PROVEN_COMPLETED_OR_CANCELLED');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE i integer;j jsonb;r jsonb;consent jsonb;agreements jsonb;uploads jsonb;core jsonb;operational jsonb;deleted integer:=0;needs integer:=0;deferred integer:=0;
BEGIN
 FOR i IN 1..greatest(1,least(coalesce(p_batch,25),25)) LOOP
  j:=private.claim_retention_job();IF j->>'kind'<>'CLAIMED' THEN EXIT;END IF;
  r:=private.execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
  IF r->>'status'='SUCCEEDED' THEN
   IF j->>'dataset'='NEED_TERMINAL_UNAGREED' THEN needs:=needs+1;ELSE deleted:=deleted+1;END IF;
  ELSE deferred:=deferred+1;END IF;
 END LOOP;
 consent:=private.retention_legal_consent_maintenance(p_batch);
 agreements:=private.retention_agreement_maintenance(p_batch);
 uploads:=private.retention_upload_maintenance(p_batch);
 core:=private.retention_core_maintenance(p_batch);
 operational:=private.retention_operational_maintenance(p_batch);
 RETURN jsonb_build_object('deletedConversations',deleted,'deletedNeeds',needs,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','storageCleanup','TASK_TERMINAL_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA','legalConsent',consent,'agreementMessages',agreements,'unfinishedUploads',uploads,'agreementCore',core,'operational',operational);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;n jsonb;l jsonb;g jsonb;u jsonb;c jsonb;t jsonb;p jsonb;a jsonb;s boolean;unsupported jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000';END IF;
 b:=private.retention_execution_binding();n:=private.retention_need_binding();l:=private.retention_legal_consent_binding();g:=private.retention_agreement_binding();u:=private.retention_upload_binding();c:=private.retention_core_binding();t:=private.retention_operational_binding('TECHNICAL_LOGS_30D');p:=private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D');a:=private.retention_operational_binding('SECURITY_LOGS_90D');s:=coalesce(private.retention_ai_source_ready(),false);
 SELECT coalesce(jsonb_agg(code ORDER BY code),'[]'::jsonb) INTO unsupported FROM private.retention_data_classes
  WHERE active AND code NOT IN('AI_VOLATILE','NEED_PUBLIC','LEGAL_CONSENT','AGREEMENT_MESSAGES','MEDIA_OBJECTS','AGREEMENT_CORE','AUDIT_SECURITY_LOGS','NOTIFICATION_DELIVERY');
 RETURN jsonb_build_object('engineVersion','R10_RETENTION_V7','executionAdmitted',s AND (b IS NOT NULL OR n IS NOT NULL OR l IS NOT NULL OR g IS NOT NULL OR u IS NOT NULL OR c IS NOT NULL OR t IS NOT NULL OR p IS NOT NULL OR a IS NOT NULL),
  'policyVersion',b->>'policyVersion','datasets',jsonb_build_array(
   jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',s AND b IS NOT NULL,
    'reason',CASE WHEN b IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','NEED_TERMINAL_UNAGREED','dataClass','NEED_PUBLIC','action','DELETE','ready',s AND n IS NOT NULL,
    'reason',CASE WHEN n IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','LEGAL_CONSENT_CLOSED','dataClass','LEGAL_CONSENT','action','DELETE','ready',s AND l IS NOT NULL,
    'reason',CASE WHEN l IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','AGREEMENT_MESSAGES','dataClass','AGREEMENT_MESSAGES','action','REDACT_CONTENT_AND_DELETE_MEDIA',
    'scope','PROVEN_COMPLETED_OR_CANCELLED','calendarYears',1,'calendarZone','UTC','ready',s AND g IS NOT NULL,
    'reason',CASE WHEN g IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','MEDIA_UPLOAD_UNFINISHED','dataClass','MEDIA_OBJECTS','action','DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT',
    'scope','PROCESSING_STAGED_ONLY','retentionSeconds',86400,'ready',s AND u IS NOT NULL,
    'reason',CASE WHEN u IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','AGREEMENT_CORE','dataClass','AGREEMENT_CORE','action','MINIMIZE_COMPLETED_PRESERVE_RECEIPTS',
    'scope','PROVEN_COMPLETED_ONLY','calendarYears',3,'calendarZone','UTC','ready',s AND c IS NOT NULL,
    'reason',CASE WHEN c IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','TECHNICAL_LOGS_30D','dataClass','AUDIT_SECURITY_LOGS','action','DELETE_SETTLED_OPERATIONS',
    'scope','SETTLED_EXPORT_RETENTION_EVENTS_ONLY','retentionSeconds',2592000,'ready',s AND t IS NOT NULL,
    'reason',CASE WHEN t IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','NOTIFICATION_TECHNICAL_30D','dataClass','NOTIFICATION_DELIVERY','action','MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY',
    'scope','PUSH_ONLY_TERMINAL_TRANSPORT','retentionSeconds',2592000,'ready',s AND p IS NOT NULL,
    'reason',CASE WHEN p IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','SECURITY_LOGS_90D','dataClass','AUDIT_SECURITY_LOGS','action','DELETE_ACCESS_LOGS_PRESERVE_CASES',
    'scope','OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY','retentionSeconds',7776000,'ready',s AND a IS NOT NULL,
    'reason',CASE WHEN a IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END)),
  'unsupportedDataClasses',unsupported,'storageCleanup','TASK_TERMINAL_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA');
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_close_remaining_search(p_need_id uuid, p_expected_revision integer, p_client_request_id text, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_request_id text := btrim(coalesce(p_client_request_id,''));
  v_reason text := left(btrim(coalesce(p_reason,'')),500);
  v_request_hash text;
  v_existing private.remaining_search_close_commands%rowtype;
  v_need public.needs%rowtype;
  v_selected_slots integer := 0;
  v_remaining integer := 0;
  v_affected integer := 0;
  v_result jsonb;
begin
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_need_id is null or p_expected_revision is null or p_expected_revision < 1 then
    raise exception 'NEED_ID_REVISION_REQUIRED' using errcode='22023';
  end if;
  if char_length(v_request_id) not between 8 and 200 then
    raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';
  end if;

  v_request_hash := encode(
    extensions.digest(
      convert_to(jsonb_build_object(
        'needId',p_need_id,
        'expectedRevision',p_expected_revision,
        'reason',v_reason
      )::text,'UTF8'),
      'sha256'
    ),
    'hex'
  );

  perform pg_advisory_xact_lock(hashtextextended(v_actor::text || E'\n' || v_request_id, 4410));

  select * into v_existing
    from private.remaining_search_close_commands c
   where c.requester_account_id = v_actor
     and c.client_request_id = v_request_id
   for update;
  if found then
    if v_existing.request_hash <> v_request_hash then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
    end if;
    return v_existing.result || jsonb_build_object('idempotentReplay',true);
  end if;

  select * into v_need
    from public.needs n
   where n.id = p_need_id
   for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  if v_need.requester_account_id <> v_actor then raise exception 'NEED_NOT_OWNED' using errcode='42501'; end if;
  if v_need.revision <> p_expected_revision then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;

  if v_need.remaining_search_closed_at is not null then
    return jsonb_build_object(
      'needId',v_need.id,
      'revision',v_need.revision,
      'requiredSlots',v_need.required_slots,
      'remainingSearchClosed',true,
      'closedAt',v_need.remaining_search_closed_at,
      'idempotentReplay',true,
      'authoritative',true
    );
  end if;

  if not exists (select 1 from public.agreements a where a.need_id = v_need.id) then
    raise exception 'REMAINING_SEARCH_CLOSE_REQUIRES_DOGOVOR' using errcode='P0001';
  end if;

  if v_need.status not in ('PUBLISHED','SELECTION','ACTIVE') then
    raise exception 'NEED_REMAINING_SEARCH_NOT_OPEN' using errcode='P0001';
  end if;

  select coalesce(sum(s.covered_slots),0)::integer
    into v_selected_slots
    from public.need_selections s
   where s.need_id = v_need.id
     and s.status = 'SELECTED';

  v_remaining := greatest(v_need.required_slots - v_selected_slots,0);
  if v_selected_slots < 1 then
    raise exception 'REMAINING_SEARCH_CLOSE_REQUIRES_SELECTED_CAPACITY' using errcode='P0001';
  end if;
  if v_remaining < 1 then
    raise exception 'NO_REMAINING_SEARCH' using errcode='P0001';
  end if;

  perform set_config('uskoci.need_lifecycle','CLOSE_REMAINING_SEARCH',true);
  update public.needs
     set remaining_search_closed_at = statement_timestamp(),
         remaining_search_closed_by_account_id = v_actor,
         remaining_search_close_reason = nullif(v_reason,''),
         updated_at = statement_timestamp()
   where id = v_need.id;
  perform set_config('uskoci.need_lifecycle','',true);

  update public.dispatch_rounds
     set status = 'STOPPED', stop_reason = 'REMAINING_SEARCH_CLOSED'
   where need_id = v_need.id
     and status in ('PLANNED','SENT');

  update public.opportunity_deliveries
     set status = 'EXPIRED'
   where need_id = v_need.id
     and status in ('READY','SEEN');

  delete from private.dispatch_schedule where need_id = v_need.id;

  -- PKG-029a (deep read 12.9): every applicant whose application closes here is told, as rpc_cancel_need does.
  with closed as (
    update public.marketplace_responses
       set status = 'EXPIRED'
     where need_id = v_need.id
       and status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE','STALE_REVIEW_REQUIRED')
     returning worker_account_id
  )
  select count(*)::integer into v_affected
    from closed c
    cross join lateral (select private.emit_event(c.worker_account_id, 'WORKER', 'NEED_CANCELLED', 'NEED', v_need.id,
      v_need.revision, 'Potraga je zatvorena',
      'Onaj ko je objavio zadatak zatvorio je potragu. Tvoja prijava više nije aktivna.',
      'search-closed:' || v_need.id::text || ':' || v_need.revision::text || ':worker:' || c.worker_account_id::text,
      'NORMAL', jsonb_build_object('reason', 'REMAINING_SEARCH_CLOSED'), null)) e;

  perform private.audit_marketplace(
    v_actor,
    'REMAINING_SEARCH_CLOSED',
    'NEED',
    v_need.id,
    v_need.revision,
    jsonb_build_object(
      'requiredSlots',v_need.required_slots,
      'selectedSlots',v_selected_slots,
      'closedRemainingSlots',v_remaining,
      'affectedResponses',v_affected,
      'reasonProvided',v_reason<>''
    )
  );

  -- Closing the last unfilled search can follow the final completion.
  -- Use the existing terminal-state owner before saving the replay receipt.
  perform private.sync_need_completion(v_need.id);

  select * into v_need from public.needs where id = v_need.id;

  v_result := jsonb_build_object(
    'needId',v_need.id,
    'revision',v_need.revision,
    'status',v_need.status,
    'requiredSlots',v_need.required_slots,
    'selectedSlots',v_selected_slots,
    'closedRemainingSlots',v_remaining,
    'affectedResponses',v_affected,
    'remainingSearchClosed',true,
    'closedAt',v_need.remaining_search_closed_at,
    'idempotentReplay',false,
    'authoritative',true
  );

  insert into private.remaining_search_close_commands(
    requester_account_id,client_request_id,request_hash,need_id,need_revision,result
  ) values (
    v_actor,v_request_id,v_request_hash,v_need.id,v_need.revision,v_result
  );

  return v_result;
end;
$function$;
