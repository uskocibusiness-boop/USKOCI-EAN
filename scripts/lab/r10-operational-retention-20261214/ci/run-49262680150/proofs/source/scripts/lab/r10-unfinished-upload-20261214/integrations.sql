-- Same retention/Storage owners, exact authorization, and fail-closed source admission.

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
 if m-ARRAY['needTerminal','legalConsent','agreementMessages','unfinishedUpload']-ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256']<>'{}'::jsonb
 or not(m ?& ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256'])
 or m->'schemaVersion' is distinct from '1'::jsonb or m->>'adapterVersion' is distinct from 'P3_AI_ABANDONED_UNBOUND_V1'
 or m->>'dataClass' is distinct from 'AI_VOLATILE' or m->>'dataset' is distinct from 'AI_ABANDONED_UNBOUND'
 or m->>'action' is distinct from 'DELETE' or m->>'trigger' is distinct from 'OBSERVED_ABANDONMENT'
 or jsonb_typeof(m->'retentionSeconds') is distinct from 'number' or (m->>'retentionSeconds')!~'^[1-9][0-9]{0,9}$'
 or coalesce(m->>'privacyDocumentId','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 or coalesce(m->>'privacyContentSha256','')!~'^[a-f0-9]{64}$' or coalesce(m->>'contentSha256','')!~'^[a-f0-9]{64}$'
 then return null;end if;
 if (m->>'retentionSeconds')::numeric>2147483647 then return null;end if;
 if encode(extensions.digest(convert_to((m-'contentSha256')::text,'UTF8'),'sha256'),'hex')<>m->>'contentSha256' then return null;end if;
 select * into privacy from private.legal_document_versions where id=(m->>'privacyDocumentId')::uuid and document_kind='PRIVACY'
 and is_active and published_at<=statement_timestamp() and effective_at<=statement_timestamp() and content_sha256=m->>'privacyContentSha256';
 if not found or not exists(select 1 from private.retention_data_classes where code='AI_VOLATILE' and active and required)
 or exists(select 1 from private.retention_data_classes d where d.active and d.required and not exists(select 1 from private.retention_policy_rules r where r.policy_id=p.id and r.data_class=d.code))
 then return null;end if;
 select jsonb_agg(to_jsonb(r) order by r.data_class) into rules from private.retention_policy_rules r where policy_id=p.id;
 binding:=jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'effectiveAt',p.effective_at,'counselReference',p.counsel_reference,
 'rules',rules,'execution',m,'privacy',jsonb_build_object('id',privacy.id,'contentSha256',privacy.content_sha256,'version',privacy.version_label));
 return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'retentionSeconds',m->'retentionSeconds',
 'sha256',encode(extensions.digest(convert_to(binding::text,'UTF8'),'sha256'),'hex'));
end $function$;

CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE i integer;j jsonb;r jsonb;consent jsonb;agreements jsonb;uploads jsonb;deleted integer:=0;needs integer:=0;deferred integer:=0;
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
 RETURN jsonb_build_object('deletedConversations',deleted,'deletedNeeds',needs,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','storageCleanup','TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA','legalConsent',consent,'agreementMessages',agreements,'unfinishedUploads',uploads);
END $function$;

CREATE OR REPLACE FUNCTION private.execute_retention_job(p_job_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare j private.retention_jobs;b jsonb;v jsonb;now_at timestamptz;code text;v_result jsonb;message_count integer:=0;account uuid;
begin
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=p_job_id AND dataset='MEDIA_UPLOAD_UNFINISHED') THEN
  RETURN private.execute_upload_retention_job(p_job_id,p_attempt_id);
 END IF;
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=p_job_id AND dataset='AGREEMENT_MESSAGES') THEN
  RETURN private.execute_agreement_retention_job(p_job_id,p_attempt_id);
 END IF;
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=p_job_id AND dataset='NEED_TERMINAL_UNAGREED') THEN
  RETURN private.execute_need_retention_job(p_job_id,p_attempt_id);
 END IF;

 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 select account_id into account from private.retention_jobs where id=p_job_id;if not found then raise exception 'RETENTION_JOB_NOT_FOUND';end if;
 -- Preserve immutable result replay; acquire the shared closure fence first.
 perform pg_advisory_xact_lock_shared(private.closure_account_key(account));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 select * into j from private.retention_jobs where id=p_job_id for update;
 if p_attempt_id is null or j.attempt_id<>p_attempt_id then raise exception 'RETENTION_ATTEMPT_STALE' using errcode='PT409';end if;
 if j.result is not null then return j.result||jsonb_build_object('idempotentReplay',true);end if;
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

CREATE OR REPLACE FUNCTION private.retention_storage_authorized(j private.retention_jobs, a private.retention_storage_actions)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;v jsonb;m private.owned_media_assets;
BEGIN
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN RETURN private.retention_upload_storage_authorized(j,a);END IF;
 IF j.dataset='AGREEMENT_MESSAGES' THEN RETURN private.retention_agreement_storage_authorized(j,a);END IF;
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

