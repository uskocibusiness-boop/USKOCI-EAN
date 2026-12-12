-- LAB fvyqqudqvizjrxaflhex only. Bounded delta; no legal/export/closure binding is manufactured.
BEGIN;
SET LOCAL lock_timeout='10s';
SET LOCAL statement_timeout='60s';
SET LOCAL search_path=public,pg_catalog;
SELECT pg_advisory_xact_lock(hashtextextended('USKOCI_GROUP_MEDIA_RECOVERY_20261211',0));
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres' OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'GROUP_RECOVERY_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM private.group_media_uploads_v5)
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state='EXECUTING') OR EXISTS(SELECT 1 FROM public.data_export_requests WHERE status IN('REQUESTED','PROCESSING'))
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'GROUP_RECOVERY_REQUIRES_EMPTY_UNBOUND_LAB';END IF;
END $target$;
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","definition_md5":"65a7df0f29dac9a085bb5018ba231e5a","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.group_media_storage_guard_v5()","definition_md5":"fa1350f5dfb1a2e7ab8d580fb7425fde","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","definition_md5":"e17dbfeefd59dfa715c04770f31e1b87","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","definition_md5":"4876a0ca65b284e3a5d317365ef900c6","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_list_my_conversations_v1(uuid,integer,jsonb)","definition_md5":"76e3223c0351bdda02f4db266291ddc0","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"}]'::jsonb) v LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
 WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM v->>'definition_md5' OR p.proacl::text IS DISTINCT FROM v->>'acl'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner') THEN RAISE EXCEPTION 'GROUP_RECOVERY_PREIMAGE_DRIFT';END IF;END $pins$;
DO $schema$ DECLARE actual jsonb;BEGIN
SELECT jsonb_build_object(
 'columns',(SELECT jsonb_agg(jsonb_build_object('attnum',a.attnum,'attname',a.attname,'type',format_type(a.atttypid,a.atttypmod),'attnotnull',a.attnotnull,'default_expr',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum) FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE a.attrelid='private.group_media_uploads_v5'::regclass AND a.attnum>0 AND NOT a.attisdropped),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('conname',c.conname,'definition',pg_get_constraintdef(c.oid,true),'condeferrable',c.condeferrable,'condeferred',c.condeferred) ORDER BY c.conname) FROM pg_constraint c WHERE c.conrelid='private.group_media_uploads_v5'::regclass AND c.contype<>'n'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('indexname',indexname,'indexdef',indexdef) ORDER BY indexname) FROM pg_indexes WHERE schemaname='private' AND tablename='group_media_uploads_v5')) INTO actual;
IF actual IS DISTINCT FROM '{"columns":[{"type":"uuid","attnum":1,"attname":"id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"uuid","attnum":2,"attname":"group_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":3,"attname":"account_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":4,"attname":"client_request_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":5,"attname":"attempt_id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"text","attnum":6,"attname":"kind","attnotnull":true,"default_expr":null},{"type":"text","attnum":7,"attname":"state","attnotnull":true,"default_expr":"''PROCESSING''::text"},{"type":"text","attnum":8,"attname":"input_sha256","attnotnull":true,"default_expr":null},{"type":"integer","attnum":9,"attname":"input_bytes","attnotnull":true,"default_expr":null},{"type":"text","attnum":10,"attname":"input_type","attnotnull":true,"default_expr":null},{"type":"text","attnum":11,"attname":"sanitized_sha256","attnotnull":false,"default_expr":null},{"type":"text","attnum":12,"attname":"storage_path","attnotnull":false,"default_expr":null},{"type":"integer","attnum":13,"attname":"width","attnotnull":false,"default_expr":null},{"type":"integer","attnum":14,"attname":"height","attnotnull":false,"default_expr":null},{"type":"integer","attnum":15,"attname":"duration_ms","attnotnull":false,"default_expr":null},{"type":"integer","attnum":16,"attname":"byte_size","attnotnull":false,"default_expr":null},{"type":"text","attnum":17,"attname":"dispatch_state","attnotnull":true,"default_expr":"''NOT_DISPATCHED''::text"},{"type":"text","attnum":18,"attname":"dispatch_outcome","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":19,"attname":"dispatch_deadline","attnotnull":false,"default_expr":null},{"type":"uuid","attnum":20,"attname":"attached_message_id","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":21,"attname":"admitted_at","attnotnull":true,"default_expr":"clock_timestamp()"},{"type":"timestamp with time zone","attnum":22,"attname":"cancelled_at","attnotnull":false,"default_expr":null},{"type":"text","attnum":23,"attname":"failure_reason","attnotnull":false,"default_expr":null}],"indexes":[{"indexdef":"CREATE INDEX group_media_uploads_admission_v5 ON private.group_media_uploads_v5 USING btree (account_id, kind, admitted_at DESC)","indexname":"group_media_uploads_admission_v5"},{"indexdef":"CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5 USING btree (account_id, group_id, admitted_at DESC) WHERE ((attached_message_id IS NULL) AND (state <> ALL (ARRAY[''FAILED''::text, ''CANCELLED''::text])))","indexname":"group_media_uploads_unattached_v5"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_account_id_client_request_id_key ON private.group_media_uploads_v5 USING btree (account_id, client_request_id)","indexname":"group_media_uploads_v5_account_id_client_request_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_attached_message_id_key ON private.group_media_uploads_v5 USING btree (attached_message_id)","indexname":"group_media_uploads_v5_attached_message_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_pkey ON private.group_media_uploads_v5 USING btree (id)","indexname":"group_media_uploads_v5_pkey"}],"constraints":[{"conname":"group_media_uploads_v5_account_id_client_request_id_key","definition":"UNIQUE (account_id, client_request_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_account_id_fkey","definition":"FOREIGN KEY (account_id) REFERENCES app_accounts(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_fkey","definition":"FOREIGN KEY (attached_message_id) REFERENCES private.group_messages_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_key","definition":"UNIQUE (attached_message_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_byte_size_check","definition":"CHECK (byte_size >= 1 AND byte_size <= 5242880)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check","definition":"CHECK (kind = ''PHOTO''::text AND (input_type = ANY (ARRAY[''image/jpeg''::text, ''image/png''::text, ''image/webp''::text])) AND duration_ms IS NULL OR kind = ''VOICE''::text AND input_type = ''audio/mp4''::text AND input_bytes <= 4194304 AND width IS NULL AND height IS NULL)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check1","definition":"CHECK ((storage_path IS NULL) = (sanitized_sha256 IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check2","definition":"CHECK (storage_path IS NULL OR byte_size IS NOT NULL AND (kind = ''PHOTO''::text AND width IS NOT NULL AND height IS NOT NULL OR kind = ''VOICE''::text AND duration_ms IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check3","definition":"CHECK ((dispatch_state = ''SETTLED''::text) = (dispatch_outcome IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check4","definition":"CHECK ((dispatch_state = ''NOT_DISPATCHED''::text) = (dispatch_deadline IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check5","definition":"CHECK (attached_message_id IS NULL OR state = ''READY''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check6","definition":"CHECK (kind <> ''VOICE''::text OR byte_size <= 4194304)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_outcome_check","definition":"CHECK (dispatch_outcome = ANY (ARRAY[''STORED''::text, ''REJECTED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_state_check","definition":"CHECK (dispatch_state = ANY (ARRAY[''NOT_DISPATCHED''::text, ''DISPATCHING''::text, ''SETTLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_duration_ms_check","definition":"CHECK (duration_ms >= 300 AND duration_ms <= 300000)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_failure_reason_check","definition":"CHECK (failure_reason = ANY (ARRAY[''VOICE_SIZE_INVALID''::text, ''VOICE_CONTAINER_INVALID''::text, ''VOICE_FORMAT_UNSUPPORTED''::text, ''VOICE_DURATION_INVALID''::text, ''VOICE_PARSER_EXCEPTION''::text, ''MEDIA_SANITIZATION_FAILED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_group_id_fkey","definition":"FOREIGN KEY (group_id) REFERENCES private.group_conversations_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_height_check","definition":"CHECK (height >= 1 AND height <= 1600)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_bytes_check","definition":"CHECK (input_bytes >= 1 AND input_bytes <= 10485760)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_sha256_check","definition":"CHECK (input_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_kind_check","definition":"CHECK (kind = ANY (ARRAY[''PHOTO''::text, ''VOICE''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_pkey","definition":"PRIMARY KEY (id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_sanitized_sha256_check","definition":"CHECK (sanitized_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_state_check","definition":"CHECK (state = ANY (ARRAY[''PROCESSING''::text, ''STAGED''::text, ''READY''::text, ''FAILED''::text, ''CANCELLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_width_check","definition":"CHECK (width >= 1 AND width <= 1600)","condeferred":false,"condeferrable":false}]}'::jsonb THEN RAISE EXCEPTION 'GROUP_RECOVERY_PREIMAGE_SCHEMA_DRIFT';END IF;END $schema$;
CREATE TEMP TABLE group_recovery_before ON COMMIT DROP AS SELECT private.closure_schema_digest_v5_139() AS schema_digest,
 private.closure_source_digest_v5() AS source_digest,private.closure_erasure_program_digest_v5() AS erasure_digest,private.data_export_projection_sha_v5() AS export_digest;
DO $baseline$ BEGIN IF EXISTS(SELECT 1 FROM group_recovery_before WHERE schema_digest IS NULL OR source_digest IS NULL OR erasure_digest IS NULL OR export_digest IS NULL) THEN RAISE EXCEPTION 'GROUP_RECOVERY_BASELINE_UNAVAILABLE';END IF;END $baseline$;
ALTER TABLE private.group_media_uploads_v5 ADD CONSTRAINT group_media_failure_state_v5 CHECK(failure_reason IS NULL OR state='FAILED');
ALTER TABLE private.group_media_uploads_v5 ADD CONSTRAINT group_media_ready_transfer_v5 CHECK(state<>'READY' OR(dispatch_state='SETTLED' AND dispatch_outcome='STORED' AND storage_path IS NOT NULL));
DROP INDEX private.group_media_uploads_unattached_v5;
CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5(account_id,group_id,admitted_at DESC)
 WHERE attached_message_id IS NULL AND(state NOT IN('FAILED','CANCELLED') OR dispatch_state='DISPATCHING');
CREATE OR REPLACE FUNCTION private.group_media_document_v5(a private.group_media_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',a.account_id,'groupId',a.group_id,'clientRequestId',a.client_request_id,'assetId',a.id,
  'kind',a.kind,'state',case when a.state='CANCELLED' and a.dispatch_state='DISPATCHING' then 'CANCELLING' else a.state end,'attachedMessageId',a.attached_message_id,'media',private.group_media_metadata_v5(a),'authoritative',true);
$function$
;

