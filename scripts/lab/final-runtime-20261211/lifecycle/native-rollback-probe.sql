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
  union select 'data-export-artifacts',object_path from private.data_export_artifacts where account_id=u) x
 where x.bucket<>'profile-media' or not private.closure_erasure_media_protected_v5(u,x.path);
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
 if a.kind='STORAGE_DELETE' and a.bucket='profile-media' and private.closure_erasure_media_protected_v5(p_account_id,a.object_path) then raise exception 'CLOSURE_SCOPED_EXCEPTION' using errcode='55000';end if;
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
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)","sourceMd5":"3fc04b344892a252956219ce85f4de34","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_claim_account_closure_action_service(uuid,uuid)","sourceMd5":"469b364b3cf1afe4ca69e3ac9a74d011","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)","sourceMd5":"f35b17a8264c6b314f87ce058c968024","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"}]'::jsonb)e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM e->>'owner'
 OR p.proacl::text IS DISTINCT FROM e->>'acl') THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_ROLLBACK_DRIFT';END IF;END $pins$;
DO $baseline$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM '58ea7b41ff6892005f6202a4dc8b5249b352e52e5d91f0341b43d3ab5a00005b'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '8d439bef4be45c02a3df1bec4cfc937671616b16bbcd95797f896e0675201eb3'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM 'cc7f277b869b5ba1015e5d30ac6013fe8950d80a87e40bf250ce2641ecd00a95'
 OR jsonb_array_length(private.data_export_dataset_catalog())<>76
 THEN RAISE EXCEPTION 'CLOSURE_LIFECYCLE_INSTALLED_COHORT_CHANGED';END IF;
END $baseline$;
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
SAVEPOINT all_lifecycle_fixture;
-- Actual native PostgreSQL roles, session rows, constraints, triggers and current RPCs.
-- Claims and business fixtures are synthetic and rolled back. This is NOT a JWT,
-- binary Storage transfer, external Edge call or physical-device qualification.
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,created_at,raw_app_meta_data,raw_user_meta_data)
 SELECT ('00000000-0000-4000-8000-00000000bb0'||i)::uuid,'group-'||i||'@lab.uskoci.invalid',now(),
  '{"provider":"email","providers":["email"]}'::jsonb,jsonb_build_object('full_name','LAB Group '||i,'adult_self_attested_v1',true) FROM generate_series(1,5)i;
INSERT INTO auth.sessions(id,user_id,created_at,updated_at)
 SELECT ('00000000-0000-4000-8000-00000000bb1'||i)::uuid,('00000000-0000-4000-8000-00000000bb0'||i)::uuid,now(),now() FROM generate_series(1,5)i;
CREATE TEMP TABLE group_media_probe(name text PRIMARY KEY,doc jsonb NOT NULL);
GRANT SELECT,INSERT,UPDATE ON group_media_probe TO authenticated,service_role;
INSERT INTO public.needs(id,requester_account_id,requester_profile_id,status,title,description,category,required_slots,schedule_kind,mode,requester_price_rsd,price_basis,execution_location_mode)
 SELECT '00000000-0000-4000-8000-00000000bb20',account_id,id,'DRAFT','LAB grupni prilozi','Sintetički potvrđeni Dogovori za grupnu probu.','Tehničko crtanje',4,'REMOTE_ANYTIME','MY_PRICE',1000,'TOTAL','REMOTE'
 FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000bb01' AND kind='REQUESTER';
CREATE FUNCTION pg_temp.group_media_add_member(worker uuid,slots integer) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE req uuid:='00000000-0000-4000-8000-00000000bb01';n uuid:='00000000-0000-4000-8000-00000000bb20';
 req_profile uuid;worker_profile uuid;response uuid:=gen_random_uuid();selection uuid:=gen_random_uuid();ag uuid:=gen_random_uuid();p private.connection_policy_versions;terms jsonb;
BEGIN
 SELECT id INTO STRICT req_profile FROM public.app_profiles WHERE account_id=req AND kind='REQUESTER';
 SELECT id INTO STRICT worker_profile FROM public.app_profiles WHERE account_id=worker AND kind='WORKER';
 SELECT * INTO STRICT p FROM private.connection_policy_versions WHERE policy_key='REQUESTER_SELECTION_V1' ORDER BY version DESC LIMIT 1;
 INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,response_kind,status,submitted_against_need_revision,price_rsd,price_basis,covered_slots)
  VALUES(response,n,worker,worker_profile,'APPLICATION','SELECTED',1,1000,'TOTAL',slots);
 INSERT INTO public.marketplace_response_versions(response_id,version,need_revision,price_rsd,covered_slots,content_hash,price_basis) VALUES(response,1,1,1000,slots,repeat('a',64),'TOTAL');
 INSERT INTO public.need_selections(id,need_id,need_revision,selected_by_account_id,client_request_id,covered_slots,response_id,worker_account_id,worker_profile_id,selection_mode)
  VALUES(selection,n,1,req,'group-media-fixture:'||worker::text,slots,response,worker,worker_profile,'REQUESTER_SELECTS');
 INSERT INTO public.agreements(id,need_id,selection_id,selected_response_id,requester_account_id,requester_profile_id,worker_account_id,worker_profile_id,current_version,status)
  VALUES(ag,n,selection,response,req,req_profile,worker,worker_profile,1,'CONFIRMED');
 terms:=jsonb_build_object('price_rsd',1000,'priceBasis','TOTAL','currency','RSD','covered_slots',slots,'required_slots',4,'executionScope','REMOTE','scope_note','');
 INSERT INTO public.agreement_versions(agreement_id,version,status,terms,content_hash,created_by_account_id) VALUES(ag,1,'CONFIRMED',terms,encode(extensions.digest(terms::text,'sha256'),'hex'),req);
 INSERT INTO public.agreement_execution(agreement_id,agreement_version,mode,state) VALUES(ag,1,'REMOTE','CONFIRMED');
 INSERT INTO private.connection_activations(requester_account_id,beneficiary_account_id,client_request_id,request_hash,policy_key,policy_version,policy_snapshot,activation_reason,need_id,need_revision,selection_id,agreement_id,response_id,response_version,response_content_hash,worker_account_id,worker_profile_id,units,platform_cost_rsd,state)
  VALUES(req,req,'group-media-fixture:'||worker::text,repeat('b',64),p.policy_key,p.version,p.policy_snapshot,'SELECTION',n,1,selection,ag,response,1,repeat('a',64),worker,worker_profile,slots,0,'SATISFIED');
 RETURN ag;
