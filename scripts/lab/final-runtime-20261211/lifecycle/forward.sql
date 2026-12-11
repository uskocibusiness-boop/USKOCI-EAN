-- Generated offline; exact existing LAB only. No readiness/source-certificate activation.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5) OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS TRUE OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_REQUIRES_EMPTY_UNBOUND_LAB';END IF;
END $target$;
DO $baseline$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM '58ea7b41ff6892005f6202a4dc8b5249b352e52e5d91f0341b43d3ab5a00005b'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '8d439bef4be45c02a3df1bec4cfc937671616b16bbcd95797f896e0675201eb3'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM 'cc7f277b869b5ba1015e5d30ac6013fe8950d80a87e40bf250ce2641ecd00a95'
 OR jsonb_array_length(private.data_export_dataset_catalog())<>76
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_INSTALLED_COHORT_CHANGED';END IF;
END $baseline$;
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.closure_erasure_program_digest_v5()","sourceMd5":"3c8479b2a830540aafcf9c61b39f03a9","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_source_digest_v5()","sourceMd5":"558409e762545b616c6e5d9b19e66a92","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.data_export_policy_binding()","sourceMd5":"0c84618eab05c6aac35c4fe342a0aa19","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.retention_ai_source_ready()","sourceMd5":"a0df213c64d7423f32139feecb115576","owner":"postgres","acl":"{postgres=X/postgres}"}]'::jsonb)e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM e->>'owner'
 OR p.proacl::text IS DISTINCT FROM e->>'acl') THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_INSTALLED_RUNTIME_DRIFT';END IF;END $pins$;
