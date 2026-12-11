-- MB07/O27. Both attachment kinds use the existing group sequencer and grants.
create table private.group_media_uploads_v5 (
 id uuid primary key default gen_random_uuid(),
 group_id uuid not null references private.group_conversations_v5(id),
 account_id uuid not null references public.app_accounts(id),
 client_request_id uuid not null, attempt_id uuid not null default gen_random_uuid(),
 kind text not null check(kind in('PHOTO','VOICE')),
 state text not null default 'PROCESSING' check(state in('PROCESSING','STAGED','READY','FAILED','CANCELLED')),
 input_sha256 text not null check(input_sha256~'^[a-f0-9]{64}$'),
 input_bytes integer not null check(input_bytes between 1 and 10485760),
 input_type text not null,
 sanitized_sha256 text check(sanitized_sha256~'^[a-f0-9]{64}$'), storage_path text,
 width integer check(width between 1 and 1600), height integer check(height between 1 and 1600),
 duration_ms integer check(duration_ms between 300 and 300000),
 byte_size integer check(byte_size between 1 and 5242880),
 dispatch_state text not null default 'NOT_DISPATCHED' check(dispatch_state in('NOT_DISPATCHED','DISPATCHING','SETTLED')),
 dispatch_outcome text check(dispatch_outcome in('STORED','REJECTED')),
 dispatch_expires_at timestamptz,
 attached_message_id uuid references private.group_messages_v5(id),
 admitted_at timestamptz not null default clock_timestamp(),cancelled_at timestamptz,
 failure_reason text check(failure_reason in('VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID','VOICE_PARSER_EXCEPTION','MEDIA_SANITIZATION_FAILED')),
 unique(account_id,client_request_id),unique(attached_message_id),
 check((kind='PHOTO' and input_type in('image/jpeg','image/png','image/webp') and duration_ms is null)
   or(kind='VOICE' and input_type='audio/mp4' and input_bytes<=4194304 and width is null and height is null)),
 check((storage_path is null)=(sanitized_sha256 is null)),
 check(storage_path is null or(byte_size is not null and ((kind='PHOTO' and width is not null and height is not null) or(kind='VOICE' and duration_ms is not null)))),
 check((dispatch_state='SETTLED')=(dispatch_outcome is not null)),
 check((dispatch_state='NOT_DISPATCHED')=(dispatch_expires_at is null)),
 check(failure_reason is null or state='FAILED'),
 check(state<>'READY' or(dispatch_state='SETTLED' and dispatch_outcome='STORED' and storage_path is not null)),
 check(attached_message_id is null or state='READY'),
 check(kind<>'VOICE' or byte_size<=4194304)
);
create index group_media_uploads_admission_v5 on private.group_media_uploads_v5(account_id,kind,admitted_at desc);
create index group_media_uploads_unattached_v5 on private.group_media_uploads_v5(account_id,group_id,admitted_at desc)
 where attached_message_id is null and(state not in('FAILED','CANCELLED') or dispatch_state='DISPATCHING');
alter table private.group_media_uploads_v5 enable row level security;
revoke all on private.group_media_uploads_v5 from public,anon,authenticated,service_role;
alter table private.group_messages_v5 add column media_asset_id uuid references private.group_media_uploads_v5(id);
alter table private.group_messages_v5 drop constraint group_messages_v5_body_check;
alter table private.group_messages_v5 add constraint group_messages_v5_content_check
 check(char_length(body) between 0 and 2000 and body=btrim(body) and(char_length(body)>0 or media_asset_id is not null));
create unique index group_messages_media_asset_v5 on private.group_messages_v5(media_asset_id) where media_asset_id is not null;

create function private.group_media_metadata_v5(a private.group_media_uploads_v5) returns jsonb
language sql stable set search_path=pg_catalog as $f$
 select case when a.state='READY' then
  jsonb_build_object('assetId',a.id,'kind',a.kind,'byteSize',a.byte_size,'contentType',case a.kind when 'PHOTO' then 'image/jpeg' else 'audio/mp4' end)
  ||case a.kind when 'PHOTO' then jsonb_build_object('width',a.width,'height',a.height) else jsonb_build_object('durationMs',a.duration_ms) end end;