END $f$;
INSERT INTO group_media_probe VALUES('a1',to_jsonb(pg_temp.group_media_add_member('00000000-0000-4000-8000-00000000bb02',2)));
DO $one$ BEGIN IF EXISTS(SELECT 1 FROM private.group_conversations_v5 WHERE need_id='00000000-0000-4000-8000-00000000bb20') THEN RAISE EXCEPTION 'GROUP_ONE_ACCOUNT_MANY_SLOTS_CREATED_GROUP';END IF;END $one$;
INSERT INTO group_media_probe VALUES('a2',to_jsonb(pg_temp.group_media_add_member('00000000-0000-4000-8000-00000000bb03',1)));
INSERT INTO group_media_probe SELECT 'group',to_jsonb(id) FROM private.group_conversations_v5 WHERE need_id='00000000-0000-4000-8000-00000000bb20';
DO $two$ BEGIN IF(SELECT count(*) FROM group_media_probe WHERE name='group')<>1 OR(SELECT count(DISTINCT account_id) FROM private.group_memberships_v5 WHERE group_id=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group') AND ended_sequence IS NULL)<>2 THEN RAISE EXCEPTION 'GROUP_TWO_ACCOUNTS_NOT_CREATED';END IF;END $two$;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $stage$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');a uuid;t jsonb;k uuid;kind text;session_id uuid;
BEGIN
 FOREACH kind IN ARRAY ARRAY['PHOTO','VOICE'] LOOP
  a:=CASE kind WHEN 'PHOTO' THEN '00000000-0000-4000-8000-00000000bb02'::uuid ELSE '00000000-0000-4000-8000-00000000bb03'::uuid END;
  session_id:=CASE kind WHEN 'PHOTO' THEN '00000000-0000-4000-8000-00000000bb12'::uuid ELSE '00000000-0000-4000-8000-00000000bb13'::uuid END;
  k:=gen_random_uuid();
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'CLAIM',jsonb_build_object('kind',kind,'sha256',repeat('a',64),'byteSize',100,'contentType',CASE kind WHEN 'PHOTO' THEN 'image/png' ELSE 'audio/mp4' END));
  IF t->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_MEDIA_CLAIM_NOT_ACQUIRED';END IF;
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'STAGE',jsonb_build_object('attemptId',t->'attemptId','sha256',repeat('b',64),'byteSize',80)||CASE kind WHEN 'PHOTO' THEN '{"width":20,"height":20}'::jsonb ELSE '{"durationMs":2500}'::jsonb END);
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'DISPATCH');
  IF t->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_MEDIA_DISPATCH_NOT_ACQUIRED';END IF;
  -- Metadata-only Storage fixture executes the real immutable namespace guard.
  INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) VALUES(CASE kind WHEN 'PHOTO' THEN 'profile-media' ELSE 'agreement-voice' END,t->>'path',a::text,jsonb_build_object('size',80,'mimetype',CASE kind WHEN 'PHOTO' THEN 'image/jpeg' ELSE 'audio/mp4' END));
  t:=public.rpc_group_media_upload_service_v5(a,session_id,g,k,'SETTLE',jsonb_build_object('sha256',repeat('b',64),'outcome','STORED'));
  INSERT INTO group_media_probe VALUES(lower(kind),t->'receipt');
 END LOOP;
END $stage$;
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
SET LOCAL ROLE authenticated;
DO $photo_send$ DECLARE p jsonb:=(SELECT doc FROM group_media_probe WHERE name='photo');r jsonb;BEGIN
 r:=public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'',(p->>'assetId')::uuid);
 IF r->>'sequence'<>'1' OR r->'idempotentReplay' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'GROUP_PHOTO_SEQUENCE_FAILED';END IF;
 IF public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'',(p->>'assetId')::uuid)->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_PHOTO_REPLAY_FAILED';END IF;
 INSERT INTO group_media_probe VALUES('photo_message',r);
 BEGIN PERFORM public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'druga poruka',(p->>'assetId')::uuid);RAISE EXCEPTION 'GROUP_REUSED_KEY_ACCEPTED';EXCEPTION WHEN invalid_parameter_value THEN NULL;END;
END $photo_send$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb03","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb13"}',true);
SET LOCAL ROLE authenticated;
DO $voice_send$ DECLARE p jsonb:=(SELECT doc FROM group_media_probe WHERE name='voice');r jsonb;BEGIN
 r:=public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'',(p->>'assetId')::uuid);
 IF r->>'sequence'<>'2' OR r->'idempotentReplay' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'GROUP_VOICE_SEQUENCE_FAILED';END IF;
 INSERT INTO group_media_probe VALUES('voice_message',r);
END $voice_send$;
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
-- Lost-response negative control: a finite SQL admission lease fences a late
-- Storage transaction before an absent object becomes a terminal failure.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $unknown_dispatch$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');
 a uuid:='00000000-0000-4000-8000-00000000bb01';sess uuid:='00000000-0000-4000-8000-00000000bb11';k uuid:=gen_random_uuid();t jsonb;
BEGIN
 t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'CLAIM','{"kind":"PHOTO","sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","byteSize":100,"contentType":"image/png"}');
 t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'STAGE',jsonb_build_object('attemptId',t->'attemptId','sha256',repeat('b',64),'width',20,'height',20,'byteSize',80));
 t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'DISPATCH');
 INSERT INTO group_media_probe VALUES('unknown',t);