CREATE OR REPLACE FUNCTION private.retention_storage_path_retired(p_path text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.retention_storage_actions
  WHERE object_path=p_path AND first_dispatched_at IS NOT NULL)
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
  AND source_scope->>'objectPath'=p_path);
$function$;

CREATE OR REPLACE FUNCTION private.edge_worker_tick_v5(p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_base text;
  v_key text;
  v_workers jsonb := '{}'::jsonb;
  w record;
begin
  -- Close provider tickets older than the 24h receipt window even when
  -- Expo transport is disabled. The previous expiration lived only inside
  -- rpc_claim_push_transport, which an inactive transport never reaches.
  -- No new sends, claims, provider calls or ticket replays are created here.
  UPDATE public.notification_push_attempts a
     SET transport_state='UNKNOWN', outcome='FATAL',
         error_code='RECEIPT_UNAVAILABLE', lease_id=NULL, lease_until=NULL
   WHERE a.transport_state='TICKET_PENDING'
     AND a.ticket_received_at IS NOT NULL
     AND a.ticket_received_at <= p_at - interval '24 hours'
     AND (a.lease_until IS NULL OR a.lease_until <= p_at);
  select s.decrypted_secret into v_base from vault.decrypted_secrets s where s.name = 'uskoci_edge_base_url';
  select s.decrypted_secret into v_key from vault.decrypted_secrets s where s.name = 'uskoci_edge_worker_key';
  -- Only a Supabase project address over HTTPS, or the disposable local stack's own gateway.
  if v_base is null or v_base !~ '^(https://[a-z0-9]{20}\.supabase\.co|http://supabase_kong_[a-z0-9_-]+:8000)$' then
    return jsonb_build_object('kind', 'NOT_CONFIGURED', 'missing', 'BASE_URL');
  end if;
  -- The shape of a server key, a legacy JWT or a secret key (the length is checked apart: a regular expression
  -- repetition count cannot exceed 255). The key itself is never returned or logged.
  if v_key is null or length(v_key) not between 16 and 4096 or v_key !~ '^[A-Za-z0-9._~-]+$' then
    return jsonb_build_object('kind', 'NOT_CONFIGURED', 'missing', 'WORKER_KEY');
  end if;
  -- One call a minute per worker, and only when it has work. Every worker finishes or gives up inside
  -- 55 seconds, so two calls to the same worker never overlap. "Has work" may be wider than what a worker
  -- would take, never narrower: a wasted call is harmless, a skipped one leaves the work where it is.
  for w in
    select * from (values
      ('PUSH', 'uskoci-push-transport', '{"action":"tick"}'::jsonb,
        exists (select 1 from public.notification_deliveries d
                 where d.channel = 'PUSH' and d.push_started_at is null
                   and d.state in ('CREATED', 'QUEUED', 'FAILED_RETRYABLE'))
        or exists (select 1 from public.notification_push_attempts a
                    where a.transport_state in ('PENDING', 'RETRYABLE', 'SEND_LEASED', 'SEND_STARTED',
                                                'TICKET_PENDING', 'RECEIPT_LEASED'))),
      ('DATA_EXPORT', 'uskoci-data-export-worker', '{"action":"tick"}'::jsonb,
        (private.data_export_policy_binding() is not null
          and exists (select 1 from public.data_export_requests r
                       where r.export_revoked_at is null and r.status in ('REQUESTED', 'PROCESSING')))
        or exists (select 1 from private.data_export_artifacts x where x.cleanup_not_before <= p_at)),
      ('ACCOUNT_CLOSURE', 'uskoci-account-closure-worker', '{"action":"maintenance","maxSteps":8}'::jsonb,
        (private.closure_erasure_binding_v5() is not null
        and exists (select 1 from private.closure_executions_v5 e where e.state = 'EXECUTING'))
        or ((private.retention_need_binding() is not null or private.retention_agreement_binding() is not null or private.retention_upload_binding() is not null) and coalesce(private.retention_ai_source_ready(),false)
        and exists(select 1 from private.retention_storage_actions where state<>'VERIFIED')))
    ) x(worker, slug, body, has_work)
  loop
    if w.has_work then
      v_workers := v_workers || jsonb_build_object(w.worker, jsonb_build_object('requestId',
        net.http_post(
          url := v_base || '/functions/v1/' || w.slug,
          body := w.body,
          -- PKG-030a: on apikey. A secret key (sb_secret_) is not a JWT, so as a Bearer it never passes the gateway.
          headers := jsonb_build_object('Content-Type', 'application/json', 'apikey', v_key),
          timeout_milliseconds := 60000)));
    else
      v_workers := v_workers || jsonb_build_object(w.worker, 'IDLE');
    end if;
  end loop;
  return jsonb_build_object('kind', 'TICKED', 'workers', v_workers);
end
$function$;

CREATE OR REPLACE FUNCTION private.closure_blockers_v5(a uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare codes text[]:='{}';
begin
 if exists(select 1 from private.retention_holds where account_id=a and active) then codes:=array_append(codes,'RETENTION_HOLD');end if;
 if exists(select 1 from public.agreements where (requester_account_id=a or worker_account_id=a) and status not in('COMPLETED','CANCELLED')) then codes:=array_append(codes,'ACTIVE_AGREEMENT');end if;
 if exists(select 1 from public.needs where requester_account_id=a and status in('PUBLISHED','SELECTION','ACTIVE')) then codes:=array_append(codes,'OPEN_TASK');end if;
 if exists(select 1 from public.marketplace_responses where worker_account_id=a and status in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')) then codes:=array_append(codes,'ACTIVE_APPLICATION');end if;
 if exists(select 1 from private.ai_need_turn_commands where account_id=a and state='PROCESSING')
 or exists(select 1 from private.worker_ai_turns where account_id=a and state='PROCESSING')
 or exists(select 1 from private.ai_task_review_pre_evaluations where account_id=a and state='EVALUATING' and lease_expires_at>statement_timestamp())
 or exists(select 1 from private.qa_ai_commands where account_id=a and state='PROCESSING')
 or exists(select 1 from private.retention_jobs where account_id=a and(status='CLAIMED'
  or(dataset='MEDIA_UPLOAD_UNFINISHED' and status<>'SUCCEEDED')))
 -- A committed retirement keeps the same owner through physical absence and
 -- fixed-row minimization. Closure must not orphan a WAITING Storage action.
 or exists(select 1 from public.data_export_requests where account_id=a and status='PROCESSING') then codes:=array_append(codes,'PENDING_WORKFLOW');end if;
 if exists(select 1 from private.owned_media_assets where account_id=a and dispatch_state='DISPATCHING')
 -- WI-12 / F-329: an unverified export artifact is settled once its producer lease is over, no cleanup is in flight and
 -- cleanup confirmed the object deleted. Before, such an artifact blocked closure forever. A late upload of that exact path
 -- still lands in data-export-artifacts under the owner prefix and is removed by the closure storage inventory.
 or exists(select 1 from private.data_export_artifacts where account_id=a and verified_at is null
  and not (deleted_at is not null and cleanup_deleted is true and cleanup_lease_until is null and lease_until<=statement_timestamp()))
  then codes:=array_append(codes,'STORAGE_PRODUCER_UNSETTLED');end if;
 -- A foreign bucket or a legacy object without an authoritative owner-prefix
 -- cannot become an arbitrary service-role deletion target.
 if exists(select 1 from storage.objects where (owner_id=a::text or split_part(name,'/',1)=a::text)
 and (bucket_id not in('profile-media','data-export-artifacts','agreement-voice') or split_part(name,'/',1)<>a::text or name~'(^|/)[.][.](/|$)' or strpos(name,chr(92))>0)) then codes:=array_append(codes,'STORAGE_INVENTORY_UNSUPPORTED');end if;
 if private.media_owner_protected_v5(a) then codes:=array_append(codes,'MEDIA_EVIDENCE_POLICY_NOT_READY');end if;
 if exists(select 1 from private.support_cases_v5 where account_id=a) then codes:=array_append(codes,'SUPPORT_RETENTION_POLICY_NOT_READY');end if;
 if exists(select 1 from private.agreement_photo_uploads_v5 where account_id=a and dispatch_state='DISPATCHING')
 or exists(select 1 from private.agreement_voice_uploads_v1 where account_id=a and dispatch_state='DISPATCHING')
 or exists(select 1 from private.group_media_uploads_v5 where account_id=a and dispatch_state='DISPATCHING' and dispatch_deadline>statement_timestamp()) then codes:=array_append(codes,'MEDIA_UPLOAD_PENDING');end if;
 return codes;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_asset_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- One exact periodic row certificate, minted by the fixed-patch private
 -- executor in this same backend/transaction. Caller roles or GUCs are not authority.
 IF TG_OP IN('UPDATE','DELETE') AND(private.retention_agreement_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END)
  OR private.retention_upload_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END)) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 perform pg_advisory_xact_lock(private.media_evidence_key_v5(old.account_id));
 if tg_op='DELETE' then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if(new.id,new.account_id,new.agreement_id,new.agreement_version,new.client_request_id,new.attempt_id,new.input_sha256,new.input_bytes,new.input_type,new.admitted_at,new.created_at)
 is distinct from(old.id,old.account_id,old.agreement_id,old.agreement_version,old.client_request_id,old.attempt_id,old.input_sha256,old.input_bytes,old.input_type,old.admitted_at,old.created_at)
 or(old.storage_path is not null and(new.storage_path,new.sanitized_sha256,new.width,new.height,new.byte_size) is distinct from(old.storage_path,old.sanitized_sha256,old.width,old.height,old.byte_size))
 or(old.attached_message_id is not null and(new.attached_message_id,new.state) is distinct from(old.attached_message_id,old.state))
 or(old.cancelled_at is not null and(new.cancelled_at,new.state) is distinct from(old.cancelled_at,old.state))
 or(old.dispatch_state='SETTLED' and(new.dispatch_state,new.dispatch_outcome) is distinct from(old.dispatch_state,old.dispatch_outcome))
 or(old.dispatch_state='DISPATCHING' and new.dispatch_state='NOT_DISPATCHED')
 or(old.state='FAILED' and new.state not in('FAILED','CANCELLED'))
 or(old.state='READY' and new.state not in('READY','CANCELLED'))
 or(old.state='STAGED' and new.state='PROCESSING')
 then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if new.attached_message_id is not null and not exists(select 1 from public.agreement_messages m where m.id=new.attached_message_id
  and m.sender_account_id=new.account_id and m.agreement_id=new.agreement_id and m.agreement_version=new.agreement_version and new.id=any(m.photo_asset_ids))
 then raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode='55000';end if;
 return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_asset_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- One exact periodic row certificate, minted by the fixed-patch private
 -- executor in this same backend/transaction. Caller roles or GUCs are not authority.
 IF TG_OP IN('UPDATE','DELETE') AND(private.retention_agreement_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END)
  OR private.retention_upload_mutation_allowed(TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END)) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

  -- The account-closure erasure certificate (one locked row, one fixed patch, inside the service-owned SQL transaction) is the only way past this guard.
  if auth.role() = 'service_role' then
    if tg_op in ('UPDATE', 'DELETE') and private.closure_redaction_allowed_v5(tg_relid, tg_op, to_jsonb(old), case when tg_op = 'UPDATE' then to_jsonb(new) else null end) then
      if tg_op = 'DELETE' then return old; end if;
      return new;
    end if;
  end if;
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(old.account_id));
  if tg_op = 'DELETE' then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000'; end if;
  if (new.id, new.account_id, new.agreement_id, new.agreement_version, new.client_request_id, new.attempt_id, new.input_sha256, new.input_bytes, new.input_type, new.admitted_at, new.created_at)
     is distinct from (old.id, old.account_id, old.agreement_id, old.agreement_version, old.client_request_id, old.attempt_id, old.input_sha256, old.input_bytes, old.input_type, old.admitted_at, old.created_at)
     or (old.storage_path is not null and (new.storage_path, new.validated_sha256, new.byte_size, new.duration_ms) is distinct from (old.storage_path, old.validated_sha256, old.byte_size, old.duration_ms))
     or (old.attached_message_id is not null and (new.attached_message_id, new.state) is distinct from (old.attached_message_id, old.state))
     or (old.cancelled_at is not null and (new.cancelled_at, new.state) is distinct from (old.cancelled_at, old.state))
     or (old.dispatch_state = 'SETTLED' and (new.dispatch_state, new.dispatch_outcome) is distinct from (old.dispatch_state, old.dispatch_outcome))
     or (old.dispatch_state = 'DISPATCHING' and new.dispatch_state = 'NOT_DISPATCHED')
     or (old.state = 'FAILED' and new.state not in ('FAILED','CANCELLED'))
     or (old.state = 'READY' and new.state not in ('READY','CANCELLED'))
     or (old.state = 'STAGED' and new.state = 'PROCESSING') then
    raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000';
  end if;
  if new.attached_message_id is not null and not exists(select 1 from public.agreement_messages m where m.id = new.attached_message_id
      and m.sender_account_id = new.account_id and m.agreement_id = new.agreement_id and m.agreement_version = new.agreement_version and m.voice_asset_id = new.id) then
    raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode = '55000';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_storage_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_photo_uploads_v5;e private.closure_executions_v5;begin
 if old.bucket_id<>'profile-media' or split_part(old.name,'/',2)<>'agreement-v5' then return case when tg_op='DELETE' then old else new end;end if;
 select * into a from private.agreement_photo_uploads_v5 where storage_path=old.name;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if tg_op='UPDATE' then
  if(to_jsonb(new)-array['last_accessed_at']) is distinct from(to_jsonb(old)-array['last_accessed_at']) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 -- Periodic content retention and account closure both require their own
 -- exact dispatched object authority; neither grants a general delete bypass.
 IF private.retention_agreement_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id)
 OR private.retention_upload_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id) THEN RETURN OLD;END IF;
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE' and c.state='DISPATCHED' and c.bucket=old.bucket_id and c.object_path=old.name;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if (e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1'
  and private.closure_erasure_media_protected_v5(a.account_id,old.name))
  or (e.binding->>'adapterVersion' is distinct from 'OWNER_AF_D22_EVENT_ERASURE_V1'
   and (exists(select 1 from private.media_evidence_refs_v5 where asset_id=a.id)
    or exists(select 1 from private.retention_holds where account_id=a.account_id and active)))
 then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_storage_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1; e private.closure_executions_v5;
