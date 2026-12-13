-- Exact-path Storage actions for the existing retention job.

CREATE OR REPLACE FUNCTION private.retention_need_media_exclusive(nid uuid,aid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT coalesce((SELECT m.scope='TASK' AND m.account_id=n.requester_account_id
  AND m.storage_path=m.account_id::text||'/v5/'||m.id::text||'/'||m.sanitized_sha256||'.jpg'
  AND EXISTS(SELECT 1 FROM private.retention_need_conversations(n.id) c WHERE c.id=m.conversation_id AND c.exclusive)
  AND NOT EXISTS(SELECT 1 FROM public.needs other WHERE other.id<>n.id AND m.storage_path=ANY(other.public_photo_paths))
  AND NOT EXISTS(SELECT 1 FROM private.need_publication_decisions d WHERE d.need_id<>n.id AND m.storage_path=ANY(d.public_media_refs))
  AND NOT EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.avatar_path=m.storage_path
    OR jsonb_path_exists(to_jsonb(p.portfolio),'$.** ? (@ == $path)',jsonb_build_object('path',m.storage_path)))
  AND NOT EXISTS(SELECT 1 FROM public.ai_structured_facts f WHERE f.fact_key='need.public_photo_paths'
    AND jsonb_path_exists(f.fact_value,'$.** ? (@ == $path)',jsonb_build_object('path',m.storage_path))
    AND NOT EXISTS(SELECT 1 FROM private.retention_need_conversations(n.id) c WHERE c.id=f.conversation_id AND c.exclusive))
  AND NOT EXISTS(SELECT 1 FROM private.owned_media_assets other WHERE other.id<>m.id AND other.storage_path=m.storage_path)
 FROM private.owned_media_assets m JOIN public.needs n ON n.id=nid WHERE m.id=aid),false);
$function$;

CREATE OR REPLACE FUNCTION private.retention_storage_path_retired(p_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.retention_storage_actions
  WHERE bucket='profile-media' AND object_path=p_path AND first_dispatched_at IS NOT NULL);
$function$;

CREATE OR REPLACE FUNCTION private.retention_assert_media_path_available(p_path text)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE account uuid;
BEGIN
 -- The canonical owner is in the immutable task-photo path even before its
 -- first retention action exists. Taking this lock only after finding an
 -- action would miss a concurrent first dispatch/new reference transaction.
 IF p_path IS NULL OR p_path !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/v5/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/[0-9a-f]{64}[.]jpg$'
 THEN RETURN;END IF;
 account:=split_part(p_path,'/',1)::uuid;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 -- This VOLATILE helper reads after the lock, not from a pre-wait statement
 -- snapshot. first_dispatched_at survives retry and VERIFIED reconciliation.
 IF private.retention_storage_path_retired(p_path) THEN
  RAISE EXCEPTION 'RETENTION_STORAGE_PATH_RETIRED' USING ERRCODE='55000';
 END IF;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_storage_write_fence()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
BEGIN
 -- A rename/update must not move a dispatched object outside the exact path
 -- the worker is reconciling. DELETE remains the existing Storage operation.
 IF TG_OP='UPDATE' AND OLD.bucket_id='profile-media' THEN
  PERFORM private.retention_assert_media_path_available(OLD.name);
 END IF;
 IF NEW.bucket_id='profile-media' THEN
  PERFORM private.retention_assert_media_path_available(NEW.name);
 END IF;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_storage_document(a private.retention_storage_actions,j private.retention_jobs)
RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog
AS $function$
 SELECT jsonb_build_object('jobId',a.job_id,'actionId',a.id,'attemptId',a.attempt_id,'accountId',a.account_id,
  'kind','STORAGE_DELETE','state',a.state,'bucket',a.bucket,'objectPath',a.object_path,'policySha256',j.policy_sha256);
$function$;