CREATE OR REPLACE FUNCTION public.rpc_group_media_upload_service_v5(p_account_id uuid, p_session_id uuid, p_group_id uuid, p_client_request_id uuid, p_operation text, p_input jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare g private.group_conversations_v5;a private.group_media_uploads_v5;v jsonb:=coalesce(p_input,'{}');acquired boolean:=false;present boolean;media_kind text;path_part text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_group_id is null or jsonb_typeof(v)<>'object' or p_operation is null or p_operation not in('LIST','CLAIM','READ','CANCEL','STAGE','DISPATCH','SETTLE','EXPIRE','FAIL')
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
   from(select t.* from private.group_media_uploads_v5 t where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and(state not in('FAILED','CANCELLED') or dispatch_state='DISPATCHING') order by admitted_at desc limit 6)x),'authoritative',true);
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media:'||p_account_id::text||':'||p_client_request_id::text,137));
 select * into a from private.group_media_uploads_v5 where account_id=p_account_id and client_request_id=p_client_request_id for update;present:=found;
 if present and a.group_id<>p_group_id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','DISPATCH','EXPIRE') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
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
   -- Cancel-before-claim creates a durable row and shares the account admission
   -- budget. Cancelling an existing upload never needs a new admission slot.
   media_kind:=v->>'kind';
   perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media-admission:'||p_account_id::text,137));
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and kind=media_kind and admitted_at>clock_timestamp()-interval '24 hours')>=(case media_kind when 'PHOTO' then 120 else 60 end)
    or(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and kind=media_kind and admitted_at>clock_timestamp()-interval '1 minute')>=(case media_kind when 'PHOTO' then 12 else 6 end) then raise exception 'MEDIA_RATE_LIMITED' using errcode='54000';end if;
   insert into private.group_media_uploads_v5(group_id,account_id,client_request_id,kind,state,input_sha256,input_bytes,input_type,cancelled_at)
    values(p_group_id,p_account_id,p_client_request_id,v->>'kind','CANCELLED',repeat('0',64),1,case v->>'kind' when 'PHOTO' then 'image/jpeg' else 'audio/mp4' end,clock_timestamp()) returning * into a;
  elsif a.attached_message_id is null and a.state not in('FAILED','CANCELLED') then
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
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and(state not in('FAILED','CANCELLED') or dispatch_state='DISPATCHING'))>=6 then raise exception 'MEDIA_LIMIT_REACHED' using errcode='55000';end if;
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
 elsif p_operation='EXPIRE' then
  -- Storage INSERT takes the same ledger row lock, after the closure lock.
  -- A cancelled/expired first INSERT cannot race this exact-path absence test.
  if a.dispatch_state='DISPATCHING' and(a.state='CANCELLED' or a.dispatch_deadline<=clock_timestamp())
   and not exists(select 1 from storage.objects where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then
   update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome='REJECTED',state=case when state='CANCELLED' then state else 'FAILED' end where id=a.id returning * into a;
  end if;
 elsif p_operation='SETTLE' then
  if v-array['sha256','outcome']<>'{}' or not(v?&array['sha256','outcome']) or v->>'sha256' is distinct from a.sanitized_sha256 or coalesce(v->>'outcome','') not in('STORED','REJECTED') or a.dispatch_state='NOT_DISPATCHED' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.dispatch_state='SETTLED' and a.dispatch_outcome<>v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  if v->>'outcome'='REJECTED' and exists(select 1 from storage.objects where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome=v->>'outcome',state=case when state='CANCELLED' then state when v->>'outcome'='STORED' then 'READY' else 'FAILED' end where id=a.id returning * into a;
 elsif p_operation='FAIL' then
  if v-array['reason']<>'{}' or coalesce(v->>'reason','') not in('VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID','VOICE_PARSER_EXCEPTION','MEDIA_SANITIZATION_FAILED') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.state='PROCESSING' then update private.group_media_uploads_v5 set state='FAILED',failure_reason=v->>'reason' where id=a.id returning * into a;end if;
 end if;
 return jsonb_build_object('receipt',private.group_media_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,'sha256',a.sanitized_sha256,
  'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome,'acquired',acquired);
end $function$
;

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
  if a.state<>'STAGED' or a.dispatch_state<>'DISPATCHING' or a.dispatch_deadline<=clock_timestamp() or private.closure_account_restricted(a.account_id) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 elsif tg_op='UPDATE' then
  if(to_jsonb(new)-array['last_accessed_at']) is distinct from(to_jsonb(old)-array['last_accessed_at']) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE' and c.state='DISPATCHED' and c.bucket=b and c.object_path=p;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if private.closure_erasure_media_protected_v5(a.account_id,p) then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
end $function$
;

CREATE OR REPLACE FUNCTION public.rpc_list_my_conversations_v1(p_expected_user_id uuid, p_limit integer DEFAULT 30, p_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := private.support_auth_v5(p_expected_user_id);
  snapshot_at timestamptz := statement_timestamp();
  cursor_at timestamptz; cursor_kind text; cursor_id uuid;
  selected jsonb; items jsonb; tail jsonb; next_cursor jsonb := null;
begin
  if private.closure_account_restricted(u) then
    raise exception 'ACCOUNT_CLOSING' using errcode = '42501';
  end if;
  if p_limit is null or p_limit not between 1 and 50 then
    raise exception 'INBOX_LIMIT_INVALID' using errcode = '22023';
  end if;
  if p_cursor is not null then
    if jsonb_typeof(p_cursor) is distinct from 'object' then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
    if (select count(*) from jsonb_object_keys(p_cursor)) <> 4
       or not (p_cursor ?& array['snapshotAt','lastAt','kind','id'])
       or jsonb_typeof(p_cursor->'snapshotAt') is distinct from 'string'
       or jsonb_typeof(p_cursor->'lastAt') is distinct from 'string'
       or jsonb_typeof(p_cursor->'kind') is distinct from 'string'
       or jsonb_typeof(p_cursor->'id') is distinct from 'string'
       or p_cursor->>'kind' not in ('AGREEMENT','GROUP')
       or (p_cursor->>'id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       or length(p_cursor->>'snapshotAt') > 40 or length(p_cursor->>'lastAt') > 40
       or (p_cursor->>'snapshotAt') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$'
       or (p_cursor->>'lastAt') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$' then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
    begin
      snapshot_at := (p_cursor->>'snapshotAt')::timestamptz;
      cursor_at := (p_cursor->>'lastAt')::timestamptz;
      cursor_kind := p_cursor->>'kind'; cursor_id := (p_cursor->>'id')::uuid;
    exception when invalid_text_representation or datetime_field_overflow or invalid_datetime_format then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end;
    if not isfinite(snapshot_at) or not isfinite(cursor_at)
       or snapshot_at > statement_timestamp() or cursor_at > snapshot_at then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
  end if;

  -- Positive party test is the same read boundary as agreement_voice_context_v1(false).
  -- Do not filter by writable state: closed Agreements retain their admitted history.
  with own_agreements as materialized (
    select a.* from public.agreements a
    where a.requester_account_id = u or a.worker_account_id = u
  ), private_rows as (
    select 'AGREEMENT'::text kind, a.id, m.created_at last_at,
      jsonb_build_object('kind','AGREEMENT','id',a.id,'routeAgreementId',a.id,
        'task',jsonb_build_object('id',a.need_id,'title',left(coalesce(nullif(btrim(n.title),''),'Zadatak'),1000)),
        'counterpart',case when p.id is null or private.closure_account_restricted(p.account_id) then null
          else jsonb_build_object('profileId',p.id,'displayName',left(coalesce(nullif(btrim(p.display_name),''),'Učesnik'),200)) end,
        'lastMessage',jsonb_build_object('id',m.id,'createdAt',m.created_at,'mine',m.sender_account_id = u,
          'kind',case when m.voice_asset_id is not null then 'VOICE'
            when cardinality(m.photo_asset_ids) > 0 then 'PHOTO' else 'TEXT' end,
          'preview',case when m.voice_asset_id is not null then null else nullif(left(btrim(m.body),240),'') end),
        -- Legacy Agreement read_at is not maintained by the measured-message ACK.
        'unreadMessageCount',null) document
    from own_agreements a join public.needs n on n.id = a.need_id
    left join public.app_profiles p on p.id = case when a.requester_account_id = u then a.worker_profile_id else a.requester_profile_id end
    join lateral (
      select x.* from public.agreement_messages x
      where x.agreement_id = a.id and x.created_at <= snapshot_at
      order by x.created_at desc,x.id desc limit 1
    ) m on true
  ), own_groups as materialized (
    select g.*, route.id route_agreement_id
    from private.group_conversations_v5 g
    join lateral (
      select a.id from own_agreements a where a.need_id = g.need_id order by a.id limit 1
    ) route on true
    where private.group_member_v5(g,u)
  ), group_rows as (
    select 'GROUP'::text kind,g.id,m.created_at last_at,
      jsonb_build_object('kind','GROUP','id',g.id,'routeAgreementId',g.route_agreement_id,
        'task',jsonb_build_object('id',g.need_id,'title',left(coalesce(nullif(btrim(n.title),''),'Zadatak'),1000)),
        'counterpart',null,
        'lastMessage',jsonb_build_object('id',m.id,'createdAt',m.created_at,'mine',m.sender_account_id = u,
          'kind',coalesce(m.media_kind,'TEXT'),'preview',case when m.media_kind='VOICE' then null else nullif(left(btrim(m.body),240),'') end),
        'unreadMessageCount',(select count(*) from private.group_messages_v5 gm
          join private.group_message_visibility_v5 visible on visible.message_id = gm.id and visible.account_id = u
          where gm.group_id = g.id and gm.created_at <= snapshot_at and visible.read_at is null)) document
    from own_groups g join public.needs n on n.id = g.need_id
    join lateral (
      -- Membership does not imply access to messages sent before admission or after removal.
      select x.id,x.created_at,x.sender_account_id,x.body,media.kind media_kind from private.group_messages_v5 x
      left join private.group_media_uploads_v5 media on media.id=x.media_asset_id and media.attached_message_id=x.id and media.state='READY'
      join private.group_message_visibility_v5 visible on visible.message_id = x.id and visible.account_id = u
      where x.group_id = g.id and x.created_at <= snapshot_at
      order by x.created_at desc,x.id desc limit 1
    ) m on true
  ), conversations as (
    select * from private_rows union all select * from group_rows
  ), page as (
    select c.* from conversations c
    where cursor_id is null or (c.last_at,c.kind collate "C",c.id) < (cursor_at,cursor_kind collate "C",cursor_id)
    order by c.last_at desc,c.kind collate "C" desc,c.id desc limit p_limit + 1
  )
  select coalesce(jsonb_agg(document order by page.last_at desc,kind collate "C" desc,id desc),'[]'::jsonb)
    into selected from page;

  select coalesce(jsonb_agg(value order by ord),'[]'::jsonb) into items
    from jsonb_array_elements(selected) with ordinality r(value,ord) where ord <= p_limit;
  if jsonb_array_length(selected) > p_limit then
    tail := items->(p_limit - 1);
    next_cursor := jsonb_build_object('snapshotAt',snapshot_at,'lastAt',tail->'lastMessage'->'createdAt',
      'kind',tail->'kind','id',tail->'id');
  end if;
  perform private.support_auth_v5(u);
  if private.closure_account_restricted(u) then
    raise exception 'ACCOUNT_CLOSING' using errcode = '42501';
  end if;
  return jsonb_build_object('schema','MY_CONVERSATIONS_PAGE_V1','accountId',u,'authoritative',true,
    'asOf',statement_timestamp(),'snapshotAt',snapshot_at,'items',items,'nextCursor',next_cursor);
end
$function$
;

REVOKE EXECUTE ON FUNCTION public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) FROM service_role;
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","definition_md5":"fed18122b87bf63b1c9de99736f77cc7","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.group_media_storage_guard_v5()","definition_md5":"6f495f8480827960d98f663b5bb48989","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","definition_md5":"7949dc087a58b1ee3d86ec928adbbf4a","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","definition_md5":"4876a0ca65b284e3a5d317365ef900c6","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"signature":"public.rpc_list_my_conversations_v1(uuid,integer,jsonb)","definition_md5":"4e542fca7d77959d4fb489c0f31ab151","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"}]'::jsonb) v LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
 WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM v->>'definition_md5' OR p.proacl::text IS DISTINCT FROM v->>'acl'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner') THEN RAISE EXCEPTION 'GROUP_RECOVERY_POSTIMAGE_DRIFT';END IF;END $pins$;
DO $schema$ DECLARE actual jsonb;BEGIN
SELECT jsonb_build_object(
 'columns',(SELECT jsonb_agg(jsonb_build_object('attnum',a.attnum,'attname',a.attname,'type',format_type(a.atttypid,a.atttypmod),'attnotnull',a.attnotnull,'default_expr',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum) FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE a.attrelid='private.group_media_uploads_v5'::regclass AND a.attnum>0 AND NOT a.attisdropped),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('conname',c.conname,'definition',pg_get_constraintdef(c.oid,true),'condeferrable',c.condeferrable,'condeferred',c.condeferred) ORDER BY c.conname) FROM pg_constraint c WHERE c.conrelid='private.group_media_uploads_v5'::regclass AND c.contype<>'n'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('indexname',indexname,'indexdef',indexdef) ORDER BY indexname) FROM pg_indexes WHERE schemaname='private' AND tablename='group_media_uploads_v5')) INTO actual;
