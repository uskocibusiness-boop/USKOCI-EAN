BEGIN;
SET LOCAL lock_timeout='10s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR
 NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_WRONG_TARGET';END IF;
END $target$;
DO $empty$ BEGIN IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM private.group_media_uploads_v5) THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_NATIVE_REQUIRES_EMPTY_LAB';END IF;END $empty$;

SET LOCAL lock_timeout='10s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR
 NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_WRONG_TARGET';END IF;
END $target$;
DO $cohort$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.group_media_metadata_v5(private.group_media_uploads_v5)","sourceMd5":"b50ed87be684e30043f3885b26b353de"},{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","sourceMd5":"d551f8f2c4c3a9817af538658b5c783f"},{"signature":"public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)","sourceMd5":"b2796d12f619abf51f9a04696ba0c9e4"},{"signature":"private.group_message_write_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"fb2dd4eaa00e6deb15b7d2dda1deeff8"},{"signature":"public.rpc_send_group_message_v5(uuid,uuid,uuid,text)","sourceMd5":"8b4661d2eefdd45a657dbd629142b66a"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"82056cb19968b87ed722fb2d11daa74e"},{"signature":"private.group_message_receipt_v5(private.group_messages_v5,boolean)","sourceMd5":"486f06e500d001d9bd6c0b4307e03a9b"},{"signature":"public.rpc_read_group_messages_v5(uuid,uuid,text,text)","sourceMd5":"790dcba68b1971210ac569af16e2a885"},{"signature":"private.group_can_send_v5(private.group_conversations_v5,uuid)","sourceMd5":"d834f3772d7eb244d3e83eed0efc0a06"},{"signature":"private.closure_redaction_relations_v5()","sourceMd5":"5af9b960f7d9b9cb98522c98e1f38995"},{"signature":"private.closure_redaction_scope_v5(text)","sourceMd5":"f8bb43faca5a441713ceda781716eab9"},{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","sourceMd5":"b2971a9cdcb4a0c170d73a217cba95a0"},{"signature":"private.closure_blockers_v5(uuid)","sourceMd5":"57a95d1a1161cc533a2acb295b9f3b28"},{"signature":"private.closure_erasure_media_protected_v5(uuid,text)","sourceMd5":"5516ec22a1f0ac4532af570d5caff061"},{"signature":"private.agreement_voice_storage_guard_v1()","sourceMd5":"09bf5fe5aa0cfa2e5dd58f489de29093"},{"signature":"private.data_export_dataset_catalog()","sourceMd5":"24dc8fc28fae04c3f63b92d96dff758d"},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","sourceMd5":"bcceb3ee52af479b869b33c3f97f5ee6"},{"signature":"private.support_reference_v5(uuid,jsonb)","sourceMd5":"ba8976e5780ce7795ddba42ab6156802"},{"signature":"private.support_capture_media_v5(uuid,integer,jsonb)","sourceMd5":"ad74c4fb596f2dadd5e9df18283e0e7f"},{"signature":"public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)","sourceMd5":"8f945d9ea4ddb4d39b99add38656e4ad"},{"signature":"private.group_media_message_guard_v5()","sourceMd5":"52bc4d5689c51234081ec0562d2911ab"},{"signature":"private.group_media_link_guard_v5()","sourceMd5":"37c43f0a802c2899d512cec4df8f4e2a"},{"signature":"private.group_media_storage_guard_v5()","sourceMd5":"9f56c1752070603b9ed83478cd1e4a4c"}]'::jsonb) e LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature') WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5') THEN RAISE EXCEPTION 'GROUP_MEDIA_OTHER_FUNCTION_DRIFT';END IF;END $cohort$;
DO $pin$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)'::regprocedure AND md5(p.prosrc)='498782a64a82e1d7e1db28a289a7c342' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_PREIMAGE_DRIFT';END IF;END $pin$;
create or replace function public.rpc_group_media_upload_service_v5(p_account_id uuid,p_session_id uuid,p_group_id uuid,
 p_client_request_id uuid,p_operation text,p_input jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $f$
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
   from(select t.* from private.group_media_uploads_v5 t where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and state not in('FAILED','CANCELLED') order by admitted_at desc limit 6)x),'authoritative',true);
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media:'||p_account_id::text||':'||p_client_request_id::text,137));
 select * into a from private.group_media_uploads_v5 where account_id=p_account_id and client_request_id=p_client_request_id for update;present:=found;
 if present and a.group_id<>p_group_id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','DISPATCH') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 -- The row lock is shared with the Storage INSERT guard. After its finite
 -- admission lease, a missing metadata row proves this exact path can no
 -- longer appear: every late INSERT is rejected by that same guard.
 if present and p_operation in('READ','CANCEL','CLAIM') and a.dispatch_state='DISPATCHING'
  and a.dispatch_deadline<=clock_timestamp() and not exists(select 1 from storage.objects
   where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then
  update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome='REJECTED',
   state=case when state='CANCELLED' then state else 'FAILED' end where id=a.id returning * into a;
 end if;
 -- Edge has a 50-second absolute budget. A CLAIM with no STAGE/path after
 -- 60 seconds cannot still produce an admitted Storage object. The row lock
 -- fences a late STAGE and frees the active-upload slot on READ or retry.
 if present and a.state='PROCESSING' and a.admitted_at<=clock_timestamp()-interval '60 seconds'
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
  elsif a.attached_message_id is null and a.state<>'CANCELLED' then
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
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and state not in('FAILED','CANCELLED'))>=6 then raise exception 'MEDIA_LIMIT_REACHED' using errcode='55000';end if;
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
  if a.state='PROCESSING' then update private.group_media_uploads_v5 set state='FAILED',failure_reason=v->>'reason' where id=a.id returning * into a;end if;
 end if;
 return jsonb_build_object('receipt',private.group_media_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,'sha256',a.sanitized_sha256,
  'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome,'acquired',acquired);
end $f$;
DO $pin$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)'::regprocedure AND md5(p.prosrc)='a6f9d59888bc29c7bee7543b16268227' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_POSTIMAGE_DRIFT';END IF;END $pin$;