begin
  if old.bucket_id <> 'agreement-voice' or split_part(old.name,'/',2)='group-voice-v5' then return case when tg_op = 'DELETE' then old else new end; end if;
  select * into a from private.agreement_voice_uploads_v1 where storage_path = old.name;
  if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000'; end if;
  if tg_op = 'UPDATE' then
    if (to_jsonb(new) - array['last_accessed_at']) is distinct from (to_jsonb(old) - array['last_accessed_at']) then
      raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000';
    end if;
    return new;
  end if;
  IF private.retention_agreement_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id)
 OR private.retention_upload_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id) THEN RETURN OLD;END IF;
  perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
  select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation = x.generation and c.account_id = x.account_id
    where x.account_id = a.account_id and x.state = 'EXECUTING' and c.kind = 'STORAGE_DELETE' and c.state = 'DISPATCHED' and c.bucket = old.bucket_id and c.object_path = old.name;
  if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000'; end if;
  perform private.closure_assert_current_v5(e);
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
  -- Only an account-wide hold refuses (it is also a hard closure blocker); a hold scoped to one AI conversation never protects a voice object.
  if exists(select 1 from private.retention_holds where account_id = a.account_id and active and conversation_id is null) then
    raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode = '55000';
  end if;
  return old;
end $function$;

