-- Existing producer RPCs retain identity checks and return terminal FAILED receipts.

CREATE OR REPLACE FUNCTION private.media_asset_document(a private.owned_media_assets)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('assetId',v.id,'accountId',v.account_id,'scope',v.scope,'conversationId',v.conversation_id,'profileId',v.profile_id,
  'clientRequestId',v.client_request_id,'state',v.state,'selected',v.selected,'ref',case when v.state='READY' then v.storage_path else null end,
  'sha256',case when v.state='READY' then v.sanitized_sha256 else null end,'width',case when v.state='READY' then v.width else null end,
  'height',case when v.state='READY' then v.height else null end,'byteSize',case when v.state='READY' then v.byte_size else null end,
  'contentType','image/jpeg','authoritative',true)
 FROM jsonb_populate_record(NULL::private.owned_media_assets,private.retention_upload_project('private.owned_media_assets',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_document_v5(a private.agreement_photo_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',v.account_id,'agreementId',v.agreement_id,'agreementVersion',v.agreement_version,'clientRequestId',v.client_request_id,
 'assetId',v.id,'state',v.state,'attachedMessageId',v.attached_message_id,'photo',case when v.state='READY' then jsonb_build_object('assetId',v.id,'width',v.width,'height',v.height,'byteSize',v.byte_size,'contentType','image/jpeg') else null end,'authoritative',true)
 FROM jsonb_populate_record(NULL::private.agreement_photo_uploads_v5,private.retention_upload_project('private.agreement_photo_uploads_v5',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_document_v1(a private.agreement_voice_uploads_v1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId', v.account_id, 'agreementId', v.agreement_id, 'agreementVersion', v.agreement_version, 'clientRequestId', v.client_request_id,
    'assetId', v.id, 'state', v.state, 'attachedMessageId', v.attached_message_id,
    'voice', case when v.state = 'READY' then jsonb_build_object('assetId', v.id, 'durationMs', v.duration_ms, 'byteSize', v.byte_size, 'contentType', 'audio/mp4') else null end,
    'authoritative', true)
 FROM jsonb_populate_record(NULL::private.agreement_voice_uploads_v1,private.retention_upload_project('private.agreement_voice_uploads_v1',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION private.group_media_document_v5(a private.group_media_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',v.account_id,'groupId',v.group_id,'clientRequestId',v.client_request_id,'assetId',v.id,
  'kind',v.kind,'state',v.state,'attachedMessageId',v.attached_message_id,'media',private.group_media_metadata_v5(v),'authoritative',true)
 FROM jsonb_populate_record(NULL::private.group_media_uploads_v5,private.retention_upload_project('private.group_media_uploads_v5',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_transfer_v5(a private.agreement_photo_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('receipt',private.agreement_photo_document_v5(v),'attemptId',v.attempt_id,'path',v.storage_path,'sha256',v.sanitized_sha256,
 'byteSize',v.byte_size,'dispatchState',v.dispatch_state,'dispatchOutcome',v.dispatch_outcome)
 FROM jsonb_populate_record(NULL::private.agreement_photo_uploads_v5,private.retention_upload_project('private.agreement_photo_uploads_v5',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_transfer_v1(a private.agreement_voice_uploads_v1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('receipt', private.agreement_voice_document_v1(v), 'attemptId', v.attempt_id, 'path', v.storage_path, 'sha256', v.validated_sha256,
    'byteSize', v.byte_size, 'durationMs', v.duration_ms, 'dispatchState', v.dispatch_state, 'dispatchOutcome', v.dispatch_outcome)
 FROM jsonb_populate_record(NULL::private.agreement_voice_uploads_v1,private.retention_upload_project('private.agreement_voice_uploads_v1',to_jsonb(a))) AS v;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_media_upload_service(p_account_id uuid, p_scope text, p_target_id uuid, p_client_request_id uuid, p_input_sha256 text, p_input_bytes integer, p_input_type text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; c public.ai_conversations; refs text[]; avatar_marker text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_account_id is null or p_target_id is null or p_client_request_id is null or p_scope is null or p_scope not in('TASK','AVATAR')
  or p_input_sha256 is null or p_input_sha256!~'^[a-f0-9]{64}$' or p_input_bytes is null or p_input_bytes not between 1 and 10485760
  or p_input_type is null or p_input_type not in('image/jpeg','image/png','image/webp') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(p_account_id);
 perform pg_advisory_xact_lock(hashtextextended('uskoci:media-upload:'||p_account_id::text||':'||p_client_request_id::text,130));
 if exists(select 1 from private.owned_media_assets x where x.account_id=p_account_id and x.client_request_id=p_client_request_id and x.state='CANCELLED') then raise exception 'MEDIA_COMMAND_CANCELLED' using errcode='55000'; end if;
 select * into a from private.owned_media_assets where account_id=p_account_id and client_request_id=p_client_request_id;
 if found then
  if a.scope is distinct from p_scope or coalesce(a.conversation_id,a.profile_id) is distinct from p_target_id or a.input_sha256 is distinct from p_input_sha256
   or a.input_bytes is distinct from p_input_bytes or a.input_type is distinct from p_input_type then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
  return jsonb_build_object('acquired',false,'attemptId',null,'asset',private.media_asset_document(a),'staged',case when a.state='STAGED' AND NOT private.retention_upload_retired('private.owned_media_assets',a.id) then
   jsonb_build_object('path',a.storage_path,'sha256',a.sanitized_sha256,'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome) else null end);
 end if;
 if p_scope='TASK' then
  c:=private.media_assert_task_edit(p_account_id,p_target_id); refs:=private.media_task_refs(c.id);
  if cardinality(refs)+(select count(*) from private.owned_media_assets where conversation_id=c.id and selected and state in('PROCESSING','STAGED')
   AND NOT private.retention_upload_retired('private.owned_media_assets',id))>=6
   then raise exception 'MEDIA_LIMIT_REACHED' using errcode='22023'; end if;
 else
  perform 1 from public.app_profiles where id=p_target_id and account_id=p_account_id and profile_status in('DRAFT','ACTIVE') for update;
  if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
  if exists(select 1 from private.owned_media_assets where profile_id=p_target_id and selected and state in('PROCESSING','STAGED')
   AND NOT private.retention_upload_retired('private.owned_media_assets',id))
   then raise exception 'MEDIA_UPLOAD_PENDING' using errcode='55000'; end if;
  select encode(extensions.digest((to_jsonb(p)-ARRAY['worker_dispatch_eligible_since','worker_dispatch_clock_source'])::text,'sha256'),'hex') into avatar_marker from public.app_profiles p where p.id=p_target_id;
 end if;
 insert into private.owned_media_assets(account_id,scope,conversation_id,profile_id,client_request_id,input_sha256,input_bytes,input_type,avatar_source_marker)
 values(p_account_id,p_scope,case when p_scope='TASK' then p_target_id end,case when p_scope='AVATAR' then p_target_id end,p_client_request_id,p_input_sha256,p_input_bytes,p_input_type,avatar_marker) returning * into a;
 return jsonb_build_object('acquired',true,'attemptId',a.attempt_id,'asset',private.media_asset_document(a),'staged',null);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_stage_media_upload_service(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid, p_sha256 text, p_width integer, p_height integer, p_byte_size integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; path text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'MEDIA_ATTEMPT_STALE' using errcode='PT409'; end if;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;

 if p_sha256 is null or p_sha256!~'^[a-f0-9]{64}$' or p_width is null or p_width not between 1 and 1600 or p_height is null or p_height not between 1 and 1600
  or p_byte_size is null or p_byte_size not between 1 and 5242880 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023'; end if;
 path:=a.account_id::text||'/v5/'||a.id::text||'/'||p_sha256||'.jpg';
 if a.state in('STAGED','READY') then
  if a.storage_path is distinct from path or a.width is distinct from p_width or a.height is distinct from p_height or a.byte_size is distinct from p_byte_size
  then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
 elsif a.state='PROCESSING' then
  update private.owned_media_assets set state='STAGED',sanitized_sha256=p_sha256,storage_path=path,width=p_width,height=p_height,byte_size=p_byte_size where id=a.id;
 else raise exception 'MEDIA_NOT_EDITABLE' using errcode='55000'; end if;
 return jsonb_build_object('path',path,'sha256',p_sha256,'byteSize',p_byte_size);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_dispatch_media_upload_service(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found or p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'MEDIA_ATTEMPT_STALE' using errcode='PT409'; end if;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;

 if a.state<>'STAGED' or a.dispatch_state<>'NOT_DISPATCHED' then return false; end if;
 update private.owned_media_assets set dispatch_state='DISPATCHING' where id=a.id;
 return true;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_settle_media_upload_service(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text, p_outcome text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found or a.sanitized_sha256 is distinct from p_storage_sha256 or p_storage_sha256 is null
  or p_outcome is null or p_outcome not in('STORED','REJECTED') then raise exception 'MEDIA_STORAGE_UNCONFIRMED' using errcode='PT409'; end if;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;
 if a.dispatch_state='SETTLED' then
  if a.dispatch_outcome is distinct from p_outcome then raise exception 'MEDIA_STORAGE_UNCONFIRMED' using errcode='PT409'; end if;
  return true;
 end if;
 if a.dispatch_state<>'DISPATCHING' then raise exception 'MEDIA_STORAGE_UNCONFIRMED' using errcode='PT409'; end if;
 update private.owned_media_assets set dispatch_state='SETTLED',dispatch_outcome=p_outcome,
  selected=case when p_outcome='REJECTED' then false else selected end where id=a.id;
 return true;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_media_upload_service(p_account_id uuid, p_asset_id uuid, p_storage_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets; c public.ai_conversations; refs text[];
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 -- Match conversation -> asset ordering with removal and final review.
 if a.scope='TASK' then select * into c from public.ai_conversations where id=a.conversation_id and account_id=p_account_id for update;
 else perform 1 from public.app_profiles where id=a.profile_id and account_id=p_account_id for update; end if;
 select * into a from private.owned_media_assets where id=p_asset_id for update;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;
 if a.state not in('STAGED','READY') or a.sanitized_sha256 is distinct from p_storage_sha256 or a.dispatch_state<>'SETTLED' or a.dispatch_outcome<>'STORED'
 then raise exception 'MEDIA_STORAGE_UNCONFIRMED' using errcode='PT409'; end if;
 if a.state='READY' then return private.media_asset_document(a); end if;
 update private.owned_media_assets set state='READY',selected=case when scope='TASK' and (c.id is null or c.status<>'OPEN') then false else selected end where id=a.id returning * into a;
 if a.scope='TASK' and a.selected then
  refs:=private.media_task_refs(c.id);
  if not(a.storage_path=any(refs)) then refs:=array_append(refs,a.storage_path); end if;
  perform private.media_write_task_refs(c,refs);
 end if;
 return private.media_asset_document(a);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_fail_media_upload_service(p_account_id uuid, p_asset_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=p_account_id for update;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if p_attempt_id is null or a.attempt_id is distinct from p_attempt_id then raise exception 'MEDIA_ATTEMPT_STALE' using errcode='PT409'; end if;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN RETURN private.media_asset_document(a);END IF;
 if a.state='PROCESSING' then update private.owned_media_assets set state='FAILED',selected=false where id=a.id returning * into a; end if;
 return private.media_asset_document(a);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_cancel_media_upload(p_conversation_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid := auth.uid(); c public.ai_conversations; a private.owned_media_assets; v_previous text;
begin
 if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_conversation_id is null or p_client_request_id is null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023'; end if;
 perform private.closure_assert_open(v_uid);
 -- Only the owner's own intake conversation may host the command. This is not an editability check: a draft
 -- that can no longer be edited may still retire an unconfirmed command identity.
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=v_uid;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 -- Same lock as the service claim: a delayed first send with this key waits here and then meets the tombstone.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:media-upload:'||v_uid::text||':'||p_client_request_id::text,130));
 -- RC02: preserve claim's advisory-first order, then lock conversation before asset.
 -- Re-read ownership under the lock; cancellation still does not require an editable draft.
 select * into c from public.ai_conversations where id=p_conversation_id and account_id=v_uid for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 select * into a from private.owned_media_assets where account_id=v_uid and client_request_id=p_client_request_id for update;
 if not found then
  insert into private.owned_media_assets(account_id,scope,conversation_id,client_request_id,state,selected,dispatch_state)
  values(v_uid,'TASK',c.id,p_client_request_id,'CANCELLED',false,'NOT_DISPATCHED');
  return jsonb_build_object('accountId',v_uid,'conversationId',c.id,'clientRequestId',p_client_request_id,
   'previousState',null,'assetId',null,'selected',false,'cancelled',true,'authoritative',true);
 end if;
 if a.scope<>'TASK' or a.conversation_id is distinct from c.id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409'; end if;
 if a.state='CANCELLED' then
  return jsonb_build_object('accountId',v_uid,'conversationId',c.id,'clientRequestId',p_client_request_id,
   'previousState',null,'assetId',null,'selected',false,'cancelled',true,'authoritative',true);
 end if;
 IF private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  RETURN jsonb_build_object('accountId',v_uid,'conversationId',a.conversation_id,'clientRequestId',a.client_request_id,
   'previousState','FAILED','assetId',a.id,'selected',false,'cancelled',true,'authoritative',true);
 END IF;
 v_previous := a.state;
 if a.state='READY' then
  -- An admitted photograph leaves the draft through the existing removal writer (refs plus selected=false);
  -- no Storage object is deleted here.
  perform public.rpc_remove_task_photo(a.conversation_id,a.id);
 elsif a.selected then
  -- PROCESSING/STAGED: the dispatch may still settle, but it can never select this photograph into the draft.
  -- FAILED is already retired.
  update private.owned_media_assets set selected=false where id=a.id;
 end if;
 select * into a from private.owned_media_assets where id=a.id;
 return jsonb_build_object('accountId',v_uid,'conversationId',a.conversation_id,'clientRequestId',a.client_request_id,
  'previousState',v_previous,'assetId',a.id,'selected',a.selected,'cancelled',true,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_discard_profile_avatar(p_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.owned_media_assets;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into a from private.owned_media_assets where id=p_asset_id and account_id=auth.uid() and scope='AVATAR';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 perform 1 from public.app_profiles where id=a.profile_id and account_id=auth.uid() for update;
 select * into a from private.owned_media_assets where id=p_asset_id for update;
 if a.avatar_apply_receipt is not null then raise exception 'MEDIA_NOT_EDITABLE' using errcode='55000'; end if;
 IF NOT private.retention_upload_retired('private.owned_media_assets',a.id) THEN
  update private.owned_media_assets set selected=false where id=a.id;
 END IF;
 return jsonb_build_object('assetId',a.id,'profileId',a.profile_id,'accountId',auth.uid(),'discarded',true,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_photo_upload_service_v5(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_photo_uploads_v5;ag public.agreements;v jsonb:=coalesce(p_input,'{}');acquired boolean:=false;items jsonb;begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_agreement_id is null or jsonb_typeof(v)<>'object' or p_operation is null
 or p_operation not in('CLAIM','READ','CANCEL','LIST','STAGE','DISPATCH','SETTLE','FAIL') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation<>'SETTLE' and not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 if p_operation='LIST' then
  if v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  perform private.agreement_photo_context_v5(p_account_id,p_agreement_id,null,false);
  select coalesce(jsonb_agg(private.agreement_photo_document_v5(x) order by x.created_at desc),'[]') into items
  from(select * from private.agreement_photo_uploads_v5 where account_id=p_account_id and agreement_id=p_agreement_id and state not in('FAILED','CANCELLED') and attached_message_id is null
   AND NOT private.retention_upload_retired('private.agreement_photo_uploads_v5',id) order by created_at desc limit 120)x;
  return jsonb_build_object('accountId',p_account_id,'agreementId',p_agreement_id,'uploads',items,'authoritative',true);
 end if;
 if p_key is null or p_version is null or p_version<1 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation in('CLAIM','STAGE','DISPATCH') then
  ag:=private.agreement_photo_context_v5(p_account_id,p_agreement_id,p_version,true);
 elsif p_operation<>'SETTLE' then
  perform private.agreement_photo_context_v5(p_account_id,p_agreement_id,null,false);
 end if;
 perform pg_advisory_xact_lock(private.agreement_photo_key_v5(p_account_id));
 select * into a from private.agreement_photo_uploads_v5 where account_id=p_account_id and client_request_id=p_key for update;
 if found and(a.agreement_id<>p_agreement_id or a.agreement_version<>p_version) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','CANCEL','DISPATCH','FAIL') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 IF a.id IS NOT NULL AND private.retention_upload_retired('private.agreement_photo_uploads_v5',a.id)
 AND p_operation IN('STAGE','DISPATCH','SETTLE') THEN RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;
 if p_operation='READ' then
  if a.id is null then return jsonb_build_object('receipt',jsonb_build_object('accountId',p_account_id,'agreementId',p_agreement_id,'agreementVersion',p_version,'clientRequestId',p_key,
   'assetId',null,'state','ABSENT','attachedMessageId',null,'photo',null,'authoritative',true));end if;
 elsif p_operation='CANCEL' then
  if a.id is null then insert into private.agreement_photo_uploads_v5(account_id,agreement_id,agreement_version,client_request_id,state,cancelled_at)
   values(p_account_id,p_agreement_id,p_version,p_key,'CANCELLED',clock_timestamp()) returning * into a;
  elsif a.attached_message_id is null and a.state<>'CANCELLED' AND NOT private.retention_upload_retired('private.agreement_photo_uploads_v5',a.id) then update private.agreement_photo_uploads_v5 set state='CANCELLED',cancelled_at=clock_timestamp() where id=a.id returning * into a;end if;
 elsif p_operation='CLAIM' then
  if v-array['sha256','byteSize','contentType']<>'{}' or not(v?&array['sha256','byteSize','contentType'])
  or jsonb_typeof(v->'sha256')<>'string' or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$'
  or jsonb_typeof(v->'byteSize')<>'number' or(v->>'byteSize')!~'^[1-9][0-9]{0,7}$' or(v->>'byteSize')::integer>10485760
  or jsonb_typeof(v->'contentType')<>'string' or v->>'contentType' not in('image/jpeg','image/png','image/webp') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.id is not null then
   if a.state<>'CANCELLED' and(a.input_sha256<>v->>'sha256' or a.input_bytes<>(v->>'byteSize')::integer or a.input_type<>v->>'contentType') then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  else
   if(select count(*) from private.agreement_photo_uploads_v5 where account_id=p_account_id and admitted_at>clock_timestamp()-interval '24 hours')>=120
   or(select count(*) from private.agreement_photo_uploads_v5 where account_id=p_account_id and admitted_at>clock_timestamp()-interval '1 minute')>=12 then raise exception 'MEDIA_RATE_LIMITED' using errcode='54000';end if;
   insert into private.agreement_photo_uploads_v5(account_id,agreement_id,agreement_version,client_request_id,state,input_sha256,input_bytes,input_type,admitted_at)
   values(p_account_id,p_agreement_id,p_version,p_key,'PROCESSING',v->>'sha256',(v->>'byteSize')::integer,v->>'contentType',clock_timestamp()) returning * into a;acquired:=true;
  end if;
 elsif a.id is null then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';
 elsif p_operation='STAGE' then
  if v-array['attemptId','sha256','width','height','byteSize']<>'{}' or not(v?&array['attemptId','sha256','width','height','byteSize'])
  or jsonb_typeof(v->'attemptId')<>'string' or v->>'attemptId' is distinct from a.attempt_id::text
  or jsonb_typeof(v->'sha256')<>'string' or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$'
  or exists(select 1 from unnest(array['width','height','byteSize'])k where jsonb_typeof(v->k)<>'number' or(v->>k)!~'^[1-9][0-9]{0,7}$')
  or(v->>'width')::integer>1600 or(v->>'height')::integer>1600 or(v->>'byteSize')::integer>5242880 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.state='PROCESSING' then update private.agreement_photo_uploads_v5 set state='STAGED',sanitized_sha256=v->>'sha256',storage_path=p_account_id::text||'/agreement-v5/'||a.id::text||'/'||(v->>'sha256')||'.jpg',
   width=(v->>'width')::integer,height=(v->>'height')::integer,byte_size=(v->>'byteSize')::integer where id=a.id returning * into a;
  elsif a.state<>'CANCELLED' and(a.sanitized_sha256 is distinct from v->>'sha256' or a.width is distinct from(v->>'width')::integer or a.height is distinct from(v->>'height')::integer or a.byte_size is distinct from(v->>'byteSize')::integer) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 elsif p_operation='DISPATCH' then
  if a.state='STAGED' and a.dispatch_state='NOT_DISPATCHED' then update private.agreement_photo_uploads_v5 set dispatch_state='DISPATCHING' where id=a.id returning * into a;acquired:=true;end if;
 elsif p_operation='SETTLE' then
  if v-array['sha256','outcome']<>'{}' or not(v?&array['sha256','outcome']) or jsonb_typeof(v->'sha256')<>'string'
  or v->>'sha256' is distinct from a.sanitized_sha256 or v->>'outcome' not in('STORED','REJECTED') or jsonb_typeof(v->'outcome')<>'string'
  or a.dispatch_state='NOT_DISPATCHED' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.dispatch_state='SETTLED' and a.dispatch_outcome<>v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  update private.agreement_photo_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome=v->>'outcome',
   state=case when state='CANCELLED' then state when v->>'outcome'='STORED' then 'READY' else 'FAILED' end where id=a.id returning * into a;
 elsif p_operation='FAIL' then
  if a.state='PROCESSING' AND NOT private.retention_upload_retired('private.agreement_photo_uploads_v5',a.id) then update private.agreement_photo_uploads_v5 set state='FAILED' where id=a.id returning * into a;end if;
 end if;
 return private.agreement_photo_transfer_v5(a)||jsonb_build_object('acquired',acquired);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_voice_upload_service_v1(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1; ag public.agreements; v jsonb := coalesce(p_input, '{}'); acquired boolean := false; items jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode = '42501'; end if;
  if p_account_id is null or p_agreement_id is null or jsonb_typeof(v) <> 'object' or p_operation is null
     or p_operation not in ('CLAIM','READ','CANCEL','LIST','STAGE','DISPATCH','SETTLE','FAIL') then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
  end if;
  if p_operation <> 'SETTLE' and not private.push_session_valid(p_account_id, p_session_id) then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_operation = 'LIST' then
    if v <> '{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
    perform private.agreement_voice_context_v1(p_account_id, p_agreement_id, null, false);
    select coalesce(jsonb_agg(private.agreement_voice_document_v1(x) order by x.created_at desc), '[]') into items
      from (select * from private.agreement_voice_uploads_v1 where account_id = p_account_id and agreement_id = p_agreement_id
              and state not in ('FAILED','CANCELLED') and attached_message_id is null
              AND NOT private.retention_upload_retired('private.agreement_voice_uploads_v1',id) order by created_at desc limit 20) x;
    return jsonb_build_object('accountId', p_account_id, 'agreementId', p_agreement_id, 'uploads', items, 'authoritative', true);
  end if;
  if p_key is null or p_version is null or p_version < 1 then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  if p_operation in ('CLAIM','STAGE','DISPATCH') then
    ag := private.agreement_voice_context_v1(p_account_id, p_agreement_id, p_version, true);
  elsif p_operation <> 'SETTLE' then
    perform private.agreement_voice_context_v1(p_account_id, p_agreement_id, null, false);
  end if;
  perform pg_advisory_xact_lock(private.agreement_voice_key_v1(p_account_id));
  select * into a from private.agreement_voice_uploads_v1 where account_id = p_account_id and client_request_id = p_key for update;
  if found and (a.agreement_id <> p_agreement_id or a.agreement_version <> p_version) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409'; end if;
  if p_operation in ('READ','CANCEL','DISPATCH') and v <> '{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  -- Dopuna 9 t.17: FAIL may carry the finite phase the server parser refused (never bytes, names or paths).
  if p_operation = 'FAIL' and v <> '{}' and (v - 'reason' <> '{}' or jsonb_typeof(v->'reason') <> 'string' or v->>'reason' not in ('VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID','VOICE_PARSER_EXCEPTION')) then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  IF a.id IS NOT NULL AND private.retention_upload_retired('private.agreement_voice_uploads_v1',a.id)
  AND p_operation IN('STAGE','DISPATCH','SETTLE') THEN RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;
  if p_operation = 'READ' then
    if a.id is null then
      return jsonb_build_object('receipt', jsonb_build_object('accountId', p_account_id, 'agreementId', p_agreement_id, 'agreementVersion', p_version, 'clientRequestId', p_key,
        'assetId', null, 'state', 'ABSENT', 'attachedMessageId', null, 'voice', null, 'authoritative', true));
    end if;
  elsif p_operation = 'CANCEL' then
    if a.id is null then
      insert into private.agreement_voice_uploads_v1(account_id, agreement_id, agreement_version, client_request_id, state, cancelled_at)
        values (p_account_id, p_agreement_id, p_version, p_key, 'CANCELLED', clock_timestamp()) returning * into a;
    elsif a.attached_message_id is null and a.state <> 'CANCELLED' AND NOT private.retention_upload_retired('private.agreement_voice_uploads_v1',a.id) then
      update private.agreement_voice_uploads_v1 set state = 'CANCELLED', cancelled_at = clock_timestamp() where id = a.id returning * into a;
    end if;
  elsif p_operation = 'CLAIM' then
    if v - array['sha256','byteSize','contentType'] <> '{}' or not (v ?& array['sha256','byteSize','contentType'])
       or jsonb_typeof(v->'sha256') <> 'string' or coalesce(v->>'sha256', '') !~ '^[a-f0-9]{64}$'
       or jsonb_typeof(v->'byteSize') <> 'number' or (v->>'byteSize') !~ '^[1-9][0-9]{0,7}$' or (v->>'byteSize')::integer > 4194304
       or jsonb_typeof(v->'contentType') <> 'string' or v->>'contentType' <> 'audio/mp4' then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.id is not null then
      if a.state <> 'CANCELLED' and (a.input_sha256 <> v->>'sha256' or a.input_bytes <> (v->>'byteSize')::integer or a.input_type <> v->>'contentType') then
        raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409';
      end if;
    else
      if (select count(*) from private.agreement_voice_uploads_v1 where account_id = p_account_id and admitted_at > clock_timestamp() - interval '24 hours') >= 60
         or (select count(*) from private.agreement_voice_uploads_v1 where account_id = p_account_id and admitted_at > clock_timestamp() - interval '1 minute') >= 6 then
        raise exception 'MEDIA_RATE_LIMITED' using errcode = '54000';
      end if;
      insert into private.agreement_voice_uploads_v1(account_id, agreement_id, agreement_version, client_request_id, state, input_sha256, input_bytes, input_type, admitted_at)
        values (p_account_id, p_agreement_id, p_version, p_key, 'PROCESSING', v->>'sha256', (v->>'byteSize')::integer, v->>'contentType', clock_timestamp()) returning * into a;
      acquired := true;
    end if;
  elsif a.id is null then raise exception 'MEDIA_NOT_FOUND' using errcode = '42501';
  elsif p_operation = 'STAGE' then
    -- No transformation is made in V1: the validated bytes ARE the input bytes, so the staged hash and size must equal the claimed ones.
    if v - array['attemptId','sha256','byteSize','durationMs'] <> '{}' or not (v ?& array['attemptId','sha256','byteSize','durationMs'])
       or jsonb_typeof(v->'attemptId') <> 'string' or v->>'attemptId' is distinct from a.attempt_id::text
       or jsonb_typeof(v->'sha256') <> 'string' or coalesce(v->>'sha256', '') !~ '^[a-f0-9]{64}$'
       or exists(select 1 from unnest(array['byteSize','durationMs']) k where jsonb_typeof(v->k) <> 'number' or (v->>k) !~ '^[1-9][0-9]{0,7}$')
       or (v->>'byteSize')::integer > 4194304 or (v->>'durationMs')::integer not between 300 and 300000
       or (a.input_sha256 is not null and (v->>'sha256' is distinct from a.input_sha256 or (v->>'byteSize')::integer is distinct from a.input_bytes)) then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.state = 'PROCESSING' then
      update private.agreement_voice_uploads_v1 set state = 'STAGED', validated_sha256 = v->>'sha256',
        storage_path = p_account_id::text || '/agreement-voice-v1/' || a.id::text || '/' || (v->>'sha256') || '.m4a',
        byte_size = (v->>'byteSize')::integer, duration_ms = (v->>'durationMs')::integer where id = a.id returning * into a;
    elsif a.state <> 'CANCELLED' and (a.validated_sha256 is distinct from v->>'sha256' or a.byte_size is distinct from (v->>'byteSize')::integer
        or a.duration_ms is distinct from (v->>'durationMs')::integer) then
      raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409';
    end if;
  elsif p_operation = 'DISPATCH' then
    if a.state = 'STAGED' and a.dispatch_state = 'NOT_DISPATCHED' then
      update private.agreement_voice_uploads_v1 set dispatch_state = 'DISPATCHING' where id = a.id returning * into a; acquired := true;
    end if;
  elsif p_operation = 'SETTLE' then
    if v - array['sha256','outcome'] <> '{}' or not (v ?& array['sha256','outcome']) or jsonb_typeof(v->'sha256') <> 'string'
       or v->>'sha256' is distinct from a.validated_sha256 or v->>'outcome' not in ('STORED','REJECTED') or jsonb_typeof(v->'outcome') <> 'string'
       or a.dispatch_state = 'NOT_DISPATCHED' then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.dispatch_state = 'SETTLED' and a.dispatch_outcome <> v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409'; end if;
    update private.agreement_voice_uploads_v1 set dispatch_state = 'SETTLED', dispatch_outcome = v->>'outcome',
      state = case when state = 'CANCELLED' then state when v->>'outcome' = 'STORED' then 'READY' else 'FAILED' end where id = a.id returning * into a;
  elsif p_operation = 'FAIL' then
    if a.state = 'PROCESSING' AND NOT private.retention_upload_retired('private.agreement_voice_uploads_v1',a.id) then update private.agreement_voice_uploads_v1 set state = 'FAILED', failure_reason = v->>'reason' where id = a.id returning * into a; end if;
  end if;
  return private.agreement_voice_transfer_v1(a) || jsonb_build_object('acquired', acquired);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_group_media_upload_service_v5(p_account_id uuid, p_session_id uuid, p_group_id uuid, p_client_request_id uuid, p_operation text, p_input jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare g private.group_conversations_v5;a private.group_media_uploads_v5;v jsonb:=coalesce(p_input,'{}');acquired boolean:=false;present boolean;media_kind text;path_part text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_group_id is null or jsonb_typeof(v)<>'object' or p_operation not in('LIST','CLAIM','READ','CANCEL','STAGE','DISPATCH','SETTLE','FAIL')
  or(p_operation<>'LIST' and p_client_request_id is null) then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation<>'SETTLE' and not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 -- Share the group lifecycle lock with sends, admission, cancellation and completion.
 select * into g from private.group_conversations_v5 where id=p_group_id for update;
 if not found or(p_operation<>'SETTLE' and not private.group_member_v5(g,p_account_id)) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 if p_operation in('CLAIM','STAGE','DISPATCH') then
  perform private.closure_assert_open(p_account_id,g.requester_account_id);
  if p_account_id<>g.requester_account_id then perform pg_advisory_xact_lock_shared(private.safety_pair_key(p_account_id,g.requester_account_id));end if;
  if not private.group_can_send_v5(g,p_account_id) then raise exception 'GROUP_READ_ONLY' using errcode='42501';end if;
 end if;
 if p_operation='LIST' then
  if v<>'{}' or p_client_request_id is not null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  return jsonb_build_object('accountId',p_account_id,'groupId',p_group_id,'uploads',(select coalesce(jsonb_agg(private.group_media_document_v5(x) order by x.admitted_at),'[]')
   from(select t.* from private.group_media_uploads_v5 t where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and state not in('FAILED','CANCELLED')
    AND NOT private.retention_upload_retired('private.group_media_uploads_v5',id) order by admitted_at desc limit 6)x),'authoritative',true);
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media:'||p_account_id::text||':'||p_client_request_id::text,137));
 select * into a from private.group_media_uploads_v5 where account_id=p_account_id and client_request_id=p_client_request_id for update;present:=found;
 if present and a.group_id<>p_group_id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','DISPATCH') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 IF present AND private.retention_upload_retired('private.group_media_uploads_v5',a.id)
 AND p_operation IN('STAGE','DISPATCH','SETTLE') THEN RAISE EXCEPTION 'MEDIA_NOT_EDITABLE' USING ERRCODE='55000';END IF;
 -- The row lock is shared with the Storage INSERT guard. After its finite
 -- admission lease, a missing metadata row proves this exact path can no
 -- longer appear: every late INSERT is rejected by that same guard.
 if present AND NOT private.retention_upload_retired('private.group_media_uploads_v5',a.id)
 and p_operation in('READ','CANCEL','CLAIM') and a.dispatch_state='DISPATCHING'
  and a.dispatch_deadline<=clock_timestamp() and not exists(select 1 from storage.objects
   where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then
  update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome='REJECTED',
   state=case when state='CANCELLED' then state else 'FAILED' end where id=a.id returning * into a;
 end if;
 -- Edge has a 50-second absolute budget. A CLAIM with no STAGE/path after
 -- 60 seconds cannot still produce an admitted Storage object. The row lock
 -- fences a late STAGE and frees the active-upload slot on READ or retry.
 if present AND NOT private.retention_upload_retired('private.group_media_uploads_v5',a.id)
 and a.state='PROCESSING' and a.admitted_at<=clock_timestamp()-interval '60 seconds'
  and p_operation in('READ','CLAIM','CANCEL','STAGE') then
  update private.group_media_uploads_v5 set state='FAILED' where id=a.id returning * into a;
  -- Return a terminal receipt instead of raising: an exception would roll
  -- back the FAILED transition and leave the original command stuck.
  if p_operation='STAGE' then
   return jsonb_build_object('receipt',private.group_media_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,'sha256',a.sanitized_sha256,
    'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome,'acquired',false);
  end if;
 end if;

 if p_operation='READ' and not present then
  return jsonb_build_object('receipt',jsonb_build_object('accountId',p_account_id,'groupId',p_group_id,'clientRequestId',p_client_request_id,
   'assetId',null,'kind',null,'state','ABSENT','attachedMessageId',null,'media',null,'authoritative',true),
   'attemptId',null,'path',null,'sha256',null,'byteSize',null,'dispatchState','NOT_DISPATCHED','dispatchOutcome',null,'acquired',false);
 elsif p_operation='CANCEL' then
  if v-array['kind']<>'{}' or coalesce(v->>'kind','') not in('PHOTO','VOICE') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if present and a.kind<>v->>'kind' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  if not present then
   insert into private.group_media_uploads_v5(group_id,account_id,client_request_id,kind,state,input_sha256,input_bytes,input_type,cancelled_at)
    values(p_group_id,p_account_id,p_client_request_id,v->>'kind','CANCELLED',repeat('0',64),1,case v->>'kind' when 'PHOTO' then 'image/jpeg' else 'audio/mp4' end,clock_timestamp()) returning * into a;
  elsif a.attached_message_id is null and a.state<>'CANCELLED' AND NOT private.retention_upload_retired('private.group_media_uploads_v5',a.id) then
   update private.group_media_uploads_v5 set state='CANCELLED',cancelled_at=clock_timestamp() where id=a.id returning * into a;
  end if;
 elsif p_operation='CLAIM' then
  media_kind:=v->>'kind';
  if v-array['kind','sha256','byteSize','contentType']<>'{}' or not(v?&array['kind','sha256','byteSize','contentType'])
   or jsonb_typeof(v->'byteSize')<>'number' or coalesce(media_kind,'') not in('PHOTO','VOICE') or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$' or coalesce(v->>'byteSize','')!~'^[1-9][0-9]{0,7}$'
   or(v->>'byteSize')::integer>(case media_kind when 'VOICE' then 4194304 else 10485760 end)
   or not((media_kind='PHOTO' and v->>'contentType' in('image/jpeg','image/png','image/webp'))or(media_kind='VOICE' and v->>'contentType'='audio/mp4'))
   then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if present then
   if a.kind<>media_kind or(a.state<>'CANCELLED' and(a.input_sha256<>v->>'sha256' or a.input_bytes<>(v->>'byteSize')::integer or a.input_type<>v->>'contentType')) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  else
   perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media-admission:'||p_account_id::text,137));
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and kind=media_kind and admitted_at>clock_timestamp()-interval '24 hours')>=(case media_kind when 'PHOTO' then 120 else 60 end)
    or(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and kind=media_kind and admitted_at>clock_timestamp()-interval '1 minute')>=(case media_kind when 'PHOTO' then 12 else 6 end) then raise exception 'MEDIA_RATE_LIMITED' using errcode='54000';end if;
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and state not in('FAILED','CANCELLED')
    AND NOT private.retention_upload_retired('private.group_media_uploads_v5',id))>=6 then raise exception 'MEDIA_LIMIT_REACHED' using errcode='55000';end if;
   insert into private.group_media_uploads_v5(group_id,account_id,client_request_id,kind,input_sha256,input_bytes,input_type)
    values(p_group_id,p_account_id,p_client_request_id,media_kind,v->>'sha256',(v->>'byteSize')::integer,v->>'contentType') returning * into a;acquired:=true;
  end if;
 elsif not present then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';
 elsif p_operation='STAGE' then
  if v->>'attemptId' is distinct from a.attempt_id::text or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$'
   or jsonb_typeof(v->'byteSize')<>'number' or coalesce(v->>'byteSize','')!~'^[1-9][0-9]{0,7}$' or(v->>'byteSize')::integer>5242880 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.kind='PHOTO' then
   if v-array['attemptId','sha256','width','height','byteSize']<>'{}' or not(v?&array['attemptId','sha256','width','height','byteSize'])
    or exists(select 1 from unnest(array['width','height'])k where jsonb_typeof(v->k)<>'number' or coalesce(v->>k,'')!~'^[1-9][0-9]{0,3}$' or(v->>k)::integer>1600) then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  else
   if v-array['attemptId','sha256','durationMs','byteSize']<>'{}' or not(v?&array['attemptId','sha256','durationMs','byteSize'])
    or jsonb_typeof(v->'durationMs')<>'number' or coalesce(v->>'durationMs','')!~'^[1-9][0-9]{0,5}$' or(v->>'durationMs')::integer not between 300 and 300000 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  end if;
  path_part:=case a.kind when 'PHOTO' then 'group-photo-v5/' else 'group-voice-v5/' end;
  if a.state='PROCESSING' then
   update private.group_media_uploads_v5 set state='STAGED',sanitized_sha256=v->>'sha256',storage_path=p_account_id::text||'/'||path_part||a.id::text||'/'||(v->>'sha256')||case a.kind when 'PHOTO' then '.jpg' else '.m4a' end,
    width=(v->>'width')::integer,height=(v->>'height')::integer,duration_ms=(v->>'durationMs')::integer,byte_size=(v->>'byteSize')::integer where id=a.id returning * into a;
  elsif a.state<>'CANCELLED' and(a.sanitized_sha256 is distinct from v->>'sha256' or a.width is distinct from(v->>'width')::integer or a.height is distinct from(v->>'height')::integer
   or a.duration_ms is distinct from(v->>'durationMs')::integer or a.byte_size is distinct from(v->>'byteSize')::integer) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 elsif p_operation='DISPATCH' then
  if a.state='STAGED' and a.dispatch_state='NOT_DISPATCHED' then update private.group_media_uploads_v5 set dispatch_state='DISPATCHING',dispatch_deadline=clock_timestamp()+interval '60 seconds' where id=a.id returning * into a;acquired:=true;end if;
 elsif p_operation='SETTLE' then
  if v-array['sha256','outcome']<>'{}' or not(v?&array['sha256','outcome']) or v->>'sha256' is distinct from a.sanitized_sha256 or coalesce(v->>'outcome','') not in('STORED','REJECTED') or a.dispatch_state='NOT_DISPATCHED' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.dispatch_state='SETTLED' and a.dispatch_outcome<>v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome=v->>'outcome',state=case when state='CANCELLED' then state when v->>'outcome'='STORED' then 'READY' else 'FAILED' end where id=a.id returning * into a;
 elsif p_operation='FAIL' then
  if v-array['reason']<>'{}' or coalesce(v->>'reason','') not in('VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID','VOICE_PARSER_EXCEPTION','MEDIA_SANITIZATION_FAILED') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.state='PROCESSING' AND NOT private.retention_upload_retired('private.group_media_uploads_v5',a.id) then update private.group_media_uploads_v5 set state='FAILED',failure_reason=v->>'reason' where id=a.id returning * into a;end if;
 end if;
 a:=jsonb_populate_record(NULL::private.group_media_uploads_v5,
  private.retention_upload_project('private.group_media_uploads_v5',to_jsonb(a)));
 return jsonb_build_object('receipt',private.group_media_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,'sha256',a.sanitized_sha256,
  'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome,'acquired',acquired);
end $function$;
