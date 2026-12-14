CREATE OR REPLACE FUNCTION private.retention_upload_binding()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;m jsonb;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 SELECT retention_execution->'unfinishedUpload' INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF m IS DISTINCT FROM '{"schemaVersion":1,"adapterVersion":"R53_UNFINISHED_UPLOAD_V1","dataset":"MEDIA_UPLOAD_UNFINISHED","dataClass":"MEDIA_OBJECTS","action":"DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT","trigger":"SERVER_UPLOAD_ADMISSION","retentionSeconds":86400,"scope":"PROCESSING_STAGED_ONLY"}'::jsonb
 OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes WHERE code='MEDIA_OBJECTS' AND active AND required)
 OR NOT EXISTS(SELECT 1 FROM private.retention_policy_rules WHERE policy_id=(b->>'policyId')::uuid AND data_class='MEDIA_OBJECTS')
 THEN RETURN NULL;END IF;
 RETURN b||jsonb_build_object('dataset','MEDIA_UPLOAD_UNFINISHED','retentionSeconds',86400);
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_document(r text,aid uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE d jsonb;
BEGIN
 IF r IS NULL OR r NOT IN('private.owned_media_assets','private.agreement_photo_uploads_v5',
  'private.agreement_voice_uploads_v1','private.group_media_uploads_v5') OR aid IS NULL THEN RETURN NULL;END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1',r::regclass) INTO d USING aid;
 RETURN d;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_candidate(r text,aid uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE d jsonb;material jsonb;own uuid;parties uuid[];clock_at timestamptz;due_at timestamptz;bucket text;expected_path text;
 a public.agreements;g private.group_conversations_v5;
BEGIN
 d:=private.retention_upload_document(r,aid);
 IF d IS NULL OR d->>'state' NOT IN('PROCESSING','STAGED') THEN RETURN NULL;END IF;
 own:=(d->>'account_id')::uuid;parties:=ARRAY[own];
 clock_at:=(CASE WHEN r='private.owned_media_assets' THEN d->>'created_at' ELSE d->>'admitted_at' END)::timestamptz;
 IF clock_at IS NULL OR NOT isfinite(clock_at) THEN RETURN NULL;END IF;
 due_at:=clock_at+interval '86400 seconds';
 IF r='private.owned_media_assets' THEN
  IF d->>'scope'='TASK' THEN
   IF NOT EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=(d->>'conversation_id')::uuid AND account_id=own
    AND purpose='NEED_INTAKE' AND fact_schema_version='NEED_FACT_V2') THEN RETURN NULL;END IF;
  ELSIF d->>'scope'='AVATAR' THEN
   IF NOT EXISTS(SELECT 1 FROM public.app_profiles WHERE id=(d->>'profile_id')::uuid AND account_id=own) THEN RETURN NULL;END IF;
  ELSE RETURN NULL;END IF;
  bucket:='profile-media';expected_path:=own::text||'/v5/'||aid::text||'/'||(d->>'sanitized_sha256')||'.jpg';
 ELSIF r IN('private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1') THEN
  SELECT * INTO a FROM public.agreements WHERE id=(d->>'agreement_id')::uuid;
  IF NOT FOUND OR own NOT IN(a.requester_account_id,a.worker_account_id)
   OR NOT EXISTS(SELECT 1 FROM public.agreement_versions WHERE agreement_id=a.id AND version=(d->>'agreement_version')::integer)
  THEN RETURN NULL;END IF;
  parties:=ARRAY[a.requester_account_id,a.worker_account_id];
  bucket:=CASE WHEN r='private.agreement_photo_uploads_v5' THEN 'profile-media' ELSE 'agreement-voice' END;
  expected_path:=own::text||CASE WHEN r='private.agreement_photo_uploads_v5' THEN '/agreement-v5/' ELSE '/agreement-voice-v1/' END
   ||aid::text||'/'||CASE WHEN r='private.agreement_photo_uploads_v5' THEN d->>'sanitized_sha256' ELSE d->>'validated_sha256' END
   ||CASE WHEN r='private.agreement_photo_uploads_v5' THEN '.jpg' ELSE '.m4a' END;
 ELSE
  SELECT * INTO g FROM private.group_conversations_v5 WHERE id=(d->>'group_id')::uuid;
  IF NOT FOUND OR(own<>g.requester_account_id AND NOT EXISTS(SELECT 1 FROM private.group_memberships_v5
   WHERE group_id=g.id AND account_id=own)) THEN RETURN NULL;END IF;
  parties:=ARRAY[own,g.requester_account_id];
  IF d->>'kind' NOT IN('PHOTO','VOICE') THEN RETURN NULL;END IF;
  bucket:=CASE d->>'kind' WHEN 'PHOTO' THEN 'profile-media' ELSE 'agreement-voice' END;
  expected_path:=own::text||CASE d->>'kind' WHEN 'PHOTO' THEN '/group-photo-v5/' ELSE '/group-voice-v5/' END
   ||aid::text||'/'||(d->>'sanitized_sha256')||CASE d->>'kind' WHEN 'PHOTO' THEN '.jpg' ELSE '.m4a' END;
 END IF;
 IF(d->>'storage_path' IS NOT NULL AND d->>'storage_path' IS DISTINCT FROM expected_path)
  OR(d->>'state'='STAGED' AND d->>'storage_path' IS NULL) THEN RETURN NULL;END IF;
 SELECT array_agg(DISTINCT value ORDER BY value) INTO parties FROM unnest(parties) AS u(value);
 material:=jsonb_build_object('schema','R53_UNFINISHED_UPLOAD_V1','relation',r,'assetId',aid,'accountId',own,
  'admittedAt',clock_at,'dueAt',due_at,'bucket',bucket,'objectPath',d->'storage_path','parties',to_jsonb(parties),'document',d);
 RETURN material||jsonb_build_object('sha256',encode(extensions.digest(material::text,'sha256'),'hex'),'due',due_at<=clock_timestamp());
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_blocker(v jsonb)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE own uuid;aid uuid;d jsonb;p text;cid uuid;
BEGIN
 IF v IS NULL THEN RETURN 'SOURCE_CHANGED';END IF;
 own:=(v->>'accountId')::uuid;aid:=(v->>'assetId')::uuid;d:=v->'document';p:=v->>'objectPath';
 cid:=CASE WHEN v->>'relation'='private.owned_media_assets' AND d->>'scope'='TASK' THEN(d->>'conversation_id')::uuid END;
 IF private.closure_account_restricted(own) OR EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING')
 THEN RETURN 'SOURCE_CHANGED';END IF;
 -- Preserve one existing cleanup owner. A previously queued Need/Agreement
 -- action must finish its row before this unfinished-upload owner can retire it.
 IF p IS NOT NULL AND EXISTS(SELECT 1 FROM private.retention_storage_actions a
  JOIN private.retention_jobs j ON j.id=a.job_id
  WHERE a.account_id=own AND a.asset_id=aid AND a.object_path=p
   AND j.dataset IN('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES') AND j.status<>'SUCCEEDED')
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.account_id=own AND h.active
  AND(h.conversation_id IS NULL OR h.conversation_id=cid))
 OR EXISTS(SELECT 1 FROM private.media_evidence_refs_v5 WHERE asset_id=aid)
 OR EXISTS(SELECT 1 FROM private.media_evidence_gaps_v5 WHERE account_id=own)
 OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE account_id=own AND state='UNRESOLVED')
 THEN RETURN 'HELD';END IF;
 IF d->>'attached_message_id' IS NOT NULL OR d->>'avatar_apply_receipt' IS NOT NULL
 OR EXISTS(SELECT 1 FROM public.agreement_messages WHERE aid=ANY(photo_asset_ids) OR voice_asset_id=aid)
 OR EXISTS(SELECT 1 FROM private.group_messages_v5 WHERE media_asset_id=aid) THEN RETURN 'SHARED_REFERENCE';END IF;
 IF p IS NOT NULL AND(
  EXISTS(SELECT 1 FROM public.needs WHERE p=ANY(public_photo_paths))
  OR EXISTS(SELECT 1 FROM private.need_publication_decisions WHERE p=ANY(public_media_refs))
  OR EXISTS(SELECT 1 FROM public.app_profiles WHERE avatar_path=p
   OR jsonb_path_exists(portfolio,'$.** ? (@ == $path)',jsonb_build_object('path',p)))
  OR EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE fact_key='need.public_photo_paths'
   AND jsonb_path_exists(fact_value,'$.** ? (@ == $path)',jsonb_build_object('path',p)))
  OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5
   WHERE jsonb_path_exists(assets,'$.** ? (@ == $path)',jsonb_build_object('path',p)))
  OR EXISTS(SELECT 1 FROM private.owned_media_assets WHERE storage_path=p AND(v->>'relation'<>'private.owned_media_assets' OR id<>aid))
 ) THEN RETURN 'SHARED_REFERENCE';END IF;
 RETURN NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_lock(r text,aid uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE v jsonb;d jsonb;own uuid;u uuid;locked jsonb;
BEGIN
 v:=private.retention_upload_candidate(r,aid);IF v IS NULL THEN RETURN false;END IF;
 own:=(v->>'accountId')::uuid;d:=v->'document';
 FOR u IN SELECT value::uuid FROM jsonb_array_elements_text(v->'parties') ORDER BY value LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(u))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||u::text,0)) THEN RETURN false;END IF;
 END LOOP;
 IF r='private.owned_media_assets' THEN
  IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:media-upload:'||own::text||':'||(d->>'client_request_id'),130))
  THEN RETURN false;END IF;
  IF d->>'scope'='TASK' THEN
   PERFORM 1 FROM public.ai_conversations WHERE id=(d->>'conversation_id')::uuid AND account_id=own FOR UPDATE SKIP LOCKED;
  ELSE
   PERFORM 1 FROM public.app_profiles WHERE id=(d->>'profile_id')::uuid AND account_id=own FOR UPDATE SKIP LOCKED;
  END IF;
  IF NOT FOUND THEN RETURN false;END IF;
 ELSIF r IN('private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1') THEN
  IF r='private.agreement_photo_uploads_v5' THEN
   IF NOT pg_try_advisory_xact_lock(private.agreement_photo_key_v5(own)) THEN RETURN false;END IF;
  ELSE
   IF NOT pg_try_advisory_xact_lock(private.agreement_voice_key_v1(own)) THEN RETURN false;END IF;
  END IF;
  PERFORM 1 FROM public.agreements WHERE id=(d->>'agreement_id')::uuid FOR SHARE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
 ELSE
  PERFORM 1 FROM private.group_conversations_v5 WHERE id=(d->>'group_id')::uuid FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:group-media:'||own::text||':'||(d->>'client_request_id'),137))
  THEN RETURN false;END IF;
 END IF;
 IF NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(own)) THEN RETURN false;END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1 FOR UPDATE SKIP LOCKED',r::regclass) INTO locked USING aid;
 IF locked IS NULL THEN RETURN false;END IF;
 v:=private.retention_upload_candidate(r,aid);
 RETURN v IS NOT NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_retired(r text,aid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 -- A job is created only after the real24h clock and all scoped guards pass
 -- under producer/reference locks. Its opaque identity persists after cleanup.
 -- Retirement never reactivates merely because a policy or source later changes.
 SELECT EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
  AND media_relation=r AND media_asset_id=aid);