$f$;
create function private.group_media_document_v5(a private.group_media_uploads_v5) returns jsonb
language sql stable set search_path=pg_catalog as $f$
 select jsonb_build_object('accountId',a.account_id,'groupId',a.group_id,'clientRequestId',a.client_request_id,'assetId',a.id,
  'kind',a.kind,'state',case when a.state='CANCELLED' and a.dispatch_state='DISPATCHING' then 'CANCELLING' else a.state end,
  'attachedMessageId',a.attached_message_id,'media',private.group_media_metadata_v5(a),'authoritative',true);
$f$;

create function public.rpc_group_media_upload_service_v5(p_account_id uuid,p_session_id uuid,p_group_id uuid,
 p_client_request_id uuid,p_operation text,p_input jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $f$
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
   from(select t.* from private.group_media_uploads_v5 t where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and (state not in('FAILED','CANCELLED') or dispatch_state='DISPATCHING') order by admitted_at desc limit 6)x),'authoritative',true);
 end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-media:'||p_account_id::text||':'||p_client_request_id::text,137));
 select * into a from private.group_media_uploads_v5 where account_id=p_account_id and client_request_id=p_client_request_id for update;present:=found;
 if present and a.group_id<>p_group_id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in('READ','DISPATCH','EXPIRE') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation='READ' and not present then
  return jsonb_build_object('receipt',jsonb_build_object('accountId',p_account_id,'groupId',p_group_id,'clientRequestId',p_client_request_id,
   'assetId',null,'kind',null,'state','ABSENT','attachedMessageId',null,'media',null,'authoritative',true),
   'attemptId',null,'path',null,'sha256',null,'byteSize',null,'dispatchState','NOT_DISPATCHED','dispatchOutcome',null,'acquired',false);
 elsif p_operation='CANCEL' then
  if v-array['kind']<>'{}' or coalesce(v->>'kind','') not in('PHOTO','VOICE') then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if present and a.kind<>v->>'kind' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  if not present then
   -- The cancel-before-claim fence is a new ledger row too. Existing uploads
   -- remain cancellable even after the admission budget is exhausted.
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
   if(select count(*) from private.group_media_uploads_v5 where account_id=p_account_id and group_id=p_group_id and attached_message_id is null and (state not in('FAILED','CANCELLED') or dispatch_state='DISPATCHING'))>=6 then raise exception 'MEDIA_LIMIT_REACHED' using errcode='55000';end if;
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
  if a.state='STAGED' and a.dispatch_state='NOT_DISPATCHED' then update private.group_media_uploads_v5 set dispatch_state='DISPATCHING',dispatch_expires_at=clock_timestamp()+interval '90 seconds' where id=a.id returning * into a;acquired:=true;end if;
 elsif p_operation='EXPIRE' then
  -- The Storage INSERT guard takes this same ledger row FOR UPDATE before
  -- admitting a first object. A cancelled or expired dispatch can never insert
  -- afterwards; an earlier in-flight insert must commit before this absence test.
  if a.dispatch_state='DISPATCHING' and(a.state='CANCELLED' or a.dispatch_expires_at<=clock_timestamp())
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
end $f$;

create function public.rpc_group_media_read_service_v5(p_account_id uuid,p_session_id uuid,p_group_id uuid,p_message_id uuid,p_asset_id uuid)
returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $f$
declare g private.group_conversations_v5;a private.group_media_uploads_v5;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 select * into g from private.group_conversations_v5 where id=p_group_id;
 if not found or not private.group_member_v5(g,p_account_id) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select * into a from private.group_media_uploads_v5 where id=p_asset_id and group_id=p_group_id and state='READY' and dispatch_outcome='STORED';
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 if p_message_id is null then
  if a.account_id<>p_account_id or a.attached_message_id is not null then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 elsif not exists(select 1 from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=p_account_id
  where m.id=p_message_id and m.group_id=p_group_id and m.media_asset_id=a.id and a.attached_message_id=m.id) then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 return jsonb_build_object('assetId',a.id,'groupId',p_group_id,'messageId',p_message_id,'kind',a.kind,'bucket',case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end,
  'path',a.storage_path,'sha256',a.sanitized_sha256,'contentType',case a.kind when 'PHOTO' then 'image/jpeg' else 'audio/mp4' end,'byteSize',a.byte_size,'authoritative',true);
end $f$;