END $unknown_dispatch$;
RESET ROLE;
UPDATE private.group_media_uploads_v5 SET dispatch_deadline=clock_timestamp()-interval '1 second' WHERE id=(SELECT(doc#>>'{receipt,assetId}')::uuid FROM group_media_probe WHERE name='unknown');
SET LOCAL ROLE service_role;
DO $unknown_settled$ DECLARE t jsonb:=(SELECT doc FROM group_media_probe WHERE name='unknown');r jsonb;
BEGIN
 r:=public.rpc_group_media_upload_service_v5('00000000-0000-4000-8000-00000000bb01','00000000-0000-4000-8000-00000000bb11',(t#>>'{receipt,groupId}')::uuid,(t#>>'{receipt,clientRequestId}')::uuid,'READ');
 IF r#>>'{receipt,state}'<>'FAILED' OR r->>'dispatchOutcome'<>'REJECTED' THEN RAISE EXCEPTION 'GROUP_UNKNOWN_DISPATCH_NOT_SETTLED';END IF;
 BEGIN
  INSERT INTO storage.objects(bucket_id,name,owner_id,metadata)VALUES('profile-media',t->>'path','00000000-0000-4000-8000-00000000bb01','{"size":80,"mimetype":"image/jpeg"}');
  RAISE EXCEPTION 'GROUP_LATE_STORAGE_INSERT_ACCEPTED';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN IF SQLERRM<>'MEDIA_ASSET_IMMUTABLE' THEN RAISE;END IF;END;
END $unknown_settled$;
RESET ROLE;

-- O28 must use the actual membership admission trigger, not a manually inserted grant.
INSERT INTO group_media_probe VALUES('a3',to_jsonb(pg_temp.group_media_add_member('00000000-0000-4000-8000-00000000bb04',1)));
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb04","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb14"}',true);
SET LOCAL ROLE authenticated;
DO $history$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');r jsonb;BEGIN
 r:=public.rpc_read_group_messages_v5(auth.uid(),g);
 IF jsonb_array_length(r->'messages')<>2 OR r#>>'{messages,0,media,kind}'<>'PHOTO' OR r#>>'{messages,1,media,kind}'<>'VOICE' THEN RAISE EXCEPTION 'GROUP_LATE_MEMBER_HISTORY_MISSING';END IF;
 PERFORM public.rpc_cancel_agreement((SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='a3'),'LAB završetak probnog učešća.',1);
END $history$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb03","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.rpc_cancel_agreement((SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='a2'),'LAB završetak probnog učešća.',1);
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $one_remaining$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');r jsonb;BEGIN
 r:=public.rpc_send_group_message_v5(auth.uid(),g,gen_random_uuid(),'Poruka pre poslednjeg izlaska.');INSERT INTO group_media_probe VALUES('last_message',r);
 PERFORM public.rpc_cancel_agreement((SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='a1'),'LAB završetak probnog učešća.',1);
END $one_remaining$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb01","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $zero$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');BEGIN
 BEGIN PERFORM public.rpc_send_group_message_v5(auth.uid(),g,gen_random_uuid(),'Nedozvoljeno nakon poslednjeg izlaska.');RAISE EXCEPTION 'GROUP_ZERO_MEMBERS_SEND_ACCEPTED';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'GROUP_READ_ONLY' THEN RAISE;END IF;END;
END $zero$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $authorization$ DECLARE p jsonb:=(SELECT doc FROM group_media_probe WHERE name='photo');m jsonb:=(SELECT doc FROM group_media_probe WHERE name='photo_message');r jsonb;BEGIN
 r:=public.rpc_group_media_read_service_v5('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000bb14',(p->>'groupId')::uuid,(m->>'messageId')::uuid,(p->>'assetId')::uuid);
 IF r->>'bucket'<>'profile-media' THEN RAISE EXCEPTION 'GROUP_FORMER_MEMBER_HISTORY_DENIED';END IF;
 BEGIN PERFORM public.rpc_group_media_read_service_v5('00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000bb15',(p->>'groupId')::uuid,(m->>'messageId')::uuid,(p->>'assetId')::uuid);RAISE EXCEPTION 'GROUP_FOREIGN_BINARY_READ_ACCEPTED';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 BEGIN PERFORM public.rpc_group_media_read_service_v5('00000000-0000-4000-8000-00000000bb04',gen_random_uuid(),(p->>'groupId')::uuid,(m->>'messageId')::uuid,(p->>'assetId')::uuid);RAISE EXCEPTION 'GROUP_INVALID_SESSION_ACCEPTED';EXCEPTION WHEN invalid_authorization_specification THEN NULL;END;
END $authorization$;
RESET ROLE;
DO $privacy$ DECLARE a uuid:='00000000-0000-4000-8000-00000000bb02';p private.group_media_uploads_v5;projection jsonb;dataset jsonb;patch jsonb;g uuid:=gen_random_uuid();
BEGIN
 IF NOT('private.group_media_uploads_v5'=ANY(private.closure_redaction_relations_v5())) OR private.closure_redaction_scope_v5('private.group_media_uploads_v5')<>'t.account_id=$1' THEN RAISE EXCEPTION 'GROUP_MEDIA_ERASURE_SCOPE_MISSING';END IF;
 IF NOT EXISTS(SELECT 1 FROM private.closure_dataset_catalog_v5 WHERE data_class='MEDIA_OBJECTS' AND 'private.group_media_uploads_v5'=ANY(relations)) THEN RAISE EXCEPTION 'GROUP_MEDIA_DATA_CLASS_MISSING';END IF;
 SELECT value||'{"mode":"INCLUDE"}'::jsonb INTO STRICT dataset FROM jsonb_array_elements(private.data_export_dataset_catalog()) WHERE value->>'key'='ownGroupMedia';
 projection:=private.data_export_snapshot(a,gen_random_uuid(),jsonb_build_object('delivery',jsonb_build_object('datasets',jsonb_build_array(dataset))),clock_timestamp())::jsonb;
 IF projection#>'{datasetCounts,ownGroupMedia}' IS DISTINCT FROM '1'::jsonb OR projection#>>'{datasets,ownGroupMedia,0,kind}'<>'PHOTO' OR projection::text LIKE '%group-photo-v5%' OR projection::text LIKE '%sanitized_sha256%' THEN RAISE EXCEPTION 'GROUP_MEDIA_EXPORT_PROJECTION_FAILED';END IF;
 SELECT * INTO STRICT p FROM private.group_media_uploads_v5 WHERE account_id=a;
 BEGIN PERFORM private.closure_redaction_patch_v5('private.group_media_uploads_v5',to_jsonb(p),a,g);RAISE EXCEPTION 'GROUP_MEDIA_ERASE_BEFORE_STORAGE_CLEAN';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ERASURE_STORAGE_NOT_CLEAN' THEN RAISE;END IF;END;
 patch:=private.closure_redaction_patch_v5('private.group_media_uploads_v5',to_jsonb(p)||'{"storage_path":null}',a,g);
 IF patch->>'operation'<>'DELETE' THEN RAISE EXCEPTION 'GROUP_MEDIA_ERASURE_PATCH_NOT_DELETE';END IF;
 BEGIN PERFORM private.closure_redaction_patch_v5('private.group_media_uploads_v5',to_jsonb(p)||jsonb_build_object('dispatch_state','DISPATCHING','dispatch_deadline',clock_timestamp()+interval '1 minute'),a,g);RAISE EXCEPTION 'GROUP_MEDIA_UNSETTLED_ERASURE_ACCEPTED';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ERASURE_PRODUCER_UNSETTLED' THEN RAISE;END IF;END;
 IF has_function_privilege('authenticated','public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)','EXECUTE') OR has_table_privilege('authenticated','private.group_media_uploads_v5','SELECT') THEN RAISE EXCEPTION 'GROUP_MEDIA_PRIVATE_ACL_LEAK';END IF;
END $privacy$;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT jsonb_build_object('groupMediaNativeProbe','PASS','groupMessages',(SELECT count(*) FROM private.group_messages_v5),
 'uploads',(SELECT count(*) FROM private.group_media_uploads_v5),'activeMembers',(SELECT count(*) FROM private.group_memberships_v5 WHERE ended_sequence IS NULL),
 'boundary','SQL_ROLES_AND_METADATA_ONLY_NO_EDGE_OR_PHYSICAL_DEVICE','transaction','ROLLBACK') AS qualification;
-- SYNTHETIC TRANSACTION-ONLY POLICY. Caller owns BEGIN and final ROLLBACK.
-- These are test values, not approved retention periods or published documents.
-- No acceptance event or durable source/erasure certificate is created.
INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,public_url,published_at,effective_at,is_active,created_at)
VALUES('00000000-0000-4000-8000-00000000fc01','PRIVACY','SYNTHETIC-ROLLBACK-20261211',
 encode(extensions.digest(convert_to('SYNTHETIC ROLLBACK ONLY; NO LEGAL APPROVAL','UTF8'),'sha256'),'hex'),
 'https://qualification.invalid/privacy',statement_timestamp()-interval '1 minute',statement_timestamp()-interval '1 minute',true,statement_timestamp());
INSERT INTO private.retention_data_classes(code,description,required,active,updated_at)
SELECT DISTINCT x->>'dataClass','Synthetic validator fixture; no approved policy',true,true,statement_timestamp()
FROM jsonb_array_elements(private.data_export_dataset_catalog()) x ON CONFLICT(code) DO NOTHING;
INSERT INTO private.retention_policy_sets(id,policy_version,counsel_reference,effective_at,published_at)
VALUES('00000000-0000-4000-8000-00000000fc02','SYNTHETIC-ROLLBACK-20261211','SYNTHETIC_ROLLBACK_NO_LEGAL_APPROVAL',
 statement_timestamp()-interval '1 minute',statement_timestamp()-interval '1 minute');
INSERT INTO private.retention_policy_rules(id,policy_id,data_class,purpose,retention_period_text,deletion_trigger,exception_rule,legal_basis_reference,created_at)
SELECT gen_random_uuid(),'00000000-0000-4000-8000-00000000fc02',code,'Synthetic validator exercise','TEST ONLY; NO APPROVED PERIOD',
 'TEST ONLY','TEST ONLY','SYNTHETIC_NO_LEGAL_APPROVAL',statement_timestamp()
FROM private.retention_data_classes WHERE active AND required;
CREATE TEMP TABLE final_policy_probe(original_delivery jsonb NOT NULL);
INSERT INTO final_policy_probe
SELECT jsonb_build_object('schemaVersion','USKOCI_EXPORT_DELIVERY_V2','projectionVersion','OWN_ACCOUNT_V5_19',
 'projectionSha256',private.data_export_projection_sha_v5(),'privacyDocumentId','00000000-0000-4000-8000-00000000fc01',
 'privacyContentSha256',(SELECT content_sha256 FROM private.legal_document_versions WHERE id='00000000-0000-4000-8000-00000000fc01'),
 'artifactLifetimeSeconds',600,'snapshotLifetimeSeconds',300,'downloadLifetimeSeconds',60,
 'cleanupMode','DELETE_EXPORT_COPY','snapshotCleanupMode','DELETE_TEMP_SNAPSHOT',
 'datasets',(SELECT jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields') ORDER BY x->>'key')
 FROM jsonb_array_elements(private.data_export_dataset_catalog()) x));
UPDATE private.retention_policy_sets SET export_delivery=p.original_delivery||jsonb_build_object('contentSha256',
 encode(extensions.digest(convert_to(p.original_delivery::text,'UTF8'),'sha256'),'hex')) FROM final_policy_probe p
WHERE id='00000000-0000-4000-8000-00000000fc02';

-- VALIDATOR_ASSERTIONS: same native policy fixture is consumed by local tests.
CREATE FUNCTION pg_temp.assert_export_binding(delivery jsonb,expected boolean,label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE payload jsonb:=delivery-'contentSha256';b jsonb;
BEGIN
 UPDATE private.retention_policy_sets SET export_delivery=payload||jsonb_build_object('contentSha256',
  encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex')) WHERE id='00000000-0000-4000-8000-00000000fc02';
 b:=private.data_export_policy_binding();
 IF (b IS NOT NULL) IS DISTINCT FROM expected THEN RAISE EXCEPTION 'FINAL_EXPORT_VALIDATOR: %',label;END IF;
END $f$;
DO $policy_controls$ DECLARE good jsonb:=(SELECT original_delivery FROM final_policy_probe);bad jsonb; n integer;
BEGIN
 n:=jsonb_array_length(good->'datasets');
 IF n<>jsonb_array_length(private.data_export_dataset_catalog()) OR n<1 THEN RAISE EXCEPTION 'FINAL_CATALOG_EMPTY_OR_MISMATCHED';END IF;
 PERFORM pg_temp.assert_export_binding(good,true,'complete current catalog');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{datasets}',(good->'datasets')-0),false,'missing dataset');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{datasets,0}',good#>'{datasets,1}'),false,'duplicate dataset');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{datasets,0,key}','"notInCatalog"'),false,'unknown dataset');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{projectionSha256}',to_jsonb(repeat('0',64))),false,'stale projection');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{privacyContentSha256}',to_jsonb(repeat('0',64))),false,'wrong privacy hash');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{artifactLifetimeSeconds}','604801'),false,'artifact beyond bound');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{downloadLifetimeSeconds}','601'),false,'download outlives artifact');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{cleanupMode}','"KEEP_EXPORT_COPY"'),false,'cleanup contract');
 SELECT jsonb_set(good,'{datasets}',jsonb_agg(CASE WHEN x->>'key'='ownGroupMedia' THEN jsonb_set(x,'{fields}',(x->'fields')-'bytesIncluded') ELSE x END ORDER BY x->>'key'))
 INTO bad FROM jsonb_array_elements(good->'datasets') x;
 PERFORM pg_temp.assert_export_binding(bad,false,'group media bytesIncluded declaration required');
 SELECT jsonb_set(good,'{datasets}',jsonb_agg(CASE WHEN x->>'key'='ownGroupMedia' THEN jsonb_set(x,'{fields}',(x->'fields')||'"storage_path"'::jsonb) ELSE x END ORDER BY x->>'key'))
 INTO bad FROM jsonb_array_elements(good->'datasets') x;
 PERFORM pg_temp.assert_export_binding(bad,false,'private Storage field rejected');
 PERFORM pg_temp.assert_export_binding(good,true,'restore original complete policy');
 UPDATE private.retention_policy_sets SET export_delivery=jsonb_set(export_delivery,'{contentSha256}',to_jsonb(repeat('0',64))) WHERE id='00000000-0000-4000-8000-00000000fc02';
 IF private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'FINAL_POLICY_HASH_DRIFT_ACCEPTED';END IF;
 PERFORM pg_temp.assert_export_binding(good,true,'restore content hash');
 UPDATE private.legal_document_versions SET retired_at=statement_timestamp(),is_active=false WHERE id='00000000-0000-4000-8000-00000000fc01';
 PERFORM pg_temp.assert_export_binding(good,false,'retired document');
 UPDATE private.legal_document_versions SET retired_at=null,is_active=true WHERE id='00000000-0000-4000-8000-00000000fc01';
 PERFORM pg_temp.assert_export_binding(good,true,'restore synthetic document');
END $policy_controls$;
SAVEPOINT missing_rule;
DELETE FROM private.retention_policy_rules WHERE id=(SELECT id FROM private.retention_policy_rules WHERE policy_id='00000000-0000-4000-8000-00000000fc02' ORDER BY data_class LIMIT 1);
SELECT pg_temp.assert_export_binding((SELECT original_delivery FROM final_policy_probe),false,'missing class rule');
ROLLBACK TO SAVEPOINT missing_rule;
SELECT pg_temp.assert_export_binding((SELECT original_delivery FROM final_policy_probe),true,'all class rules restored');
-- ROLLBACK-ONLY TECHNICAL TEST INPUT, never an approval/certification migration.
-- The entire structural predicate and its equality check remain in force. Only
-- its historical expected source constant is supplied with the exact tested
-- candidate digest, inside this savepoint, to exercise the guarded lifecycle.
-- Successful test execution is required before any separate durable rebaseline.
CREATE TEMP TABLE lifecycle_observations(name text PRIMARY KEY,document jsonb NOT NULL);
GRANT SELECT,INSERT,UPDATE ON lifecycle_observations TO authenticated,service_role;
CREATE TEMP TABLE lifecycle_seal_fixture AS
 SELECT private.closure_source_digest_v5() source_sha,
        private.closure_erasure_program_digest_v5() erasure_sha,
        pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure) original_definition;
DO $fixture_seal$ DECLARE s text;old_source text;candidate text;BEGIN
 SELECT source_sha,original_definition INTO s,old_source FROM lifecycle_seal_fixture;
 IF s IS NULL OR (SELECT erasure_sha FROM lifecycle_seal_fixture) IS NULL
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 THEN RAISE EXCEPTION 'LIFECYCLE_SEAL_FIXTURE_PRECONDITION';END IF;
 IF (length(old_source)-length(replace(old_source,'0201a7ccf74a3a5d0ed397d714392881af6ea1056b42f549097f9d3ecd9a4acb','')))/64<>1
 THEN RAISE EXCEPTION 'LIFECYCLE_HISTORICAL_SEAL_NOT_EXACT';END IF;
 candidate:=replace(old_source,'0201a7ccf74a3a5d0ed397d714392881af6ea1056b42f549097f9d3ecd9a4acb',s);
 EXECUTE candidate;
 -- This also proves every unmodified schema/trigger/ACL predicate, and proves
 -- the seal is not circularly included in the digest it compares.
 IF private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_source_digest_v5() IS DISTINCT FROM s
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM (SELECT erasure_sha FROM lifecycle_seal_fixture)
 THEN RAISE EXCEPTION 'LIFECYCLE_STRUCTURAL_OR_SEAL_FIXTURE_FAILED';END IF;
 INSERT INTO private.closure_erasure_source_v5(singleton,sha256) VALUES(true,s);
 IF private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'
 OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'LIFECYCLE_OWNER_ERASURE_BINDING_MISSING';END IF;
 INSERT INTO lifecycle_observations VALUES('technicalInput',jsonb_build_object('source',s,
  'erasure',(SELECT erasure_sha FROM lifecycle_seal_fixture),'temporaryInput',true,
  'legalPolicyAttested',false,'durableCertificateCreated',false));
END $fixture_seal$;
SAVEPOINT seal_negative;
UPDATE private.closure_erasure_source_v5 SET sha256=repeat('0',64);
DO $mismatch$ BEGIN
 IF private.closure_erasure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'LIFECYCLE_SOURCE_BINDING_MISMATCH_ACCEPTED';END IF;
END $mismatch$;
ROLLBACK TO SAVEPOINT seal_negative;

-- Prepared by real AI pin RPCs. No Gemini call, manufactured provider result
-- or external geocoder request is made: the synthetic prepared response is
-- explicit fixture data for export/erasure ownership and cascade tests.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 VALUES('00000000-0000-4000-8000-00000000fc11','00000000-0000-4000-8000-00000000bb02','NEED_INTAKE','OPEN','NEED_FACT_V2');
INSERT INTO public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source,scope,
 confidence,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
 VALUES('00000000-0000-4000-8000-00000000bb02','00000000-0000-4000-8000-00000000fc11','need.title','"LAB privatni pin"','CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',
 1,'00000000-0000-4000-8000-00000000bb02',statement_timestamp(),'NEED_FACT_V2','TEXT','LAB privatni pin');
SET LOCAL ROLE authenticated;
DO $pin$ DECLARE r jsonb;v jsonb;saved jsonb;BEGIN
 r:=public.rpc_get_need_location_review('00000000-0000-4000-8000-00000000fc11');
 v:='{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Detelinara"}},"exactAddress":null,"accessNotes":"LAB ulaz samo za vlasnika","resolvedLocation":{"version":1,"binding":{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Detelinara"}},"exactAddress":null},"points":[{"slot":"start","latitudeE6":45260000,"longitudeE6":19810000,"origin":{"kind":"MANUAL_PIN"}}]}}'::jsonb;
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000fc11',r->>'revision',v,true);
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_PIN_NOT_SAVED';END IF;
 INSERT INTO lifecycle_observations VALUES('pinReview',saved);
END $pin$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $prepared_pin$ DECLARE c jsonb;r text:=(SELECT document#>>'{review,revision}' FROM lifecycle_observations WHERE name='pinReview');BEGIN
 c:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000bb02','00000000-0000-4000-8000-00000000fc11',r);
 IF c->>'state' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'LIFECYCLE_PIN_CONTEXT_NOT_READY';END IF;
 PERFORM public.rpc_ai_store_confirmed_pin_result_service('00000000-0000-4000-8000-00000000bb02','00000000-0000-4000-8000-00000000fc11',r,c->>'contextHash','LAB sintetički pripremljen odgovor za privatni pin.',false,null,false,null);
END $prepared_pin$;
RESET ROLE;
-- Actual request/claim/complete/grant/revoke RPCs. Storage rows below represent
-- metadata only; no claim is made about HTTP byte transfer or signed URLs.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO lifecycle_observations VALUES('exportRequest',public.rpc_request_data_export('lifecycle_export_20261211'));
DO $replay$ BEGIN
 IF public.rpc_request_data_export('lifecycle_export_20261211')->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_REQUEST_REPLAY';END IF;
END $replay$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO lifecycle_observations SELECT 'exportClaim',public.rpc_claim_data_export((document->>'receiptId')::uuid,'00000000-0000-4000-8000-00000000bb02') FROM lifecycle_observations WHERE name='exportRequest';
RESET ROLE;
DO $snapshot$ DECLARE c jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportClaim');d jsonb;peer jsonb;BEGIN
 IF c->>'kind' IS DISTINCT FROM 'CLAIMED' THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_NOT_CLAIMED: %',c;END IF;
 d:=(c->>'snapshotText')::jsonb;
 peer:=private.data_export_snapshot('00000000-0000-4000-8000-00000000bb03',gen_random_uuid(),private.data_export_policy_binding(),clock_timestamp())::jsonb;
 IF d#>'{datasetCounts,ownGroupMedia}' IS DISTINCT FROM '1'::jsonb OR d#>>'{datasets,ownGroupMedia,0,kind}' IS DISTINCT FROM 'PHOTO'
 OR peer#>>'{datasets,ownGroupMedia,0,kind}' IS DISTINCT FROM 'VOICE'
 OR d#>'{datasetCounts,aiPinPending}' IS DISTINCT FROM '1'::jsonb OR d#>'{datasetCounts,aiPinResults}' IS DISTINCT FROM '1'::jsonb
 OR peer#>'{datasetCounts,aiPinPending}' IS DISTINCT FROM '0'::jsonb OR peer#>'{datasetCounts,aiPinResults}' IS DISTINCT FROM '0'::jsonb
 OR (d#>'{datasets,ownGroupMedia}')::text~'(storage_path|group-photo-v5|group-voice-v5|sanitized_sha256)'
 OR (d#>'{datasets,aiPinResults}')::text LIKE '%contextHash%'
 OR peer::text LIKE '%LAB ulaz samo za vlasnika%'
 THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_OWNERSHIP_OR_PRIVATE_FIELD';END IF;
 INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) VALUES('data-export-artifacts',c->>'objectPath',c->>'accountId',jsonb_build_object('size',(c->>'byteLength')::bigint,'mimetype','application/json'));
 INSERT INTO lifecycle_observations VALUES('exportOwnedCounts',d->'datasetCounts');
END $snapshot$;
SET LOCAL ROLE service_role;
DO $complete$ DECLARE c jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportClaim');r jsonb;BEGIN
 BEGIN
  PERFORM public.rpc_complete_data_export((c->>'receiptId')::uuid,(c->>'attemptId')::uuid,(c->>'byteLength')::bigint,repeat('0',64));
  RAISE EXCEPTION 'LIFECYCLE_EXPORT_WRONG_HASH_ACCEPTED';
 EXCEPTION WHEN invalid_parameter_value THEN NULL;END;
 r:=public.rpc_complete_data_export((c->>'receiptId')::uuid,(c->>'attemptId')::uuid,(c->>'byteLength')::bigint,c->>'sha256');
 IF r->>'status' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_NOT_READY';END IF;
 IF public.rpc_complete_data_export((c->>'receiptId')::uuid,(c->>'attemptId')::uuid,(c->>'byteLength')::bigint,c->>'sha256')->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_COMPLETE_REPLAY';END IF;
END $complete$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb03","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb13"}',true);
SET LOCAL ROLE authenticated;
DO $foreign$ DECLARE c jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportClaim');denied boolean:=false;BEGIN
 BEGIN PERFORM public.rpc_authorize_data_export_download((c->>'receiptId')::uuid,(c->>'attemptId')::uuid);
 EXCEPTION WHEN OTHERS THEN IF SQLERRM<>'DATA_EXPORT_REQUEST_NOT_FOUND' OR SQLSTATE<>'P0002' THEN RAISE;END IF;denied:=true;END;
 IF NOT denied THEN RAISE EXCEPTION 'LIFECYCLE_FOREIGN_EXPORT_AUTHORIZED';END IF;
END $foreign$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO lifecycle_observations SELECT 'exportGrant',public.rpc_authorize_data_export_download((document->>'receiptId')::uuid,(document->>'attemptId')::uuid) FROM lifecycle_observations WHERE name='exportClaim';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $resolve$ DECLARE g jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportGrant');c jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportClaim');r jsonb;BEGIN
 r:=public.rpc_resolve_data_export_download((g->>'receiptId')::uuid,(g->>'downloadGrantId')::uuid,'00000000-0000-4000-8000-00000000bb02');
 IF r->>'objectPath' IS DISTINCT FROM c->>'objectPath' OR r->>'sha256' IS DISTINCT FROM c->>'sha256' THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_EXACT_DESCRIPTOR';END IF;
END $resolve$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
SET LOCAL ROLE authenticated;
DO $revoke$ DECLARE g jsonb:=(SELECT document FROM lifecycle_observations WHERE name='exportGrant');r jsonb;BEGIN
 IF public.rpc_confirm_data_export_download((g->>'receiptId')::uuid,(g->>'downloadGrantId')::uuid) IS DISTINCT FROM true THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_LIVE_GRANT_REJECTED';END IF;
 r:=public.rpc_revoke_data_export_download((g->>'receiptId')::uuid);
 IF public.rpc_confirm_data_export_download((g->>'receiptId')::uuid,(g->>'downloadGrantId')::uuid) IS DISTINCT FROM false THEN RAISE EXCEPTION 'LIFECYCLE_EXPORT_REVOKED_GRANT_ACCEPTED';END IF;
 INSERT INTO lifecycle_observations VALUES('exportRevoke',r);
END $revoke$;
RESET ROLE;
-- The revoked export object remains for the actual closure Storage cleanup,
-- which must delete both this artifact and the same owner's group photo.
-- A one-second SYNTHETIC policy exercises actual observed abandonment; this
-- is not the approved production duration. No origin trigger is disabled and
-- no abandonment timestamp is backdated. Outer rollback removes the policy.
DO $retention_policy$ DECLARE p jsonb;BEGIN
 p:=jsonb_build_object('schemaVersion',1,'adapterVersion','P3_AI_ABANDONED_UNBOUND_V1',
 'dataClass','AI_VOLATILE','dataset','AI_ABANDONED_UNBOUND','action','DELETE','trigger','OBSERVED_ABANDONMENT',
 'retentionSeconds',1,'privacyDocumentId','00000000-0000-4000-8000-00000000fc01',
 'privacyContentSha256',(SELECT content_sha256 FROM private.legal_document_versions WHERE id='00000000-0000-4000-8000-00000000fc01'));
 UPDATE private.retention_policy_sets SET retention_execution=p||jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex')) WHERE id='00000000-0000-4000-8000-00000000fc02';
 IF private.retention_execution_binding() IS NULL THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_FIXTURE_POLICY_REJECTED';END IF;
END $retention_policy$;
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 VALUES('00000000-0000-4000-8000-00000000fc21','00000000-0000-4000-8000-00000000bb05','NEED_INTAKE','OPEN','NEED_FACT_V2');
INSERT INTO public.ai_messages(id,account_id,conversation_id,role,body,proposed_fact_ids)
 VALUES('00000000-0000-4000-8000-00000000fc22','00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000fc21','USER','LAB napušten razgovor bez vezanih činjenica.','{}');
UPDATE public.ai_conversations SET status='ABANDONED' WHERE id='00000000-0000-4000-8000-00000000fc21';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.rpc_set_retention_hold('00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000fc21','lifecycle_ai_hold',true,0);
SELECT pg_sleep(1.1);
DO $held_claim$ BEGIN
 IF public.rpc_claim_retention_job('00000000-0000-4000-8000-00000000bb05')->>'kind' IS DISTINCT FROM 'NONE' THEN RAISE EXCEPTION 'LIFECYCLE_HELD_RETENTION_CLAIMED';END IF;
END $held_claim$;
SELECT public.rpc_set_retention_hold('00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000fc21','lifecycle_ai_hold',false,1);
INSERT INTO lifecycle_observations VALUES('retentionClaim',public.rpc_claim_retention_job('00000000-0000-4000-8000-00000000bb05'));
DO $claim$ DECLARE j jsonb:=(SELECT document FROM lifecycle_observations WHERE name='retentionClaim');BEGIN
 IF j->>'kind' IS DISTINCT FROM 'CLAIMED' THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_NOT_CLAIMED: %',j;END IF;
 BEGIN PERFORM public.rpc_execute_retention_job((j->>'jobId')::uuid,gen_random_uuid());RAISE EXCEPTION 'LIFECYCLE_STALE_RETENTION_ATTEMPT_ACCEPTED';EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL;END;
END $claim$;
RESET ROLE;
SAVEPOINT retention_hold_race;
SET LOCAL ROLE service_role;
SELECT public.rpc_set_retention_hold('00000000-0000-4000-8000-00000000bb05','00000000-0000-4000-8000-00000000fc21','lifecycle_ai_hold',true,2);
DO $held_execute$ DECLARE j jsonb:=(SELECT document FROM lifecycle_observations WHERE name='retentionClaim');r jsonb;BEGIN
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 IF r->>'status' IS DISTINCT FROM 'BLOCKED' OR r->>'code' IS DISTINCT FROM 'HELD' THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_HOLD_RACE_IGNORED';END IF;
END $held_execute$;
RESET ROLE;
ROLLBACK TO SAVEPOINT retention_hold_race;
SAVEPOINT retention_policy_race;
UPDATE private.retention_policy_sets SET retention_execution=jsonb_set(retention_execution,'{retentionSeconds}','2'::jsonb) WHERE id='00000000-0000-4000-8000-00000000fc02';
UPDATE private.retention_policy_sets SET retention_execution=jsonb_set(retention_execution,'{contentSha256}',to_jsonb(encode(extensions.digest(convert_to((retention_execution-'contentSha256')::text,'UTF8'),'sha256'),'hex'))) WHERE id='00000000-0000-4000-8000-00000000fc02';
SET LOCAL ROLE service_role;
DO $policy_changed$ DECLARE j jsonb:=(SELECT document FROM lifecycle_observations WHERE name='retentionClaim');r jsonb;BEGIN
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 IF r->>'code' IS DISTINCT FROM 'POLICY_CHANGED' THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_POLICY_RACE_IGNORED';END IF;
END $policy_changed$;
RESET ROLE;
ROLLBACK TO SAVEPOINT retention_policy_race;
SET LOCAL ROLE service_role;
DO $retained_delete$ DECLARE j jsonb:=(SELECT document FROM lifecycle_observations WHERE name='retentionClaim');r jsonb;BEGIN
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 IF r->>'status' IS DISTINCT FROM 'SUCCEEDED' OR r->'deletedMessages' IS DISTINCT FROM '1'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_DID_NOT_DELETE: %',r;END IF;
 IF public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid)->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_RESULT_REPLAY';END IF;
 INSERT INTO lifecycle_observations VALUES('retentionResult',r);
END $retained_delete$;
RESET ROLE;
DO $retention_readback$ BEGIN
 IF EXISTS(SELECT 1 FROM public.ai_conversations WHERE id='00000000-0000-4000-8000-00000000fc21')
 OR EXISTS(SELECT 1 FROM public.ai_messages WHERE id='00000000-0000-4000-8000-00000000fc22')
 THEN RAISE EXCEPTION 'LIFECYCLE_RETENTION_CASCADE_INCOMPLETE';END IF;
END $retention_readback$;
-- The driver invokes the actual start/review/claim/dispatch/redaction/complete/
-- finalize functions. It never inserts a redaction certificate or marks an
-- action/step successful itself. Metadata-only external-result seams below
-- remain explicit; a native SQL result is not an HTTP/GoTrue/Storage proof.
CREATE FUNCTION pg_temp.start_closure(a uuid,s uuid) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE p jsonb;r jsonb;c uuid:=gen_random_uuid();started jsonb;BEGIN
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',s)::text,true);
 p:=public.rpc_prepare_account_closure(a,0,gen_random_uuid());
 r:=public.rpc_review_account_closure_execution(a);
 IF r->'ready' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_CLOSURE_NOT_READY: %',r;END IF;
 started:=public.rpc_start_account_closure_execution(a,(r->>'requestId')::uuid,(r->>'revision')::int,c,r->>'policySha256');
 IF started->>'state' IS DISTINCT FROM 'EXECUTING' THEN RAISE EXCEPTION 'LIFECYCLE_CLOSURE_NOT_STARTED';END IF;
 IF public.rpc_start_account_closure_execution(a,(r->>'requestId')::uuid,(r->>'revision')::int,c,r->>'policySha256')->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_START_REPLAY';END IF;
 BEGIN PERFORM public.rpc_start_account_closure_execution(a,(r->>'requestId')::uuid,(r->>'revision')::int,c,repeat('0',64));RAISE EXCEPTION 'LIFECYCLE_START_KEY_REUSED_ACCEPTED';EXCEPTION WHEN invalid_parameter_value THEN NULL;END;
 RETURN started;
END $f$;
CREATE FUNCTION pg_temp.finish_closure(a uuid,g uuid,expected_terminal text) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE c jsonb;d jsonb;finished jsonb;k text;guarded boolean:=false;progress integer:=0;initial_storage integer;BEGIN
 PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
 SELECT count(*) INTO initial_storage FROM private.closure_actions_v5 WHERE generation=g AND kind='STORAGE_DELETE';
 LOOP
  progress:=progress+1;
  IF progress>500 THEN RAISE EXCEPTION 'LIFECYCLE_NO_FINITE_PROGRESS: %',a;END IF;
  c:=public.rpc_claim_account_closure_action_service(a,g);k:=c->>'kind';
  IF k='EXCEPTIONS_PENDING' THEN
   IF expected_terminal<>'EXCEPTIONS_PENDING' THEN RAISE EXCEPTION 'LIFECYCLE_UNEXPECTED_EXCEPTION: %',c;END IF;
   IF EXISTS(SELECT 1 FROM private.closure_actions_v5 WHERE generation=g AND kind='AUTH_IDENTITY_ERASE' AND state<>'PENDING') THEN RAISE EXCEPTION 'LIFECYCLE_HELD_ACCOUNT_AUTH_ADMITTED';END IF;
   RETURN c||jsonb_build_object('iterations',progress,'initialStorageActions',initial_storage);
  ELSIF k='FINALIZE' THEN
   IF expected_terminal<>'CLOSED' THEN RAISE EXCEPTION 'LIFECYCLE_HELD_ACCOUNT_FINALIZABLE';END IF;
   finished:=public.rpc_finalize_account_closure_service(a,g);
   IF finished->>'state' IS DISTINCT FROM 'CLOSED' OR finished->>'relationalOutcome' IS DISTINCT FROM 'ORDINARY_PERSONAL_CONTENT_ERASED'
   OR public.rpc_finalize_account_closure_service(a,g) IS DISTINCT FROM finished
   OR public.rpc_claim_account_closure_action_service(a,g)->>'kind' IS DISTINCT FROM 'CLOSED'
   THEN RAISE EXCEPTION 'LIFECYCLE_FINALIZE_OR_REPLAY';END IF;
   RETURN finished||jsonb_build_object('iterations',progress,'initialStorageActions',initial_storage);
  ELSIF k NOT IN('STORAGE_DELETE','RELATIONAL_REDACT','AUTH_IDENTITY_ERASE') OR k IS NULL THEN RAISE EXCEPTION 'LIFECYCLE_UNKNOWN_ACTION: %',c;
  END IF;
  IF NOT guarded THEN
   BEGIN PERFORM public.rpc_dispatch_account_closure_action_service(a,g,(c->>'actionId')::uuid,gen_random_uuid());RAISE EXCEPTION 'LIFECYCLE_STALE_CLOSURE_ATTEMPT_ACCEPTED';EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL;END;
   BEGIN PERFORM public.rpc_finalize_account_closure_service(a,g);RAISE EXCEPTION 'LIFECYCLE_EARLY_FINALIZE_ACCEPTED';EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE;END IF;END;
   guarded:=true;
  END IF;
  IF c->>'state'='PENDING' THEN
   d:=public.rpc_dispatch_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid);
   IF d->'admitted' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_ACTION_NOT_ADMITTED';END IF;
   IF public.rpc_dispatch_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid)->'admitted' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_DUPLICATE_ACTION_ADMITTED';END IF;
  END IF;
  IF k='STORAGE_DELETE' THEN
   IF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=c->>'bucket' AND name=c->>'objectPath') THEN
    BEGIN PERFORM public.rpc_complete_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid,'STORAGE_OBJECT_ABSENT');RAISE EXCEPTION 'LIFECYCLE_PRESENT_STORAGE_ATTESTATION_ACCEPTED';EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_STORAGE_NOT_CLEAN' THEN RAISE;END IF;END;
   END IF;
   -- Managed Supabase forbids even a direct metadata DELETE. Preserve this
   -- platform boundary: neither bypass it nor manufacture an absent object.
   -- This intentionally ends the media branch before relational/Auth work.
   IF expected_terminal<>'STORAGE_API_REQUIRED' THEN RAISE EXCEPTION 'LIFECYCLE_UNEXPECTED_STORAGE_DEPENDENCY';END IF;
   BEGIN
    DELETE FROM storage.objects WHERE bucket_id=c->>'bucket' AND name=c->>'objectPath';
    RAISE EXCEPTION 'LIFECYCLE_MANAGED_STORAGE_GUARD_NOT_ENFORCED';
   EXCEPTION WHEN insufficient_privilege THEN
    IF position('Direct deletion from storage tables is not allowed' IN SQLERRM)=0 THEN RAISE;END IF;
   END;
   IF NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=c->>'bucket' AND name=c->>'objectPath')
   OR EXISTS(SELECT 1 FROM private.closure_actions_v5 WHERE generation=g AND kind IN('RELATIONAL_REDACT','AUTH_IDENTITY_ERASE') AND state<>'PENDING')
   THEN RAISE EXCEPTION 'LIFECYCLE_STORAGE_BOUNDARY_BYPASSED';END IF;
   RETURN jsonb_build_object('kind','STORAGE_API_REQUIRED','accountId',a,'generation',g,'admittedKind',k,
    'bucket',c->>'bucket','iterations',progress,'initialStorageActions',initial_storage,
    'managedDirectDeleteRefused',true,'storageAbsenceVerified',false,'relationalStarted',false,'authStarted',false);
  ELSIF k='RELATIONAL_REDACT' THEN
   d:=public.rpc_redact_account_closure_step_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid);
   IF EXISTS(SELECT 1 FROM private.closure_redaction_certificate_v5) THEN RAISE EXCEPTION 'LIFECYCLE_REDACTION_CERTIFICATE_LEAK';END IF;
  ELSE
   -- Negative before the external seam: a running Auth identity is rejected.
   BEGIN PERFORM public.rpc_complete_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');RAISE EXCEPTION 'LIFECYCLE_LIVE_AUTH_ATTESTATION_ACCEPTED';EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE;END IF;END;
   -- Synthetic GoTrue readback representation only. All IDs belong to this
   -- transaction's synthetic users; no real HTTP deletion is implied.
   UPDATE auth.users SET deleted_at=clock_timestamp(),email=null,phone=null,encrypted_password='',
    raw_user_meta_data='{}',raw_app_meta_data='{}',confirmation_token='',recovery_token='',
    email_change_token_current='',email_change_token_new='',phone_change_token=''
    WHERE id=a;
   -- The independently checked session condition must still prevent success.
   IF EXISTS(SELECT 1 FROM auth.sessions WHERE user_id=a) THEN
    BEGIN PERFORM public.rpc_complete_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');RAISE EXCEPTION 'LIFECYCLE_LIVE_SESSION_ATTESTATION_ACCEPTED';EXCEPTION WHEN SQLSTATE '55000' THEN IF SQLERRM<>'CLOSURE_AUTH_NOT_CLOSED' THEN RAISE;END IF;END;
   END IF;
   DELETE FROM auth.sessions WHERE user_id=a;
   DELETE FROM auth.mfa_factors WHERE user_id=a;
   DELETE FROM auth.refresh_tokens WHERE user_id=a::text;
   DELETE FROM auth.one_time_tokens WHERE user_id=a;
   DELETE FROM auth.webauthn_credentials WHERE user_id=a;
   DELETE FROM auth.identities WHERE user_id=a;
   d:=public.rpc_complete_account_closure_action_service(a,g,(c->>'actionId')::uuid,(c->>'attemptId')::uuid,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
   IF d->>'state' IS DISTINCT FROM 'VERIFIED' THEN RAISE EXCEPTION 'LIFECYCLE_AUTH_NOT_VERIFIED';END IF;
  END IF;
 END LOOP;
END $f$;

-- A real support command captures the exact visible group voice as evidence.
-- This branch must retain that object and ordinary progress must stop before
-- Auth. Rolling back the branch does NOT claim that closing a case releases a
-- legal hold: the unheld branch below is a separate test scenario.
SAVEPOINT scoped_group_voice;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb01","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb11"}',true);
SET LOCAL ROLE authenticated;
DO $capture$ DECLARE m jsonb:=(SELECT doc FROM group_media_probe WHERE name='voice_message');p jsonb;r jsonb;BEGIN
 p:=jsonb_build_object('channel','SERVICE','topic','TECHNICAL','title','LAB scoped group voice',
 'body','LAB sintetička provera očuvanja konkretnog grupnog glasa.','desiredOutcome',null,
 'context',jsonb_build_object('kind','GROUP_MESSAGE','id',m->>'messageId','revision',null),'evidence','[]'::jsonb);
 r:=public.rpc_support_submit_v5(auth.uid(),gen_random_uuid(),'CREATE',null,null,p::text);
 INSERT INTO lifecycle_observations VALUES('supportCapture',r);
END $capture$;
RESET ROLE;
INSERT INTO lifecycle_observations VALUES('heldVoiceStart',pg_temp.start_closure('00000000-0000-4000-8000-00000000bb03','00000000-0000-4000-8000-00000000bb13'));
DO $held$ DECLARE a uuid:='00000000-0000-4000-8000-00000000bb03';g uuid:=(SELECT(document->>'generation')::uuid FROM lifecycle_observations WHERE name='heldVoiceStart');r jsonb;p text;BEGIN
 SELECT storage_path INTO STRICT p FROM private.group_media_uploads_v5 WHERE account_id=a AND kind='VOICE';
 IF NOT private.closure_erasure_media_protected_v5(a,p) THEN RAISE EXCEPTION 'LIFECYCLE_SUPPORT_DID_NOT_PROTECT_VOICE';END IF;
 IF EXISTS(SELECT 1 FROM private.closure_actions_v5 WHERE generation=g AND object_path=p) THEN RAISE EXCEPTION 'LIFECYCLE_PROTECTED_VOICE_QUEUED';END IF;
 r:=pg_temp.finish_closure(a,g,'EXCEPTIONS_PENDING');
 IF NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='agreement-voice' AND name=p)
 OR NOT EXISTS(SELECT 1 FROM private.group_media_uploads_v5 WHERE account_id=a AND kind='VOICE')
 OR NOT EXISTS(SELECT 1 FROM auth.users WHERE id=a AND deleted_at IS NULL)
 THEN RAISE EXCEPTION 'LIFECYCLE_HELD_VOICE_OR_IDENTITY_ERASED';END IF;
 RAISE NOTICE 'LIFECYCLE_SCOPED_GROUP_VOICE_PASS %',r;
