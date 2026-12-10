CREATE OR REPLACE FUNCTION private.guard_retention_ai_origin()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_op='INSERT' then
   new.retention_unbound_origin:=new.purpose='NEED_INTAKE' and new.bound_need_id is null and new.need_edit_base_fingerprint is null;
   new.retention_abandoned_at:=case when new.status='ABANDONED' then clock_timestamp() else null end;
 else
   new.retention_unbound_origin:=old.retention_unbound_origin and new.retention_unbound_origin
     and new.account_id=old.account_id and new.purpose=old.purpose and new.bound_need_id is null and new.need_edit_base_fingerprint is null;
   new.retention_abandoned_at:=case when new.status<>'ABANDONED' then null
     when old.status='ABANDONED' then old.retention_abandoned_at else clock_timestamp() end;
 end if;
 return new;
end $function$