create function private.group_message_write_v5(p_user uuid,p_group_id uuid,p_client_request_id uuid,p_body text,p_media_asset_id uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
declare g private.group_conversations_v5;m private.group_messages_v5;body text:=btrim(coalesce(p_body,''));r uuid;seq bigint;a uuid;photo private.group_media_uploads_v5;
begin
 if p_user is null or p_group_id is null or p_client_request_id is null or char_length(body)>2000
 or (body='' and p_media_asset_id is null) then raise exception 'GROUP_MESSAGE_INVALID' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-message:'||p_user::text||':'||p_client_request_id::text,137));
 select * into g from private.group_conversations_v5 where id=p_group_id for update;
 if not found or not private.group_member_v5(g,p_user) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select * into m from private.group_messages_v5 where sender_account_id=p_user and client_request_id=p_client_request_id;
 if found then
  if m.group_id<>g.id or m.body<>body or m.media_asset_id is distinct from p_media_asset_id then
   raise exception 'GROUP_MESSAGE_KEY_REUSED' using errcode='22023';end if;
  return private.group_message_receipt_v5(m,true);
 end if;
 perform private.closure_assert_open(p_user,g.requester_account_id);
 if p_user<>g.requester_account_id then perform pg_advisory_xact_lock_shared(private.safety_pair_key(p_user,g.requester_account_id));end if;
 if not private.group_can_send_v5(g,p_user) then raise exception 'GROUP_READ_ONLY' using errcode='42501';end if;
 for r in select distinct account_id from private.group_memberships_v5 where group_id=g.id and ended_sequence is null
  union select g.requester_account_id order by 1 loop
  perform pg_advisory_xact_lock_shared(private.closure_account_key(r));
  if r<>p_user then perform pg_advisory_xact_lock_shared(private.safety_pair_key(p_user,r));end if;
 end loop;
 if not private.group_can_send_v5(g,p_user) then raise exception 'GROUP_READ_ONLY' using errcode='42501';end if;
 if p_media_asset_id is not null then
  select * into photo from private.group_media_uploads_v5 where id=p_media_asset_id for update;
  if not found or photo.account_id<>p_user or photo.group_id<>g.id or photo.state<>'READY'
   or photo.attached_message_id is not null then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
 end if;
 update private.group_conversations_v5 set sequence=sequence+1 where id=g.id returning sequence into seq;
 insert into private.group_messages_v5(group_id,sequence,sender_account_id,client_request_id,body,body_sha256,media_asset_id)
 values(g.id,seq,p_user,p_client_request_id,body,encode(extensions.digest(convert_to(body,'UTF8'),'sha256'),'hex'),p_media_asset_id)
 returning * into m;
 if p_media_asset_id is not null then
  update private.group_media_uploads_v5 set attached_message_id=m.id where id=p_media_asset_id;
 end if;
 insert into private.group_message_visibility_v5(message_id,account_id,read_at)
 select m.id,x.account_id,case when x.account_id=p_user then m.created_at end from (
  select g.requester_account_id account_id union select t.account_id from private.group_memberships_v5 t
  where t.group_id=g.id and t.ended_sequence is null and t.joined_sequence<=seq) x
 where not private.closure_account_restricted(x.account_id) and (x.account_id=p_user or not private.safety_pair_blocked(p_user,x.account_id));
 -- Preserve WI-38 invalidation hints for every eligible Agreement. An
 -- attachment is still one group message and must wake the same readers.
 for a in select t.agreement_id from private.group_memberships_v5 t join public.agreements ag on ag.id=t.agreement_id
  where t.group_id=g.id and t.ended_sequence is null and t.joined_sequence<=seq and ag.status in('CONFIRMED','SUPERSEDED')
   and not private.closure_account_restricted(ag.requester_account_id) and not private.closure_account_restricted(ag.worker_account_id)
   and (t.account_id=p_user or not private.safety_pair_blocked(p_user,t.account_id)) order by 1 loop
  perform 1 from public.agreement_invalidations_v1 where agreement_id=a for update skip locked;
  if found then update public.agreement_invalidations_v1 set revision=revision+1 where agreement_id=a;
  elsif not exists(select 1 from public.agreement_invalidations_v1 where agreement_id=a) then
   insert into public.agreement_invalidations_v1(agreement_id,revision) values(a,1) on conflict(agreement_id) do nothing;
  end if;
 end loop;
 return private.group_message_receipt_v5(m,false);
end $f$;
revoke all on function private.group_message_write_v5(uuid,uuid,uuid,text,uuid) from public,anon,authenticated,service_role;

create or replace function public.rpc_send_group_message_v5(p_expected_user_id uuid,p_group_id uuid,p_client_request_id uuid,p_body text)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
begin
 if auth.uid() is null or auth.uid() is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 return private.group_message_write_v5(p_expected_user_id,p_group_id,p_client_request_id,p_body,null);
end $f$;
create function public.rpc_send_group_media_message_v5(p_expected_user_id uuid,p_group_id uuid,p_client_request_id uuid,p_body text,p_media_asset_id uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
declare receipt jsonb;
begin
 if auth.uid() is null or auth.uid() is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_media_asset_id is null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 receipt:=private.group_message_write_v5(p_expected_user_id,p_group_id,p_client_request_id,p_body,p_media_asset_id);
 return receipt;
end $f$;
revoke all on function public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) from public,anon,authenticated,service_role;
grant execute on function public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) to authenticated;