DO $cohort$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.agreement_voice_storage_guard_v1()","sourceMd5":"09bf5fe5aa0cfa2e5dd58f489de29093","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_blockers_v5(uuid)","sourceMd5":"57a95d1a1161cc533a2acb295b9f3b28","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_erasure_media_protected_v5(uuid,text)","sourceMd5":"5516ec22a1f0ac4532af570d5caff061","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","sourceMd5":"b2971a9cdcb4a0c170d73a217cba95a0","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_relations_v5()","sourceMd5":"5af9b960f7d9b9cb98522c98e1f38995","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_scope_v5(text)","sourceMd5":"f8bb43faca5a441713ceda781716eab9","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.data_export_dataset_catalog()","sourceMd5":"24dc8fc28fae04c3f63b92d96dff758d","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","sourceMd5":"bcceb3ee52af479b869b33c3f97f5ee6","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_can_send_v5(private.group_conversations_v5,uuid)","sourceMd5":"d834f3772d7eb244d3e83eed0efc0a06","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","sourceMd5":"d551f8f2c4c3a9817af538658b5c783f","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_link_guard_v5()","sourceMd5":"37c43f0a802c2899d512cec4df8f4e2a","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_message_guard_v5()","sourceMd5":"52bc4d5689c51234081ec0562d2911ab","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_metadata_v5(private.group_media_uploads_v5)","sourceMd5":"b50ed87be684e30043f3885b26b353de","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_storage_guard_v5()","sourceMd5":"9f56c1752070603b9ed83478cd1e4a4c","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_message_receipt_v5(private.group_messages_v5,boolean)","sourceMd5":"486f06e500d001d9bd6c0b4307e03a9b","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_message_write_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"fb2dd4eaa00e6deb15b7d2dda1deeff8","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.initialize_auth_account_v1(uuid,boolean)","sourceMd5":"6db7362eb6a263db4e00f8499f557036","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"private.notification_preferences_settings(public.notification_preferences)","sourceMd5":"a736e119b71a6ec2706ebc3b11f3438a","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"private.support_capture_media_v5(uuid,integer,jsonb)","sourceMd5":"ad74c4fb596f2dadd5e9df18283e0e7f","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.support_reference_v5(uuid,jsonb)","sourceMd5":"ba8976e5780ce7795ddba42ab6156802","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)","sourceMd5":"fb48916a3ccd49d442c2baab24becdc0","source":"scripts/lab/matching-integral-20261211/definitions.sql"},{"signature":"private.worker_need_geo_area_v1(public.needs,public.app_profiles)","sourceMd5":"20145d224f3a40c0f382bd5be73b1104","source":"scripts/lab/matching-integral-20261211/definitions.sql"},{"signature":"public.handle_uskoci_auth_user_created()","sourceMd5":"4dcfb5da439b1373d7d1d254c601c7d0","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"public.rpc_agreement_mutual_cancel_v1(uuid)","sourceMd5":"755dd344b05473f74dc57e7d97623f21","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_cancel_agreement(uuid,text)","sourceMd5":"99f94adb4071c4801a87a9c280cb44e5","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_complete_google_registration_v1(uuid,boolean)","sourceMd5":"244d0c605a6a965f5ff7d4874bf1d29e","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"public.rpc_get_notification_preferences(uuid,text)","sourceMd5":"6cac04e7314e67de4688419261d51b86","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_get_public_profile(uuid)","sourceMd5":"4ecb52504f75482c2b5777f8dbb0b1ae","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)","sourceMd5":"b2796d12f619abf51f9a04696ba0c9e4","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","sourceMd5":"498782a64a82e1d7e1db28a289a7c342","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)","sourceMd5":"86f2782c588858fbf6ca76610974d967","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_read_group_messages_v5(uuid,uuid,text,text)","sourceMd5":"790dcba68b1971210ac569af16e2a885","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_read_locality_boundaries_service(text[])","sourceMd5":"1a834ea68a4d65d5ea7f780603125fea","source":"scripts/lab/matching-integral-20261211/reference.sql"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"82056cb19968b87ed722fb2d11daa74e","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_send_group_message_v5(uuid,uuid,uuid,text)","sourceMd5":"8b4661d2eefdd45a657dbd629142b66a","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)","sourceMd5":"19266f52bd7d549b2251de0580862e36","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_store_locality_boundary_service(text,text,text,jsonb)","sourceMd5":"6fa59ec85640a2ceb790a8306973554d","source":"scripts/lab/matching-integral-20261211/reference.sql"},{"signature":"public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)","sourceMd5":"8f945d9ea4ddb4d39b99add38656e4ad","source":"scripts/lab/group-media-20261211/forward.sql"}]'::jsonb)e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5')
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_PRODUCER_BODY_DRIFT';END IF;
END $cohort$;
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)","sourceMd5":"3fc04b344892a252956219ce85f4de34","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_claim_account_closure_action_service(uuid,uuid)","sourceMd5":"469b364b3cf1afe4ca69e3ac9a74d011","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)","sourceMd5":"f35b17a8264c6b314f87ce058c968024","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"}]'::jsonb)e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM e->>'owner'
 OR p.proacl::text IS DISTINCT FROM e->>'acl') THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_PREIMAGE_DRIFT';END IF;END $pins$;