IF actual IS DISTINCT FROM '{"columns":[{"type":"uuid","attnum":1,"attname":"id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"uuid","attnum":2,"attname":"group_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":3,"attname":"account_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":4,"attname":"client_request_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":5,"attname":"attempt_id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"text","attnum":6,"attname":"kind","attnotnull":true,"default_expr":null},{"type":"text","attnum":7,"attname":"state","attnotnull":true,"default_expr":"''PROCESSING''::text"},{"type":"text","attnum":8,"attname":"input_sha256","attnotnull":true,"default_expr":null},{"type":"integer","attnum":9,"attname":"input_bytes","attnotnull":true,"default_expr":null},{"type":"text","attnum":10,"attname":"input_type","attnotnull":true,"default_expr":null},{"type":"text","attnum":11,"attname":"sanitized_sha256","attnotnull":false,"default_expr":null},{"type":"text","attnum":12,"attname":"storage_path","attnotnull":false,"default_expr":null},{"type":"integer","attnum":13,"attname":"width","attnotnull":false,"default_expr":null},{"type":"integer","attnum":14,"attname":"height","attnotnull":false,"default_expr":null},{"type":"integer","attnum":15,"attname":"duration_ms","attnotnull":false,"default_expr":null},{"type":"integer","attnum":16,"attname":"byte_size","attnotnull":false,"default_expr":null},{"type":"text","attnum":17,"attname":"dispatch_state","attnotnull":true,"default_expr":"''NOT_DISPATCHED''::text"},{"type":"text","attnum":18,"attname":"dispatch_outcome","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":19,"attname":"dispatch_deadline","attnotnull":false,"default_expr":null},{"type":"uuid","attnum":20,"attname":"attached_message_id","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":21,"attname":"admitted_at","attnotnull":true,"default_expr":"clock_timestamp()"},{"type":"timestamp with time zone","attnum":22,"attname":"cancelled_at","attnotnull":false,"default_expr":null},{"type":"text","attnum":23,"attname":"failure_reason","attnotnull":false,"default_expr":null}],"indexes":[{"indexdef":"CREATE INDEX group_media_uploads_admission_v5 ON private.group_media_uploads_v5 USING btree (account_id, kind, admitted_at DESC)","indexname":"group_media_uploads_admission_v5"},{"indexdef":"CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5 USING btree (account_id, group_id, admitted_at DESC) WHERE ((attached_message_id IS NULL) AND ((state <> ALL (ARRAY[''FAILED''::text, ''CANCELLED''::text])) OR (dispatch_state = ''DISPATCHING''::text)))","indexname":"group_media_uploads_unattached_v5"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_account_id_client_request_id_key ON private.group_media_uploads_v5 USING btree (account_id, client_request_id)","indexname":"group_media_uploads_v5_account_id_client_request_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_attached_message_id_key ON private.group_media_uploads_v5 USING btree (attached_message_id)","indexname":"group_media_uploads_v5_attached_message_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_pkey ON private.group_media_uploads_v5 USING btree (id)","indexname":"group_media_uploads_v5_pkey"}],"constraints":[{"conname":"group_media_failure_state_v5","definition":"CHECK (failure_reason IS NULL OR state = ''FAILED''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_ready_transfer_v5","definition":"CHECK (state <> ''READY''::text OR dispatch_state = ''SETTLED''::text AND dispatch_outcome = ''STORED''::text AND storage_path IS NOT NULL)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_account_id_client_request_id_key","definition":"UNIQUE (account_id, client_request_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_account_id_fkey","definition":"FOREIGN KEY (account_id) REFERENCES app_accounts(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_fkey","definition":"FOREIGN KEY (attached_message_id) REFERENCES private.group_messages_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_key","definition":"UNIQUE (attached_message_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_byte_size_check","definition":"CHECK (byte_size >= 1 AND byte_size <= 5242880)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check","definition":"CHECK (kind = ''PHOTO''::text AND (input_type = ANY (ARRAY[''image/jpeg''::text, ''image/png''::text, ''image/webp''::text])) AND duration_ms IS NULL OR kind = ''VOICE''::text AND input_type = ''audio/mp4''::text AND input_bytes <= 4194304 AND width IS NULL AND height IS NULL)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check1","definition":"CHECK ((storage_path IS NULL) = (sanitized_sha256 IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check2","definition":"CHECK (storage_path IS NULL OR byte_size IS NOT NULL AND (kind = ''PHOTO''::text AND width IS NOT NULL AND height IS NOT NULL OR kind = ''VOICE''::text AND duration_ms IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check3","definition":"CHECK ((dispatch_state = ''SETTLED''::text) = (dispatch_outcome IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check4","definition":"CHECK ((dispatch_state = ''NOT_DISPATCHED''::text) = (dispatch_deadline IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check5","definition":"CHECK (attached_message_id IS NULL OR state = ''READY''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check6","definition":"CHECK (kind <> ''VOICE''::text OR byte_size <= 4194304)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_outcome_check","definition":"CHECK (dispatch_outcome = ANY (ARRAY[''STORED''::text, ''REJECTED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_state_check","definition":"CHECK (dispatch_state = ANY (ARRAY[''NOT_DISPATCHED''::text, ''DISPATCHING''::text, ''SETTLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_duration_ms_check","definition":"CHECK (duration_ms >= 300 AND duration_ms <= 300000)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_failure_reason_check","definition":"CHECK (failure_reason = ANY (ARRAY[''VOICE_SIZE_INVALID''::text, ''VOICE_CONTAINER_INVALID''::text, ''VOICE_FORMAT_UNSUPPORTED''::text, ''VOICE_DURATION_INVALID''::text, ''VOICE_PARSER_EXCEPTION''::text, ''MEDIA_SANITIZATION_FAILED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_group_id_fkey","definition":"FOREIGN KEY (group_id) REFERENCES private.group_conversations_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_height_check","definition":"CHECK (height >= 1 AND height <= 1600)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_bytes_check","definition":"CHECK (input_bytes >= 1 AND input_bytes <= 10485760)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_sha256_check","definition":"CHECK (input_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_kind_check","definition":"CHECK (kind = ANY (ARRAY[''PHOTO''::text, ''VOICE''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_pkey","definition":"PRIMARY KEY (id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_sanitized_sha256_check","definition":"CHECK (sanitized_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_state_check","definition":"CHECK (state = ANY (ARRAY[''PROCESSING''::text, ''STAGED''::text, ''READY''::text, ''FAILED''::text, ''CANCELLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_width_check","definition":"CHECK (width >= 1 AND width <= 1600)","condeferred":false,"condeferrable":false}]}'::jsonb THEN RAISE EXCEPTION 'GROUP_RECOVERY_POSTIMAGE_SCHEMA_DRIFT';END IF;END $schema$;

SAVEPOINT group_recovery_fixture;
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
 IF public.rpc_list_my_conversations_v1(auth.uid())#>>'{items,0,lastMessage,kind}'<>'PHOTO' THEN RAISE EXCEPTION 'GROUP_PHOTO_INBOX_NOT_PROJECTED';END IF;
 BEGIN PERFORM public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'druga poruka',(p->>'assetId')::uuid);RAISE EXCEPTION 'GROUP_REUSED_KEY_ACCEPTED';EXCEPTION WHEN invalid_parameter_value THEN NULL;END;
END $photo_send$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb03","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb13"}',true);
SET LOCAL ROLE authenticated;
DO $voice_send$ DECLARE p jsonb:=(SELECT doc FROM group_media_probe WHERE name='voice');r jsonb;BEGIN
 r:=public.rpc_send_group_media_message_v5(auth.uid(),(p->>'groupId')::uuid,(p->>'clientRequestId')::uuid,'',(p->>'assetId')::uuid);
 IF r->>'sequence'<>'2' OR r->'idempotentReplay' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'GROUP_VOICE_SEQUENCE_FAILED';END IF;
 INSERT INTO group_media_probe VALUES('voice_message',r);
 r:=public.rpc_list_my_conversations_v1(auth.uid());
 IF r#>>'{items,0,lastMessage,kind}'<>'VOICE' OR r#>'{items,0,lastMessage,preview}' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'GROUP_VOICE_INBOX_NOT_PROJECTED';END IF;
END $voice_send$;
RESET ROLE;
SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;
-- O28 must use the actual membership admission trigger, not a manually inserted grant.
INSERT INTO group_media_probe VALUES('a3',to_jsonb(pg_temp.group_media_add_member('00000000-0000-4000-8000-00000000bb04',1)));
-- Real service_role admission and recovery. Only fixture clock advancement
-- uses postgres; no role, trigger, grant or policy is bypassed for the RPCs.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $recovery_admit$ DECLARE a uuid:='00000000-0000-4000-8000-00000000bb04';s uuid:='00000000-0000-4000-8000-00000000bb14';
 g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');k uuid;t jsonb;i integer;
BEGIN
 BEGIN PERFORM public.rpc_group_media_upload_service_v5(a,s,g,gen_random_uuid(),null);RAISE EXCEPTION 'GROUP_NULL_OPERATION_ACCEPTED';EXCEPTION WHEN invalid_parameter_value THEN NULL;END;
 FOR i IN 1..3 LOOP
  k:=gen_random_uuid();
  t:=public.rpc_group_media_upload_service_v5(a,s,g,k,'CLAIM',jsonb_build_object('kind','VOICE','sha256',repeat('c',64),'byteSize',100,'contentType','audio/mp4'));
  t:=public.rpc_group_media_upload_service_v5(a,s,g,k,'STAGE',jsonb_build_object('attemptId',t->'attemptId','sha256',repeat('d',64),'byteSize',80,'durationMs',2500));
  t:=public.rpc_group_media_upload_service_v5(a,s,g,k,'DISPATCH');
  IF i=1 AND public.rpc_group_media_upload_service_v5(a,s,g,k,'EXPIRE')->>'dispatchState'<>'DISPATCHING' THEN RAISE EXCEPTION 'GROUP_EXPIRED_BEFORE_DEADLINE';END IF;
  IF i=2 THEN
   t:=public.rpc_group_media_upload_service_v5(a,s,g,k,'CANCEL','{"kind":"VOICE"}');
   IF t#>>'{receipt,state}'<>'CANCELLING' THEN RAISE EXCEPTION 'GROUP_CANCEL_PENDING_IDENTITY_LOST';END IF;
   IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.rpc_group_media_upload_service_v5(a,s,g,null,'LIST')->'uploads') x WHERE x->>'state'='CANCELLING') THEN RAISE EXCEPTION 'GROUP_CANCEL_PENDING_LIST_LOST';END IF;
  ELSIF i=3 THEN
   INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) VALUES('agreement-voice',t->>'path',a::text,'{"size":80,"mimetype":"audio/mp4"}');
  END IF;
  INSERT INTO group_media_probe VALUES('recovery_'||i,t);
 END LOOP;