SET LOCAL lock_timeout='10s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR
 NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_WRONG_TARGET';END IF;
END $target$;
DO $empty$ BEGIN IF EXISTS(SELECT 1 FROM private.group_media_uploads_v5) OR EXISTS(SELECT 1 FROM storage.objects WHERE split_part(name,'/',2) IN('group-photo-v5','group-voice-v5')) THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_ROLLBACK_HAS_DATA';END IF;END $empty$;
DO $pin$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)'::regprocedure AND md5(p.prosrc)='a6f9d59888bc29c7bee7543b16268227' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_ROLLBACK_PREIMAGE_DRIFT';END IF;END $pin$;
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
   from(select t.* from private.group_media_uploads_v5 t where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and state not in('FAILED','CANCELLED') order by admitted_at desc limit 6)x),'authoritative',true);
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media:'||p_account_id::text||':'||p_client_request_id::text,137));
 select * into a from private.group_media_uploads_v5 where account_id=p_account_id and client_request_id=p_client_request_id for update;present:=found;
 if present and a.group_id<>p_group_id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','DISPATCH') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 -- The row lock is shared with the Storage INSERT guard. After its finite
 -- admission lease, a missing metadata row proves this exact path can no
 -- longer appear: every late INSERT is rejected by that same guard.
 if present and p_operation in('READ','CANCEL','CLAIM') and a.dispatch_state='DISPATCHING'
  and a.dispatch_deadline<=clock_timestamp() and not exists(select 1 from storage.objects
   where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then
  update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome='REJECTED',
   state=case when state='CANCELLED' then state else 'FAILED' end where id=a.id returning * into a;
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
  elsif a.attached_message_id is null and a.state<>'CANCELLED' then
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
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and state not in('FAILED','CANCELLED'))>=6 then raise exception 'MEDIA_LIMIT_REACHED' using errcode='55000';end if;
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
  if a.state='PROCESSING' then update private.group_media_uploads_v5 set state='FAILED',failure_reason=v->>'reason' where id=a.id returning * into a;end if;
 end if;
 return jsonb_build_object('receipt',private.group_media_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,'sha256',a.sanitized_sha256,
  'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome,'acquired',acquired);
end $function$;
DO $pin$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)'::regprocedure AND md5(p.prosrc)='498782a64a82e1d7e1db28a289a7c342' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_ROLLBACK_DRIFT';END IF;END $pin$;
DO $pin$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)'::regprocedure AND md5(p.prosrc)='498782a64a82e1d7e1db28a289a7c342' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_ROLLBACK_DRIFT';END IF;END $pin$;

