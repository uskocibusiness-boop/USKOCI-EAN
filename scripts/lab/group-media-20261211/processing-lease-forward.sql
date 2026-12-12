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
COMMIT;