$function$;

CREATE OR REPLACE FUNCTION private.retention_upload_project(r text,d jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE p jsonb;
BEGIN
 IF d IS NULL OR NOT private.retention_upload_retired(r,(d->>'id')::uuid) THEN RETURN d;END IF;
 p:=jsonb_build_object('state','FAILED','storage_path',NULL,'byte_size',NULL,
  'dispatch_state','NOT_DISPATCHED','dispatch_outcome',NULL);
 CASE r
 WHEN 'private.owned_media_assets' THEN
  p:=p||jsonb_build_object('selected',false,'sanitized_sha256',NULL,'width',NULL,'height',NULL,
   'avatar_source_marker',NULL,'avatar_apply_receipt',NULL);
 WHEN 'private.agreement_photo_uploads_v5' THEN
  p:=p||jsonb_build_object('sanitized_sha256',NULL,'width',NULL,'height',NULL);
 WHEN 'private.agreement_voice_uploads_v1' THEN
  p:=p||jsonb_build_object('validated_sha256',NULL,'duration_ms',NULL,'failure_reason',NULL);
 WHEN 'private.group_media_uploads_v5' THEN
  p:=p||jsonb_build_object('sanitized_sha256',NULL,'width',NULL,'height',NULL,'duration_ms',NULL,
   'dispatch_deadline',NULL,'failure_reason',NULL);
 ELSE RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';
 END CASE;
 -- This is the public terminal view while physical absence is pending, and
 -- the same fixed physical patch after verification. Never invent CANCELLED,
 -- REJECTED, a user cancellation time, or an earlier input/admission identity.
 RETURN d||p;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_mutation_allowed(rel oid,op text,before_row jsonb,after_row jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;
BEGIN
 IF op<>'UPDATE' OR after_row IS NULL OR NOT(rel IN('private.owned_media_assets'::regclass,
  'private.agreement_photo_uploads_v5'::regclass,'private.agreement_voice_uploads_v1'::regclass,'private.group_media_uploads_v5'::regclass))
 THEN RETURN false;END IF;
 SELECT mutation_certificate INTO c FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED' AND status='CLAIMED'
  AND mutation_certificate->>'backendPid'=pg_backend_pid()::text AND mutation_certificate->>'transactionId'=txid_current()::text
  AND mutation_certificate->>'relationOid'=rel::text AND mutation_certificate->>'operation'=op
  AND mutation_certificate->>'beforeSha256'=encode(extensions.digest(before_row::text,'sha256'),'hex');
 RETURN FOUND AND c IS NOT NULL AND c->>'afterSha256'=encode(extensions.digest(after_row::text,'sha256'),'hex');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_row_fence()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE before_row jsonb:=to_jsonb(OLD);after_row jsonb:=CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END;
BEGIN
 IF private.retention_upload_mutation_allowed(TG_RELID,TG_OP,before_row,after_row)
 OR(NOT EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
   AND media_relation=TG_TABLE_SCHEMA||'.'||TG_TABLE_NAME AND media_asset_id=OLD.id AND status<>'SUCCEEDED')
  AND(private.retention_need_mutation_allowed(TG_RELID,TG_OP,before_row,after_row)
   OR private.retention_agreement_mutation_allowed(TG_RELID,TG_OP,before_row,after_row)))
 OR(auth.role()='service_role' AND private.closure_redaction_allowed_v5(TG_RELID,TG_OP,before_row,after_row))
 THEN IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;END IF;
 IF private.retention_upload_retired(TG_TABLE_SCHEMA||'.'||TG_TABLE_NAME,OLD.id) THEN
  RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_apply_row(jid uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;before_row jsonb;after_row jsonb;assignments text;changed integer;
BEGIN
 SELECT * INTO j FROM private.retention_jobs WHERE id=jid FOR UPDATE;
 IF NOT FOUND OR j.dataset<>'MEDIA_UPLOAD_UNFINISHED' OR j.status<>'CLAIMED' OR j.lease_until<=clock_timestamp()
 THEN RAISE EXCEPTION 'RETENTION_MUTATION_INVALID' USING ERRCODE='42501';END IF;
 b:=private.retention_upload_binding();v:=private.retention_upload_candidate(j.media_relation,j.media_asset_id);
 IF b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 OR NOT coalesce(private.retention_ai_source_ready(),false)
 OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256 OR v->'due' IS DISTINCT FROM 'true'::jsonb
 OR private.retention_upload_blocker(v) IS NOT NULL
 THEN RAISE EXCEPTION 'RETENTION_MUTATION_INVALID' USING ERRCODE='42501';END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1 FOR UPDATE',j.media_relation::regclass)
  INTO before_row USING j.media_asset_id;
 IF before_row IS DISTINCT FROM v->'document' THEN RETURN false;END IF;
 IF before_row->>'storage_path' IS NOT NULL AND(
  NOT EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND asset_id=j.media_asset_id
   AND bucket=v->>'bucket' AND object_path=before_row->>'storage_path' AND state='VERIFIED')
  OR EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=v->>'bucket' AND name=before_row->>'storage_path'))
 THEN RETURN false;END IF;
 after_row:=private.retention_upload_project(j.media_relation,before_row);
 IF after_row IS NULL OR after_row=before_row OR after_row->>'state'<>'FAILED' THEN RETURN false;END IF;
 UPDATE private.retention_jobs SET mutation_certificate=jsonb_build_object('backendPid',pg_backend_pid(),'transactionId',txid_current()::text,
  'relationOid',j.media_relation::regclass::oid::text,'operation','UPDATE',
  'beforeSha256',encode(extensions.digest(before_row::text,'sha256'),'hex'),
  'afterSha256',encode(extensions.digest(after_row::text,'sha256'),'hex')) WHERE id=j.id;
 SELECT string_agg(format('%1$I=x.%1$I',key),',' ORDER BY key) INTO assignments
  FROM jsonb_each(after_row) WHERE value IS DISTINCT FROM before_row->key;
 EXECUTE format('UPDATE %s t SET %s FROM jsonb_populate_record(NULL::%s,$3) x WHERE t.id=$1 AND to_jsonb(t)=$2',
  j.media_relation::regclass,assignments,j.media_relation::regclass) USING j.media_asset_id,before_row,after_row;
 GET DIAGNOSTICS changed=ROW_COUNT;
 UPDATE private.retention_jobs SET mutation_certificate=NULL WHERE id=j.id;
 RETURN changed=1;