SET LOCAL lock_timeout='10s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR
 NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_WRONG_TARGET';END IF;
END $target$;
DO $cohort$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.group_media_metadata_v5(private.group_media_uploads_v5)","sourceMd5":"b50ed87be684e30043f3885b26b353de"},{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","sourceMd5":"d551f8f2c4c3a9817af538658b5c783f"},{"signature":"public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)","sourceMd5":"b2796d12f619abf51f9a04696ba0c9e4"},{"signature":"private.group_message_write_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"fb2dd4eaa00e6deb15b7d2dda1deeff8"},{"signature":"public.rpc_send_group_message_v5(uuid,uuid,uuid,text)","sourceMd5":"8b4661d2eefdd45a657dbd629142b66a"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"82056cb19968b87ed722fb2d11daa74e"},{"signature":"private.group_message_receipt_v5(private.group_messages_v5,boolean)","sourceMd5":"486f06e500d001d9bd6c0b4307e03a9b"},{"signature":"public.rpc_read_group_messages_v5(uuid,uuid,text,text)","sourceMd5":"790dcba68b1971210ac569af16e2a885"},{"signature":"private.group_can_send_v5(private.group_conversations_v5,uuid)","sourceMd5":"d834f3772d7eb244d3e83eed0efc0a06"},{"signature":"private.closure_redaction_relations_v5()","sourceMd5":"5af9b960f7d9b9cb98522c98e1f38995"},{"signature":"private.closure_redaction_scope_v5(text)","sourceMd5":"f8bb43faca5a441713ceda781716eab9"},{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","sourceMd5":"b2971a9cdcb4a0c170d73a217cba95a0"},{"signature":"private.closure_blockers_v5(uuid)","sourceMd5":"57a95d1a1161cc533a2acb295b9f3b28"},{"signature":"private.closure_erasure_media_protected_v5(uuid,text)","sourceMd5":"5516ec22a1f0ac4532af570d5caff061"},{"signature":"private.agreement_voice_storage_guard_v1()","sourceMd5":"09bf5fe5aa0cfa2e5dd58f489de29093"},{"signature":"private.data_export_dataset_catalog()","sourceMd5":"24dc8fc28fae04c3f63b92d96dff758d"},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","sourceMd5":"bcceb3ee52af479b869b33c3f97f5ee6"},{"signature":"private.support_reference_v5(uuid,jsonb)","sourceMd5":"ba8976e5780ce7795ddba42ab6156802"},{"signature":"private.support_capture_media_v5(uuid,integer,jsonb)","sourceMd5":"ad74c4fb596f2dadd5e9df18283e0e7f"},{"signature":"public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)","sourceMd5":"8f945d9ea4ddb4d39b99add38656e4ad"},{"signature":"private.group_media_message_guard_v5()","sourceMd5":"52bc4d5689c51234081ec0562d2911ab"},{"signature":"private.group_media_link_guard_v5()","sourceMd5":"37c43f0a802c2899d512cec4df8f4e2a"},{"signature":"private.group_media_storage_guard_v5()","sourceMd5":"9f56c1752070603b9ed83478cd1e4a4c"}]'::jsonb) e LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature') WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5') THEN RAISE EXCEPTION 'GROUP_MEDIA_OTHER_FUNCTION_DRIFT';END IF;END $cohort$;
DO $pin$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)'::regprocedure AND md5(p.prosrc)='498782a64a82e1d7e1db28a289a7c342' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_PREIMAGE_DRIFT';END IF;END $pin$;
create or replace function public.rpc_group_media_upload_service_v5(p_account_id uuid,p_session_id uuid,p_group_id uuid,
 p_client_request_id uuid,p_operation text,p_input jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $f$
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
   from(select t.* from private.group_media_uploads_v5 t where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and state not in('FAILED','CANCELLED') order by admitted_at desc limit 6)x),'authoritative',true);
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media:'||p_account_id::text||':'||p_client_request_id::text,137));
 select * into a from private.group_media_uploads_v5 where account_id=p_account_id and client_request_id=p_client_request_id for update;present:=found;
 if present and a.group_id<>p_group_id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','DISPATCH') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 -- The row lock is shared with the Storage INSERT guard. After its finite
 -- admission lease, a missing metadata row proves this exact path can no
 -- longer appear: every late INSERT is rejected by that same guard.
 if present and p_operation in('READ','CANCEL','CLAIM') and a.dispatch_state='DISPATCHING'
  and a.dispatch_deadline<=clock_timestamp() and not exists(select 1 from storage.objects
   where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then
  update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome='REJECTED',
   state=case when state='CANCELLED' then state else 'FAILED' end where id=a.id returning * into a;
 end if;
 -- Edge has a 50-second absolute budget. A CLAIM with no STAGE/path after
 -- 60 seconds cannot still produce an admitted Storage object. The row lock
 -- fences a late STAGE and frees the active-upload slot on READ or retry.
 if present and a.state='PROCESSING' and a.admitted_at<=clock_timestamp()-interval '60 seconds'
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
  elsif a.attached_message_id is null and a.state<>'CANCELLED' then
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
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and state not in('FAILED','CANCELLED'))>=6 then raise exception 'MEDIA_LIMIT_REACHED' using errcode='55000';end if;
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
  if a.state='PROCESSING' then update private.group_media_uploads_v5 set state='FAILED',failure_reason=v->>'reason' where id=a.id returning * into a;end if;
 end if;
 return jsonb_build_object('receipt',private.group_media_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,'sha256',a.sanitized_sha256,
  'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome,'acquired',acquired);
end $f$;
DO $pin$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)'::regprocedure AND md5(p.prosrc)='a6f9d59888bc29c7bee7543b16268227' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') THEN RAISE EXCEPTION 'GROUP_MEDIA_PROCESSING_POSTIMAGE_DRIFT';END IF;END $pin$;