CREATE OR REPLACE FUNCTION private.group_media_storage_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.group_media_uploads_v5;e private.closure_executions_v5;b text;p text;
begin
 b:=case when tg_op='INSERT' then new.bucket_id else old.bucket_id end;
 p:=case when tg_op='INSERT' then new.name else old.name end;
 if not((b='profile-media' and split_part(p,'/',2)='group-photo-v5')or(b='agreement-voice' and split_part(p,'/',2)='group-voice-v5')) then return case when tg_op='DELETE' then old else new end;end if;
 select * into a from private.group_media_uploads_v5 where storage_path=p;
 if found and tg_op='INSERT' then
  perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
  select * into a from private.group_media_uploads_v5 where id=a.id for update;
 end if;
 if not found or b is distinct from (case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if tg_op='INSERT' then
  -- Client roles are denied by the restrictive policy. Storage's own service connection
  -- may omit request JWT claims, so the immutable admitted dispatch is the SQL authority.
  if a.dispatch_state<>'DISPATCHING' or a.dispatch_deadline<=clock_timestamp() or private.closure_account_restricted(a.account_id) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 elsif tg_op='UPDATE' then
  if(to_jsonb(new)-array['last_accessed_at']) is distinct from(to_jsonb(old)-array['last_accessed_at']) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 IF private.retention_agreement_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id)
 OR private.retention_upload_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id) THEN RETURN OLD;END IF;
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE' and c.state='DISPATCHED' and c.bucket=b and c.object_path=p;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if private.closure_erasure_media_protected_v5(a.account_id,p) then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_retention_storage_action_service()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE candidate record;j private.retention_jobs;a private.retention_storage_actions;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 IF private.retention_need_binding() IS NULL AND private.retention_agreement_binding() IS NULL AND private.retention_upload_binding() IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');END IF;
 FOR candidate IN SELECT a0.id,a0.account_id,a0.job_id FROM private.retention_storage_actions a0
  JOIN private.retention_jobs j0 ON j0.id=a0.job_id
  WHERE a0.state<>'VERIFIED' AND j0.status='WAITING' AND j0.last_code='STORAGE_PENDING'
   AND NOT private.closure_account_restricted(a0.account_id)
  ORDER BY coalesce(a0.last_checked_at,a0.created_at),a0.id LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id)) THEN CONTINUE;END IF;
  IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||candidate.account_id::text,0)) THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE id=candidate.job_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE;END IF;
  IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
   IF NOT private.retention_upload_lock(j.media_relation,j.media_asset_id) THEN CONTINUE;END IF;
  ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
   IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN CONTINUE;END IF;
  ELSE
   PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
  IF NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(j.account_id)) THEN CONTINUE;END IF;
  SELECT * INTO a FROM private.retention_storage_actions WHERE id=candidate.id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR a.state='VERIFIED' THEN CONTINUE;END IF;
  IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
   IF a.asset_id IS DISTINCT FROM j.media_asset_id OR private.retention_upload_document(j.media_relation,j.media_asset_id) IS NULL THEN CONTINUE;END IF;
  ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
   IF NOT private.retention_agreement_storage_lock_asset(j,a) THEN CONTINUE;END IF;
  ELSE
   PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE SKIP LOCKED;
   IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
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