END $function$;

CREATE OR REPLACE FUNCTION private.claim_upload_retention_job(p_account_id uuid DEFAULT NULL::uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;c record;v jsonb;j private.retention_jobs;token uuid;moment timestamptz;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 b:=private.retention_upload_binding();IF b IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');END IF;
 FOR c IN
  WITH due AS(
   SELECT 'private.owned_media_assets'::text relation_name,id,account_id,created_at admitted_at
    FROM private.owned_media_assets WHERE state IN('PROCESSING','STAGED') AND created_at<=statement_timestamp()-interval '86400 seconds'
   UNION ALL SELECT 'private.agreement_photo_uploads_v5',id,account_id,admitted_at FROM private.agreement_photo_uploads_v5
    WHERE state IN('PROCESSING','STAGED') AND admitted_at<=statement_timestamp()-interval '86400 seconds'
   UNION ALL SELECT 'private.agreement_voice_uploads_v1',id,account_id,admitted_at FROM private.agreement_voice_uploads_v1
    WHERE state IN('PROCESSING','STAGED') AND admitted_at<=statement_timestamp()-interval '86400 seconds'
   UNION ALL SELECT 'private.group_media_uploads_v5',id,account_id,admitted_at FROM private.group_media_uploads_v5
    WHERE state IN('PROCESSING','STAGED') AND admitted_at<=statement_timestamp()-interval '86400 seconds')
  SELECT d.*,coalesce(j0.next_attempt_at,'-infinity'::timestamptz) retry_at FROM due d
   LEFT JOIN private.retention_jobs j0 ON j0.dataset='MEDIA_UPLOAD_UNFINISHED' AND j0.media_relation=d.relation_name AND j0.media_asset_id=d.id
   WHERE(p_account_id IS NULL OR d.account_id=p_account_id) AND NOT private.closure_account_restricted(d.account_id)
    AND(j0.id IS NULL OR(j0.status<>'SUCCEEDED' AND coalesce(j0.next_attempt_at,'-infinity'::timestamptz)<=clock_timestamp()
     AND(j0.status<>'CLAIMED' OR j0.lease_until<=clock_timestamp())))
   ORDER BY retry_at,d.admitted_at,d.relation_name,d.id
 LOOP
  -- No pre-lock LIMIT: a protected/busy prefix cannot hide an independent
  -- due upload. The existing maintenance owner bounds actual claimed work.
  IF NOT private.retention_upload_lock(c.relation_name,c.id) THEN CONTINUE;END IF;
  v:=private.retention_upload_candidate(c.relation_name,c.id);
  IF v IS NULL OR v->'due' IS DISTINCT FROM 'true'::jsonb OR private.retention_upload_blocker(v) IS NOT NULL THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
   AND media_relation=c.relation_name AND media_asset_id=c.id FOR UPDATE;
  moment:=clock_timestamp();
  IF FOUND AND(j.status='SUCCEEDED' OR j.next_attempt_at>moment OR(j.status='CLAIMED' AND j.lease_until>moment)) THEN CONTINUE;END IF;
  token:=gen_random_uuid();
  IF j.id IS NULL THEN
   -- This committed row is also the permanent original-command retirement
   -- fence. It is created only after exact admission under all producer locks.
   INSERT INTO private.retention_jobs(account_id,media_relation,media_asset_id,dataset,phase,status,attempt_id,attempt_number,
    lease_until,policy_id,policy_sha256,source_sha256,source_scope,due_at)
   VALUES(c.account_id,c.relation_name,c.id,'MEDIA_UPLOAD_UNFINISHED','RETENTION_END','CLAIMED',token,1,
    moment+interval '120 seconds',(b->>'policyId')::uuid,b->>'sha256',v->>'sha256',v,(v->>'dueAt')::timestamptz)
   RETURNING * INTO j;
  ELSE
   UPDATE private.retention_jobs SET status='CLAIMED',attempt_id=token,attempt_number=attempt_number+1,
    lease_until=moment+interval '120 seconds',policy_id=(b->>'policyId')::uuid,policy_sha256=b->>'sha256',
    source_sha256=v->>'sha256',source_scope=v,due_at=(v->>'dueAt')::timestamptz,
    next_attempt_at=NULL,last_code=NULL,result=NULL,mutation_certificate=NULL,updated_at=moment WHERE id=j.id RETURNING * INTO j;
  END IF;
  RETURN jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,
   'dataset',j.dataset,'phase',j.phase,'policyVersion',b->>'policyVersion');
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.execute_upload_retention_job(p_job_id uuid,p_attempt_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;code text;v_result jsonb;finished boolean:=false;pending boolean:=false;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id AND dataset='MEDIA_UPLOAD_UNFINISHED';
 IF NOT FOUND OR j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 IF NOT private.retention_upload_lock(j.media_relation,j.media_asset_id) THEN
  RETURN jsonb_build_object('jobId',j.id,'dataset',j.dataset,'status','WAITING','code','SOURCE_CHANGED','idempotentReplay',false);
 END IF;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 b:=private.retention_upload_binding();v:=private.retention_upload_candidate(j.media_relation,j.media_asset_id);
 code:=CASE WHEN j.status<>'CLAIMED' OR j.lease_until<=clock_timestamp() THEN 'LEASE_EXPIRED'
  WHEN b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 THEN 'POLICY_CHANGED'
  WHEN NOT coalesce(private.retention_ai_source_ready(),false) OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256
   OR v->'due' IS DISTINCT FROM 'true'::jsonb THEN 'SOURCE_CHANGED'
  ELSE private.retention_upload_blocker(v) END;
 IF code IS NOT NULL THEN
  v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'status','BLOCKED','code',code,'idempotentReplay',false);
  UPDATE private.retention_jobs SET status='BLOCKED',last_code=code,result=v_result,mutation_certificate=NULL,
   next_attempt_at=clock_timestamp()+interval '60 seconds',updated_at=clock_timestamp() WHERE id=j.id;
  RETURN v_result;
 END IF;
 IF v->>'objectPath' IS NOT NULL THEN
  INSERT INTO private.retention_storage_actions(job_id,account_id,asset_id,bucket,object_path)
   VALUES(j.id,j.account_id,j.media_asset_id,v->>'bucket',v->>'objectPath') ON CONFLICT(job_id,bucket,object_path) DO NOTHING;
 END IF;
 pending:=EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND state<>'VERIFIED');
 IF NOT pending THEN finished:=private.retention_upload_apply_row(j.id);END IF;
 code:=CASE WHEN pending THEN 'STORAGE_PENDING' WHEN NOT finished THEN 'SOURCE_CHANGED' END;
 v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'phase',j.phase,
  'status',CASE WHEN finished THEN 'SUCCEEDED' ELSE 'WAITING' END,'code',code,
  'mediaRecordMinimized',finished,'storagePending',pending,'receiptPreserved',true,'idempotentReplay',false);
 UPDATE private.retention_jobs SET status=CASE WHEN finished THEN 'SUCCEEDED' ELSE 'WAITING' END,last_code=code,
  result=v_result,mutation_certificate=NULL,source_scope=CASE WHEN finished THEN source_scope-'document' ELSE source_scope END,
  next_attempt_at=CASE WHEN NOT finished THEN clock_timestamp()+interval '60 seconds' END,
  updated_at=clock_timestamp() WHERE id=j.id;
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_maintenance(p_batch integer DEFAULT 25)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE i integer;j jsonb;r jsonb;finished integer:=0;deferred integer:=0;
BEGIN
 FOR i IN 1..greatest(1,least(coalesce(p_batch,25),25)) LOOP
  j:=private.claim_upload_retention_job();IF j->>'kind'<>'CLAIMED' THEN EXIT;END IF;
  r:=private.execute_upload_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
  IF r->>'status'='SUCCEEDED' THEN finished:=finished+1;ELSE deferred:=deferred+1;END IF;
 END LOOP;
 RETURN jsonb_build_object('minimizedUploads',finished,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_storage_authorized(j private.retention_jobs,a private.retention_storage_actions)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;v jsonb;
BEGIN
 IF j.id IS NULL OR j.dataset IS DISTINCT FROM 'MEDIA_UPLOAD_UNFINISHED' OR j.phase IS DISTINCT FROM 'RETENTION_END'
 OR j.status IS DISTINCT FROM 'WAITING' OR j.last_code IS DISTINCT FROM 'STORAGE_PENDING'
 OR a.job_id IS DISTINCT FROM j.id OR a.account_id IS DISTINCT FROM j.account_id OR a.asset_id IS DISTINCT FROM j.media_asset_id
 THEN RETURN false;END IF;
 b:=private.retention_upload_binding();v:=private.retention_upload_candidate(j.media_relation,j.media_asset_id);
 RETURN b IS NOT NULL AND b->>'policyId'=j.policy_id::text AND b->>'sha256'=j.policy_sha256
  AND coalesce(private.retention_ai_source_ready(),false) AND v IS NOT NULL AND v->>'sha256'=j.source_sha256
  AND v->'due'='true'::jsonb AND v->>'accountId'=j.account_id::text
  AND v->>'bucket'=a.bucket AND v->>'objectPath'=a.object_path AND private.retention_upload_blocker(v) IS NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_upload_storage_delete_allowed(p_bucket text,p_path text,p_asset_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE j private.retention_jobs;a private.retention_storage_actions;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT j0.* INTO j FROM private.retention_storage_actions a0 JOIN private.retention_jobs j0 ON j0.id=a0.job_id
  WHERE j0.dataset='MEDIA_UPLOAD_UNFINISHED' AND a0.bucket=p_bucket AND a0.object_path=p_path AND a0.asset_id=p_asset_id
   AND a0.state='DISPATCHED' ORDER BY a0.created_at,a0.id LIMIT 1;
 IF NOT FOUND OR NOT private.retention_upload_lock(j.media_relation,j.media_asset_id) THEN RETURN false;END IF;
 SELECT * INTO j FROM private.retention_jobs WHERE id=j.id FOR UPDATE;
 SELECT * INTO a FROM private.retention_storage_actions WHERE job_id=j.id AND bucket=p_bucket AND object_path=p_path
  AND asset_id=p_asset_id AND state='DISPATCHED' FOR UPDATE;
 IF NOT FOUND THEN RETURN false;END IF;
 RETURN coalesce(private.retention_upload_storage_authorized(j,a),false);
END $function$;
