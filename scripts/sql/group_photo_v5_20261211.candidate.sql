-- MB-07 / O-27: source-only group photo contract. Do not deploy until the
-- Edge/client transport and closure/export/retention/R10 package is complete.
do $source_only$ begin
 raise exception 'GROUP_PHOTO_SOURCE_ONLY';
end $source_only$;
begin;

-- The group owns its media. A bilateral Agreement upload is not a group grant.
create table private.group_photo_uploads_v5 (
 id uuid primary key default gen_random_uuid(),
 group_id uuid not null references private.group_conversations_v5(id),
 account_id uuid not null references public.app_accounts(id),
 client_request_id uuid not null,
 attempt_id uuid not null default gen_random_uuid(),
 state text not null default 'PROCESSING' check (state in ('PROCESSING','STAGED','READY','FAILED','CANCELLED')),
 input_sha256 text not null check (input_sha256 ~ '^[a-f0-9]{64}$'),
 input_bytes integer not null check (input_bytes between 1 and 10485760),
 input_type text not null check (input_type in ('image/jpeg','image/png','image/webp')),
 sanitized_sha256 text check (sanitized_sha256 ~ '^[a-f0-9]{64}$'),
 storage_path text,
 width integer check (width between 1 and 1600),
 height integer check (height between 1 and 1600),
 byte_size integer check (byte_size between 1 and 5242880),
 dispatch_state text not null default 'NOT_DISPATCHED' check (dispatch_state in ('NOT_DISPATCHED','DISPATCHING','SETTLED')),
 dispatch_outcome text check (dispatch_outcome in ('STORED','REJECTED')),
 attached_message_id uuid references private.group_messages_v5(id),
 admitted_at timestamptz not null default clock_timestamp(),
 cancelled_at timestamptz,
 unique(account_id,client_request_id),
 unique(attached_message_id),
 check ((storage_path is null)=(sanitized_sha256 is null)),
 check (storage_path is null or (width is not null and height is not null and byte_size is not null)),
 check ((dispatch_state='SETTLED')=(dispatch_outcome is not null)),
 check (attached_message_id is null or state='READY')
);
create index group_photo_uploads_unattached_v5 on private.group_photo_uploads_v5(account_id,group_id,admitted_at desc)
 where attached_message_id is null and state not in ('FAILED','CANCELLED');
alter table private.group_photo_uploads_v5 enable row level security;
revoke all on private.group_photo_uploads_v5 from public,anon,authenticated,service_role;

alter table private.group_messages_v5 add column photo_asset_id uuid references private.group_photo_uploads_v5(id);
alter table private.group_messages_v5 drop constraint group_messages_v5_body_check;
alter table private.group_messages_v5 add constraint group_messages_v5_content_check
 check (char_length(body) between 0 and 2000 and body=btrim(body) and (char_length(body)>0 or photo_asset_id is not null));
create unique index group_messages_photo_asset_v5 on private.group_messages_v5(photo_asset_id) where photo_asset_id is not null;

create or replace function private.group_photo_document_v5(a private.group_photo_uploads_v5) returns jsonb
language sql stable set search_path=pg_catalog as $f$
 select jsonb_build_object('accountId',a.account_id,'groupId',a.group_id,'clientRequestId',a.client_request_id,
  'assetId',a.id,'state',a.state,'attachedMessageId',a.attached_message_id,
  'photo',case when a.state='READY' then jsonb_build_object('assetId',a.id,'width',a.width,'height',a.height,
   'byteSize',a.byte_size,'contentType','image/jpeg') end,'authoritative',true);
$f$;
revoke all on function private.group_photo_document_v5(private.group_photo_uploads_v5) from public,anon,authenticated,service_role;

