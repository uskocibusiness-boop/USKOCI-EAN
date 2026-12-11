create function private.group_media_message_guard_v5() returns trigger
language plpgsql security definer set search_path=pg_catalog as $f$
declare a private.group_media_uploads_v5;
begin
 if tg_op='UPDATE' then
  if auth.role()='service_role' and private.closure_redaction_allowed_v5(tg_relid,tg_op,to_jsonb(old),to_jsonb(new)) then return new;end if;
  if old.media_asset_id is distinct from new.media_asset_id or(old.media_asset_id is not null and
   (new.id,new.group_id,new.sender_account_id,new.client_request_id,new.body,new.sequence) is distinct from
   (old.id,old.group_id,old.sender_account_id,old.client_request_id,old.body,old.sequence)) then raise exception 'MEDIA_MESSAGE_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 if new.media_asset_id is null then return new;end if;
 select * into a from private.group_media_uploads_v5 where id=new.media_asset_id for update;
 if not found or a.account_id<>new.sender_account_id or a.group_id<>new.group_id or a.state<>'READY' or a.attached_message_id is not null
  or auth.uid() is distinct from new.sender_account_id then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
 return new;
end $f$;
create function private.group_media_link_guard_v5() returns trigger
language plpgsql security definer set search_path=pg_catalog as $f$
begin
 if tg_op='UPDATE' and auth.role()='service_role' and private.closure_redaction_allowed_v5(tg_relid,tg_op,to_jsonb(old),to_jsonb(new)) then return new;end if;
 if new.media_asset_id is not null and not exists(select 1 from private.group_media_uploads_v5 a where a.id=new.media_asset_id and a.attached_message_id=new.id
  and a.account_id=new.sender_account_id and a.group_id=new.group_id and a.state='READY') then raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode='55000';end if;
 return new;
end $f$;
create trigger group_media_message_guard_v5 before insert or update on private.group_messages_v5 for each row execute function private.group_media_message_guard_v5();
create constraint trigger group_media_link_guard_v5 after insert or update on private.group_messages_v5 deferrable initially deferred for each row execute function private.group_media_link_guard_v5();

create function private.group_media_storage_guard_v5() returns trigger
language plpgsql security definer set search_path=pg_catalog as $f$
declare a private.group_media_uploads_v5;e private.closure_executions_v5;b text;p text;
begin
 b:=case when tg_op='INSERT' then new.bucket_id else old.bucket_id end;
 p:=case when tg_op='INSERT' then new.name else old.name end;
 if not((b='profile-media' and split_part(p,'/',2)='group-photo-v5')or(b='agreement-voice' and split_part(p,'/',2)='group-voice-v5')) then return case when tg_op='DELETE' then old else new end;end if;
 if tg_op='INSERT' then
  -- Same lock as CANCEL/SETTLE/EXPIRE. Do not take it on closure DELETE:
  -- closure then evidence remains the existing erasure lock order.
  select * into a from private.group_media_uploads_v5 where storage_path=p for update;
 else select * into a from private.group_media_uploads_v5 where storage_path=p;end if;
 if not found or b is distinct from (case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if tg_op='INSERT' then
  -- Client roles are denied by the restrictive policy. Storage's own service connection
  -- may omit request JWT claims, so the immutable admitted dispatch is the SQL authority.
  if a.state<>'STAGED' or a.dispatch_state<>'DISPATCHING' or a.dispatch_expires_at<=clock_timestamp() then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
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
end $f$;
create trigger group_media_storage_guard_v5 before insert or update or delete on storage.objects for each row execute function private.group_media_storage_guard_v5();
create policy group_media_no_client_v5 on storage.objects as restrictive for all to anon,authenticated
 using(not((bucket_id='profile-media' and split_part(name,'/',2)='group-photo-v5')or(bucket_id='agreement-voice' and split_part(name,'/',2)='group-voice-v5')))
 with check(not((bucket_id='profile-media' and split_part(name,'/',2)='group-photo-v5')or(bucket_id='agreement-voice' and split_part(name,'/',2)='group-voice-v5')));

update private.closure_dataset_catalog_v5 set relations=array_append(relations,'private.group_media_uploads_v5') where data_class='MEDIA_OBJECTS' and not('private.group_media_uploads_v5'=any(relations));

revoke all on function private.group_media_metadata_v5(private.group_media_uploads_v5),private.group_media_document_v5(private.group_media_uploads_v5),
 private.group_media_message_guard_v5(),private.group_media_link_guard_v5(),private.group_media_storage_guard_v5() from public,anon,authenticated,service_role;
revoke all on function public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb),public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb),public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid) to service_role;