END $held$;
ROLLBACK TO SAVEPOINT scoped_group_voice;

INSERT INTO lifecycle_observations VALUES('photoClosureStart',pg_temp.start_closure('00000000-0000-4000-8000-00000000bb02','00000000-0000-4000-8000-00000000bb12'));
INSERT INTO lifecycle_observations SELECT 'photoClosureResult',pg_temp.finish_closure('00000000-0000-4000-8000-00000000bb02',(document->>'generation')::uuid,'STORAGE_API_REQUIRED') FROM lifecycle_observations WHERE name='photoClosureStart';
INSERT INTO lifecycle_observations VALUES('voiceClosureStart',pg_temp.start_closure('00000000-0000-4000-8000-00000000bb03','00000000-0000-4000-8000-00000000bb13'));
INSERT INTO lifecycle_observations SELECT 'voiceClosureResult',pg_temp.finish_closure('00000000-0000-4000-8000-00000000bb03',(document->>'generation')::uuid,'STORAGE_API_REQUIRED') FROM lifecycle_observations WHERE name='voiceClosureStart';
DO $media_boundary_readback$ BEGIN
 IF (SELECT count(*) FROM storage.objects)<>3
 OR NOT EXISTS(SELECT 1 FROM private.group_media_uploads_v5 WHERE account_id='00000000-0000-4000-8000-00000000bb02' AND kind='PHOTO')
 OR NOT EXISTS(SELECT 1 FROM private.group_media_uploads_v5 WHERE account_id='00000000-0000-4000-8000-00000000bb03' AND kind='VOICE')
 OR EXISTS(SELECT 1 FROM private.closure_redaction_certificate_v5)
 OR (SELECT count(*) FROM auth.users WHERE deleted_at IS NULL)<>5
 THEN RAISE EXCEPTION 'LIFECYCLE_MEDIA_BOUNDARY_WAS_NOT_PRESERVED';END IF;