CREATE OR REPLACE FUNCTION public.rpc_dispatch_retention_storage_action_service(p_job_id uuid, p_action_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
 -- A verified action remains an immutable receipt after its upload row has
 -- been minimized. Replaying it creates no new dispatch or mutation authority.
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' AND j.status='SUCCEEDED' THEN
  SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
  IF NOT FOUND OR a.account_id IS DISTINCT FROM j.account_id OR a.attempt_id IS DISTINCT FROM p_attempt_id
  THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
  IF a.state<>'VERIFIED' THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
  RETURN jsonb_build_object('admitted',false,'action',private.retention_storage_document(a,j));
 END IF;
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
  IF NOT private.retention_upload_lock(j.media_relation,j.media_asset_id) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
  IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSE PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;END IF;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
 IF NOT FOUND OR a.attempt_id IS DISTINCT FROM p_attempt_id OR a.account_id IS DISTINCT FROM j.account_id
 THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF a.state='VERIFIED' THEN RETURN jsonb_build_object('admitted',false,'action',private.retention_storage_document(a,j));END IF;
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
  IF a.asset_id IS DISTINCT FROM j.media_asset_id OR private.retention_upload_document(j.media_relation,j.media_asset_id) IS NULL THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
  IF NOT private.retention_agreement_storage_lock_asset(j,a) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSE PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE;END IF;
 IF private.retention_storage_authorized(j,a) IS NOT true THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 IF a.state='PENDING' THEN
  UPDATE private.retention_storage_actions SET state='DISPATCHED',first_dispatched_at=coalesce(first_dispatched_at,clock_timestamp()),
   dispatched_at=clock_timestamp(),last_checked_at=clock_timestamp()
   WHERE id=a.id RETURNING * INTO a;admitted:=true;
 END IF;
 RETURN jsonb_build_object('admitted',admitted,'action',private.retention_storage_document(a,j));
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_retention_storage_action_service(p_job_id uuid, p_action_id uuid, p_attempt_id uuid, p_evidence text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
 -- A verified action remains an immutable receipt after its upload row has
 -- been minimized. Replaying it creates no new dispatch or mutation authority.
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' AND j.status='SUCCEEDED' THEN
  SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
  IF NOT FOUND OR a.account_id IS DISTINCT FROM j.account_id OR a.attempt_id IS DISTINCT FROM p_attempt_id
  THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
  IF a.state<>'VERIFIED' THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
  RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);
 END IF;
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
  IF NOT private.retention_upload_lock(j.media_relation,j.media_asset_id) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
  IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSE PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;END IF;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
 IF NOT FOUND OR a.attempt_id IS DISTINCT FROM p_attempt_id OR a.account_id IS DISTINCT FROM j.account_id
 THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF a.state='PENDING' THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_DISPATCHED' USING ERRCODE='PT409';END IF;
 IF a.state='VERIFIED' THEN RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);END IF;
 IF j.dataset='MEDIA_UPLOAD_UNFINISHED' THEN
  IF a.asset_id IS DISTINCT FROM j.media_asset_id OR private.retention_upload_document(j.media_relation,j.media_asset_id) IS NULL THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSIF j.dataset='AGREEMENT_MESSAGES' THEN
  IF NOT private.retention_agreement_storage_lock_asset(j,a) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSE PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE;END IF;
 IF private.retention_storage_authorized(j,a) IS NOT true THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 IF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path)
 THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_ABSENT' USING ERRCODE='55000';END IF;
 UPDATE private.retention_storage_actions SET state='VERIFIED',verified_at=clock_timestamp(),last_checked_at=clock_timestamp()
  WHERE id=a.id RETURNING * INTO a;
 UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp() WHERE id=j.id;
 RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;n jsonb;l jsonb;g jsonb;u jsonb;s boolean;unsupported jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000';END IF;
 b:=private.retention_execution_binding();n:=private.retention_need_binding();l:=private.retention_legal_consent_binding();g:=private.retention_agreement_binding();u:=private.retention_upload_binding();s:=coalesce(private.retention_ai_source_ready(),false);
 SELECT coalesce(jsonb_agg(code ORDER BY code),'[]'::jsonb) INTO unsupported FROM private.retention_data_classes
  WHERE active AND code NOT IN('AI_VOLATILE','NEED_PUBLIC','LEGAL_CONSENT','AGREEMENT_MESSAGES','MEDIA_OBJECTS');
 RETURN jsonb_build_object('engineVersion','R10_RETENTION_V5','executionAdmitted',s AND (b IS NOT NULL OR n IS NOT NULL OR l IS NOT NULL OR g IS NOT NULL OR u IS NOT NULL),
  'policyVersion',b->>'policyVersion','datasets',jsonb_build_array(
   jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',s AND b IS NOT NULL,
    'reason',CASE WHEN b IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','NEED_TERMINAL_UNAGREED','dataClass','NEED_PUBLIC','action','DELETE','ready',s AND n IS NOT NULL,
    'reason',CASE WHEN n IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','LEGAL_CONSENT_CLOSED','dataClass','LEGAL_CONSENT','action','DELETE','ready',s AND l IS NOT NULL,
    'reason',CASE WHEN l IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','AGREEMENT_MESSAGES','dataClass','AGREEMENT_MESSAGES','action','REDACT_CONTENT_AND_DELETE_MEDIA',
    'scope','PROVEN_COMPLETED_ONLY','calendarYears',1,'calendarZone','UTC','ready',s AND g IS NOT NULL,
    'reason',CASE WHEN g IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','MEDIA_UPLOAD_UNFINISHED','dataClass','MEDIA_OBJECTS','action','DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT',
    'scope','PROCESSING_STAGED_ONLY','retentionSeconds',86400,'ready',s AND u IS NOT NULL,
    'reason',CASE WHEN u IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END)),
  'unsupportedDataClasses',unsupported,'storageCleanup','TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA');