CREATE OR REPLACE FUNCTION private.group_message_receipt_v5(m private.group_messages_v5, replayed boolean)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',m.sender_account_id,'groupId',m.group_id,'clientRequestId',m.client_request_id,
 'messageId',m.id,'sequence',m.sequence::text,'bodySha256',m.body_sha256,'createdAt',m.created_at,'idempotentReplay',replayed,'authoritative',true)||case when m.media_asset_id is null then '{}'::jsonb else jsonb_build_object('mediaAssetId',m.media_asset_id) end;
$function$
;
CREATE OR REPLACE FUNCTION public.rpc_read_group_messages_v5(p_expected_user_id uuid, p_group_id uuid, p_after_sequence text DEFAULT NULL::text, p_before_sequence text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();g private.group_conversations_v5;after_seq bigint;before_seq bigint;messages jsonb;first_seq bigint;last_seq bigint;next_before text;next_after text;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if (p_after_sequence is not null and p_before_sequence is not null)
 or (p_after_sequence is not null and p_after_sequence!~'^(0|[1-9][0-9]{0,15})$')
 or (p_before_sequence is not null and p_before_sequence!~'^[1-9][0-9]{0,15}$') then raise exception 'GROUP_CURSOR_INVALID' using errcode='22023';end if;
 after_seq:=p_after_sequence::bigint;before_seq:=p_before_sequence::bigint;
 select * into g from private.group_conversations_v5 where id=p_group_id;
 if not found or not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select coalesce(jsonb_agg(jsonb_build_object('messageId',x.id,'sequence',x.sequence::text,'senderAccountId',x.sender_account_id,
  'body',x.body,'createdAt',x.created_at,'mine',x.sender_account_id=u)||case when x.media_asset_id is null then '{}'::jsonb else jsonb_build_object('media',(select private.group_media_metadata_v5(a) from private.group_media_uploads_v5 a where a.id=x.media_asset_id and a.attached_message_id=x.id and a.state='READY')) end order by x.sequence),'[]'::jsonb),min(x.sequence),max(x.sequence)
 into messages,first_seq,last_seq from (select m.* from private.group_messages_v5 m
 join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
 where m.group_id=g.id and (after_seq is null or m.sequence>after_seq) and (before_seq is null or m.sequence<before_seq)
 order by case when after_seq is null then -m.sequence else m.sequence end limit 50) x;
 if exists(select 1 from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
  where m.group_id=g.id and m.sequence<first_seq) then next_before:=first_seq::text;end if;
 if exists(select 1 from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
  where m.group_id=g.id and m.sequence>last_seq) then next_after:=last_seq::text;end if;
 return jsonb_build_object('accountId',u,'groupId',g.id,'messages',messages,'nextBeforeSequence',next_before,'nextAfterSequence',next_after,'authoritative',true);
end $function$
;
CREATE OR REPLACE FUNCTION private.group_can_send_v5(g private.group_conversations_v5, u uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select private.group_member_v5(g,u) and not private.closure_account_restricted(g.requester_account_id)
 and exists(select 1 from public.needs n where n.id=g.need_id and n.status not in('COMPLETED','CANCELLED','EXPIRED','ARCHIVED'))
 and exists(select 1 from private.group_memberships_v5 live where live.group_id=g.id and live.ended_sequence is null and not private.closure_account_restricted(live.account_id) and not private.safety_pair_blocked(live.account_id,g.requester_account_id))
 and (g.requester_account_id=u or (exists(select 1 from private.group_memberships_v5 m where m.group_id=g.id and m.account_id=u and m.ended_sequence is null)
 and not private.safety_pair_blocked(u,g.requester_account_id)));
$function$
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