create function public.rpc_group_photo_upload_service_v5(p_account_id uuid,p_session_id uuid,p_group_id uuid,
 p_client_request_id uuid,p_operation text,p_input jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $f$
declare g private.group_conversations_v5;a private.group_photo_uploads_v5;v jsonb:=coalesce(p_input,'{}');acquired boolean:=false;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if p_account_id is null or p_group_id is null or p_client_request_id is null or jsonb_typeof(v)<>'object'
 or p_operation not in ('CLAIM','READ','CANCEL','STAGE','DISPATCH','SETTLE','FAIL') then
  raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation<>'SETTLE' and not private.push_session_valid(p_account_id,p_session_id) then
  raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 select * into g from private.group_conversations_v5 where id=p_group_id;
 -- SETTLE is the terminal accounting of an already-dispatched Storage write.
 -- It must still work if the sender closes their account in the meantime.
 if not found or (p_operation<>'SETTLE' and not private.group_member_v5(g,p_account_id)) then
  raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 if p_operation in ('CLAIM','STAGE','DISPATCH') and not private.group_can_send_v5(g,p_account_id) then
  raise exception 'GROUP_READ_ONLY' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-photo:'||p_account_id::text||':'||p_client_request_id::text,137));
 select * into a from private.group_photo_uploads_v5 where account_id=p_account_id and client_request_id=p_client_request_id for update;
 if found and a.group_id<>p_group_id then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 if p_operation in ('READ','CANCEL','DISPATCH','FAIL') and v<>'{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if p_operation='READ' then
  if not found then return jsonb_build_object('accountId',p_account_id,'groupId',p_group_id,'clientRequestId',p_client_request_id,
   'assetId',null,'state','ABSENT','attachedMessageId',null,'photo',null,'authoritative',true);end if;
 elsif p_operation='CANCEL' then
  if not found then
   -- A cancelled key fences a delayed first upload.
   insert into private.group_photo_uploads_v5(group_id,account_id,client_request_id,state,input_sha256,input_bytes,input_type,cancelled_at)
   values(p_group_id,p_account_id,p_client_request_id,'CANCELLED',repeat('0',64),1,'image/jpeg',clock_timestamp()) returning * into a;
  elsif a.attached_message_id is null and a.state<>'CANCELLED' then
   update private.group_photo_uploads_v5 set state='CANCELLED',cancelled_at=clock_timestamp() where id=a.id returning * into a;
  end if;
 elsif p_operation='CLAIM' then
  if v-array['sha256','byteSize','contentType']<>'{}' or not(v?&array['sha256','byteSize','contentType'])
   or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$' or coalesce(v->>'byteSize','')!~'^[1-9][0-9]{0,7}$'
   or(v->>'byteSize')::integer>10485760 or v->>'contentType' not in ('image/jpeg','image/png','image/webp') then
   raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if found then
   if a.state<>'CANCELLED' and (a.input_sha256<>v->>'sha256' or a.input_bytes<>(v->>'byteSize')::integer
    or a.input_type<>v->>'contentType') then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  else
   perform private.closure_assert_open(p_account_id,g.requester_account_id);
   insert into private.group_photo_uploads_v5(group_id,account_id,client_request_id,input_sha256,input_bytes,input_type)
   values(p_group_id,p_account_id,p_client_request_id,v->>'sha256',(v->>'byteSize')::integer,v->>'contentType') returning * into a;
   acquired:=true;
  end if;
 elsif not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';
 elsif p_operation='STAGE' then
  if v-array['attemptId','sha256','width','height','byteSize']<>'{}' or not(v?&array['attemptId','sha256','width','height','byteSize'])
   or v->>'attemptId' is distinct from a.attempt_id::text or coalesce(v->>'sha256','')!~'^[a-f0-9]{64}$'
   or exists(select 1 from unnest(array['width','height','byteSize']) k where coalesce(v->>k,'')!~'^[1-9][0-9]{0,7}$')
   or(v->>'width')::integer>1600 or(v->>'height')::integer>1600 or(v->>'byteSize')::integer>5242880 then
   raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.state='PROCESSING' then
   update private.group_photo_uploads_v5 set state='STAGED',sanitized_sha256=v->>'sha256',
    storage_path=p_account_id::text||'/group-v5/'||a.id::text||'/'||(v->>'sha256')||'.jpg',
    width=(v->>'width')::integer,height=(v->>'height')::integer,byte_size=(v->>'byteSize')::integer
    where id=a.id returning * into a;
  elsif a.state<>'CANCELLED' and (a.sanitized_sha256 is distinct from v->>'sha256' or a.width is distinct from(v->>'width')::integer
   or a.height is distinct from(v->>'height')::integer or a.byte_size is distinct from(v->>'byteSize')::integer) then
   raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
 elsif p_operation='DISPATCH' then
  if a.state='STAGED' and a.dispatch_state='NOT_DISPATCHED' then
   update private.group_photo_uploads_v5 set dispatch_state='DISPATCHING' where id=a.id returning * into a;acquired:=true;end if;
 elsif p_operation='SETTLE' then
  if v-array['sha256','outcome']<>'{}' or not(v?&array['sha256','outcome']) or v->>'sha256' is distinct from a.sanitized_sha256
   or v->>'outcome' not in ('STORED','REJECTED') or a.dispatch_state='NOT_DISPATCHED' then
   raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
  if a.dispatch_state='SETTLED' and a.dispatch_outcome<>v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode='PT409';end if;
  update private.group_photo_uploads_v5 set dispatch_state='SETTLED',dispatch_outcome=v->>'outcome',
   state=case when state='CANCELLED' then state when v->>'outcome'='STORED' then 'READY' else 'FAILED' end
   where id=a.id returning * into a;
 elsif p_operation='FAIL' then
  if a.state='PROCESSING' then update private.group_photo_uploads_v5 set state='FAILED' where id=a.id returning * into a;end if;
 end if;
 return jsonb_build_object('receipt',private.group_photo_document_v5(a),'attemptId',a.attempt_id,'path',a.storage_path,
  'sha256',a.sanitized_sha256,'byteSize',a.byte_size,'dispatchState',a.dispatch_state,'dispatchOutcome',a.dispatch_outcome,
  'acquired',acquired);
end $f$;
revoke all on function public.rpc_group_photo_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.rpc_group_photo_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb) to service_role;