END $function$;

CREATE OR REPLACE FUNCTION private.closure_source_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(private.closure_schema_digest_v5_139()||':'||private.closure_erasure_program_digest_v5()||':'||private.agreement_invalidation_surface_v1()||':'||private.agreement_voice_surface_v1()||':'||string_agg(signature||':'||md5(p.prosrc),E'\n' order by signature),'UTF8'),'sha256'),'hex')
 from unnest(array['private.retention_upload_binding()','private.retention_upload_document(text,uuid)','private.retention_upload_candidate(text,uuid)','private.retention_upload_blocker(jsonb)','private.retention_upload_lock(text,uuid)','private.retention_upload_retired(text,uuid)','private.retention_upload_project(text,jsonb)','private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_upload_row_fence()','private.retention_upload_apply_row(uuid)','private.claim_upload_retention_job(uuid)','private.execute_upload_retention_job(uuid,uuid)','private.retention_upload_maintenance(integer)','private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_upload_storage_delete_allowed(text,text,uuid)','private.media_asset_document(private.owned_media_assets)','public.rpc_claim_media_upload_service(uuid,text,uuid,uuid,text,integer,text)','public.rpc_stage_media_upload_service(uuid,uuid,uuid,text,integer,integer,integer)','public.rpc_dispatch_media_upload_service(uuid,uuid,uuid)','public.rpc_settle_media_upload_service(uuid,uuid,text,text)','public.rpc_complete_media_upload_service(uuid,uuid,text)','public.rpc_fail_media_upload_service(uuid,uuid,uuid)','public.rpc_cancel_media_upload(uuid,uuid)','public.rpc_discard_profile_avatar(uuid)','private.agreement_execution_cancelled_clock_v1()','private.agreement_cancellation_facts_v1(uuid)','private.retention_agreement_binding()','private.retention_agreement_candidate(uuid,uuid,uuid)','private.retention_agreement_lock(uuid,uuid,uuid)','private.retention_agreement_held(jsonb)','private.retention_agreement_assets(private.retention_jobs)','private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean)','private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_agreement_apply_row(uuid,regclass,uuid)','private.claim_agreement_retention_job(uuid)','private.execute_agreement_retention_job(uuid,uuid)','private.retention_agreement_maintenance(integer)','private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_delete_allowed(text,text,uuid)','private.ai_task_review_immutable()','private.claim_need_retention_job(uuid)','private.claim_retention_job(uuid)','private.dispatch_match_fact_capture_v1()','private.edge_worker_tick_v5(timestamp with time zone)','private.execute_need_retention_job(uuid,uuid)','private.execute_retention_job(uuid,uuid)','private.guard_ai_fact_schema()','private.guard_ai_fact_write()','private.guard_media_evidence_asset_v5()','private.guard_need_edit_base_marker()','private.guard_need_write()','private.guard_profile_write()','private.guard_remaining_search_close_fields()','private.guard_retention_ai_origin()','private.reject_need_publication_decision_mutation()','private.retention_assert_media_path_available(text)','private.retention_execution_binding()','private.retention_legal_consent_binding()','private.retention_legal_consent_maintenance(integer)','public.rpc_accept_legal_bundle(text)','public.rpc_accept_reviewed_legal_bundle(text,text,text)','private.closure_assert_open(uuid,uuid)','private.closure_account_key(uuid)','private.closure_account_restricted(uuid)','private.retention_maintenance(integer)','private.retention_need_account_held(uuid)','private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)','private.retention_need_binding()','private.retention_need_candidate(uuid,timestamp with time zone)','private.retention_need_conversation_held(uuid,uuid)','private.retention_need_conversations(uuid)','private.retention_need_ids(jsonb,text)','private.retention_need_media_exclusive(uuid,uuid)','private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_need_patch(text,jsonb,text)','private.retention_need_relations()','private.retention_need_row_blocker(private.retention_jobs,text,jsonb)','private.retention_need_scope(text)','private.retention_need_scope_snapshot(uuid,jsonb)','private.retention_need_terminal_clock()','private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)','private.retention_storage_path_retired(text)','private.retention_storage_write_fence()','private.set_updated_at()','public.rpc_ai_need_review_v2(uuid)','public.rpc_claim_retention_storage_action_service()','public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)','public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)','public.rpc_get_ai_confirmed_pin_state(uuid)','public.rpc_get_need_location_review(uuid)','public.rpc_get_retention_execution_status()','public.rpc_read_task(uuid)','public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)','rls_private.retention_need_source_visible(uuid)','private.data_export_descriptor(uuid,uuid)','private.data_export_lock(uuid,uuid,boolean)','private.data_export_maintenance(integer)','private.data_export_part_document(private.data_export_artifacts)','private.revoke_data_export_receipt(uuid,uuid)','public.rpc_authorize_data_export_download(uuid,uuid)','public.rpc_claim_data_export(uuid,uuid)','public.rpc_claim_data_export_cleanup(uuid,uuid)','public.rpc_complete_data_export(uuid,uuid,bigint,text)','public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','public.rpc_confirm_data_export_download(uuid,uuid)','public.rpc_fail_data_export(uuid,uuid,text,boolean)','public.rpc_get_data_export_status()','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','public.rpc_renew_data_export_lease(uuid,uuid)','public.rpc_request_data_export(text)','public.rpc_resolve_data_export_download(uuid,uuid,uuid)','private.capture_agreement_media_v5(uuid,integer,boolean)','private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)',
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
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=277
$function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array['private.retention_upload_binding()','private.retention_upload_document(text,uuid)','private.retention_upload_candidate(text,uuid)','private.retention_upload_blocker(jsonb)','private.retention_upload_lock(text,uuid)','private.retention_upload_retired(text,uuid)','private.retention_upload_project(text,jsonb)','private.retention_upload_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_upload_row_fence()','private.retention_upload_apply_row(uuid)','private.claim_upload_retention_job(uuid)','private.execute_upload_retention_job(uuid,uuid)','private.retention_upload_maintenance(integer)','private.retention_upload_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_upload_storage_delete_allowed(text,text,uuid)','private.agreement_photo_asset_guard_v5()','private.agreement_voice_asset_guard_v1()','private.agreement_photo_storage_guard_v5()','private.media_asset_document(private.owned_media_assets)','private.agreement_photo_document_v5(private.agreement_photo_uploads_v5)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','public.rpc_claim_media_upload_service(uuid,text,uuid,uuid,text,integer,text)','public.rpc_stage_media_upload_service(uuid,uuid,uuid,text,integer,integer,integer)','public.rpc_dispatch_media_upload_service(uuid,uuid,uuid)','public.rpc_settle_media_upload_service(uuid,uuid,text,text)','public.rpc_complete_media_upload_service(uuid,uuid,text)','public.rpc_fail_media_upload_service(uuid,uuid,uuid)','public.rpc_cancel_media_upload(uuid,uuid)','public.rpc_discard_profile_avatar(uuid)','public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','private.agreement_execution_cancelled_clock_v1()','private.agreement_cancellation_facts_v1(uuid)','private.retention_agreement_binding()','private.retention_agreement_candidate(uuid,uuid,uuid)','private.retention_agreement_lock(uuid,uuid,uuid)','private.retention_agreement_held(jsonb)','private.retention_agreement_assets(private.retention_jobs)','private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean)','private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_agreement_apply_row(uuid,regclass,uuid)','private.claim_agreement_retention_job(uuid)','private.execute_agreement_retention_job(uuid,uuid)','private.retention_agreement_maintenance(integer)','private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_delete_allowed(text,text,uuid)',
'private.ai_need_turn_status(uuid,uuid,uuid)','private.ai_task_review_immutable()','private.claim_need_retention_job(uuid)','private.dispatch_match_fact_capture_v1()','private.edge_worker_tick_v5(timestamp with time zone)','private.execute_need_retention_job(uuid,uuid)','private.guard_ai_fact_schema()','private.guard_ai_fact_write()','private.guard_media_evidence_asset_v5()','private.guard_need_edit_base_marker()','private.guard_need_write()','private.guard_profile_write()','private.guard_remaining_search_close_fields()','private.guard_retention_ai_origin()','private.reject_need_publication_decision_mutation()','private.retention_assert_media_path_available(text)','private.retention_legal_consent_binding()','private.retention_legal_consent_maintenance(integer)','public.rpc_accept_legal_bundle(text)','public.rpc_accept_reviewed_legal_bundle(text,text,text)','private.retention_maintenance(integer)','private.retention_need_account_held(uuid)','private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)','private.retention_need_binding()','private.retention_need_candidate(uuid,timestamp with time zone)','private.retention_need_conversation_held(uuid,uuid)','private.retention_need_conversations(uuid)','private.retention_need_ids(jsonb,text)','private.retention_need_media_exclusive(uuid,uuid)','private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_need_patch(text,jsonb,text)','private.retention_need_relations()','private.retention_need_row_blocker(private.retention_jobs,text,jsonb)','private.retention_need_scope(text)','private.retention_need_scope_snapshot(uuid,jsonb)','private.retention_need_terminal_clock()','private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)','private.retention_storage_path_retired(text)','private.retention_storage_write_fence()','private.set_updated_at()','public.rpc_ai_need_review_v2(uuid)','public.rpc_claim_retention_storage_action_service()','public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)','public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)','public.rpc_get_need_location_review(uuid)','public.rpc_get_retention_execution_status()','public.rpc_read_task(uuid)','public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)','rls_private.retention_need_source_visible(uuid)',  'private.data_export_descriptor(uuid,uuid)',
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

CREATE OR REPLACE FUNCTION private.retention_need_row_blocker(j private.retention_jobs, r text, t jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
  IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
   AND media_relation=r AND media_asset_id=(t->>'id')::uuid AND status<>'SUCCEEDED')
  THEN RETURN 'PRODUCER_UNSETTLED';END IF;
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
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'
  AND media_relation=r AND media_asset_id=a.asset_id AND status<>'SUCCEEDED')
 THEN RETURN 'PRODUCER_UNSETTLED';END IF;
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
