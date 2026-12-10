CREATE OR REPLACE FUNCTION private.agreement_photo_storage_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_photo_uploads_v5;e private.closure_executions_v5;begin
 if old.bucket_id<>'profile-media' or split_part(old.name,'/',2)<>'agreement-v5' then return case when tg_op='DELETE' then old else new end;end if;
 select * into a from private.agreement_photo_uploads_v5 where storage_path=old.name;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if tg_op='UPDATE' then
  if(to_jsonb(new)-array['last_accessed_at']) is distinct from(to_jsonb(old)-array['last_accessed_at']) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 -- History is not deleted while the account is open. At closure the existing
 -- reviewed policy/generation and a dispatched exact object action are required.
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE' and c.state='DISPATCHED' and c.bucket=old.bucket_id and c.object_path=old.name;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if (e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1'
  and private.closure_erasure_media_protected_v5(a.account_id,old.name))
  or (e.binding->>'adapterVersion' is distinct from 'OWNER_AF_D22_EVENT_ERASURE_V1'
   and (exists(select 1 from private.media_evidence_refs_v5 where asset_id=a.id)
    or exists(select 1 from private.retention_holds where account_id=a.account_id and active)))
 then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
end $function$