END $media_boundary_readback$;

-- SQL_ONLY_PIN_FIXTURE is inserted here by the offline generator. It creates
-- a distinct owned conversation for bb04, which has no Storage object/upload.
-- It does not alter, rename or hide any media row from the preceding branches.
-- Prepared by real AI pin RPCs. No Gemini call, manufactured provider result
-- or external geocoder request is made: the synthetic prepared response is
-- explicit fixture data for export/erasure ownership and cascade tests.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb04","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb14"}',true);
INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 VALUES('00000000-0000-4000-8000-00000000fc31','00000000-0000-4000-8000-00000000bb04','NEED_INTAKE','OPEN','NEED_FACT_V2');
INSERT INTO public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source,scope,
 confidence,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
 VALUES('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000fc31','need.title','"LAB privatni pin"','CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',
 1,'00000000-0000-4000-8000-00000000bb04',statement_timestamp(),'NEED_FACT_V2','TEXT','LAB privatni pin');
SET LOCAL ROLE authenticated;
DO $pin$ DECLARE r jsonb;v jsonb;saved jsonb;BEGIN
 r:=public.rpc_get_need_location_review('00000000-0000-4000-8000-00000000fc31');
 v:='{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Detelinara"}},"exactAddress":null,"accessNotes":"LAB ulaz samo za vlasnika","resolvedLocation":{"version":1,"binding":{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Detelinara"}},"exactAddress":null},"points":[{"slot":"start","latitudeE6":45260000,"longitudeE6":19810000,"origin":{"kind":"MANUAL_PIN"}}]}}'::jsonb;
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000fc31',r->>'revision',v,true);
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_PIN_NOT_SAVED';END IF;
 INSERT INTO lifecycle_observations VALUES('sqlOnlyPinReview',saved);