CREATE OR REPLACE FUNCTION public.rpc_start_account_closure_execution(p_expected_user_id uuid, p_request_id uuid, p_expected_revision integer, p_client_request_id uuid, p_policy_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();b jsonb;r private.account_closure_requests;e private.closure_executions_v5;c private.closure_start_commands_v5;h text;receipt jsonb;redaction_id uuid;begin
 if u is null or u is distinct from p_expected_user_id or auth.role() is distinct from 'authenticated' then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='42501';end if;
 if p_request_id is null or p_client_request_id is null or p_expected_revision is null or p_expected_revision<1 or p_expected_revision>=2147483646 or coalesce(p_policy_sha256,'')!~'^[a-f0-9]{64}$' then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 perform private.closure_erasure_lock_v5(u);
 h:=encode(extensions.digest(jsonb_build_array(u,p_request_id,p_expected_revision,p_policy_sha256)::text,'sha256'),'hex');
 select * into c from private.closure_start_commands_v5 where account_id=u and client_request_id=p_client_request_id;
 if found then if c.input_sha256<>h then raise exception 'REQUEST_ID_REUSED' using errcode='22023';end if;return c.receipt||jsonb_build_object('idempotentReplay',true);end if;
 -- Exact existing metadata replay survives Auth erasure. Only a fresh start
 -- requires a still-live human session, as in every narrative-producing seam.
 perform private.support_auth_v5(p_expected_user_id);
 select * into r from private.account_closure_requests where account_id=u;
 if r.id is distinct from p_request_id or r.revision is distinct from p_expected_revision then raise exception 'CLOSURE_REVISION_CONFLICT' using errcode='PT409';end if;
 if private.closure_account_restricted(u) then raise exception 'ACCOUNT_CLOSING' using errcode='42501';end if;
 b:=private.closure_erasure_binding_v5();
 if b is null or b->>'sha256' is distinct from p_policy_sha256 then raise exception 'CLOSURE_POLICY_NOT_READY' using errcode='55000';end if;
 if cardinality(private.closure_erasure_hard_blockers_v5(u))>0 then raise exception 'CLOSURE_BLOCKED' using errcode='55000';end if;
 insert into private.closure_executions_v5(account_id,request_id,policy_id,policy_sha256,binding) values(u,r.id,null,p_policy_sha256,b) returning * into e;
 update private.account_closure_requests set state='EXECUTING',revision=revision+1,updated_at=clock_timestamp() where account_id=u;
 -- Freeze field attribution before any hash/content is changed. Only source
 -- identities are retained here; no free text or original-content hash copy.
 insert into private.closure_scope_sources_v5(account_id,generation,agreement_id,source_kind,source_id,scope_author)
 select u,e.generation,v.agreement_id,'VERSION',v.version::text,private.closure_erasure_scope_author_v5(v.agreement_id,v.version)
 from public.agreement_versions v join public.agreements ag on ag.id=v.agreement_id where u in(ag.requester_account_id,ag.worker_account_id)
 union all
 select u,e.generation,p.agreement_id,'PROPOSAL',p.id::text,
 coalesce((select ss.scope_author from private.closure_scope_sources_v5 ss join private.closure_executions_v5 ce on ce.generation=ss.generation
  where ss.agreement_id=p.agreement_id and ss.source_kind='PROPOSAL' and ss.source_id=p.id::text and ss.scope_author is not null order by ce.requested_at,ss.generation limit 1),
 case when jsonb_typeof(p.proposed_terms->'scope_note') is distinct from 'string' or v.agreement_id is null then null
  when p.proposed_terms->'scope_note' is not distinct from v.terms->'scope_note' then private.closure_erasure_scope_author_v5(p.agreement_id,p.base_version) else p.proposed_by_account_id end
 )
 from public.agreement_change_proposals p join public.agreements ag on ag.id=p.agreement_id left join public.agreement_versions v on v.agreement_id=p.agreement_id and v.version=p.base_version where u in(ag.requester_account_id,ag.worker_account_id);
 insert into private.closure_actions_v5(generation,account_id,kind,bucket,object_path)
 select e.generation,u,'STORAGE_DELETE',x.bucket,x.path from (
  select bucket_id bucket,name path from storage.objects where split_part(name,'/',1)=u::text
  union select 'profile-media',storage_path from private.owned_media_assets where account_id=u and storage_path is not null
  union select 'profile-media',storage_path from private.agreement_photo_uploads_v5 where account_id=u and storage_path is not null
  union select 'agreement-voice',storage_path from private.agreement_voice_uploads_v1 where account_id=u and storage_path is not null
  union select case kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end,storage_path from private.group_media_uploads_v5 where account_id=u and storage_path is not null
  union select 'data-export-artifacts',object_path from private.data_export_artifacts where account_id=u) x
 where x.bucket not in('profile-media','agreement-voice') or not private.closure_erasure_media_protected_v5(u,x.path)
 on conflict(generation,bucket,object_path) do nothing;
 insert into private.closure_actions_v5(generation,account_id,kind) values(e.generation,u,'RELATIONAL_REDACT') returning id into redaction_id;
 insert into private.closure_redaction_steps_v5(action_id,account_id,generation,ordinal,relation_name)
 select redaction_id,u,e.generation,ord,rn from unnest(private.closure_redaction_relations_v5()) with ordinality x(rn,ord);
 insert into private.closure_actions_v5(generation,account_id,kind) values(e.generation,u,'AUTH_IDENTITY_ERASE');
 receipt:=jsonb_build_object('accountId',u,'requestId',r.id,'generation',e.generation,'state','EXECUTING','clientRequestId',p_client_request_id,'policySha256',p_policy_sha256,'idempotentReplay',false,'authoritative',true);
 insert into private.closure_start_commands_v5 values(u,p_client_request_id,h,receipt);return receipt;
end $function$;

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
  union select 'data-export-artifacts',object_path from private.data_export_artifacts where account_id=e.account_id) x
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

