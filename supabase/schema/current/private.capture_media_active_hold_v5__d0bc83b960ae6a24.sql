CREATE OR REPLACE FUNCTION private.capture_media_active_hold_v5()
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

 perform pg_advisory_xact_lock(private.media_evidence_key_v5(new.account_id));
 insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version)
 select new.id,new.account_id,'RETENTION_HOLD',h.id,h.revision from private.retention_holds h where h.account_id=new.account_id and h.active and (h.conversation_id is null or h.conversation_id=new.conversation_id) on conflict do nothing;
 return new;
end $function$