END $pin$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $prepared_pin$ DECLARE c jsonb;r text:=(SELECT document#>>'{review,revision}' FROM lifecycle_observations WHERE name='sqlOnlyPinReview');BEGIN
 c:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000fc31',r);
 IF c->>'state' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'LIFECYCLE_PIN_CONTEXT_NOT_READY';END IF;
 PERFORM public.rpc_ai_store_confirmed_pin_result_service('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000fc31',r,c->>'contextHash','LAB sintetički pripremljen odgovor za privatni pin.',false,null,false,null);
END $prepared_pin$;
RESET ROLE;

INSERT INTO public.ai_messages(id,account_id,conversation_id,role,body,proposed_fact_ids)
 VALUES('00000000-0000-4000-8000-00000000fc32','00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000fc31','USER','LAB privatna poruka za stvarnu relacionu redakciju.','{}');
INSERT INTO lifecycle_observations VALUES('sqlOnlyClosureStart',pg_temp.start_closure('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000bb14'));
INSERT INTO lifecycle_observations SELECT 'sqlOnlyClosureResult',pg_temp.finish_closure('00000000-0000-4000-8000-00000000bb04',(document->>'generation')::uuid,'CLOSED') FROM lifecycle_observations WHERE name='sqlOnlyClosureStart';
DO $sql_only_readback$ DECLARE a uuid:='00000000-0000-4000-8000-00000000bb04';BEGIN
 -- The admitted contract retains the pseudonymous conversation header. Its
 -- personal content, structured facts and both pin sidecars must be gone.
 IF EXISTS(SELECT 1 FROM public.ai_messages WHERE account_id=a)
 OR EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE account_id=a)
 OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_pending WHERE account_id=a)
 OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_results WHERE account_id=a)
 OR EXISTS(SELECT 1 FROM private.closure_redaction_certificate_v5)
 OR EXISTS(SELECT 1 FROM private.closure_actions_v5 WHERE account_id=a AND kind='STORAGE_DELETE')
 THEN RAISE EXCEPTION 'LIFECYCLE_SQL_ONLY_PIN_RESIDUE_OR_UNEXPECTED_MEDIA';END IF;
 IF (SELECT count(*) FROM auth.users WHERE deleted_at IS NULL)<>4 OR (SELECT count(*) FROM storage.objects)<>3
 THEN RAISE EXCEPTION 'LIFECYCLE_FOREIGN_IDENTITY_OR_STORAGE_CHANGED';END IF;