END $recovery_admit$;
RESET ROLE;
UPDATE private.group_media_uploads_v5 SET dispatch_deadline=clock_timestamp()-interval '1 second'
 WHERE id IN(SELECT(doc#>>'{receipt,assetId}')::uuid FROM group_media_probe WHERE name IN('recovery_1','recovery_3'));
SET LOCAL ROLE service_role;
DO $recovery_settle$ DECLARE a uuid:='00000000-0000-4000-8000-00000000bb04';s uuid:='00000000-0000-4000-8000-00000000bb14';
 g uuid:=(SELECT(doc#>>'{}')::uuid FROM group_media_probe WHERE name='group');k uuid;t jsonb;p text;i integer;
BEGIN
 FOR i IN 1..3 LOOP
  SELECT doc INTO STRICT t FROM group_media_probe WHERE name='recovery_'||i;k:=(t#>>'{receipt,clientRequestId}')::uuid;p:=t->>'path';
  t:=public.rpc_group_media_upload_service_v5(a,s,g,k,'EXPIRE');
  IF i=1 THEN
   IF t->>'dispatchOutcome'<>'REJECTED' OR t#>>'{receipt,state}'<>'FAILED' THEN RAISE EXCEPTION 'GROUP_EXPIRE_ABSENCE_FAILED';END IF;
  ELSIF i=2 THEN
   IF t->>'dispatchOutcome'<>'REJECTED' OR t#>>'{receipt,state}'<>'CANCELLED' THEN RAISE EXCEPTION 'GROUP_CANCEL_ABSENCE_NOT_SETTLED';END IF;
  ELSE
   IF t->>'dispatchState'<>'DISPATCHING' OR t#>>'{receipt,state}'<>'STAGED' THEN RAISE EXCEPTION 'GROUP_METADATA_FABRICATED_BINARY_RESULT';END IF;
   BEGIN PERFORM public.rpc_group_media_upload_service_v5(a,s,g,k,'SETTLE',jsonb_build_object('sha256',repeat('d',64),'outcome','REJECTED'));RAISE EXCEPTION 'GROUP_EXISTING_OBJECT_REJECTED';EXCEPTION WHEN SQLSTATE 'PT409' THEN NULL;END;
   t:=public.rpc_group_media_upload_service_v5(a,s,g,k,'CANCEL','{"kind":"VOICE"}');
   IF public.rpc_group_media_upload_service_v5(a,s,g,k,'EXPIRE')#>>'{receipt,state}'<>'CANCELLING' THEN RAISE EXCEPTION 'GROUP_EXISTING_OBJECT_NEGATIVE_SETTLEMENT';END IF;
   -- This proves only the trusted SQL settlement transition. Binary digest
   -- readback still belongs to the real Edge/Storage HTTP qualification.
   t:=public.rpc_group_media_upload_service_v5(a,s,g,k,'SETTLE',jsonb_build_object('sha256',repeat('d',64),'outcome','STORED'));
   IF t#>>'{receipt,state}'<>'CANCELLED' THEN RAISE EXCEPTION 'GROUP_CANCELLED_UPLOAD_RESURRECTED';END IF;
  END IF;
  IF i<3 THEN
   BEGIN INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) VALUES('agreement-voice',p,a::text,'{"size":80,"mimetype":"audio/mp4"}');RAISE EXCEPTION 'GROUP_LATE_STORAGE_INSERT_ACCEPTED';
   EXCEPTION WHEN object_not_in_prerequisite_state THEN IF SQLERRM<>'MEDIA_ASSET_IMMUTABLE' THEN RAISE;END IF;END;
  END IF;
 END LOOP;
 -- Three admitted VOICE rows plus three absent CANCEL rows consume the real
 -- per-minute account budget. Existing cancellation remains admissible.
 FOR i IN 1..3 LOOP PERFORM public.rpc_group_media_upload_service_v5(a,s,g,gen_random_uuid(),'CANCEL','{"kind":"VOICE"}');END LOOP;
 BEGIN PERFORM public.rpc_group_media_upload_service_v5(a,s,g,gen_random_uuid(),'CANCEL','{"kind":"VOICE"}');RAISE EXCEPTION 'GROUP_CANCEL_BUDGET_BYPASSED';EXCEPTION WHEN SQLSTATE '54000' THEN IF SQLERRM<>'MEDIA_RATE_LIMITED' THEN RAISE;END IF;END;
 SELECT(doc#>>'{receipt,clientRequestId}')::uuid INTO k FROM group_media_probe WHERE name='recovery_1';
 IF public.rpc_group_media_upload_service_v5(a,s,g,k,'CANCEL','{"kind":"VOICE"}')#>>'{receipt,state}'<>'FAILED' THEN RAISE EXCEPTION 'GROUP_FAILED_UPLOAD_CANCEL_CHANGED_FINALITY';END IF;
END $recovery_settle$;
RESET ROLE;
DO $recovery_closure$ BEGIN IF 'MEDIA_UPLOAD_PENDING'=ANY(private.closure_blockers_v5('00000000-0000-4000-8000-00000000bb04')) THEN RAISE EXCEPTION 'GROUP_SETTLED_CANCEL_BLOCKS_CLOSURE';END IF;END $recovery_closure$;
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
 IF has_function_privilege('service_role','public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)','EXECUTE') OR has_function_privilege('authenticated','public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)','EXECUTE') OR has_table_privilege('authenticated','private.group_media_uploads_v5','SELECT') THEN RAISE EXCEPTION 'GROUP_MEDIA_PRIVATE_ACL_LEAK';END IF;
END $privacy$;
-- An authenticated SQL role with a real Auth session fixture creates the Support case.
-- The first selected PHOTO does not grant access to the unselected VOICE.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb04","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb14"}',true);
SET LOCAL ROLE authenticated;
DO $support_create$ DECLARE r jsonb;p jsonb:=(SELECT doc FROM group_media_probe WHERE name='photo_message');BEGIN
 r:=public.rpc_support_submit_v5(auth.uid(),gen_random_uuid(),'CREATE',null,null,jsonb_build_object('channel','SERVICE','topic','TECHNICAL','title','LAB izabrani grupni dokaz','body','Provera jednog izabranog priloga.','desiredOutcome',null,
  'context',jsonb_build_object('kind','GROUP_MESSAGE','id',p->'messageId','revision',null),'evidence','[]'::jsonb)::text);
 IF r->>'state'<>'COMMITTED' THEN RAISE EXCEPTION 'GROUP_SUPPORT_CASE_NOT_COMMITTED';END IF;
 INSERT INTO group_media_probe VALUES('support',r);
END $support_create$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $support_exact_photo$ DECLARE cid uuid:=(SELECT(doc->>'caseId')::uuid FROM group_media_probe WHERE name='support');
 photo uuid:=(SELECT(doc->>'assetId')::uuid FROM group_media_probe WHERE name='photo');voice uuid:=(SELECT(doc->>'assetId')::uuid FROM group_media_probe WHERE name='voice');r jsonb;
BEGIN
 r:=public.rpc_support_media_service_v5('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000bb14',cid,photo);
 IF r->>'contentType'<>'image/jpeg' THEN RAISE EXCEPTION 'GROUP_SUPPORT_PHOTO_READ_FAILED';END IF;
 BEGIN PERFORM public.rpc_support_media_service_v5('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000bb14',cid,voice);RAISE EXCEPTION 'GROUP_SUPPORT_UNSELECTED_VOICE_GRANTED';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 BEGIN PERFORM public.rpc_support_media_service_v5('00000000-0000-4000-8000-00000000bb02','00000000-0000-4000-8000-00000000bb12',cid,photo);RAISE EXCEPTION 'GROUP_SUPPORT_FOREIGN_CASE_GRANTED';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
END $support_exact_photo$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb04","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb14"}',true);
SET LOCAL ROLE authenticated;
DO $support_select_voice$ DECLARE cid uuid:=(SELECT(doc->>'caseId')::uuid FROM group_media_probe WHERE name='support');p jsonb:=(SELECT doc FROM group_media_probe WHERE name='voice_message');r jsonb;
BEGIN
 r:=public.rpc_support_submit_v5(auth.uid(),gen_random_uuid(),'AUTHOR_REPLY',cid,1,jsonb_build_object('body','Dodajem tačno izabranu glasovnu poruku.','evidence',jsonb_build_array(jsonb_build_object('kind','GROUP_MESSAGE','id',p->'messageId','revision',null)))::text);
 IF r->>'state'<>'COMMITTED' THEN RAISE EXCEPTION 'GROUP_SUPPORT_VOICE_NOT_COMMITTED';END IF;
 r:=public.rpc_support_detail_v5(auth.uid(),cid,'0');
 IF r::text LIKE '%group-photo-v5%' OR r::text LIKE '%group-voice-v5%' THEN RAISE EXCEPTION 'GROUP_SUPPORT_PATH_EXPOSED';END IF;
END $support_select_voice$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $support_exact_voice$ DECLARE cid uuid:=(SELECT(doc->>'caseId')::uuid FROM group_media_probe WHERE name='support');voice uuid:=(SELECT(doc->>'assetId')::uuid FROM group_media_probe WHERE name='voice');r jsonb;BEGIN
 r:=public.rpc_support_media_service_v5('00000000-0000-4000-8000-00000000bb04','00000000-0000-4000-8000-00000000bb14',cid,voice);
 IF r->>'contentType'<>'audio/mp4' OR r->>'bucket'<>'agreement-voice' THEN RAISE EXCEPTION 'GROUP_SUPPORT_VOICE_READ_FAILED';END IF;
END $support_exact_voice$;
RESET ROLE;
DO $retained_evidence$ DECLARE a uuid:='00000000-0000-4000-8000-00000000bb02';p private.group_media_uploads_v5;BEGIN
 SELECT * INTO STRICT p FROM private.group_media_uploads_v5 WHERE account_id=a;
 IF NOT private.closure_erasure_media_protected_v5(a,p.storage_path) OR private.closure_redaction_patch_v5('private.group_media_uploads_v5',to_jsonb(p),a,gen_random_uuid()) IS NOT NULL THEN RAISE EXCEPTION 'GROUP_SELECTED_EVIDENCE_NOT_PROTECTED';END IF;
END $retained_evidence$;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT jsonb_build_object('groupMediaNativeProbe','PASS','groupMessages',(SELECT count(*) FROM private.group_messages_v5),
 'uploads',(SELECT count(*) FROM private.group_media_uploads_v5),'activeMembers',(SELECT count(*) FROM private.group_memberships_v5 WHERE ended_sequence IS NULL),
 'supportCases',(SELECT count(*) FROM private.support_cases_v5),'mediaEvidenceRefs',(SELECT count(*) FROM private.media_evidence_refs_v5),
 'boundary','SQL_ROLES_AND_METADATA_ONLY_NO_EDGE_OR_PHYSICAL_DEVICE','transaction','ROLLBACK') AS qualification;

ROLLBACK TO SAVEPOINT group_recovery_fixture;
RELEASE SAVEPOINT group_recovery_fixture;
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres' OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'GROUP_RECOVERY_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM private.group_media_uploads_v5)
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state='EXECUTING') OR EXISTS(SELECT 1 FROM public.data_export_requests WHERE status IN('REQUESTED','PROCESSING'))
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'GROUP_RECOVERY_REQUIRES_EMPTY_UNBOUND_LAB';END IF;
END $target$;
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","definition_md5":"fed18122b87bf63b1c9de99736f77cc7","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.group_media_storage_guard_v5()","definition_md5":"6f495f8480827960d98f663b5bb48989","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","definition_md5":"7949dc087a58b1ee3d86ec928adbbf4a","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","definition_md5":"4876a0ca65b284e3a5d317365ef900c6","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"signature":"public.rpc_list_my_conversations_v1(uuid,integer,jsonb)","definition_md5":"4e542fca7d77959d4fb489c0f31ab151","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"}]'::jsonb) v LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
 WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM v->>'definition_md5' OR p.proacl::text IS DISTINCT FROM v->>'acl'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner') THEN RAISE EXCEPTION 'GROUP_RECOVERY_POSTIMAGE_DRIFT';END IF;END $pins$;
DO $schema$ DECLARE actual jsonb;BEGIN
SELECT jsonb_build_object(
 'columns',(SELECT jsonb_agg(jsonb_build_object('attnum',a.attnum,'attname',a.attname,'type',format_type(a.atttypid,a.atttypmod),'attnotnull',a.attnotnull,'default_expr',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum) FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE a.attrelid='private.group_media_uploads_v5'::regclass AND a.attnum>0 AND NOT a.attisdropped),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('conname',c.conname,'definition',pg_get_constraintdef(c.oid,true),'condeferrable',c.condeferrable,'condeferred',c.condeferred) ORDER BY c.conname) FROM pg_constraint c WHERE c.conrelid='private.group_media_uploads_v5'::regclass AND c.contype<>'n'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('indexname',indexname,'indexdef',indexdef) ORDER BY indexname) FROM pg_indexes WHERE schemaname='private' AND tablename='group_media_uploads_v5')) INTO actual;
IF actual IS DISTINCT FROM '{"columns":[{"type":"uuid","attnum":1,"attname":"id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"uuid","attnum":2,"attname":"group_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":3,"attname":"account_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":4,"attname":"client_request_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":5,"attname":"attempt_id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"text","attnum":6,"attname":"kind","attnotnull":true,"default_expr":null},{"type":"text","attnum":7,"attname":"state","attnotnull":true,"default_expr":"''PROCESSING''::text"},{"type":"text","attnum":8,"attname":"input_sha256","attnotnull":true,"default_expr":null},{"type":"integer","attnum":9,"attname":"input_bytes","attnotnull":true,"default_expr":null},{"type":"text","attnum":10,"attname":"input_type","attnotnull":true,"default_expr":null},{"type":"text","attnum":11,"attname":"sanitized_sha256","attnotnull":false,"default_expr":null},{"type":"text","attnum":12,"attname":"storage_path","attnotnull":false,"default_expr":null},{"type":"integer","attnum":13,"attname":"width","attnotnull":false,"default_expr":null},{"type":"integer","attnum":14,"attname":"height","attnotnull":false,"default_expr":null},{"type":"integer","attnum":15,"attname":"duration_ms","attnotnull":false,"default_expr":null},{"type":"integer","attnum":16,"attname":"byte_size","attnotnull":false,"default_expr":null},{"type":"text","attnum":17,"attname":"dispatch_state","attnotnull":true,"default_expr":"''NOT_DISPATCHED''::text"},{"type":"text","attnum":18,"attname":"dispatch_outcome","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":19,"attname":"dispatch_deadline","attnotnull":false,"default_expr":null},{"type":"uuid","attnum":20,"attname":"attached_message_id","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":21,"attname":"admitted_at","attnotnull":true,"default_expr":"clock_timestamp()"},{"type":"timestamp with time zone","attnum":22,"attname":"cancelled_at","attnotnull":false,"default_expr":null},{"type":"text","attnum":23,"attname":"failure_reason","attnotnull":false,"default_expr":null}],"indexes":[{"indexdef":"CREATE INDEX group_media_uploads_admission_v5 ON private.group_media_uploads_v5 USING btree (account_id, kind, admitted_at DESC)","indexname":"group_media_uploads_admission_v5"},{"indexdef":"CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5 USING btree (account_id, group_id, admitted_at DESC) WHERE ((attached_message_id IS NULL) AND ((state <> ALL (ARRAY[''FAILED''::text, ''CANCELLED''::text])) OR (dispatch_state = ''DISPATCHING''::text)))","indexname":"group_media_uploads_unattached_v5"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_account_id_client_request_id_key ON private.group_media_uploads_v5 USING btree (account_id, client_request_id)","indexname":"group_media_uploads_v5_account_id_client_request_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_attached_message_id_key ON private.group_media_uploads_v5 USING btree (attached_message_id)","indexname":"group_media_uploads_v5_attached_message_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_pkey ON private.group_media_uploads_v5 USING btree (id)","indexname":"group_media_uploads_v5_pkey"}],"constraints":[{"conname":"group_media_failure_state_v5","definition":"CHECK (failure_reason IS NULL OR state = ''FAILED''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_ready_transfer_v5","definition":"CHECK (state <> ''READY''::text OR dispatch_state = ''SETTLED''::text AND dispatch_outcome = ''STORED''::text AND storage_path IS NOT NULL)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_account_id_client_request_id_key","definition":"UNIQUE (account_id, client_request_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_account_id_fkey","definition":"FOREIGN KEY (account_id) REFERENCES app_accounts(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_fkey","definition":"FOREIGN KEY (attached_message_id) REFERENCES private.group_messages_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_key","definition":"UNIQUE (attached_message_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_byte_size_check","definition":"CHECK (byte_size >= 1 AND byte_size <= 5242880)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check","definition":"CHECK (kind = ''PHOTO''::text AND (input_type = ANY (ARRAY[''image/jpeg''::text, ''image/png''::text, ''image/webp''::text])) AND duration_ms IS NULL OR kind = ''VOICE''::text AND input_type = ''audio/mp4''::text AND input_bytes <= 4194304 AND width IS NULL AND height IS NULL)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check1","definition":"CHECK ((storage_path IS NULL) = (sanitized_sha256 IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check2","definition":"CHECK (storage_path IS NULL OR byte_size IS NOT NULL AND (kind = ''PHOTO''::text AND width IS NOT NULL AND height IS NOT NULL OR kind = ''VOICE''::text AND duration_ms IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check3","definition":"CHECK ((dispatch_state = ''SETTLED''::text) = (dispatch_outcome IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check4","definition":"CHECK ((dispatch_state = ''NOT_DISPATCHED''::text) = (dispatch_deadline IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check5","definition":"CHECK (attached_message_id IS NULL OR state = ''READY''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check6","definition":"CHECK (kind <> ''VOICE''::text OR byte_size <= 4194304)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_outcome_check","definition":"CHECK (dispatch_outcome = ANY (ARRAY[''STORED''::text, ''REJECTED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_state_check","definition":"CHECK (dispatch_state = ANY (ARRAY[''NOT_DISPATCHED''::text, ''DISPATCHING''::text, ''SETTLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_duration_ms_check","definition":"CHECK (duration_ms >= 300 AND duration_ms <= 300000)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_failure_reason_check","definition":"CHECK (failure_reason = ANY (ARRAY[''VOICE_SIZE_INVALID''::text, ''VOICE_CONTAINER_INVALID''::text, ''VOICE_FORMAT_UNSUPPORTED''::text, ''VOICE_DURATION_INVALID''::text, ''VOICE_PARSER_EXCEPTION''::text, ''MEDIA_SANITIZATION_FAILED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_group_id_fkey","definition":"FOREIGN KEY (group_id) REFERENCES private.group_conversations_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_height_check","definition":"CHECK (height >= 1 AND height <= 1600)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_bytes_check","definition":"CHECK (input_bytes >= 1 AND input_bytes <= 10485760)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_sha256_check","definition":"CHECK (input_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_kind_check","definition":"CHECK (kind = ANY (ARRAY[''PHOTO''::text, ''VOICE''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_pkey","definition":"PRIMARY KEY (id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_sanitized_sha256_check","definition":"CHECK (sanitized_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_state_check","definition":"CHECK (state = ANY (ARRAY[''PROCESSING''::text, ''STAGED''::text, ''READY''::text, ''FAILED''::text, ''CANCELLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_width_check","definition":"CHECK (width >= 1 AND width <= 1600)","condeferred":false,"condeferrable":false}]}'::jsonb THEN RAISE EXCEPTION 'GROUP_RECOVERY_POSTIMAGE_SCHEMA_DRIFT';END IF;END $schema$;
CREATE OR REPLACE FUNCTION private.group_media_document_v5(a private.group_media_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',a.account_id,'groupId',a.group_id,'clientRequestId',a.client_request_id,'assetId',a.id,
  'kind',a.kind,'state',a.state,'attachedMessageId',a.attached_message_id,'media',private.group_media_metadata_v5(a),'authoritative',true);