-- The existing text writer remains the only sequencer and visibility grant
-- implementation. It now accepts one READY, owned photo in the same message.
create function private.group_message_write_v5(p_user uuid,p_group_id uuid,p_client_request_id uuid,p_body text,p_photo_asset_id uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
declare g private.group_conversations_v5;m private.group_messages_v5;body text:=btrim(coalesce(p_body,''));r uuid;seq bigint;a uuid;photo private.group_photo_uploads_v5;
begin
 if p_user is null or p_group_id is null or p_client_request_id is null or char_length(body)>2000
 or (body='' and p_photo_asset_id is null) then raise exception 'GROUP_MESSAGE_INVALID' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:group-message:'||p_user::text||':'||p_client_request_id::text,137));
 select * into g from private.group_conversations_v5 where id=p_group_id for update;
 if not found or not private.group_member_v5(g,p_user) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select * into m from private.group_messages_v5 where sender_account_id=p_user and client_request_id=p_client_request_id;
 if found then
  if m.group_id<>g.id or m.body<>body or m.photo_asset_id is distinct from p_photo_asset_id then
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
 if p_photo_asset_id is not null then
  select * into photo from private.group_photo_uploads_v5 where id=p_photo_asset_id for update;
  if not found or photo.account_id<>p_user or photo.group_id<>g.id or photo.state<>'READY'
   or photo.attached_message_id is not null then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
 end if;
 update private.group_conversations_v5 set sequence=sequence+1 where id=g.id returning sequence into seq;
 insert into private.group_messages_v5(group_id,sequence,sender_account_id,client_request_id,body,body_sha256,photo_asset_id)
 values(g.id,seq,p_user,p_client_request_id,body,encode(extensions.digest(convert_to(body,'UTF8'),'sha256'),'hex'),p_photo_asset_id)
 returning * into m;
 if p_photo_asset_id is not null then
  update private.group_photo_uploads_v5 set attached_message_id=m.id where id=p_photo_asset_id;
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
create function public.rpc_send_group_photo_message_v5(p_expected_user_id uuid,p_group_id uuid,p_client_request_id uuid,p_body text,p_photo_asset_id uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
declare receipt jsonb;
begin
 if auth.uid() is null or auth.uid() is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_photo_asset_id is null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 receipt:=private.group_message_write_v5(p_expected_user_id,p_group_id,p_client_request_id,p_body,p_photo_asset_id);
 return receipt||jsonb_build_object('photoAssetId',p_photo_asset_id);
end $f$;
revoke all on function public.rpc_send_group_photo_message_v5(uuid,uuid,uuid,text,uuid) from public,anon;
grant execute on function public.rpc_send_group_photo_message_v5(uuid,uuid,uuid,text,uuid) to authenticated;

create or replace function public.rpc_read_group_messages_v5(p_expected_user_id uuid,p_group_id uuid,
 p_after_sequence text default null,p_before_sequence text default null) returns jsonb
language plpgsql stable security definer set search_path=pg_catalog as $f$
declare u uuid:=auth.uid();g private.group_conversations_v5;after_seq bigint;before_seq bigint;messages jsonb;first_seq bigint;last_seq bigint;next_before text;next_after text;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if (p_after_sequence is not null and p_before_sequence is not null)
 or (p_after_sequence is not null and p_after_sequence!~'^(0|[1-9][0-9]{0,15})$')
 or (p_before_sequence is not null and p_before_sequence!~'^[1-9][0-9]{0,15}$') then
  raise exception 'GROUP_CURSOR_INVALID' using errcode='22023';end if;
 after_seq:=p_after_sequence::bigint;before_seq:=p_before_sequence::bigint;
 select * into g from private.group_conversations_v5 where id=p_group_id;
 if not found or not private.group_member_v5(g,u) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select coalesce(jsonb_agg(jsonb_build_object('messageId',x.id,'sequence',x.sequence::text,'senderAccountId',x.sender_account_id,
  'body',x.body,'createdAt',x.created_at,'mine',x.sender_account_id=u,
  'photo',case when x.photo_asset_id is not null and x.asset_id is not null then jsonb_build_object('assetId',x.photo_asset_id,'width',x.width,
   'height',x.height,'contentType','image/jpeg') end) order by x.sequence),'[]'::jsonb),min(x.sequence),max(x.sequence)
 into messages,first_seq,last_seq from (
  select m.*,a.id asset_id,a.width,a.height from private.group_messages_v5 m
  join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
  left join private.group_photo_uploads_v5 a on a.id=m.photo_asset_id and a.state='READY' and a.attached_message_id=m.id
  where m.group_id=g.id and (after_seq is null or m.sequence>after_seq) and (before_seq is null or m.sequence<before_seq)
  order by case when after_seq is null then -m.sequence else m.sequence end limit 50) x;
 if exists(select 1 from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
  where m.group_id=g.id and m.sequence<first_seq) then next_before:=first_seq::text;end if;
 if exists(select 1 from private.group_messages_v5 m join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=u
  where m.group_id=g.id and m.sequence>last_seq) then next_after:=last_seq::text;end if;
 return jsonb_build_object('accountId',u,'groupId',g.id,'messages',messages,'nextBeforeSequence',next_before,
  'nextAfterSequence',next_after,'authoritative',true);
end $f$;

create function public.rpc_group_photo_read_service_v5(p_account_id uuid,p_session_id uuid,p_group_id uuid,p_message_id uuid,p_asset_id uuid)
returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $f$
declare g private.group_conversations_v5;a private.group_photo_uploads_v5;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 if not private.push_session_valid(p_account_id,p_session_id) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 select * into g from private.group_conversations_v5 where id=p_group_id;
 if not found or not private.group_member_v5(g,p_account_id) then raise exception 'GROUP_NOT_AVAILABLE' using errcode='42501';end if;
 select asset.* into a from private.group_photo_uploads_v5 asset join private.group_messages_v5 m on m.photo_asset_id=asset.id
 join private.group_message_visibility_v5 v on v.message_id=m.id and v.account_id=p_account_id
 where m.id=p_message_id and m.group_id=p_group_id and asset.id=p_asset_id and asset.state='READY' and asset.attached_message_id=m.id;
 if not found then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 return jsonb_build_object('assetId',a.id,'groupId',p_group_id,'messageId',p_message_id,'bucket','profile-media',
  'path',a.storage_path,'sha256',a.sanitized_sha256,'contentType','image/jpeg','byteSize',a.byte_size,'authoritative',true);
end $f$;
revoke all on function public.rpc_group_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.rpc_group_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid) to service_role;

commit;