SET LOCAL statement_timeout='60s';
DO $postimage$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'GROUP_MEDIA_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.group_media_metadata_v5(private.group_media_uploads_v5)","sourceMd5":"b50ed87be684e30043f3885b26b353de"},{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","sourceMd5":"d551f8f2c4c3a9817af538658b5c783f"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","sourceMd5":"a6f9d59888bc29c7bee7543b16268227"},{"signature":"public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)","sourceMd5":"b2796d12f619abf51f9a04696ba0c9e4"},{"signature":"private.group_message_write_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"fb2dd4eaa00e6deb15b7d2dda1deeff8"},{"signature":"public.rpc_send_group_message_v5(uuid,uuid,uuid,text)","sourceMd5":"8b4661d2eefdd45a657dbd629142b66a"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"82056cb19968b87ed722fb2d11daa74e"},{"signature":"private.group_message_receipt_v5(private.group_messages_v5,boolean)","sourceMd5":"486f06e500d001d9bd6c0b4307e03a9b"},{"signature":"public.rpc_read_group_messages_v5(uuid,uuid,text,text)","sourceMd5":"790dcba68b1971210ac569af16e2a885"},{"signature":"private.group_can_send_v5(private.group_conversations_v5,uuid)","sourceMd5":"d834f3772d7eb244d3e83eed0efc0a06"},{"signature":"private.closure_redaction_relations_v5()","sourceMd5":"5af9b960f7d9b9cb98522c98e1f38995"},{"signature":"private.closure_redaction_scope_v5(text)","sourceMd5":"f8bb43faca5a441713ceda781716eab9"},{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","sourceMd5":"b2971a9cdcb4a0c170d73a217cba95a0"},{"signature":"private.closure_blockers_v5(uuid)","sourceMd5":"57a95d1a1161cc533a2acb295b9f3b28"},{"signature":"private.closure_erasure_media_protected_v5(uuid,text)","sourceMd5":"5516ec22a1f0ac4532af570d5caff061"},{"signature":"private.agreement_voice_storage_guard_v1()","sourceMd5":"09bf5fe5aa0cfa2e5dd58f489de29093"},{"signature":"private.data_export_dataset_catalog()","sourceMd5":"24dc8fc28fae04c3f63b92d96dff758d"},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","sourceMd5":"bcceb3ee52af479b869b33c3f97f5ee6"},{"signature":"private.support_reference_v5(uuid,jsonb)","sourceMd5":"ba8976e5780ce7795ddba42ab6156802"},{"signature":"private.support_capture_media_v5(uuid,integer,jsonb)","sourceMd5":"ad74c4fb596f2dadd5e9df18283e0e7f"},{"signature":"public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)","sourceMd5":"8f945d9ea4ddb4d39b99add38656e4ad"},{"signature":"private.group_media_message_guard_v5()","sourceMd5":"52bc4d5689c51234081ec0562d2911ab"},{"signature":"private.group_media_link_guard_v5()","sourceMd5":"37c43f0a802c2899d512cec4df8f4e2a"},{"signature":"private.group_media_storage_guard_v5()","sourceMd5":"9f56c1752070603b9ed83478cd1e4a4c"}]'::jsonb)e LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5' OR pg_get_userbyid(p.proowner)<>'postgres') THEN RAISE EXCEPTION 'GROUP_MEDIA_POSTIMAGE_DRIFT';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='private.group_media_uploads_v5'::regclass AND relrowsecurity)
  OR has_table_privilege('anon','private.group_media_uploads_v5','SELECT') OR has_table_privilege('authenticated','private.group_media_uploads_v5','SELECT')
  OR has_function_privilege('authenticated','public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)','EXECUTE')
  OR has_function_privilege('authenticated','public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)','EXECUTE')
  OR NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='group_media_no_client_v5' AND permissive='RESTRICTIVE') THEN RAISE EXCEPTION 'GROUP_MEDIA_AUTHORIZATION_DRIFT';END IF;