$function$
;
REVOKE ALL ON FUNCTION private.group_media_document_v5(private.group_media_uploads_v5) FROM public,anon,authenticated,service_role;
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
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE' and c.state='DISPATCHED' and c.bucket=b and c.object_path=p;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if private.closure_erasure_media_protected_v5(a.account_id,p) then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
end $function$
;
REVOKE ALL ON FUNCTION private.group_media_storage_guard_v5() FROM public,anon,authenticated,service_role;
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
end $function$
;
REVOKE ALL ON FUNCTION public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb) FROM public,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION public.rpc_send_group_media_message_v5(p_expected_user_id uuid, p_group_id uuid, p_client_request_id uuid, p_body text, p_media_asset_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare receipt jsonb;
begin
 if auth.uid() is null or auth.uid() is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_media_asset_id is null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 receipt:=private.group_message_write_v5(p_expected_user_id,p_group_id,p_client_request_id,p_body,p_media_asset_id);
 return receipt;
end $function$
;
REVOKE ALL ON FUNCTION public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) FROM public,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) TO service_role;
CREATE OR REPLACE FUNCTION public.rpc_list_my_conversations_v1(p_expected_user_id uuid, p_limit integer DEFAULT 30, p_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := private.support_auth_v5(p_expected_user_id);
  snapshot_at timestamptz := statement_timestamp();
  cursor_at timestamptz; cursor_kind text; cursor_id uuid;
  selected jsonb; items jsonb; tail jsonb; next_cursor jsonb := null;
begin
  if private.closure_account_restricted(u) then
    raise exception 'ACCOUNT_CLOSING' using errcode = '42501';
  end if;
  if p_limit is null or p_limit not between 1 and 50 then
    raise exception 'INBOX_LIMIT_INVALID' using errcode = '22023';
  end if;
  if p_cursor is not null then
    if jsonb_typeof(p_cursor) is distinct from 'object' then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
    if (select count(*) from jsonb_object_keys(p_cursor)) <> 4
       or not (p_cursor ?& array['snapshotAt','lastAt','kind','id'])
       or jsonb_typeof(p_cursor->'snapshotAt') is distinct from 'string'
       or jsonb_typeof(p_cursor->'lastAt') is distinct from 'string'
       or jsonb_typeof(p_cursor->'kind') is distinct from 'string'
       or jsonb_typeof(p_cursor->'id') is distinct from 'string'
       or p_cursor->>'kind' not in ('AGREEMENT','GROUP')
       or (p_cursor->>'id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       or length(p_cursor->>'snapshotAt') > 40 or length(p_cursor->>'lastAt') > 40
       or (p_cursor->>'snapshotAt') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$'
       or (p_cursor->>'lastAt') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$' then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
    begin
      snapshot_at := (p_cursor->>'snapshotAt')::timestamptz;
      cursor_at := (p_cursor->>'lastAt')::timestamptz;
      cursor_kind := p_cursor->>'kind'; cursor_id := (p_cursor->>'id')::uuid;
    exception when invalid_text_representation or datetime_field_overflow or invalid_datetime_format then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end;
    if not isfinite(snapshot_at) or not isfinite(cursor_at)
       or snapshot_at > statement_timestamp() or cursor_at > snapshot_at then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
  end if;

  -- Positive party test is the same read boundary as agreement_voice_context_v1(false).
  -- Do not filter by writable state: closed Agreements retain their admitted history.
  with own_agreements as materialized (
    select a.* from public.agreements a
    where a.requester_account_id = u or a.worker_account_id = u
  ), private_rows as (
    select 'AGREEMENT'::text kind, a.id, m.created_at last_at,
      jsonb_build_object('kind','AGREEMENT','id',a.id,'routeAgreementId',a.id,
        'task',jsonb_build_object('id',a.need_id,'title',left(coalesce(nullif(btrim(n.title),''),'Zadatak'),1000)),
        'counterpart',case when p.id is null or private.closure_account_restricted(p.account_id) then null
          else jsonb_build_object('profileId',p.id,'displayName',left(coalesce(nullif(btrim(p.display_name),''),'Učesnik'),200)) end,
        'lastMessage',jsonb_build_object('id',m.id,'createdAt',m.created_at,'mine',m.sender_account_id = u,
          'kind',case when m.voice_asset_id is not null then 'VOICE'
            when cardinality(m.photo_asset_ids) > 0 then 'PHOTO' else 'TEXT' end,
          'preview',case when m.voice_asset_id is not null then null else nullif(left(btrim(m.body),240),'') end),
        -- Legacy Agreement read_at is not maintained by the measured-message ACK.
        'unreadMessageCount',null) document
    from own_agreements a join public.needs n on n.id = a.need_id
    left join public.app_profiles p on p.id = case when a.requester_account_id = u then a.worker_profile_id else a.requester_profile_id end
    join lateral (
      select x.* from public.agreement_messages x
      where x.agreement_id = a.id and x.created_at <= snapshot_at
      order by x.created_at desc,x.id desc limit 1
    ) m on true
  ), own_groups as materialized (
    select g.*, route.id route_agreement_id
    from private.group_conversations_v5 g
    join lateral (
      select a.id from own_agreements a where a.need_id = g.need_id order by a.id limit 1
    ) route on true
    where private.group_member_v5(g,u)
  ), group_rows as (
    select 'GROUP'::text kind,g.id,m.created_at last_at,
      jsonb_build_object('kind','GROUP','id',g.id,'routeAgreementId',g.route_agreement_id,
        'task',jsonb_build_object('id',g.need_id,'title',left(coalesce(nullif(btrim(n.title),''),'Zadatak'),1000)),
        'counterpart',null,
        'lastMessage',jsonb_build_object('id',m.id,'createdAt',m.created_at,'mine',m.sender_account_id = u,
          'kind','TEXT','preview',nullif(left(btrim(m.body),240),'')),
        'unreadMessageCount',(select count(*) from private.group_messages_v5 gm
          join private.group_message_visibility_v5 visible on visible.message_id = gm.id and visible.account_id = u
          where gm.group_id = g.id and gm.created_at <= snapshot_at and visible.read_at is null)) document
    from own_groups g join public.needs n on n.id = g.need_id
    join lateral (
      -- Membership does not imply access to messages sent before admission or after removal.
      select x.id,x.created_at,x.sender_account_id,x.body from private.group_messages_v5 x
      join private.group_message_visibility_v5 visible on visible.message_id = x.id and visible.account_id = u
      where x.group_id = g.id and x.created_at <= snapshot_at
      order by x.created_at desc,x.id desc limit 1
    ) m on true
  ), conversations as (
    select * from private_rows union all select * from group_rows
  ), page as (
    select c.* from conversations c
    where cursor_id is null or (c.last_at,c.kind collate "C",c.id) < (cursor_at,cursor_kind collate "C",cursor_id)
    order by c.last_at desc,c.kind collate "C" desc,c.id desc limit p_limit + 1
  )
  select coalesce(jsonb_agg(document order by page.last_at desc,kind collate "C" desc,id desc),'[]'::jsonb)
    into selected from page;

  select coalesce(jsonb_agg(value order by ord),'[]'::jsonb) into items
    from jsonb_array_elements(selected) with ordinality r(value,ord) where ord <= p_limit;
  if jsonb_array_length(selected) > p_limit then
    tail := items->(p_limit - 1);
    next_cursor := jsonb_build_object('snapshotAt',snapshot_at,'lastAt',tail->'lastMessage'->'createdAt',
      'kind',tail->'kind','id',tail->'id');
  end if;
  perform private.support_auth_v5(u);
  if private.closure_account_restricted(u) then
    raise exception 'ACCOUNT_CLOSING' using errcode = '42501';
  end if;
  return jsonb_build_object('schema','MY_CONVERSATIONS_PAGE_V1','accountId',u,'authoritative',true,
    'asOf',statement_timestamp(),'snapshotAt',snapshot_at,'items',items,'nextCursor',next_cursor);
end
$function$
;
REVOKE ALL ON FUNCTION public.rpc_list_my_conversations_v1(uuid,integer,jsonb) FROM public,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_list_my_conversations_v1(uuid,integer,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_list_my_conversations_v1(uuid,integer,jsonb) TO service_role;
ALTER TABLE private.group_media_uploads_v5 DROP CONSTRAINT group_media_failure_state_v5;
ALTER TABLE private.group_media_uploads_v5 DROP CONSTRAINT group_media_ready_transfer_v5;
DROP INDEX private.group_media_uploads_unattached_v5;
CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5 USING btree (account_id, group_id, admitted_at DESC) WHERE ((attached_message_id IS NULL) AND (state <> ALL (ARRAY['FAILED'::text, 'CANCELLED'::text])));
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","definition_md5":"65a7df0f29dac9a085bb5018ba231e5a","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.group_media_storage_guard_v5()","definition_md5":"fa1350f5dfb1a2e7ab8d580fb7425fde","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","definition_md5":"e17dbfeefd59dfa715c04770f31e1b87","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","definition_md5":"4876a0ca65b284e3a5d317365ef900c6","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_list_my_conversations_v1(uuid,integer,jsonb)","definition_md5":"76e3223c0351bdda02f4db266291ddc0","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"}]'::jsonb) v LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
 WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM v->>'definition_md5' OR p.proacl::text IS DISTINCT FROM v->>'acl'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner') THEN RAISE EXCEPTION 'GROUP_RECOVERY_RESTORED_DRIFT';END IF;END $pins$;
DO $schema$ DECLARE actual jsonb;BEGIN
SELECT jsonb_build_object(
 'columns',(SELECT jsonb_agg(jsonb_build_object('attnum',a.attnum,'attname',a.attname,'type',format_type(a.atttypid,a.atttypmod),'attnotnull',a.attnotnull,'default_expr',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum) FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE a.attrelid='private.group_media_uploads_v5'::regclass AND a.attnum>0 AND NOT a.attisdropped),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('conname',c.conname,'definition',pg_get_constraintdef(c.oid,true),'condeferrable',c.condeferrable,'condeferred',c.condeferred) ORDER BY c.conname) FROM pg_constraint c WHERE c.conrelid='private.group_media_uploads_v5'::regclass AND c.contype<>'n'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('indexname',indexname,'indexdef',indexdef) ORDER BY indexname) FROM pg_indexes WHERE schemaname='private' AND tablename='group_media_uploads_v5')) INTO actual;
IF actual IS DISTINCT FROM '{"columns":[{"type":"uuid","attnum":1,"attname":"id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"uuid","attnum":2,"attname":"group_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":3,"attname":"account_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":4,"attname":"client_request_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":5,"attname":"attempt_id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"text","attnum":6,"attname":"kind","attnotnull":true,"default_expr":null},{"type":"text","attnum":7,"attname":"state","attnotnull":true,"default_expr":"''PROCESSING''::text"},{"type":"text","attnum":8,"attname":"input_sha256","attnotnull":true,"default_expr":null},{"type":"integer","attnum":9,"attname":"input_bytes","attnotnull":true,"default_expr":null},{"type":"text","attnum":10,"attname":"input_type","attnotnull":true,"default_expr":null},{"type":"text","attnum":11,"attname":"sanitized_sha256","attnotnull":false,"default_expr":null},{"type":"text","attnum":12,"attname":"storage_path","attnotnull":false,"default_expr":null},{"type":"integer","attnum":13,"attname":"width","attnotnull":false,"default_expr":null},{"type":"integer","attnum":14,"attname":"height","attnotnull":false,"default_expr":null},{"type":"integer","attnum":15,"attname":"duration_ms","attnotnull":false,"default_expr":null},{"type":"integer","attnum":16,"attname":"byte_size","attnotnull":false,"default_expr":null},{"type":"text","attnum":17,"attname":"dispatch_state","attnotnull":true,"default_expr":"''NOT_DISPATCHED''::text"},{"type":"text","attnum":18,"attname":"dispatch_outcome","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":19,"attname":"dispatch_deadline","attnotnull":false,"default_expr":null},{"type":"uuid","attnum":20,"attname":"attached_message_id","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":21,"attname":"admitted_at","attnotnull":true,"default_expr":"clock_timestamp()"},{"type":"timestamp with time zone","attnum":22,"attname":"cancelled_at","attnotnull":false,"default_expr":null},{"type":"text","attnum":23,"attname":"failure_reason","attnotnull":false,"default_expr":null}],"indexes":[{"indexdef":"CREATE INDEX group_media_uploads_admission_v5 ON private.group_media_uploads_v5 USING btree (account_id, kind, admitted_at DESC)","indexname":"group_media_uploads_admission_v5"},{"indexdef":"CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5 USING btree (account_id, group_id, admitted_at DESC) WHERE ((attached_message_id IS NULL) AND (state <> ALL (ARRAY[''FAILED''::text, ''CANCELLED''::text])))","indexname":"group_media_uploads_unattached_v5"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_account_id_client_request_id_key ON private.group_media_uploads_v5 USING btree (account_id, client_request_id)","indexname":"group_media_uploads_v5_account_id_client_request_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_attached_message_id_key ON private.group_media_uploads_v5 USING btree (attached_message_id)","indexname":"group_media_uploads_v5_attached_message_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_pkey ON private.group_media_uploads_v5 USING btree (id)","indexname":"group_media_uploads_v5_pkey"}],"constraints":[{"conname":"group_media_uploads_v5_account_id_client_request_id_key","definition":"UNIQUE (account_id, client_request_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_account_id_fkey","definition":"FOREIGN KEY (account_id) REFERENCES app_accounts(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_fkey","definition":"FOREIGN KEY (attached_message_id) REFERENCES private.group_messages_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_key","definition":"UNIQUE (attached_message_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_byte_size_check","definition":"CHECK (byte_size >= 1 AND byte_size <= 5242880)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check","definition":"CHECK (kind = ''PHOTO''::text AND (input_type = ANY (ARRAY[''image/jpeg''::text, ''image/png''::text, ''image/webp''::text])) AND duration_ms IS NULL OR kind = ''VOICE''::text AND input_type = ''audio/mp4''::text AND input_bytes <= 4194304 AND width IS NULL AND height IS NULL)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check1","definition":"CHECK ((storage_path IS NULL) = (sanitized_sha256 IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check2","definition":"CHECK (storage_path IS NULL OR byte_size IS NOT NULL AND (kind = ''PHOTO''::text AND width IS NOT NULL AND height IS NOT NULL OR kind = ''VOICE''::text AND duration_ms IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check3","definition":"CHECK ((dispatch_state = ''SETTLED''::text) = (dispatch_outcome IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check4","definition":"CHECK ((dispatch_state = ''NOT_DISPATCHED''::text) = (dispatch_deadline IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check5","definition":"CHECK (attached_message_id IS NULL OR state = ''READY''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check6","definition":"CHECK (kind <> ''VOICE''::text OR byte_size <= 4194304)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_outcome_check","definition":"CHECK (dispatch_outcome = ANY (ARRAY[''STORED''::text, ''REJECTED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_state_check","definition":"CHECK (dispatch_state = ANY (ARRAY[''NOT_DISPATCHED''::text, ''DISPATCHING''::text, ''SETTLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_duration_ms_check","definition":"CHECK (duration_ms >= 300 AND duration_ms <= 300000)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_failure_reason_check","definition":"CHECK (failure_reason = ANY (ARRAY[''VOICE_SIZE_INVALID''::text, ''VOICE_CONTAINER_INVALID''::text, ''VOICE_FORMAT_UNSUPPORTED''::text, ''VOICE_DURATION_INVALID''::text, ''VOICE_PARSER_EXCEPTION''::text, ''MEDIA_SANITIZATION_FAILED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_group_id_fkey","definition":"FOREIGN KEY (group_id) REFERENCES private.group_conversations_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_height_check","definition":"CHECK (height >= 1 AND height <= 1600)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_bytes_check","definition":"CHECK (input_bytes >= 1 AND input_bytes <= 10485760)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_sha256_check","definition":"CHECK (input_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_kind_check","definition":"CHECK (kind = ANY (ARRAY[''PHOTO''::text, ''VOICE''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_pkey","definition":"PRIMARY KEY (id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_sanitized_sha256_check","definition":"CHECK (sanitized_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_state_check","definition":"CHECK (state = ANY (ARRAY[''PROCESSING''::text, ''STAGED''::text, ''READY''::text, ''FAILED''::text, ''CANCELLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_width_check","definition":"CHECK (width >= 1 AND width <= 1600)","condeferred":false,"condeferrable":false}]}'::jsonb THEN RAISE EXCEPTION 'GROUP_RECOVERY_RESTORED_SCHEMA_DRIFT';END IF;END $schema$;
DO $reversed$ BEGIN IF EXISTS(SELECT 1 FROM group_recovery_before WHERE schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139()
 OR source_digest IS DISTINCT FROM private.closure_source_digest_v5() OR erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
 OR export_digest IS DISTINCT FROM private.data_export_projection_sha_v5()) THEN RAISE EXCEPTION 'GROUP_RECOVERY_ROLLBACK_NOT_EXACT';END IF;END $reversed$;

-- Replay the exact bounded forward after restoring the live preimages.
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres' OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'GROUP_RECOVERY_WRONG_TARGET';END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM private.group_media_uploads_v5)
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state='EXECUTING') OR EXISTS(SELECT 1 FROM public.data_export_requests WHERE status IN('REQUESTED','PROCESSING'))
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'GROUP_RECOVERY_REQUIRES_EMPTY_UNBOUND_LAB';END IF;
END $target$;
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","definition_md5":"65a7df0f29dac9a085bb5018ba231e5a","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.group_media_storage_guard_v5()","definition_md5":"fa1350f5dfb1a2e7ab8d580fb7425fde","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","definition_md5":"e17dbfeefd59dfa715c04770f31e1b87","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","definition_md5":"4876a0ca65b284e3a5d317365ef900c6","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_list_my_conversations_v1(uuid,integer,jsonb)","definition_md5":"76e3223c0351bdda02f4db266291ddc0","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"}]'::jsonb) v LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
 WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM v->>'definition_md5' OR p.proacl::text IS DISTINCT FROM v->>'acl'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner') THEN RAISE EXCEPTION 'GROUP_RECOVERY_PREIMAGE_DRIFT';END IF;END $pins$;