CREATE OR REPLACE FUNCTION private.retention_storage_authorized(j private.retention_jobs,a private.retention_storage_actions)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE b jsonb;v jsonb;m private.owned_media_assets;
BEGIN
 IF j.id IS NULL OR a.job_id IS DISTINCT FROM j.id OR a.account_id IS DISTINCT FROM j.account_id
 OR j.dataset IS DISTINCT FROM 'NEED_TERMINAL_UNAGREED' OR j.phase IS DISTINCT FROM 'RETENTION_END'
 OR j.status IS DISTINCT FROM 'WAITING' OR j.last_code IS DISTINCT FROM 'STORAGE_PENDING'
 OR a.bucket IS DISTINCT FROM 'profile-media' THEN RETURN false;END IF;
 b:=private.retention_need_binding();v:=private.retention_need_candidate(j.need_id);
 IF b IS NULL OR b->>'policyId' IS DISTINCT FROM j.policy_id::text
 OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 OR NOT coalesce(private.retention_ai_source_ready(),false)
 OR v IS NULL OR v->>'phase' IS DISTINCT FROM 'RETENTION_END' OR v->'due' IS DISTINCT FROM 'true'::jsonb
 OR v->>'accountId' IS DISTINCT FROM j.account_id::text
 OR v->>'sha256' IS DISTINCT FROM j.source_sha256 OR private.closure_account_restricted(j.account_id)
 THEN RETURN false;END IF;
 SELECT * INTO m FROM private.owned_media_assets WHERE id=a.asset_id;
 RETURN FOUND AND m.account_id=j.account_id AND m.storage_path=a.object_path
  AND m.dispatch_state<>'DISPATCHING' AND m.state<>'PROCESSING'
  AND coalesce(private.retention_need_media_exclusive(j.need_id,m.id),false)
  AND private.closure_erasure_media_protected_v5(j.account_id,m.storage_path) IS false;
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_retention_storage_action_service()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE candidate record;j private.retention_jobs;a private.retention_storage_actions;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 IF private.retention_need_binding() IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');END IF;
 FOR candidate IN SELECT a0.id,a0.account_id,a0.job_id FROM private.retention_storage_actions a0
  WHERE a0.state<>'VERIFIED' ORDER BY coalesce(a0.last_checked_at,a0.created_at),a0.id LIMIT 100 LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id)) THEN CONTINUE;END IF;
  IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||candidate.account_id::text,0)) THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE id=candidate.job_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE;END IF;
  PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN CONTINUE;END IF;
  IF NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(j.account_id)) THEN CONTINUE;END IF;
  SELECT * INTO a FROM private.retention_storage_actions WHERE id=candidate.id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR a.state='VERIFIED' THEN CONTINUE;END IF;
  PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE;END IF;
  UPDATE private.retention_storage_actions SET last_checked_at=clock_timestamp() WHERE id=a.id;
  IF private.retention_storage_authorized(j,a) IS NOT true THEN CONTINUE;END IF;
  -- Same F-325 recovery as closure: a genuinely present immutable object after
  -- the bounded dispatch lease gets a new attempt. Unknown is never absence.
  IF a.state='DISPATCHED' AND a.dispatched_at<=clock_timestamp()-interval '15 minutes'
   AND EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path) THEN
   UPDATE private.retention_storage_actions SET state='PENDING',attempt_id=gen_random_uuid(),dispatched_at=NULL
    WHERE id=a.id RETURNING * INTO a;
  END IF;
  RETURN private.retention_storage_document(a,j);
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_dispatch_retention_storage_action_service(p_job_id uuid,p_action_id uuid,p_attempt_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE j private.retention_jobs;a private.retention_storage_actions;account uuid;admitted boolean:=false;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';END IF;
 IF p_job_id IS NULL OR p_action_id IS NULL OR p_attempt_id IS NULL
 THEN RAISE EXCEPTION 'RETENTION_INPUT_INVALID' USING ERRCODE='22023';END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT account_id INTO account FROM private.retention_jobs WHERE id=p_job_id;
 IF account IS NULL THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(account));
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF NOT FOUND OR j.account_id IS DISTINCT FROM account THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
 IF NOT FOUND OR a.attempt_id IS DISTINCT FROM p_attempt_id OR a.account_id IS DISTINCT FROM j.account_id
 THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF a.state='VERIFIED' THEN RETURN jsonb_build_object('admitted',false,'action',private.retention_storage_document(a,j));END IF;
 PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE;
 IF private.retention_storage_authorized(j,a) IS NOT true THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 IF a.state='PENDING' THEN
  UPDATE private.retention_storage_actions SET state='DISPATCHED',first_dispatched_at=coalesce(first_dispatched_at,clock_timestamp()),
   dispatched_at=clock_timestamp(),last_checked_at=clock_timestamp()
   WHERE id=a.id RETURNING * INTO a;admitted:=true;
 END IF;
 RETURN jsonb_build_object('admitted',admitted,'action',private.retention_storage_document(a,j));
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_retention_storage_action_service(p_job_id uuid,p_action_id uuid,p_attempt_id uuid,p_evidence text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE j private.retention_jobs;a private.retention_storage_actions;account uuid;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';END IF;
 IF p_job_id IS NULL OR p_action_id IS NULL OR p_attempt_id IS NULL
 THEN RAISE EXCEPTION 'RETENTION_INPUT_INVALID' USING ERRCODE='22023';END IF;
 IF p_evidence IS DISTINCT FROM 'STORAGE_OBJECT_ABSENT' THEN RAISE EXCEPTION 'RETENTION_EVIDENCE_INVALID' USING ERRCODE='22023';END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT account_id INTO account FROM private.retention_jobs WHERE id=p_job_id;
 IF account IS NULL THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(account));
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF NOT FOUND OR j.account_id IS DISTINCT FROM account THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
 IF NOT FOUND OR a.attempt_id IS DISTINCT FROM p_attempt_id OR a.account_id IS DISTINCT FROM j.account_id
 THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF a.state='PENDING' THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_DISPATCHED' USING ERRCODE='PT409';END IF;
 IF a.state='VERIFIED' THEN RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);END IF;
 PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE;
 IF private.retention_storage_authorized(j,a) IS NOT true THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 IF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path)
 THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_ABSENT' USING ERRCODE='55000';END IF;
 UPDATE private.retention_storage_actions SET state='VERIFIED',verified_at=clock_timestamp(),last_checked_at=clock_timestamp()
  WHERE id=a.id RETURNING * INTO a;
 UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp() WHERE id=j.id;
 RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);
END $function$;