END $postimage$;
SELECT jsonb_build_object('status','LAB_GROUP_MEDIA_INSTALLED','projectRef','fvyqqudqvizjrxaflhex',
 'functions',(SELECT jsonb_agg(jsonb_build_object('signature',e->>'signature','sourceMd5',md5(p.prosrc),'definitionMd5',md5(pg_get_functiondef(p.oid)),'acl',p.proacl::text,'owner',pg_get_userbyid(p.proowner),'securityDefiner',p.prosecdef,'config',p.proconfig) ORDER BY e->>'signature')
  FROM jsonb_array_elements('[{"signature":"private.group_media_metadata_v5(private.group_media_uploads_v5)","sourceMd5":"b50ed87be684e30043f3885b26b353de"},{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","sourceMd5":"d551f8f2c4c3a9817af538658b5c783f"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","sourceMd5":"a6f9d59888bc29c7bee7543b16268227"},{"signature":"public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)","sourceMd5":"b2796d12f619abf51f9a04696ba0c9e4"},{"signature":"private.group_message_write_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"fb2dd4eaa00e6deb15b7d2dda1deeff8"},{"signature":"public.rpc_send_group_message_v5(uuid,uuid,uuid,text)","sourceMd5":"8b4661d2eefdd45a657dbd629142b66a"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"82056cb19968b87ed722fb2d11daa74e"},{"signature":"private.group_message_receipt_v5(private.group_messages_v5,boolean)","sourceMd5":"486f06e500d001d9bd6c0b4307e03a9b"},{"signature":"public.rpc_read_group_messages_v5(uuid,uuid,text,text)","sourceMd5":"790dcba68b1971210ac569af16e2a885"},{"signature":"private.group_can_send_v5(private.group_conversations_v5,uuid)","sourceMd5":"d834f3772d7eb244d3e83eed0efc0a06"},{"signature":"private.closure_redaction_relations_v5()","sourceMd5":"5af9b960f7d9b9cb98522c98e1f38995"},{"signature":"private.closure_redaction_scope_v5(text)","sourceMd5":"f8bb43faca5a441713ceda781716eab9"},{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","sourceMd5":"b2971a9cdcb4a0c170d73a217cba95a0"},{"signature":"private.closure_blockers_v5(uuid)","sourceMd5":"57a95d1a1161cc533a2acb295b9f3b28"},{"signature":"private.closure_erasure_media_protected_v5(uuid,text)","sourceMd5":"5516ec22a1f0ac4532af570d5caff061"},{"signature":"private.agreement_voice_storage_guard_v1()","sourceMd5":"09bf5fe5aa0cfa2e5dd58f489de29093"},{"signature":"private.data_export_dataset_catalog()","sourceMd5":"24dc8fc28fae04c3f63b92d96dff758d"},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","sourceMd5":"bcceb3ee52af479b869b33c3f97f5ee6"},{"signature":"private.support_reference_v5(uuid,jsonb)","sourceMd5":"ba8976e5780ce7795ddba42ab6156802"},{"signature":"private.support_capture_media_v5(uuid,integer,jsonb)","sourceMd5":"ad74c4fb596f2dadd5e9df18283e0e7f"},{"signature":"public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)","sourceMd5":"8f945d9ea4ddb4d39b99add38656e4ad"},{"signature":"private.group_media_message_guard_v5()","sourceMd5":"52bc4d5689c51234081ec0562d2911ab"},{"signature":"private.group_media_link_guard_v5()","sourceMd5":"37c43f0a802c2899d512cec4df8f4e2a"},{"signature":"private.group_media_storage_guard_v5()","sourceMd5":"9f56c1752070603b9ed83478cd1e4a4c"}]'::jsonb)e JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')),
 'authUsers',(SELECT count(*) FROM auth.users),'storageObjects',(SELECT count(*) FROM storage.objects),'groupMediaRows',(SELECT count(*) FROM private.group_media_uploads_v5),
 'sourceDigest',private.closure_source_digest_v5(),'erasureDigest',private.closure_erasure_program_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),
 'privacyBindings',jsonb_build_object('closure',private.closure_binding_v5(),'erasure',private.closure_erasure_binding_v5(),'export',private.data_export_policy_binding(),'retention',private.retention_execution_binding()),
 'qualification','SQL_SOURCE_AND_AUTHORIZATION_ONLY_NOT_PROVIDER_OR_DEVICE') AS group_media_readback;