DO $schema$ DECLARE actual jsonb;BEGIN
SELECT jsonb_build_object(
 'columns',(SELECT jsonb_agg(jsonb_build_object('attnum',a.attnum,'attname',a.attname,'type',format_type(a.atttypid,a.atttypmod),'attnotnull',a.attnotnull,'default_expr',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum) FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE a.attrelid='private.group_media_uploads_v5'::regclass AND a.attnum>0 AND NOT a.attisdropped),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('conname',c.conname,'definition',pg_get_constraintdef(c.oid,true),'condeferrable',c.condeferrable,'condeferred',c.condeferred) ORDER BY c.conname) FROM pg_constraint c WHERE c.conrelid='private.group_media_uploads_v5'::regclass AND c.contype<>'n'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('indexname',indexname,'indexdef',indexdef) ORDER BY indexname) FROM pg_indexes WHERE schemaname='private' AND tablename='group_media_uploads_v5')) INTO actual;
IF actual IS DISTINCT FROM '{"columns":[{"type":"uuid","attnum":1,"attname":"id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"uuid","attnum":2,"attname":"group_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":3,"attname":"account_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":4,"attname":"client_request_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":5,"attname":"attempt_id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"text","attnum":6,"attname":"kind","attnotnull":true,"default_expr":null},{"type":"text","attnum":7,"attname":"state","attnotnull":true,"default_expr":"''PROCESSING''::text"},{"type":"text","attnum":8,"attname":"input_sha256","attnotnull":true,"default_expr":null},{"type":"integer","attnum":9,"attname":"input_bytes","attnotnull":true,"default_expr":null},{"type":"text","attnum":10,"attname":"input_type","attnotnull":true,"default_expr":null},{"type":"text","attnum":11,"attname":"sanitized_sha256","attnotnull":false,"default_expr":null},{"type":"text","attnum":12,"attname":"storage_path","attnotnull":false,"default_expr":null},{"type":"integer","attnum":13,"attname":"width","attnotnull":false,"default_expr":null},{"type":"integer","attnum":14,"attname":"height","attnotnull":false,"default_expr":null},{"type":"integer","attnum":15,"attname":"duration_ms","attnotnull":false,"default_expr":null},{"type":"integer","attnum":16,"attname":"byte_size","attnotnull":false,"default_expr":null},{"type":"text","attnum":17,"attname":"dispatch_state","attnotnull":true,"default_expr":"''NOT_DISPATCHED''::text"},{"type":"text","attnum":18,"attname":"dispatch_outcome","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":19,"attname":"dispatch_deadline","attnotnull":false,"default_expr":null},{"type":"uuid","attnum":20,"attname":"attached_message_id","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":21,"attname":"admitted_at","attnotnull":true,"default_expr":"clock_timestamp()"},{"type":"timestamp with time zone","attnum":22,"attname":"cancelled_at","attnotnull":false,"default_expr":null},{"type":"text","attnum":23,"attname":"failure_reason","attnotnull":false,"default_expr":null}],"indexes":[{"indexdef":"CREATE INDEX group_media_uploads_admission_v5 ON private.group_media_uploads_v5 USING btree (account_id, kind, admitted_at DESC)","indexname":"group_media_uploads_admission_v5"},{"indexdef":"CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5 USING btree (account_id, group_id, admitted_at DESC) WHERE ((attached_message_id IS NULL) AND (state <> ALL (ARRAY[''FAILED''::text, ''CANCELLED''::text])))","indexname":"group_media_uploads_unattached_v5"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_account_id_client_request_id_key ON private.group_media_uploads_v5 USING btree (account_id, client_request_id)","indexname":"group_media_uploads_v5_account_id_client_request_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_attached_message_id_key ON private.group_media_uploads_v5 USING btree (attached_message_id)","indexname":"group_media_uploads_v5_attached_message_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_pkey ON private.group_media_uploads_v5 USING btree (id)","indexname":"group_media_uploads_v5_pkey"}],"constraints":[{"conname":"group_media_uploads_v5_account_id_client_request_id_key","definition":"UNIQUE (account_id, client_request_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_account_id_fkey","definition":"FOREIGN KEY (account_id) REFERENCES app_accounts(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_fkey","definition":"FOREIGN KEY (attached_message_id) REFERENCES private.group_messages_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_key","definition":"UNIQUE (attached_message_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_byte_size_check","definition":"CHECK (byte_size >= 1 AND byte_size <= 5242880)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check","definition":"CHECK (kind = ''PHOTO''::text AND (input_type = ANY (ARRAY[''image/jpeg''::text, ''image/png''::text, ''image/webp''::text])) AND duration_ms IS NULL OR kind = ''VOICE''::text AND input_type = ''audio/mp4''::text AND input_bytes <= 4194304 AND width IS NULL AND height IS NULL)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check1","definition":"CHECK ((storage_path IS NULL) = (sanitized_sha256 IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check2","definition":"CHECK (storage_path IS NULL OR byte_size IS NOT NULL AND (kind = ''PHOTO''::text AND width IS NOT NULL AND height IS NOT NULL OR kind = ''VOICE''::text AND duration_ms IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check3","definition":"CHECK ((dispatch_state = ''SETTLED''::text) = (dispatch_outcome IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check4","definition":"CHECK ((dispatch_state = ''NOT_DISPATCHED''::text) = (dispatch_deadline IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check5","definition":"CHECK (attached_message_id IS NULL OR state = ''READY''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check6","definition":"CHECK (kind <> ''VOICE''::text OR byte_size <= 4194304)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_outcome_check","definition":"CHECK (dispatch_outcome = ANY (ARRAY[''STORED''::text, ''REJECTED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_state_check","definition":"CHECK (dispatch_state = ANY (ARRAY[''NOT_DISPATCHED''::text, ''DISPATCHING''::text, ''SETTLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_duration_ms_check","definition":"CHECK (duration_ms >= 300 AND duration_ms <= 300000)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_failure_reason_check","definition":"CHECK (failure_reason = ANY (ARRAY[''VOICE_SIZE_INVALID''::text, ''VOICE_CONTAINER_INVALID''::text, ''VOICE_FORMAT_UNSUPPORTED''::text, ''VOICE_DURATION_INVALID''::text, ''VOICE_PARSER_EXCEPTION''::text, ''MEDIA_SANITIZATION_FAILED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_group_id_fkey","definition":"FOREIGN KEY (group_id) REFERENCES private.group_conversations_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_height_check","definition":"CHECK (height >= 1 AND height <= 1600)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_bytes_check","definition":"CHECK (input_bytes >= 1 AND input_bytes <= 10485760)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_sha256_check","definition":"CHECK (input_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_kind_check","definition":"CHECK (kind = ANY (ARRAY[''PHOTO''::text, ''VOICE''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_pkey","definition":"PRIMARY KEY (id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_sanitized_sha256_check","definition":"CHECK (sanitized_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_state_check","definition":"CHECK (state = ANY (ARRAY[''PROCESSING''::text, ''STAGED''::text, ''READY''::text, ''FAILED''::text, ''CANCELLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_width_check","definition":"CHECK (width >= 1 AND width <= 1600)","condeferred":false,"condeferrable":false}]}'::jsonb THEN RAISE EXCEPTION 'GROUP_RECOVERY_PREIMAGE_SCHEMA_DRIFT';END IF;END $schema$;
ALTER TABLE private.group_media_uploads_v5 ADD CONSTRAINT group_media_failure_state_v5 CHECK(failure_reason IS NULL OR state='FAILED');
ALTER TABLE private.group_media_uploads_v5 ADD CONSTRAINT group_media_ready_transfer_v5 CHECK(state<>'READY' OR(dispatch_state='SETTLED' AND dispatch_outcome='STORED' AND storage_path IS NOT NULL));
DROP INDEX private.group_media_uploads_unattached_v5;
CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5(account_id,group_id,admitted_at DESC)
 WHERE attached_message_id IS NULL AND(state NOT IN('FAILED','CANCELLED') OR dispatch_state='DISPATCHING');
