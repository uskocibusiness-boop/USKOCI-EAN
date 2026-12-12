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
revoke all on function public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) from public,anon;
grant execute on function public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid) to authenticated;