-- Generated offline by final-runtime-20261211/build.py. LAB only; no legal/source seal activation.

SET LOCAL search_path=pg_catalog,public;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'FINAL_RUNTIME_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
 OR EXISTS(SELECT 1 FROM private.legal_document_versions WHERE is_active)
 OR EXISTS(SELECT 1 FROM private.retention_policy_sets) OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS TRUE OR private.closure_binding_v5() IS NOT NULL
 OR private.closure_erasure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.retention_execution_binding() IS NOT NULL THEN RAISE EXCEPTION 'FINAL_RUNTIME_REQUIRES_EMPTY_UNBOUND_LAB'; END IF;
END $target$;
DO $functions$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.closure_erasure_program_digest_v5()","sourceMd5":"3c8479b2a830540aafcf9c61b39f03a9","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.closure_source_digest_v5()","sourceMd5":"558409e762545b616c6e5d9b19e66a92","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.data_export_policy_binding()","sourceMd5":"0c84618eab05c6aac35c4fe342a0aa19","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.retention_ai_source_ready()","sourceMd5":"a0df213c64d7423f32139feecb115576","owner":"postgres","acl":"{postgres=X/postgres}"}]'::jsonb) e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM coalesce(e->>'owner','postgres')
 OR (e?'acl' AND p.proacl::text IS DISTINCT FROM e->>'acl')) THEN
 RAISE EXCEPTION 'FINAL_RUNTIME_POSTIMAGE_DRIFT'; END IF;
END $functions$;
DO $digests$ BEGIN
 IF private.closure_source_digest_v5() IS NULL OR private.closure_erasure_program_digest_v5() IS NULL
 THEN RAISE EXCEPTION 'FINAL_RUNTIME_REQUIRED_PRODUCER_NOT_RESOLVED';END IF;