CREATE OR REPLACE FUNCTION public.rpc_dispatch_account_closure_action_service(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;a private.closure_actions_v5;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' then perform private.closure_erasure_assert_current_v5(e);else perform private.closure_assert_current_v5(e);end if;
 select * into a from private.closure_actions_v5 where id=p_action_id and generation=e.generation and account_id=p_account_id;
 if not found or p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'CLOSURE_ATTEMPT_STALE' using errcode='PT409';end if;
 if a.state<>'PENDING' then return jsonb_build_object('admitted',false,'action',private.closure_action_document_v5(a,e));end if;
 if a.kind='STORAGE_DELETE' and a.bucket in('profile-media','agreement-voice') and private.closure_erasure_media_protected_v5(p_account_id,a.object_path) then raise exception 'CLOSURE_SCOPED_EXCEPTION' using errcode='55000';end if;
 if a.kind in('RELATIONAL_REDACT','AUTH_IDENTITY_ERASE') and exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED') then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
 if a.kind='AUTH_IDENTITY_ERASE' then
  if exists(select 1 from storage.objects where owner_id=p_account_id::text or split_part(name,'/',1)=p_account_id::text) then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
  if e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1' and (
   cardinality(private.closure_erasure_exceptions_v5(p_account_id))>0
   or not exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='RELATIONAL_REDACT' and state='VERIFIED')
   or exists(select 1 from private.closure_redaction_steps_v5 where generation=e.generation and state<>'VERIFIED')) then raise exception 'CLOSURE_RELATIONAL_NOT_CLEAN' using errcode='55000';end if;
 end if;
 update private.closure_actions_v5 set state='DISPATCHED',dispatched_at=clock_timestamp() where id=a.id returning * into a;
 return jsonb_build_object('admitted',true,'action',private.closure_action_document_v5(a,e));
end $function$;
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)","sourceMd5":"e2755ce19088aa0ceb20a07d78b65f31","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_claim_account_closure_action_service(uuid,uuid)","sourceMd5":"77cfe95fb38a5008131ec667f6519810","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)","sourceMd5":"23cdd3d2defc255ea4deb3191f91838c","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"}]'::jsonb)e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM e->>'owner'
 OR p.proacl::text IS DISTINCT FROM e->>'acl') THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_POSTIMAGE_DRIFT';END IF;END $pins$;
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.closure_erasure_program_digest_v5()","sourceMd5":"3c8479b2a830540aafcf9c61b39f03a9","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_source_digest_v5()","sourceMd5":"558409e762545b616c6e5d9b19e66a92","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.data_export_policy_binding()","sourceMd5":"0c84618eab05c6aac35c4fe342a0aa19","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.retention_ai_source_ready()","sourceMd5":"a0df213c64d7423f32139feecb115576","owner":"postgres","acl":"{postgres=X/postgres}"}]'::jsonb)e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM e->>'owner'
 OR p.proacl::text IS DISTINCT FROM e->>'acl') THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_INSTALLED_RUNTIME_DRIFT';END IF;END $pins$;