END $sql_only_readback$;
SELECT jsonb_build_object('qualification','NATIVE_CLOSURE_SCOPED_AND_RELATIONAL_SQL_PASS_STORAGE_HTTP_PENDING',
 'source',(SELECT source_sha FROM lifecycle_seal_fixture),'erasure',(SELECT erasure_sha FROM lifecycle_seal_fixture),
 'catalogCount',jsonb_array_length(private.data_export_dataset_catalog()),
 'photoClosure',(SELECT document FROM lifecycle_observations WHERE name='photoClosureResult'),
 'voiceClosure',(SELECT document FROM lifecycle_observations WHERE name='voiceClosureResult'),
 'sqlOnlyClosure',(SELECT document FROM lifecycle_observations WHERE name='sqlOnlyClosureResult'),
 'retention',(SELECT document FROM lifecycle_observations WHERE name='retentionResult'),
 'exportOwnedCounts',(SELECT document FROM lifecycle_observations WHERE name='exportOwnedCounts'),
 'fullR10Qualified',false,'storageHttpQualified',false,'authHttpQualified',false,
 'boundary','ROLLBACK_ONLY_TECHNICAL_INPUT_NOT_DURABLE_CERTIFICATE_HTTP_STORAGE_GOTRUE_OR_DEVICE_PROOF') AS qualification;

RESET ROLE;
ROLLBACK TO SAVEPOINT all_lifecycle_fixture;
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
SELECT 'LIFECYCLE_FIXTURES_REMOVED_AND_READINESS_RESTORED' AS qualification;
ROLLBACK;