CREATE OR REPLACE FUNCTION private.group_media_document_v5(a private.group_media_uploads_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',a.account_id,'groupId',a.group_id,'clientRequestId',a.client_request_id,'assetId',a.id,
  'kind',a.kind,'state',case when a.state='CANCELLED' and a.dispatch_state='DISPATCHING' then 'CANCELLING' else a.state end,'attachedMessageId',a.attached_message_id,'media',private.group_media_metadata_v5(a),'authoritative',true);
$function$
;

CREATE OR REPLACE FUNCTION public.rpc_group_media_upload_service_v5(p_account_id uuid, p_session_id uuid, p_group_id uuid, p_client_request_id uuid, p_operation text, p_input jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare g private.group_conversations_v5;a private.group_media_uploads_v5;v jsonb:=coalesce(p_input,'{}');acquired boolean:=false;present boolean;media_kind text;path_part text;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_group_id is null or jsonb_typeof(v)<>'object' or p_operation is null or p_operation not in('LIST','CLAIM','READ','CANCEL','STAGE','DISPATCH','SETTLE','EXPIRE','FAIL')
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
   from(select t.* from private.group_media_uploads_v5 t where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and(state not in('FAILED','CANCELLED') or dispatch_state='DISPATCHING') order by admitted_at desc limit 6)x),'authoritative',true);
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media:'||p_account_id::text||':'||p_client_request_id::text,137));
 select * into a from private.group_media_uploads_v5 where account_id=p_account_id and client_request_id=p_client_request_id for update;present:=found;
 if present and a.group_id<>p_group_id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','DISPATCH','EXPIRE') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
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
   -- Cancel-before-claim creates a durable row and shares the account admission
   -- budget. Cancelling an existing upload never needs a new admission slot.
   media_kind:=v->>'kind';
   perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media-admission:'||p_account_id::text,137));
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and kind=media_kind and admitted_at>clock_timestamp()-interval '24 hours')>=(case media_kind when 'PHOTO' then 120 else 60 end)
    or(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and kind=media_kind and admitted_at>clock_timestamp()-interval '1 minute')>=(case media_kind when 'PHOTO' then 12 else 6 end) then raise exception 'MEDIA_RATE_LIMITED' using errcode='54000';end if;
   insert into private.group_media_uploads_v5(group_id,account_id,client_request_id,kind,state,input_sha256,input_bytes,input_type,cancelled_at)
    values(p_group_id,p_account_id,p_client_request_id,v->>'kind','CANCELLED',repeat('0',64),1,case v->>'kind' when 'PHOTO' then 'image/jpeg' else 'audio/mp4' end,clock_timestamp()) returning * into a;
  elsif a.attached_message_id is null and a.state not in('FAILED','CANCELLED') then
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
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and(state not in('FAILED','CANCELLED') or dispatch_state='DISPATCHING'))>=6 then raise exception 'MEDIA_LIMIT_REACHED' using errcode='55000';end if;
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
 elsif p_operation='EXPIRE' then
  -- Storage INSERT takes the same ledger row lock, after the closure lock.
  -- A cancelled/expired first INSERT cannot race this exact-path absence test.
  if a.dispatch_state='DISPATCHING' and(a.state='CANCELLED' or a.dispatch_deadline<=clock_timestamp())
   and not exists(select 1 from storage.objects where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then
   update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome='REJECTED',state=case when state='CANCELLED' then state else 'FAILED' end where id=a.id returning * into a;
  end if;
 elsif p_operation='SETTLE' then
  if v-array['sha256','outcome']<>'{}' or not(v?&array['sha256','outcome']) or v->>'sha256' is distinct from a.sanitized_sha256 or coalesce(v->>'outcome','') not in('STORED','REJECTED') or a.dispatch_state='NOT_DISPATCHED' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.dispatch_state='SETTLED' and a.dispatch_outcome<>v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  if v->>'outcome'='REJECTED' and exists(select 1 from storage.objects where bucket_id=case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=a.storage_path) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  update private.group_media_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome=v->>'outcome',state=case when state='CANCELLED' then state when v->>'outcome'='STORED' then 'READY' else 'FAILED' end where id=a.id returning * into a;
 elsif p_operation='FAIL' then
  if v-array['reason']<>'{}' or coalesce(v->>'reason','') not in('VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID','VOICE_PARSER_EXCEPTION','MEDIA_SANITIZATION_FAILED') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.state='PROCESSING' then update private.group_media_uploads_v5 set state='FAILED',failure_reason=v->>'reason' where id=a.id returning * into a;end if;
 end if;
 return jsonb_build_object('receipt',private.group_media_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,'sha256',a.sanitized_sha256,
  'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome,'acquired',acquired);
end $function$
;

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
  if a.state<>'STAGED' or a.dispatch_state<>'DISPATCHING' or a.dispatch_deadline<=clock_timestamp() or private.closure_account_restricted(a.account_id) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 elsif tg_op='UPDATE' then
  if(to_jsonb(new)-array['last_accessed_at']) is distinct from(to_jsonb(old)-array['last_accessed_at']) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE' and c.state='DISPATCHED' and c.bucket=b and c.object_path=p;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if private.closure_erasure_media_protected_v5(a.account_id,p) then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
end $function$
;

CREATE OR REPLACE FUNCTION public.rpc_list_my_conversations_v1(p_expected_user_id uuid, p_limit integer DEFAULT 30, p_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := private.support_auth_v5(p_expected_user_id);
  snapshot_at timestamptz := statement_timestamp();
  cursor_at timestamptz; cursor_kind text; cursor_id uuid;
  selected jsonb; items jsonb; tail jsonb; next_cursor jsonb := null;
begin
  if private.closure_account_restricted(u) then
    raise exception 'ACCOUNT_CLOSING' using errcode = '42501';
  end if;
  if p_limit is null or p_limit not between 1 and 50 then
    raise exception 'INBOX_LIMIT_INVALID' using errcode = '22023';
  end if;
  if p_cursor is not null then
    if jsonb_typeof(p_cursor) is distinct from 'object' then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
    if (select count(*) from jsonb_object_keys(p_cursor)) <> 4
       or not (p_cursor ?& array['snapshotAt','lastAt','kind','id'])
       or jsonb_typeof(p_cursor->'snapshotAt') is distinct from 'string'
       or jsonb_typeof(p_cursor->'lastAt') is distinct from 'string'
       or jsonb_typeof(p_cursor->'kind') is distinct from 'string'
       or jsonb_typeof(p_cursor->'id') is distinct from 'string'
       or p_cursor->>'kind' not in ('AGREEMENT','GROUP')
       or (p_cursor->>'id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       or length(p_cursor->>'snapshotAt') > 40 or length(p_cursor->>'lastAt') > 40
       or (p_cursor->>'snapshotAt') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$'
       or (p_cursor->>'lastAt') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$' then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
    begin
      snapshot_at := (p_cursor->>'snapshotAt')::timestamptz;
      cursor_at := (p_cursor->>'lastAt')::timestamptz;
      cursor_kind := p_cursor->>'kind'; cursor_id := (p_cursor->>'id')::uuid;
    exception when invalid_text_representation or datetime_field_overflow or invalid_datetime_format then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end;
    if not isfinite(snapshot_at) or not isfinite(cursor_at)
       or snapshot_at > statement_timestamp() or cursor_at > snapshot_at then
      raise exception 'INBOX_CURSOR_INVALID' using errcode = '22023';
    end if;
  end if;

  -- Positive party test is the same read boundary as agreement_voice_context_v1(false).
  -- Do not filter by writable state: closed Agreements retain their admitted history.
  with own_agreements as materialized (
    select a.* from public.agreements a
    where a.requester_account_id = u or a.worker_account_id = u
  ), private_rows as (
    select 'AGREEMENT'::text kind, a.id, m.created_at last_at,
      jsonb_build_object('kind','AGREEMENT','id',a.id,'routeAgreementId',a.id,
        'task',jsonb_build_object('id',a.need_id,'title',left(coalesce(nullif(btrim(n.title),''),'Zadatak'),1000)),
        'counterpart',case when p.id is null or private.closure_account_restricted(p.account_id) then null
          else jsonb_build_object('profileId',p.id,'displayName',left(coalesce(nullif(btrim(p.display_name),''),'Učesnik'),200)) end,
        'lastMessage',jsonb_build_object('id',m.id,'createdAt',m.created_at,'mine',m.sender_account_id = u,
          'kind',case when m.voice_asset_id is not null then 'VOICE'
            when cardinality(m.photo_asset_ids) > 0 then 'PHOTO' else 'TEXT' end,
          'preview',case when m.voice_asset_id is not null then null else nullif(left(btrim(m.body),240),'') end),
        -- Legacy Agreement read_at is not maintained by the measured-message ACK.
        'unreadMessageCount',null) document
    from own_agreements a join public.needs n on n.id = a.need_id
    left join public.app_profiles p on p.id = case when a.requester_account_id = u then a.worker_profile_id else a.requester_profile_id end
    join lateral (
      select x.* from public.agreement_messages x
      where x.agreement_id = a.id and x.created_at <= snapshot_at
      order by x.created_at desc,x.id desc limit 1
    ) m on true
  ), own_groups as materialized (
    select g.*, route.id route_agreement_id
    from private.group_conversations_v5 g
    join lateral (
      select a.id from own_agreements a where a.need_id = g.need_id order by a.id limit 1
    ) route on true
    where private.group_member_v5(g,u)
  ), group_rows as (
    select 'GROUP'::text kind,g.id,m.created_at last_at,
      jsonb_build_object('kind','GROUP','id',g.id,'routeAgreementId',g.route_agreement_id,
        'task',jsonb_build_object('id',g.need_id,'title',left(coalesce(nullif(btrim(n.title),''),'Zadatak'),1000)),
        'counterpart',null,
        'lastMessage',jsonb_build_object('id',m.id,'createdAt',m.created_at,'mine',m.sender_account_id = u,
          'kind',coalesce(m.media_kind,'TEXT'),'preview',case when m.media_kind='VOICE' then null else nullif(left(btrim(m.body),240),'') end),
        'unreadMessageCount',(select count(*) from private.group_messages_v5 gm
          join private.group_message_visibility_v5 visible on visible.message_id = gm.id and visible.account_id = u
          where gm.group_id = g.id and gm.created_at <= snapshot_at and visible.read_at is null)) document
    from own_groups g join public.needs n on n.id = g.need_id
    join lateral (
      -- Membership does not imply access to messages sent before admission or after removal.
      select x.id,x.created_at,x.sender_account_id,x.body,media.kind media_kind from private.group_messages_v5 x
      left join private.group_media_uploads_v5 media on media.id=x.media_asset_id and media.attached_message_id=x.id and media.state='READY'
      join private.group_message_visibility_v5 visible on visible.message_id = x.id and visible.account_id = u
      where x.group_id = g.id and x.created_at <= snapshot_at
      order by x.created_at desc,x.id desc limit 1
    ) m on true
  ), conversations as (
    select * from private_rows union all select * from group_rows
  ), page as (
    select c.* from conversations c
    where cursor_id is null or (c.last_at,c.kind collate "C",c.id) < (cursor_at,cursor_kind collate "C",cursor_id)
    order by c.last_at desc,c.kind collate "C" desc,c.id desc limit p_limit + 1
  )
  select coalesce(jsonb_agg(document order by page.last_at desc,kind collate "C" desc,id desc),'[]'::jsonb)
    into selected from page;

  select coalesce(jsonb_agg(value order by ord),'[]'::jsonb) into items
    from jsonb_array_elements(selected) with ordinality r(value,ord) where ord <= p_limit;
  if jsonb_array_length(selected) > p_limit then
    tail := items->(p_limit - 1);
    next_cursor := jsonb_build_object('snapshotAt',snapshot_at,'lastAt',tail->'lastMessage'->'createdAt',
      'kind',tail->'kind','id',tail->'id');
  end if;
  perform private.support_auth_v5(u);
  if private.closure_account_restricted(u) then
    raise exception 'ACCOUNT_CLOSING' using errcode = '42501';
  end if;
  return jsonb_build_object('schema','MY_CONVERSATIONS_PAGE_V1','accountId',u,'authoritative',true,
    'asOf',statement_timestamp(),'snapshotAt',snapshot_at,'items',items,'nextCursor',next_cursor);
end
$function$
;

REVOKE EXECUTE ON FUNCTION public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) FROM service_role;
DO $pins$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.group_media_document_v5(private.group_media_uploads_v5)","definition_md5":"fed18122b87bf63b1c9de99736f77cc7","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"private.group_media_storage_guard_v5()","definition_md5":"6f495f8480827960d98f663b5bb48989","owner":"postgres","acl":"{postgres=X/postgres}"},{"signature":"public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)","definition_md5":"7949dc087a58b1ee3d86ec928adbbf4a","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}"},{"signature":"public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)","definition_md5":"4876a0ca65b284e3a5d317365ef900c6","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres}"},{"signature":"public.rpc_list_my_conversations_v1(uuid,integer,jsonb)","definition_md5":"4e542fca7d77959d4fb489c0f31ab151","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}"}]'::jsonb) v LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
 WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM v->>'definition_md5' OR p.proacl::text IS DISTINCT FROM v->>'acl'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner') THEN RAISE EXCEPTION 'GROUP_RECOVERY_POSTIMAGE_DRIFT';END IF;END $pins$;
DO $schema$ DECLARE actual jsonb;BEGIN
SELECT jsonb_build_object(
 'columns',(SELECT jsonb_agg(jsonb_build_object('attnum',a.attnum,'attname',a.attname,'type',format_type(a.atttypid,a.atttypmod),'attnotnull',a.attnotnull,'default_expr',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum) FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE a.attrelid='private.group_media_uploads_v5'::regclass AND a.attnum>0 AND NOT a.attisdropped),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('conname',c.conname,'definition',pg_get_constraintdef(c.oid,true),'condeferrable',c.condeferrable,'condeferred',c.condeferred) ORDER BY c.conname) FROM pg_constraint c WHERE c.conrelid='private.group_media_uploads_v5'::regclass AND c.contype<>'n'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('indexname',indexname,'indexdef',indexdef) ORDER BY indexname) FROM pg_indexes WHERE schemaname='private' AND tablename='group_media_uploads_v5')) INTO actual;