END $digests$;
DO $functions$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.agreement_voice_storage_guard_v1()","sourceMd5":"09bf5fe5aa0cfa2e5dd58f489de29093","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_blockers_v5(uuid)","sourceMd5":"57a95d1a1161cc533a2acb295b9f3b28","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_erasure_media_protected_v5(uuid,text)","sourceMd5":"5516ec22a1f0ac4532af570d5caff061","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","sourceMd5":"b2971a9cdcb4a0c170d73a217cba95a0","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_relations_v5()","sourceMd5":"5af9b960f7d9b9cb98522c98e1f38995","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.closure_redaction_scope_v5(text)","sourceMd5":"f8bb43faca5a441713ceda781716eab9","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.data_export_dataset_catalog()","sourceMd5":"24dc8fc28fae04c3f63b92d96dff758d","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","sourceMd5":"bcceb3ee52af479b869b33c3f97f5ee6","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_can_send_v5(private.group_conversations_v5,uuid)","sourceMd5":"d834f3772d7eb244d3e83eed0efc0a06","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","sourceMd5":"d551f8f2c4c3a9817af538658b5c783f","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_link_guard_v5()","sourceMd5":"37c43f0a802c2899d512cec4df8f4e2a","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_message_guard_v5()","sourceMd5":"52bc4d5689c51234081ec0562d2911ab","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_metadata_v5(private.group_media_uploads_v5)","sourceMd5":"b50ed87be684e30043f3885b26b353de","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_media_storage_guard_v5()","sourceMd5":"9f56c1752070603b9ed83478cd1e4a4c","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_message_receipt_v5(private.group_messages_v5,boolean)","sourceMd5":"486f06e500d001d9bd6c0b4307e03a9b","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.group_message_write_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"fb2dd4eaa00e6deb15b7d2dda1deeff8","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.initialize_auth_account_v1(uuid,boolean)","sourceMd5":"6db7362eb6a263db4e00f8499f557036","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"private.notification_preferences_settings(public.notification_preferences)","sourceMd5":"a736e119b71a6ec2706ebc3b11f3438a","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"private.support_capture_media_v5(uuid,integer,jsonb)","sourceMd5":"ad74c4fb596f2dadd5e9df18283e0e7f","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.support_reference_v5(uuid,jsonb)","sourceMd5":"ba8976e5780ce7795ddba42ab6156802","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)","sourceMd5":"fb48916a3ccd49d442c2baab24becdc0","source":"scripts/lab/matching-integral-20261211/definitions.sql"},{"signature":"private.worker_need_geo_area_v1(public.needs,public.app_profiles)","sourceMd5":"20145d224f3a40c0f382bd5be73b1104","source":"scripts/lab/matching-integral-20261211/definitions.sql"},{"signature":"public.handle_uskoci_auth_user_created()","sourceMd5":"4dcfb5da439b1373d7d1d254c601c7d0","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"public.rpc_agreement_mutual_cancel_v1(uuid)","sourceMd5":"755dd344b05473f74dc57e7d97623f21","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_cancel_agreement(uuid,text)","sourceMd5":"99f94adb4071c4801a87a9c280cb44e5","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_complete_google_registration_v1(uuid,boolean)","sourceMd5":"244d0c605a6a965f5ff7d4874bf1d29e","source":"scripts/lab/auth-integral-20261211/core.sql"},{"signature":"public.rpc_get_notification_preferences(uuid,text)","sourceMd5":"6cac04e7314e67de4688419261d51b86","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_get_public_profile(uuid)","sourceMd5":"4ecb52504f75482c2b5777f8dbb0b1ae","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)","sourceMd5":"b2796d12f619abf51f9a04696ba0c9e4","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","sourceMd5":"a6f9d59888bc29c7bee7543b16268227","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)","sourceMd5":"86f2782c588858fbf6ca76610974d967","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_read_group_messages_v5(uuid,uuid,text,text)","sourceMd5":"790dcba68b1971210ac569af16e2a885","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_read_locality_boundaries_service(text[])","sourceMd5":"1a834ea68a4d65d5ea7f780603125fea","source":"scripts/lab/matching-integral-20261211/reference.sql"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","sourceMd5":"82056cb19968b87ed722fb2d11daa74e","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_send_group_message_v5(uuid,uuid,uuid,text)","sourceMd5":"8b4661d2eefdd45a657dbd629142b66a","source":"scripts/lab/group-media-20261211/forward.sql"},{"signature":"public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)","sourceMd5":"19266f52bd7d549b2251de0580862e36","source":"scripts/lab/account-integral-20261211/forward.sql"},{"signature":"public.rpc_store_locality_boundary_service(text,text,text,jsonb)","sourceMd5":"6fa59ec85640a2ceb790a8306973554d","source":"scripts/lab/matching-integral-20261211/reference.sql"},{"signature":"public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)","sourceMd5":"8f945d9ea4ddb4d39b99add38656e4ad","source":"scripts/lab/group-media-20261211/forward.sql"}]'::jsonb) e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM coalesce(e->>'owner','postgres')
 OR (e?'acl' AND p.proacl::text IS DISTINCT FROM e->>'acl')) THEN
 RAISE EXCEPTION 'FINAL_RUNTIME_COHORT_NOT_INSTALLED'; END IF;
