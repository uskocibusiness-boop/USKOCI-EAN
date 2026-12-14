CREATE OR REPLACE FUNCTION public.rpc_claim_account_closure_action_service(p_account_id uuid, p_generation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;a private.closure_actions_v5;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_generation is null then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 if not found then raise exception 'CLOSURE_GENERATION_STALE' using errcode='PT409';end if;
 if e.state='CLOSED' then return jsonb_build_object('kind','CLOSED','receipt',e.receipt);end if;
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then perform private.closure_erasure_assert_current_v5(e);else perform private.closure_assert_current_v5(e);end if;
 update private.closure_executions_v5 set last_checked_at=clock_timestamp() where account_id=e.account_id;
 -- A scoped evidence hold can defer an owned object at start. When that hold
 -- is legitimately resolved, schedule its same-path deletion before reopening
 -- relational steps. The unique generation/bucket/path identity preserves all
 -- prior VERIFIED and unknown outcomes and never creates a second dispatch.
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1'
 and not private.closure_auth_dispatched_v5(e.account_id) then
 insert into private.closure_actions_v5(generation,account_id,kind,bucket,object_path)
 select e.generation,e.account_id,'STORAGE_DELETE',x.bucket,x.path from (
  select bucket_id bucket,name path from storage.objects where split_part(name,'/',1)=e.account_id::text
  union select 'profile-media',storage_path from private.owned_media_assets where account_id=e.account_id and storage_path is not null
  union select 'profile-media',storage_path from private.agreement_photo_uploads_v5 where account_id=e.account_id and storage_path is not null
  union select 'agreement-voice',storage_path from private.agreement_voice_uploads_v1 where account_id=e.account_id and storage_path is not null
  union select case kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end,storage_path from private.group_media_uploads_v5 where account_id=e.account_id and storage_path is not null
  union select 'data-export-artifacts',case when export_part.i=0 then export_artifact.object_path else export_artifact.object_path||'.'||export_part.i::text||'.part' end
   from private.data_export_artifacts export_artifact cross join lateral generate_series(0,cardinality(export_artifact.part_sha256)-1) export_part(i)
   where export_artifact.account_id=e.account_id) x
 where x.bucket not in('profile-media','agreement-voice') or not private.closure_erasure_media_protected_v5(e.account_id,x.path)
 on conflict(generation,bucket,object_path) do nothing;
 end if;
 -- WI-12 / F-325: a STORAGE_DELETE admitted (DISPATCHED) whose worker stopped before the DELETE request leaves the object in place,
 -- and the worker never re-sends a destructive request for a DISPATCHED action: the step stayed CLOSURE_OUTCOME_UNKNOWN forever.
 -- After 15 minutes with the exact object still present, return it to PENDING under a new attempt. The next pass re-admits it
 -- (media protection re-checked) and re-sends the same exact-path delete; deleting one path twice is idempotent and the old
 -- attempt can no longer complete. AUTH_IDENTITY_ERASE and RELATIONAL_REDACT are not touched.
 update private.closure_actions_v5 x set state='PENDING',dispatched_at=null,attempt_id=gen_random_uuid()
  where x.generation=e.generation and x.kind='STORAGE_DELETE' and x.state='DISPATCHED' and x.dispatched_at<=clock_timestamp()-interval '15 minutes'
   and exists(select 1 from storage.objects o where o.bucket_id=x.bucket and o.name=x.object_path);
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and not exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED')
 and not private.closure_auth_dispatched_v5(e.account_id) then perform private.closure_erasure_refresh_steps_v5(e);end if;
 select * into a from private.closure_actions_v5 where generation=e.generation and state<>'VERIFIED' order by case kind when 'STORAGE_DELETE' then 0 when 'RELATIONAL_REDACT' then 1 else 2 end,id limit 1;
 if not found then return jsonb_build_object('kind','FINALIZE','accountId',e.account_id,'generation',e.generation);end if;
 if a.kind='AUTH_IDENTITY_ERASE' and e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and cardinality(private.closure_erasure_exceptions_v5(e.account_id))>0 then
  return jsonb_build_object('kind','EXCEPTIONS_PENDING','progress',private.closure_erasure_progress_v5(e));end if;
 return private.closure_action_document_v5(a,e);
end $function$;

CREATE OR REPLACE FUNCTION private.retention_storage_write_fence()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 -- A rename/update must not move a dispatched object outside the exact path
 -- the worker is reconciling. DELETE remains the existing Storage operation.
 IF TG_OP='UPDATE' AND OLD.bucket_id IN('profile-media','agreement-voice') THEN
  PERFORM private.retention_assert_media_path_available(OLD.name);
 END IF;
 IF NEW.bucket_id IN('profile-media','agreement-voice') THEN
  PERFORM private.retention_assert_media_path_available(NEW.name);
 END IF;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_data_export_cleanup(p_receipt_id uuid DEFAULT NULL::uuid, p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; candidate record; token uuid:=gen_random_uuid(); v_now timestamptz; global_claim boolean:=p_receipt_id is null and p_account_id is null;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 for candidate in select x.id,x.receipt_id from private.data_export_artifacts x where (p_receipt_id is null or x.receipt_id=p_receipt_id) and (p_account_id is null or x.account_id=p_account_id)
 and x.cleanup_not_before<=clock_timestamp() and x.lease_until<=clock_timestamp()
 and (x.cleanup_lease_until is null or x.cleanup_lease_until<=clock_timestamp()) and (x.cleanup_next_at is null or x.cleanup_next_at<=clock_timestamp())
 order by coalesce(x.cleanup_next_at,x.cleanup_not_before),x.id limit 32 loop
 r:=private.data_export_lock(candidate.receipt_id,p_account_id,global_claim);v_now:=clock_timestamp();
 if r.id is null then continue; end if;
 if global_claim then select * into a from private.data_export_artifacts where id=candidate.id for update skip locked;
 else select * into a from private.data_export_artifacts where id=candidate.id for update; end if;
 if not found then continue; end if;
 if a.cleanup_not_before>v_now or a.lease_until>v_now or a.cleanup_lease_until>v_now or a.cleanup_next_at>v_now then continue; end if;
 if r.active_export_attempt_id=a.id and r.status='READY' and r.export_revoked_at is null and a.artifact_expires_at>v_now then continue; end if;
 update private.data_export_artifacts set snapshot_text=null,worker_claim_id=null,cleanup_attempt_id=token,cleanup_deleted=null,cleanup_lease_until=v_now+interval '120 seconds',download_grant_id=null,download_grant_expires_at=null where id=a.id;
 if r.active_export_attempt_id=a.id and r.status in ('REQUESTED','PROCESSING','READY') then
   update public.data_export_requests set status='EXPIRED',completed_at=coalesce(completed_at,v_now),cancelled_at=null,
   failure_code=null,export_next_attempt_at=null,updated_at=v_now where id=r.id; end if;
 return jsonb_build_object('kind','CLAIMED','receiptId',r.id,'accountId',r.account_id,'artifactGeneration',a.id,'cleanupAttemptId',token,'leaseExpiresAt',v_now+interval '120 seconds','bucket','data-export-artifacts','objectPath',a.object_path,'byteLength',a.byte_length,'partCount',cardinality(a.part_sha256));
 end loop;
 return jsonb_build_object('kind','NONE');
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_data_export_cleanup(p_receipt_id uuid, p_artifact_generation uuid, p_cleanup_attempt_id uuid, p_deleted boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_deleted is null then raise exception 'EXPORT_CLEANUP_RESULT_INVALID' using errcode='22023'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=p_artifact_generation and receipt_id=r.id for update;
 if not found or a.cleanup_attempt_id is distinct from p_cleanup_attempt_id or p_cleanup_attempt_id is null then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 if a.cleanup_lease_until is null and a.cleanup_deleted is not distinct from p_deleted then return jsonb_build_object('receiptId',r.id,'artifactGeneration',a.id,'deleted',p_deleted); end if;
 if a.cleanup_lease_until is null or a.cleanup_lease_until<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 -- Sixty seconds is technical reconciliation cadence, not approved metadata retention.
 -- Keep each exact retired path eligible after an absence observation for late commits.
 update private.data_export_artifacts set deleted_at=case when p_deleted then v_now else deleted_at end,cleanup_lease_until=null,cleanup_deleted=p_deleted,
 cleanup_next_at=v_now+interval '60 seconds',
 snapshot_text=null,worker_claim_id=null where id=a.id;
 perform private.audit_marketplace(r.account_id,case when p_deleted then 'DATA_EXPORT_ARTIFACT_DELETED' else 'DATA_EXPORT_CLEANUP_RETRY' end,'SYSTEM',r.id,null,'{}'::jsonb);
 return jsonb_build_object('receiptId',r.id,'artifactGeneration',a.id,'deleted',p_deleted);
end $function$;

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