IF actual IS DISTINCT FROM '{"columns":[{"type":"uuid","attnum":1,"attname":"id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"uuid","attnum":2,"attname":"group_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":3,"attname":"account_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":4,"attname":"client_request_id","attnotnull":true,"default_expr":null},{"type":"uuid","attnum":5,"attname":"attempt_id","attnotnull":true,"default_expr":"gen_random_uuid()"},{"type":"text","attnum":6,"attname":"kind","attnotnull":true,"default_expr":null},{"type":"text","attnum":7,"attname":"state","attnotnull":true,"default_expr":"''PROCESSING''::text"},{"type":"text","attnum":8,"attname":"input_sha256","attnotnull":true,"default_expr":null},{"type":"integer","attnum":9,"attname":"input_bytes","attnotnull":true,"default_expr":null},{"type":"text","attnum":10,"attname":"input_type","attnotnull":true,"default_expr":null},{"type":"text","attnum":11,"attname":"sanitized_sha256","attnotnull":false,"default_expr":null},{"type":"text","attnum":12,"attname":"storage_path","attnotnull":false,"default_expr":null},{"type":"integer","attnum":13,"attname":"width","attnotnull":false,"default_expr":null},{"type":"integer","attnum":14,"attname":"height","attnotnull":false,"default_expr":null},{"type":"integer","attnum":15,"attname":"duration_ms","attnotnull":false,"default_expr":null},{"type":"integer","attnum":16,"attname":"byte_size","attnotnull":false,"default_expr":null},{"type":"text","attnum":17,"attname":"dispatch_state","attnotnull":true,"default_expr":"''NOT_DISPATCHED''::text"},{"type":"text","attnum":18,"attname":"dispatch_outcome","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":19,"attname":"dispatch_deadline","attnotnull":false,"default_expr":null},{"type":"uuid","attnum":20,"attname":"attached_message_id","attnotnull":false,"default_expr":null},{"type":"timestamp with time zone","attnum":21,"attname":"admitted_at","attnotnull":true,"default_expr":"clock_timestamp()"},{"type":"timestamp with time zone","attnum":22,"attname":"cancelled_at","attnotnull":false,"default_expr":null},{"type":"text","attnum":23,"attname":"failure_reason","attnotnull":false,"default_expr":null}],"indexes":[{"indexdef":"CREATE INDEX group_media_uploads_admission_v5 ON private.group_media_uploads_v5 USING btree (account_id, kind, admitted_at DESC)","indexname":"group_media_uploads_admission_v5"},{"indexdef":"CREATE INDEX group_media_uploads_unattached_v5 ON private.group_media_uploads_v5 USING btree (account_id, group_id, admitted_at DESC) WHERE ((attached_message_id IS NULL) AND ((state <> ALL (ARRAY[''FAILED''::text, ''CANCELLED''::text])) OR (dispatch_state = ''DISPATCHING''::text)))","indexname":"group_media_uploads_unattached_v5"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_account_id_client_request_id_key ON private.group_media_uploads_v5 USING btree (account_id, client_request_id)","indexname":"group_media_uploads_v5_account_id_client_request_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_attached_message_id_key ON private.group_media_uploads_v5 USING btree (attached_message_id)","indexname":"group_media_uploads_v5_attached_message_id_key"},{"indexdef":"CREATE UNIQUE INDEX group_media_uploads_v5_pkey ON private.group_media_uploads_v5 USING btree (id)","indexname":"group_media_uploads_v5_pkey"}],"constraints":[{"conname":"group_media_failure_state_v5","definition":"CHECK (failure_reason IS NULL OR state = ''FAILED''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_ready_transfer_v5","definition":"CHECK (state <> ''READY''::text OR dispatch_state = ''SETTLED''::text AND dispatch_outcome = ''STORED''::text AND storage_path IS NOT NULL)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_account_id_client_request_id_key","definition":"UNIQUE (account_id, client_request_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_account_id_fkey","definition":"FOREIGN KEY (account_id) REFERENCES app_accounts(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_fkey","definition":"FOREIGN KEY (attached_message_id) REFERENCES private.group_messages_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_attached_message_id_key","definition":"UNIQUE (attached_message_id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_byte_size_check","definition":"CHECK (byte_size >= 1 AND byte_size <= 5242880)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check","definition":"CHECK (kind = ''PHOTO''::text AND (input_type = ANY (ARRAY[''image/jpeg''::text, ''image/png''::text, ''image/webp''::text])) AND duration_ms IS NULL OR kind = ''VOICE''::text AND input_type = ''audio/mp4''::text AND input_bytes <= 4194304 AND width IS NULL AND height IS NULL)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check1","definition":"CHECK ((storage_path IS NULL) = (sanitized_sha256 IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check2","definition":"CHECK (storage_path IS NULL OR byte_size IS NOT NULL AND (kind = ''PHOTO''::text AND width IS NOT NULL AND height IS NOT NULL OR kind = ''VOICE''::text AND duration_ms IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check3","definition":"CHECK ((dispatch_state = ''SETTLED''::text) = (dispatch_outcome IS NOT NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check4","definition":"CHECK ((dispatch_state = ''NOT_DISPATCHED''::text) = (dispatch_deadline IS NULL))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check5","definition":"CHECK (attached_message_id IS NULL OR state = ''READY''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_check6","definition":"CHECK (kind <> ''VOICE''::text OR byte_size <= 4194304)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_outcome_check","definition":"CHECK (dispatch_outcome = ANY (ARRAY[''STORED''::text, ''REJECTED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_dispatch_state_check","definition":"CHECK (dispatch_state = ANY (ARRAY[''NOT_DISPATCHED''::text, ''DISPATCHING''::text, ''SETTLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_duration_ms_check","definition":"CHECK (duration_ms >= 300 AND duration_ms <= 300000)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_failure_reason_check","definition":"CHECK (failure_reason = ANY (ARRAY[''VOICE_SIZE_INVALID''::text, ''VOICE_CONTAINER_INVALID''::text, ''VOICE_FORMAT_UNSUPPORTED''::text, ''VOICE_DURATION_INVALID''::text, ''VOICE_PARSER_EXCEPTION''::text, ''MEDIA_SANITIZATION_FAILED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_group_id_fkey","definition":"FOREIGN KEY (group_id) REFERENCES private.group_conversations_v5(id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_height_check","definition":"CHECK (height >= 1 AND height <= 1600)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_bytes_check","definition":"CHECK (input_bytes >= 1 AND input_bytes <= 10485760)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_input_sha256_check","definition":"CHECK (input_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_kind_check","definition":"CHECK (kind = ANY (ARRAY[''PHOTO''::text, ''VOICE''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_pkey","definition":"PRIMARY KEY (id)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_sanitized_sha256_check","definition":"CHECK (sanitized_sha256 ~ ''^[a-f0-9]{64}$''::text)","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_state_check","definition":"CHECK (state = ANY (ARRAY[''PROCESSING''::text, ''STAGED''::text, ''READY''::text, ''FAILED''::text, ''CANCELLED''::text]))","condeferred":false,"condeferrable":false},{"conname":"group_media_uploads_v5_width_check","definition":"CHECK (width >= 1 AND width <= 1600)","condeferred":false,"condeferrable":false}]}'::jsonb THEN RAISE EXCEPTION 'GROUP_RECOVERY_POSTIMAGE_SCHEMA_DRIFT';END IF;END $schema$;
SELECT jsonb_build_object('groupMediaRecovery','PASS','rollback','EXACT_FUNCTION_ACL_SCHEMA_AND_FOUR_DIGESTS','replay','PASS','boundary','SQL_ROLES_METADATA_AND_SELECTED_SUPPORT_NO_HTTP_OR_DEVICE') AS qualification;
ROLLBACK;
