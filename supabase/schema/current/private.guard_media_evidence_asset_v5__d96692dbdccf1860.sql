CREATE OR REPLACE FUNCTION private.guard_media_evidence_asset_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 perform pg_advisory_xact_lock(private.media_evidence_key_v5(old.account_id));
 if (exists(select 1 from private.media_evidence_refs_v5 where asset_id=old.id)
 or exists(select 1 from private.media_evidence_gaps_v5 where account_id=old.account_id)
 or exists(select 1 from private.agreement_media_snapshots_v5 where account_id=old.account_id and state='UNRESOLVED')) and
 (tg_op='DELETE' or (new.id,new.account_id,new.scope,new.conversation_id,new.profile_id) is distinct from (old.id,old.account_id,old.scope,old.conversation_id,old.profile_id)
 or (old.storage_path is not null and (new.storage_path,new.sanitized_sha256,new.width,new.height,new.byte_size) is distinct from (old.storage_path,old.sanitized_sha256,old.width,old.height,old.byte_size))
 or (old.state='READY' and new.state is distinct from old.state))
 then raise exception 'MEDIA_EVIDENCE_IMMUTABLE' using errcode='55000';end if;
 return case when tg_op='DELETE' then old else new end;
end $function$