DO $cohort$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.agreement_voice_storage_guard_v1()","sourceMd5":"09bf5fe5aa0cfa2e5dd58f489de29093","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_blockers_v5(uuid)","sourceMd5":"57a95d1a1161cc533a2acb295b9f3b28","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_erasure_media_protected_v5(uuid,text)","sourceMd5":"5516ec22a1f0ac4532af570d5caff061","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","sourceMd5":"b2971a9cdcb4a0c170d73a217cba95a0","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_relations_v5()","sourceMd5":"5af9b960f7d9b9cb98522c98e1f38995","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_scope_v5(text)","sourceMd5":"f8bb43faca5a441713ceda781716eab9","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.data_export_dataset_catalog()","sourceMd5":"24dc8fc28fae04c3f63b92d96dff758d","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","sourceMd5":"bcceb3ee52af479b869b33c3f97f5ee6","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_can_send_v5(private.group_conversations_v5,uuid)","sourceMd5":"d834f3772d7eb244d3e83eed0efc0a06","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","sourceMd5":"d551f8f2c4c3a9817af538658b5c783f","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_link_guard_v5()","sourceMd5":"37c43f0a802c2899d512cec4df8f4e2a","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_message_guard_v5()","sourceMd5":"52bc4d5689c51234081ec0562d2911ab","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_metadata_v5(private.group_media_uploads_v5)","sourceMd5":"b50ed87be684e30043f3885b26b353de","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_storage_guard_v5()","sourceMd5":"9f56c1752070603b9ed83478cd1e4a4c","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_message_receipt_v5(private.group_messages_v5,boolean)","sourceMd5":"486f06e500d001d9bd6c0b4307e03a9b","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_message_write_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"fb2dd4eaa00e6deb15b7d2dda1deeff8","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.initialize_auth_account_v1(uuid,boolean)","sourceMd5":"6db7362eb6a263db4e00f8499f557036","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"private.notification_preferences_settings(public.notification_preferences)","sourceMd5":"a736e119b71a6ec2706ebc3b11f3438a","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"private.support_capture_media_v5(uuid,integer,jsonb)","sourceMd5":"ad74c4fb596f2dadd5e9df18283e0e7f","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.support_reference_v5(uuid,jsonb)","sourceMd5":"ba8976e5780ce7795ddba42ab6156802","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)","sourceMd5":"fb48916a3ccd49d442c2baab24becdc0","source":"scripts/lab/matching-integral-20261211/definitions.sql"},{"signature":"private.worker_need_geo_area_v1(public.needs,public.app_profiles)","sourceMd5":"20145d224f3a40c0f382bd5be73b1104","source":"scripts/lab/matching-integral-20261211/definitions.sql"},{"signature":"public.handle_uskoci_auth_user_created()","sourceMd5":"4dcfb5da439b1373d7d1d254c601c7d0","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"public.rpc_agreement_mutual_cancel_v1(uuid)","sourceMd5":"755dd344b05473f74dc57e7d97623f21","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_cancel_agreement(uuid,text)","sourceMd5":"99f94adb4071c4801a87a9c280cb44e5","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_complete_google_registration_v1(uuid,boolean)","sourceMd5":"244d0c605a6a965f5ff7d4874bf1d29e","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"public.rpc_get_notification_preferences(uuid,text)","sourceMd5":"6cac04e7314e67de4688419261d51b86","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_get_public_profile(uuid)","sourceMd5":"4ecb52504f75482c2b5777f8dbb0b1ae","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)","sourceMd5":"b2796d12f619abf51f9a04696ba0c9e4","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","sourceMd5":"498782a64a82e1d7e1db28a289a7c342","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)","sourceMd5":"86f2782c588858fbf6ca76610974d967","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_read_group_messages_v5(uuid,uuid,text,text)","sourceMd5":"790dcba68b1971210ac569af16e2a885","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_read_locality_boundaries_service(text[])","sourceMd5":"1a834ea68a4d65d5ea7f780603125fea","source":"scripts/lab/matching-integral-20261211/reference.sql"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"82056cb19968b87ed722fb2d11daa74e","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_send_group_message_v5(uuid,uuid,uuid,text)","sourceMd5":"8b4661d2eefdd45a657dbd629142b66a","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)","sourceMd5":"19266f52bd7d549b2251de0580862e36","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_store_locality_boundary_service(text,text,text,jsonb)","sourceMd5":"6fa59ec85640a2ceb790a8306973554d","source":"scripts/lab/matching-integral-20261211/reference.sql"},{"signature":"public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)","sourceMd5":"8f945d9ea4ddb4d39b99add38656e4ad","source":"scripts/lab/group-media-20261211/forward.sql"}]'::jsonb)e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5')
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_PRODUCER_BODY_DRIFT';END IF;
END $cohort$;
DO $resolvable$ BEGIN
 IF private.closure_source_digest_v5() IS NULL OR private.closure_erasure_program_digest_v5() IS NULL
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_POST_SOURCE_NOT_RESOLVABLE';END IF;
END $resolvable$;
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5) OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS TRUE OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_REQUIRES_EMPTY_UNBOUND_LAB';END IF;
END $target$;
COMMIT;