END $functions$;
SELECT jsonb_build_object('status','FINAL_RUNTIME_INVENTORY_AND_EXPORT_VALIDATOR_INSTALLED',
 'source',private.closure_source_digest_v5(),'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139(),
 'projection',private.data_export_projection_sha_v5(),'catalogCount',jsonb_array_length(private.data_export_dataset_catalog()),
 'retentionReady',private.retention_ai_source_ready(),'exportBinding',private.data_export_policy_binding(),'erasureBinding',private.closure_erasure_binding_v5(),
 'activeLegal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),'policies',(SELECT count(*) FROM private.retention_policy_sets),
 'sourceBindings',(SELECT count(*) FROM private.closure_erasure_source_v5),'qualification','INVENTORY_AND_VALIDATOR_ONLY_NOT_ERASURE_CERTIFICATION') AS readback;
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
 terms:=jsonb_build_object('price_rsd',1000,'priceBasis','TOTAL','currency','RSD','covered_slots',slots,'required_slots',4,'executionScope','REMOTE');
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
-- An interrupted Edge operation cannot keep a claimed but unstaged slot forever.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $processing_claim$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');
 a uuid:='00000000-0000-4000-8000-00000000bb01';sess uuid:='00000000-0000-4000-8000-00000000bb11';k uuid;t jsonb;kind text;
BEGIN
 FOREACH kind IN ARRAY ARRAY['PHOTO','VOICE'] LOOP
  k:=gen_random_uuid();
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'CLAIM',jsonb_build_object('kind',kind,'sha256',repeat('a',64),'byteSize',100,'contentType',CASE kind WHEN 'PHOTO' THEN 'image/png' ELSE 'audio/mp4' END));
  IF t#>>'{receipt,state}'<>'PROCESSING' OR t->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_PROCESSING_CLAIM_NOT_ADMITTED';END IF;
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'READ');
  IF t#>>'{receipt,state}'<>'PROCESSING' THEN RAISE EXCEPTION 'GROUP_LIVE_PROCESSING_NOT_READABLE';END IF;
  INSERT INTO group_media_probe VALUES('processing_'||lower(kind),t);
 END LOOP;
END $processing_claim$;
RESET ROLE;
UPDATE private.group_media_uploads_v5 SET admitted_at=clock_timestamp()-interval '61 seconds'
 WHERE id IN(SELECT(doc#>>'{receipt,assetId}')::uuid FROM group_media_probe WHERE name IN('processing_photo','processing_voice'));
SET LOCAL ROLE service_role;
DO $processing_expired$ DECLARE g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');
 a uuid:='00000000-0000-4000-8000-00000000bb01';sess uuid:='00000000-0000-4000-8000-00000000bb11';p jsonb;t jsonb;kind text;k uuid;fresh jsonb;
BEGIN
 FOREACH kind IN ARRAY ARRAY['PHOTO','VOICE'] LOOP
  p:=(SELECT doc FROM group_media_probe WHERE name='processing_'||lower(kind));k:=(p#>>'{receipt,clientRequestId}')::uuid;
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'STAGE',jsonb_build_object('attemptId',p->'attemptId','sha256',repeat('b',64),'byteSize',80)
   ||CASE kind WHEN 'PHOTO' THEN '{"width":20,"height":20}'::jsonb ELSE '{"durationMs":2500}'::jsonb END);
  IF t#>>'{receipt,state}'<>'FAILED' OR t->'path'<>'null'::jsonb THEN RAISE EXCEPTION 'GROUP_LATE_STAGE_NOT_FENCED';END IF;
  t:=public.rpc_group_media_upload_service_v5(a,sess,g,k,'READ');
  IF t#>>'{receipt,state}'<>'FAILED' THEN RAISE EXCEPTION 'GROUP_EXPIRED_PROCESSING_NOT_TERMINAL';END IF;
  fresh:=public.rpc_group_media_upload_service_v5(a,sess,g,gen_random_uuid(),'CLAIM',jsonb_build_object('kind',kind,'sha256',repeat('a',64),'byteSize',100,'contentType',CASE kind WHEN 'PHOTO' THEN 'image/png' ELSE 'audio/mp4' END));
  IF fresh->'acquired' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'GROUP_PROCESSING_SLOT_NOT_RELEASED';END IF;
 END LOOP;
END $processing_expired$;
RESET ROLE;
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

ROLLBACK;
